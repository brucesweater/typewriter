import SwiftUI

@main
struct TypewriterApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    init() {
        TypewriterAudio.shared.prepare()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .onChange(of: phase) { _, p in
                    if p != .active { store.saveNow() }
                }
        }
    }
}
