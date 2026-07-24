# 13 — Risks & Open Questions

## Top risks, ranked by (likelihood × damage)

### R1 — We delete something a user needed  ☠️ existential
One incident of real data loss ends a trust-based product. Mitigations are
layered through the whole design: conservative default selections
([05](05-safety-classification.md)), four-strings explanations, trash-first
strategies, in-use/min-age guards, PathPolicy even against ourselves
([08](08-privileged-operations.md)), audit-before-delete
([10 §invariants](10-data-model.md)), fixture regressions per incident
([11 §abuse review](11-security-privacy.md)). Residual risk accepted: opt-in
items (iOS backups, Docker volumes) where the user explicitly overrides
warnings — the UI copy there is our last line.

### R2 — Helper vulnerability turns us into a root escalation vector  ☠️
A signed root helper is a juicy target. Mitigations in
[08](08-privileged-operations.md): audit-token signature checks, compiled-in
PathPolicy (blast-radius cap even when auth is bypassed), fd-relative
deletion, version handshake, adversarial test suite written before the code,
external-eyes review gate in [12 Phase 3](12-roadmap.md). Residual: unknown
XPC/framework CVEs — mitigated by the tiny surface (5 methods) and hotfix
process ([11 §disclosure](11-security-privacy.md)).

### R3 — macOS updates silently change the rules  ⚠️ recurring tax
Every OS release moves caches, adds TCC classes, changes APFS behavior,
re-seals paths. A cleaner with a stale catalog gets *wronger over time*.
Mitigations: catalog-as-data with OS-version fields ([10](10-data-model.md)),
the residual/"Unrecognized" bucket as a built-in drift detector
([07 §reconciliation](07-scan-engine.md)), beta-OS smoke runs each June/Sept.
Accepted: we will always trail new OS releases by days-to-weeks.

### R4 — Sizing wrong in public  ⚠️ credibility
One screenshot of "app says 30 GB, Finder says 12 GB" is lethal for a product
whose pitch is honesty. Mitigations: physical-blocks sizing, clone/sparse/
hardlink handling, reporting *actual* statfs deltas after cleaning instead of
promised estimates ([07](07-scan-engine.md)). The reconciliation footer makes
our own math auditable by every user.

### R5 — TCC/FDA friction kills onboarding  ⚠️ adoption
Full Disk Access is a scary ask before we've shown value. Mitigation: scan
first *without* FDA, show what we can, quantify the gap ("2 unreadable areas")
and let the value justify the grant ([09 §onboarding](09-ui-ux.md)). Metric to
watch in beta: % of users granting FDA after first scan.

### R6 — Scope creep toward bloatware  ⚠️ identity
The category's gravity pulls toward "optimizers", menu-bar RAM gauges,
subscriptions. Defenses: non-goals in [02](02-solution-overview.md), the
20 MB CI gate ([04](04-tech-stack.md)) as a *structural* anti-bloat forcing
function, copywriting rules in [09](09-ui-ux.md).

### R7 — Docker/OrbStack/Colima internals shift under us  ▵ contained
Their layouts and CLIs change. Contained by: integrations degrade to plain
directory rules when probing fails ([03 §Integrations](03-architecture.md));
worst case a section hides rather than lies.

### R8 — Solo-dev bus factor / estimate slip  ▵
11-week plan with the helper phase most likely to slip (security review is
not compressible). Acceptable: Phases 1–2 are independently shippable value.

## Open questions (decide by phase noted)

| # | Question | Leaning | Decide by |
|---|----------|---------|-----------|
| Q1 | GRDB vs raw SQLite3 | GRDB if it stays under ~1.5 MB in release strip | P0 |
| Q2 | Tuist vs plain xcodeproj | plain xcodeproj (fewer moving parts, solo dev) | P0 |
| Q3 | App name (final) & bundle-id/team | — | P1 (affects helper Mach service name — annoying to change later) |
| Q4 | Show purgeable space inside 🔴 card vs separate strip in disk header | separate strip (it's neither junk nor essential-file) | P1 |
| Q5 | "Unrecognized" bucket UI: own section vs inside System Data view | inside System Data, labeled "Other (unindexed)" | P1 |
| Q6 | Browser-cache cleaning per-browser granularity (Safari needs FDA; Chrome profiles multiple) | per-browser rows, all ⬜ opt-in | P2 |
| Q7 | `log erase` exposure at all (destroys debugging history; support-risk) | ship dark in catalog (`defaultSelected:false`, hidden flag), enable in a point release if demand | P3 |
| Q8 | Distribution licensing: free? one-time purchase? | free during beta; one-time purchase ≤ $15 if sustainable — **never subscription** | P4 |
| Q9 | Sparkle auto-update vs notify-only long-term | notify-only until cadence proves painful | post-1.0 |
| Q10 | Support OrbStack/Colima at v1 or fast-follow | detect + size at v1 (cheap); prune actions fast-follow | P2 |

## Assumptions we're consciously making

1. macOS 14+ covers the target audience (devs update fast). Checked against
   real interest during beta; floor can drop to 13 with `@Observable` shims
   if evidence demands.
2. Users will grant FDA once value is demonstrated (R5 metric validates).
3. `fts` remains the fastest stable traversal API; if a future macOS breaks
   it, `getattrlistbulk` is the fallback (higher effort, similar perf).
4. Apple keeps allowing non-sandboxed Developer-ID cleaners with helpers.
   (If notarization policy ever tightens against the category, the read-only
   truth-teller mode of Phase 1 remains fully shippable — a real fallback
   product, not a consolation.)

## What we will NOT do even if asked nicely

Recorded so future-us has something to point at:

- No telemetry/analytics, however anonymized ([11](11-security-privacy.md)).
- No auto-clean, however requested ("scheduled scan" may notify only).
- No fear-based UI, "critical issues found", or red badge counts.
- No subscriptions for local functionality.
- No deleting anything the catalog can't explain in four honest strings.
