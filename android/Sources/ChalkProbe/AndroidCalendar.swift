import ClasseVivaKit
import Foundation
import SkipCalendar
import SkipKit

/// Calendario del telefono per la sincronizzazione (CalendarContract, tramite SkipCalendar): calendari locali.
/// Android non ha un campo "indirizzo" negli eventi: chiave e firma stanno nell'ultima riga delle note.
struct AndroidCalendarBackend: CalendarBackend {
    private static let deniedKey = "calendar.android.denied"

    var hasAccess: Bool { CalendarManager.queryCalendarPermission() == .authorized }

    /// Android dice solo "concesso" o "mai chiesto": il rifiuto lo ricordiamo noi.
    var accessWasDenied: Bool { !hasAccess && UserDefaults.standard.bool(forKey: Self.deniedKey) }

    func requestAccess() async -> Bool {
        let read = await PermissionManager.requestPermission(.READ_CALENDAR)
        let write = read == .authorized ? await PermissionManager.requestPermission(.WRITE_CALENDAR) : read
        let granted = read == .authorized && write == .authorized
        UserDefaults.standard.set(!granted, forKey: Self.deniedKey)
        return granted
    }

    func calendars() throws -> [BackendCalendar] {
        try CalendarManager.shared.getCalendars().filter { !$0.isReadOnly }.map { BackendCalendar(id: $0.id, title: $0.title) }
    }

    func createCalendar(title: String, colorHex: String) throws -> String {
        try CalendarManager.shared.createCalendar(title: title, color: colorHex)
    }

    func deleteCalendar(id: String) throws {
        try CalendarManager.shared.deleteCalendar(id: id)
    }

    func events(calendarID: String, window: DateInterval) throws -> [BackendEvent] {
        try CalendarManager.shared.getEvents(calendarIDs: [calendarID], startDate: window.start, endDate: window.end).compactMap { event in
            guard let id = event.id else { return nil }
            return BackendEvent(id: id, marker: Self.marker(in: event.notes))
        }
    }

    func create(_ spec: CalendarItemSpec, calendarID: String) throws {
        let event = CalendarEvent(calendarID: calendarID, title: spec.title, startDate: spec.start, endDate: spec.start)
        Self.apply(spec, to: event)
        _ = try CalendarManager.shared.createEvent(event)
    }

    func update(eventID: String, _ spec: CalendarItemSpec) throws {
        guard let event = try CalendarManager.shared.getEvent(id: eventID) else { return }
        Self.apply(spec, to: event)
        try CalendarManager.shared.updateEvent(event)
    }

    func delete(eventID: String) throws {
        try CalendarManager.shared.deleteEvent(id: eventID)
    }

    private static func apply(_ spec: CalendarItemSpec, to event: CalendarEvent) {
        event.title = spec.title
        event.notes = spec.notes.isEmpty ? spec.url.absoluteString : spec.notes + "\n\n" + spec.url.absoluteString
        event.isAllDay = spec.isAllDay
        event.startDate = spec.start
        event.endDate = spec.isAllDay ? spec.start : spec.end
        event.availability = spec.isAllDay ? .free : .busy
        // SkipCalendar vuole l'anticipo in minuti, SyncPlanner lo dà in secondi.
        event.alarms = spec.alarmOffset.map { [CalendarAlarm(relativeOffset: $0 / 60)] } ?? []
    }

    private static func marker(in notes: String?) -> URL? {
        guard let line = notes?.split(separator: "\n").last, line.hasPrefix(SyncMarker.scheme + "://") else { return nil }
        return URL(string: String(line))
    }
}
