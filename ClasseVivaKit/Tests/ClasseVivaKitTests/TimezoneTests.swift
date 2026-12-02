import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Fuso italiano")
struct TimezoneTests {
    /// 23:30 UTC del 1° dicembre sono le 00:30 del 2 a Roma, ma ancora il 1° a Los Angeles: un telefono con un altro
    /// fuso deve vedere comunque il giorno italiano.
    @Test func italianDayIgnoresDeviceTimezone() throws {
        let instant = try #require(ISO8601DateFormatter().date(from: "2026-12-01T23:30:00Z"))
        #expect(CVDate.compact(instant) == "20261202")
        #expect(CVDate.calendar.component(.weekday, from: instant) == 4) // mercoledì
        #expect(CVDate.calendar.startOfDay(for: instant) == CVDate.day("2026-12-02"))
    }
}
