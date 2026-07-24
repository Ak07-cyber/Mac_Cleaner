# 06 — Cleanable Locations Catalog (Knowledge Base)

This is the domain knowledge the whole product runs on: **where the bytes
hide**, what they are, and which tier they belong to. In code this becomes
`catalog.json` ([10-data-model.md](10-data-model.md) has the schema); this doc
is the human-readable master list and must stay in sync with it.

Legend: 🟢 free-to-clean · 🟠 requires-admin · 🔴 essential/locked ·
✅ default-selected · ⬜ opt-in

---

## A. The "System Data" breakdown

"System Data" ≈ everything on disk minus (Apps + user media categories Apple
recognizes + sealed macOS). Our scanner attributes it to concrete buckets:

### A1. Caches
| Path | What | Tier |
|------|------|------|
| `~/Library/Caches/*` | per-app user caches (often 5–20 GB) | 🟢✅ (per-app items) |
| `/Library/Caches/*` | system-domain app caches | 🟠✅ |
| `/System/Library/Caches` | OS caches (dyld shared cache lives here on Intel; mostly sealed) | 🔴 |
| `~/Library/Containers/*/Data/Library/Caches` | sandboxed-app caches (each container has its own) | 🟢✅ |
| `~/Library/Group Containers/*/Library/Caches` | app-group caches | 🟢✅ |
| `/private/var/folders/*/*/C/**` | per-user "Darwin user cache" (`$TMPDIR/../C`) | 🟢⬜ (OS rebuilds; some apps misuse it for state → opt-in) |
| `~/Library/Application Support/*/Cache*` (Electron apps: Slack, Discord, VS Code, Chrome profiles…) | Electron/Chromium caches hiding outside `~/Library/Caches` — frequently the biggest user-cache offender | 🟢✅ (pattern-matched: `Cache`, `Code Cache`, `GPUCache`, `DawnCache`, `Service Worker/CacheStorage`) |

### A2. Logs & diagnostics
| Path | What | Tier |
|------|------|------|
| `~/Library/Logs` | user app logs | 🟢✅ |
| `/Library/Logs` | system-domain logs, `DiagnosticReports` | 🟠✅ |
| `/private/var/log` | unified system logs, `asl`, install.log | 🟠✅ (keep last 24 h: `minAgeDays: 1`) |
| `/private/var/db/diagnostics` + `/private/var/db/uuidtext` | unified logging store (can hit multiple GB) | 🟠⬜ (via `log erase` semantics — helper-only; opt-in because it destroys debugging history) |
| `~/Library/Logs/DiagnosticReports`, `/Library/Logs/DiagnosticReports` | crash/spin/jetsam reports | 🟢✅ / 🟠✅ |

### A3. Time Machine & APFS overhead
| Item | What | Tier |
|------|------|------|
| Local TM snapshots (`tmutil listlocalsnapshots /`) | hourly APFS snapshots when TM is on; each pins deleted data — routinely 5–30 GB of "System Data" | 🟠⬜ (they are a safety net; explain trade-off, delete via helper `tmutil deletelocalsnapshots`) |
| Purgeable space | APFS-managed reclaimable-on-demand bytes | 🔴 (OS-managed dynamic — *report* it so numbers reconcile; macOS frees it under pressure) |
| Swap / VM | `/private/var/vm/swapfile*`, `sleepimage` | 🔴 (OS-managed dynamic) |

### A4. iOS / device data
| Path | What | Tier |
|------|------|------|
| `~/Library/Application Support/MobileSync/Backup/*` | iPhone/iPad backups — can be 10–100 GB | 🟢⬜ (**never default** — may be the only copy; show per-device with date) |
| `~/Library/Developer/Xcode/iOS DeviceSupport/*` (+ watchOS/tvOS) | debug symbols per attached-device OS version; ~2–5 GB each, safe — regenerated on next device attach | 🟢✅ (keep newest per device via guard) |

### A5. Mail, Safari, Spotlight
| Path | What | Tier |
|------|------|------|
| `~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads` | attachment preview copies | 🟢⬜ |
| Mail message stores (`~/Library/Mail`) | actual mailboxes | 🔴 (user data) |
| Safari caches (inside its container) | website data | 🟢⬜ (logs out sites) |
| `/System/Volumes/Data/.Spotlight-V100` | Spotlight index | 🔴 (OS-managed; deleting just triggers full reindex) |

---

## B. Developer junk (the biggest wins on dev machines)

### B1. Docker (& friends)
| Item | Path | Notes | Tier |
|------|------|-------|------|
| Docker Desktop disk image | `~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw` | Sparse: `st_size` may say 64 GB while blocks say 20 GB — report physical, show both. Shrinks only via in-VM prune + (older versions) image compaction | container file itself 🔴-adjacent (listed under Docker section, not directly deletable); contents cleaned via docker CLI 🟢 |
| Dangling images, stopped containers, build cache | via `docker system df` | `docker image prune` / `builder prune` | 🟢✅ (dangling+cache) |
| Unused-but-tagged images | 〃 | `docker image prune -a` | 🟢⬜ |
| Volumes | 〃 | **may hold databases** | 🟢⬜ with strong warning |
| OrbStack data | `~/.orbstack`, `~/Library/Group Containers/HUAQ24HBR6.dev.orbstack` | same treatment | 🟢 (via orb CLI) |
| Colima/Lima VMs | `~/.colima`, `~/.lima` | whole-VM images | 🟢⬜ |

### B2. Xcode
| Path | What | Tier |
|------|------|------|
| `~/Library/Developer/Xcode/DerivedData` | build products/indexes; the classic | 🟢✅ |
| `~/Library/Developer/Xcode/Archives` | app archives + dSYMs | 🟢⬜ (needed to symbolicate shipped builds!) |
| `~/Library/Developer/CoreSimulator/Devices` | simulators; `simctl list` → *unavailable* ones | 🟢✅ (unavailable) / 🟢⬜ (available, via `simctl delete`) |
| `~/Library/Developer/CoreSimulator/Caches` | simulator runtime caches (dyld caches per runtime — huge) | 🟢✅ |
| `~/Library/Caches/com.apple.dt.Xcode` | Xcode's own cache | 🟢✅ |
| `~/Library/Developer/Xcode/UserData/Previews` | SwiftUI preview simulators | 🟢✅ |
| Old toolchains/runtimes in `/Library/Developer/CoreSimulator/Profiles/Runtimes` | disk images per downloaded runtime | 🟠⬜ (`xcrun simctl runtime delete`) |

### B3. Package-manager & build caches
| Tool | Path | Tier |
|------|------|------|
| Homebrew | `~/Library/Caches/Homebrew` (+ `brew cleanup` for old kegs) | 🟢✅ |
| npm | `~/.npm/_cacache` | 🟢✅ |
| pnpm | `~/Library/pnpm/store` (content-addressed store — only orphaned entries via `pnpm store prune`) | 🟢✅ via CLI |
| yarn | `~/Library/Caches/Yarn` | 🟢✅ |
| pip | `~/Library/Caches/pip` | 🟢✅ |
| conda | `~/opt/*/pkgs`, `~/.conda/pkgs` | 🟢⬜ |
| cargo | `~/.cargo/registry/cache`, `~/.cargo/git` (registry *src* rebuilds from cache) | 🟢✅ |
| gradle | `~/.gradle/caches` | 🟢✅ |
| maven | `~/.m2/repository` | 🟢⬜ (re-download can be slow on big orgs' repos) |
| CocoaPods | `~/Library/Caches/CocoaPods`, `~/.cocoapods/repos` | 🟢✅ |
| SwiftPM | `~/Library/Caches/org.swift.swiftpm` | 🟢✅ |
| Go | `$GOPATH/pkg/mod/cache` (`go clean -modcache`) | 🟢⬜ (needs CLI due to read-only perms) |
| uv/poetry/bundler/composer… | respective cache dirs | 🟢✅ (rule-per-tool, added incrementally) |

### B4. Misc dev
| Item | Path | Tier |
|------|------|------|
| `node_modules` graveyards | any `node_modules` whose parent project untouched > 90 days (heuristic, shown in a dedicated "old projects" list) | 🟢⬜ |
| JetBrains caches | `~/Library/Caches/JetBrains/*` | 🟢✅ |
| VS Code extensions cache / Copilot logs | `~/.vscode`, app-support caches | 🟢✅ (cache subpaths only) |
| Android | `~/.android/avd` (emulators), `~/Library/Android/sdk/system-images` | 🟢⬜ |

---

## C. General user junk
| Item | Path | Tier |
|------|------|------|
| Trash (all volumes) | `~/.Trash`, `/Volumes/*/.Trashes/<uid>` | 🟢✅ (> 7 days) ; other users' trashes 🟠⬜ |
| Downloads installers | `~/Downloads/*.{dmg,pkg,iso}` older than 30 days | 🟢⬜ (list them; users forget 8 GB of installers) |
| QuickLook thumbnails | `/private/var/folders/*/*/C/com.apple.QuickLook.thumbnailcache` | 🟢✅ |
| Saved application state | `~/Library/Saved Application State` | 🟢⬜ (loses window restoration) |
| Font caches | `/private/var/folders/.../com.apple.FontRegistry` | 🟢✅ |
| Orphaned app leftovers | `Application Support`/`Caches`/`Containers`/`Preferences` entries with no installed owner (AppFootprint detects) | 🟢⬜ |
| Old iOS firmware | `~/Library/iTunes/iPhone Software Updates` | 🟢✅ |
| Screen-recording temp, `~/Movies/TV`, partial downloads (`*.download`, `*.crdownload` > 7 days) | various | 🟢⬜ |

---

## D. Essential / locked — shown, never deletable (🔴)

So the home screen's third section can *explain* the machine:

- **Sealed system:** `/System/Volumes/Preboot`, cryptexes (`/System/Volumes/Preboot/Cryptexes` — dyld caches live here on Apple Silicon, multi-GB), the signed system volume snapshot itself (≈ the "macOS 30.63 GB" line).
- **Firmlink illusions:** `/System/Volumes/Data` is the real writable disk; the scanner must traverse the Data volume and **not** double-count through firmlinks ([07](07-scan-engine.md)).
- **OS-managed dynamic:** swap & sleepimage (`/private/var/vm`), purgeable space, Spotlight index, local snapshot *overhead* (reported under A3), `/private/var/db` (TCC, launchd, config — breaking any of it = broken Mac), keychains.
- **User data:** Documents, Desktop, Photos libraries (`.photoslibrary` shown as one item with size — *never* enumerated inside by default for privacy), Mail stores, iCloud Drive local material (badged "syncs with iCloud — deleting here deletes everywhere").

---

## Catalog maintenance rules

1. Every entry needs the four explanation strings before it ships ([05](05-safety-classification.md)).
2. New macOS / Xcode / Docker releases: review this doc + catalog within a
   release cycle; paths get `introducedIn`/`deprecatedIn` OS-version fields.
3. Sources of truth for additions: real machines' `System Data` residuals
   (scanner's "Unrecognized" bucket is our own to-do list), not blog posts.
4. A rule that ever matches user documents in the wild is a P0 bug: add a
   regression fixture reproducing the layout and tighten the matcher.
