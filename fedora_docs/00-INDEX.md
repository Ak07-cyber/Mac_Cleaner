# Fedora Cleaner — Context Bank

This folder is the planning and domain-knowledge source of truth for the
**Fedora Linux** counterpart of Mac Cleaner. It mirrors the structure of
[`../docs/`](../docs/00-INDEX.md) (the macOS app); shared product philosophy
lives there and is not repeated — this bank covers what is *different or
specific* to Fedora, plus everything needed to build the Linux app standalone.

## Project one-liner

A tiny, native GTK4 app for Fedora that shows exactly what is using disk
space — journald logs, DNF caches, old kernels, Flatpak runtimes, Podman
images, btrfs snapshot overhead — and lets the user safely clean it with a
strict three-tier model: **Free to Clean**, **Requires Admin (polkit)**, and
**Essential (locked)**. Everything cleanable is cleanable in-app — with or
without the admin password as the item requires; only genuinely restricted
items are locked.

## Reading order

| # | Document | What it covers |
|---|----------|----------------|
| 01 | [Problem Statement](01-problem-statement.md) | Why disk usage on Fedora is opaque; the `/var` black box, btrfs lies |
| 02 | [Solution Overview](02-solution-overview.md) | Goals, non-goals, success criteria for the Fedora app |
| 03 | [Architecture](03-architecture.md) | Process topology: GTK app + polkit'd D-Bus root service |
| 04 | [Tech Stack](04-tech-stack.md) | Rust + GTK4/libadwaita, packaging (RPM/COPR), size budget |
| 05 | [Safety Classification](05-safety-classification.md) | The three tiers under a polkit/SELinux world |
| 06 | [Cleanable Locations Catalog](06-cleanable-locations-catalog.md) | The knowledge base: journald, DNF, kernels, Flatpak, Podman, dev caches |
| 07 | [Scan Engine](07-scan-engine.md) | Traversal, btrfs/reflink-aware sizing, mount handling |
| 08 | [Privileged Operations](08-privileged-operations.md) | D-Bus system service, polkit policy, openat2 path safety |
| 09 | [UI / UX](09-ui-ux.md) | libadwaita screens; the three tier cards; GNOME HIG compliance |
| 10 | [Data Model](10-data-model.md) | Rust core types, catalog schema, persistence |
| 11 | [Security & Privacy](11-security-privacy.md) | polkit, SELinux, packaging integrity, no telemetry |
| 12 | [Roadmap](12-roadmap.md) | Phased delivery |
| 13 | [Risks & Open Questions](13-risks-open-questions.md) | Hazards, mitigations, open decisions |

## Ground rules (inherited from the macOS bank, restated)

1. **Safety over savings** — misclassification must fail safe; nothing can
   move an item out of the Essential tier.
2. **Native and tiny** — no Electron, no bundled runtimes; system GTK only.
3. **The catalog is data, not code.**
4. **The privileged service trusts nobody** — its own path policy, its own
   re-validation, polkit on every method.
5. Docs update in the same change as behavior.

## Relationship to the macOS project

Same product thesis, same three-tier UX, same honesty rules ("the numbers
must add up", four explanation strings per rule). Independent codebase — the
platforms share no code, only the catalog *schema* and this documentation
discipline. Where a doc here says "same as macOS", the macOS doc is
normative.
