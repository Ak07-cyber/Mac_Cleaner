# 07 — Scan Engine (CoreScan)

## Requirements

1. **Accurate**: physical (allocated-block) sizes, APFS-aware; totals must
   reconcile with `statfs` volume numbers to within ~2%.
2. **Fast**: full scan of ~1.5 M files in < 60 s cold, < 20 s warm, on an
   M-series laptop, without making the machine feel busy.
3. **Bounded memory**: < 150 MB working set regardless of file count.
4. **Streaming & cancellable**: UI fills as results arrive; Stop works
   instantly.
5. **Honest about gaps**: unreadable paths (TCC, permissions) are reported,
   not silently skipped.

## Traversal design

- Wrap `fts_open`/`fts_read`/`fts_close` (with `FTS_PHYSICAL | FTS_XDEV |
  FTS_NOCHDIR`) in a Swift `Sequence`. `FTS_PHYSICAL`: never follow symlinks.
  `FTS_XDEV`: never cross device boundaries — each volume is scanned as its own
  root, so firmlinks/mounts can't cause double-counting or runaway descents
  into network mounts.
- **Work distribution**: top-level partition by scan root (user domain roots,
  Data-volume system roots, per extra volume). Within a root, a work-stealing
  queue of subdirectory subtrees keeps ~`activeProcessorCount` workers busy.
  I/O-bound: modest oversubscription (×1.5) measured, not assumed — tune in
  Phase 1 with signpost traces.
- **QoS**: `.utility`; drop to `.background` when thermal pressure notified
  (`ProcessInfo.thermalStateDidChangeNotification`).

### What we deliberately do NOT traverse

- Inside `.photoslibrary` / `.musiclibrary` / other library bundles → sized as
  one opaque item (privacy + they must be managed by their owning app).
- Network/external volumes unless user opts in per-volume.
- `~/Library/CloudStorage/*` dataless files — see sizing; enumerating forces
  no downloads, but we must not *open* them.
- The read-only system snapshot mount (`/`) beyond stat-ing the roots — the
  sealed volume is reported as one 🔴 line using `statfs` math, not crawled.

## Sizing rules (the correctness core)

| Concern | Rule |
|---------|------|
| Physical vs logical | Report `st_blocks × 512` (allocated). Show logical (`st_size`) as secondary when they diverge wildly (sparse files: Docker.raw, VM disks) |
| Hard links | Count an inode once per scan: per-device concurrent set of `(st_dev, st_ino)` for `st_nlink > 1` files only (cheap: >99% of files have nlink==1) |
| APFS clones | Two clones share extents; deleting one frees ~nothing. Full clone detection isn't practical userspace-wide; mitigation: per-directory totals get a "shared-extents possible" flag for known cloners (Photos, Final Cut, `cp -c` outputs) and we never *promise* freed bytes — post-delete we report the **actual** `statfs` delta, which is the ground truth |
| Dataless / iCloud-evicted files | `URLResourceKey.ubiquitousItemDownloadingStatus` / `SF_DATALESS` → count 0 physical, badge "in iCloud"; **never trigger materialization** |
| Compressed files (HFS+/APFS transparent compression) | `st_blocks` already reflects on-disk truth — free correctness |
| Firmlinks | Scan `/System/Volumes/Data` as the writable root; the `/` view of the same dirs is skipped via `FTS_XDEV` (different device IDs) |
| Extended attributes / resource forks | Included in block counts on APFS; ignore explicitly elsewhere |

## Memory strategy

No per-file node retention. Each worker aggregates:

- **Directory rollups**: every directory gets `(physicalBytes, fileCount)`
  accumulated bottom-up; only directories ≥ 1 MB (configurable floor) are
  materialized into the result tree.
- **Individual files** are materialized only if: ≥ 50 MB (large-files list),
  or matched by a catalog rule that needs file granularity (e.g. `.dmg` in
  Downloads), or needed for per-app attribution.
- Result: even a 3 M-file disk yields a result tree of ~50–100 K nodes.
  Everything else exists only as rolled-up numbers. Drill-down below the floor
  re-scans that subtree on demand (fast — it's small by construction).

## Live progress & streaming

- Workers push `ScanEvent`s (`directoryFinished(rollup)`, `itemMatched(rule)`,
  `accessDenied(path)`, `progress(bytesSeen)`) into an `AsyncStream`.
- A single `@MainActor` aggregator coalesces to ≤ 10 UI updates/sec.
- Tier buckets on the home screen fill live; totals tick up. Perceived speed
  is a feature: first meaningful numbers < 3 s (user-domain caches scan first
  by priority order — biggest expected wins early).

## Reconciliation ("the numbers must add up")

After traversal:

```
statfs(volume).used
  = Σ scanned physical bytes
  + purgeable (volume resource keys)
  + snapshot overhead (diffs pinned by local snapshots)
  + sealed system (for the boot volume group)
  + residual  ← MUST be small; shown as "Other / unindexed"
```

If `residual > 5%` of used space we log a diagnostic breakdown; that residual
is our own bug-tracker for catalog/scanner gaps ([06](06-cleanable-locations-catalog.md)
§maintenance). This line is what makes us credible where Storage Settings
isn't — we *show* the remainder instead of pretending it doesn't exist.

## Per-app attribution (AppFootprint)

- App inventory: `/Applications`, `~/Applications`, `/System/Applications`
  (🔴), Homebrew casks dir, plus `NSWorkspace`/Launch Services lookup for
  stragglers.
- For each app bundle id `B`: attribute `~/Library/{Caches,Application
  Support,Containers,Group Containers,Logs,Preferences,Saved Application
  State,WebKit}/…B…` via exact-id match, then vendor-prefix match (marked
  "probable").
- Electron apps get the Chromium-cache sub-rules applied *within* their
  support dir so "Slack: 4.1 GB — of which 3.2 GB is cache 🟢".
- Output per app: bundle size + data size + cache size (cleanable part
  feeds tier 🟢) + badge if app unused > 90 days (`kMDItemLastUsedDate`).
- Reverse index (path → app) is what makes the per-app screen instant.

## Rescan & change tracking

- v1: manual rescan button + auto-rescan of affected subtrees after cleaning
  (cheap: we know exactly which roots changed).
- Persisted snapshots (per scan, aggregates only) enable the "System Data
  grew 12 GB since last month" insight — this trend line is Phase 3 but the
  snapshot schema supports it from day one ([10](10-data-model.md)).
- FSEvents-based incremental live updating: explicitly deferred (complexity
  vs. value); revisit Phase 4.

## Performance validation plan

- Signpost every stage; `xctrace` runs on: small SSD (256 GB, ~400 K files),
  dev machine (1 TB, ~2 M files), pathological fixture (10⁶ tiny files in
  deep nesting, hard-link farm, sparse-file zoo).
- CI perf test on fixture tree with regression threshold (±15%).
- The fixture zoo doubles as the sizing-correctness suite: known ground-truth
  layouts where expected physical bytes are computed at fixture-build time.
