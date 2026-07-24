import Foundation

// Sizing + scanning (docs/07-scan-engine.md, simplified v0.1: targeted catalog
// scan with allocated-block sizing; full-disk fts traversal comes later).

enum Scanner {

    // MARK: - Allocated (physical) size of a file tree

    static func allocatedSize(of path: String) -> (bytes: Int64, files: Int, denied: Bool) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return (0, 0, false) }

        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
        ]

        if !isDir.boolValue {
            let v = try? url.resourceValues(forKeys: keys)
            let b = Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
            return (b, 1, false)
        }

        // Readability probe so we can surface TCC/permission walls honestly.
        var denied = false
        if fm.isReadableFile(atPath: path) == false { denied = true }
        else if (try? fm.contentsOfDirectory(atPath: path)) == nil { denied = true }

        var total: Int64 = 0
        var count = 0
        guard let en = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, _ in true }   // permission holes are data, not failures
        ) else { return (0, 0, denied) }

        for case let f as URL in en {
            guard let v = try? f.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            count += 1
        }
        return (total, count, denied)
    }

    static func logicalSize(of path: String) -> Int64 {
        let v = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.fileSizeKey])
        return Int64(v?.fileSize ?? 0)
    }

    // MARK: - Rule scanning

    static func scan(rule: Rule) -> CategoryResult {
        var result = CategoryResult(rule: rule)

        if rule.strategy == .adminTMSnapshots {
            result.items = tmSnapshots()
            result.scanned = true
            return result
        }

        let fm = FileManager.default
        switch rule.granularity {
        case .children:
            for root in rule.paths {
                guard fm.fileExists(atPath: root) else { continue }
                guard let children = try? fm.contentsOfDirectory(atPath: root) else {
                    result.accessDenied = true
                    continue
                }
                for child in children where child != ".DS_Store" {
                    let p = "\(root)/\(child)"
                    let (b, n, _) = allocatedSize(of: p)
                    if b > 0 {
                        result.items.append(ScannedItem(id: p, name: child, path: p, bytes: b, files: n))
                    }
                }
            }
        case .wholeDir:
            for root in rule.paths {
                guard fm.fileExists(atPath: root) else { continue }
                let (b, n, denied) = allocatedSize(of: root)
                if denied { result.accessDenied = true }
                if b > 0 {
                    let name = (root as NSString).lastPathComponent
                    result.items.append(ScannedItem(id: root, name: prettyName(root, fallback: name), path: root, bytes: b, files: n))
                }
            }
        }

        result.items.sort { $0.bytes > $1.bytes }
        result.scanned = true
        return result
    }

    private static func prettyName(_ path: String, fallback: String) -> String {
        // "…/Application Support/Code/Cache" → "Code — Cache"
        let comps = path.split(separator: "/").map(String.init)
        if let i = comps.firstIndex(of: "Application Support"), i + 1 < comps.count {
            let app = comps[i + 1]
            let tail = comps.suffix(from: i + 2).joined(separator: "/")
            return tail.isEmpty ? app : "\(app) — \(tail)"
        }
        return fallback
    }

    // MARK: - Time Machine local snapshots

    static func tmSnapshots() -> [ScannedItem] {
        guard let out = runTool("/usr/bin/tmutil", ["listlocalsnapshots", "/"]) else { return [] }
        var items: [ScannedItem] = []
        for line in out.split(separator: "\n") {
            let s = String(line)
            guard s.hasPrefix("com.apple.TimeMachine.") else { continue }
            // com.apple.TimeMachine.2026-07-24-211358.local → date token
            let date = s.replacingOccurrences(of: "com.apple.TimeMachine.", with: "")
                        .replacingOccurrences(of: ".local", with: "")
            items.append(ScannedItem(id: s, name: "Snapshot \(date)", path: date, bytes: 0, files: 0, sizeKnown: false))
        }
        return items
    }

    // MARK: - Volume stats (statfs; per-volume used like df)

    static func volumeStats() -> VolumeStats {
        var v = VolumeStats()

        // Per-volume Used via df -k (statfs f_bfree is container-wide on some
        // APFS configurations and wildly over-reports per-volume usage).
        func dfInfo(_ path: String) -> (total: Int64, used: Int64)? {
            guard let out = runTool("/bin/df", ["-k", path]),
                  let line = out.split(separator: "\n").dropFirst().first else { return nil }
            let cols = line.split(separator: " ", omittingEmptySubsequences: true)
            guard cols.count >= 4,
                  let totalK = Int64(cols[1]), let usedK = Int64(cols[2]) else { return nil }
            return (totalK * 1024, usedK * 1024)
        }

        if let root = dfInfo("/") {
            v.containerTotal = root.total
            v.systemUsed = root.used
        }
        if let data = dfInfo("/System/Volumes/Data") {
            v.dataUsed = data.used
        }
        let dataURL = URL(fileURLWithPath: "/System/Volumes/Data")
        if let rv = try? dataURL.resourceValues(forKeys: [
            .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]) {
            v.free = Int64(rv.volumeAvailableCapacity ?? 0)
            v.importantFree = rv.volumeAvailableCapacityForImportantUsage ?? 0
        }
        if v.free == 0 { v.free = max(0, v.containerTotal - v.systemUsed - v.dataUsed) }
        return v
    }

    // MARK: - Essential rows (docs/06 §D — display only, never deletable)

    static func essentialRows(stats: VolumeStats) -> [EssentialRow] {
        var rows: [EssentialRow] = []
        let fm = FileManager.default

        rows.append(EssentialRow(
            id: "sealed", name: "macOS — Sealed System Volume",
            detail: "The cryptographically signed, read-only operating system.",
            bytes: stats.systemUsed,
            why: "Physically undeletable even with your password. Verified at boot; modifying it would stop your Mac from starting. Note: this is NOT the “System Data” from Storage Settings — that bucket is mostly caches and containers, and its cleanable parts are in the System Data tab."))

        // Swap / VM files
        var vmBytes: Int64 = 0
        if let vm = try? fm.contentsOfDirectory(atPath: "/private/var/vm") {
            for f in vm {
                var st = stat()
                if stat("/private/var/vm/\(f)", &st) == 0 {
                    vmBytes += Int64(st.st_blocks) * 512
                }
            }
        }
        rows.append(EssentialRow(
            id: "swap", name: "Swap & Sleep Image",
            detail: "Virtual memory files in /private/var/vm.",
            bytes: vmBytes > 0 ? vmBytes : nil,
            why: "macOS manages these automatically — they shrink and grow with memory pressure. Deleting them breaks sleep/wake and paging."))

        rows.append(EssentialRow(
            id: "purgeable", name: "Purgeable Space",
            detail: "Data macOS will free automatically the moment space is needed.",
            bytes: stats.purgeable,
            why: "Already reclaimable by the system on demand — cleaning it manually is unnecessary and unsupported."))

        // Docker.raw — sparse-file awareness demo (docs/06 §B1)
        let dockerRaw = "\(Catalog.home)/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"
        if fm.fileExists(atPath: dockerRaw) {
            let (alloc, _, _) = allocatedSize(of: dockerRaw)
            let logical = logicalSize(of: dockerRaw)
            rows.append(EssentialRow(
                id: "docker", name: "Docker Disk Image",
                detail: "Claims \(fmtBytes(logical)) but actually occupies \(fmtBytes(alloc)) on disk (sparse file).",
                bytes: alloc,
                why: "Holds all your images, containers and volumes. Shrink it from inside Docker (docker system prune) — deleting the file would destroy all Docker data. In-app pruning arrives in a later version."))
        }

        return rows
    }

    // MARK: - small tool runner (no shell, args array, timeout)

    static func runTool(_ path: String, _ args: [String], timeout: TimeInterval = 20) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(timeout)
        while p.isRunning && Date() < deadline { usleep(50_000) }
        if p.isRunning { p.terminate(); return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard p.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
