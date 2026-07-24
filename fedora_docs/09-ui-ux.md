# 09 — UI / UX (Fedora)

Same product face as macOS ([../docs/09](../docs/09-ui-ux.md)): calm,
honest, native. Here "native" means **GNOME HIG + libadwaita** — the app
should feel like it shipped with Fedora Workstation.

## Structure

`AdwApplicationWindow` + `AdwNavigationSplitView`:

```
Sidebar                          Detail
├── Overview          ←──────    the three tier cards + disk header
├── Applications                 RPM + Flatpak true footprint
├── System & /var                the "where did / go" breakdown
├── Developer                    Podman/Docker, toolchains, caches
├── Snapshots                    btrfs/snapper/Timeshift (+ ostree on atomic)
├── Large & Old Files
└── History                      audit log + trend
```

Adaptive: collapses to `AdwNavigationView` below ~720 px (HIG); usable on
a half-tiled 1366×768 laptop.

## Overview (home)

- **Disk header**: one stacked `GtkLevelBar`-style custom bar per mounted
  filesystem of interest (`/`, `/home` when separate): segments = apps /
  user files / 🟢 / 🟠 / 🔴 / snapshot-pinned / free. A footnote reconciles
  against `statvfs` (the honesty line). tmpfs volumes annotated "RAM — not
  your disk".
- **Three tier cards** (AdwPreferencesGroup-style, same copy discipline as
  macOS — the 🟠 card says the password is "about permission, not risk"):

```
🟢 Free to Clean                                   14.8 GB   [Review & Clean]
🟠 Requires Admin Password                          11.2 GB   [Review & Clean…]
🔴 Essential — Protected by Fedora Cleaner          61.3 GB   [See Breakdown]
```

- 🔴 card wording differs from macOS deliberately: "Protected by Fedora
  Cleaner" (our policy is the lock; [05](05-safety-classification.md)) —
  with the rpm-verified `/usr` proof line for credibility.
- Every view cleans in place ([05 §views](05-safety-classification.md));
  the Overview cards are just the biggest handles.

## Review & Clean flow

Mirror of macOS: category checklist → per-row four-string explanation
popover (+ "the command this wraps" line for auditability — e.g.
"equivalent to `flatpak uninstall --unused`") → Clean button with exact
total → progress → result with `statvfs`-verified freed bytes, skipped
(in-use), failed. 🟠 batches: single polkit dialog (`auth_admin_keep`
covers the batch; kernel/snapshot classes re-prompt by design). "Open in
Files" via `org.freedesktop.FileManager1` everywhere.

In-use handling: container-backed items show "in use by container X —
stop it to clean"; running Flatpaks detected via `flatpak ps` with a
"Quit & Clean" convenience (graceful, never `kill -9`).

## System & /var view (the differentiator)

Ranked breakdown mirroring [06 §A](06-cleanable-locations-catalog.md):
journal, DNF caches, kernels (with "keeping 6.15.4 (running) + 6.15.3
(fallback)" always visible), Flatpak runtimes, container storage,
coredumps/ABRT, `/var/tmp`, "Other/unindexed". **Cleanable in place** —
checkboxes on every 🟢/🟠 row, one Clean bar, mixed-tier = user-tier first
then one authenticated service batch; 🔴 rows (rpmdb, `/usr`, active
journal…) disabled-with-why. Sunburst chart deferred to Phase 3 (list
first — this audience reads numbers).

## Applications view

Sortable list: name ▸ source badge (RPM/Flatpak) ▸ install size ▸ data ▸
cache (🟢 highlighted) ▸ total ▸ last used. Rows expand to attributed
paths with tier badges. Orphan section: "Leftovers from 12 removed apps".
Flatpak per-app data (`~/.var/app`) shown under its app, exact by
construction.

## Developer view

Cards per detected ecosystem: **Containers** (podman rootless + system,
docker; `system df` tables; prune classes with per-class consent; volumes
behind an explicit warning), **Toolchains** (cargo/npm/pip/gradle/ccache/go
rows), **ML models** (HF/Ollama, sizes only, opt-in), **Toolbox/distrobox**
(unused containers). Hidden when absent.

## Snapshots view

Only appears when snapper/Timeshift/ostree detected. Lists snapshots with
date, type (timeline/pre-post/ondemand/deployment), exclusive-space
estimate where qgroups allow (else "estimate unavailable"). Deletion 🟠
with clear copy about what a snapshot protects against. Atomic variants:
deployments list with base/rollback/pinned marked 🔴.

## History

Merged audit timeline (app log + service log; divergence flagged), trend
chart after ≥ 2 snapshots (`GtkDrawingArea`, no chart dependency).

## Onboarding

Lighter than macOS (no FDA!): first launch = welcome (what we never do:
no telemetry, no auto-delete, no network) → scan starts immediately.
The 🟠 tier's first use explains the service + polkit ("Fedora will ask
for your password — that's the system's own admin dialog"). Degraded
states designed: no service installed (CTA), SELinux denial (link to
diagnostics), atomic variant (dnf sections swap to rpm-ostree
automatically, silently).

## Visual & interaction standards

- libadwaita widgets only; system accent; dark/light both first-class;
  symbolic icons; flat learnable layout — no custom chrome.
- Tier colors: GNOME palette green/orange/red at low saturation, always
  paired with glyph + words (color-blind-safe rule inherited).
- Keyboard-complete; Orca/screen-reader tested; sizes announced in words.
- Localizable from day one (gettext); English shipped in v1.
- Copywriting rules identical to macOS §copywriting: no fear, no dark
  patterns, precise verbs ("Move to Trash" vs "Delete permanently" vs
  "Prune via Podman"), plus the Fedora addition: name the wrapped command.
