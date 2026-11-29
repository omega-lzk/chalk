import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Ore di assenza ufficiali: riepilogo")
struct OfficialAbsenceSummaryTests {
    let cal = CVDate.calendar

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func summary(_ hours: Double, readAt: Date, annual: Int = 1056, max: Int = 264) -> OfficialAbsenceSummary {
        OfficialAbsenceSummary(OfficialAbsenceHours(hours: hours, readAt: readAt), annualHours: annual, maxAbsentHours: max)
    }

    @Test func ratioUsesUsersAnnualHours() {
        #expect(summary(264, readAt: date(2026, 11, 29)).ratio == 0.25)
        #expect(summary(256, readAt: date(2026, 11, 29), annual: 1024, max: 256).ratio == 0.25)
    }

    @Test func limitReachedAtOrAboveMax() {
        #expect(summary(263.5, readAt: date(2026, 11, 29)).isLimitReached == false)
        #expect(summary(264, readAt: date(2026, 11, 29)).isLimitReached)
        #expect(summary(300, readAt: date(2026, 11, 29)).isLimitReached)
    }

    @Test func zeroIsAValidValueNotMissing() {
        let zero = summary(0, readAt: date(2026, 11, 29))
        #expect(zero.ratio == 0)
        #expect(zero.isLimitReached == false)
    }

    @Test func staleWhenNotReadToday() {
        let read = summary(10, readAt: date(2026, 11, 27, 18))
        #expect(read.isFromToday(now: date(2026, 11, 29, 9), calendar: cal) == false)
        #expect(read.isFromToday(now: date(2026, 11, 27, 23), calendar: cal))
    }
}

@Suite("Codice genitore")
struct ParentCodeTests {
    @Test func parentCodesStartWithG() {
        #expect(ParentCode.isParent("G1234567X"))
        #expect(ParentCode.isParent("g1234567x"))
        #expect(ParentCode.isParent(" G1234567X"))
    }

    @Test func studentCodesAreNotParents() {
        #expect(ParentCode.isParent("S1234567X") == false)
        #expect(ParentCode.isParent("") == false)
    }
}
