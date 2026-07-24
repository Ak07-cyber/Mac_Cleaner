# 13 — Risks & Open Questions (Fedora)

Inherits the macOS risk register's structure
([../docs/13](../docs/13-risks-open-questions.md)); R-numbers below are
Fedora's own ranking.

## Top risks

### R1 — We delete something a user needed ☠️ existential
Identical to macOS R1; mitigations layered through [05](05-safety-classification.md),
[08](08-privileged-operations.md), [10 §invariants](10-data-model.md).
Fedora-specific hot spots: **Podman volumes** (databases), **Proton
prefixes** (game saves), **snapper snapshots** (they're the user's undo),
**old kernels** (floor of running+fallback enforced twice), `dnf
autoremove` false positives (per-package checkboxes, never bulk-default).

### R2 — Root service without code-signed callers ☠️
Unlike macOS there's no code-signature check on D-Bus callers — polkit +
PathPolicy carry the whole load ([08 §limits](08-privileged-operations.md)).
Mitigations: wrapper-methods-without-paths for most operations, openat2
kernel confinement, per-class polkit actions, minimal GTK-free crate tree
in helperd, external review gate ([12 P3](12-roadmap.md)). Residual
accepted: an attacker who can pass polkit's admin auth already owns the
box by other means.

### R3 — Btrfs sizing wrong in public ⚠️ credibility
This audience runs `btrfs filesystem du` to check us. Mitigations:
stx_blocks everywhere, never promising freed bytes (statvfs delta as
ground truth), "estimate unavailable" over guesses for snapshot-exclusive
space, compsize-validated fixtures ([07](07-scan-engine.md)). The
reconciliation footer is again the credibility anchor.

### R4 — Fedora's 6-month cadence churns the catalog ⚠️ recurring tax
dnf4→dnf5 mid-flight is the template (cache moved from `/var/cache/dnf` to
`/var/cache/libdnf5`). Mitigations: `fedoraIntroduced/Deprecated` fields,
rawhide CI smoke, residual-bucket drift detector, catalog review each
release. Accepted: days-to-weeks trailing new releases.

### R5 — Fragmentation beyond Workstation ⚠️ scope
KDE spin, Server, atomic variants, ext4-vs-btrfs, separate `/home`, LUKS…
Mitigations: variant/filesystem fields on rules, the three CI-tested
configs (Workstation btrfs, ext4, Silverblue) as the *supported* set —
everything else best-effort and labeled so. Scope discipline in
[02 §non-goals](02-solution-overview.md).

### R6 — SELinux surprises in the field ▵
AVC denials on helperd operations we didn't hit in CI. Mitigations:
enforcing-mode CI VM, explicit AVC surfacing in errors ([03](03-architecture.md)),
ReadWritePaths as an independent guard. The tailored-policy stretch goal
(Q5) turns this risk into an asset.

### R7 — Bloat/identity drift ▵
Same as macOS R6; the 10 MB CI gate and non-goals list are the structural
defenses.

### R8 — Estimate slip / bus factor ▵
Phase 3 (service + review) least compressible; Phases 1–2 independently
shippable. Same posture as macOS.

## Open questions

| # | Question | Leaning | Decide by |
|---|----------|---------|-----------|
| Q1 | Final name + app id (`org.fedoracleaner.*`? avoid implying official Fedora endorsement — trademark check!) | neutral name w/o "Fedora" in the D-Bus/polkit ids, e.g. `io.github.<org>.Cleaner` | P0 (everything hangs off it) |
| Q2 | helperd async (zbus tokio) vs blocking (zbus blocking + rustix) | blocking — smaller tree, serialized executor anyway | P0 |
| Q3 | librpm bindings vs `rpm` CLI for inventory | CLI first (no unsafe FFI in v1), bindings if perf demands | P1 |
| Q4 | `MeasurePaths` polkit default: `allow_active=yes` (frictionless) vs `auth_admin` first-time | allow_active, revisit in P3 security review | P3 gate |
| Q5 | Tailored SELinux policy module in v1? | post-1.0 (standard hardening suffices for v1; module needs its own review) | P3 |
| Q6 | Browser cache rows default-selected? (unlike macOS we scoped to cache-only dirs) | keep ⬜ opt-in v1 for parity; flip with evidence | P2 |
| Q7 | Timeshift rsync-mode (non-btrfs) snapshots — support delete? | display-only v1 (their retention is Timeshift's job) | P2 |
| Q8 | Flathub for a *read-only* companion build? (sandboxed truth-teller, no cleaning) | tempting for reach; decide after v1.0 | post-1.0 |
| Q9 | Pricing | free & open source (COPR/Fedora distribution effectively requires it; donations welcome; **never subscription**) | P0 (affects license header day one — leaning GPL-3.0-or-later, GTK ecosystem norm) |
| Q10 | Ubuntu/Arch catalogs | only with a co-maintainer per distro | post-1.0 |

## Assumptions consciously made

1. Fedora 41+ floor covers the audience (Fedora users update fast; EOL is
   13 months).
2. openat2 + statx available everywhere we run (kernel ≥ 5.6 — trivially
   true on F41+).
3. polkit remains the blessed elevation path; if the ecosystem shifts
   (e.g. broader systemd-run0 adoption), the service model still stands —
   only the auth plumbing would change.
4. The read-only Phase-1 build is a genuine fallback product if the
   privileged-service route ever becomes untenable (same insurance as
   macOS assumption 4).

## What we will NOT do even if asked nicely

Inherited verbatim from the macOS bank: no telemetry, no auto-clean, no
fear UI, no subscriptions, no deleting what the catalog can't explain in
four honest strings. Fedora addition: **no `rm -rf` of anything a
package/store manager owns** — rpm, flatpak, ostree, podman content is
only ever cleaned through their own tools.
