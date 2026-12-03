import ClasseVivaKit
import Foundation

/// Punto d'ingresso per il lavoro periodico di Android (`RefreshWorker.kt`, WorkManager): aggiorna i dati e
/// manda le notifiche come l'aggiornamento in background di iOS. Con l'app chiusa il processo parte da zero.
/* SKIP @bridge */public final class ChalkBackground {
    /// Chiamata da un thread di WorkManager: aspetta la fine. Senza accesso salvato non fa niente.
    /* SKIP @bridge */public static func refreshNow() {
        let done = DispatchSemaphore(value: 0)
        Task { @MainActor in
            let state = AppState()
            #if os(Android)
            CalendarBackendRegistry.current = AndroidCalendarBackend()
            NotificationRouter.shared.activate()
            #endif
            Log.write(.app, .info, "aggiornamento in background")
            await state.backgroundRefresh()
            done.signal()
        }
        _ = done.wait(timeout: .now() + 120)
    }
}
