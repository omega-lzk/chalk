import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Giorni di scuola")
struct SchoolDaysTests {
    let cal = CVDate.calendar
    let week = SchoolDays.defaultWeekdays

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    @Test func defaultFocusOnSchoolDayIsTodayEvenAfterSchool() {
        // Venerdì 27 novembre 2026, 17:30
        #expect(SchoolDays.defaultFocus(now: date(2026, 11, 27, 17, 30), weekdays: week, calendar: cal) == .today)
    }

    @Test func defaultFocusOnWeekendIsNextSchoolDay() {
        #expect(SchoolDays.defaultFocus(now: date(2026, 11, 28, 10), weekdays: week, calendar: cal) == .nextSchoolDay)
    }

    @Test func fridayNextSchoolDayIsMonday() {
        #expect(SchoolDays.schoolDay(after: date(2026, 11, 27, 9), weekdays: week, calendar: cal) == date(2026, 11, 30))
    }

    @Test func defaultFocusFollowsDate() {
        #expect(SchoolDays.defaultFocus(now: date(2026, 11, 29, 23, 59), weekdays: week, calendar: cal) == .nextSchoolDay)
        #expect(SchoolDays.defaultFocus(now: date(2026, 11, 30, 0, 1), weekdays: week, calendar: cal) == .today)
    }

    @Test func defaultFocusWithoutTimetableUsesWeekdays() {
        let days = SchoolDays.weekdays(fromTimetable: [])
        #expect(days == [2, 3, 4, 5, 6])
        #expect(SchoolDays.defaultFocus(now: date(2026, 11, 28, 10), weekdays: days, calendar: cal) == .nextSchoolDay)
    }

    @Test func saturdaySchoolWhenTimetableHasIt() {
        let days = SchoolDays.weekdays(fromTimetable: [2, 3, 4, 5, 6, 7])
        #expect(SchoolDays.defaultFocus(now: date(2026, 11, 28, 10), weekdays: days, calendar: cal) == .today)
    }

    @Test func mondayCollectsWeekend() {
        let days = SchoolDays.sourceDays(for: date(2026, 11, 30), shownWeekdays: week, calendar: cal)
        #expect(days == [date(2026, 11, 28), date(2026, 11, 29), date(2026, 11, 30)])
    }

    @Test func midweekDayIsAlone() {
        let days = SchoolDays.sourceDays(for: date(2026, 12, 1), shownWeekdays: week, calendar: cal)
        #expect(days == [date(2026, 12, 1)])
    }

    @Test func hiddenDayHasNoPage() {
        #expect(SchoolDays.sourceDays(for: date(2026, 11, 28), shownWeekdays: week, calendar: cal).isEmpty)
        #expect(SchoolDays.sourceDays(for: date(2026, 11, 29), shownWeekdays: week, calendar: cal).isEmpty)
    }

    @Test func saturdaySchoolKeepsSaturday() {
        let days = [2, 3, 4, 5, 6, 7]
        #expect(SchoolDays.sourceDays(for: date(2026, 11, 28), shownWeekdays: days, calendar: cal) == [date(2026, 11, 28)])
        #expect(SchoolDays.sourceDays(for: date(2026, 11, 30), shownWeekdays: days, calendar: cal)
                == [date(2026, 11, 29), date(2026, 11, 30)])
    }

    @Test func midweekHiddenDayGoesToNextShownDay() {
        let days = [2, 3, 5, 6]
        #expect(SchoolDays.sourceDays(for: date(2026, 12, 3), shownWeekdays: days, calendar: cal)
                == [date(2026, 12, 2), date(2026, 12, 3)])
        #expect(SchoolDays.sourceDays(for: date(2026, 12, 2), shownWeekdays: days, calendar: cal).isEmpty)
    }

    @Test func everyDayAppearsOnExactlyOnePage() {
        // Dal 28 novembre all'11 dicembre 2026: 14 giorni.
        var seen: [Date] = []
        for offset in 0..<14 {
            let day = cal.date(byAdding: .day, value: offset, to: date(2026, 11, 28))!
            seen += SchoolDays.sourceDays(for: day, shownWeekdays: week, calendar: cal)
        }
        let expected = (0..<14).map { cal.date(byAdding: .day, value: $0, to: date(2026, 11, 28))! }
        #expect(seen == expected)
    }

    @Test func labelNamesOriginalWeekday() {
        #expect(SchoolDays.fromLabel(eventDay: date(2026, 11, 28), shownOn: date(2026, 11, 30), calendar: cal) == "da sabato")
        #expect(SchoolDays.fromLabel(eventDay: date(2026, 11, 29), shownOn: date(2026, 11, 30), calendar: cal) == "da domenica")
    }

    @Test func noLabelOnOwnDay() {
        #expect(SchoolDays.fromLabel(eventDay: date(2026, 11, 30, 10), shownOn: date(2026, 11, 30), calendar: cal) == nil)
    }

    @Test func lateSaturdayEventKeepsSaturdayLabel() {
        #expect(SchoolDays.fromLabel(eventDay: date(2026, 11, 28, 23, 30), shownOn: date(2026, 11, 30), calendar: cal) == "da sabato")
        #expect(SchoolDays.fromLabel(eventDay: date(2026, 11, 29, 0, 30), shownOn: date(2026, 11, 30), calendar: cal) == "da domenica")
    }

    @Test func daylightSavingDoesNotBreakWeekend() {
        // Ora legale: 29 marzo e 25 ottobre 2026 sono domeniche.
        #expect(SchoolDays.sourceDays(for: date(2026, 3, 30), shownWeekdays: week, calendar: cal)
                == [date(2026, 3, 28), date(2026, 3, 29), date(2026, 3, 30)])
        #expect(SchoolDays.sourceDays(for: date(2026, 10, 26), shownWeekdays: week, calendar: cal)
                == [date(2026, 10, 24), date(2026, 10, 25), date(2026, 10, 26)])
    }
}
