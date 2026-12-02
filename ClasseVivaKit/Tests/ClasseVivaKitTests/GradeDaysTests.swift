import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Voti per giorno")
struct GradeDaysTests {
    func grade(_ id: Int, _ date: String, canceled: Bool = false) -> Grade {
        Grade(evtId: id, evtCode: "GRV0", evtDate: date, subjectId: 1, subjectDesc: "MATEMATICA", decimalValue: 7,
              displayValue: "7", notesForFamily: nil, color: "green", canceled: canceled, periodPos: 1,
              periodDesc: "Primo quadrimestre", componentDesc: "Scritto", weightFactor: 100, noAverage: false)
    }

    @Test func groupsByDayInRegistrationOrder() throws {
        let days = GradeDays.group([grade(3, "2026-12-01"), grade(1, "2026-12-01"), grade(2, "2026-11-30")])
        let tuesday = try #require(CVDate.day("2026-12-01"))
        let monday = try #require(CVDate.day("2026-11-30"))
        #expect(days[tuesday]?.map(\.evtId) == [1, 3])
        #expect(days[monday]?.map(\.evtId) == [2])
        #expect(days.count == 2)
    }

    @Test func canceledGradesAreHidden() throws {
        let days = GradeDays.group([grade(1, "2026-12-01", canceled: true), grade(2, "2026-12-01")])
        #expect(days[try #require(CVDate.day("2026-12-01"))]?.map(\.evtId) == [2])
        #expect(GradeDays.group([grade(3, "2026-12-02", canceled: true)]).isEmpty)
    }

    @Test func invalidDateIsSkipped() {
        #expect(GradeDays.group([grade(1, "non-una-data")]).isEmpty)
        #expect(GradeDays.group([]).isEmpty)
    }
}
