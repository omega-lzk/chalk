import Foundation
import Testing
@testable import ClasseVivaKit

// Dati inventati. Date: lunedì 6/10/2025, martedì 7/10, mercoledì 8/10, venerdì 10/10.

private func slot(_ weekday: Int, _ hour: Int, _ span: Int, _ code: String) -> TimetableSlot {
    TimetableSlot(weekday: weekday, hour: hour, span: span, code: code, teachers: [], room: nil,
                  start: 480 + (hour - 1) * 50, end: 480 + (hour - 1 + span) * 50)
}

/// Orario settimanale "vero" con `hoursPerDay` ore dal lunedì; religione all'ultima ora del martedì.
private func fullTimetable(_ hoursPerDay: [Int], className: String = "4C", title: String = "Orario dal 15 settembre",
                           religion: Bool = true) -> Timetable {
    var slots: [TimetableSlot] = []
    for (index, hours) in hoursPerDay.enumerated() {
        let weekday = index + 2
        for hour in 1...hours {
            slots.append(slot(weekday, hour, 1, religion && weekday == 3 && hour == hours ? "REL" : "MAT"))
        }
    }
    return Timetable(className: className, title: title, slots: slots)
}

/// Lunedì: ITA 1-2, MAT 3, REL 4, INF 5-6 (6 ore). Martedì: STO 1, ING 2, SIS 3-4, TEL 5 e, sempre
/// alla 5ª, L.INF per metà classe (5 ore, ma 6 celle). In tutto 11 ore distinte, 12 sommando le celle.
private let week = Timetable(className: "4C", title: "Orario", slots: [
    slot(2, 1, 2, "ITA"), slot(2, 3, 1, "MAT"), slot(2, 4, 1, "REL"), slot(2, 5, 2, "INF"),
    slot(3, 1, 1, "STO"), slot(3, 2, 1, "ING"), slot(3, 3, 2, "SISTRETI"), slot(3, 5, 1, "TEL"), slot(3, 5, 1, "L.INF")
])

private func lesson(_ id: Int, _ date: String, _ hour: Int, _ subject: String = "MATEMATICA", duration: Int = 1,
                    classDesc: String? = nil) -> Lesson {
    Lesson(evtId: id, evtDate: date, classDesc: classDesc, evtCode: "LSF0", evtHPos: hour, evtDuration: duration,
           authorName: nil, subjectId: nil, subjectDesc: subject, lessonType: nil, lessonArg: nil)
}

private func event(_ id: Int, _ code: String, _ date: String, hPos: Int? = nil, value: Int? = nil) -> Absence {
    Absence(evtId: id, evtCode: code, evtDate: date, evtHPos: hPos, evtValue: value, isJustified: true,
            justifReasonDesc: nil, webJustifStatus: nil)
}

/// Lunedì 6/10 firmato per intero: 1-2 ITA, 3 MAT, 4 RELIGIONE, 5-6 INF.
private let fullMonday = [
    lesson(1, "2025-10-06", 1, "LINGUA E LETTERATURA ITALIANA", duration: 2), lesson(2, "2025-10-06", 3),
    lesson(3, "2025-10-06", 4, "RELIGIONE CATTOLICA"), lesson(4, "2025-10-06", 5, "INFORMATICA", duration: 2)
]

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
        // Prima: somma delle celle = 12. Ora la 5ª del martedì (due celle) conta una volta.
        #expect(week.weeklyHours == 11)
        #expect(week.religionWeeklyHours == 1)
        #expect(week.occupiedHours(excludingReligion: true).count == 10)
    }
}

@Suite("Monte ore")
struct AnnualHoursTests {
    @Test func fromTimetable() {
        let tt = fullTimetable([7, 7, 6, 6, 6]) // 32 ore, 1 di religione
        let hours = AnnualHours.resolve(timetable: tt, classDesc: "4C INFORMATICA", lastValid: nil, manual: nil)
        #expect(hours.source == .timetable)
        #expect(hours.total(leavingReligion: false) == 1056) // 32 × 33
        #expect(hours.maxAbsentHours(leavingReligion: false) == 264)
        #expect(hours.total(leavingReligion: true) == 1024) // 1056 − 1 × 32
        #expect(hours.maxAbsentHours(leavingReligion: true) == 256)
        #expect(hours.record == AnnualHours.Record(className: "4C", weeklyHours: 32, religionWeeklyHours: 1))
        #expect(!hours.isGuess)
    }

    @Test func secondYear() {
        let tt = fullTimetable([7, 7, 7, 6, 6], className: "2B") // 33 ore
        let hours = AnnualHours.resolve(timetable: tt, classDesc: "2B ELETTRONICA", lastValid: nil, manual: nil)
        #expect(hours.total(leavingReligion: false) == 1089)
        #expect(hours.maxAbsentHours(leavingReligion: false) == 272) // 272,25 troncato
        #expect(hours.total(leavingReligion: true) == 1057)
        #expect(hours.maxAbsentHours(leavingReligion: true) == 264)
    }

    @Test func duplicateCellsDoNotRaiseTotal() {
        var tt = fullTimetable([7, 7, 6, 6, 6])
        tt = Timetable(className: tt.className, title: tt.title, slots: tt.slots + [slot(4, 1, 2, "L.INF")])
        #expect(AnnualHours.resolve(timetable: tt, classDesc: "4C", lastValid: nil, manual: nil).total(leavingReligion: false) == 1056)
    }

    @Test func fallbackWithoutTimetable() {
        let fourth = AnnualHours.resolve(timetable: nil, classDesc: "4C INFORMATICA", lastValid: nil, manual: nil)
        #expect(fourth.source == .fallback && fourth.isGuess)
        #expect(fourth.total(leavingReligion: false) == 1056)
        #expect(fourth.total(leavingReligion: true) == 1024)
        let second = AnnualHours.resolve(timetable: nil, classDesc: "2A", lastValid: nil, manual: nil)
        #expect(second.total(leavingReligion: false) == 1089)
        #expect(second.maxAbsentHours(leavingReligion: false) == 272)
    }

    @Test func classChanged() {
        let tt = fullTimetable([6, 6, 6, 6, 6]) // 30 ore della 4C
        let other = AnnualHours.resolve(timetable: tt, classDesc: "5C INFORMATICA", lastValid: nil, manual: nil)
        #expect(other.source == .fallback)
        #expect(other.total(leavingReligion: false) == 1056)
        // Ultimo valore valido della stessa classe.
        let saved = AnnualHours.Record(className: "5C", weeklyHours: 31, religionWeeklyHours: 1)
        let fromSaved = AnnualHours.resolve(timetable: tt, classDesc: "5C INFORMATICA", lastValid: saved, manual: nil)
        #expect(fromSaved.source == .timetable)
        #expect(fromSaved.total(leavingReligion: false) == 1023)
        #expect(fromSaved.record == nil)
        // Quello di un'altra classe no.
        let wrong = AnnualHours.Record(className: "4C", weeklyHours: 30, religionWeeklyHours: 1)
        #expect(AnnualHours.resolve(timetable: nil, classDesc: "5C", lastValid: wrong, manual: nil).source == .fallback)
    }

    @Test func implausibleOrProvisionalTimetable() {
        let tiny = fullTimetable([3, 3, 3, 3]) // 12 ore: lettura sbagliata del PDF
        #expect(AnnualHours.resolve(timetable: tiny, classDesc: "4C", lastValid: nil, manual: nil).total(leavingReligion: false) == 1056)
        let saved = AnnualHours.Record(className: "4C", weeklyHours: 32, religionWeeklyHours: 1)
        #expect(AnnualHours.resolve(timetable: tiny, classDesc: "4C", lastValid: saved, manual: nil).source == .timetable)

        let provisional = fullTimetable([5, 5, 5, 5, 4], title: "Orario provvisorio dal 15 settembre") // 24 ore
        let fromProvisional = AnnualHours.resolve(timetable: provisional, classDesc: "4C", lastValid: nil, manual: nil)
        #expect(fromProvisional.source == .fallback)
        #expect(fromProvisional.total(leavingReligion: false) == 1056)
        let fullProvisional = fullTimetable([7, 7, 6, 6, 6], title: "Orario PROVVISORIO")
        #expect(AnnualHours.resolve(timetable: fullProvisional, classDesc: "4C", lastValid: nil, manual: nil).source == .timetable)
        // Un orario definitivo da 24 ore resta valido (20…40): 24 × 33 = 792, massimo 198.
        let short = fullTimetable([5, 5, 5, 5, 4])
        #expect(AnnualHours.resolve(timetable: short, classDesc: "4C", lastValid: nil, manual: nil).maxAbsentHours(leavingReligion: false) == 198)
    }

    @Test func religionNeverSubtractsLessThanOneHour() {
        // Orario senza religione letta: chi esce perde comunque almeno 1 ora a settimana dal monte ore.
        let tt = fullTimetable([7, 7, 6, 6, 6], religion: false)
        #expect(tt.religionWeeklyHours == 0)
        let hours = AnnualHours.resolve(timetable: tt, classDesc: "4C", lastValid: nil, manual: nil)
        #expect(hours.total(leavingReligion: true) == 1024)
    }

    @Test func manual() {
        let hours = AnnualHours.resolve(timetable: nil, classDesc: "4C", lastValid: nil, manual: 990)
        #expect(hours.source == .manual)
        #expect(hours.total(leavingReligion: false) == 990)
        #expect(hours.total(leavingReligion: true) == 990)
        #expect(hours.maxAbsentHours(leavingReligion: false) == 247) // 247,5 troncato
        #expect(AnnualHours.resolve(timetable: nil, classDesc: "4C", lastValid: nil, manual: 5).source == .fallback)
    }

    @Test func demoKeepsInstituteNumbers() throws {
        let snapshot = DemoData.snapshot(now: try #require(CVDate.dateTime("2026-11-20T10:00:00+01:00")))
        let hours = AnnualHours.resolve(timetable: snapshot.timetable, classDesc: snapshot.classDesc, lastValid: nil, manual: nil)
        #expect(hours.source == .timetable)
        #expect(hours.total(leavingReligion: false) == 1056)
        #expect(hours.maxAbsentHours(leavingReligion: false) == 264)
        #expect(hours.total(leavingReligion: true) == 1024)
        #expect(hours.maxAbsentHours(leavingReligion: true) == 256)
    }
}

/// Regola di prudenza: nel dubbio più ore di assenza, mai meno. Commenti: "prima" = conteggio precedente.
@Suite("Ore di assenza (prudenza)")
struct AbsenceCountingTests {
    @Test func fullDayWithIncompleteSignatures() {
        // Lunedì firmate solo le prime 3 ore su 6. Prima: 3. Ora: max(3, 6) = 6, stimato.
        let lessons = [lesson(1, "2025-10-06", 1, duration: 2), lesson(2, "2025-10-06", 3)]
        let absences = [event(1, "ABA0", "2025-10-06")]
        let stats = AbsenceStats(absences: absences, lessons: lessons, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(stats.isEstimated)
        // Chi esce durante religione: 5 ore (la 4ª è religione).
        let leaving = AbsenceStats(absences: absences, lessons: lessons, timetable: week, excludingReligion: true)
        #expect(leaving.hoursByAbsence[1] == 5)
    }

    @Test func fullDayWithCompleteSignatures() {
        let absences = [event(1, "ABA0", "2025-10-06")]
        let stats = AbsenceStats(absences: absences, lessons: fullMonday, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(!stats.isEstimated)
        let leaving = AbsenceStats(absences: absences, lessons: fullMonday, timetable: week, excludingReligion: true)
        #expect(leaving.hoursByAbsence[1] == 5)
        #expect(leaving.heldHours == 5)
        #expect(!leaving.isEstimated)
    }

    @Test func religionNeverRemovesRealHours() {
        // L'ora di religione del lunedì è stata una supplenza: per chi esce è un'ora persa davvero.
        var lessons = fullMonday.filter { $0.evtHPos != 4 }
        lessons.append(lesson(9, "2025-10-06", 4, "SUPPLENZA"))
        let absences = [event(1, "ABA0", "2025-10-06")]
        #expect(AbsenceStats(absences: absences, lessons: lessons, timetable: week, excludingReligion: true).hoursByAbsence[1] == 6)
        // Religione e un'altra materia firmate nella stessa ora: resta un'ora di lezione.
        let both = fullMonday + [lesson(10, "2025-10-06", 4, "MATEMATICA")]
        #expect(AbsenceStats(absences: absences, lessons: both, timetable: week, excludingReligion: true).hoursByAbsence[1] == 6)
    }

    @Test func dayWithoutSignaturesOrTimetable() {
        // Prima: 0 ore in silenzio. Ora: 7 (ripiego), stimato.
        let absences = [event(1, "ABA0", "2025-10-08")]
        let none = AbsenceStats(absences: absences, lessons: [], timetable: nil)
        #expect(none.hoursByAbsence[1] == 7)
        #expect(none.isEstimated)
        // Con l'orario ma in un giorno che l'orario non ha (mercoledì): media per eccesso, 11 ore / 2 giorni → 6.
        let withTimetable = AbsenceStats(absences: absences, lessons: [], timetable: week)
        #expect(withTimetable.hoursByAbsence[1] == 6)
        // Chi esce durante religione: 10 / 2 → 5.
        #expect(AbsenceStats(absences: absences, lessons: [], timetable: week, excludingReligion: true).hoursByAbsence[1] == 5)
    }

    @Test func withoutTimetableUsesSameWeekdaySignatures() {
        // Senza orario: venerdì 3/10 firmato per 6 ore, venerdì 10/10 assente con solo 2 ore firmate.
        // Prima: 2. Ora: 6 (le ore di un venerdì), stimato.
        let lessons = (1...6).map { lesson($0, "2025-10-03", $0) } + [lesson(7, "2025-10-10", 1), lesson(8, "2025-10-10", 2)]
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-10")], lessons: lessons, timetable: nil)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(stats.isEstimated)
    }

    @Test func signedAndPlannedHoursAreUnited() {
        // Lunedì previste 1, 2, 3, 5, 6, 7 (buco alla 4ª); firmate 1, 2, 3, 4. Prima: max(4, 6) = 6.
        // Ora l'unione 1…7 = 7 ore, stimato (le firme non coprono l'orario).
        let gap = Timetable(className: "4C", title: "Orario", slots: [1, 2, 3, 5, 6, 7].map { slot(2, $0, 1, "MAT") })
        let signed = (1...4).map { lesson($0, "2025-10-06", $0) }
        let full = AbsenceStats(absences: [event(1, "ABA0", "2025-10-06")], lessons: signed, timetable: gap)
        #expect(full.hoursByAbsence[1] == 7)
        #expect(full.isEstimated)

        // Uscita dalla 4ª con evtValue 1: ore dalla 4ª in poi = {4} ∪ {5, 6, 7} = 4. Prima: max(1, 3) = 3.
        let exit = AbsenceStats(absences: [event(2, "ABU0", "2025-10-06", hPos: 4, value: 1)], lessons: signed, timetable: gap)
        #expect(exit.hoursByAbsence[2] == 4)
        // Entrata alla 5ª con evtValue 1: ore prima della 5ª = {1, 2, 3, 4} = 4. Prima: max(4, 3) = 4 (uguale).
        let delay = AbsenceStats(absences: [event(3, "ABR0", "2025-10-06", hPos: 5, value: 1)], lessons: signed, timetable: gap)
        #expect(delay.hoursByAbsence[3] == 4)

        // Chi esce durante religione, con religione all'ultima ora: previste 1, 2, 3, 5, 7 ∪ firmate 1…4
        // = {1, 2, 3, 4, 5, 7} = 6 ore.
        let withReligion = Timetable(className: "4C", title: "Orario", slots: [
            slot(2, 1, 1, "MAT"), slot(2, 2, 1, "MAT"), slot(2, 3, 1, "MAT"), slot(2, 5, 1, "MAT"),
            slot(2, 6, 1, "REL"), slot(2, 7, 1, "MAT")
        ])
        let leaving = AbsenceStats(absences: [event(1, "ABA0", "2025-10-06")], lessons: signed, timetable: withReligion,
                                   excludingReligion: true)
        #expect(leaving.hoursByAbsence[1] == 6)
    }

    @Test func fullDayWithFewSignaturesAndShortTimetable() {
        // L'orario ha il venerdì con sole 1ª e 2ª; venerdì 3/10 firmato per 6 ore; venerdì 10/10 assente
        // con solo 2 ore firmate. Prima: 2, certo. Ora: 6 (le ore di un venerdì), stimato.
        let timetable = Timetable(className: "4C", title: "Orario", slots: [slot(6, 1, 1, "MAT"), slot(6, 2, 1, "MAT")])
        let lessons = (1...6).map { lesson($0, "2025-10-03", $0) } + [lesson(7, "2025-10-10", 1), lesson(8, "2025-10-10", 2)]
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-10")], lessons: lessons, timetable: timetable)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(stats.estimatedAbsences == [1])
    }

    @Test func fullDayNotInTimetableWithFewSignatures() {
        // Mercoledì 8/10 non è nell'orario e ha 2 ore firmate: non si sa quante sono. Media per eccesso
        // (11 ore / 2 giorni → 6), stimato. Prima: 2, certo.
        let lessons = [lesson(1, "2025-10-08", 1), lesson(2, "2025-10-08", 2)]
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-08")], lessons: lessons, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(stats.isEstimated)
    }

    @Test func dayWithoutTimetableOrSignaturesNeverBelowAverage() {
        // Mercoledì 8/10 fuori orario e senza firme; mercoledì 1/10 firmato solo {1, 2}. Le firme di un altro
        // giorno non bastano: media per eccesso (11 ore / 2 giorni → 6), stimato. Senza la regola: 2.
        let lessons = [lesson(1, "2025-10-01", 1), lesson(2, "2025-10-01", 2)]
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-08")], lessons: lessons, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(stats.isEstimated)
    }

    @Test func exitLeavingReligionPlanFromOtherDaysOnly() {
        // Senza orario. Lunedì 6/10: 1-4 e 6 firmate, la 5ª è religione; lunedì 13/10 firmato 1-6.
        // Chi esce durante religione, uscita alla 5ª con evtValue 3: il piano viene solo da un altro giorno,
        // quindi non si toglie la religione da evtValue: 3. Prima: 3 − 1 = 2 (sottostima).
        let day = (1...6).map { lesson($0, "2025-10-06", $0, $0 == 5 ? "RELIGIONE CATTOLICA" : "MATEMATICA") }
        let other = (1...6).map { lesson(10 + $0, "2025-10-13", $0) }
        let stats = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 5, value: 3)], lessons: day + other,
                                 timetable: nil, excludingReligion: true)
        #expect(stats.hoursByAbsence[1] == 3)
    }

    /// Un caso "golden": `golden` è il numero che dava il conteggio di 09d7403 (valore fisso, calcolato
    /// una volta con `LegacyAbsenceCount`, copia fedele di quel codice). `AbsenceStats` deve dare almeno quello.
    private struct Golden {
        let name: String
        let absences: [Absence]
        let lessons: [Lesson]
        let timetable: Timetable?
        var leaving = false
        let golden: [Int: Int]   // evtId → ore del vecchio conteggio
    }

    private static let gapTimetable = Timetable(className: "4C", title: "Orario", slots: [1, 2, 3, 5, 6, 7].map { slot(2, $0, 1, "MAT") })
    private static let shortFriday = Timetable(className: "4C", title: "Orario", slots: [slot(6, 1, 1, "MAT"), slot(6, 2, 1, "MAT")])
    private static let mondaySigned1to4 = (1...4).map { lesson($0, "2025-10-06", $0) }
    private static let fridays = (1...6).map { lesson(100 + $0, "2025-10-03", $0) } + [lesson(7, "2025-10-10", 1), lesson(8, "2025-10-10", 2)]

    private static var goldens: [Golden] { [
        Golden(name: "Bug 1: previste {1,2,3,5,6,7}, firmate {1..4}, assenza", absences: [event(1, "ABA0", "2025-10-06")],
               lessons: mondaySigned1to4, timetable: gapTimetable, golden: [1: 6]),
        Golden(name: "Bug 1: uscita dalla 4ª con evtValue 1", absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 1)],
               lessons: mondaySigned1to4, timetable: gapTimetable, golden: [1: 3]),
        Golden(name: "Bug 2: venerdì corto nell'orario, 2 ore firmate", absences: [event(1, "ABA0", "2025-10-10")],
               lessons: fridays, timetable: shortFriday, golden: [1: 2]),
        Golden(name: "Bug 2 senza orario: venerdì con 2 firme", absences: [event(1, "ABA0", "2025-10-10")],
               lessons: fridays, timetable: nil, golden: [1: 6]),
        Golden(name: "mercoledì fuori orario, altro mercoledì {1,2}", absences: [event(1, "ABA0", "2025-10-08")],
               lessons: [lesson(1, "2025-10-01", 1), lesson(2, "2025-10-01", 2)], timetable: week, golden: [1: 6]),
        Golden(name: "senza orario né firme", absences: [event(1, "ABA0", "2025-10-08")], lessons: [], timetable: nil, golden: [1: 7]),
        Golden(name: "lezioni con evtHPos nil e evtDuration nil", absences: [event(1, "ABA0", "2025-10-06")],
               lessons: [Lesson(evtId: 1, evtDate: "2025-10-06", classDesc: nil, evtCode: "LSF0", evtHPos: nil, evtDuration: nil,
                                authorName: nil, subjectId: nil, subjectDesc: "MATEMATICA", lessonType: nil, lessonArg: nil),
                         Lesson(evtId: 2, evtDate: "2025-10-06", classDesc: nil, evtCode: "LSF0", evtHPos: 2, evtDuration: nil,
                                authorName: nil, subjectId: nil, subjectDesc: "MATEMATICA", lessonType: nil, lessonArg: nil)],
               timetable: week, golden: [1: 6]),
        Golden(name: "data dell'assenza non valida", absences: [event(1, "ABA0", "non-una-data"), event(2, "ABU0", "non-una-data", hPos: 3)],
               lessons: fullMonday, timetable: week, golden: [1: 6, 2: 4]),
        Golden(name: "ABA0 e ABU0 nello stesso giorno", absences: [event(1, "ABA0", "2025-10-06"), event(2, "ABU0", "2025-10-06", hPos: 5)],
               lessons: fullMonday, timetable: week, golden: [1: 6, 2: 2]),
        Golden(name: "evtId duplicati", absences: [event(1, "ABA0", "2025-10-06"), event(1, "ABA0", "2025-10-07")],
               lessons: fullMonday, timetable: week, golden: [1: 5]),
        Golden(name: "orario senza giorni", absences: [event(1, "ABA0", "2025-10-06"), event(2, "ABR0", "2025-10-06", hPos: 3)],
               lessons: fullMonday, timetable: Timetable(className: "4C", title: "Orario", slots: []), golden: [1: 6, 2: 3]),
        Golden(name: "uscita con evtValue e religione nelle ore perse, chi esce", absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 3)],
               lessons: fullMonday, timetable: week, leaving: true, golden: [1: 2]),
        Golden(name: "uscita con evtValue e religione, senza orario", absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 3)],
               lessons: fullMonday, timetable: nil, leaving: true, golden: [1: 2]),
        Golden(name: "vince il vecchio: senza orario, entrata alla 4ª senza evtValue, giorno che inizia alla 3ª",
               absences: [event(1, "ABR0", "2025-10-06", hPos: 4)],
               lessons: (3...8).map { lesson($0, "2025-10-06", $0) }, timetable: nil, golden: [1: 4]),
        Golden(name: "entrata con evtValue troppo basso", absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 1)],
               lessons: fullMonday, timetable: week, golden: [1: 2]),
        Golden(name: "ritardo breve", absences: [event(1, "ABR1", "2025-10-06", hPos: 1)], lessons: fullMonday, timetable: week, golden: [1: 0]),
        Golden(name: "assenza intera chi esce, firme incomplete", absences: [event(1, "ABA0", "2025-10-06")],
               lessons: [lesson(1, "2025-10-06", 1, duration: 2), lesson(2, "2025-10-06", 3)], timetable: week, leaving: true, golden: [1: 5]),
        Golden(name: "né evtHPos né evtValue", absences: [event(1, "ABR0", "2025-10-06"), event(2, "ABU0", "2025-10-06")],
               lessons: fullMonday, timetable: week, golden: [1: 5, 2: 5]),
        Golden(name: "orario con lunedì, assenza il mercoledì firmato 3 ore", absences: [event(1, "ABA0", "2025-10-08")],
               lessons: (1...3).map { lesson($0, "2025-10-08", $0) }, timetable: week, golden: [1: 3]),
        Golden(name: "lezione di 5 ore in un altro giorno", absences: [event(1, "ABA0", "2025-10-06")],
               lessons: [lesson(1, "2025-10-06", 1), lesson(2, "2025-10-13", 1, duration: 5)], timetable: nil, golden: [1: 5]),
        Golden(name: "posizioni fuori scala in un altro giorno", absences: [event(1, "ABA0", "2025-10-06")],
               lessons: [lesson(1, "2025-10-06", 1), lesson(2, "2025-10-13", 14)], timetable: nil, golden: [1: 1]),
    ] }

    @Test func neverCountsLessThanLegacyGolden() {
        for g in Self.goldens {
            let legacy = LegacyAbsenceCount.hours(absences: g.absences, lessons: g.lessons, timetable: g.timetable, excludingReligion: g.leaving)
            #expect(legacy.hours == g.golden, "\(g.name): il vecchio conteggio è cambiato (\(legacy.hours) invece di \(g.golden))")
            let stats = AbsenceStats(absences: g.absences, lessons: g.lessons, timetable: g.timetable, excludingReligion: g.leaving)
            for (id, old) in g.golden {
                #expect((stats.hoursByAbsence[id] ?? -1) >= old, "\(g.name), evento \(id): \(stats.hoursByAbsence[id] ?? -1) < \(old)")
            }
        }
    }

    @Test func delayWithValue() {
        // Entrata alla 3ª con evtValue 2: coincide con l'orario (1ª e 2ª), non stimato.
        let ok = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 2)], lessons: fullMonday, timetable: week)
        #expect(ok.hoursByAbsence[1] == 2)
        #expect(!ok.isEstimated)
        // evtValue 1 ma prima della 3ª ci sono 2 ore. Prima: 1. Ora: max(1, 2) = 2, stimato.
        let low = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 1)], lessons: fullMonday, timetable: week)
        #expect(low.hoursByAbsence[1] == 2)
        #expect(low.isEstimated)
        // evtValue più alto delle ore calcolate: vale evtValue.
        let high = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 3)], lessons: fullMonday, timetable: week)
        #expect(high.hoursByAbsence[1] == 3)
        #expect(!high.isEstimated)
    }

    @Test func delayWithoutValue() {
        // Entrata alla 3ª senza evtValue. Prima: 2 (ore prima della 3ª). Ora: 3 (3ª compresa), stimato.
        let stats = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3)], lessons: fullMonday, timetable: week)
        #expect(stats.hoursByAbsence[1] == 3)
        #expect(stats.isEstimated)
    }

    @Test func delayOrExitWithoutPosition() {
        // Né evtHPos né evtValue. Prima: 0 (entrata) e 0 (uscita). Ora: 6 − 1 = 5, stimato.
        let absences = [event(1, "ABR0", "2025-10-06"), event(2, "ABU0", "2025-10-06")]
        let stats = AbsenceStats(absences: absences, lessons: fullMonday, timetable: week)
        #expect(stats.hoursByAbsence[1] == 5)
        #expect(stats.hoursByAbsence[2] == 5)
        #expect(stats.estimatedAbsences == [1, 2])
        // Solo evtValue: si usa quello.
        let valued = AbsenceStats(absences: [event(3, "ABR0", "2025-10-06", value: 2)], lessons: fullMonday, timetable: week)
        #expect(valued.hoursByAbsence[3] == 2)
        #expect(!valued.isEstimated)
    }

    @Test func exit() {
        // Uscita alla 5ª (5ª e 6ª perse) con evtValue 2: 2, non stimato.
        let ok = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 5, value: 2)], lessons: fullMonday, timetable: week)
        #expect(ok.hoursByAbsence[1] == 2)
        #expect(!ok.isEstimated)
        // Senza evtValue: 2 come prima, ma stimato.
        let noValue = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 5)], lessons: fullMonday, timetable: week)
        #expect(noValue.hoursByAbsence[1] == 2)
        #expect(noValue.isEstimated)
        // Uscita alla 4ª con evtValue 2, ma dalla 4ª in poi le ore sono 3. Prima: 2. Ora: 3, stimato.
        let low = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 2)], lessons: fullMonday, timetable: week)
        #expect(low.hoursByAbsence[1] == 3)
    }

    @Test func exitLeavingDuringReligion() {
        // Chi esce durante religione esce alla 4ª (religione): perse 5ª e 6ª.
        // evtValue 3 (religione compresa): prima 3 − 1 = 2, ora max(3 − 1, 2) = 2.
        let withReligion = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 3)], lessons: fullMonday,
                                        timetable: week, excludingReligion: true)
        #expect(withReligion.hoursByAbsence[1] == 2)
        // evtValue 2 (religione già esclusa dal registro): prima 2 − 1 = 1 (sottostima), ora max(1, 2) = 2.
        let withoutReligion = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 2)], lessons: fullMonday,
                                           timetable: week, excludingReligion: true)
        #expect(withoutReligion.hoursByAbsence[1] == 2)
    }

    @Test func shortDelayCountsNothing() {
        // ABR1: 0 ore (da verificare sul regolamento).
        let stats = AbsenceStats(absences: [event(1, "ABR1", "2025-10-06", hPos: 1)], lessons: fullMonday, timetable: week)
        #expect(stats.absentHours == 0)
        #expect(!stats.isEstimated)
    }

    @Test func annualHoursDefaultFollowsClass() {
        // Senza orario e senza monte ore: ripiego dal PTOF, 33 ore per le seconde.
        let second = AbsenceStats(absences: [], lessons: [lesson(1, "2025-10-06", 1, classDesc: "2A INFORMATICA")], timetable: nil)
        #expect(second.annualHours == 1089)
        #expect(second.maxAbsentHours == 272)
        let leaving = AbsenceStats(absences: [], lessons: [], timetable: nil, excludingReligion: true)
        #expect(leaving.annualHours == 1024)
    }
}
