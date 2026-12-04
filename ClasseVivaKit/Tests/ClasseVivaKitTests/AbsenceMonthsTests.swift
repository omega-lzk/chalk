import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Statistiche delle assenze per mese")
struct AbsenceMonthsTests {
    let cal = CVDate.calendar

    func day(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }

    func absence(_ id: Int, _ code: String, _ date: String) -> Absence {
        let json = #"{"evtId":\#(id),"evtCode":"\#(code)","evtDate":"\#(date)","isJustified":true}"#
        return try! JSONDecoder().decode(Absence.self, from: Data(json.utf8))
    }

    func lesson(_ id: Int, _ date: String) -> Lesson {
        let json = #"{"evtId":\#(id),"evtDate":"\#(date)"}"#
        return try! JSONDecoder().decode(Lesson.self, from: Data(json.utf8))
    }

    @Test func schoolYearRunsFromSeptemberToAugust() {
        let months = AbsenceMonths.months(absences: [], lessons: [], today: day(2026, 12, 3))
        #expect(months.count == 12)
        #expect(cal.component(.month, from: months[0].start) == 9)
        #expect(cal.component(.year, from: months[0].start) == 2026)
        #expect(cal.component(.month, from: months[11].start) == 8)
        #expect(cal.component(.year, from: months[11].start) == 2027)
        // A marzo l'anno scolastico è cominciato a settembre dell'anno prima.
        let spring = AbsenceMonths.months(absences: [], lessons: [], today: day(2027, 3, 10))
        #expect(cal.component(.year, from: spring[0].start) == 2026)
    }

    @Test func pastDaysWithLessonsArePresentAndOthersAreHidden() {
        let months = AbsenceMonths.months(absences: [], lessons: [lesson(1, "2026-11-02"), lesson(2, "2026-11-03")],
                                          today: day(2026, 12, 3))
        let november = months[2]
        #expect(november.days.map(\.state) == [.present, .present])
    }

    @Test func eventsColorTheDayWithAbsenceBeforeExitBeforeDelay() {
        let lessons = [lesson(1, "2026-11-02"), lesson(2, "2026-11-03"), lesson(3, "2026-11-04"), lesson(4, "2026-11-05")]
        let absences = [absence(1, "ABR0", "2026-11-02"), absence(2, "ABU0", "2026-11-03"),
                        absence(3, "ABA0", "2026-11-04"), absence(4, "ABR0", "2026-11-04"), absence(5, "ABR1", "2026-11-05")]
        let november = AbsenceMonths.months(absences: absences, lessons: lessons, today: day(2026, 12, 3))[2]
        #expect(november.days.map(\.state) == [.delay, .exit, .absence, .delay])
        #expect(november.days[2].events.count == 2)
    }

    @Test func anAbsenceOnADayWithoutLessonsStillAppears() {
        let november = AbsenceMonths.months(absences: [absence(1, "ABA0", "2026-11-07")], lessons: [], today: day(2026, 12, 3))[2]
        #expect(november.days.map(\.state) == [.absence])
    }

    @Test func futureDaysAreWeekdaysOnly() {
        // Dicembre 2026, oggi giovedì 3 senza lezioni: da oggi in poi i giorni feriali (21); l'1 e il 2 non hanno dati.
        let december = AbsenceMonths.months(absences: [], lessons: [], today: day(2026, 12, 3))[3]
        #expect(december.days.count == 21)
        #expect(december.days.allSatisfy { $0.state == .future })
        #expect(cal.component(.weekday, from: december.days[0].date) == 5) // giovedì 3
    }

    @Test func monthCountsSummarizeTheEvents() {
        let lessons = [lesson(1, "2026-11-02"), lesson(2, "2026-11-03"), lesson(3, "2026-11-04")]
        let absences = [absence(1, "ABR0", "2026-11-02"), absence(2, "ABA0", "2026-11-03"), absence(3, "ABU0", "2026-11-04")]
        let november = AbsenceMonths.months(absences: absences, lessons: lessons, today: day(2026, 12, 3))[2]
        #expect(november.absences == 1)
        #expect(november.delays == 1)
        #expect(november.exits == 1)
    }
}
