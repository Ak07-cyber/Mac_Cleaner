# 05 — Safety Classification (the Three Tiers)

The three tiers are the product's core UX contract and the home screen's three
sections. Every byte the scanner attributes lands in exactly one tier (or in
"Unrecognized", which is display-only).

## Tier definitions

### 🟢 Tier 1 — Free to Clean
**Definition:** Deletable *right now* with the logged-in user's permissions.
Loss causes no functional damage; contents are regenerated automatically or
were already discarded by the user (Trash).

**Contract with the user:** cleaning this tier can never break an app or the
OS. Worst case: first launch of an app is slower while caches rebuild, or a
website logs you out (only if the user opts into browser data — see below).

**Auth required:** none. One click.

### 🟠 Tier 2 — Requires Admin
**Definition:** Safe to delete *in the same sense as Tier 1*, but the files
are owned by root/system or another user, or the operation itself needs
elevated rights (Time Machine snapshot thinning). Deletion goes through the
privileged helper after macOS authentication.

**Contract:** same safety promise as Tier 1 — admin ≠ dangerous. The password
is a *permission* gate, not a *risk* gate. UI copy must make this distinction
explicit, because users conflate "needs password" with "dangerous".

**Auth required:** helper install consent (once) + per-batch confirmation.

### 🔴 Tier 3 — Essential (Locked)
**Definition:** Must not be removed — and mostly *cannot* be. Shown for
transparency so the System Data number finally adds up. Delete controls are
disabled (not hidden — visible-but-disabled teaches *why*).

Three sub-classes, each with distinct explanation copy:
- **OS-protected:** sealed system volume, SIP paths, cryptexes, firmlinked
  system content (`/System`, `/usr` (minus `/usr/local`), `/bin`, `/sbin`,
  `/private/var/db/...` etc.). *Physically undeletable even with root.*
- **OS-managed dynamic:** swap/VM files (`/private/var/vm`), sleepimage,
  APFS purgeable/snapshot overhead the OS reclaims on its own, Spotlight and
  TCC databases, keychains, FileVault/APFS metadata. *Deletable in theory,
  catastrophic or self-defeating in practice.*
- **App-critical user data:** app binaries themselves, user documents, mail
  stores, photo libraries. *Not junk by definition; out of scope for cleaning
  (the per-app view links to Finder instead).*

## Classification pipeline

Tier assignment is **rule-driven, then guarded**. Rules give the *static* tier
([06](06-cleanable-locations-catalog.md) catalog, schema in [10](10-data-model.md));
runtime guards can only make an item **safer**, never riskier:

```
static tier (from catalog rule)
   │
   ├─ guard: path resolves through symlink outside rule root? → drop item
   ├─ guard: SIP/sealed-volume flag on path?                  → force 🔴
   ├─ guard: owning app currently running?                    → keep tier, but
   │         exclude from default selection + badge "in use"
   ├─ guard: open file descriptors on files in item?          → same as above
   ├─ guard: age < rule.minAgeDays?                           → exclude from
   │         default selection (still listed)
   └─ guard: uid ≠ current user && not world-deletable?       → promote 🟢→🟠
```

Design rule: **misclassification must fail safe.** A 🟢 item wrongly labeled 🟠
costs the user a password prompt. A 🟠 item wrongly labeled 🟢 fails at delete
time with EPERM — annoying but harmless. Nothing in the pipeline can move an
item *out* of 🔴.

## Default-selection policy (what the big "Clean" button does)

Within 🟢 and 🟠, items are additionally marked `defaultSelected: yes/no` by
their rule. Default-selected = "we'd delete this on our own mother's laptop":

| Default ✅ | Listed but opt-in ⬜ |
|-----------|----------------------|
| User/system caches older than `minAgeDays` | Browser caches (logs sites out — user decides) |
| Logs, crash reports, diagnostics | Downloads-folder installers (.dmg/.pkg) |
| Trash older than 7 days | iOS device backups (could be the only copy!) |
| Xcode DerivedData, module cache | Xcode Archives (contain dSYMs → needed for crash symbolication) |
| Unavailable/orphaned simulators | Docker volumes (may hold databases!) & images in use |
| Homebrew/npm/pip/cargo/gradle caches | Orphaned app leftovers (user may reinstall) |
| Docker dangling images + build cache | Time Machine local snapshots (they're a safety net) |
| QuickLook thumbnails | Mail downloads cache |

The opt-in column is exactly where real cleaners cause grief; we make the user
say "yes, I understand what this is" per category, with the explanation inline.

## Explanation requirements (every item, all tiers)

Each catalog rule must ship four strings — this is enforced by schema, not
convention:

1. **What it is** — "Docker's build cache: intermediate image layers kept to
   speed up rebuilds."
2. **Why this tier** — "Safe: Docker recreates layers on the next build." /
   "Admin: owned by root." / "Locked: part of the cryptographically sealed OS."
3. **What happens after deletion** — "Next `docker build` runs slower once."
4. **Sizing note** (optional) — "Reported size is actual disk blocks; the file
   claims 64 GB but occupies 23 GB."

No rule ships without all explanation strings. An item without honest copy
doesn't ship — that's the moat.

## Cleaning is available from every view, not just the home tiers

Tier membership determines the **auth path**, never the **place** where an
item can be cleaned. The System Data breakdown, Developer view, and
Applications view all expose the same checkboxes and clean actions as the
home-screen tier cards; a mixed 🟢+🟠 selection executes user-tier deletions
first, then the admin batch behind one authentication. The only items that
can never be cleaned — from any view — are 🔴, and those show *why* instead
of a checkbox. All views share one selection state, so a byte selected twice
is counted and cleaned once.

## Tier totals shown on the home screen

- 🟢 shows **"X GB reclaimable now"** = sum of default-selected + a smaller
  "up to Y GB with optional items".
- 🟠 shows reclaimable-with-password total, plus install-helper CTA state.
- 🔴 shows a *breakdown*, not a call to action: "30.6 GB macOS (sealed) ·
  4.2 GB swap · 9.8 GB purgeable the system manages for you…". This section
  exists to make Storage-Settings' mystery numbers finally reconcile.
