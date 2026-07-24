# 08 — Privileged Operations (Admin Tier)

Everything in tier 🟠 flows through a root helper. This is the most
security-sensitive part of the product; it is deliberately small, boring, and
paranoid.

## Mechanism

- **`SMAppService.daemon`** (macOS 13+): helper `launchd` plist + executable
  ship inside the app bundle (`Contents/Library/LaunchDaemons/…`). First 🟠
  clean prompts the user to approve the daemon in System Settings → Login
  Items (macOS-mediated consent; we can deep-link the pane).
- Helper is a **root LaunchDaemon** exposing one `NSXPCListener` (Mach
  service). It launches on demand, exits after 60 s idle. Zero footprint
  otherwise.
- **Uninstall story from day one**: app Settings has "Remove helper"
  (`SMAppService.unregister`), and the app removes the helper on app deletion
  where possible (documented manual path as fallback). Cleaners that leave
  root daemons behind become the junk they claim to clean.

## Trust boundary & mutual authentication

```
UI app (user)  ──XPC──▶  Helper (root)
```

1. **Helper authenticates caller**: `NSXPCConnection` audit token → verify the
   connecting process's code signature: Team ID + bundle ID + minimum version,
   `CS_VALID | CS_HARD | CS_KILL` flags required. Reject otherwise. (Audit
   token API, not PID-based — PID reuse races are a known attack.)
2. **App authenticates helper**: connection created with
   `NSXPCConnection(machServiceName:options:.privileged)` and the same
   signature check on the remote side via its audit token.
3. Both binaries built with hardened runtime; library validation on; no
   `com.apple.security.get-task-allow` in release.

## The PathPolicy (the actual security core)

The helper **never executes an arbitrary path deletion**. It compiles in its
own policy — an allowlist of admin-cleanable roots mirroring the 🟠 entries of
the catalog ([06](06-cleanable-locations-catalog.md)):

```
/Library/Caches/**              (minus /Library/Caches/com.apple.iconservices*)
/Library/Logs/**
/private/var/log/**             (age ≥ 24h enforced helper-side too)
/Volumes/*/.Trashes/*/**
/private/var/db/diagnostics/**  (opt-in rule)
/private/var/db/uuidtext/**
```

Validation per requested path, in order:

1. Canonicalize: `realpath` the **parent**, reject if any component is a
   symlink, reject `..`, reject non-NFC-normalized trickery by comparing
   canonical bytes.
2. Must be prefix-matched by an allowlist root **after** canonicalization.
3. Explicit denylist wins over allowlist (SIP paths, `/private/var/db/{tcc,
   launchd,…}`, anything mounted read-only, the Data-volume roots themselves).
4. `lstat` the target: must exist, must be owned by root/system *or* another
   uid (if it's the calling user's own file, refuse — the app should have done
   it unprivileged; this catches confused-deputy attempts).
5. Age/tier constraints re-checked helper-side (defense in depth — the helper
   re-derives, never trusts, the app's claims).
6. Deletion itself: open parent with `O_NOFOLLOW`, `unlinkat`/recursive
   descent with `fdopendir` — **fd-relative the whole way** so a directory
   swapped mid-delete can't redirect us (TOCTOU).

Special operations are separate XPC methods with no path parameters at all:
- `thinLocalSnapshots(olderThan:)` → wraps `tmutil deletelocalsnapshots`.
- `purgeUnifiedLogs()` → wraps `log erase --all` equivalents (opt-in rule).

## XPC contract (CleanupKit, shared source between app & helper)

```swift
protocol HelperProtocol {
    func version() async -> String                       // handshake + upgrade check
    func validatePlan(_ plan: CleanupPlan) async -> PlanVerdict   // dry-run: per-item allow/deny+reason
    func execute(_ plan: CleanupPlan) async -> AsyncStream<CleanupProgress>
    func thinLocalSnapshots(olderThan: Date) async -> SnapshotResult
    func auditLog(since: Date) async -> [AuditEntry]
    func uninstall() async                               // self-removal
}
```

`validatePlan` before `execute` is mandatory in the app flow: the confirmation
sheet the user sees is built from the **helper's** verdicts, so what's shown
is exactly what the root process agreed to do.

## Threat model (what we defend against)

| Threat | Defense |
|--------|---------|
| Malware connects to helper to delete as root | Code-sign check on audit token; PathPolicy caps blast radius even if bypassed |
| Compromised/buggy UI app sends `/Users/x/Documents` | PathPolicy rejects: not under allowlist |
| Symlink/rename race redirects deletion into protected dir | fd-relative traversal, `O_NOFOLLOW`, parent canonicalization |
| Old vulnerable helper version kept around | version handshake; app refuses mismatch and re-registers; helper refuses callers below min app version |
| User tricked into approving helper by other app mimicking us | macOS consent UI names our signed app; nothing we can add beyond honest naming ("Mac Cleaner Admin Helper") |
| Helper used to fill audit log / DoS | rate-limit connections; log rotation with cap |

Out of scope (accepted): an attacker with root already; a user who deliberately
modifies the app post-install (signature breaks → helper refuses).

## UX of the admin flow (summary; full flows in [09](09-ui-ux.md))

1. First 🟠 clean → explainer sheet: *why* a helper, *what* it can/can't do,
   link to this doc's user-facing equivalent → System Settings approval.
2. Every 🟠 batch → confirmation sheet from `validatePlan` results (paths,
   sizes, verdicts) → Touch ID / password (`LocalAuthentication`) as a
   deliberate-action gate → progress → result with actual freed bytes.
3. Helper health visible in Settings: installed/version/last used/uninstall.
