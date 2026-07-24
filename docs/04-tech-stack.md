# 04 — Tech Stack

## Decision summary

| Concern | Choice | Rejected alternatives & why |
|---------|--------|------------------------------|
| Language | **Swift 6** (strict concurrency) | Obj-C (verbosity, no actors); Rust core + Swift shell (FFI complexity not justified — fts + stat is fast enough in Swift) |
| UI | **SwiftUI**, AppKit interop where needed (`NSOpenPanel`, menu-bar extra, treemap canvas later) | Electron (~150–300 MB — violates the entire premise); Tauri (smaller but still a webview + IPC layer; ~10× our budget once assets included); Catalyst (pointless — we're Mac-only) |
| Min deployment | **macOS 14 (Sonoma)** | 13 would add `@Observable` back-compat shims; 26-only would shrink audience for no architectural gain. `SMAppService` needs 13+, `@Observable` needs 14+ → 14 is the sweet spot. Revisit at Phase 3. |
| Concurrency | Swift structured concurrency (async/await, actors, `AsyncStream`) | GCD (harder to reason about cancellation/backpressure) |
| Traversal | `fts(3)` C API wrapped in Swift | `FileManager.enumerator` (2–5× slower at 10⁶ files); `find`/`du` subprocesses (no structured output, no cancellation, spawn overhead) |
| Privileged ops | `SMAppService.daemon` + `NSXPCConnection` | `AuthorizationExecuteWithPrivileges` (deprecated, insecure); shelling `sudo` (no); embedded `osascript` admin prompts (fragile, phishing-adjacent UX) |
| Persistence | SQLite (via **GRDB**, or raw SQLite3 if GRDB's ~1 MB dents the budget — measure in Phase 1) | SwiftData (young, heavier, migration risk); Core Data (boilerplate); JSON files (audit log needs queryability) |
| Rules catalog format | JSON bundled in app resources, versioned schema | Plist (poor diff ergonomics); server-fetched rules (no network component in v1 — privacy stance) |
| Dependency policy | **Zero third-party runtime deps** except (maybe) GRDB. Everything else is OS frameworks. | Every dependency is size, attack surface, and notarization risk |
| Distribution | **Developer ID + notarization**, direct download (DMG) + Sparkle-free custom updater *or* plain "download new version" in v1 | Mac App Store (sandbox incompatible — see 11); Sparkle adds ~2 MB + XPC services, decide at Phase 4 |
| CI/build | Xcode project generated/managed by **Tuist or plain xcodeproj** (decide Phase 0); GitHub Actions: build, test, notarize | — |

## App-size budget (hard limit: 20 MB installed)

The premise of the product includes "the cleaner must not be bloat". Budget:

| Component | Budget |
|-----------|--------|
| Main app binary (arm64 + x86_64 universal) | ≤ 8 MB |
| Privileged helper binary | ≤ 0.5 MB |
| Rules catalog JSON | ≤ 0.3 MB |
| Assets (SF Symbols are free; icon set, a few illustrations) | ≤ 4 MB |
| GRDB (if kept) | ≤ 1.5 MB |
| Headroom | remainder |

Enforcement: CI step fails the build if the installed `.app` exceeds 20 MB.
Tactics: SF Symbols instead of raster art everywhere; no bundled fonts;
`-Osize` where hot paths allow; strip symbols in release; audit
`.app` contents each release.

## Memory / CPU budget

- Scan working set < 150 MB even at ~2 M file nodes → CoreScan does **not**
  retain a node per file; it aggregates per-directory rollups and only
  materializes nodes above a size floor (default 1 MB) plus catalog matches.
- Idle (post-scan) < 80 MB; UI shows aggregates, drill-down re-queries the
  snapshot DB rather than holding the tree in RAM.
- Scan runs at `.utility` QoS; must stay usable on a fan-less M1 Air without
  making the machine feel busy.

## Frameworks we lean on (all OS-provided, zero size cost)

- `Foundation` / `FileManager` / POSIX (`fts`, `stat`, `statfs`, `getattrlist`)
- `ServiceManagement` (`SMAppService`) — helper lifecycle
- `os.log` + `OSSignposter` — logging & scan performance tracing
- `AppKit` bridges: `NSWorkspace` (running apps, Trash, app icons),
  `NSMetadataQuery`/Spotlight (app discovery fallback)
- `LocalAuthentication` — Touch ID confirmation UX for destructive batches
  (defense-in-depth on top of helper install auth)
- `Charts` (Apple's) — storage breakdown visuals; native and free
- `UniformTypeIdentifiers` — file-kind classification for the large-files view

## External CLI tools we invoke (never bundle)

| Tool | Used for | If absent |
|------|----------|-----------|
| `docker` | `system df`, prune actions | Docker section hidden; Docker.raw still sized via file scan |
| `tmutil` | list/delete local snapshots (delete via helper) | always present (OS) |
| `xcrun simctl` | simulator inventory | Xcode section falls back to raw dir rules |
| `brew` | `cleanup --dry-run` accuracy | brew cache handled by plain dir rule |

Invocation rules: absolute paths resolved via `/usr/bin/env` lookup **once**,
no shell interpolation of user data, JSON output flags wherever the tool
offers them, hard timeouts, output size caps.

## Testing stack

- Unit: Swift Testing (Xcode 16+) for RulesEngine, PathPolicy, sizing math.
- **PathPolicy gets exhaustive adversarial tests** (symlink escapes, `..`
  traversal, unicode normalization tricks, firmlink crossings) — this is the
  security-critical surface.
- Integration: fixture directory trees built in `NSTemporaryDirectory()` with
  sparse files, hard links, clones (`clonefile(2)`) to validate sizing.
- UI: XCUITest smoke flows (scan → select → clean on a fixture tree).
- Helper: XPC contract tests against a debug build of the helper running
  unprivileged in a test harness.

## Repo layout (planned)

```
Mac_Cleaner/
├── docs/                      ← this context bank
├── Project.swift / *.xcodeproj
├── Apps/
│   ├── MacCleaner/            ← SwiftUI app target
│   └── Helper/                ← privileged helper target (minimal deps)
├── Packages/
│   ├── CoreScan/
│   ├── RulesEngine/           ← includes Resources/catalog.json
│   ├── AppFootprint/
│   ├── Integrations/
│   ├── CleanupKit/            ← CleanupExecutor + plan types + XPC contract
│   └── Persistence/
└── Tests/ (per package + integration fixtures)
```
