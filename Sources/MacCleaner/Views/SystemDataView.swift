import SwiftUI

// "Why is System Data huge?" — the workbench, not just a chart (docs/09).
// Every 🟢/🟠 category is cleanable in place; mixed selection runs user-tier
// first, then one authenticated admin batch. Only 🔴 rows are locked.

struct SystemDataView: View {
    @EnvironmentObject var state: AppState
    @State private var expanded = Set<String>()
    @State private var confirming = false

    private var cats: [CategoryResult] {
        (state.categories(for: .free) + state.categories(for: .admin))
            .sorted { $0.totalBytes > $1.totalBytes }
    }
    private var selectedBytes: Int64 { state.selectedTotal(.free) + state.selectedTotal(.admin) }
    private var selectedCount: Int { state.selectedItems(.free).count + state.selectedItems(.admin).count }
    private var adminSelected: Bool { !state.selectedItems(.admin).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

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
                        summaryStrip

                        Text("CLEANABLE — TICK & CLEAN, RIGHT HERE")
                            .font(.mono(9.5)).tracking(1.4).foregroundStyle(NB.muted)
                        ForEach(cats) { cat in
                            CategoryCard(cat: cat, tier: cat.rule.tier, expanded: $expanded)
                        }

                        Text("LOCKED — WHY THE REST CAN'T SHRINK")
                            .font(.mono(9.5)).tracking(1.4).foregroundStyle(NB.muted)
                            .padding(.top, 6)
                        ForEach(state.essential) { row in
                            EssentialRowView(row: row)
                        }

                        reconciliation
                    }
                    Color.clear.frame(height: 8)
                }
                .padding(24)
            }
            cleanBar
        }
        .background(NB.offwhite)
        .confirmationDialog(
            "Delete \(selectedCount) item\(selectedCount == 1 ? "" : "s") (\(fmtBytes(selectedBytes)))?",
            isPresented: $confirming, titleVisibility: .visible
        ) {
            Button(adminSelected ? "Clean — password needed for some" : "Clean Now", role: .destructive) {
                state.cleanSystemData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(adminSelected
                 ? "Free items are cleaned first, then macOS asks for your password once for the root-owned ones."
                 : "Only regenerable junk you selected will be removed.")
        }
        .alert(item: Binding(
            get: { state.lastOutcome.map(CleanOutcomeBox.init) },
            set: { _ in state.lastOutcome = nil }
        )) { o in
            Alert(
                title: Text(o.outcome.cancelled ? "Cancelled" : "Done"),
                message: Text(o.outcome.cancelled
                              ? "Nothing was deleted."
                              : "Freed \(fmtBytes(o.outcome.freedBytes))."
                                + (o.outcome.failCount > 0 ? " \(o.outcome.failCount) item(s) couldn't be removed." : "")),
                dismissButton: .default(Text("OK")) { state.lastOutcome = nil }
            )
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            NeoTag(text: "the mystery bucket, explained", fill: NB.pink)
            Text("System Data").font(.display(30)).foregroundStyle(NB.ink)
            Text("What Storage Settings lumps into one scary number: caches, logs, developer junk, containers. Everything cleanable is cleanable from right here — with or without a password. Only the truly locked parts can't shrink.")
                .font(.system(size: 13.5, weight: .medium)).foregroundStyle(NB.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var summaryStrip: some View {
        HStack(spacing: 14) {
            stat("CLEANABLE NOW", state.tierTotal(.free), NB.green)
            stat("WITH PASSWORD", state.tierTotal(.admin), NB.redInk)
            stat("LOCKED (OS-MANAGED)", state.essentialTotal, NB.red)
            Spacer()
        }
        .padding(16)
        .neoCard(NB.cream)
    }

    private func stat(_ label: String, _ bytes: Int64, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.mono(8.5)).tracking(1.2).foregroundStyle(NB.muted)
            Text(fmtBytes(bytes)).font(.display(19)).foregroundStyle(color).monospacedDigit()
        }
    }

    private var reconciliation: some View {
        Text("Data volume \(fmtBytes(state.stats.dataUsed)) = junk found \(fmtBytes(state.tierTotal(.free) + state.tierTotal(.admin))) + apps, documents & media (the rest). Sealed macOS (\(fmtBytes(state.stats.systemUsed))) lives on its own read-only volume.")
            .font(.mono(10)).foregroundStyle(NB.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }

    private var cleanBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("SELECTED").font(.mono(9)).tracking(1.2).foregroundStyle(NB.muted)
                Text(fmtBytes(selectedBytes))
                    .font(.display(22)).foregroundStyle(NB.ink).monospacedDigit()
            }
            if adminSelected {
                NeoTag(text: "will ask password once", fill: NB.pink)
            }
            Spacer()
            if state.cleaning {
                ProgressView().controlSize(.small)
                Text("Cleaning…").font(.heavy(14)).foregroundStyle(NB.muted)
            }
            Button {
                confirming = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                    Text("Clean \(fmtBytes(selectedBytes))")
                }
            }
            .buttonStyle(NeoButtonStyle(fill: NB.green, textColor: .white, big: true))
            .disabled(selectedCount == 0 || state.cleaning || state.scanning)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(
            Rectangle().fill(NB.cream)
                .overlay(Rectangle().fill(NB.ink).frame(height: 3), alignment: .top)
        )
    }
}
