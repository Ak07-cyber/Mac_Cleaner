import SwiftUI

// 🔴 tier — shown for transparency, delete controls disabled by design (docs/05)

struct EssentialView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    NeoTag(text: "locked — and that's good", fill: NB.redTint, textColor: NB.redInk)
                    Text("Essential").font(.display(30)).foregroundStyle(NB.ink)
                    Text("This is why your “System Data” number is big. None of it is junk — macOS needs or manages all of it. Shown so the numbers finally add up.")
                        .font(.system(size: 13.5, weight: .medium)).foregroundStyle(NB.muted)
                }

                if !state.hasScanned {
                    HStack {
                        Image(systemName: "sparkle.magnifyingglass").foregroundStyle(NB.muted)
                        Text("Run a scan first — Overview → Scan My Mac.")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(NB.ink)
                        Spacer()
                    }
                    .padding(18)
                    .neoCard(NB.white)
                } else {
                    ForEach(state.essential) { row in
                        EssentialRowView(row: row)
                    }
                }
                Color.clear.frame(height: 8)
            }
            .padding(24)
        }
        .background(NB.offwhite)
    }
}

struct EssentialRowView: View {
    let row: EssentialRow
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                NeoCheckbox(isOn: false, disabled: true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(.heavy(15)).foregroundStyle(NB.ink)
                    Text(row.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(NB.muted)
                }
                Spacer()
                Text(row.bytes.map(fmtBytes) ?? "—")
                    .font(.display(17)).foregroundStyle(NB.redInk).monospacedDigit()
                Button {
                    open.toggle()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .black))
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .foregroundStyle(NB.ink)
                }
                .buttonStyle(.plain)
            }
            .padding(14)

            if open {
                Rectangle().fill(NB.ink).frame(height: 2)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(NB.redInk)
                    Text(row.why)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(NB.ink)
                    Spacer()
                }
                .padding(14)
                .background(NB.redTint.opacity(0.5))
            }
        }
        .neoCard(NB.white, radius: 12, offset: 4)
    }
}
