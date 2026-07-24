# 10 — Data Model (Fedora)

Rust types in `cleanup-kit` (shared app ↔ helperd) and `core-scan`.
Everything crossing D-Bus is serde-JSON inside string args (schema-versioned)
— zbus native types only for scalars/signals, JSON for structured payloads
(keeps `Helper1` stable while payloads evolve).

## Core enums

```rust
enum SafetyTier { FreeToClean, RequiresAdmin, Essential }

enum EssentialKind { SystemIntegrity, OsManagedDynamic, UserCritical }
// SystemIntegrity: rpmdb, /usr, kernels-in-floor, ostree…
// OsManagedDynamic: active journal, zram/swap, selinux stores…
// UserCritical: documents, live volumes, VM images

enum DeletionStrategy {
    MoveToTrash,                 // XDG Trash spec (user files)
    RemoveDirect,                // regenerable caches
    Command(CommandKind),        // flatpak/podman/journalctl-user-side…
    HelperDelete,                // 🟠 raw paths under PathPolicy
    HelperMethod(HelperMethod),  // 🟠 wrapper: VacuumJournal, RemoveOldKernels,
}                                //    PruneContainers, FlatpakSystem,
                                 //    DeleteSnapshots, OstreeCleanup

enum GuardState { Clear, InUse{holder:String}, TooRecent{min_age_days:u32},
                  Demoted{reason:String} }
```

## Catalog rule (same schema family as macOS — divergences marked)

```rust
struct CleanupRule {
    id: String,                    // "dnf.cache", "flatpak.unused.system"
    category: RuleCategory,
    tier: SafetyTier,
    essential_kind: Option<EssentialKind>,   // required iff Essential
    paths: Vec<PathPattern>,       // $HOME/XDG expansion; per-user expansion
    exclusions: Vec<PathPattern>,
    granularity: Granularity,      // WholeDirectory | Children | FilesMatching
    min_age_days: Option<u32>,
    default_selected: bool,
    strategy: DeletionStrategy,
    requires_tool: Option<String>,     // "podman" → dormant if absent
    fedora_introduced: Option<u32>,    // 41       (vs macOS osIntroduced)
    fedora_deprecated: Option<u32>,
    variant: VariantScope,             // Any | TraditionalOnly | AtomicOnly  ← Fedora-specific
    filesystems: Option<Vec<FsKind>>,  // rule active only on e.g. Btrfs      ← Fedora-specific
    explain: Explanation,              // all four strings, schema-enforced
    wraps_command: Option<String>,     // "journalctl --vacuum-size=500M"     ← Fedora-specific (09 auditability)
}
```

`catalog.json` carries `schemaVersion` + `catalogVersion`; unknown fields
rejected; malformed catalog fails CI (build-phase validation test), never
runtime.

## Scan results

Structurally identical to macOS ([../docs/10](../docs/10-data-model.md)):
`ScanSnapshot` (volumes → here *filesystems* with fs-kind, subvol map,
snapshot list; tier totals; residual honesty line; access-denied list),
`CleanableItem` (physical + logical bytes, guard state, children), and:

```rust
struct AppFootprint {
    source: AppSource,             // Rpm{name} | Flatpak{id, installation} | Orphan
    name: String,
    install_bytes: u64,            // rpm size / flatpak deploy size — authoritative
    data_bytes: u64, cache_bytes: u64,
    attributions: Vec<PathAttribution>,   // confidence: Exact | Probable
    last_used: Option<SystemTime>, // .desktop atime heuristic / flatpak metadata
}

struct SnapshotInfo {              // Fedora-specific
    tool: SnapTool,                // Snapper | Timeshift | OstreeDeployment
    id: String, created: SystemTime, kind: String,   // timeline/pre-post/…
    exclusive_bytes: Option<u64>,  // None = "estimate unavailable" (never guess)
    protected: bool,               // running deployment, pinned, paired pre/post
}
```

## Cleanup plan (the D-Bus boundary)

```rust
struct CleanupPlan { plan_id: Uuid, app_version: String, entries: Vec<PlanEntry> }
struct PlanEntry  { item_id: String, rule_id: String,
                    payload: EntryPayload,      // Paths(Vec<PathBuf>) | Method(HelperMethod, args)
                    expected_bytes: u64 }
struct PlanVerdict { allowed: Vec<PlanEntry>, denied: Vec<(PlanEntry, String)> }
struct CleanupResult { freed_bytes_actual: u64,  // statvfs delta — ground truth
                       per_entry: Vec<EntryOutcome> }
```

Helper re-derives everything ([08](08-privileged-operations.md)); unknown
`rule_id` ⇒ denied; wrapper methods carry no paths at all.

## Persistence (SQLite, rusqlite)

Same tables and retention as macOS: `scan_snapshots` (aggregates only, 24
kept), `snapshot_tier_totals`/`categories` (trends), `audit_log` (forever,
exportable), `prefs`. DB at `~/.local/share/fedora-cleaner/`. Service keeps
its own root-owned append-only log at `/var/log/fedora-cleaner/audit.log`;
History merges and flags divergence.

## Invariants (asserted debug, tested CI — inherited plus Fedora additions)

1. `Essential` ⇒ no reachable strategy; PathPolicy denylist covers every
   Essential path family (cross-checked by a test that walks the catalog).
2. Tier totals + residual + snapshot-exclusive + fs-overhead ≈ statvfs used (±2%).
3. Kernel rules can never produce a plan where kept-kernels < 2 (running +
   fallback) — enforced app-side AND service-side.
4. Atomic variant ⇒ no dnf-family entries in any plan (and vice versa).
5. Audit rows written before attempt (intent), updated with outcome.
6. Every rule with `strategy: HelperDelete` has paths ⊆ some allowlist root
   (catalog validated against a copy of PathPolicy at build time — the two
   can never drift apart silently).
