import Foundation

// MARK: - Safety tiers (docs/05-safety-classification.md)

enum Tier: String, CaseIterable, Identifiable {
    case free       // 🟢 Free to Clean — user permissions suffice
    case admin      // 🟠 Requires Admin — same safety, root-owned
    case essential  // 🔴 Essential — locked, shown for transparency

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: return "Free to Clean"
        case .admin: return "Requires Admin"
        case .essential: return "Essential — Locked"
        }
    }
    var subtitle: String {
        switch self {
        case .free:
            return "Caches, logs and developer junk. Deleting these cannot break apps or macOS — they rebuild themselves."
        case .admin:
            return "System caches and logs owned by root. Same safety as above — the password is about permission, not risk."
        case .essential:
            return "macOS itself, swap memory and space the system manages automatically. Locked to keep your Mac working."
        }
    }
}

// MARK: - Rules (docs/06-cleanable-locations-catalog.md, simplified v0.1 catalog)

enum Granularity { case wholeDir, children }

enum Strategy {
    case removeContents   // delete contents, keep the root dir (caches, logs)
    case removeItem       // delete the item dir/file itself (DerivedData child, cache child)
    case trash            // move to Trash (user-visible files, undoable)
    case adminRemove      // via one authenticated shell call
    case adminTMSnapshots // tmutil deletelocalsnapshots
}

struct Explanation {
    let what: String
    let why: String
    let after: String
}

struct Rule: Identifiable {
    let id: String
    let name: String
    let icon: String            // SF Symbol
    let tier: Tier
    let paths: [String]         // absolute, already expanded
    let granularity: Granularity
    let strategy: Strategy
    let defaultOn: Bool
    let warning: String?        // extra caution line for opt-in items
    let explain: Explanation
}

// MARK: - Scan results

struct ScannedItem: Identifiable {
    let id: String              // path (or snapshot date)
    let name: String
    let path: String
    var bytes: Int64
    var files: Int
    var sizeKnown: Bool = true  // false for TM snapshots
}

struct CategoryResult: Identifiable {
    let rule: Rule
    var items: [ScannedItem] = []
    var accessDenied: Bool = false
    var scanned: Bool = false
    var id: String { rule.id }
    var totalBytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
}

// MARK: - Essential display rows (docs/06 §D)

struct EssentialRow: Identifiable {
    let id: String
    let name: String
    let detail: String
    let bytes: Int64?
    let why: String
}

// MARK: - Volume stats

struct VolumeStats {
    var containerTotal: Int64 = 0
    var free: Int64 = 0              // strict free
    var importantFree: Int64 = 0     // free incl. purgeable
    var dataUsed: Int64 = 0          // /System/Volumes/Data
    var systemUsed: Int64 = 0        // sealed / snapshot volume
    var purgeable: Int64 { max(0, importantFree - free) }
    var used: Int64 { max(0, containerTotal - free) }
}

// MARK: - File browser

struct FileEntry: Identifiable {
    let path: String
    let name: String
    let isDir: Bool
    var bytes: Int64?          // nil = still measuring (directories)
    var id: String { path }
}

// MARK: - Clean result

struct CleanOutcome {
    var freedBytes: Int64 = 0
    var okCount: Int = 0
    var failCount: Int = 0
    var failures: [String] = []
    var cancelled: Bool = false
}
