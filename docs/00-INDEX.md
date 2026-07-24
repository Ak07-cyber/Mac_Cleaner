# Mac Cleaner — Context Bank

This folder is the single source of truth for planning, architecture, and domain
knowledge for the Mac Cleaner application. Read documents in order the first
time; afterwards each doc stands alone as reference.

## Project one-liner

A tiny, native macOS app that shows exactly what is using disk space — including
the opaque "System Data" bucket — and lets the user safely delete junk, with a
strict three-tier safety model: **Free to Clean**, **Requires Admin**, and
**Essential (locked)**.

## Reading order

| # | Document | What it covers |
|---|----------|----------------|
| 01 | [Problem Statement](01-problem-statement.md) | Why macOS storage management is broken, user pain points |
| 02 | [Solution Overview](02-solution-overview.md) | What we are building, goals, non-goals, success criteria |
| 03 | [Architecture](03-architecture.md) | Process topology, modules, data flow, why this shape |
| 04 | [Tech Stack](04-tech-stack.md) | Language, frameworks, distribution, app-size budget |
| 05 | [Safety Classification](05-safety-classification.md) | The three home-screen categories and the rules that assign items to them |
| 06 | [Cleanable Locations Catalog](06-cleanable-locations-catalog.md) | The knowledge base: every path we scan, incl. System Data breakdown, Docker, dev caches |
| 07 | [Scan Engine](07-scan-engine.md) | Directory traversal, sizing (APFS-aware), per-app attribution, performance targets |
| 08 | [Privileged Operations](08-privileged-operations.md) | Admin-access deletions: helper daemon, XPC, path policy, threat model |
| 09 | [UI / UX](09-ui-ux.md) | Screens, home layout with the three categories, flows, copywriting rules |
| 10 | [Data Model](10-data-model.md) | Core types, rules schema, scan snapshots, persistence |
| 11 | [Security & Privacy](11-security-privacy.md) | TCC/Full Disk Access, signing, notarization, what we never do |
| 12 | [Roadmap](12-roadmap.md) | Phased delivery plan from MVP to v1.0 |
| 13 | [Risks & Open Questions](13-risks-open-questions.md) | Known hazards, mitigations, decisions still open |

## Ground rules for contributors (human or AI)

1. **Safety over savings.** We never delete anything whose loss could break the
   OS, an app's licensed state, or user data. When in doubt an item goes in a
   *safer* tier, never a riskier one.
2. **Native and tiny.** No Electron, no bundled runtimes. App-size budget and
   the reasons for it live in [04-tech-stack.md](04-tech-stack.md).
3. **The catalog is data, not code.** Cleanable locations are declarative rules
   ([06](06-cleanable-locations-catalog.md), schema in [10](10-data-model.md)).
   Adding a new junk location must never require touching engine code.
4. **The privileged helper trusts nobody.** It validates every path against its
   own compiled-in policy; it never executes an arbitrary delete sent by the UI
   ([08-privileged-operations.md](08-privileged-operations.md)).
5. Update the relevant doc in the same change that alters behavior. Stale docs
   are worse than no docs.
