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
}
