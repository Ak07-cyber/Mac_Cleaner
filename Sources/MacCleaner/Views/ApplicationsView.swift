import SwiftUI

// Per-app "unit economics": bundle + data (containers, media, support) +
// cache, with the cache part cleanable per app (docs/09 §Applications view).

struct ApplicationsView: View {
    @EnvironmentObject var state: AppState
    @State private var expanded = Set<String>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if !state.hasScanned && !state.appsScanning {
                    HStack {
                        Image(systemName: "sparkle.magnifyingglass").foregroundStyle(NB.muted)
                        Text("Run a scan first — Overview → Scan My Mac.")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(NB.ink)
                        Spacer()
                    }
                    .padding(18)
                    .neoCard(NB.white)
                } else if state.appsScanning && state.apps.isEmpty {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Measuring every app's true footprint…")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(NB.ink)
                        Spacer()
                    }
                    .padding(18)
                    .neoCard(NB.white)
                } else {
                    legendStrip
                    ForEach(state.apps) { app in
                        AppRow(app: app, expanded: $expanded)
                    }
                }
                Color.clear.frame(height: 8)
            }
            .padding(24)
        }
        .background(NB.offwhite)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            NeoTag(text: "true footprint, not just the .app", fill: NB.greenTint)
            Text("Applications").font(.display(30)).foregroundStyle(NB.ink)
            Text("An app's real cost = its bundle + the data it keeps in your Library (containers, media, documents) + its caches. Cache is safely cleanable per app; data is yours to inspect before touching.")
                .font(.system(size: 13.5, weight: .medium)).foregroundStyle(NB.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var legendStrip: some View {
        HStack(spacing: 16) {
            legend(NB.ink, "App bundle")
            legend(NB.brown, "Data & media")
            legend(NB.green, "Cache — cleanable")
            Spacer()
            Text("\(state.apps.count) apps · \(fmtBytes(state.apps.reduce(0) { $0 + $1.totalBytes })) total")
                .font(.mono(10)).foregroundStyle(NB.muted)
        }
        .padding(14)
        .neoCard(NB.cream, radius: 10, offset: 4)
    }

    private func legend(_ c: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(c)
                .frame(width: 11, height: 11)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(NB.ink, lineWidth: 1.5))
            Text(label).font(.mono(10)).foregroundStyle(NB.muted)
        }
    }
}

// MARK: - App row

struct AppRow: View {
    @EnvironmentObject var state: AppState
    let app: AppInfo
    @Binding var expanded: Set<String>

    private var isExpanded: Bool { expanded.contains(app.id) }
    private var isCleaning: Bool { state.cleaningAppId == app.id }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundlePath))
                    .resizable()
                    .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(app.name).font(.heavy(15)).foregroundStyle(NB.ink)
                        if app.attributions.contains(where: { !$0.exact }) {
                            NeoTag(text: "some matches probable", fill: NB.cream, textColor: NB.brown)
                        }
                    }
                    costBar
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(fmtBytes(app.totalBytes))
                        .font(.display(17)).foregroundStyle(NB.ink).monospacedDigit()
                    Text("app \(fmtBytes(app.bundleBytes)) · data \(fmtBytes(app.dataBytes)) · cache \(fmtBytes(app.cacheBytes))")
                        .font(.mono(9)).foregroundStyle(NB.muted)
                }

                if app.cacheBytes > 10_000_000 {
                    Button {
                        state.cleanAppCache(app)
                    } label: {
                        if isCleaning {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Clean Cache")
                        }
                    }
                    .buttonStyle(NeoButtonStyle(fill: NB.greenTint))
                    .disabled(state.cleaningAppId != nil)
                }

                Button {
                    if isExpanded { expanded.remove(app.id) } else { expanded.insert(app.id) }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .black))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .foregroundStyle(NB.ink)
                }
                .buttonStyle(.plain)
            }
            .padding(14)

            if isExpanded {
                Rectangle().fill(NB.ink).frame(height: 2)
                VStack(spacing: 0) {
                    attrLine(name: "App bundle", path: app.bundlePath, bytes: app.bundleBytes,
                             kind: .bundle, exact: true)
                    ForEach(app.attributions) { a in
                        Rectangle().fill(NB.ink.opacity(0.12)).frame(height: 1).padding(.leading, 40)
                        attrLine(name: a.label, path: a.path, bytes: a.bytes, kind: a.kind, exact: a.exact)
                    }
                }
                .background(NB.offwhite.opacity(0.6))
            }
        }
        .neoCard(NB.white, radius: 12, offset: 4)
    }

    private var costBar: some View {
        GeometryReader { geo in
            let total = max(app.totalBytes, 1)
            HStack(spacing: 0) {
                Rectangle().fill(NB.ink)
                    .frame(width: geo.size.width * CGFloat(app.bundleBytes) / CGFloat(total))
                Rectangle().fill(NB.brown)
                    .frame(width: geo.size.width * CGFloat(app.dataBytes) / CGFloat(total))
                Rectangle().fill(NB.green)
            }
        }
        .frame(width: 180, height: 8)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(NB.ink, lineWidth: 1.5))
    }

    private func attrLine(name: String, path: String, bytes: Int64, kind: PathKind, exact: Bool) -> some View {
        HStack(spacing: 10) {
            NeoTag(text: kind.rawValue,
                   fill: kind == .cache ? NB.greenTint : (kind == .bundle ? NB.cream : NB.pink),
                   textColor: NB.ink)
                .frame(width: 56, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(name).font(.system(size: 12, weight: .bold)).foregroundStyle(NB.ink)
                    if !exact {
                        Text("probable match").font(.mono(8.5)).foregroundStyle(NB.brown)
                    }
                }
                Text(path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .font(.mono(9.5)).foregroundStyle(NB.muted)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text(fmtBytes(bytes)).font(.mono(11)).foregroundStyle(NB.muted).monospacedDigit()
            Button {
                NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5, weight: .bold)).foregroundStyle(NB.muted)
            }
            .buttonStyle(.plain)
            .help("Show in Finder")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}
