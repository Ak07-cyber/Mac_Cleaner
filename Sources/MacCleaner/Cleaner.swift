import Foundation

// Deletion executor (docs/03 §CleanupExecutor).
// 🟢 tier: in-process. 🟠 tier: one authenticated shell call via macOS's own
// admin dialog (temporary bridge — replaced by the SMAppService helper in
// Phase 3, docs/08).

enum Cleaner {

    // MARK: 🟢 user-tier

    static func cleanFree(items: [(item: ScannedItem, rule: Rule)]) -> CleanOutcome {
        var out = CleanOutcome()
        let fm = FileManager.default

        for (item, rule) in items {
            let url = URL(fileURLWithPath: item.path)
            do {
                switch rule.strategy {
                case .trash:
                    try fm.trashItem(at: url, resultingItemURL: nil)
                case .removeItem:
                    try fm.removeItem(at: url)
                case .removeContents:
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue {
                        for child in (try? fm.contentsOfDirectory(atPath: item.path)) ?? [] {
                            try? fm.removeItem(atPath: "\(item.path)/\(child)")
                        }
                    } else {
                        try fm.removeItem(at: url)
                    }
                default:
                    continue
                }
                out.okCount += 1
                out.freedBytes += item.bytes
            } catch {
                out.failCount += 1
                out.failures.append("\(item.name): \(error.localizedDescription)")
            }
        }
        return out
    }

    // MARK: 🟠 admin-tier

    /// v0.1 PathPolicy (docs/08): absolute, no "..", no symlinks, canonical
    /// path must live strictly under an allowlisted admin root.
    static func validateAdminPath(_ path: String) -> Bool {
        guard path.hasPrefix("/"), !path.contains("..") else { return false }
        var st = lstat_placeholder()
        if lstat(path, &st) != 0 { return false }
        if (st.st_mode & S_IFMT) == S_IFLNK { return false }
        let canonical = (path as NSString).resolvingSymlinksInPath
        // resolvingSymlinksInPath strips /private — normalize both sides.
        func norm(_ s: String) -> String {
            var s = s
            if s.hasPrefix("/private/") { s.removeFirst("/private".count) }
            return s
        }
        let c = norm(canonical) + "/"
        return Catalog.adminAllowRoots.contains { c.hasPrefix(norm($0)) && c != norm($0) }
    }

    private static func lstat_placeholder() -> stat { stat() }

    static func cleanAdmin(items: [(item: ScannedItem, rule: Rule)]) -> CleanOutcome {
        var out = CleanOutcome()

        var rmPaths: [String] = []
        var snapshotDates: [String] = []

        for (item, rule) in items {
            switch rule.strategy {
            case .adminRemove:
                if validateAdminPath(item.path) { rmPaths.append(item.path) }
                else { out.failCount += 1; out.failures.append("\(item.name): blocked by path policy") }
            case .adminTMSnapshots:
                // dates look like 2026-07-24-211358 — allow only that shape
                if item.path.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}$"#, options: .regularExpression) != nil {
                    snapshotDates.append(item.path)
                }
            default:
                continue
            }
        }

        guard !rmPaths.isEmpty || !snapshotDates.isEmpty else { return out }

        var script = ""
        if !rmPaths.isEmpty {
            script += "/bin/rm -rf -- " + rmPaths.map(shellQuote).joined(separator: " ")
        }
        for d in snapshotDates {
            if !script.isEmpty { script += "; " }
            script += "/usr/bin/tmutil deletelocalsnapshots \(shellQuote(d))"
        }

        let apple = "do shell script \(appleScriptQuote(script)) with administrator privileges with prompt \"Mac Cleaner wants to remove root-owned junk files.\""

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", apple]
        let errPipe = Pipe()
        p.standardError = errPipe
        p.standardOutput = Pipe()
        do { try p.run() } catch {
            out.failCount += items.count
            out.failures.append(error.localizedDescription)
            return out
        }
        p.waitUntilExit()

        if p.terminationStatus == 0 {
            out.okCount += rmPaths.count + snapshotDates.count
            out.freedBytes += items
                .filter { $0.rule.strategy == .adminRemove && rmPaths.contains($0.item.path) }
                .reduce(0) { $0 + $1.item.bytes }
        } else {
            let msg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            if msg.contains("-128") {
                out.cancelled = true
            } else {
                out.failCount += rmPaths.count + snapshotDates.count
                out.failures.append(msg.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        return out
    }

    // MARK: quoting

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func appleScriptQuote(_ s: String) -> String {
        "\"" + s
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            + "\""
    }
}
