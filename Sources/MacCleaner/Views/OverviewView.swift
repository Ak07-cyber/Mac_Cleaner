import SwiftUI

struct OverviewView: View {
    @EnvironmentObject var state: AppState
    @Binding var selectedTab: SidebarTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                storageBar
                tierCards
                footerLine
            }
            .padding(28)
        }
        .background(NB.offwhite)
    }

    // MARK: header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                NeoTag(text: "startup disk", fill: NB.pink)
                Text("Your Disk, Explained.")
                    .font(.display(34))
                    .foregroundStyle(NB.ink)
                Text(state.hasScanned
                     ? "\(fmtBytes(state.stats.used)) used of \(fmtBytes(state.stats.containerTotal)) — \(fmtBytes(state.stats.importantFree)) available"
                     : "Scan to see what's junk, what needs your password, and what your Mac truly needs.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(NB.muted)
            }
            Spacer()
            Button {
                state.scan()
            } label: {
                HStack(spacing: 8) {
                    if state.scanning {
                        ProgressView().controlSize(.small)
                        Text("Scanning \(state.scannedCount)/\(state.totalRules)…")
                    } else {
                        Image(systemName: "sparkle.magnifyingglass")
                        Text(state.hasScanned ? "Rescan" : "Scan My Mac")
                    }
                }
            }
            .buttonStyle(NeoButtonStyle(fill: NB.red, textColor: .white, big: true))
            .disabled(state.scanning)
        }
    }

    // MARK: storage bar

    private var storageBar: some View {
        let total = max(state.stats.containerTotal, 1)
        let segs: [(Color, Int64, String)] = [
            (NB.ink, state.stats.systemUsed, "macOS"),
            (NB.brown, max(0, state.stats.dataUsed - state.tierTotal(.free) - state.tierTotal(.admin)), "Apps & your files"),
            (NB.green, state.tierTotal(.free), "Free to clean"),
            (NB.pink, state.tierTotal(.admin), "Needs password"),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(Array(segs.enumerated()), id: \.offset) { _, seg in
                        Rectangle()
                            .fill(seg.0)
                            .frame(width: max(0, geo.size.width * CGFloat(seg.1) / CGFloat(total)))
                    }
                    Rectangle().fill(NB.white).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(NB.ink, lineWidth: 3))

            HStack(spacing: 14) {
                legend(NB.ink, "macOS")
                legend(NB.brown, "Apps & files")
                legend(NB.green, "Cleanable")
                legend(NB.pink, "Needs password")
                legend(NB.white, "Free")
                Spacer()
            }
        }
        .padding(18)
        .neoCard(NB.white)
    }

    private func legend(_ c: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(c)
                .frame(width: 12, height: 12)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(NB.ink, lineWidth: 1.5))
            Text(label).font(.mono(10)).foregroundStyle(NB.muted)
        }
    }

    // MARK: tier cards

    private var tierCards: some View {
        VStack(spacing: 18) {
            tierCard(.free, accent: NB.green, tint: NB.greenTint, tab: .free,
                     glyph: "leaf.fill",
                     cta: "Review & Clean",
                     amount: state.tierTotal(.free),
                     note: state.hasScanned ? "\(state.categories(for: .free).count) categories" : nil)
            tierCard(.admin, accent: NB.redInk, tint: NB.pink, tab: .admin,
                     glyph: "lock.fill",
                     cta: "Review & Clean…",
                     amount: state.tierTotal(.admin),
                     note: state.hasScanned ? "asks for your macOS password" : nil)
            tierCard(.essential, accent: NB.red, tint: NB.redTint, tab: .essential,
                     glyph: "shield.fill",
                     cta: "See Breakdown",
                     amount: state.essentialTotal,
                     note: state.hasScanned ? "nothing to do here — that's good" : nil)
        }
    }

    private func tierCard(_ tier: Tier, accent: Color, tint: Color, tab: SidebarTab,
                          glyph: String, cta: String, amount: Int64, note: String?) -> some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint)
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(NB.ink, lineWidth: 2.5)
                Image(systemName: glyph)
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(accent)
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(tier.title).font(.heavy(18)).foregroundStyle(NB.ink)
                    if tier == .admin { NeoTag(text: "password", fill: NB.pink) }
                    if tier == .essential { NeoTag(text: "locked", fill: NB.redTint, textColor: NB.redInk) }
                }
                Text(tier.subtitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(NB.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note.uppercased()).font(.mono(9)).tracking(1).foregroundStyle(NB.muted)
                }
            }
            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 8) {
                Text(state.hasScanned ? fmtBytes(amount) : "—")
                    .font(.display(24))
                    .foregroundStyle(accent)
                    .monospacedDigit()
                Button(cta) { selectedTab = tab }
                    .buttonStyle(NeoButtonStyle(fill: tier == .essential ? NB.cream : tint))
                    .disabled(!state.hasScanned)
            }
        }
        .padding(18)
        .neoCard(NB.white)
    }

    // MARK: footer reconciliation (docs/07 §Reconciliation)

    private var footerLine: some View {
        Group {
            if state.hasScanned {
                Text("macOS \(fmtBytes(state.stats.systemUsed)) + your data \(fmtBytes(state.stats.dataUsed)) + free \(fmtBytes(state.stats.free)) ≈ \(fmtBytes(state.stats.containerTotal)) disk. Purgeable \(fmtBytes(state.stats.purgeable)) is managed by macOS.")
                    .font(.mono(10.5))
                    .foregroundStyle(NB.muted)
            }
        }
    }
}
