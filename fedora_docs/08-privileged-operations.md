# 08 — Privileged Operations (Fedora)

The 🟠 tier runs through `fedora-cleaner-helperd`, a root D-Bus system
service. Same doctrine as the macOS helper
([../docs/08](../docs/08-privileged-operations.md)): small, boring, paranoid —
with the added weight that on Linux **nothing but this service's own policy
prevents catastrophic deletion** (no SIP beneath us).

## Mechanism

- Rust daemon, installed by the RPM: systemd unit (`Type=dbus`,
  `BusName=org.fedoracleaner.Helper1`), D-Bus system-bus activation config,
  polkit `.policy` file. Starts on first method call, exits after 60 s idle.
- No socket files, no setuid binaries, no pkexec spawning — one bus name,
  one object, one interface version (`Helper1`; breaking changes bump to
  `Helper2`, app refuses mismatches).

## Authorization: polkit actions

One action id per operation *class* — so the auth dialog says what is
actually happening and admins can tune policy per class:

| Action id | Covers | Default |
|-----------|--------|---------|
| `org.fedoracleaner.measure` | read-only sizing of policy roots | `allow_active=yes` (no password; metadata only — revisit [13 Q4](13-risks-open-questions.md)) |
| `org.fedoracleaner.clean-caches` | dnf/libdnf5, PackageKit, fontconfig, system logs > age, coredumps, abrt | `auth_admin_keep` |
| `org.fedoracleaner.vacuum-journal` | journald vacuum wrappers | `auth_admin_keep` |
| `org.fedoracleaner.remove-kernels` | old-kernel removal (floor enforced in-service) | `auth_admin` (fresh auth — higher stakes) |
| `org.fedoracleaner.prune-containers` | system podman/docker prune classes | `auth_admin_keep` |
| `org.fedoracleaner.flatpak-system` | system flatpak unused/repair | `auth_admin_keep` |
| `org.fedoracleaner.delete-snapshots` | snapper/timeshift deletion | `auth_admin` |
| `org.fedoracleaner.ostree-cleanup` | rpm-ostree cleanup classes | `auth_admin_keep` |
| `org.fedoracleaner.uninstall` | service self-removal | `auth_admin` |

`auth_admin_keep` gives the "one password for the whole batch" UX the
product promises (polkit keeps the grant ~5 min for the session).

## The PathPolicy (unchanged doctrine, better kernel tools)

The service never accepts arbitrary paths for raw deletion. Compiled-in
allowlist mirrors the 🟠 raw-delete rules only (journal/kernels/containers/
flatpak/snapshots go through their **wrapper methods with no path
parameters at all** — the majority of 🟠 operations take zero paths):

```
/var/cache/dnf/**          /var/cache/libdnf5/**      /var/cache/PackageKit/**
/var/cache/fontconfig/**   /var/log/** (age≥24h, minus journal/)
/var/lib/systemd/coredump/**   /var/spool/abrt/**  /var/tmp/** (age≥30d)
/run/media/*/.Trash-*/**   (other-user trashes on request)
```

Denylist always wins: `/var/lib/rpm`, `/var/lib/dnf`, `/var/lib/flatpak/repo`,
`/var/lib/selinux`, `/etc`, `/usr`, `/boot`, `/ostree`, `/sysroot`, any
mount point itself, anything `st_dev`-different from the policy root.

Enforcement is **kernel-backed**: every descent uses
`openat2(dirfd, name, RESOLVE_BENEATH | RESOLVE_NO_SYMLINKS | RESOLVE_NO_XDEV)`
from a dirfd opened on the policy root — symlink escapes, `..` tricks, and
mount crossings are rejected by the kernel, not by string comparison. String
canonicalization exists only as a *pre-check* for better error messages.
Deletion is `unlinkat`/recursive `getdents64` on fds the whole way (TOCTOU-
immune). Re-stat before unlink: uid must be root/system-range or the
declared other-user; age re-derived; the service re-checks, never trusts.

## Caller verification & its limits (honest note)

D-Bus gives us the caller's uid/pid; polkit decides authorization. Unlike
macOS there is **no code-signature check** — any process of an authorized
user session that can pass polkit's dialog could call us. This is the
platform's model (same as GNOME's own privileged services). Consequences we
accept and design for:

1. Path-taking methods are minimal and PathPolicy-capped — the worst a
   malicious caller gains over plain `pkexec rm` is nothing; our surface is
   *narrower* than what polkit already allows admins.
2. Wrapper methods (journal vacuum, kernel removal…) take enums/limits, not
   paths; kernel-removal floor (running+fallback) lives in the service.
3. Interface is versioned and validated; unknown rule ids denied.

## Interface (zbus, shared types in `cleanup-kit`)

```
org.fedoracleaner.Helper1
  Version() → (s)
  MeasurePaths(a{paths}) → (a{path→bytes})           [measure]
  ValidatePlan(plan: s/json) → (verdict: s/json)      [action of plan class]
  ExecutePlan(plan) → ()  + signals: Progress(entry,state), Done(result)
  VacuumJournal(max_bytes: t) → (freed: t)            [vacuum-journal]
  RemoveOldKernels(keep: u ≥ 2) → (removed: as)       [remove-kernels]
  PruneContainers(classes: as, engine: s) → (freed:t) [prune-containers]
  FlatpakSystem(classes: as) → (freed: t)             [flatpak-system]
  DeleteSnapshots(tool: s, ids: au) → ()              [delete-snapshots]
  OstreeCleanup(classes: as) → (freed: t)             [ostree-cleanup]
  AuditLog(since: x) → (s/json)                       [measure]
  Uninstall() → ()                                    [uninstall]
```

`ValidatePlan` before `ExecutePlan` is mandatory app-side; the confirmation
sheet is built from the **service's** verdicts (same as macOS).

## systemd hardening (defense in depth)

`NoNewPrivileges=yes`, `ProtectKernelModules/Tunables/Logs=yes` (Logs
exception: journal vacuum runs via journalctl — use `ProtectKernelLogs` only,
journald files are fine), `PrivateTmp=yes`, `ProtectHome=read-only` (trash
deletion in `/run/media` unaffected; home is never a service target — user
files are 🟢 by definition), `ReadWritePaths=` exactly the PathPolicy roots,
`SystemCallFilter=@system-service`, `CapabilityBoundingSet=CAP_DAC_OVERRIDE
CAP_CHOWN CAP_FOWNER CAP_DAC_READ_SEARCH CAP_KILL` (minimum that unlink-as-
root + tool wrapping needs; measured, then reduced), `MemoryDenyWriteExecute=yes`.
SELinux: ship with the standard `systemd` domain in v1; a tailored policy
module is a stretch goal ([13 Q5](13-risks-open-questions.md)).

## Threat model deltas vs macOS

| Threat | Defense |
|--------|---------|
| Malicious local process invokes service | polkit auth (admin password) + PathPolicy caps blast radius to junk dirs |
| Race/symlink attacks on delete paths | openat2 RESOLVE_* — kernel-enforced |
| Confused deputy via crafted plan | wrapper-methods-without-paths for everything possible; ValidatePlan re-derivation; denylist |
| Compromised app binary (no codesign check!) | can't exceed PathPolicy; polkit dialog still names the action class; RPM `rpm -V` detects tamper |
| Service downgrade attack | RPM versioning; interface version handshake |
| Audit tampering | root-owned append-only log; app log merged view flags divergence |

## Uninstall story

`dnf remove fedora-cleaner` removes binary+units+policy (RPM owns them);
`Uninstall()` method exists for belt-and-braces parity with macOS but on
Fedora the package manager is the truth — documented accordingly.
