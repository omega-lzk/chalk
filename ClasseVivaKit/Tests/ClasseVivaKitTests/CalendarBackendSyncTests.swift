import Foundation
import Testing
@testable import ClasseVivaKit

/// Calendario finto in memoria: prova la sincronizzazione senza EventKit né Android.
final class FakeCalendarBackend: CalendarBackend, @unchecked Sendable {
    struct Stored { var calendarID: String; var spec: CalendarItemSpec }
    var granted = true
    var denied = false
    var calendarList: [BackendCalendar] = []
    var events: [String: Stored] = [:]
    private var counter = 0

    var hasAccess: Bool { granted }
    var accessWasDenied: Bool { denied }
    func requestAccess() async -> Bool { granted }
    func calendars() throws -> [BackendCalendar] { calendarList }
    func createCalendar(title: String, colorHex: String) throws -> String {
        counter += 1
        let id = "cal\(counter)"
        calendarList.append(BackendCalendar(id: id, title: title))
        return id
    }
    func deleteCalendar(id: String) throws {
        calendarList.removeAll { $0.id == id }
        events = events.filter { $0.value.calendarID != id }
    }
    func events(calendarID: String, window: DateInterval) throws -> [BackendEvent] {
        events.filter { $0.value.calendarID == calendarID && window.contains($0.value.spec.start) }
            .map { BackendEvent(id: $0.key, marker: $0.value.spec.url) }
    }
    func create(_ spec: CalendarItemSpec, calendarID: String) throws {
        counter += 1
        events["e\(counter)"] = Stored(calendarID: calendarID, spec: spec)
    }
    func update(eventID: String, _ spec: CalendarItemSpec) throws { events[eventID]?.spec = spec }
    func delete(eventID: String) throws { events[eventID] = nil }
}

@Suite("Sincronizzazione del calendario con un archivio generico")
struct CalendarBackendSyncTests {
    let window = DateInterval(start: Date(timeIntervalSince1970: 1_800_000_000), duration: 30 * 86_400)

    func spec(_ key: String, _ title: String, target: CalendarTarget = .agenda, days: Double = 1) -> CalendarItemSpec {
        let start = window.start.addingTimeInterval(days * 86_400)
        return CalendarItemSpec(key: key, target: target, title: title, notes: "n", start: start,
                                end: start.addingTimeInterval(3600), isAllDay: false, alarmOffset: nil)
    }

    func engine(_ backend: FakeCalendarBackend) -> CalendarSyncEngine {
        CalendarSyncEngine(backend: backend, defaults: UserDefaults(suiteName: "test-\(UUID().uuidString)")!)
    }

    @Test func createsOwnCalendarAndEventsThenIsIdempotent() throws {
        let backend = FakeCalendarBackend()
        let engine = engine(backend)
        let specs = [spec("1", "Verifica"), spec("2", "Compito", target: .homework)]
        let first = try engine.sync(specs, window: window, options: SyncOptions())
        #expect(first.created == 2)
        #expect(Set(backend.calendarList.map(\.title)) == ["Chalk – Agenda", "Chalk – Compiti"])
        let second = try engine.sync(specs, window: window, options: SyncOptions())
        #expect(second.created + second.updated + second.deleted == 0)
        #expect(backend.calendarList.count == 2)
    }

    @Test func updatesChangedAndDeletesVanishedEvents() throws {
        let backend = FakeCalendarBackend()
        let engine = engine(backend)
        _ = try engine.sync([spec("1", "Verifica"), spec("2", "Gita")], window: window, options: SyncOptions())
        let report = try engine.sync([spec("1", "Verifica di storia")], window: window, options: SyncOptions())
        #expect(report.updated == 1)
        #expect(report.deleted == 1)
        #expect(backend.events.values.map(\.spec.title) == ["Verifica di storia"])
    }

    @Test func withoutHomeworkTheHomeworkEventsAreRemoved() throws {
        let backend = FakeCalendarBackend()
        let engine = engine(backend)
        let specs = [spec("1", "Verifica"), spec("2", "Compito", target: .homework)]
        _ = try engine.sync(specs, window: window, options: SyncOptions())
        // Chi chiama non passa più i compiti: quelli già scritti vanno tolti dal loro calendario.
        let report = try engine.sync([specs[0]], window: window, options: SyncOptions(includeHomework: false))
        #expect(report.deleted == 1)
    }

    @Test func withoutAccessSyncThrows() {
        let backend = FakeCalendarBackend()
        backend.granted = false
        #expect(throws: CalendarSyncError.self) {
            try engine(backend).sync([], window: window, options: SyncOptions())
        }
    }

    @Test func removeCalendarsDeletesOnlyTheOnesWithOurTitle() throws {
        let backend = FakeCalendarBackend()
        let engine = engine(backend)
        _ = try engine.sync([spec("1", "Verifica")], window: window, options: SyncOptions())
        backend.calendarList.append(BackendCalendar(id: "altro", title: "Personale"))
        try engine.removeCalendars()
        #expect(backend.calendarList.map(\.title) == ["Personale"])
    }

    @Test func duplicateCalendarsWithOurNameAreMergedIntoOne() throws {
        let backend = FakeCalendarBackend()
        let engine = engine(backend)
        _ = try engine.sync([spec("1", "Verifica")], window: window, options: SyncOptions(includeHomework: false))
        _ = try backend.createCalendar(title: "Chalk – Agenda", colorHex: "#000000")
        _ = try engine.sync([spec("1", "Verifica")], window: window, options: SyncOptions(includeHomework: false))
        #expect(backend.calendarList.filter { $0.title == "Chalk – Agenda" }.count == 1)
        #expect(backend.events.count == 1)
    }
}
