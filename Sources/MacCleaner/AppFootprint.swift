import Foundation

// True per-app footprint (docs/03 §AppFootprint): bundle + app support +
// caches + containers + group containers + logs + WebKit/network storage.
// Exact bundle-id matches claim first; name/vendor heuristics are labeled
// "probable" in the UI.

enum PathKind: String {
    case bundle = "App"
    case data = "Data"
    case cache = "Cache"
}

struct AppAttribution: Identifiable {
    let path: String
    let kind: PathKind
    let exact: Bool
    let label: String
    var bytes: Int64 = 0
    var id: String { path }
}

struct AppInfo: Identifiable {
    let id: String
    let name: String
    let bundleId: String?
    let bundlePath: String
    var bundleBytes: Int64 = 0
    var attributions: [AppAttribution] = []

    var dataBytes: Int64 { attributions.filter { $0.kind == .data }.reduce(0) { $0 + $1.bytes } }
    var cacheBytes: Int64 { attributions.filter { $0.kind == .cache }.reduce(0) { $0 + $1.bytes } }
    var totalBytes: Int64 { bundleBytes + dataBytes + cacheBytes }
    var cacheCleanPaths: [String] { attributions.filter { $0.kind == .cache && $0.bytes > 0 }.map(\.path) }
}

enum AppScanner {

    static func scanApps() -> [AppInfo] {
        let fm = FileManager.default
        let home = NSHomeDirectory()

        // 1 — installed app bundles
        var bundles: [(path: String, name: String, id: String?)] = []
        for dir in ["/Applications", "\(home)/Applications"] {
            for n in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where n.hasSuffix(".app") {
                let p = "\(dir)/\(n)"
                let id = Bundle(url: URL(fileURLWithPath: p))?.bundleIdentifier
                bundles.append((p, String(n.dropLast(4)), id))
            }
        }

        // 2 — library indexes
        func kids(_ p: String) -> [String] { (try? fm.contentsOfDirectory(atPath: p)) ?? [] }
        let L = "\(home)/Library"
        let dirs: [(base: String, names: [String])] = [
            ("\(L)/Caches", kids("\(L)/Caches")),
            ("\(L)/Application Support", kids("\(L)/Application Support")),
            ("\(L)/Containers", kids("\(L)/Containers")),
            ("\(L)/Group Containers", kids("\(L)/Group Containers")),
            ("\(L)/Logs", kids("\(L)/Logs")),
            ("\(L)/HTTPStorages", kids("\(L)/HTTPStorages")),
            ("\(L)/WebKit", kids("\(L)/WebKit")),
            ("\(L)/Saved Application State", kids("\(L)/Saved Application State")),
        ]
        let cachesBase = dirs[0], support = dirs[1], containers = dirs[2],
            groups = dirs[3], logs = dirs[4], https = dirs[5], webkit = dirs[6], saved = dirs[7]

        // 3 — candidates (priority: 0 exact-id, 1 vendor, 2 name heuristics)
        struct Cand { let app: Int; let path: String; let kind: PathKind; let exact: Bool; let label: String; let priority: Int }
        var cands: [Cand] = []

        for (i, b) in bundles.enumerated() {
            let name = b.name
            let lastToken = name.split(separator: " ").last.map(String.init) ?? name
            let bid = b.id
            let comps = bid?.split(separator: ".") ?? []
            let vendor: String? = comps.count >= 3 ? comps.prefix(2).joined(separator: ".") : nil
            let isApple = bid?.hasPrefix("com.apple.") ?? false

            if let bid {
                for c in cachesBase.names where c == bid {
                    cands.append(Cand(app: i, path: "\(cachesBase.base)/\(c)", kind: .cache, exact: true, label: "Caches", priority: 0))
                }
                for c in https.names where c == bid {
                    cands.append(Cand(app: i, path: "\(https.base)/\(c)", kind: .cache, exact: true, label: "Network cache", priority: 0))
                }
                for c in webkit.names where c == bid {
                    cands.append(Cand(app: i, path: "\(webkit.base)/\(c)", kind: .data, exact: true, label: "WebKit data", priority: 0))
                }
                for c in containers.names where c == bid {
                    // container splits into cache (Data/Library/Caches) + rest
                    cands.append(Cand(app: i, path: "\(containers.base)/\(c)/Data/Library/Caches", kind: .cache, exact: true, label: "Container caches", priority: 0))
                    cands.append(Cand(app: i, path: "\(containers.base)/\(c)", kind: .data, exact: true, label: "App container", priority: 0))
                }
                for c in saved.names where c == "\(bid).savedState" {
                    cands.append(Cand(app: i, path: "\(saved.base)/\(c)", kind: .data, exact: true, label: "Saved windows", priority: 0))
                }
                for c in support.names where c == bid {
                    cands.append(Cand(app: i, path: "\(support.base)/\(c)", kind: .data, exact: true, label: "App Support", priority: 0))
                }
                for g in groups.names where g.contains(bid) {
                    cands.append(Cand(app: i, path: "\(groups.base)/\(g)", kind: .data, exact: true, label: "Group container (media & documents)", priority: 0))
                }
                for l in logs.names where l == bid {
                    cands.append(Cand(app: i, path: "\(logs.base)/\(l)", kind: .data, exact: true, label: "Logs", priority: 0))
                }
            }

            if let vendor, !isApple {
                for c in cachesBase.names where c.hasPrefix(vendor + ".") || c == vendor {
                    cands.append(Cand(app: i, path: "\(cachesBase.base)/\(c)", kind: .cache, exact: false, label: "Caches", priority: 1))
                }
                for g in groups.names where g.contains(vendor) {
                    cands.append(Cand(app: i, path: "\(groups.base)/\(g)", kind: .data, exact: false, label: "Group container", priority: 1))
                }
            }

            if !isApple {
                for s in support.names
                where s.caseInsensitiveCompare(name) == .orderedSame
                   || s.caseInsensitiveCompare(lastToken) == .orderedSame
                   || (comps.last.map { s.caseInsensitiveCompare(String($0)) == .orderedSame } ?? false) {
                    cands.append(Cand(app: i, path: "\(support.base)/\(s)", kind: .data, exact: false, label: "App Support", priority: 2))
                }
                for l in logs.names where l.caseInsensitiveCompare(name) == .orderedSame {
                    cands.append(Cand(app: i, path: "\(logs.base)/\(l)", kind: .data, exact: false, label: "Logs", priority: 2))
                }
            }
        }

        // 4 — claim paths (exact wins; a path belongs to exactly one app)
        cands.sort { $0.priority < $1.priority }
        var claimed = Set<String>()
        var perApp: [Int: [AppAttribution]] = [:]
        for c in cands {
            guard !claimed.contains(c.path) else { continue }
            claimed.insert(c.path)
            perApp[c.app, default: []].append(AppAttribution(path: c.path, kind: c.kind, exact: c.exact, label: c.label))
        }

        // 5 — size everything in parallel (bundles + attributions, flat list)
        var flat: [(app: Int, attr: Int?, path: String)] = []
        for (i, b) in bundles.enumerated() {
            flat.append((i, nil, b.path))
            for (j, a) in (perApp[i] ?? []).enumerated() { flat.append((i, j, a.path)) }
        }
        var sizes = [Int64](repeating: 0, count: flat.count)
        let flatCopy = flat
        sizes.withUnsafeMutableBufferPointer { buf in
            let base = buf.baseAddress!
            DispatchQueue.concurrentPerform(iterations: flatCopy.count) { k in
                base[k] = Scanner.allocatedSize(of: flatCopy[k].path).bytes
            }
        }

        // 6 — assemble; subtract nested attribution bytes (container/cache overlap)
        var apps: [AppInfo] = []
        for (i, b) in bundles.enumerated() {
            var info = AppInfo(id: b.path, name: b.name, bundleId: b.id, bundlePath: b.path)
            var attrs = perApp[i] ?? []
            for (k, entry) in flatCopy.enumerated() where entry.app == i {
                if let j = entry.attr { attrs[j].bytes = sizes[k] } else { info.bundleBytes = sizes[k] }
            }
            // ancestor-subtract within the app (e.g. container contains its caches)
            for x in attrs.indices {
                for y in attrs.indices where x != y {
                    if attrs[y].path.hasPrefix(attrs[x].path + "/") {
                        attrs[x].bytes = max(0, attrs[x].bytes - attrs[y].bytes)
                    }
                }
            }
            info.attributions = attrs.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
            apps.append(info)
        }

        return apps.filter { $0.totalBytes > 1_000_000 }.sorted { $0.totalBytes > $1.totalBytes }
    }

    /// Re-size a single app's attributions after cleaning its caches.
    static func resize(_ app: AppInfo) -> AppInfo {
        var updated = app
        updated.bundleBytes = Scanner.allocatedSize(of: app.bundlePath).bytes
        var attrs: [AppAttribution] = []
        for var a in app.attributions {
            a.bytes = Scanner.allocatedSize(of: a.path).bytes
            attrs.append(a)
        }
        for x in attrs.indices {
            for y in attrs.indices where x != y {
                if attrs[y].path.hasPrefix(attrs[x].path + "/") {
                    attrs[x].bytes = max(0, attrs[x].bytes - attrs[y].bytes)
                }
            }
        }
        updated.attributions = attrs.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        return updated
    }
}
