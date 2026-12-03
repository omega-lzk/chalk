import Foundation

/// Il calendario del telefono visto dalla sincronizzazione: su Android lo fornisce l'app (CalendarContract),
/// su Apple si usa direttamente EventKit (`CalendarSyncService`). Le regole di sincronizzazione stanno in `CalendarSyncEngine`.
public struct BackendCalendar: Equatable, Sendable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

public struct BackendEvent: Equatable, Sendable {
    public let id: String
    /// L'indirizzo che porta chiave e firma (`SyncMarker`); nil per gli eventi dell'utente.
    public let marker: URL?

    public init(id: String, marker: URL?) {
        self.id = id
        self.marker = marker
    }
}

public protocol CalendarBackend: Sendable {
    var hasAccess: Bool { get }
    var accessWasDenied: Bool { get }
    func requestAccess() async -> Bool
    /// Solo calendari in cui si può scrivere.
    func calendars() throws -> [BackendCalendar]
    func createCalendar(title: String, colorHex: String) throws -> String
    func deleteCalendar(id: String) throws
    func events(calendarID: String, window: DateInterval) throws -> [BackendEvent]
    func create(_ spec: CalendarItemSpec, calendarID: String) throws
    func update(eventID: String, _ spec: CalendarItemSpec) throws
    func delete(eventID: String) throws
}

/// Non tocca mai eventi di altri calendari né eventi senza il nostro indirizzo.
public struct CalendarSyncEngine: @unchecked Sendable {
    let backend: CalendarBackend
    let defaults: UserDefaults

    public init(backend: CalendarBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
    }

    static let calendarKeys: [CalendarTarget: String] = [.agenda: "calendar.agenda.id", .homework: "calendar.homework.id"]
    static let titles: [CalendarTarget: String] = [.agenda: "Chalk – Agenda", .homework: "Chalk – Compiti"]
    static let colors: [CalendarTarget: String] = [.agenda: "#5966F2", .homework: "#FA8C33"]

    private func calendars(titled title: String) throws -> [BackendCalendar] {
        try backend.calendars().filter { $0.title == title }
    }

    /// Il calendario salvato, oppure uno con il nostro nome.
    private func existingCalendar(_ target: CalendarTarget) throws -> BackendCalendar? {
        let all = try backend.calendars()
        if let id = defaults.string(forKey: Self.calendarKeys[target]!), let saved = all.first(where: { $0.id == id }) {
            return saved
        }
        guard let found = all.first(where: { $0.title == Self.titles[target]! }) else { return nil }
        defaults.set(found.id, forKey: Self.calendarKeys[target]!)
        return found
    }

    private func ensureCalendar(_ target: CalendarTarget) throws -> BackendCalendar {
        if let calendar = try existingCalendar(target) { return calendar }
        let title = Self.titles[target]!
        let id = try backend.createCalendar(title: title, colorHex: Self.colors[target]!)
        defaults.set(id, forKey: Self.calendarKeys[target]!)
        Log.write(.sync, .info, "creato il calendario \(title)")
        return BackendCalendar(id: id, title: title)
    }

    /// Elimina i calendari Chalk (e quindi tutti i loro eventi).
    public func removeCalendars() throws {
        for target in CalendarTarget.allCases {
            for calendar in try calendars(titled: Self.titles[target]!) {
                try backend.deleteCalendar(id: calendar.id)
            }
            defaults.removeObject(forKey: Self.calendarKeys[target]!)
        }
    }

    public func sync(_ specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions) throws -> SyncReport {
        guard backend.hasAccess else { throw CalendarSyncError.accessDenied }

        var targets: [CalendarTarget: BackendCalendar] = [:]
        targets[.agenda] = try ensureCalendar(.agenda)
        if options.includeHomework {
            targets[.homework] = try ensureCalendar(.homework)
        } else if let homework = try existingCalendar(.homework) {
            targets[.homework] = homework // per ripulirlo
        }

        let desired = specs.filter { window.contains($0.start) && targets[$0.target] != nil }

        var existing: [ExistingItem] = []
        var extraCalendars: [BackendCalendar] = []
        for (target, calendar) in targets {
            // Prima il calendario principale: in caso di doppioni si tiene il suo evento.
            let extra = try calendars(titled: Self.titles[target]!).filter { $0.id != calendar.id }
            extraCalendars += extra
            for cal in [calendar] + extra {
                for event in try backend.events(calendarID: cal.id, window: window).sorted(by: { $0.id < $1.id }) {
                    guard let marker = SyncMarker.parse(event.marker) else { continue }
                    existing.append(ExistingItem(identifier: event.id, key: marker.key, hash: marker.hash, target: target))
                }
            }
        }

        let plan = SyncPlanner.plan(desired: desired, existing: existing)
        var report = SyncReport()
        for spec in plan.create {
            guard let calendar = targets[spec.target] else { continue }
            try backend.create(spec, calendarID: calendar.id)
            report.created += 1
        }
        for (identifier, spec) in plan.update {
            try backend.update(eventID: identifier, spec)
            report.updated += 1
        }
        for identifier in plan.delete {
            try backend.delete(eventID: identifier)
            report.deleted += 1
        }
        // Un calendario doppio si elimina solo se non contiene più nessun evento.
        for calendar in extraCalendars {
            let wide = DateInterval(start: window.start.addingTimeInterval(-365 * 86_400), end: window.end)
            if (try? backend.events(calendarID: calendar.id, window: wide))?.isEmpty == true {
                try? backend.deleteCalendar(id: calendar.id)
                Log.write(.sync, .info, "rimosso un calendario doppio vuoto: \(calendar.title)")
            }
        }
        Log.write(.sync, .info, "sync: \(desired.count) eventi attesi, \(existing.count) presenti → +\(report.created) ~\(report.updated) -\(report.deleted)")
        return report
    }
}
