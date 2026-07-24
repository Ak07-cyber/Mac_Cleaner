import SwiftUI

enum SidebarTab: String, CaseIterable, Identifiable {
    case overview, systemData, apps, files, free, admin, essential
    var id: String { rawValue }

    var label: String {
        switch self {
        case .overview: return "Overview"
        case .systemData: return "System Data"
        case .apps: return "Applications"
        case .files: return "Files"
        case .free: return "Free to Clean"
        case .admin: return "Requires Admin"
        case .essential: return "Essential"
        }
    }
    var icon: String {
        switch self {
        case .overview: return "gauge.with.needle"
        case .systemData: return "internaldrive.fill"
        case .apps: return "square.grid.2x2.fill"
        case .files: return "folder.fill"
        case .free: return "leaf.fill"
        case .admin: return "lock.fill"
        case .essential: return "shield.fill"
        }
    }
    var accent: Color {
        switch self {
        case .overview: return NB.ink
        case .systemData: return NB.brown
        case .apps: return NB.brown
        case .files: return NB.brown
        case .free: return NB.green
        case .admin: return NB.redInk
        case .essential: return NB.red
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var tab: SidebarTab = .overview

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(NB.ink).frame(width: 3)
            detail
        }
        .frame(minWidth: 980, minHeight: 640)
        .background(NB.offwhite)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            // wordmark
            VStack(alignment: .leading, spacing: 2) {
                Text("MAC")
                    .font(.display(26)).foregroundStyle(NB.ink)
                Text("CLEANER")
                    .font(.display(26)).foregroundStyle(NB.red)
            }
            .padding(.horizontal, 6)
            .padding(.top, 14)
            .padding(.bottom, 18)

            ForEach(SidebarTab.allCases) { t in
                sidebarButton(t)
            }

            Spacer()

            if state.hasScanned {
                VStack(alignment: .leading, spacing: 4) {
                    Text("RECLAIMABLE").font(.mono(9)).tracking(1.2).foregroundStyle(NB.muted)
                    Text(fmtBytes(state.tierTotal(.free) + state.tierTotal(.admin)))
                        .font(.display(20)).foregroundStyle(NB.green).monospacedDigit()
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .neoCard(NB.greenTint, radius: 10, offset: 4)
            }

            Text("v0.1 — nothing leaves your Mac")
                .font(.mono(8.5)).foregroundStyle(NB.muted)
                .padding(.bottom, 10)
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 14)
        .frame(width: 208)
        .background(NB.cream)
    }

    private func sidebarButton(_ t: SidebarTab) -> some View {
        Button {
            tab = t
        } label: {
            HStack(spacing: 10) {
                Image(systemName: t.icon)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(tab == t ? NB.white : t.accent)
                    .frame(width: 20)
                Text(t.label)
                    .font(.heavy(13.5))
                    .foregroundStyle(tab == t ? NB.white : NB.ink)
                Spacer()
                if t == .free && state.hasScanned && state.tierTotal(.free) > 0 {
                    Text(fmtBytes(state.tierTotal(.free)))
                        .font(.mono(9.5))
                        .foregroundStyle(tab == t ? NB.white.opacity(0.85) : NB.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                ZStack {
                    if tab == t {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(NB.ink)
                            .offset(x: 3, y: 3)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(t == .overview ? NB.brown : t.accent)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(NB.ink, lineWidth: 2.5)
                    }
                }
            )
            .padding(.trailing, tab == t ? 3 : 0)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.1), value: tab)
    }

    @ViewBuilder
    private var detail: some View {
        switch tab {
        case .overview: OverviewView(selectedTab: $tab)
        case .systemData: SystemDataView()
        case .apps: ApplicationsView()
        case .files: FilesView()
        case .free: TierView(tier: .free)
        case .admin: TierView(tier: .admin)
        case .essential: EssentialView()
        }
    }
}
