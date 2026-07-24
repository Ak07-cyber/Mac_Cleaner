# 01 — Problem Statement

## The core problem

macOS gives users almost no actionable visibility into what is consuming their
disk, and no safe first-party way to reclaim it.

A real example (the machine this project was born on):

| Storage Settings category | Reported size |
|---------------------------|---------------|
| Applications | 17.14 GB |
| Developer | 2.07 GB |
| Documents | 26.97 GB |
| Mail | 5.2 MB |
| Music | 141.5 MB |
| macOS | 30.63 GB |
| **System Data** | **75.4 GB** |

**System Data is the single largest consumer of the disk and macOS explains
none of it.** There is no drill-down, no breakdown, no "clean" button. The
category is a catch-all for everything Apple's classifier could not attribute:
caches, logs, Time Machine local snapshots, virtual machine disk images, Docker
data, Xcode simulators, app containers, orphaned files from uninstalled apps,
and more.

## Pain points, itemized

### P1 — "System Data" is a black box
Users see tens of GB labeled System Data with zero explanation. Web advice is
folklore ("restart", "delete caches blindly", "reinstall macOS"). People either
live with a full disk or run risky terminal commands from forum posts.

### P2 — Storage Settings numbers don't add up
Apple's categories overlap, lag reality (they're computed asynchronously and
cached), and don't match Finder or `df`. Users can't answer the basic question
*"what do I delete to get 20 GB back?"*

### P3 — Per-application footprint is invisible
An app's real cost is not its `.app` bundle. It is bundle **+** `~/Library/
Application Support/<app>` **+** `~/Library/Caches/<bundle-id>` **+**
`~/Library/Containers/<bundle-id>` **+** logs **+** preferences. Docker's UI
says "a few hundred MB of images" while `Docker.raw` quietly holds 60 GB.
Xcode's simulators and DerivedData routinely exceed the size of Xcode itself.
No first-party tool aggregates this.

### P4 — Developer machines accumulate invisible junk fastest
Docker images/volumes/build cache, Xcode DerivedData, device support symbols,
old simulators, Homebrew download caches, npm/yarn/pnpm stores, pip/conda,
cargo, gradle/maven caches, node_modules graveyards. Individually small-ish,
collectively often 50–150 GB. All of it lands in "System Data" or "Developer"
with no itemization.

### P5 — Cleaning requires knowledge users don't have
Some junk is deletable by the user today (`~/Library/Caches`). Some requires
admin rights (`/Library/Caches`, `/private/var/log`, other users' trashes,
Time Machine local snapshots). Some must **never** be touched (the sealed
system volume, swap files, firmlink targets, SIP-protected paths). Users cannot
tell these apart — and the consequences of guessing wrong range from re-login
annoyance to an unbootable system.

### P6 — Existing third-party cleaners have earned distrust
The category is polluted by scareware and bloat: apps that are 200+ MB
themselves, nag with subscriptions, invent "threats", or delete overly
aggressively. There is room for a tool that is tiny, honest, transparent about
*why* something is safe to delete, and conservative by default.

## Who is the user?

1. **Primary — developers on Macs** (highest junk accumulation, most comfort
   with granting permissions, immediately understand "Docker.raw is 60 GB").
2. **Secondary — power users** whose 256/512 GB SSDs are perpetually full.
3. **Tertiary — everyday users** who just want a big, safe "clean" button and
   an honest explanation of System Data.

## The gap we fill

| Need | Storage Settings | Finder | Existing cleaners | **This app** |
|------|:---:|:---:|:---:|:---:|
| Accurate, current disk usage | ✕ | partial | partial | ✓ |
| System Data breakdown | ✕ | ✕ | partial | ✓ |
| True per-app footprint | ✕ | ✕ | partial | ✓ |
| Dev-tool awareness (Docker, Xcode, package caches) | ✕ | ✕ | weak | ✓ |
| Explicit safety tiers incl. "never touch" | ✕ | ✕ | ✕ | ✓ (core UX) |
| Tiny footprint, no bloat | — | — | ✕ | ✓ (< 20 MB) |
| Transparent "why is this safe" explanations | ✕ | ✕ | ✕ | ✓ |

## Constraints inherited from the platform

These shape the whole design and are covered in later docs:

- **SIP & the Sealed System Volume** make system files genuinely undeletable —
  good: we surface them as *Essential* rather than pretending.
- **TCC / Full Disk Access** is required to even *read* much of the disk
  (Mail, Safari data, Time Machine metadata). Onboarding must handle this.
- **Root operations** need a privileged helper (`SMAppService` daemon) — a
  hard security-engineering problem we take seriously ([08](08-privileged-operations.md)).
- **APFS** (clones, sparse files, snapshots, purgeable space) means naive
  `du`-style sizing over-reports and deleting a cloned file frees nothing.
  Sizing must be block-aware ([07](07-scan-engine.md)).
