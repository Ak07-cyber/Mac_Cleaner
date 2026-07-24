# 02 — Solution Overview

## What we are building

A native macOS application (working name: **Mac Cleaner**) that does three
things exceptionally well:

1. **Explain** — an accurate, live map of disk usage: per category, per
   application (true footprint), and a full breakdown of "System Data",
   including developer artifacts like Docker disk images, Xcode caches and
   package-manager stores.
2. **Classify** — every discovered item is placed into exactly one of three
   safety tiers, shown as the three primary sections of the home screen:
   - 🟢 **Free to Clean** — deletable now with user permissions; regenerable
     caches, trash, logs, dev junk. One click, no password.
   - 🟠 **Requires Admin** — deletable, but needs the macOS administrator
     password (system-domain caches/logs, Time Machine local snapshots, other
     users' items). Cleaned via our privileged helper after explicit auth.
   - 🔴 **Essential — Locked** — cannot and must not be removed (sealed system
     volume, swap/VM files, SIP-protected paths, app-critical data). Shown for
     transparency with an explanation of *why*, delete controls disabled.
3. **Clean** — user-selected deletion with conservative defaults: dry-run
   preview, per-item explanations, move-to-Trash where possible, audit log of
   everything removed.

## Product principles

1. **Honesty is the feature.** Every byte we report must be defensible. Every
   "safe to delete" claim links to an explanation of what the files are and
   what regenerates them. We never inflate numbers to look useful (no counting
   purgeable space as "junk", no double-counting APFS clones).
2. **Conservative by default, powerful by choice.** Default selections only
   include items with zero functional risk. Riskier options (e.g. deleting iOS
   device backups) exist but are opt-in with explicit warnings.
3. **Tiny and quiet.** Target < 20 MB installed, < 150 MB RAM during scan, no
   background daemons except the (dormant) privileged helper, no telemetry.
4. **The user holds the trigger.** We never auto-delete. Scheduled scans (later
   phase) may *notify*, never *act*.

## Explicit goals (v1.0)

- Full-disk scan with accurate, APFS-aware sizing in under ~60 s on a typical
  500 GB SSD (warm caches; see [07](07-scan-engine.md) for targets).
- System Data breakdown covering ≥ 90% of the bucket's real contents on a
  typical dev machine ([06](06-cleanable-locations-catalog.md) is the catalog).
- **System Data is directly cleanable from its breakdown view** — every 🟢
  item without auth, every 🟠 item with the admin password, in one flow; only
  🔴 (restricted/essential) items are locked. The breakdown is a workbench,
  not just a chart.
- True per-application footprint view (bundle + containers + caches + support
  + logs + leftovers of uninstalled apps).
- Docker awareness: Docker.raw actual-vs-allocated size, image/container/
  volume/build-cache breakdown via `docker system df`, safe reclaim actions.
- The three-tier home screen with working clean flows for tiers 1 and 2.
- Privileged helper with hardened path policy for admin-tier deletions.
- Full Disk Access onboarding that a non-technical user can complete.
- Audit log ("what did this app ever delete?") viewable in-app.

## Non-goals (v1.0)

- ❌ Not an antivirus / "Mac optimizer" / memory booster. No scare tactics.
- ❌ No duplicate-file finder in v1 (roadmap: Phase 4 — needs careful UX to be safe).
- ❌ No app uninstaller in v1 (we *show* leftovers of already-deleted apps;
  full uninstall flow is Phase 4).
- ❌ No Mac App Store distribution in v1 — the sandbox is incompatible with a
  whole-disk cleaner. Developer ID + notarization instead ([04](04-tech-stack.md), [11](11-security-privacy.md)).
- ❌ No cloud component, accounts, or telemetry. Ever, ideally.
- ❌ No Windows/Linux ports. This is a Mac-native tool through and through.

## Success criteria

| Metric | Target |
|--------|--------|
| Installed app size | < 20 MB (hard budget in [04](04-tech-stack.md)) |
| Cold full scan, 500 GB SSD, ~1.5 M files | < 60 s |
| System Data explained (typical dev machine) | ≥ 90% of bytes attributed |
| Space reclaimed on first run (typical dev machine) | 10+ GB in 🟢 tier alone |
| Data-loss incidents from default selections | 0. Non-negotiable. |
| Support burden per user | ~0 — explanations in-app answer the "is this safe?" questions |

## How the pieces fit (500-ft view)

```
┌────────────────────────── Mac Cleaner.app (user) ──────────────────────────┐
│  SwiftUI UI  ←→  ViewModels  ←→  ScanCoordinator                           │
│                                    │                                       │
│                    ┌───────────────┼────────────────┐                      │
│                    ▼               ▼                ▼                      │
│               CoreScan        RulesEngine      Integrations                │
│           (traversal+sizing) (catalog→tiers)  (docker, tmutil, brew)       │
│                    └───────────────┬────────────────┘                      │
│                                    ▼                                       │
│                          CleanupExecutor (user-tier deletes)               │
└───────────────────────────────┬────────────────────────────────────────────┘
                                │ XPC (both sides code-sign-verified)
                                ▼
                 PrivilegedHelper daemon (root, SMAppService)
                 — validates every path against compiled-in policy
                 — executes admin-tier deletes, TM snapshot thinning
```

Details: [03-architecture.md](03-architecture.md).

## The elevator answer to "why will this be better?"

Because it treats disk cleaning as a **transparency problem, not a magic
button problem**. The home screen's three tiers are the product: users finally
see what's junk, what needs a password, and what the OS genuinely needs — with
honest sizes and honest explanations — in an app smaller than most apps'
update downloads.
