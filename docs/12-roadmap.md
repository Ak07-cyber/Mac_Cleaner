# 12 — Roadmap

Phased so that every phase ends with something runnable and honest; risk
(security, data loss) is front-loaded where design lock-in matters and
deferred where isolation makes it safe to defer.

## Phase 0 — Skeleton & ground truth (≈ 1 week)

**Goal:** empty-but-real project proving the architecture's bones.

- Repo scaffolding per [04 §layout](04-tech-stack.md); Xcode project, CI
  (build + test + app-size gate), code signing plumbing.
- `CoreScan` spike: fts wrapper walking the home directory with physical
  sizing; benchmark harness + fixture-zoo generator (sparse/hardlink/clone
  trees with computed ground truth).
- **Exit criteria:** scan of `~` completes with sizes within 2% of `du -A`
  ground truth on fixtures; CI green; app launches showing a number.
- **Decisions closed here:** GRDB vs raw SQLite (measure size); Tuist vs
  plain xcodeproj.

## Phase 1 — Read-only truth-teller (≈ 2–3 weeks)

**Goal:** the app *explains* the disk perfectly; deletes nothing yet.
Shippable as a preview build — a read-only cleaner cannot hurt anyone.

- Full multi-root scan (user + Data-volume system roots + volumes),
  streaming UI, reconciliation line ([07](07-scan-engine.md)).
- RulesEngine + first catalog tranche: caches, logs, trash, Xcode,
  package managers (the 🟢 backbone of [06](06-cleanable-locations-catalog.md)).
- Home screen with three tier cards (sizes live; Clean buttons disabled with
  "coming next" state), System Data view v1 (ranked list, no sunburst yet).
- FDA onboarding flow with live grant detection.
- Snapshot persistence + History view skeleton.
- **Exit criteria:** on the reference dev machine, ≥ 85% of System Data bytes
  attributed; residual line < 8%; scan < 90 s cold. Catalog validation test
  suite green (four-strings rule enforced).

## Phase 2 — 🟢 cleaning (≈ 2 weeks)

**Goal:** the Free-to-Clean tier works end-to-end. Still zero elevated code.

- CleanupExecutor: trash/direct/command strategies, pre-flight re-stat,
  guards (in-use detection, min-age), result sheet with statfs-verified
  freed bytes, audit log writing (intent-then-outcome, [10 §invariants](10-data-model.md)).
- Review & Clean flow UI with default-selection policy ([05](05-safety-classification.md)).
- Docker + simctl + brew integrations (all user-level) → Developer view.
- AppFootprint + Applications view + orphan detection.
- Large & Old Files view.
- **Exit criteria:** fixture-tree cleans are byte-exact and idempotent;
  in-use guard demonstrably prevents deletion of an open cache; zero
  deletions outside plan in fs-event recordings of test runs.

## Phase 3 — 🟠 admin tier & helper (≈ 2–3 weeks, security-review gated)

**Goal:** the full three-tier product. The scary one — paced accordingly.

- Helper target: SMAppService registration, XPC listener, audit-token
  code-sign verification, PathPolicy + adversarial test suite
  ([08](08-privileged-operations.md)) — **PathPolicy tests written before
  PathPolicy code** (TDD is non-negotiable exactly here).
- `validatePlan`/`execute` flow, confirmation-sheet-from-verdicts UX,
  Touch ID gate, helper audit log + merge into History.
- 🟠 catalog tranche: `/Library/Caches`, system logs, other-volume trashes,
  TM snapshot thinning, unified-log purge (opt-in).
- Helper lifecycle UX: install explainer, health in Settings, uninstall.
- System Data sunburst + trend chart (≥ 2 snapshots now exist in the wild).
- **Exit criteria:** external-eyes security review of helper (at minimum a
  structured self-review against [08's threat model](08-privileged-operations.md)
  + the adversarial suite: symlink races, `..`/unicode tricks, PID-reuse,
  downgrade attacks — all with regression tests). No P0/P1 open.

## Phase 4 — v1.0 polish & release (≈ 2 weeks)

- Onboarding final pass; empty/degraded states; accessibility audit
  (VoiceOver walkthrough of every flow); localization scaffolding check.
- Performance pass against [07's budgets](07-scan-engine.md) on the three
  reference profiles; memory ceiling verified.
- DMG pipeline: notarization, stapling, checksums, landing page; SECURITY.md;
  notify-only update check decision finalized ([11](11-security-privacy.md)).
- App-size final audit vs the 20 MB budget ([04](04-tech-stack.md)).
- **Ship v1.0.**

## Post-1.0 backlog (unordered, revisit with real-user feedback)

- Custom treemap visualization (replace sunburst).
- Menu-bar extra with free-space glance + scheduled *scan* (notify, never act).
- Duplicate finder (content-hash with APFS-clone awareness — clones are NOT
  duplicates; this is why it's post-1.0).
- Full app uninstaller (today we only surface leftovers).
- FSEvents incremental rescan; background snapshot diffing.
- Sparkle-based auto-update if maintenance cadence justifies it.
- Additional ecosystems: Android Studio, Unity, JetBrains Toolbox variants,
  ML model caches (HuggingFace `~/.cache/huggingface`, Ollama models).
- Localization beyond English.

## Timeline summary

| Phase | Duration | Cumulative | Milestone |
|-------|----------|------------|-----------|
| 0 | 1 w | 1 w | Architecture proven, CI green |
| 1 | 2–3 w | ~4 w | Read-only truth-teller (previewable) |
| 2 | 2 w | ~6 w | 🟢 cleaning live |
| 3 | 2–3 w | ~9 w | Full three-tier product, helper security-reviewed |
| 4 | 2 w | ~11 w | **v1.0 shipped** |

Solo-developer estimates at sustainable pace; parallelizable if more hands
join (catalog authoring, UI, and helper are cleanly separable workstreams —
that separability is a deliberate property of [03](03-architecture.md)).
