import Foundation

/// Scrive l'agenda in due calendari Google dedicati. Fa lo stesso di `CalendarSyncService` (Apple):
/// non tocca mai eventi senza le nostre proprietà private (`cvKey`).
public struct GoogleCalendarSync: Sendable {
    private let api: any GoogleCalendarAPI
    /// UserDefaults è sicuro tra thread, ma nell'SDK non è dichiarato `Sendable`.
    private nonisolated(unsafe) let defaults: UserDefaults

    private static let calendarKeys: [CalendarTarget: String] = [
        .agenda: "google.calendar.agenda.id", .homework: "google.calendar.homework.id"
    ]
    private static let titles: [CalendarTarget: String] = [
        .agenda: "ClasseViva – Agenda", .homework: "ClasseViva – Compiti"
    ]
    /// Richieste di scrittura insieme: oltre, Google risponde "troppe richieste".
    private static let batchSize = 4

    public init(api: any GoogleCalendarAPI, defaults: UserDefaults = .standard) {
        self.api = api
        self.defaults = defaults
    }

    /// Vero se l'app ha salvato l'id di almeno un calendario ClasseViva su Google (creato o ritrovato e non ancora
    /// tolto): serve a dire che lì possono essere rimasti calendari anche quando Google non è più collegato.
    public static func hasSavedCalendars(in defaults: UserDefaults = .standard) -> Bool {
        calendarKeys.values.contains { defaults.string(forKey: $0) != nil }
    }

    private enum Operation: Sendable {
        case create(GoogleEventBody, calendarID: String)
        case update(GoogleEventBody, eventID: String, calendarID: String)
        case delete(eventID: String, calendarID: String)

        var name: String {
            switch self {
            case .create: "creazione"
            case .update: "aggiornamento"
            case .delete: "eliminazione"
            }
        }
    }

    /// Un rifiuto permanente di un solo evento (400, 404, 422…): quell'evento si salta e si riprova alla prossima
    /// sincronizzazione. 401, 403, 429 e gli errori di rete o del server interrompono tutto.
    static func isPermanent(_ error: any Error) -> Bool {
        guard let auth = error as? GoogleAuthError, case .http(let status, _) = auth else { return false }
        return (400..<500).contains(status) && ![401, 403, 429].contains(status)
    }

    public func sync(_ specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions) async throws -> SyncReport {
        // Il calendario Compiti serve se i compiti sono attivi; con i compiti spenti si usa solo se esiste ancora
        // (per ripulirlo) e non lo si ricrea mai, nemmeno se l'utente l'ha cancellato a mano.
        var calendars: [CalendarTarget: String] = [:]
        for target in CalendarTarget.allCases {
            let key = Self.calendarKeys[target]!
            let title = Self.titles[target]!
            let known = defaults.string(forKey: key)
            let id: String?
            if target == .agenda || options.includeHomework {
                id = try await api.ensureCalendar(title: title, knownID: known)
            } else {
                id = try await api.findCalendar(title: title, knownID: known)
            }
            guard let id else {
                defaults.removeObject(forKey: key)
                continue
            }
            defaults.set(id, forKey: key)
            calendars[target] = id
        }

        let desired = specs.filter {
            window.start <= $0.start && $0.start < window.end && calendars[$0.target] != nil && ($0.target == .agenda || options.includeHomework)
        }

        // Gli id degli eventi sono unici solo dentro un calendario: l'identificatore porta anche il calendario.
        var existing: [ExistingItem] = []
        var locations: [String: (calendarID: String, eventID: String)] = [:]
        for (target, calendarID) in calendars.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            for event in try await api.events(calendarID: calendarID, window: window).sorted(by: { $0.id < $1.id }) {
                guard let item = GoogleCalendarMapping.existingItem(from: event, target: target) else { continue }
                let identifier = calendarID + "/" + event.id
                existing.append(ExistingItem(identifier: identifier, key: item.key, hash: item.hash, target: target))
                locations[identifier] = (calendarID, event.id)
            }
        }

        let plan = SyncPlanner.plan(desired: desired, existing: existing)
        var operations: [Operation] = []

        for spec in plan.create {
            guard let calendarID = calendars[spec.target] else { continue }
            operations.append(.create(GoogleCalendarMapping.body(for: spec), calendarID: calendarID))
        }
        for (identifier, spec) in plan.update {
            guard let place = locations[identifier] else { continue }
            operations.append(.update(GoogleCalendarMapping.body(for: spec), eventID: place.eventID, calendarID: place.calendarID))
        }
        for identifier in plan.delete {
            guard let place = locations[identifier] else { continue }
            operations.append(.delete(eventID: place.eventID, calendarID: place.calendarID))
        }

        // Il rapporto conta solo le scritture riuscite.
        let report = try await run(operations)
        Log.sync.info("sync Google: \(desired.count, privacy: .public) eventi attesi, \(existing.count, privacy: .public) presenti → +\(report.created, privacy: .public) ~\(report.updated, privacy: .public) -\(report.deleted, privacy: .public)")
        return report
    }

    /// Elimina i calendari ClasseViva da Google (e quindi tutti i loro eventi), come su Apple.
    /// Si cercano anche per titolo: dopo una reinstallazione gli id salvati si perdono.
    public func removeCalendars() async throws {
        for target in CalendarTarget.allCases {
            let key = Self.calendarKeys[target]!
            let known = defaults.string(forKey: key)
            if let id = try await api.findCalendar(title: Self.titles[target]!, knownID: known) {
                try await api.deleteCalendar(id: id)
            }
            defaults.removeObject(forKey: key)
        }
    }

    /// A gruppi di 4 alla volta. Un evento rifiutato in modo permanente si salta (e si registra, senza id né token).
    private func run(_ operations: [Operation]) async throws -> SyncReport {
        let api = self.api
        var report = SyncReport()
        var index = 0
        while index < operations.count {
            let batch = operations[index..<min(index + Self.batchSize, operations.count)]
            index += Self.batchSize
            let done: [Operation] = try await withThrowingTaskGroup(of: Operation?.self) { group in
                for operation in batch {
                    group.addTask {
                        do {
                            switch operation {
                            case .create(let body, let calendarID):
                                try await api.insert(body, calendarID: calendarID)
                            case .update(let body, let eventID, let calendarID):
                                try await api.patch(eventID: eventID, body: body, calendarID: calendarID)
                            case .delete(let eventID, let calendarID):
                                try await api.delete(eventID: eventID, calendarID: calendarID)
                            }
                            return operation
                        } catch where Self.isPermanent(error) {
                            Log.sync.error("evento Google saltato (\(operation.name, privacy: .public)): \(error.localizedDescription, privacy: .public)")
                            return nil
                        }
                    }
                }
                var finished: [Operation] = []
                for try await operation in group { if let operation { finished.append(operation) } }
                return finished
            }
            for operation in done {
                switch operation {
                case .create: report.created += 1
                case .update: report.updated += 1
                case .delete: report.deleted += 1
                }
            }
        }
        return report
    }
}
