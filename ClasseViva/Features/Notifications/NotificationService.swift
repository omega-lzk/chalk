#if os(iOS)
import ClasseVivaKit
import Foundation
import UserNotifications

/// Notifiche locali: le novità dopo un aggiornamento e i promemoria delle verifiche.
/// Funzioni non isolate che ricevono solo valori `Sendable`: il centro notifiche e le richieste
/// restano dentro la funzione, senza passare da un attore all'altro.
enum LocalNotifications {
    static let kindKey = "kind"

    /// Chiede il permesso solo se non è mai stato chiesto. Vero se è appena stato concesso.
    static func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return false }
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Log.write(.app, .error, "permesso notifiche: \(error.localizedDescription)")
            return false
        }
    }

    /// Notifiche spente dalle Impostazioni di iOS.
    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Novità: subito.
    static func post(_ alerts: [LocalAlert]) async {
        let center = UNUserNotificationCenter.current()
        for alert in alerts {
            let request = UNNotificationRequest(identifier: alert.id,
                                                content: content(title: alert.title, body: alert.body, kind: alert.kind),
                                                trigger: nil)
            do {
                try await center.add(request)
            } catch {
                Log.write(.app, .error, "notifica non inviata: \(error.localizedDescription)")
            }
        }
    }

    /// Verifiche: sostituisce i promemoria in attesa (prefisso `test-`) con quelli nuovi, a orario fisso,
    /// così arrivano anche se iOS non risveglia l'app.
    static func replaceTestReminders(with reminders: [TestReminder]) async {
        let center = UNUserNotificationCenter.current()
        let wanted = Set(reminders.map(\.id))
        // Quelli che restano si sostituiscono aggiungendoli di nuovo con lo stesso identificatore.
        let stale = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(NotificationPlanner.testIDPrefix) && !wanted.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        for reminder in reminders {
            // Componenti nell'ora locale del telefono: indicano lo stesso istante calcolato in ora italiana.
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(identifier: reminder.id,
                                                content: content(title: reminder.title, body: nil, kind: .test),
                                                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            do {
                try await center.add(request)
            } catch {
                Log.write(.app, .error, "promemoria non programmato: \(error.localizedDescription)")
            }
        }
    }

    /// All'uscita dall'account: niente notifiche in attesa né già mostrate.
    static func removeAll() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    /// Senza corpo il testo va nel corpo (una notifica con il solo titolo può non comparire).
    private static func content(title: String, body: String?, kind: LocalAlert.Kind) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        if let body, !body.isEmpty {
            content.title = title
            content.body = body
        } else {
            content.body = title
        }
        content.sound = .default
        content.threadIdentifier = kind.rawValue
        content.userInfo = [kindKey: kind.rawValue]
        return content
    }
}

/// Delegate del centro notifiche, impostato all'avvio: in primo piano nessun banner,
/// al tocco si apre la sezione giusta.
@MainActor
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    private weak var state: AppState?
    /// Tocco arrivato prima che l'app fosse pronta (app aperta dalla notifica).
    private var pendingTap: (kind: LocalAlert.Kind, identifier: String)?

    func activate() {
        UNUserNotificationCenter.current().delegate = self
    }

    func attach(_ state: AppState) {
        self.state = state
        if let tap = pendingTap {
            pendingTap = nil
            state.open(tap.kind, identifier: tap.identifier)
        }
    }

    private func open(_ kind: LocalAlert.Kind, identifier: String) {
        if let state {
            state.open(kind, identifier: identifier)
        } else {
            pendingTap = (kind, identifier)
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // L'app è aperta: le novità si vedono già, ma il promemoria delle verifiche (delle 18) no.
        let kind = (notification.request.content.userInfo[LocalNotifications.kindKey] as? String)
            .flatMap(LocalAlert.Kind.init(rawValue:))
        completionHandler(kind == .test ? [.banner, .list, .sound] : [])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let request = response.notification.request
        let identifier = request.identifier
        let kind = (request.content.userInfo[LocalNotifications.kindKey] as? String).flatMap(LocalAlert.Kind.init(rawValue:))
        if let kind {
            Task { @MainActor in self.open(kind, identifier: identifier) }
        }
        completionHandler()
    }
}
#endif
