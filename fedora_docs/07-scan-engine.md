# 07 — Scan Engine (Fedora)

Requirements identical in spirit to macOS ([../docs/07](../docs/07-scan-engine.md)):
accurate physical sizing, fast, bounded memory, streaming, honest about
gaps. This doc covers the Linux/btrfs realization.

## Traversal

- Raw fd-relative walk: `openat(O_DIRECTORY|O_NOFOLLOW)` + `getdents64` +
  `statx` per entry (`STATX_BLOCKS|STATX_MODE|STATX_UID|STATX_MTIME|STATX_INO`).
  No path re-resolution during descent — immune to symlink swaps by
  construction, same code shape the helper uses ([08](08-privileged-operations.md)).
- **Mount discipline**: parse `/proc/self/mountinfo` once; scan roots are
  real mounts (`/`, `/home`, `/boot`, user-opted external). Enforce
  `st_dev` stability within a root (bind mounts and crossings dropped);
  skip virtual filesystems (`proc`, `sysfs`, `tmpfs` — so `/tmp` and
  `/run` are excluded automatically and *labeled* as RAM-backed in UI),
  autofs, network mounts unless opted in.
- Btrfs subvolumes share `st_dev` semantics awkwardly (each subvol has its
  own device id in statx): treat subvolumes of the same filesystem UUID as
  one logical scan domain, but track subvol boundaries (needed for
  snapshot attribution).
- Parallelism: work-stealing subtree queue, ~2× cores workers (I/O-bound;
  tune with real NVMe measurements), niceness 10 + ionice best-effort 7.

## What we do not traverse

- `/proc`, `/sys`, `/dev`, `/run`, tmpfs mounts (RAM).
- `~/.local/share/Steam` *contents* below the app level — game dirs sized
  as opaque items (huge trees, no per-file value; shadercache/compatdata
  rules get targeted descents).
- Flatpak `repo/objects` and ostree `/ostree/repo` — sized as opaque items
  (content-addressed stores; per-file listing is meaningless and slow).
  Their *reclaimable* portion comes from the flatpak/ostree CLIs instead.
- Other users' homes (EACCES anyway) — surfaced as an aggregate via the
  service's `MeasurePaths` when the user engages the 🟠 tier.

## Sizing rules (btrfs makes or breaks credibility)

| Concern | Rule |
|---------|------|
| Physical vs logical | `statx.stx_blocks × 512` everywhere; logical shown secondary when divergent (sparse VM images, cores) |
| Transparent compression (zstd default on Fedora) | stx_blocks already reflects compressed on-disk size — free win over `du`-style tools; UI badges "compressed" when blocks ≪ size |
| Reflinks / `cp --reflink` / snapshots sharing extents | cannot be attributed per-file cheaply. Policy: per-directory "shared-extents likely" flag from FIEMAP sampling (shared flag on sampled extents); **never promise freed bytes**; post-delete report actual `statvfs` delta — ground truth, same rule as macOS |
| Hardlinks | dedupe by `(fs-uuid, stx_ino)` for `stx_nlink > 1` |
| Snapshot-pinned space | if btrfs qgroups enabled: per-snapshot exclusive bytes; else labeled estimate-unavailable. Never guessed |
| ext4/XFS installs | everything above degrades gracefully: no compression/reflink concerns (XFS reflink exists — FIEMAP path covers it), same block math |
| `statvfs` reconciliation | per filesystem: `used = Σscanned + metadata/overhead + snapshot-exclusive + residual`; residual > 5% logs a diagnostic; shown as "Other/unindexed" (the honesty line) |

## Memory strategy

Identical to macOS: directory rollups, materialize only ≥ 1 MB dirs +
catalog matches + ≥ 50 MB files; drill below the floor re-scans on demand.
Target < 150 MB at 2 M files.

## Streaming & progress

Workers → `async-channel` → single GTK main-context aggregator, coalesced
≤ 10 Hz. Priority order: `~/.cache` and container storage first (biggest
expected wins early), `/var` via service-measure when engaged, bulk `/home`
last. First meaningful numbers < 3 s.

## Per-app attribution

- Inventory: RPM db (name, files, installed size — exact), Flatpak list
  (app ids, sizes from `flatpak list --columns=size` + deploy dirs),
  desktop-file strays.
- Attribution: RPM file ownership is authoritative for `/usr` (also lets
  us mark `/usr` 🔴 with *proof*: "58 GB, 100% rpm-owned, verifiable with
  rpm -V"). XDG-convention matching for `~/.cache|config|local/share/<name>`
  (exact id → vendor-prefix → "probable" badge). Flatpaks: `~/.var/app/<id>`
  is exact by construction — nice property vs macOS.
- Orphans: XDG/`~/.var/app` dirs with no installed owner → leftovers list
  (🟢⬜, never default).

## Rescan & change tracking

Manual rescan + targeted rescan of cleaned roots (same as macOS). Snapshot
persistence enables trends. inotify/fanotify live-watch: deferred to
post-1.0 (fanotify FAN_REPORT_DFID_NAME needs CAP_SYS_ADMIN → would drag
the service into watching; not worth it for v1).

## Performance validation

Reference profiles: 256 GB SATA laptop (~500 K files, ext4), 1 TB NVMe dev
(~2 M files, btrfs+zstd), pathological fixture (10⁶ tiny files, hardlink
farm, reflink zoo on loopback btrfs). CI perf gate ±15%. Fixture zoo
doubles as sizing-correctness suite with computed ground truth
(including a compressed-extent case checked against `compsize`).
