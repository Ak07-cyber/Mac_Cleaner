# 05 — Safety Classification (Fedora)

The three tiers are identical in contract to macOS
([../docs/05](../docs/05-safety-classification.md)); this doc records the
Fedora-specific meanings, guards, and the one philosophical difference.

## The philosophical difference: 🔴 is self-imposed here

On macOS, SIP and the sealed volume make most of tier 🔴 *physically*
undeletable. On Fedora, root can delete anything. Therefore:

- 🔴 is enforced **twice, independently**: the app never builds a plan
  containing a 🔴 item, and the service's PathPolicy denylist rejects those
  paths even if handed a hand-crafted D-Bus call.
- UI copy changes accordingly: not "cannot be removed" but **"protected by
  Fedora Cleaner — removing this would break your system, so this app will
  never do it."** Honesty: the *app* is the lock, not the OS.
- The user asked-for contract holds: everything cleanable is cleanable in
  the app — with or without password as the item requires — and only the
  restricted set is refused.

## Tier definitions on Fedora

### 🟢 Free to Clean (user rights suffice)
User-owned caches and junk: `~/.cache/*`, thumbnails, Trash, Flatpak
*user* installation unused runtimes, `~/.var/app/*/cache`, rootless Podman
storage prune, dev caches (cargo/npm/pip/gradle/ccache…), Steam shader
caches, user journal (`journalctl --user --vacuum-*`… actually user journals
live under `/var/log/journal/<mid>/user-*.journal` — root-owned → 🟠; the
catalog gets this right so users don't have to).

### 🟠 Requires Admin (polkit authentication)
Root-owned but regenerable/discardable: system journald vacuum, DNF/libdnf5
caches, old kernels beyond running+fallback, system Flatpak unused runtimes,
`/var/lib/systemd/coredump`, ABRT data, `/var/tmp` aged files, system
container storage (`/var/lib/containers`, `/var/lib/docker`) prune classes,
snapper/Timeshift snapshot deletion, `rpm-ostree cleanup` on atomic
variants, other users' trashes. **Same safety promise as 🟢** — the password
is permission, not risk; UI copy repeats this exactly like macOS.

### 🔴 Essential (locked by policy)
- **Package/system integrity:** `/var/lib/rpm` (rpmdb), `/var/lib/dnf`
  (history/modulemd), `/usr` (rpm-owned content — verifiable via `rpm -V`),
  `/etc`, `/boot` current + fallback kernel entries, `/usr/lib/modules/<running>`.
- **Atomic internals:** `/ostree`, `/sysroot`, pinned deployments —
  cleanup only through `rpm-ostree cleanup` (which itself is a 🟠 action).
- **OS-managed dynamic:** swapfile/zram (zram is RAM-backed — reported as
  info only), `/var/lib/systemd/random-seed`, SELinux policy stores
  (`/etc/selinux`, `/var/lib/selinux`), journald's *active* journal file,
  tracker3's *database* (cache is 🟢, the index rebuild cost is the user's
  choice — actually: index 🟢⬜ opt-in; see catalog), `/var/lib/flatpak/repo`
  objects (pruned only via flatpak itself).
- **Data:** home documents, live container *volumes* unless explicitly
  opted (they get the strongest warning in the product), VM disk images
  under `~/.local/share/gnome-boxes` / libvirt pools (listed, opt-in only).

## Classification pipeline (delta from macOS)

Static tier from catalog → runtime guards (only ever toward safety):

```
├─ path resolves through symlink outside rule root?   → drop
├─ mounted read-only / different st_dev than expected? → drop
├─ ostree-booted && rule.family == dnfKernel?          → replaced by rpm-ostree rules
├─ kernel item == running kernel or newest fallback?   → force 🔴
├─ container/volume currently in use (podman ps/df)?   → exclude from defaults, badge
├─ file open (procfs scan)?                            → exclude from defaults, badge
├─ age < rule.minAgeDays?                              → exclude from defaults
└─ uid mismatch & not user-writable?                   → promote 🟢→🟠
```

Fail-safe direction identical to macOS: wrong-toward-🟠 costs a password
prompt; wrong-toward-🟢 fails with EACCES; nothing leaves 🔴.

## Default-selection policy (Fedora specifics)

| Default ✅ | Listed but opt-in ⬜ |
|-----------|----------------------|
| journald vacuum to 500 MB (keeps recent logs) | full journal purge |
| DNF/libdnf5 cache | `/var/tmp` sweep (some tools park state there) |
| Kernels beyond running+1 fallback | removing *all* but running (never offered, in fact — floor is running+1, hard) |
| `flatpak uninstall --unused` + old ostree refs | per-app Flatpak data (`~/.var/app`) |
| Podman dangling images + build cache | tagged images, any volumes |
| Coredumps, ABRT older than 7 days | crash data < 7 days (may be mid-report) |
| Thumbnails, mesa/GPU shader caches | tracker3 index reset (reindex cost) |
| cargo/npm/pip/gradle/ccache caches | go module cache (`go clean -modcache` — rebuild cost high on slow links) |
| Trash > 7 days | Steam shader caches (regenerate = stutter), Proton prefixes (may hold saves! strongest warning) |
| snapper *timeline* snapshots beyond policy | snapper *pre/post* pairs & Timeshift ondemand (user-created = user-deleted) |

## Explanations

Four strings per rule, schema-enforced, same as macOS. Fedora copy leans on
verifiability: where possible the explanation names the upstream-blessed
command we wrap ("equivalent to `journalctl --vacuum-size=500M`") so
technical users can audit intent at a glance — that's our credibility play
with this audience.

## Cleaning from every view

Same rule as macOS ([../docs/05 §views](../docs/05-safety-classification.md)):
tier decides the auth path, never the venue. The System/`/var` breakdown,
Applications, Developer, and Snapshots views all clean in place; mixed
🟢+🟠 selections run user-tier first, then one polkit-authenticated service
batch. One shared selection state across views.
