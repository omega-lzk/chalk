import ClasseVivaKit
import SwiftUI

/// La vista radice dell'app Android: `RootView` dell'app, condivisa con iOS e Mac, con lo stesso avvio di `ClasseVivaApp`
/// (accesso, aggiornamento, dati). Dalla schermata di accesso si può provare l'app con i dati di esempio.
struct AppRootView: View {
    @State var state = AppState()
    @State var updates = UpdateModel()
    @Environment(\.scenePhase) var scenePhase

    var body: some View {
        AppSwitch()
            .environment(state)
            .environment(updates)
            .tint(Palette.event)
            // Tema scuro prima del chiaro (regola del progetto): per ora solo scuro, perché le varianti chiare dei colori mancano.
            .preferredColorScheme(.dark)
            .onAppear {
                #if os(Android)
                CalendarBackendRegistry.current = AndroidCalendarBackend()
                NotificationRouter.shared.activate()
                #endif
                Task {
                    await state.bootstrap()
                    await updates.checkIfDue()
                }
            }
            .onChange(of: state.phase, initial: true) { _, phase in
                if phase == .ready { Task { await state.requestNotificationPermission() } }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    state.resetFocusDayIfStale()
                    Task { await state.refreshIfStale() }
                case .background:
                    state.backgroundedAt = .now
                default: break
                }
            }
    }
}

/// Passa ai dati di esempio quando la schermata di accesso lo chiede (`AppState.wantsDemo`).
struct AppSwitch: View {
    @Environment(AppState.self) var state

    var body: some View {
        if state.wantsDemo {
            DemoRootView()
        } else {
            RootView()
        }
    }
}

/// L'app con dati inventati: uno `AppState` demo nuovo, che non tocca mai le credenziali né la cache vere.
struct DemoRootView: View {
    @State var demo: AppState

    init() {
        let state = AppState(demo: true)
        state.loadDemo()
        _demo = State(initialValue: state)
    }

    var body: some View {
        RootView()
            .environment(demo)
    }
}
