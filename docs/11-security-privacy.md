# 11 — Security & Privacy

A disk cleaner asks for the scariest permissions an app can request (read
everything, delete as root). Our answer is minimal collection, maximal
transparency, and hard technical limits on our own power.

## Permissions we request, and why

| Permission | Why | When asked | Without it |
|------------|-----|-----------|------------|
| **Full Disk Access** (TCC) | read Mail/Safari/TM-adjacent dirs and various `~/Library` areas to *size* them; without it System Data can't be fully explained | onboarding, skippable, re-promptable | scan works; affected areas listed as "unreadable — grant FDA"; numbers honest but incomplete |
| **Helper daemon** (SMAppService) | 🟠 tier deletions as root | first 🟠 clean attempt | 🟢/🔴 fully functional; 🟠 shows CTA |
| **Automation/none else** | — | we request **no** camera/mic/contacts/network-client entitlements; nothing to ask | — |

Explicitly **not** requested: App Sandbox (incompatible with purpose — a
sandboxed cleaner is a lie), network entitlements are moot (no sandbox), but
see "No network" below for the real guarantee.

## Privacy stance (the short version users get in-app)

1. **Nothing leaves your Mac.** No telemetry, no analytics, no crash
   reporting service, no update pings with payloads, no accounts. v1 has *no
   networking code at all* except (if we adopt it, Phase 4) a static
   version-check fetch — announced, inspectable, and off by default.
2. **We don't read file contents.** The scanner stats metadata (sizes, dates,
   flags). The only files we *open* are the ones we create.
3. **We don't index inside private libraries** (Photos, Mail stores) — sized
   as opaque items ([07](07-scan-engine.md)).
4. **Everything we delete is logged locally** and the log is yours
   ([10](10-data-model.md) §audit).
5. Any future change to the above is a major-version event with explicit
   consent, not a changelog line.

Verification story: because there's no network code, "trust us" reduces to
"check Little Snitch stays quiet" — a claim a skeptical dev can test in
minutes. That is deliberate.

## Code integrity

- Developer ID signing; **hardened runtime** on app and helper; library
  validation; no `get-task-allow`, no disable-library-validation, no
  allow-unsigned-executable-memory. Entitlement list is part of code review.
- **Notarization** in CI on every release build; stapled tickets.
- Helper: mutual code-signature verification over XPC audit tokens, PathPolicy
  allowlist, fd-relative deletion — full detail in [08](08-privileged-operations.md).
- Release builds reproducible enough to diff (same Xcode, pinned toolchain,
  archived dSYMs); DMG checksums published alongside downloads.

## Update security (when updater lands, Phase 4)

Options ranked: Sparkle 2 (EdDSA-signed appcasts, sandboxed XPC downloader,
battle-tested) vs "notify-only" (app says "new version" and links to the
site — zero attack surface, slight friction). **v1 ships notify-only.**
Auto-update only if/when we can commit to key management discipline.

## Supply chain

- Zero runtime third-party deps (GRDB the sole candidate exception —
  vendored at a pinned tag, reviewed on bump) ([04](04-tech-stack.md)).
- CI builds from clean checkout; no network during build phase beyond SPM
  resolving the (0–1) pinned deps with checksums committed.
- No curl-pipe-bash anywhere in tooling.

## Abuse & failure-mode review (ours, not attackers')

The biggest real-world risk for this product category is **us deleting the
wrong thing**, not hackers. Controls:

1. Catalog rules reviewed against the four-strings requirement; any rule
   touching a path that *could* hold user data is `defaultSelected: false`
   ([05](05-safety-classification.md)).
2. PathPolicy denylist even for our own helper ([08](08-privileged-operations.md)).
3. Fixture regression suite for every past misclassification ([04](04-tech-stack.md) §Testing).
4. Trash-first strategy wherever the item isn't trivially regenerable.
5. Post-release: "Unrecognized"-bucket telemetry would help here — but we have
   none, by design. Substitute: an in-app "report a misclassification"
   flow that composes a **user-reviewed** email/GitHub issue with the item's
   metadata. Nothing automatic.

## Security disclosure

`SECURITY.md` in the repo: contact address, 90-day coordinated disclosure,
helper vulnerabilities are P0-hotfix class. The helper's version handshake
lets the app force-upgrade a vulnerable helper immediately on app update.
