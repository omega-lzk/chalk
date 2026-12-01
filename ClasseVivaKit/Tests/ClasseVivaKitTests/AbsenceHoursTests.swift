import Foundation
import Testing
@testable import ClasseVivaKit

private func slot(_ weekday: Int, _ hour: Int, _ span: Int, _ code: String) -> TimetableSlot {
    TimetableSlot(weekday: weekday, hour: hour, span: span, code: code, teachers: [], room: nil,
                  start: 480 + (hour - 1) * 50, end: 480 + (hour - 1 + span) * 50)
}

/// Lunedì: ITA 1-2, MAT 3, REL 4, INF 5-6 (6 ore). Martedì: STO 1, ING 2, SIS 3-4, TEL 5 e, sempre
/// alla 5ª, L.INF per metà classe (5 ore, ma 6 celle). In tutto 11 ore distinte, 12 sommando le celle.
private let week = Timetable(className: "4C", title: "Orario", slots: [
    slot(2, 1, 2, "ITA"), slot(2, 3, 1, "MAT"), slot(2, 4, 1, "REL"), slot(2, 5, 2, "INF"),
    slot(3, 1, 1, "STO"), slot(3, 2, 1, "ING"), slot(3, 3, 2, "SISTRETI"), slot(3, 5, 1, "TEL"), slot(3, 5, 1, "L.INF")
])

@Suite("Religione e ore dell'orario")
struct WeeklyHoursTests {
    @Test func religionNames() {
        for name in ["REL", "IRC", "I.R.C.", "RC", "REL/ALT", "Religione", "RELIGIONE CATTOLICA",
                     "Religione cattolica / attività alternativa"] {
            #expect(SubjectNames.isReligion(name), "\(name)")
        }
        for name in ["Matematica", "MAT", "Ricerca", "Relazioni internazionali", "ALT", "Attività alternativa", "Diritto"] {
            #expect(!SubjectNames.isReligion(name), "\(name)")
        }
        #expect(SubjectNames.name(forCode: "IRC") == "Religione")
    }

    @Test func weeklyHoursCountsDistinctDayHourPairs() {
        // La 5ª del martedì ha due celle e conta una volta sola.
        #expect(week.weeklyHours == 11)
        #expect(week.occupiedHours(excludingReligion: true).count == 10)
    }
}

@Suite("Monte ore")
struct AnnualHoursTests {
    @Test func fixedValues() {
        #expect(AnnualHours.total(leavingReligion: false) == 1056)
        #expect(AnnualHours.maxAbsentHours(leavingReligion: false) == 264)
        #expect(AnnualHours.total(leavingReligion: true) == 1024)
        #expect(AnnualHours.maxAbsentHours(leavingReligion: true) == 256)
        #expect(AnnualHours.limitRatio == 0.25)
    }
}
