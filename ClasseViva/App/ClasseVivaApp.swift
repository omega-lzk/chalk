import SwiftUI
#if os(iOS)
import UIKit
#endif

@main
struct ClasseVivaApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #else
    @UIApplicationDelegateAdaptor(PhoneAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var updates = UpdateModel()
    #endif
    @State private var state = AppState()

    var body: some Scene {
        #if os(macOS)
        Window("ClasseViva", id: "main") {
            RootView()
                .environment(state)
                .tint(Palette.event)
                .frame(minWidth: 900, minHeight: 600)
                .task {
                    await state.bootstrap()
                    if state.isAutotest { await Autotest.run(state) }
                }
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
        #else
        WindowGroup {
            RootView()
                .environment(state)
                .environment(updates)
                .tint(Palette.event)
                .task {
                    await state.bootstrap()
                    if state.isAutotest { await Autotest.run(state) }
                    if !state.isDemo { await updates.checkIfDue() }
                }
                .onChange(of: state.phase, initial: true) { _, phase in
                    if phase == .ready { Task { await state.requestNotificationPermission() } }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                state.resetFocusDayIfStale()
                Task { await state.refreshIfStale() }
                // All'apertura e al ritorno nell'app, al massimo una volta al giorno.
                if !state.isDemo { Task { await updates.checkIfDue() } }
            case .background:
                state.backgroundedAt = .now
                state.scheduleBackgroundRefresh()
            default: break
            }
        }
        .backgroundTask(.appRefresh(AppState.backgroundRefreshID)) { [state] in
            await state.backgroundRefresh()
        }
        #endif
    }
}

#if os(macOS)
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowSnapshot.scheduleIfRequested()
    }

    /// Chiudendo la finestra l'app resta attiva e continua a sincronizzare il calendario.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
#else
final class PhoneAppDelegate: NSObject, UIApplicationDelegate {
    /// Il delegate delle notifiche va impostato subito, anche quando l'app si apre toccando una notifica.
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if !AppState.launchedInDemo { NotificationRouter.shared.activate() }
        return true
    }
}
#endif
