# 12 — Roadmap (Fedora)

Same phase discipline as macOS ([../docs/12](../docs/12-roadmap.md)): every
phase ends runnable and honest; the privileged service is gated behind a
security review; a read-only build is independently shippable.

## Phase 0 — Skeleton & ground truth (≈ 1 week)

- Cargo workspace per [04 §layout](04-tech-stack.md); GTK4 app shell
  launches; CI matrix (Fedora N, N-1, rawhide containers) with mock RPM
  build + installed-size gate.
- `core-scan` spike: fd-relative walk + statx sizing of `$HOME`; fixture
  generator incl. loopback-btrfs images (reflink/compression/snapshot zoo)
  with computed ground truth.
- **Exit:** `$HOME` scan within 2% of ground truth on fixtures (validated
  against `compsize`/`btrfs fi du` on the btrfs cases); CI green.
- **Decisions closed:** final app id/name (D-Bus + polkit names depend on
  it — [13 Q1](13-risks-open-questions.md)); blocking-vs-tokio in helperd.

## Phase 1 — Read-only truth-teller (≈ 2–3 weeks)

- Multi-filesystem scan with mountinfo discipline; streaming UI; per-fs
  reconciliation line.
- rules-engine + first catalog tranche: XDG caches, Trash, dev caches,
  thumbnails, rootless-podman *measurement*, journal/DNF/kernel *display*
  (via journalctl --disk-usage etc. — read-only probes, no service yet).
- Overview with three tier cards (clean buttons disabled, "coming next"),
  System & /var list view, Applications view v1 (RPM + Flatpak inventory).
- Snapshot persistence + History skeleton. Atomic-variant detection
  (display-only swap of dnf→rpm-ostree sections).
- **Exit:** ≥ 85% used-bytes attribution on the reference dev machine;
  residual < 8%; scan < 60 s cold there. Previewable build via COPR.

## Phase 2 — 🟢 cleaning (≈ 2 weeks)

- cleanup-exec: trash/direct/command strategies, guards (procfs in-use,
  flatpak ps, min-age), result sheet with statvfs ground truth, audit
  intent-then-outcome.
- Review & Clean flow; cleaning-in-place wired into System & /var,
  Applications, Developer views (shared selection state).
- Integrations live: user flatpak unused, rootless podman prune classes,
  pnpm/go/ccache CLI-mediated cleans.
- **Exit:** fixture cleans byte-exact & idempotent; in-use guard proven;
  zero out-of-plan deletions under fs-event recording; COPR beta.

## Phase 3 — 🟠 admin tier & helperd (≈ 2–3 weeks, review-gated)

- helperd: D-Bus service + polkit actions + systemd hardening; **PathPolicy
  + openat2 confinement with the adversarial suite written first** (TDD
  non-negotiable here, mirrored case list from the macOS bank).
- Wrapper methods: VacuumJournal, RemoveOldKernels (floor ≥ 2 enforced
  twice), PruneContainers, FlatpakSystem, DeleteSnapshots, OstreeCleanup;
  ValidatePlan/ExecutePlan for the raw-path rules.
- 🟠 catalog tranche + polkit auth UX (single dialog per batch;
  auth_admin_keep) + Snapshots view + helperd health in Settings.
- SELinux enforcing-mode CI VM; catalog↔PathPolicy build-time cross-check
  ([10 §invariants](10-data-model.md)).
- **Exit:** structured security self-review against [08's threat model](08-privileged-operations.md)
  + external eyes on helperd (small, GTK-free crate tree makes a real
  external review feasible); no P0/P1 open.

## Phase 4 — v1.0 polish & release (≈ 2 weeks)

- Onboarding/degraded states final; Orca accessibility pass; gettext
  extraction; GNOME HIG review pass.
- Perf gates on the three reference profiles; memory ceiling verified.
- Packaging: spec polish, COPR release automation, checksums, SECURITY.md;
  begin Fedora package-review process (official repo).
- Size audit vs 10 MB budget. **Ship v1.0 on COPR.**

## Post-1.0 backlog

- Official Fedora repo landing (review process runs long — started in P4).
- Tailored SELinux policy module for helperd ([13 Q5](13-risks-open-questions.md)).
- Treemap visualization; trend insights ("journal grew 2 GB this month").
- Duplicate finder (reflink-aware — reflinks are NOT duplicates).
- Full uninstaller (RPM + Flatpak + leftovers in one flow).
- fanotify live watch; scheduled scan notifications (notify, never act).
- KDE/Kirigami evaluation *or* confirmed "GNOME-styled everywhere" stance.
- Other distros (Ubuntu/Arch) — separate catalogs, only if maintainable.

## Timeline summary

| Phase | Duration | Cumulative | Milestone |
|-------|----------|------------|-----------|
| 0 | 1 w | 1 w | Bones proven, CI green |
| 1 | 2–3 w | ~4 w | Read-only truth-teller on COPR |
| 2 | 2 w | ~6 w | 🟢 cleaning live (beta) |
| 3 | 2–3 w | ~9 w | Full three tiers, helperd reviewed |
| 4 | 2 w | ~11 w | **v1.0 on COPR**, Fedora review begun |

Same solo-dev sustainable-pace assumptions as macOS; the two projects
share no code, so parallel development means parallel staffing, not free
reuse — the shared assets are the catalog schema, the doc discipline, and
the adversarial test case lists.
