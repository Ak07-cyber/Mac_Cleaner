# 11 — Security & Privacy (Fedora)

Same stance as macOS ([../docs/11](../docs/11-security-privacy.md)):
minimal collection (i.e., none), maximal transparency, hard limits on our
own power. Fedora specifics below.

## Permissions & trust surface

| Surface | What | Notes |
|---------|------|-------|
| User-level scanning | plain filesystem reads as the user | no TCC equivalent; nothing to ask |
| Root measurement | `MeasurePaths` polkit action, `allow_active=yes`, metadata only, PathPolicy-rooted | precedent: GNOME's disk tooling; revisit at security review ([13 Q4](13-risks-open-questions.md)) |
| Root deletion | per-class polkit actions, `auth_admin[_keep]` ([08](08-privileged-operations.md)) | the system's own auth dialog — we never render password UI ourselves |
| Network | **none. No sockets, no HTTP client in either binary.** Updates are dnf's job | verifiable: `ldd` shows no TLS libs; `ss` stays quiet |

## Privacy stance (identical, restated for this repo)

Nothing leaves the machine; no telemetry/analytics/crash reporting; we stat
metadata, never read file contents; opaque-item treatment for private stores
(mail dirs, browser profiles beyond cache subdirs, Steam game dirs); local
audit log is the user's. Misclassification reporting: user-reviewed GitHub
issue template pre-filled with item *metadata* — nothing automatic.

## Code & packaging integrity

- RPM signed; distributed via COPR (interim) → aim: official Fedora repo
  (adds distro review + provenance — the Linux analog of notarization).
- `rpm -V fedora-cleaner` verifies binaries/units/policy on disk — we
  document this as the tamper check.
- Reproducible-build friendly: pinned toolchain in spec, `SOURCE_DATE_EPOCH`
  respected, no network at build (vendored crates via `cargo vendor` in the
  SRPM — also a supply-chain measure).
- Dependency policy: minimal crate tree, `cargo audit` + `cargo deny` in CI,
  lockfile committed, bumps reviewed. The root service's tree is a strict
  subset (no GTK, no tokio — zbus blocking + rustix only) to keep the
  privileged binary auditable end-to-end.

## SELinux

- v1: service runs in the default systemd daemon domain with the systemd
  hardening set from [08](08-privileged-operations.md) (ReadWritePaths as
  the mandatory-access backstop).
- Stretch: a tailored policy module confining helperd to exactly the
  PathPolicy roots — tracked as [13 Q5](13-risks-open-questions.md); would
  make the kernel enforce our denylist even against our own bugs.
- Deletions don't create labels (no restorecon needed); the one caveat —
  recreating cache dirs after cleaning — uses `mkdir` + default transition,
  correct by construction; tested in enforcing mode in CI VM.

## Abuse & failure-mode review (ours, not attackers')

Same layered controls as macOS: four-strings review gate, opt-in for
anything that could hold user data (volumes, Proton prefixes, VM images —
each carries the strongest warning class), PathPolicy against ourselves,
trash-first for user-visible files, fixture regression per incident.
Fedora-specific hazards called out in [13](13-risks-open-questions.md): R2
(no codesign on callers), R3 (btrfs sizing credibility), kernel-floor
invariant ([10 §invariants](10-data-model.md)).

## Disclosure

`SECURITY.md`: contact, 90-day coordinated disclosure, helperd issues are
P0-hotfix (ship via COPR within days; interface version handshake forces
upgrade). If/when in official Fedora repos, coordinate with
Fedora Security Team processes.
