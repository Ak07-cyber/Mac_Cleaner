# 10 — Data Model

Shared vocabulary for all modules. Types live in `CleanupKit` (app + helper)
and `CoreScan`; everything crossing a boundary is `Codable & Sendable`.

## Core enums

```swift
enum SafetyTier: String, Codable { case freeToClean, requiresAdmin, essential }

enum EssentialKind: String, Codable {      // 🔴 sub-classes (05)
    case osProtected, osManagedDynamic, userCritical
}

enum DeletionStrategy: Codable {
    case moveToTrash                        // undoable; default for user-visible files
    case removeDirect                       // regenerable caches; skips Trash churn
    case command(CommandKind)               // docker/simctl/tmutil/brew mediated
    case helperDelete                       // 🟠 via PathPolicy'd helper
    case helperCommand(HelperCommandKind)   // 🟠 tmutil thin, log purge
}

enum ItemGuardState: Codable {              // runtime guards (05 §pipeline)
    case clear
    case inUse(app: String?)                // excluded from default selection
    case tooRecent(minAgeDays: Int)
    case demoted(reason: String)            // e.g. symlink escape → dropped/demoted
}
```

## Catalog rule (bundled `catalog.json`, schema-versioned)

```swift
struct CleanupRule: Codable {
    let id: String                  // "xcode.derivedData" — stable, audit-log key
    let category: RuleCategory      // caches, logs, devDocker, devXcode, trash…
    let tier: SafetyTier
    let essentialKind: EssentialKind?      // required iff tier == .essential
    let paths: [PathPattern]        // glob-ish, ~ expansion, per-user expansion
    let exclusions: [PathPattern]
    let granularity: Granularity    // .wholeDirectory | .children | .filesMatching
    let minAgeDays: Int?
    let defaultSelected: Bool
    let strategy: DeletionStrategy
    let requiresTool: String?       // "docker" → rule dormant if tool absent
    let osIntroduced: String?       // "14.0"; osDeprecated analogous
    let explain: Explanation        // ALL FOUR required (05) — schema-enforced
}

struct Explanation: Codable {
    let whatItIs: String
    let whyThisTier: String
    let afterDeletion: String
    let sizingNote: String?
}
```

Schema rules: unknown fields rejected (typo safety); `catalog.json` carries
`schemaVersion` + `catalogVersion`; a malformed rule fails CI, not runtime
(catalog validated by a build-phase test).

## Scan results

```swift
struct ScanSnapshot: Codable {
    let id: UUID
    let startedAt: Date; let duration: TimeInterval
    let volumes: [VolumeStats]              // statfs + purgeable + snapshot overhead
    let tierTotals: [SafetyTier: Int64]
    let residualBytes: Int64                // "Other/unindexed" honesty line (07)
    let items: [CleanableItem]
    let appFootprints: [AppFootprint]
    let largeFiles: [FileRef]               // ≥ 50 MB
    let accessDenied: [String]              // TCC/permission gaps surfaced in UI
}

struct CleanableItem: Codable, Identifiable {
    let id: String                          // ruleID + stable path hash
    let ruleID: String
    let rootPath: String
    let physicalBytes: Int64; let logicalBytes: Int64   // diverge → sparse badge
    let fileCount: Int
    let newestModified: Date?
    let guardState: ItemGuardState
    let children: [CleanableItem]?          // granularity == .children (per-app cache dirs)
}

struct AppFootprint: Codable {
    let bundleID: String; let name: String; let bundlePath: String?  // nil → orphan
    let bundleBytes: Int64; let dataBytes: Int64; let cacheBytes: Int64
    let attributions: [PathAttribution]     // path, bytes, confidence(.exact/.probable)
    let lastUsed: Date?
    let isOrphan: Bool
}
```

## Cleanup types (the XPC boundary — keep minimal & versioned)

```swift
struct CleanupPlan: Codable {
    let planID: UUID
    let appVersion: String                  // helper checks min version (08)
    let entries: [PlanEntry]                // (itemID, ruleID, path, expectedBytes, strategy)
}
struct PlanVerdict: Codable {               // helper's validatePlan output
    let allowed: [PlanEntry]
    let denied: [(PlanEntry, reason: String)]
}
struct CleanupProgress: Codable { let entryID: String; let state: EntryState }  // running/done(freed:)/skipped(why)/failed(why)
struct CleanupResult: Codable {
    let freedBytesActual: Int64             // statfs delta — ground truth (09)
    let perEntry: [EntryOutcome]
}
```

## Persistence (SQLite)

Tables (aggregates only — never file contents, never full file listings):

| Table | Contents | Retention |
|-------|----------|-----------|
| `scan_snapshots` | ScanSnapshot minus `items` detail below the UI floor | last 24 snapshots |
| `snapshot_tier_totals` / `snapshot_categories` | for trend charts | with snapshot |
| `audit_log` | one row per deleted entry: ts, ruleID, path, bytes, strategy, outcome, tier | forever (it's tiny; user can export/clear) |
| `prefs` | excluded paths, dismissed suggestions, opt-in memory (e.g. "user enabled browser-cache cleaning") | forever |

The helper keeps its **own** append-only audit file at
`/Library/Application Support/MacCleaner/helper-audit.log` (root-owned) —
the app merges both views in History. Discrepancy between the two logs is
itself a red flag worth surfacing.

## Invariants (asserted in debug, tested in CI)

1. Every `CleanableItem.tier == .essential` ⇒ no `DeletionStrategy` reachable.
2. `Σ tierTotals + residual + purgeable + sealed ≈ statfs.used` (±2%).
3. An item's `physicalBytes ≤ logicalBytes` may be false (metadata), but
   `physicalBytes` must equal re-stat at delete time within tolerance or the
   entry is re-verified before deletion.
4. `CleanupPlan` entries always reference a live `ruleID` known to *both*
   sides; unknown ruleID ⇒ helper denies.
5. Audit rows are written **before** deletion attempt (intent) and updated
   with outcome — a crash mid-clean leaves evidence, not mystery.
