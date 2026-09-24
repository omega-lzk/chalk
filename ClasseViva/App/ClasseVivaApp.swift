import SwiftUI

@main
struct ClasseVivaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()

    var body: some Scene {
        Window("ClasseViva", id: "main") {
            RootView()
                .environment(state)
                .tint(Palette.event)
                .frame(minWidth: 900, minHeight: 600)
                .task { await state.bootstrap() }
        }
        .defaultSize(width: 1180, height: 780)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Aggiorna") { Task { await state.refresh() } }
                    .keyboardShortcut("r")
                    .disabled(state.phase != .ready || state.isRefreshing)
                Divider()
                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) { state.section = section }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                        .disabled(state.phase != .ready)
                }
            }
        }

        Settings {
            SettingsView()
                .environment(state)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Chiudendo la finestra l'app resta attiva e continua a sincronizzare il calendario.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
