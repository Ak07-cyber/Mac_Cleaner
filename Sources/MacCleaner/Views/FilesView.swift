import SwiftUI

// Whole-folder-structure browser: Documents, Downloads, everything under ~,
// sized, checkable, deletable (always Trash — these are the user's files).

struct FilesView: View {
    @EnvironmentObject var state: AppState
    @State private var confirming = false

    private var home: String { NSHomeDirectory() }
    private var selectedCount: Int { state.browserSelection.count }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                header
                shortcuts
                breadcrumbs
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 0) {
                    if state.browserLoading && state.browserEntries.isEmpty {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("Reading folder…").font(.system(size: 13, weight: .semibold)).foregroundStyle(NB.muted)
                            Spacer()
                        }
                        .padding(18)
                    } else if state.browserEntries.isEmpty {
                        HStack {
                            Image(systemName: "tray").foregroundStyle(NB.muted)
                            Text("Empty folder (or macOS denied access — check Privacy settings).")
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(NB.muted)
                            Spacer()
                        }
                        .padding(18)
                    } else {
                        entriesList
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
            trashBar
        }
        .background(NB.offwhite)
        .onAppear {
            if state.browserEntries.isEmpty { state.browse(to: home) }
        }
        .confirmationDialog(
            "Move \(selectedCount) item\(selectedCount == 1 ? "" : "s") (\(fmtBytes(state.browserSelectionBytes))) to Trash?",
            isPresented: $confirming, titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) { state.trashBrowserSelection() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("These are your files — they go to the Trash, so you can recover them until you empty it.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            NeoTag(text: "your folders, sized honestly", fill: NB.cream)
            Text("Files").font(.display(30)).foregroundStyle(NB.ink)
            Text("Browse any folder with real on-disk sizes. Tick what you don't need — deletions go to the Trash, never straight to gone.")
                .font(.system(size: 13.5, weight: .medium)).foregroundStyle(NB.muted)
        }
    }

    private var shortcuts: some View {
        HStack(spacing: 8) {
            shortcut("Home", "house.fill", home)
            shortcut("Documents", "doc.fill", "\(home)/Documents")
            shortcut("Downloads", "arrow.down.circle.fill", "\(home)/Downloads")
            shortcut("Desktop", "menubar.dock.rectangle", "\(home)/Desktop")
            shortcut("Movies", "film.fill", "\(home)/Movies")
            shortcut("Pictures", "photo.fill", "\(home)/Pictures")
            shortcut("Music", "music.note", "\(home)/Music")
            Spacer()
        }
    }

    private func shortcut(_ label: String, _ icon: String, _ path: String) -> some View {
        Button {
            state.browse(to: path)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(label)
            }
        }
        .buttonStyle(NeoButtonStyle(fill: state.browserPath == path ? NB.pink : NB.white))
    }

    private var breadcrumbs: some View {
        let rel = state.browserPath.hasPrefix(home)
            ? String(state.browserPath.dropFirst(home.count)).split(separator: "/").map(String.init)
            : state.browserPath.split(separator: "/").map(String.init)
        let baseIsHome = state.browserPath.hasPrefix(home)

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button { state.browse(to: baseIsHome ? home : "/") } label: {
                    Text(baseIsHome ? "~" : "/").font(.mono(12, weight: .black)).foregroundStyle(NB.redInk)
                }
                .buttonStyle(.plain)

                ForEach(Array(rel.enumerated()), id: \.offset) { i, comp in
                    Text("/").font(.mono(11)).foregroundStyle(NB.muted)
                    Button {
                        let prefix = baseIsHome ? home : ""
                        state.browse(to: prefix + "/" + rel.prefix(i + 1).joined(separator: "/"))
                    } label: {
                        Text(comp).font(.mono(12, weight: .bold)).foregroundStyle(NB.ink)
                    }
                    .buttonStyle(.plain)
                }
                if state.browserLoading { ProgressView().controlSize(.mini).padding(.leading, 4) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(NB.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(NB.ink, lineWidth: 2.5)
        )
    }

    private var entriesList: some View {
        VStack(spacing: 0) {
            ForEach(state.browserEntries) { entry in
                FileRow(entry: entry)
                if entry.id != state.browserEntries.last?.id {
                    Rectangle().fill(NB.ink.opacity(0.1)).frame(height: 1).padding(.leading, 46)
                }
            }
        }
        .neoCard(NB.white, radius: 12, offset: 4)
    }

    private var trashBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("SELECTED").font(.mono(9)).tracking(1.2).foregroundStyle(NB.muted)
                Text(fmtBytes(state.browserSelectionBytes))
                    .font(.display(22)).foregroundStyle(NB.ink).monospacedDigit()
            }
            NeoTag(text: "goes to trash — recoverable", fill: NB.greenTint)
            Spacer()
            if state.cleaning {
                ProgressView().controlSize(.small)
            }
            Button {
                confirming = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "trash.fill")
                    Text("Move \(fmtBytes(state.browserSelectionBytes)) to Trash")
                }
            }
            .buttonStyle(NeoButtonStyle(fill: NB.redInk, textColor: .white, big: true))
            .disabled(selectedCount == 0 || state.cleaning)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(
            Rectangle().fill(NB.cream)
                .overlay(Rectangle().fill(NB.ink).frame(height: 3), alignment: .top)
        )
    }
}

// MARK: - Row

struct FileRow: View {
    @EnvironmentObject var state: AppState
    let entry: FileEntry

    private var isOn: Bool { state.browserSelection.contains(entry.path) }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if isOn { state.browserSelection.remove(entry.path) }
                else { state.browserSelection.insert(entry.path) }
            } label: {
                NeoCheckbox(isOn: isOn, disabled: false)
            }
            .buttonStyle(.plain)

            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.path))
                .resizable()
                .frame(width: 22, height: 22)

            if entry.isDir {
                Button {
                    state.browse(to: entry.path)
                } label: {
                    HStack(spacing: 6) {
                        Text(entry.name)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(NB.ink)
                            .lineLimit(1).truncationMode(.middle)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(NB.muted)
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text(entry.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NB.ink)
                    .lineLimit(1).truncationMode(.middle)
            }

            Spacer()

            if let b = entry.bytes {
                Text(fmtBytes(b)).font(.mono(11.5)).foregroundStyle(NB.muted).monospacedDigit()
            } else {
                ProgressView().controlSize(.mini)
            }

            Button {
                NSWorkspace.shared.selectFile(entry.path, inFileViewerRootedAtPath: "")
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
