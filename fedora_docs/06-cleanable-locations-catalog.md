# 06 — Cleanable Locations Catalog (Fedora Knowledge Base)

Master list of where the bytes hide on Fedora, mirrored into `catalog.json`.
Legend: 🟢 free-to-clean · 🟠 requires-admin · 🔴 essential/locked ·
✅ default-selected · ⬜ opt-in

---

## A. The "/var & system" breakdown (Fedora's System Data)

### A1. Journald & logs
| Item | Path / mechanism | Tier |
|------|------------------|------|
| System journal | `/var/log/journal/<machine-id>/system*` via `journalctl --vacuum-size=500M` (never raw rm — corrupts) | 🟠✅ |
| User journals | same dir, `user-*.journal` (root-owned despite name) | 🟠✅ |
| Active journal file | currently-written file | 🔴 (managed by vacuum, not deletion) |
| Legacy syslogs | `/var/log/*.log{,.N}`, `dnf.log*`, `boot.log*` older than 7 d | 🟠✅ |
| ABRT crash data | `/var/spool/abrt`, `/var/tmp/abrt` > 7 d | 🟠✅ (< 7 d ⬜ — may be mid-report) |
| systemd-coredump | `/var/lib/systemd/coredump` (zstd cores) | 🟠✅ |

### A2. Package management
| Item | Path / mechanism | Tier |
|------|------------------|------|
| DNF4 cache | `/var/cache/dnf` | 🟠✅ |
| DNF5/libdnf5 cache | `/var/cache/libdnf5` | 🟠✅ |
| Old kernels | `dnf remove --oldinstallonly --setopt protect_running_kernel=1`; floor = running + newest fallback (hard-enforced guard) | 🟠✅ |
| Orphaned deps | `dnf autoremove` — **preview list shown; each package a checkbox** | 🟠⬜ (autoremove lies sometimes; user reviews) |
| RPM db, dnf history | `/var/lib/rpm`, `/var/lib/dnf` | 🔴 |
| PackageKit cache | `/var/cache/PackageKit` (GNOME Software offline updates) | 🟠✅ (aged) |

### A3. Flatpak
| Item | Mechanism | Tier |
|------|-----------|------|
| Unused runtimes/extensions (system) | `flatpak uninstall --unused` | 🟠✅ |
| Unused runtimes (user installation) | `flatpak uninstall --user --unused` | 🟢✅ |
| Old deployed versions / unreferenced objects | `flatpak repair` prune semantics (system/user) | 🟠✅ / 🟢✅ |
| Per-app caches | `~/.var/app/<id>/cache`, + Chromium-cache patterns inside `~/.var/app/<id>/` (Electron flatpaks!) | 🟢✅ |
| Per-app data | `~/.var/app/<id>/{data,config}` | 🟢⬜ (orphaned ids only; live apps 🔴-adjacent user data) |
| `/var/lib/flatpak/repo` objects | never raw-deleted | 🔴 (only via flatpak CLI rules above) |

### A4. Containers & VMs
| Item | Mechanism | Tier |
|------|-----------|------|
| Podman rootless: dangling images, stopped containers, build cache | `podman system prune` classes via `system df --format json` | 🟢✅ (dangling/cache) |
| Podman rootless: tagged unused images | `podman image prune -a` | 🟢⬜ |
| Podman rootless volumes | `podman volume prune` | 🟢⬜ **strong warning (databases!)** |
| Podman/Docker system storage | `/var/lib/containers`, `/var/lib/docker` — same classes via service | 🟠✅/⬜ mirror of above |
| Toolbox/distrobox unused containers | `podman` rules with container-label filter; never default | 🟢⬜ |
| GNOME Boxes / libvirt images | `~/.local/share/gnome-boxes/images`, `/var/lib/libvirt/images` | listed, ⬜ only, strongest warning (whole VMs) |

### A5. Btrfs snapshots & filesystem overhead
| Item | Mechanism | Tier |
|------|-----------|------|
| Snapper timeline snapshots beyond retention policy | `snapper delete` via service | 🟠✅ |
| Snapper pre/post, user-created, Timeshift snapshots | respective CLIs | 🟠⬜ (safety nets & user artifacts) |
| Snapshot-pinned space estimate | reported per snapshot (exclusive bytes via btrfs qgroup if enabled; else "estimate unavailable" — honesty over guesses) | info |
| Swapfile / zram | `/var/swapfile` shown; zram noted as RAM-backed | 🔴 |

### A6. Temp & misc system
| Item | Path | Tier |
|------|------|------|
| `/var/tmp` aged files | > 30 d (systemd-tmpfiles ages at 30 d by default; we surface early) | 🟠⬜ |
| `/tmp` | tmpfs on Fedora — RAM, not disk | excluded (noted in UI so users don't ask) |
| Font/mesa system caches | `/var/cache/fontconfig`, ldconfig aux | 🟠✅ |
| Old initramfs leftovers | orphaned `/boot/initramfs-*` without matching kernel (rescue kept) | 🟠✅ (guard: never running/fallback/rescue) |

## B. User-side junk

### B1. XDG caches
| Item | Path | Tier |
|------|------|------|
| App caches | `~/.cache/<app>` per-app rows | 🟢✅ |
| Thumbnails | `~/.cache/thumbnails` | 🟢✅ |
| Tracker3 index | `~/.cache/tracker3` | 🟢⬜ (reindex cost) |
| GPU shader caches | `~/.cache/mesa_shader_cache*`, `~/.cache/nvidia` | 🟢✅ (rebuild = brief stutter) |
| Browser caches | Firefox `~/.cache/mozilla`, Chrome/Chromium profiles' cache dirs (+ flatpak variants under `~/.var/app`) | 🟢⬜ (logs out? no — cache only; still ⬜ for parity with macOS browser caution) |
| Electron apps (native installs) | `~/.config/<app>/{Cache,Code Cache,GPUCache,Service Worker/CacheStorage}` — Chromium-cache patterns again | 🟢✅ |
| Trash | `~/.local/share/Trash` > 7 d; per-volume `/run/media/*/.Trash-<uid>`; other users' 🟠⬜ | 🟢✅ |
| Downloads installers | `~/Downloads/*.{rpm,iso,AppImage,flatpakref}` > 30 d | 🟢⬜ |

### B2. Developer caches
| Tool | Path | Tier |
|------|------|------|
| pip | `~/.cache/pip` | 🟢✅ |
| npm/pnpm/yarn | `~/.npm/_cacache`, `~/.local/share/pnpm/store` (via `pnpm store prune`), `~/.cache/yarn` | 🟢✅ |
| cargo | `~/.cargo/registry/{cache,src}`, `~/.cargo/git` (src rebuilds from cache) | 🟢✅ |
| go | `~/go/pkg/mod/cache` via `go clean -modcache` (read-only perms need the CLI) | 🟢⬜ |
| gradle/maven | `~/.gradle/caches`, `~/.m2/repository` | 🟢✅/⬜ |
| ccache | `~/.ccache` or `~/.cache/ccache` (`ccache -C`) | 🟢✅ |
| Python venv/conda | `~/.conda/pkgs`; venv graveyards heuristic (untouched > 90 d) | 🟢⬜ |
| JetBrains/VS Code | `~/.cache/JetBrains`, `~/.config/Code/Cache*` | 🟢✅ |
| node_modules graveyards | parents untouched > 90 d ("old projects" list) | 🟢⬜ |
| HuggingFace/Ollama models | `~/.cache/huggingface`, `~/.ollama/models` | 🟢⬜ (re-download is expensive — show sizes, user decides) |

### B3. Gaming
| Item | Path | Tier |
|------|------|------|
| Steam shader caches | `~/.local/share/Steam/steamapps/shadercache` | 🟢⬜ |
| Proton prefixes of uninstalled games | `steamapps/compatdata/<appid>` with no matching manifest | 🟢⬜ **may contain saves — strongest warning** |
| Lutris/Wine leftovers | `~/.local/share/lutris`, orphaned `~/.wine*` prefixes | 🟢⬜ |

## C. Atomic variants (Silverblue/Kinoite) — detected via `/run/ostree-booted`
| Item | Mechanism | Tier |
|------|-----------|------|
| Old deployments & cached updates | `rpm-ostree cleanup -b -r -p -m` classes, each a checkbox | 🟠✅ (base/rollback kept always) |
| Pinned deployments | `ostree admin pin` list — shown, unpinning is a user act in terminal | 🔴 (we display, never unpin) |
| `/ostree`, `/sysroot` internals | — | 🔴 |
| dnf-family rules | disabled on atomic (guard) | — |

## D. Essential / locked (🔴 display set)

So the breakdown adds up and teaches: `/usr` (rpm-verified OS), `/var/lib/rpm`
+ `/var/lib/dnf`, `/etc`, running kernel + fallback (+ rescue), SELinux
stores, flatpak/ostree object repos (managed only via their CLIs), active
journal, home documents, live volumes/VM images (until explicitly opted).
Each with the four explanation strings; each physically deniable by the
service's PathPolicy denylist ([08](08-privileged-operations.md)).

## Catalog maintenance

Same rules as macOS ([../docs/06 §maintenance](../docs/06-cleanable-locations-catalog.md)):
four strings before ship, OS-version fields (`fedoraIntroduced: 41`), the
scanner's "Unrecognized" residual is the to-do list, any rule matching user
documents is a P0 with a regression fixture. Fedora addition: catalog review
on every Fedora release (6-month cadence) + rawhide smoke in CI.
