# 04 — Tech Stack (Fedora)

## Decision summary

| Concern | Choice | Rejected & why |
|---------|--------|----------------|
| Language | **Rust** (edition 2024) | C (memory safety in a root service — no); Vala (ecosystem momentum); Python+GTK (scan perf, packaging weight, and a root helper in Python is a hard sell); Go (CGo+GTK friction) |
| UI | **GTK4 + libadwaita** (gtk4-rs), Blueprint for templates | Qt/Kirigami (GNOME is Fedora Workstation's face; KDE users still get a working app, just GNOME-styled); Electron/Tauri (size, premise); iced/egui (non-native look, a11y gaps) |
| Min target | **Fedora 41+** (dnf5 era; openat2 present since kernel 5.6 — everywhere) | older Fedoras EOL fast anyway; atomic variants of same releases supported |
| IPC / elevation | **zbus** (pure-Rust D-Bus) + **polkit** via `polkit` authority checks in the service | pkexec-spawned one-shots (no session persistence, worse UX, argv injection surface); sudo (not a UI story) |
| Privileged service | Rust daemon, systemd + D-Bus activation, idle exit | long-running root daemon (needless exposure) |
| Filesystem ops | `rustix` (openat2, statx, getdents) | libc raw (rustix is safer, same syscalls); `walkdir` (no fd-relative guarantees) |
| Persistence | SQLite via `rusqlite` (bundled sqlite off — link system lib) | flat files (audit queryability), sled/etc (maturity) |
| Catalog | same JSON schema as macOS bank ([10](10-data-model.md)) | — |
| Packaging | **RPM**, distributed via **COPR** first, aim for official Fedora repo later; the service+polkit policy+D-Bus config install as RPM `%files` | Flatpak for the cleaner itself (sandbox can't ship a system service; `filesystem=host` cleaner is a contradiction); AppImage (no service story); crates.io/cargo-install (no polkit/systemd integration) |
| Updates | dnf handles it (that's the point of RPM) — zero updater code | — |
| CI | GitHub Actions + Fedora containers (rawhide + N + N-1), `mock` builds, installed-size gate | — |

## Size budget (hard limit: 10 MB installed)

GTK4/libadwaita/glib are system libraries on every Fedora desktop — they
cost us nothing. Our own payload:

| Component | Budget |
|-----------|--------|
| `fedora-cleaner` binary (release, LTO, stripped) | ≤ 6 MB |
| `fedora-cleaner-helperd` | ≤ 2 MB |
| catalog.json + polkit policy + D-Bus/systemd units + icons (SVG) | ≤ 1 MB |
| headroom | rest |

Enforcement: CI gate on `rpm -qi` installed-size. Tactics: `opt-level="s"`
where hot paths allow, `panic=abort`, no heavyweight crate trees (clap-mini
or hand-rolled args; no serde alternatives duplication; audit `cargo bloat`
each release).

## Memory / CPU budget

Same philosophy as macOS: < 150 MB working set at 2 M files via directory
rollups (no per-file retention); scan at `SCHED_BATCH`-ish niceness
(`ionice` class best-effort/7, nice 10); thermal/battery: back off when
`power-profiles-daemon` reports power-saver.

## System interfaces we rely on

- `openat2(2)` with `RESOLVE_BENEATH | RESOLVE_NO_SYMLINKS | RESOLVE_NO_XDEV`
  — kernel-enforced path confinement for the service (this is *better* than
  what macOS gives us; use it everywhere deletion happens).
- `statx(2)` (`STATX_BLOCKS`), `getdents64`, `statvfs`.
- btrfs: `BTRFS_IOC_INO_LOOKUP`/`FIEMAP` sampling for shared-extent
  heuristics; `compsize`-style logic in-process ([07](07-scan-engine.md)).
- D-Bus: system bus for helper; session bus for
  `org.freedesktop.FileManager1` (Show in Files) and Trash via gio.
- polkit: `org.fedoracleaner.*` action vocabulary ([08](08-privileged-operations.md)).
- XDG: base dirs, Trash spec, `.desktop` for app inventory.

## External CLIs (never bundled; probed at runtime)

`journalctl`, `dnf`/`dnf5`, `rpm`, `flatpak`, `podman`, `docker`,
`snapper`, `timeshift`, `rpm-ostree`, `du` never (we are the du).
Absence ⇒ section hides or falls back to plain rules
([03 §integrations](03-architecture.md)).

## Testing

- Unit: rules-engine, sizing math, plan serialization (`cargo test`).
- **PathPolicy + openat2 confinement: adversarial suite** (symlink swap
  races, `..`, bind-mount escapes, unicode) — TDD, written before impl,
  mirrored from the macOS suite's case list.
- Fixture trees with reflinks (`cp --reflink=always`), hardlinks, sparse
  files, btrfs subvolume + snapshot layouts (loopback btrfs images in CI).
- Service contract tests against helperd running unprivileged in a mock
  polkit harness; SELinux policy tested in a Fedora VM (enforcing).
- UI: minimal — GTK snapshot tests where cheap; flows manually scripted.

## Repo layout (planned — separate repo from the macOS app)

```
fedora-cleaner/
├── fedora_docs/ → docs/            (this bank travels with the code)
├── Cargo.toml                      (workspace)
├── crates/
│   ├── core-scan/
│   ├── rules-engine/               (embeds catalog.json)
│   ├── app-footprint/
│   ├── integrations/
│   ├── cleanup-kit/                (plan types, D-Bus interface def, shared app↔service)
│   ├── app/                        (GTK4 UI)
│   └── helperd/
├── data/                           (polkit .policy, D-Bus .conf/.service, systemd unit, desktop file, icons)
├── packaging/fedora-cleaner.spec
└── tests/fixtures/
```
