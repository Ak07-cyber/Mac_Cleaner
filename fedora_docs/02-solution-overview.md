# 02 — Solution Overview (Fedora)

## What we are building

**Fedora Cleaner** (working name): a native GTK4/libadwaita app that

1. **Explains** disk usage accurately on btrfs/ext4/XFS: per category, per
   application (RPM + Flatpak + their caches/data), and a full breakdown of
   the traditionally invisible consumers (`/var`, journald, DNF, kernels,
   Flatpak runtimes, Podman/Docker storage, snapshots, dev caches).
2. **Classifies** every item into the three home-screen tiers:
   - 🟢 **Free to Clean** — user-owned; deleted with the user's own rights.
   - 🟠 **Requires Admin** — root-owned but *equally safe*; cleaned through
     our polkit-authorized system service after authentication.
   - 🔴 **Essential — Locked** — never deletable through the app: RPM
     database, running kernel + fallback, ostree deployments, `/etc`,
     live container volumes, user documents. Since Linux root *could*
     delete these, the lock is our own enforced policy — displayed with
     explanations, not hidden.
3. **Cleans** what the user selects — every 🟢 and 🟠 item is actionable
   in-app (one authentication for a whole 🟠 batch); only 🔴 is refused, by
   design, everywhere including the privileged service itself.

Product principles are identical to macOS ([../docs/02](../docs/02-solution-overview.md)):
honesty as the feature, conservative defaults, tiny and quiet, user holds
the trigger, cleanable-from-every-view.

## Explicit goals (v1.0)

- Full scan of `/` + `/home` with btrfs-aware sizing in < 45 s cold on a
  typical 1 TB NVMe Workstation install ([07](07-scan-engine.md)).
- "Where did my disk go" attribution ≥ 90% of used bytes; the remainder
  shown honestly as "Other/unindexed".
- The three-tier home screen with working clean flows for 🟢 and 🟠,
  including: journald vacuum, DNF cache clean, old-kernel removal (keep
  running + 1 fallback, enforced), `flatpak uninstall --unused`, Podman/
  Docker prune classes, coredump/ABRT cleanup, thumbnail/dev caches.
- Btrfs snapshot awareness: list snapper/Timeshift snapshots with pinned-
  data estimates; deletion via their own tools' CLIs in the 🟠 tier.
- Atomic-variant awareness: detect Silverblue/Kinoite, expose
  `rpm-ostree cleanup` actions, lock ostree internals as 🔴.
- polkit-gated system service with compiled-in path policy ([08](08-privileged-operations.md)).
- Audit log of every deletion, viewable in-app.
- RPM packaging via COPR; installed size < 10 MB.

## Non-goals (v1.0)

- ❌ No distro-agnostic ambitions: Fedora (+ atomic variants) only. Ubuntu's
  snap/apt world is a different catalog and different testing burden —
  post-1.0 at the earliest.
- ❌ No Flatpak distribution of the cleaner itself (sandbox is incompatible
  with whole-disk scanning and polkit service installation; [04](04-tech-stack.md)).
- ❌ No duplicate finder, no app uninstaller in v1 (leftover *detection*
  yes; same rationale as macOS).
- ❌ No memory/"optimization" features, no telemetry, no accounts.
- ❌ No btrfs balance/defrag operations — filesystem maintenance is not
  junk cleaning; we stay in our lane.

## Success criteria

| Metric | Target |
|--------|--------|
| Installed size (binary + data, excl. shared system libs) | < 10 MB |
| Cold scan, 1 TB NVMe, ~2 M files | < 45 s |
| Used-space attribution | ≥ 90% |
| First-run reclaim on a 1-year-old dev Workstation | 10+ GB in 🟢 alone |
| Data-loss incidents from default selections | 0 |
| Works on Workstation (GNOME) btrfs + ext4, Silverblue | all three CI-tested |

## How the pieces fit (500-ft view)

```
┌────────────── fedora-cleaner (GTK4/libadwaita, user session) ─────────────┐
│  UI ←→ ViewModels ←→ ScanCoordinator                                      │
│         ├─ core-scan     (Rust traversal + btrfs-aware sizing)            │
│         ├─ rules-engine  (catalog.json → items + tiers + guards)          │
│         ├─ app-footprint (RPM db + Flatpak + dotfile attribution)         │
│         ├─ integrations  (dnf, journalctl, flatpak, podman, docker,       │
│         │                 snapper, timeshift, rpm-ostree — CLI probes)    │
│         └─ cleanup-exec  (🟢 in-process; 🟠 → D-Bus)                      │
└───────────────────────────────┬───────────────────────────────────────────┘
                                │ D-Bus system bus (org.fedoracleaner.Helper1)
                                ▼
     fedora-cleaner-helperd (root; systemd + D-Bus activation; polkit
     per-action authorization; compiled-in PathPolicy; openat2-based
     deletion; own audit log)
```

Details: [03-architecture.md](03-architecture.md).
