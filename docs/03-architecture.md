# 03 — Architecture

## Process topology

Two processes, strict separation of privilege:

```
┌─────────────────────────────────────────────────────────────────────┐
│ Mac Cleaner.app — runs as the logged-in user, NOT sandboxed         │
│ (needs Full Disk Access via TCC; see 11-security-privacy.md)        │
│                                                                     │
│  ┌──────────┐   ┌────────────┐   ┌──────────────────────────────┐   │
│  │  SwiftUI │──▶│ ViewModels │──▶│        ScanCoordinator       │   │
│  │  Views   │◀──│ (@Observable)│◀│  orchestrates all scanning   │   │
│  └──────────┘   └────────────┘   └──────┬───────────────────────┘   │
│                                         │                           │
│        ┌────────────────┬───────────────┼──────────────────┐        │
│        ▼                ▼               ▼                  ▼        │
│  ┌──────────┐   ┌──────────────┐  ┌───────────┐   ┌─────────────┐   │
│  │ CoreScan │   │ RulesEngine  │  │ AppFootprint│ │ Integrations│   │
│  │ traversal│   │ catalog →    │  │ per-app     │ │ docker/tmutil│  │
│  │ + sizing │   │ items+tiers  │  │ attribution │ │ /brew/xcrun │   │
│  └──────────┘   └──────────────┘  └───────────┘   └─────────────┘   │
│        │                │               │                  │        │
│        └────────────────┴───────┬───────┴──────────────────┘        │
│                                 ▼                                   │
│                    ┌────────────────────────┐   ┌───────────────┐   │
│                    │    CleanupExecutor     │   │  Persistence  │   │
│                    │ 🟢 user-tier deletes   │   │ scan snapshots│   │
│                    │ 🟠 forwards via XPC ───┼─┐ │ audit log     │   │
│                    └────────────────────────┘ │ │ (SQLite)      │   │
│                                               │ └───────────────┘   │
└───────────────────────────────────────────────┼─────────────────────┘
                                                │ NSXPCConnection
                                                │ (code-signing req.
                                                │  enforced both ways)
┌───────────────────────────────────────────────▼─────────────────────┐
│ com.<team>.maccleaner.helper — root LaunchDaemon via SMAppService   │
│  • dormant until an XPC call arrives; exits when idle               │
│  • PathPolicy: compiled-in allowlist/denylist — rejects anything    │
│    outside known admin-cleanable locations (see 08)                 │
│  • operations: delete(paths), thinSnapshots(), purgeSystemCaches()  │
│  • writes its own audit log; never reads user data                  │
└─────────────────────────────────────────────────────────────────────┘
```

### Why this shape

- **Two processes, not one**: root power is confined to a ~200 KB helper with
  a tiny, auditable surface. The UI process never runs as root. This is the
  canonical Apple-blessed pattern (`SMAppService.daemon`, macOS 13+).
- **Not sandboxed**: a whole-disk cleaner must enumerate arbitrary paths and
  delete user-selected files; the App Sandbox forbids both in practice.
  Consequence: Developer ID distribution + notarization, and we earn trust via
  transparency instead ([11](11-security-privacy.md)).
- **Catalog as data**: junk locations change with every macOS/Xcode/Docker
  release. Rules are declarative resources ([10](10-data-model.md)) so updates
  are a data change, shippable without touching engine logic.

## Module responsibilities

### `CoreScan` (Swift package, no UI deps)
- Parallel directory traversal (`fts_open`/`fts_read` C API wrapped in Swift —
  measurably faster than `FileManager.enumerator` at millions of nodes).
- **APFS-aware sizing**: physical usage from `st_blocks × 512`, not
  `st_size`; detects sparse files (Docker.raw!); flags likely APFS clones
  (`st_flags & SF_DATALESS`, clone detection via `F_LOG2PHYS` sampling is
  best-effort); never double-counts hard links (tracks inode set per device).
- Volume stats via `URL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, …])`
  — the same purgeable-aware numbers Finder shows.
- Emits a stream of `FileNode` events consumed by ScanCoordinator; cancellable;
  progress-reporting. Details and perf budget: [07-scan-engine.md](07-scan-engine.md).

### `RulesEngine`
- Loads the **catalog** (bundled JSON rules, [06](06-cleanable-locations-catalog.md))
  and matches scan results against it → produces `CleanableItem`s, each with a
  safety tier, human explanation, regeneration note, and deletion strategy.
- Applies dynamic guards that can *demote* an item to a safer tier at runtime:
  file in use (open file-descriptor check), app currently running (NSWorkspace),
  item younger than rule's `minAgeDays`, path is a symlink pointing outside the
  rule's root.
- Anything on disk **not** matched by any rule and not user-content is grouped
  into "Unrecognized" — shown for transparency, never auto-selected.

### `AppFootprint`
- Builds true per-app cost: `.app` bundle + `~/Library/Application Support/*`
  + `~/Library/Caches/<bundle-id>` + `~/Library/Containers/<bundle-id>` +
  `Group Containers` + `Saved Application State` + logs + preferences.
- Matching by bundle identifier first, vendor-name heuristics second (flagged
  as "probable" in UI when heuristic).
- Detects **orphans**: support/cache/container directories whose owning bundle
  id no longer resolves to an installed app → candidate leftovers (🟢 tier,
  but never default-selected, since the user may reinstall).

### `Integrations` (each optional; degrade gracefully if tool absent)
- **Docker**: reads `Docker.raw`/`Docker.qcow2` allocated-vs-actual size
  directly; shells out to `docker system df --format json` and
  `docker image ls` for the image/container/volume/build-cache breakdown;
  reclaim actions run `docker system prune` variants **only with per-class
  user consent**. Works with Docker Desktop, OrbStack, Colima layouts.
- **Time Machine**: `tmutil listlocalsnapshots /` to enumerate; deletion goes
  through the helper (`tmutil deletelocalsnapshots`) in the 🟠 tier.
- **Xcode**: `xcrun simctl list devices --json` to distinguish available vs
  unavailable simulators; DerivedData/Archives/DeviceSupport handled as plain
  catalog rules.
- **Homebrew**: `brew cleanup --dry-run` parsing for an accurate "brew junk"
  number; cache dir also covered by a plain rule as fallback.

### `CleanupExecutor`
- Single choke-point for all mutations. Input: a `CleanupPlan` (list of
  `CleanableItem` + chosen strategy). Never constructs paths itself — only
  consumes what RulesEngine produced.
- 🟢 tier: executes in-process. Strategy order of preference:
  `FileManager.trashItem` (undoable) → direct `removeItem` (only for
  regenerable caches where Trash round-trip is pointless churn, e.g. 40 000
  cache files) → command-based (e.g. `docker … prune`).
- 🟠 tier: serializes the plan, sends over XPC to the helper, relays progress.
- Always: pre-flight re-stat (size may have changed since scan), post-flight
  verification, append to audit log, emit freed-bytes delta to UI.

### `Persistence` (SQLite via GRDB or raw `SQLite3` — decide in Phase 1)
- Scan snapshots (for "what changed since last week" trend and instant relaunch UI).
- Audit log of every deletion: timestamp, path, size, tier, strategy, outcome.
- User preferences (excluded paths, dismissed suggestions).
- No user file *contents* ever stored. DB lives in `~/Library/Application Support/MacCleaner/`.

## Key data flow: a full scan

1. User hits **Scan**. ScanCoordinator snapshots volume stats, then launches in
   parallel: CoreScan traversal tasks (user domain, system domain, per-volume),
   AppFootprint enumeration, and Integrations probes.
2. CoreScan streams sized nodes → RulesEngine matches incrementally → UI's
   three tier buckets fill *live* (perceived speed; no spinner-then-dump).
3. On completion: totals reconciled against volume stats; the residual
   unattributed delta is shown honestly as "Unindexed / other" rather than
   hidden ([07](07-scan-engine.md) §Reconciliation).
4. Snapshot persisted. Home screen shows the three tiers with per-tier totals.

## Key data flow: an admin-tier clean

1. User selects 🟠 items → **Clean** → OS authentication (Touch ID / password)
   via the helper-install consent (first time) then per-operation confirmation
   sheet listing exact paths and sizes.
2. CleanupExecutor sends `CleanupPlan` over XPC. Helper: verifies caller's
   code-signing identity → validates every path against PathPolicy → re-stats
   → deletes → streams progress + result back. Full detail and threat model:
   [08-privileged-operations.md](08-privileged-operations.md).

## Concurrency model

Swift 6 strict concurrency. CoreScan runs on a cooperative pool with a bounded
worker count (≈ `activeProcessorCount`, I/O-bound so slight oversubscription is
fine); traversal is work-stealing over directory subtrees. UI updates batched
(≤ 10 Hz) through a single `@MainActor` aggregation point — never per-file.
All cross-module types are `Sendable`; XPC payloads are `Codable` structs.

## Error-handling philosophy

- Scan errors (EPERM on a TCC-protected dir, vanished file) are *data*, not
  failures: recorded per-subtree, surfaced as "N locations unreadable — grant
  Full Disk Access to include them", never abort a scan.
- Deletion errors are per-item: one locked file must not fail a 5 000-file
  cleanup; result sheet lists successes, skips, and failures separately.
- Helper unavailable / user declined install → 🟠 tier stays visible with an
  "Enable admin cleaning" call-to-action; nothing else degrades.
