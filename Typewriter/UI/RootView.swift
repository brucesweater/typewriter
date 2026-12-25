import SwiftUI

enum Panel: String, Identifiable {
    case drawer, settings
    var id: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @State private var panel: Panel?
    @State private var printing = false

    var body: some View {
        MachineScreen(store: store) { action in
            switch action {
            case .drawer: panel = .drawer
            case .settings: panel = .settings
            case .print: printing = true
            }
        }
        .ignoresSafeArea()
        .tint(Color(red: 0.86, green: 0.66, blue: 0.40))
        .sheet(item: $panel, onDismiss: store.focus) { p in
            switch p {
            case .drawer: ManuscriptsView { panel = nil }
            case .settings: SettingsView()
            }
        }
        .fullScreenCover(isPresented: $printing, onDismiss: store.focus) {
            PrintView()
        }
        .onAppear {
            switch UserDefaults.standard.string(forKey: "panel") {
            case "drawer": panel = .drawer
            case "settings": panel = .settings
            case "print": printing = true
            default: break
            }
        }
    }
}

enum MachineAction {
    case drawer, settings, print
}

/// The typewriter itself is UIKit: layers, keys and carriage moves need frame-exact control.
struct MachineScreen: UIViewControllerRepresentable {
    let store: Store
    let onAction: (MachineAction) -> Void

    func makeUIViewController(context: Context) -> TypewriterViewController {
        TypewriterViewController(store: store, onAction: onAction)
    }

    func updateUIViewController(_ vc: TypewriterViewController, context: Context) {}
}
