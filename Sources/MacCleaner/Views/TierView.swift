import SwiftUI

// Review & Clean view for 🟢 and 🟠 (docs/09 §Review & Clean flow)

struct TierView: View {
    @EnvironmentObject var state: AppState
    let tier: Tier
    @State private var expanded = Set<String>()
    @State private var confirming = false

    private var cats: [CategoryResult] { state.categories(for: tier) }
    private var selectedBytes: Int64 { state.selectedTotal(tier) }
    private var selectedCount: Int { state.selectedItems(tier).count }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if !state.hasScanned {
                        emptyState("Run a scan first — Overview → Scan My Mac.")
                    } else if cats.isEmpty {
                        emptyState(tier == .free ? "You're tidy. Nothing to clean here right now." : "Nothing found in the admin tier.")
                    } else {
                        ForEach(cats) { cat in
                            CategoryCard(cat: cat, tier: tier, expanded: $expanded)
                        }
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
            Button(tier == .admin ? "Authenticate & Clean" : "Clean Now", role: .destructive) {
                state.clean(tier: tier)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(tier == .admin
                 ? "macOS will ask for your administrator password — that's about permission, not risk."
                 : "Only regenerable junk you selected will be removed.")
        }
        .alert(item: outcomeBinding) { o in
            Alert(
                title: Text(o.outcome.cancelled ? "Cancelled" : "Done"),
                message: Text(outcomeMessage(o)),
                dismissButton: .default(Text("OK")) { state.lastOutcome = nil }
            )
        }
    }

    private var outcomeBinding: Binding<CleanOutcomeBox?> {
        Binding(
            get: { state.lastOutcome.map(CleanOutcomeBox.init) },
            set: { _ in state.lastOutcome = nil }
        )
    }

    private func outcomeMessage(_ o: CleanOutcomeBox) -> String {
        if o.outcome.cancelled { return "Nothing was deleted." }
        var s = "Freed \(fmtBytes(o.outcome.freedBytes))."
        if o.outcome.failCount > 0 {
            s += " \(o.outcome.failCount) item(s) couldn't be removed"
            if let first = o.outcome.failures.first { s += " — \(first)" }
        }
        return s
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                NeoTag(text: tier == .free ? "no password needed" : "admin password",
                       fill: tier == .free ? NB.greenTint : NB.pink)
                if tier == .admin {
                    Text("SAME SAFETY AS GREEN — THE PASSWORD IS PERMISSION, NOT RISK")
                        .font(.mono(9)).tracking(1).foregroundStyle(NB.muted)
                }
            }
            Text(tier.title).font(.display(30)).foregroundStyle(NB.ink)
            Text(tier.subtitle).font(.system(size: 13.5, weight: .medium)).foregroundStyle(NB.muted)
        }
    }

    private func emptyState(_ text: String) -> some View {
        HStack {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(NB.green)
            Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(NB.ink)
            Spacer()
        }
        .padding(18)
        .neoCard(NB.greenTint)
    }

    // MARK: bottom clean bar

    private var cleanBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("SELECTED").font(.mono(9)).tracking(1.2).foregroundStyle(NB.muted)
                Text(fmtBytes(selectedBytes))
                    .font(.display(22)).foregroundStyle(NB.ink).monospacedDigit()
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
                    Image(systemName: tier == .admin ? "lock.open.fill" : "sparkles")
                    Text(tier == .admin ? "Clean \(fmtBytes(selectedBytes))…" : "Clean \(fmtBytes(selectedBytes))")
                }
            }
            .buttonStyle(NeoButtonStyle(fill: tier == .free ? NB.green : NB.redInk, textColor: .white, big: true))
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

struct CleanOutcomeBox: Identifiable {
    let outcome: CleanOutcome
    var id: String { "\(outcome.freedBytes)-\(outcome.okCount)-\(outcome.failCount)-\(outcome.cancelled)" }
    init(_ o: CleanOutcome) { outcome = o }
}

// MARK: - Category card

struct CategoryCard: View {
    @EnvironmentObject var state: AppState
    let cat: CategoryResult
    let tier: Tier
    @Binding var expanded: Set<String>
    @State private var showInfo = false

    private var allSelected: Bool {
        !cat.items.isEmpty && cat.items.allSatisfy { state.selection.contains($0.id) }
    }
    private var isExpanded: Bool { expanded.contains(cat.id) }

    var body: some View {
        VStack(spacing: 0) {
            // header row
            HStack(spacing: 12) {
                Button {
                    toggleAll()
                } label: {
                    NeoCheckbox(isOn: allSelected, disabled: false)
                }
                .buttonStyle(.plain)

                Image(systemName: cat.rule.icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(NB.ink)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(cat.rule.name).font(.heavy(15)).foregroundStyle(NB.ink)
                        if cat.rule.tier == .admin { NeoTag(text: "password", fill: NB.pink) }
                        if cat.rule.warning != nil { NeoTag(text: "read first", fill: NB.cream, textColor: NB.brown) }
                        if cat.accessDenied { NeoTag(text: "partly unreadable", fill: NB.redTint, textColor: NB.redInk) }
                    }
                    Text(cat.rule.explain.what)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(NB.muted)
                        .lineLimit(isExpanded ? nil : 1)
                }

                Spacer()

                Button {
                    showInfo.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(NB.muted)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showInfo, arrowEdge: .bottom) {
                    InfoPopover(rule: cat.rule)
                }

                Text(cat.items.contains(where: { !$0.sizeKnown })
                     ? "\(cat.items.count) snapshot\(cat.items.count == 1 ? "" : "s")"
                     : fmtBytes(cat.totalBytes))
                    .font(.display(17)).foregroundStyle(NB.ink).monospacedDigit()

                Button {
                    if isExpanded { expanded.remove(cat.id) } else { expanded.insert(cat.id) }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .black))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .foregroundStyle(NB.ink)
                }
                .buttonStyle(.plain)
            }
            .padding(14)

            if let warning = cat.rule.warning, isExpanded || !cat.rule.defaultOn {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(NB.brown)
                    Text(warning).font(.system(size: 11, weight: .semibold)).foregroundStyle(NB.brown)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, isExpanded ? 8 : 12)
            }

            if isExpanded {
                Rectangle().fill(NB.ink).frame(height: 2)
                VStack(spacing: 0) {
                    ForEach(cat.items.prefix(60)) { item in
                        ItemRow(item: item)
                        if item.id != cat.items.prefix(60).last?.id {
                            Rectangle().fill(NB.ink.opacity(0.12)).frame(height: 1)
                                .padding(.leading, 46)
                        }
                    }
                    if cat.items.count > 60 {
                        Text("+ \(cat.items.count - 60) smaller items (selected with the category checkbox)")
                            .font(.mono(10)).foregroundStyle(NB.muted)
                            .padding(10)
                    }
                }
                .background(NB.offwhite.opacity(0.6))
            }
        }
        .neoCard(NB.white, radius: 12, offset: 4)
    }

    private func toggleAll() {
        if allSelected {
            for i in cat.items { state.selection.remove(i.id) }
        } else {
            for i in cat.items { state.selection.insert(i.id) }
        }
    }
}

// MARK: - Item row

struct ItemRow: View {
    @EnvironmentObject var state: AppState
    let item: ScannedItem

    private var isOn: Bool { state.selection.contains(item.id) }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if isOn { state.selection.remove(item.id) } else { state.selection.insert(item.id) }
            } label: {
                NeoCheckbox(isOn: isOn, disabled: false)
            }
            .buttonStyle(.plain)

            Text(item.name)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(NB.ink)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            if item.sizeKnown {
                Text(fmtBytes(item.bytes))
                    .font(.mono(11.5)).foregroundStyle(NB.muted).monospacedDigit()
            } else {
                Text("size freed on delete").font(.mono(9.5)).foregroundStyle(NB.muted)
            }

            Button {
                NSWorkspace.shared.selectFile(item.path, inFileViewerRootedAtPath: "")
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(NB.muted)
            }
            .buttonStyle(.plain)
            .help("Show in Finder")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}

// MARK: - Info popover: the four explanation strings (docs/05)

struct InfoPopover: View {
    let rule: Rule
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            infoBlock("What it is", rule.explain.what)
            infoBlock("Why it's \(rule.tier == .admin ? "admin-tier" : "safe")", rule.explain.why)
            infoBlock("After deletion", rule.explain.after)
        }
        .padding(16)
        .frame(width: 320)
        .background(NB.offwhite)
    }
    private func infoBlock(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased()).font(.mono(9)).tracking(1.2).foregroundStyle(NB.brown)
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(NB.ink)
        }
    }
}
