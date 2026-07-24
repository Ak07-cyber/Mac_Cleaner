import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var stats = VolumeStats()
    @Published var categories: [CategoryResult] = []
    @Published var essential: [EssentialRow] = []
    @Published var selection = Set<String>()
    @Published var scanning = false
    @Published var scannedCount = 0
    @Published var totalRules = 0
    @Published var lastOutcome: CleanOutcome?
    @Published var cleaning = false
    @Published var hasScanned = false
    @Published var apps: [AppInfo] = []
    @Published var appsScanning = false
    @Published var cleaningAppId: String?

    func categories(for tier: Tier) -> [CategoryResult] {
        categories.filter { $0.rule.tier == tier && (!$0.items.isEmpty || $0.accessDenied) }
    }

    func tierTotal(_ tier: Tier) -> Int64 {
        categories(for: tier).reduce(0) { $0 + $1.totalBytes }
    }

    func selectedTotal(_ tier: Tier) -> Int64 {
        var t: Int64 = 0
        for c in categories(for: tier) {
            for i in c.items where selection.contains(i.id) { t += i.bytes }
        }
        return t
    }

    func selectedItems(_ tier: Tier) -> [(item: ScannedItem, rule: Rule)] {
        var out: [(ScannedItem, Rule)] = []
        for c in categories(for: tier) {
            for i in c.items where selection.contains(i.id) { out.append((i, c.rule)) }
        }
        return out
    }

    var essentialTotal: Int64 {
        essential.compactMap(\.bytes).reduce(0, +)
    }

    // MARK: - Scan

    func scan() {
        guard !scanning else { return }
        scanning = true
        hasScanned = true
        selection.removeAll()
        let rules = Catalog.rules()
        totalRules = rules.count
        scannedCount = 0
        categories = []
        stats = Scanner.volumeStats()
        essential = []

        // per-app footprints run alongside the rule scan
        appsScanning = true
        Task {
            let a = await Task.detached(priority: .utility) { AppScanner.scanApps() }.value
            self.apps = a
            self.appsScanning = false
        }

        Task {
            // essential rows off-main (docker sizing walks a big file's metadata)
            let stats = self.stats
            let ess = await Task.detached(priority: .utility) { Scanner.essentialRows(stats: stats) }.value
            self.essential = ess

            await withTaskGroup(of: CategoryResult.self) { group in
                for rule in rules {
                    group.addTask(priority: .utility) { Scanner.scan(rule: rule) }
                }
                for await result in group {
                    self.categories.append(result)
                    self.categories.sort { $0.totalBytes > $1.totalBytes }
                    self.scannedCount += 1
                    if result.rule.defaultOn {
                        for item in result.items { self.selection.insert(item.id) }
                    }
                }
            }
            self.scanning = false
        }
    }

    // MARK: - Clean

    func clean(tier: Tier) {
        guard !cleaning else { return }
        let items = selectedItems(tier)
        guard !items.isEmpty else { return }
        cleaning = true

        Task {
            let freeBefore = Scanner.volumeStats().importantFree
            var outcome: CleanOutcome
            if tier == .free {
                outcome = await Task.detached(priority: .userInitiated) { Cleaner.cleanFree(items: items) }.value
            } else {
                outcome = await Task.detached(priority: .userInitiated) { Cleaner.cleanAdmin(items: items) }.value
            }
            // ground truth: statfs delta where it's meaningful (docs/07)
            let freeAfter = Scanner.volumeStats().importantFree
            if freeAfter > freeBefore { outcome.freedBytes = freeAfter - freeBefore }

            self.lastOutcome = outcome
            self.cleaning = false
            if !outcome.cancelled { self.rescan(tier: tier) }
        }
    }

    /// System Data view: clean 🟢 + 🟠 selections in one flow — user-tier
    /// deletions first, then one authenticated admin batch (docs/05 §views).
    func cleanSystemData() {
        guard !cleaning else { return }
        let free = selectedItems(.free)
        let admin = selectedItems(.admin)
        guard !free.isEmpty || !admin.isEmpty else { return }
        cleaning = true

        Task {
            let before = Scanner.volumeStats().importantFree
            var out = CleanOutcome()
            if !free.isEmpty {
                out = await Task.detached(priority: .userInitiated) { Cleaner.cleanFree(items: free) }.value
            }
            if !admin.isEmpty {
                let a = await Task.detached(priority: .userInitiated) { Cleaner.cleanAdmin(items: admin) }.value
                out.okCount += a.okCount
                out.failCount += a.failCount
                out.failures += a.failures
                out.freedBytes += a.freedBytes
                out.cancelled = a.cancelled && free.isEmpty
            }
            let after = Scanner.volumeStats().importantFree
            if after > before { out.freedBytes = after - before }

            self.lastOutcome = out
            self.cleaning = false
            if !out.cancelled {
                self.rescan(tier: .free)
                self.rescan(tier: .admin)
            }
        }
    }

    /// Applications view: clean one app's cache attributions (user-tier).
    func cleanAppCache(_ app: AppInfo) {
        guard cleaningAppId == nil else { return }
        let paths = app.cacheCleanPaths
        guard !paths.isEmpty else { return }
        cleaningAppId = app.id

        Task {
            await Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
                for p in paths {
                    for child in (try? fm.contentsOfDirectory(atPath: p)) ?? [] {
                        try? fm.removeItem(atPath: "\(p)/\(child)")
                    }
                }
            }.value
            let updated = await Task.detached(priority: .utility) { AppScanner.resize(app) }.value
            if let idx = self.apps.firstIndex(where: { $0.id == app.id }) {
                self.apps[idx] = updated
            }
            self.apps.sort { $0.totalBytes > $1.totalBytes }
            self.cleaningAppId = nil
            // caches shown in the Free tier may overlap — refresh it
            self.rescan(tier: .free)
        }
    }

    private func rescan(tier: Tier) {
        let affected = categories(for: tier).map(\.rule)
        Task {
            self.stats = Scanner.volumeStats()
            await withTaskGroup(of: CategoryResult.self) { group in
                for rule in affected {
                    group.addTask(priority: .utility) { Scanner.scan(rule: rule) }
                }
                for await result in group {
                    if let idx = self.categories.firstIndex(where: { $0.id == result.id }) {
                        // drop selections for vanished items
                        let gone = Set(self.categories[idx].items.map(\.id))
                            .subtracting(result.items.map(\.id))
                        gone.forEach { self.selection.remove($0) }
                        self.categories[idx] = result
                    }
                }
            }
            self.categories.sort { $0.totalBytes > $1.totalBytes }
        }
    }
}
