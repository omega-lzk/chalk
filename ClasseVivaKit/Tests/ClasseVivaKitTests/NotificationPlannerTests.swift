import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Notifiche")
struct NotificationPlannerTests {
    let cal = CVDate.calendar

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func grade(_ id: Int, _ subject: String = "MATEMATICA", value: Double = 7.5, display: String? = "7½",
               canceled: Bool = false) -> Grade {
        Grade(evtId: id, evtCode: "GRV0", evtDate: "2026-11-20", subjectId: 1, subjectDesc: subject,
              decimalValue: value, displayValue: display, notesForFamily: nil, color: "green", canceled: canceled,
              periodPos: 1, periodDesc: "Primo quadrimestre", componentDesc: "Scritto", weightFactor: 100, noAverage: false)
    }

    func note(_ id: Int, category: String = "NTCL", read: Bool = false) -> DisciplinaryNote {
        DisciplinaryNote(evtId: id, evtDate: "2026-11-20", evtText: nil, authorName: "DOCA ALFA", readStatus: read,
                         warningType: nil, category: category)
    }

    func notice(_ id: Int, read: Bool = false) -> Notice {
        Notice(pubId: id, pubDT: "2026-11-20T10:00:00+01:00", readStatus: read, evtCode: "CF", cntTitle: "Uscita didattica",
               cntCategory: "Circolare", cntHasAttach: false, cntValidFrom: nil, cntValidTo: nil, attachments: nil,
               needSign: false, needJoin: false, needReply: false, needFile: false)
    }

    func test(_ id: Int, _ begin: String, subject: String? = nil) -> AgendaEvent {
        AgendaEvent(evtId: id, evtCode: "AGNT", evtDatetimeBegin: begin, evtDatetimeEnd: nil, isFullDay: false,
                    notes: "Verifica scritta", authorName: "DOCA ALFA", classDesc: "3B INFORMATICA",
                    subjectId: nil, subjectDesc: subject)
    }

    func snapshot(grades: [Grade] = [], notes: [DisciplinaryNote] = [], notices: [Notice] = []) -> Snapshot {
        var s = Snapshot()
        s.grades = grades
        s.notes = notes
        s.notices = notices
        return s
    }

    var seeded: NotificationLedger {
        var ledger = NotificationLedger()
        ledger.isSeeded = true
        return ledger
    }

    // MARK: Novità

    @Test func emptyLedgerSeedsWithoutAlerts() {
        let news = NotificationPlanner.news(snapshot: snapshot(grades: [grade(1), grade(2)], notes: [note(3)], notices: [notice(4)]),
                                            ledger: NotificationLedger(), prefs: NotificationPrefs())
        #expect(news.alerts.isEmpty)
        #expect(news.ledger.isSeeded)
        #expect(news.ledger.seenGrades == [1, 2])
        #expect(news.ledger.seenNotes == ["NTCL-3"])
        #expect(news.ledger.seenNotices == [4])
    }

    @Test func newGradeGivesOneAlertWithValue() {
        var ledger = seeded
        ledger.seenGrades = [1]
        let news = NotificationPlanner.news(snapshot: snapshot(grades: [grade(1), grade(2)]), ledger: ledger,
                                            prefs: NotificationPrefs())
        #expect(news.alerts == [LocalAlert(id: "grade-2", kind: .grade, title: "Nuovo voto in Matematica: 7½")])
        #expect(news.ledger.seenGrades == [1, 2])
        // Una seconda volta non si ripete.
        #expect(NotificationPlanner.news(snapshot: snapshot(grades: [grade(1), grade(2)]), ledger: news.ledger,
                                         prefs: NotificationPrefs()).alerts.isEmpty)
    }

    @Test func gradeValueFromDecimalWhenDisplayIsMissing() {
        #expect(NotificationPlanner.value(of: grade(1, value: 6.5, display: nil)) == "6½")
        #expect(NotificationPlanner.value(of: grade(1, value: 8, display: nil)) == "8")
    }

    @Test func fiveGradesGiveSummary() {
        let grades = [grade(1), grade(2, "LINGUA INGLESE"), grade(3), grade(4), grade(5)]
        let news = NotificationPlanner.news(snapshot: snapshot(grades: grades), ledger: seeded, prefs: NotificationPrefs())
        #expect(news.alerts.count == 1)
        #expect(news.alerts[0].title == "5 nuovi voti")
        #expect(news.alerts[0].kind == .grade)
    }

    @Test func canceledAndReligionGradesAreSilentButSeen() {
        let grades = [grade(1, canceled: true), grade(2, "RELIGIONE CATTOLICA")]
        let news = NotificationPlanner.news(snapshot: snapshot(grades: grades), ledger: seeded, prefs: NotificationPrefs())
        #expect(news.alerts.isEmpty)
        #expect(news.ledger.seenGrades == [1, 2])
    }

    @Test func religionAbbreviationIsSilent() {
        let grades = [grade(1, "IRC"), grade(2, "RC")]
        #expect(NotificationPlanner.gradeAlerts(grades).isEmpty)
    }

    @Test func disabledTypeIsMarkedSeenWithoutAlert() {
        let prefs = NotificationPrefs(grades: false, notes: true, notices: false, tests: true)
        let news = NotificationPlanner.news(snapshot: snapshot(grades: [grade(1)], notes: [note(2)], notices: [notice(3)]),
                                            ledger: seeded, prefs: prefs)
        #expect(news.alerts.map(\.kind) == [.note])
        #expect(news.ledger.seenGrades == [1])
        #expect(news.ledger.seenNotices == [3])
        // Riaccendendo il tipo, i voti già visti non arrivano più.
        #expect(NotificationPlanner.news(snapshot: snapshot(grades: [grade(1)]), ledger: news.ledger,
                                         prefs: NotificationPrefs()).alerts.isEmpty)
    }

    @Test func noteAlertHasTeacherButNoText() {
        let news = NotificationPlanner.news(snapshot: snapshot(notes: [note(7)]), ledger: seeded, prefs: NotificationPrefs())
        #expect(news.alerts == [LocalAlert(id: "note-NTCL-7", kind: .note, title: "Nuova nota disciplinare", body: "Doca Alfa")])
    }

    @Test func hiddenDetailsLeaveOutGradeValueAndNoteKind() {
        let prefs = NotificationPrefs(hideDetails: true)
        let news = NotificationPlanner.news(snapshot: snapshot(grades: [grade(1)], notes: [note(7)]), ledger: seeded, prefs: prefs)
        #expect(news.alerts == [
            LocalAlert(id: "grade-1", kind: .grade, title: "Nuovo voto in Matematica"),
            LocalAlert(id: "note-NTCL-7", kind: .note, title: "Nuova nota")
        ])
    }

    @Test func sameNoteIdInAnotherCategoryIsNew() {
        var ledger = seeded
        ledger.seenNotes = ["NTTE-7"]
        let news = NotificationPlanner.news(snapshot: snapshot(notes: [note(7, category: "NTCL")]), ledger: ledger,
                                            prefs: NotificationPrefs())
        #expect(news.alerts.count == 1)
    }

    @Test func onlyUnreadNoticesAlert() {
        let news = NotificationPlanner.news(snapshot: snapshot(notices: [notice(1, read: true), notice(2)]), ledger: seeded,
                                            prefs: NotificationPrefs())
        #expect(news.alerts == [LocalAlert(id: "notice-2", kind: .notice, title: "Nuova circolare", body: "Uscita didattica")])
        #expect(news.ledger.seenNotices == [1, 2])
    }

    // MARK: Verifiche

    @Test func mondayTestRemindsOnSunday18() {
        // Sabato 28 novembre 2026, 10:00; verifica lunedì 30.
        let reminders = NotificationPlanner.testReminders(
            agenda: [test(1, "2026-11-30T08:00:00+01:00", subject: "MATEMATICA"), test(2, "2026-11-30T10:00:00+01:00")],
            prefs: NotificationPrefs(), now: date(2026, 11, 28, 10)) { $0.evtId == 2 ? "Inglese" : nil }
        #expect(reminders == [TestReminder(id: "test-2026-11-30", day: date(2026, 11, 30), fireDate: date(2026, 11, 29, 18),
                                           title: "Domani: verifiche di Matematica, Inglese")])
        #expect(NotificationPlanner.testDay(fromIdentifier: "test-2026-11-30") == date(2026, 11, 30))
    }

    @Test func pastReminderTimesAreDropped() {
        // Domenica 29 alle 19: il promemoria di lunedì (domenica alle 18) è passato, quello di martedì no.
        let reminders = NotificationPlanner.testReminders(
            agenda: [test(1, "2026-11-30T08:00:00+01:00"), test(2, "2026-12-01T08:00:00+01:00", subject: "STORIA")],
            prefs: NotificationPrefs(), now: date(2026, 11, 29, 19))
        #expect(reminders.map(\.id) == ["test-2026-12-01"])
        #expect(reminders.first?.title == "Domani: verifica di Storia")
    }

    @Test func testsBeyondSevenDaysAreIgnored() {
        let reminders = NotificationPlanner.testReminders(agenda: [test(1, "2026-12-10T08:00:00+01:00")],
                                                          prefs: NotificationPrefs(), now: date(2026, 11, 28, 10))
        #expect(reminders.isEmpty)
    }

    @Test func removedTestDisappears() {
        let now = date(2026, 11, 28, 10)
        let before = NotificationPlanner.testReminders(
            agenda: [test(1, "2026-11-30T08:00:00+01:00"), test(2, "2026-12-02T08:00:00+01:00")],
            prefs: NotificationPrefs(), now: now)
        let after = NotificationPlanner.testReminders(agenda: [test(2, "2026-12-02T08:00:00+01:00")],
                                                      prefs: NotificationPrefs(), now: now)
        #expect(before.map(\.id) == ["test-2026-11-30", "test-2026-12-02"])
        #expect(after.map(\.id) == ["test-2026-12-02"])
    }

    @Test func remindersOffGiveNothing() {
        let reminders = NotificationPlanner.testReminders(agenda: [test(1, "2026-11-30T08:00:00+01:00")],
                                                          prefs: NotificationPrefs(tests: false), now: date(2026, 11, 28, 10))
        #expect(reminders.isEmpty)
    }
}
