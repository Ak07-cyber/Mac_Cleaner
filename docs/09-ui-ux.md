# 09 — UI / UX

Design intent: **calm, honest, native.** No red alarms, no fake urgency, no
"your Mac is at risk". The tone of a good tool, not a salesman.

## Information architecture

```
Window (single, ~980×640 default, min 800×560)
├── Sidebar
│   ├── Overview            ← home: the three tiers
│   ├── Applications        ← per-app true footprint
│   ├── System Data         ← the breakdown view
│   ├── Developer           ← Docker / Xcode / package caches hub
│   ├── Large & Old Files   ← size/age explorer
│   └── History             ← audit log + space-over-time
└── Detail area (per section)
```

## Home screen ("Overview") — the product's face

Top: **disk header** — one horizontal stacked bar (like Storage Settings, but
truthful): segments for Apps / user data kinds / Developer / 🟢 cleanable /
🟠 cleanable / 🔴 essential / purgeable / free. Live-updating during scan with
a subtle progress shimmer + "Scanning… 214 GB indexed".

Below: **the three tier cards**, the user's requested core layout:

```
┌────────────────────────────────────────────────────────────────┐
│ 🟢  Free to Clean                                    18.4 GB   │
│ Caches, logs, trash, developer junk. Deleting these cannot     │
│ break apps or macOS — they rebuild themselves.                 │
│ [ Review & Clean ]                    12 categories · 96k files│
├────────────────────────────────────────────────────────────────┤
│ 🟠  Requires Admin Password                           9.7 GB   │
│ System caches, old system logs, Time Machine snapshots. Same   │
│ safety as above — the password is about permission, not risk.  │
│ [ Review & Clean… ]                 helper: not installed ⓘ    │
├────────────────────────────────────────────────────────────────┤
│ 🔴  Essential — Cannot Be Removed                    47.1 GB   │
│ macOS itself (sealed & verified), swap memory, and space the   │
│ system manages automatically. Locked to keep your Mac working. │
│ [ See Breakdown ]                              nothing to do ✓ │
└────────────────────────────────────────────────────────────────┘
```

Rules for these cards:
- Sizes are **physical bytes reclaimable**, never inflated (see [07](07-scan-engine.md)).
- 🔴 card has no clean button at all — its CTA is *understanding*.
- A small footer line reconciles: `🟢+🟠+🔴+apps+your files+free = disk size ✓`.

## Review & Clean flow (tiers 🟢/🟠)

1. **Category list** (grouped by catalog category): checkbox ▸ name ▸
   size ▸ one-line "what it is". Default selections per
   [05](05-safety-classification.md). Opt-in items start unchecked with an
   amber "read this" chip. Expand for file-level detail where meaningful.
2. Row detail popover = the four explanation strings (what/why/after/sizing).
   "Show in Finder" everywhere — we never hide what we point at.
3. **Clean button** shows exact total: "Clean 14.2 GB". 🟠 adds the padlock
   glyph and triggers helper flow ([08](08-privileged-operations.md)).
4. **Progress**: per-category ticks, running freed-bytes counter (from actual
   deletions, not estimates), cancel-safe (finishes current item, stops).
5. **Result sheet**: freed X GB (statfs ground truth), skipped N (in use),
   failed M (with reasons), link to audit entry. No confetti. A quiet ✓.

In-use items: badge "in use — quit Slack to clean 3.2 GB", with a "Quit &
Clean" convenience (asks the app to terminate via NSWorkspace, never force).

## Applications view

Sortable table: App ▸ bundle size ▸ data ▸ cache (🟢 part highlighted) ▸ total ▸
last used. Row expand: the exact directories attributed, each with tier badge
and Show-in-Finder. Orphan section at bottom: "Leftovers from 14 uninstalled
apps — 2.3 GB". Heuristic matches marked "probable" ([03](03-architecture.md) §AppFootprint).

## System Data view (the differentiator)

Answers "why is System Data 75 GB" with a sunburst/treemap (Apple `Charts`
sunburst in v1; custom treemap Phase 4) + a ranked list mirroring
[06 §A](06-cleanable-locations-catalog.md): caches, logs, snapshots, VM/swap,
containers, Docker, Xcode, purgeable, "Other/unindexed" (our honesty line).

**This view is not read-only — System Data is cleanable in place.** Every 🟢
and 🟠 row has a checkbox and the view carries its own "Clean selected" bar,
identical in behavior to the Review & Clean flow. A mixed-tier selection runs
the 🟢 deletions immediately, then the 🟠 batch through the helper with a
single authentication — the user doesn't have to know or care which tier a
row belongs to; the padlock badge and one password prompt are the only
difference they see. Only 🔴 rows (sealed OS, swap, purgeable, Spotlight
index) have their checkboxes disabled, each with its "why locked"
explanation. Selections made here and in the Overview tier cards are the same
underlying selection state — no double-booking of the same bytes.

## Developer view

Cards per detected ecosystem (hidden when absent): **Docker** (Docker.raw
allocated vs actual, `system df` table, prune actions with per-class consent),
**Xcode** (DerivedData/simulators/archives/device support), **Package caches**
(one row per manager). This view is why devs will recommend the app.

## Large & Old Files

Flat ranked list of ≥ 50 MB files (from scan, no re-walk), filters: size
floor, age, kind (UTType), volume. Every row Show-in-Finder + Trash action
(always Trash, never direct delete — these are user files, tier-exempt:
we facilitate, user decides).

## History

Audit log timeline (what/when/how much, per clean) + storage trend chart once
≥ 2 snapshots exist. Restore guidance: items moved to Trash link there;
permanent deletions clearly marked as such in the log.

## Onboarding (first launch)

1. Welcome: what the app does, what it never does (no telemetry, no
   auto-delete, nothing leaves the Mac).
2. **Full Disk Access walkthrough**: live-detect grant (re-stat a TCC-guarded
   probe path e.g. `~/Library/Mail`), deep-link to the pane, "works without it
   but can't see Mail/Safari/some caches — you can do this later".
3. First scan starts immediately after (or without) the grant; home fills live.

Empty/degraded states are designed, not accidental: no FDA (banner with
re-prompt), no helper (🟠 card CTA switches to "Enable"), fresh Mac with
nothing to clean ("You're tidy. 1.2 GB reclaimable." — honesty > drama).

## Visual & interaction standards

- System accent color, SF Symbols, vibrancy sidebars — indistinguishable from
  a first-party app. Dark/light both first-class.
- Tier colors: system green/orange/red at low saturation; color-blind-safe
  because tier is always also conveyed by glyph (🟢 leaf / 🟠 padlock-badge /
  🔴 lock) and words, never color alone.
- Full keyboard + VoiceOver support; sizes read as "18.4 gigabytes".
- Localizable from day one (`String(localized:)`); English only shipped in v1.
- Menu-bar extra (Phase 4): free-space glance + "scan now". Off by default.

## Copywriting rules (enforced in review)

1. Never imply danger to sell a click. The 🟠 card literally says the password
   is "about permission, not risk".
2. Every size claim traceable to a row the user can inspect.
3. "Delete" verbs are precise: *Move to Trash* vs *Delete permanently* vs
   *Prune via Docker* — labeled as what they are.
4. No dark patterns: no preselected opt-ins, no countdowns, no "recommended"
   on paid anything (v1 has no payments at all).
