import CoreGraphics
import Foundation
import EventKit

public struct CalendarSourceOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
}

public enum CalendarSyncError: LocalizedError {
    case accessDenied
    case noSource

    #if os(macOS)
    private static let settingsPath = "Impostazioni di Sistema"
    #else
    private static let settingsPath = "Impostazioni"
    #endif

    public var errorDescription: String? {
        switch self {
        case .accessDenied:
            "L'app non ha accesso al Calendario. Concedilo in \(Self.settingsPath) › Privacy e sicurezza › Calendari."
        case .noSource:
            "Nessun account calendario disponibile per creare i calendari Chalk."
        }
    }
}

/// Scrive l'agenda in due calendari dedicati. Non tocca mai eventi di altri calendari
/// né eventi senza il nostro URL.
/// È un actor: EventKit lavora fuori dal thread principale (sull'iPhone salvare centinaia di eventi
/// su iCloud bloccava l'interfaccia per secondi).
public actor CalendarSyncService {
    private let store = EKEventStore()
    private var defaults: UserDefaults { .standard }

    private static let calendarKeys: [CalendarTarget: String] = [
        .agenda: "calendar.agenda.id", .homework: "calendar.homework.id"
    ]
    private static let titles: [CalendarTarget: String] = [
        .agenda: "Chalk – Agenda", .homework: "Chalk – Compiti"
    ]
    private static func color(_ target: CalendarTarget) -> CGColor {
        switch target {
        case .agenda: CGColor(srgbRed: 0.35, green: 0.40, blue: 0.95, alpha: 1)
        case .homework: CGColor(srgbRed: 0.98, green: 0.55, blue: 0.20, alpha: 1)
        }
    }

    public init() {}

    // MARK: Permessi

    public nonisolated var hasAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    public nonisolated var accessWasDenied: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        return status == .denied || status == .restricted || status == .writeOnly
    }

    public func requestAccess() async -> Bool {
        let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            store.requestFullAccessToEvents { granted, _ in continuation.resume(returning: granted) }
        }
        if granted { store.reset() }
        return granted
    }

    // MARK: Account

    /// Account in cui è possibile creare calendari (iCloud, Sul mio Mac, CalDAV, Exchange).
    public func availableSources() -> [CalendarSourceOption] {
        store.sources
            .filter { [.local, .calDAV, .exchange].contains($0.sourceType) }
            .filter { !$0.calendars(for: .event).isEmpty || $0.sourceType == .local }
            .map { CalendarSourceOption(id: $0.sourceIdentifier, title: $0.sourceType == .local ? Self.localSourceTitle : $0.title) }
    }

    #if os(macOS)
    private static let localSourceTitle = "Sul mio Mac"
    #else
    private static let localSourceTitle = "Sul dispositivo"
    #endif

    private func preferredSource(id: String?) -> EKSource? {
        let sources = store.sources
        if let id, let chosen = sources.first(where: { $0.sourceIdentifier == id }) { return chosen }
        if let iCloud = sources.first(where: { $0.sourceType == .calDAV && $0.title.localizedCaseInsensitiveContains("icloud") }) {
            return iCloud
        }
        return store.defaultCalendarForNewEvents?.source ?? sources.first { $0.sourceType == .local }
    }

    // MARK: Calendari

    /// Il calendario salvato, oppure uno con il nostro nome: l'identificatore dei calendari iCloud
    /// può cambiare dopo una sincronizzazione completa.
    private func existingCalendar(_ target: CalendarTarget) -> EKCalendar? {
        if let id = defaults.string(forKey: Self.calendarKeys[target]!), let calendar = store.calendar(withIdentifier: id) {
            return calendar
        }
        guard let calendar = calendars(titled: Self.titles[target]!).first else { return nil }
        defaults.set(calendar.calendarIdentifier, forKey: Self.calendarKeys[target]!)
        return calendar
    }

    private func calendars(titled title: String) -> [EKCalendar] {
        store.calendars(for: .event).filter { $0.title == title && $0.allowsContentModifications }
    }

    /// Altri calendari con lo stesso nome (creati per errore da versioni precedenti o da un altro Mac).
    private func duplicates(of calendar: EKCalendar, target: CalendarTarget) -> [EKCalendar] {
        calendars(titled: Self.titles[target]!).filter { $0.calendarIdentifier != calendar.calendarIdentifier }
    }

    private func ensureCalendar(_ target: CalendarTarget, sourceID: String?) throws -> EKCalendar {
        if let calendar = existingCalendar(target) { return calendar }
        guard let source = preferredSource(id: sourceID) else { throw CalendarSyncError.noSource }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = Self.titles[target]!
        calendar.cgColor = Self.color(target)
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        defaults.set(calendar.calendarIdentifier, forKey: Self.calendarKeys[target]!)
        Log.write(.sync, .info, "creato il calendario \(calendar.title)")
        return calendar
    }

    /// Elimina i calendari Chalk (e quindi tutti i loro eventi).
    public func removeCalendars() throws {
        for target in CalendarTarget.allCases {
            for calendar in calendars(titled: Self.titles[target]!) {
                try store.removeCalendar(calendar, commit: false)
            }
            defaults.removeObject(forKey: Self.calendarKeys[target]!)
        }
        try store.commit()
    }

    // MARK: Sync

    public func sync(_ specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions, sourceID: String?) throws -> SyncReport {
        guard hasAccess else { throw CalendarSyncError.accessDenied }

        var calendars: [CalendarTarget: EKCalendar] = [:]
        calendars[.agenda] = try ensureCalendar(.agenda, sourceID: sourceID)
        if options.includeHomework {
            calendars[.homework] = try ensureCalendar(.homework, sourceID: sourceID)
        } else if let homework = existingCalendar(.homework) {
            calendars[.homework] = homework // per ripulirlo
        }

        // La fine della finestra è esclusa: EventKit non restituisce gli eventi che iniziano proprio lì.
        let desired = specs.filter { $0.start >= window.start && $0.start < window.end && calendars[$0.target] != nil }

        var existing: [ExistingItem] = []
        var eventsById: [String: EKEvent] = [:]
        var extraCalendars: [EKCalendar] = []
        for (target, calendar) in calendars {
            // Prima il calendario principale: in caso di doppioni si tiene il suo evento.
            let extra = duplicates(of: calendar, target: target)
            extraCalendars += extra
            for cal in [calendar] + extra {
                let predicate = store.predicateForEvents(withStart: window.start, end: window.end, calendars: [cal])
                let events = store.events(matching: predicate).sorted { ($0.eventIdentifier ?? "") < ($1.eventIdentifier ?? "") }
                for event in events {
                    guard let marker = SyncMarker.parse(event.url), let id = event.eventIdentifier else { continue }
                    existing.append(ExistingItem(identifier: id, key: marker.key, hash: marker.hash, target: target))
                    eventsById[id] = event
                }
            }
        }

        let plan = SyncPlanner.plan(desired: desired, existing: existing)
        var report = SyncReport()

        for spec in plan.create {
            guard let calendar = calendars[spec.target] else { continue }
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            apply(spec, to: event)
            try store.save(event, span: .thisEvent, commit: false)
            report.created += 1
        }
        for (identifier, spec) in plan.update {
            guard let event = eventsById[identifier] else { continue }
            apply(spec, to: event)
            try store.save(event, span: .thisEvent, commit: false)
            report.updated += 1
        }
        for identifier in plan.delete {
            guard let event = eventsById[identifier] else { continue }
            try store.remove(event, span: .thisEvent, commit: false)
            report.deleted += 1
        }
        if !plan.isEmpty { try store.commit() }
        removeEmpty(extraCalendars, around: window)
        Log.write(.sync, .info, "sync: \(desired.count) eventi attesi, \(existing.count) presenti → +\(report.created) ~\(report.updated) -\(report.deleted)")
        return report
    }

    /// Un calendario doppio si elimina solo se non contiene più nessun evento.
    private func removeEmpty(_ calendars: [EKCalendar], around window: DateInterval) {
        let start = window.start.addingTimeInterval(-365 * 86_400)
        let end = min(window.end, start.addingTimeInterval(3.9 * 365 * 86_400))
        for calendar in calendars {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [calendar])
            guard store.events(matching: predicate).isEmpty else { continue }
            do {
                try store.removeCalendar(calendar, commit: true)
                Log.write(.sync, .info, "rimosso un calendario doppio vuoto: \(calendar.title)")
            } catch {
                Log.write(.sync, .error, "calendario doppio non rimosso: \(error.localizedDescription)")
            }
        }
    }

    private func apply(_ spec: CalendarItemSpec, to event: EKEvent) {
        event.title = spec.title
        event.notes = spec.notes
        event.isAllDay = spec.isAllDay
        event.startDate = spec.start
        event.endDate = spec.isAllDay ? spec.start : spec.end
        event.url = spec.url
        event.availability = spec.isAllDay ? .free : .busy
        event.alarms = spec.alarmOffset.map { [EKAlarm(relativeOffset: $0)] }
    }
}
