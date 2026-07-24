# 01 — Problem Statement (Fedora)

## The core problem

Fedora gives users even less storage guidance than macOS does. GNOME
Settings → Storage is a bare pie chart; `baobab` (Disk Usage Analyzer) shows
folder sizes but says nothing about what is *safe to delete*, and nothing
ships with a clean button. Meanwhile a Fedora system quietly accumulates
tens of GB of reclaimable data in places only experienced users know about.

## Where the disk actually goes on a Fedora machine

| Hidden consumer | Typical size | User-visible? |
|-----------------|--------------|---------------|
| journald logs (`/var/log/journal`) | 1–4 GB (default cap ~10% of disk) | no |
| DNF/libdnf5 package caches (`/var/cache/dnf`, `/var/cache/libdnf5`) | 1–6 GB | no |
| Old kernels (`/boot` + `/usr/lib/modules`) | 0.3–1 GB each × N kept | partially (boot menu) |
| Flatpak unused runtimes & old versions (`/var/lib/flatpak`, `~/.local/share/flatpak`) | 5–30 GB | no |
| Flatpak per-app data/cache (`~/.var/app/*/cache`) | 1–10 GB | no |
| Podman/Docker images, containers, volumes (`~/.local/share/containers`, `/var/lib/containers`, `/var/lib/docker`) | 10–100 GB on dev machines | no |
| systemd-coredump (`/var/lib/systemd/coredump`) | 0.5–5 GB | no |
| ABRT crash data (`/var/spool/abrt`, `/var/tmp/abrt`) | 0.5–5 GB | no |
| User caches (`~/.cache`: thumbnails, tracker3 index, mesa/GPU shader caches, browsers) | 2–20 GB | no |
| Dev caches: pip, npm/pnpm, cargo (`~/.cargo`), go modules, gradle/maven, ccache | 5–50 GB | no |
| Steam shader caches / Proton prefixes (`~/.local/share/Steam`) | 5–40 GB | no |
| Btrfs snapshots (snapper/Timeshift, if enabled) pinning deleted data | unbounded | no |
| `/var/tmp` leftovers | 0.5–5 GB | no |
| Trash (`~/.local/share/Trash`, per-volume `.Trash-1000`) | varies | partially |

A developer's Fedora Workstation routinely hides 50–150 GB across these —
the same "System Data" phenomenon as macOS, just spread across `/var` and
dotfiles instead of one scary settings row.

## Pain points

### P1 — `/var` is the Linux "System Data"
Root filesystem fills up; `df` says 90% used; nothing tells the user that
journald + DNF cache + Flatpak runtimes + container storage are the cause,
or that every one of them has a safe, supported reclaim path
(`journalctl --vacuum-*`, `dnf clean`, `flatpak uninstall --unused`,
`podman system prune`).

### P2 — Btrfs makes naive numbers wrong
Fedora defaults to btrfs (since F33) with transparent compression (zstd).
Consequences: `du` over-reports (compression), deleting a reflinked/snapshotted
file frees nothing (shared extents), `df` on btrfs is famously misleading,
and snapshots silently pin gigabytes. Any honest cleaner must be
btrfs-literate ([07](07-scan-engine.md)) — none of the folk tools are.

### P3 — Safe vs unsafe requires expert knowledge
`rm -rf /var/cache/dnf` is fine; `rm -rf /var/lib/rpm` bricks package
management; both live under `/var`. Old kernels must keep the running one
and a fallback. `podman system prune` can delete a database volume. The
knowledge of which is which exists only in wikis and heads — exactly the
gap the three-tier model fills.

### P4 — The terminal is the only real tool
Every reclaim path above is a different CLI with different flags. Power
users script it; everyone else lives with a full disk. There is no
GUI that unifies discovery ("what's using space") with safe action
("clean it"), let alone one that explains *why* something is safe.

### P5 — Atomic variants add a new dimension
Silverblue/Kinoite users have ostree deployments: old deployments and
pinned images consume GB, cleaned only via `rpm-ostree cleanup`. `/ostree`
and `/sysroot` must never be touched directly. A cleaner that doesn't know
about atomic variants is dangerous on them.

## Who is the user?

Same three personas as macOS ([../docs/01](../docs/01-problem-statement.md)):
developers first (containers + toolchains = fastest junk accumulation),
power users second, everyday Workstation users third. Fedora's audience
skews technical, which raises the bar for honesty: they will check our
numbers against `btrfs filesystem du`.

## Platform constraints that shape the design

- **No TCC/FDA** — a user process can already read most of what it needs;
  the friction moves entirely to the *root* side (polkit) instead of the
  *read* side. Onboarding is lighter than macOS.
- **polkit** is the platform-blessed elevation path — a D-Bus system
  service with fine-grained actions, not sudo ([08](08-privileged-operations.md)).
- **SELinux enforcing** by default on Fedora — the service must run in a
  proper domain and deletion must not leave the system mislabeled.
- **No SIP/sealed volume** — *nothing* is physically undeletable for root,
  which makes our self-imposed 🔴 tier and path policy MORE important, not
  less: on Fedora the only thing standing between the user and
  `rm -rf /var/lib/rpm` is us refusing to do it.
- **Filesystem diversity** — btrfs default, but ext4/XFS installs are
  common; LVM, LUKS, separate `/home`. Sizing and mount handling must be
  per-filesystem-aware.
