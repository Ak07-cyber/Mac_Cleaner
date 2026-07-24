import SwiftUI

@main
struct MacCleanerApp: App {
    @StateObject private var state = AppState()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .preferredColorScheme(.light)   // warm-brutalist palette is light-first (dark theme: later phase)
        }
        .defaultSize(width: 1080, height: 700)
        .windowResizability(.contentMinSize)
    }
}
