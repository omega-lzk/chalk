import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Widget Oggi/Domani")
struct WidgetFeedTests {
    let cal = CVDate.calendar

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func slot(_ weekday: Int, _ hour: Int, _ code: String, span: Int = 1, start: Int, end: Int) -> TimetableSlot {
        TimetableSlot(weekday: weekday, hour: hour, span: span, code: code, teachers: ["DOCA"], room: nil,
                      start: start, end: end)
    }

    /// Lunedì: Italiano, Matematica, Informatica (3ª–4ª). Venerdì: Storia, Inglese, Matematica (fine 11:10).
    var timetable: Timetable {
        Timetable(className: "3B", title: "", slots: [
            slot(2, 1, "ITA", start: 490, end: 550),
            slot(2, 2, "MAT", start: 550, end: 610),
            slot(2, 3, "INF", span: 2, start: 610, end: 730),
            slot(3, 1, "ITA", start: 490, end: 550),
            slot(4, 1, "ITA", start: 490, end: 550),
            slot(5, 1, "ITA", start: 490, end: 550),
            slot(6, 1, "STO", start: 490, end: 550),
            slot(6, 2, "ING", start: 550, end: 610),
            slot(6, 3, "MAT", start: 610, end: 670)
        ])
    }

    func testEvent(_ id: Int, _ text: String, subject: String, day: String) -> AgendaEvent {
        AgendaEvent(evtId: id, evtCode: "AGNT", evtDatetimeBegin: "\(day)T00:00:00+01:00", evtDatetimeEnd: nil,
                    isFullDay: true, notes: text, authorName: "DOCA ALFA", classDesc: "3B INFORMATICA",
                    subjectId: nil, subjectDesc: subject)
    }

    func makeFeed(now: Date) -> WidgetFeed {
        var snapshot = Snapshot()
        snapshot.timetable = timetable
        snapshot.agenda = [
            testEvent(1, "Verifica sulle derivate", subject: "MATEMATICA", day: "2026-11-30"),
            testEvent(2, "Esercizi pag. 12", subject: "LINGUA E LETTERATURA ITALIANA", day: "2026-11-30")
        ]
        snapshot.updatedAt = now
        return WidgetFeed.build(snapshot: snapshot, resolver: SubjectResolver(timetable: timetable, lessons: []),
                                now: now, calendar: cal)
    }

    @Test func buildFridayThenMonday() throws {
        // Venerdì 27 novembre 2026, 9:00
        let feed = makeFeed(now: date(2026, 11, 27, 9))
        #expect(feed.days.count == 7)
        #expect(feed.days[0].date == date(2026, 11, 27))
        #expect(feed.days[1].date == date(2026, 11, 30))
        #expect(feed.days[0].lessons.map(\.subject) == ["Storia", "Inglese", "Matematica"])
        #expect(feed.days[0].lastEnd == 670)

        let monday = feed.days[1]
        // Solo le verifiche, non i compiti.
        #expect(monday.tests == [WidgetTest(subject: "Matematica", text: "Verifica sulle derivate")])
        #expect(monday.lessons.map(\.hoursLabel) == ["1ª", "2ª", "3ª–4ª"])
        #expect(monday.lessons.map(\.hasTest) == [false, true, false])
        #expect(feed.days[0].lessons.allSatisfy { !$0.hasTest })
    }

    @Test func buildOnWeekendStartsFromMonday() {
        let feed = makeFeed(now: date(2026, 11, 28, 10))
        // Oggi non è giorno di scuola: solo i prossimi 6.
        #expect(feed.days.first?.date == date(2026, 11, 30))
        #expect(feed.days.count == 6)
    }

    @Test func focusBeforeLastHourIsTodayFromCurrentHour() throws {
        let feed = makeFeed(now: date(2026, 11, 27, 7))
        let focus = try #require(feed.focus(at: date(2026, 11, 27, 9, 20), calendar: cal))
        #expect(focus.title == "Oggi")
        #expect(focus.isToday)
        #expect(focus.lessons.map(\.hour) == [2, 3])
        #expect(focus.currentHour == 2)

        let early = try #require(feed.focus(at: date(2026, 11, 27, 7, 30), calendar: cal))
        #expect(early.title == "Oggi")
        #expect(early.lessons.count == 3)
        #expect(early.currentHour == nil)
    }

    @Test func focusAfterLastHourIsNextSchoolDay() throws {
        let feed = makeFeed(now: date(2026, 11, 27, 7))
        let focus = try #require(feed.focus(at: date(2026, 11, 27, 11, 10), calendar: cal))
        #expect(focus.title == "Lunedì")
        #expect(!focus.isToday)
        #expect(focus.day.date == date(2026, 11, 30))
        #expect(focus.lessons.first?.hour == 1)
        #expect(focus.day.tests.count == 1)

        let lastMinute = try #require(feed.focus(at: date(2026, 11, 27, 11, 9), calendar: cal))
        #expect(lastMinute.title == "Oggi")
        #expect(lastMinute.lessons.map(\.hour) == [3])
    }

    @Test func focusOnWeekend() throws {
        let feed = makeFeed(now: date(2026, 11, 27, 7))
        #expect(feed.focus(at: date(2026, 11, 28, 10), calendar: cal)?.title == "Lunedì")
        #expect(feed.focus(at: date(2026, 11, 29, 10), calendar: cal)?.title == "Domani")
        let monday = try #require(feed.focus(at: date(2026, 11, 30, 7), calendar: cal))
        #expect(monday.title == "Oggi")
        #expect(monday.lessons.count == 3)
    }

    @Test func focusWithoutFutureDaysIsNil() {
        let feed = WidgetFeed(generatedAt: date(2026, 11, 1), updatedAt: date(2026, 11, 1), weekdays: SchoolDays.defaultWeekdays,
                              days: [WidgetDay(date: date(2026, 11, 2), lessons: [], tests: [])])
        #expect(feed.focus(at: date(2026, 11, 27, 9), calendar: cal) == nil)
        #expect(feed.isStale(at: date(2026, 11, 27, 9)))
        #expect(!feed.isStale(at: date(2026, 11, 2, 9)))
    }

    @Test func timelineDates() {
        let feed = makeFeed(now: date(2026, 11, 27, 7))
        let now = date(2026, 11, 27, 9, 20)
        let dates = feed.timelineDates(after: now, calendar: cal)
        #expect(dates == dates.sorted())
        #expect(dates.allSatisfy { $0 > now })
        #expect(dates.contains(date(2026, 11, 27, 10, 10)))
        #expect(dates.contains(date(2026, 11, 27, 11, 10)))
        #expect(dates.contains(date(2026, 11, 28)))
        #expect(!dates.contains(date(2026, 11, 27, 9, 10)))
        // Sabato: niente ore, ma sempre la mezzanotte.
        #expect(feed.timelineDates(after: date(2026, 11, 28, 10), calendar: cal).first == date(2026, 11, 29))
    }

    @Test func timelineHasEndOfDayWithoutTimes() {
        // Ore senza orari: il widget passa a "Domani" alle 14:00 (`defaultEndOfDay`), quindi serve quella data.
        let lessons = [WidgetLesson(hour: 1, span: 1, subject: "Storia", start: nil, end: nil, hasTest: false)]
        let feed = WidgetFeed(generatedAt: date(2026, 11, 27, 7), updatedAt: date(2026, 11, 27, 7),
                              weekdays: SchoolDays.defaultWeekdays,
                              days: [WidgetDay(date: date(2026, 11, 27), lessons: lessons, tests: []),
                                     WidgetDay(date: date(2026, 11, 30), lessons: lessons, tests: [])])
        let dates = feed.timelineDates(after: date(2026, 11, 27, 9), calendar: cal)
        #expect(dates.first == date(2026, 11, 27, 14))
        #expect(feed.focus(at: date(2026, 11, 27, 14), calendar: cal)?.title == "Lunedì")
    }

    @Test func feedRoundTrip() throws {
        let feed = makeFeed(now: date(2026, 11, 27, 9))
        let data = try JSONEncoder().encode(feed)
        #expect(try JSONDecoder().decode(WidgetFeed.self, from: data) == feed)
    }

    @Test func subjectPaletteIsStable() {
        #expect(SubjectPalette.index(for: "Lab. informatica") == SubjectPalette.index(for: "Informatica"))
        #expect(SubjectPalette.colors.count == 10)
    }

    @Test func appGroupFromInfoPlist() {
        let info: [String: Any] = ["ALTAppGroups": ["group.other.app", "group.me.massimojanconte.chalk.ABCDE12345"]]
        let groups = SharedContainer.candidates(infoDictionary: info, provisioningProfile: nil)
        #expect(groups == ["group.me.massimojanconte.chalk.ABCDE12345", "group.me.massimojanconte.chalk"])
        #expect(SharedContainer.candidates(infoDictionary: [:], provisioningProfile: nil) == ["group.me.massimojanconte.chalk"])
    }

    @Test func appGroupFromProvisioningProfile() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key><array><string>group.me.massimojanconte.chalk.XYZ</string></array>
        </dict></dict></plist>
        """
        var profile = Data([0x30, 0x82, 0x01, 0x00, 0xFF])
        profile.append(Data(plist.utf8))
        profile.append(Data([0x00, 0xA0, 0x82]))
        #expect(SharedContainer.appGroups(inProvisioningProfile: profile) == ["group.me.massimojanconte.chalk.XYZ"])
        #expect(SharedContainer.candidates(infoDictionary: nil, provisioningProfile: profile)
            == ["group.me.massimojanconte.chalk.XYZ", "group.me.massimojanconte.chalk"])
    }
}
