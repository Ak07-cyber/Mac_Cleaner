# 03 — Architecture (Fedora)

Same two-process, least-privilege shape as macOS
([../docs/03](../docs/03-architecture.md)); this doc covers the Linux
realization and the places where the platforms genuinely differ.

## Process topology

```
┌───────────────────────────────────────────────────────────────────────┐
│ fedora-cleaner — GTK4/libadwaita app, runs as the user                │
│                                                                       │
│  UI (blueprint/composite templates)                                   │
│   └─ ViewModels (Rust, glib::Object properties)                       │
│       └─ ScanCoordinator (tokio tasks; UI updates via glib channels)  │
│           ├─ core-scan      traversal + sizing (own crate, no GTK)    │
│           ├─ rules-engine   catalog match → CleanableItem + tier      │
│           ├─ app-footprint  RPM + Flatpak inventory → per-app cost    │
│           ├─ integrations   CLI/JSON probes (dnf, flatpak, podman…)   │
│           └─ cleanup-exec   🟢 direct; 🟠 serialized to D-Bus         │
│  persistence: SQLite (rusqlite) — snapshots, audit, prefs             │
└──────────────────────────────┬────────────────────────────────────────┘
                               │ system D-Bus, org.fedoracleaner.Helper1
                               │ (zbus; polkit check per method call)
┌──────────────────────────────▼────────────────────────────────────────┐
│ fedora-cleaner-helperd — root D-Bus system service                    │
│  • systemd service, D-Bus activation, idle-exit 60 s                  │
│  • polkit: one action id per operation CLASS (see 08), auth_admin     │
│  • PathPolicy: compiled-in allow/deny roots; openat2(RESOLVE_BENEATH  │
│    | RESOLVE_NO_SYMLINKS | RESOLVE_NO_XDEV) — kernel-enforced         │
│  • wraps: journalctl --vacuum, dnf remove (kernels), tmpfiles purges, │
│    snapper/timeshift delete, system container prune, rpm-ostree cleanup│
│  • own append-only audit log under /var/log/fedora-cleaner/           │
│  • systemd hardening: ProtectHome=read-only? NO (must delete under    │
│    /var only → ReadWritePaths allowlist mirrors PathPolicy),          │
│    NoNewPrivileges, ProtectKernelModules, SystemCallFilter profile    │
└───────────────────────────────────────────────────────────────────────┘
```

### Differences from macOS worth internalizing

| Concern | macOS | Fedora |
|---------|-------|--------|
| Elevation | SMAppService helper + XPC, code-signature mutual auth | D-Bus system service + **polkit** per-method authorization |
| Caller verification | audit token → code signature | D-Bus sender uid/pid + polkit's authority decision; **no code-signing equivalent** → PathPolicy carries more weight |
| Read permissions | TCC/Full Disk Access dance | user can read most relevant paths; root service reads the rest (sizing of `/var/lib/*` is done by the service on request — see below) |
| "Undeletable" | SIP/sealed volume enforce 🔴 physically | 🔴 is **our policy only** — enforced independently in app AND service |
| Packaging trust | notarization | RPM signatures, COPR/distro provenance, `rpm -V` verifiability |

### Root-side scanning (Fedora-specific twist)

Some 🟠 locations are unreadable by the user (`/var/lib/docker`, other
users' trashes, parts of `/var/lib/flatpak/repo`). Rather than requiring
auth to *see* sizes (bad onboarding), the service exposes a read-only
`MeasurePaths(paths) → sizes` method with a **more permissive polkit action**
(`…measure`, `allow_active=yes` — no password for metadata, matching the
GNOME precedent that sizing isn't sensitive; revisit in security review
[13 Q4](13-risks-open-questions.md)). Measure shares the same PathPolicy
roots as deletion — the service will not even *stat* outside them.

## Module responsibilities (deltas from macOS)

### `core-scan`
Rust crate, no GTK deps. Traversal via `openat`/`fstatat`/`getdents64`
(raw, not `walkdir`, for fd-relative safety and speed), `st_blocks × 512`
sizing, hardlink dedup, `st_dev` boundary enforcement, btrfs
shared-extent/compression awareness. Full detail: [07-scan-engine.md](07-scan-engine.md).

### `rules-engine`
Same catalog schema as macOS (shared JSON schema doc, [10](10-data-model.md)).
Fedora-specific dynamic guards: file-in-use via `/proc/*/fd` scan fallback
to `fuser` semantics; "app running" via cgroup/process match for Flatpaks
(`flatpak ps`); kernel-rule guard that ALWAYS excludes `uname -r` (running)
and the newest installed fallback; ostree-variant guard that disables
rpm/dnf rules and enables rpm-ostree rules when `/run/ostree-booted` exists.

### `app-footprint`
Inventory sources: RPM database (via `rpm -qa --queryformat` or librpm
bindings), Flatpak installations (system + user), plus `~/.local/share/
applications` strays. Attribution: RPM file lists give exact ownership for
binaries; caches/data attributed via XDG conventions (`~/.cache/<app>`,
`~/.config/<app>`, `~/.local/share/<app>`, `~/.var/app/<flatpak-id>`).
Orphan detection: XDG dirs with no matching installed RPM/Flatpak.

### `integrations`
All CLI probes with JSON output where available, hard timeouts, no shell:
`journalctl --disk-usage`, `dnf repoquery --installonly`, `flatpak list
--columns`, `podman system df --format json`, `docker system df`,
`snapper --jsonout list`, `timeshift --list`, `rpm-ostree status --json`.
Each degrades to plain directory rules when the tool is absent
(same philosophy as macOS).

### `cleanup-exec`
🟢 strategies: `gio trash` semantics via the Trash spec (user files),
direct unlink for regenerable caches, tool-mediated (`flatpak`, `podman`)
for store-managed content. 🟠: serialize plan → D-Bus → progress signals
back. Always: pre-flight re-stat, post-flight `statvfs` delta as ground
truth, audit intent-then-outcome.

## Concurrency model

Rust: `tokio` for scan orchestration and CLI probes; scan workers are a
bounded rayon-style pool (I/O-bound, ~2× cores, measured). UI thread is
GTK's main loop; all cross-thread traffic through `async-channel` into a
single main-context receiver coalescing at ≤ 10 Hz. Service side: zbus
async, one in-flight plan at a time (serialized executor — concurrent root
deletions have no upside and complicate audit).

## Error-handling philosophy

Identical to macOS: unreadable paths are data ("N paths unreadable — the
admin service can measure them"), per-item deletion errors never abort a
batch, absent tools hide their sections. One Fedora addition: SELinux
denials on the service are surfaced explicitly ("AVC denial — see
journalctl") rather than as generic failures, because mislabeled policy is
a real deployment failure mode we must debug in the field ([11](11-security-privacy.md)).
