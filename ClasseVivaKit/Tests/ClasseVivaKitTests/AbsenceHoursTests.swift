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
    }

    @Test func sameForEveryClassAndTimetable() {
        // Una seconda, un orario da 33 ore, nessun orario: il monte ore non cambia.
        let second = [lesson(1, "2025-10-06", 1, classDesc: "2A INFORMATICA")]
        let tt33 = fullTimetable([7, 7, 7, 6, 6], className: "2A") // 33 ore
        for timetable in [nil, tt33] as [Timetable?] {
            let attends = AbsenceStats(absences: [], lessons: second, timetable: timetable)
            #expect(attends.annualHours == 1056)
            #expect(attends.maxAbsentHours == 264)
            let leaving = AbsenceStats(absences: [], lessons: second, timetable: timetable, excludingReligion: true)
            #expect(leaving.annualHours == 1024)
            #expect(leaving.maxAbsentHours == 256)
        }
    }

    @Test func demoKeepsInstituteNumbers() throws {
        let snapshot = DemoData.snapshot(now: try #require(CVDate.dateTime("2026-11-20T10:00:00+01:00")))
        let stats = AbsenceStats(absences: snapshot.absences, lessons: snapshot.yearLessons, timetable: snapshot.timetable)
        #expect(stats.annualHours == 1056)
        #expect(stats.maxAbsentHours == 264)
    }
}

/// Conteggio sulle ore dell'orario: il giorno nell'orario fa da tetto, le firme non aggiungono ore.
/// Fuori orario resta la stima prudente. Commenti: "prima" = conteggio precedente.
@Suite("Ore di assenza (prudenza)")
struct AbsenceCountingTests {
    @Test func fullDayWithIncompleteSignatures() {
        // Lunedì firmate solo le prime 3 ore su 6: il conto si basa sull'orario, 6, e non è più stimato.
        let lessons = [lesson(1, "2025-10-06", 1, duration: 2), lesson(2, "2025-10-06", 3)]
        let absences = [event(1, "ABA0", "2025-10-06")]
        let stats = AbsenceStats(absences: absences, lessons: lessons, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(!stats.isEstimated)
        // Chi esce durante religione: 5 ore (la 4ª è religione).
        let leaving = AbsenceStats(absences: absences, lessons: lessons, timetable: week, excludingReligion: true)
        #expect(leaving.hoursByAbsence[1] == 5)
    }

    @Test func fullDayWithTwoSignaturesCountsAllTimetableHours() {
        // Orario di 6 ore, firmate solo 2: assenza intera = 6.
        let lessons = [lesson(1, "2025-10-06", 1), lesson(2, "2025-10-06", 2)]
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-06")], lessons: lessons, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(!stats.isEstimated)
    }

    @Test func signaturesNeverAddHoursBeyondTheTimetable() {
        // Lunedì ha 6 ore, ma risultano firmate le ore 1…8: tetto a 6.
        let lessons = (1...8).map { lesson($0, "2025-10-06", $0) }
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-06"), event(2, "ABU0", "2025-10-06", hPos: 5, value: 4),
                                            event(3, "ABU0", "2025-10-06", value: 9)],
                                 lessons: lessons, timetable: week)
        #expect(stats.hoursByAbsence[1] == 6)
        #expect(stats.hoursByAbsence[2] == 4) // dalla 5ª: 2 ore dall'orario, ma evtValue 4 è dentro le 6 ore del giorno
        #expect(stats.hoursByAbsence[3] == 6) // solo evtValue: al massimo le ore del giorno
    }

    @Test func delayWithoutTeacherSignaturesCountsTimetableHours() {
        // Entrata alla 3ª, nessuna ora firmata (docente assente): le ore dell'orario prima della 3ª, cioè 2.
        let absences = [event(1, "ABR0", "2025-10-06", hPos: 3, value: 2)]
        let stats = AbsenceStats(absences: absences, lessons: [], timetable: week)
        #expect(stats.hoursByAbsence[1] == 2)
        #expect(!stats.isEstimated)
        #expect(stats.heldHours == 0)
    }

    @Test func exitFromReligionHourForStudentsLeaving() {
        // Lunedì: la 4ª è religione. Uscita alla 4ª con evtValue 3: chi frequenta 3; chi esce, prima 2, ora 3
        // (scelta prudente: evtValue vale così com'è, entro le 5 ore del giorno).
        let absences = [event(1, "ABU0", "2025-10-06", hPos: 4, value: 3)]
        let attends = AbsenceStats(absences: absences, lessons: [], timetable: week)
        #expect(attends.hoursByAbsence[1] == 3)
        let leaving = AbsenceStats(absences: absences, lessons: [], timetable: week, excludingReligion: true)
        #expect(leaving.hoursByAbsence[1] == 3)
        // Senza evtValue, per chi esce, il conto dall'orario è il tetto di religione: 5ª e 6ª = 2.
        let noValue = AbsenceStats(absences: [event(5, "ABU0", "2025-10-06", hPos: 4)], lessons: [], timetable: week, excludingReligion: true)
        #expect(noValue.hoursByAbsence[5] == 2)
        // Assenza intera: tutte le ore dell'orario senza la religione (6 → 5).
        let full = AbsenceStats(absences: [event(2, "ABA0", "2025-10-06")], lessons: [], timetable: week, excludingReligion: true)
        #expect(full.hoursByAbsence[2] == 5)
    }

    @Test func lateEntryAfterEightThirtyLosesFirstHour() {
        // Regolamento (punto 4): l'ingresso dopo le 8:30 fa perdere la 1ª ora, anche se giustificato.
        // Entrata alla 2ª ora (ABR0): 1 ora, con o senza evtValue, giustificata o no.
        func delay(_ id: Int, justified: Bool, value: Int?) -> Absence {
            Absence(evtId: id, evtCode: "ABR0", evtDate: "2025-10-06", evtHPos: 2, evtValue: value, isJustified: justified,
                    justifReasonDesc: nil, webJustifStatus: nil)
        }
        let absences = [delay(1, justified: true, value: nil), delay(2, justified: false, value: nil),
                        delay(3, justified: true, value: 1)]
        let stats = AbsenceStats(absences: absences, lessons: fullMonday, timetable: week)
        #expect(stats.hoursByAbsence[1] == 1)
        #expect(stats.hoursByAbsence[2] == 1)
        #expect(stats.hoursByAbsence[3] == 1)
        // Il ritardo breve (8:10-8:30, ABR1) non fa perdere l'ora.
        let short = AbsenceStats(absences: [event(4, "ABR1", "2025-10-06", hPos: 1)], lessons: fullMonday, timetable: week)
        #expect(short.hoursByAbsence[4] == 0)
    }

    @Test func entryOrExitInFirstHourLosesAtLeastOneHour() {
        // Entrata alla 1ª ora: nessuna ora prima, ma l'ingresso dopo le 8:30 fa perdere la 1ª ora: almeno 1.
        let withValue = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 1, value: 1)], lessons: fullMonday, timetable: week)
        #expect(withValue.hoursByAbsence[1] == 1)
        let noValue = AbsenceStats(absences: [event(2, "ABR0", "2025-10-06", hPos: 1)], lessons: fullMonday, timetable: week)
        #expect(noValue.hoursByAbsence[2] == 1)
        #expect(noValue.isEstimated)
        // Entrata alla 3ª con evtValue 3 su un lunedì da 6 ore: 3, non 2.
        let third = AbsenceStats(absences: [event(3, "ABR0", "2025-10-06", hPos: 3, value: 3)], lessons: [], timetable: week)
        #expect(third.hoursByAbsence[3] == 3)
        // Uscita: nessun conto sotto evtValue, entro il tetto (dalla 6ª: 1 ora dall'orario, evtValue 2).
        let exit = AbsenceStats(absences: [event(4, "ABU0", "2025-10-06", hPos: 6, value: 2)], lessons: [], timetable: week)
        #expect(exit.hoursByAbsence[4] == 2)
    }

    @Test func entryAtReligionHourForStudentsLeavingLosesAtLeastOneHour() {
        // Religione alla 1ª (martedì: REL, MAT, MAT). Entrata alla 1ª senza evtValue, chi esce: almeno 1, stimata.
        let tuesday = Timetable(className: "4C", title: "Orario", slots: [slot(3, 1, 1, "REL"), slot(3, 2, 1, "MAT"), slot(3, 3, 1, "MAT")])
        let stats = AbsenceStats(absences: [event(1, "ABR0", "2025-10-07", hPos: 1)], lessons: [], timetable: tuesday,
                                 excludingReligion: true)
        #expect(stats.hoursByAbsence[1] == 1)
        #expect(stats.estimatedAbsences == [1])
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
        // L'ora di religione del lunedì è stata una supplenza. Prima: 6. Ora: 5, perché per chi esce l'orario
        // esclude la religione e le firme non aggiungono ore fuori dall'orario (regola del tetto).
        var lessons = fullMonday.filter { $0.evtHPos != 4 }
        lessons.append(lesson(9, "2025-10-06", 4, "SUPPLENZA"))
        let absences = [event(1, "ABA0", "2025-10-06")]
        #expect(AbsenceStats(absences: absences, lessons: lessons, timetable: week, excludingReligion: true).hoursByAbsence[1] == 5)
        // Religione e un'altra materia firmate nella stessa ora: prima 6, ora 5 (stesso tetto).
        let both = fullMonday + [lesson(10, "2025-10-06", 4, "MATEMATICA")]
        #expect(AbsenceStats(absences: absences, lessons: both, timetable: week, excludingReligion: true).hoursByAbsence[1] == 5)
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
        // Lunedì previste 1, 2, 3, 5, 6, 7 (buco alla 4ª); firmate 1, 2, 3, 4. Prima: 7 (unione), prima ancora 6.
        // Ora 6: la 4ª firmata non è nell'orario e non conta, non stimato.
        let gap = Timetable(className: "4C", title: "Orario", slots: [1, 2, 3, 5, 6, 7].map { slot(2, $0, 1, "MAT") })
        let signed = (1...4).map { lesson($0, "2025-10-06", $0) }
        let full = AbsenceStats(absences: [event(1, "ABA0", "2025-10-06")], lessons: signed, timetable: gap)
        #expect(full.hoursByAbsence[1] == 6)
        #expect(!full.isEstimated)

        // Uscita dalla 4ª con evtValue 1: ore dell'orario dalla 4ª in poi = {5, 6, 7} = 3 (prima 4 con l'unione).
        let exit = AbsenceStats(absences: [event(2, "ABU0", "2025-10-06", hPos: 4, value: 1)], lessons: signed, timetable: gap)
        #expect(exit.hoursByAbsence[2] == 3)
        // Entrata alla 5ª con evtValue 1: solo la 1ª ora, 1 (prima 3, e 4 con l'unione).
        let delay = AbsenceStats(absences: [event(3, "ABR0", "2025-10-06", hPos: 5, value: 1)], lessons: signed, timetable: gap)
        #expect(delay.hoursByAbsence[3] == 1)

        // Chi esce durante religione, con religione alla 6ª: orario {1, 2, 3, 5, 7} = 5 ore (prima 6 con la 4ª firmata).
        let withReligion = Timetable(className: "4C", title: "Orario", slots: [
            slot(2, 1, 1, "MAT"), slot(2, 2, 1, "MAT"), slot(2, 3, 1, "MAT"), slot(2, 5, 1, "MAT"),
            slot(2, 6, 1, "REL"), slot(2, 7, 1, "MAT")
        ])
        let leaving = AbsenceStats(absences: [event(1, "ABA0", "2025-10-06")], lessons: signed, timetable: withReligion,
                                   excludingReligion: true)
        #expect(leaving.hoursByAbsence[1] == 5)
    }

    @Test func fullDayWithFewSignaturesAndShortTimetable() {
        // L'orario ha il venerdì con sole 1ª e 2ª; venerdì 3/10 firmato per 6 ore; venerdì 10/10 assente
        // con solo 2 ore firmate. Prima: 2. Poi: 6 (ore di un altro venerdì). Ora: 2, il tetto dell'orario, non stimato.
        let timetable = Timetable(className: "4C", title: "Orario", slots: [slot(6, 1, 1, "MAT"), slot(6, 2, 1, "MAT")])
        let lessons = (1...6).map { lesson($0, "2025-10-03", $0) } + [lesson(7, "2025-10-10", 1), lesson(8, "2025-10-10", 2)]
        let stats = AbsenceStats(absences: [event(1, "ABA0", "2025-10-10")], lessons: lessons, timetable: timetable)
        #expect(stats.hoursByAbsence[1] == 2)
        #expect(stats.estimatedAbsences.isEmpty)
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
    /// una volta con `LegacyAbsenceCount`, copia fedele di quel codice). Nei giorni fuori orario `AbsenceStats`
    /// dà almeno quello; nei giorni dell'orario vale il tetto, ma in questi casi il vecchio conteggio
    /// non lo superava, quindi il confronto regge ancora.
    private struct Golden {
        let name: String
        let absences: [Absence]
        let lessons: [Lesson]
        let timetable: Timetable?
        var leaving = false
        let golden: [Int: Int]   // evtId → ore del vecchio conteggio
        /// Dove la regola dell'entrata (solo la 1ª ora) scende sotto il vecchio conteggio: il minimo che vale ora.
        var floorNow: [Int: Int] = [:]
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
               lessons: fullMonday, timetable: week, golden: [1: 2], floorNow: [1: 1]),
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
                let floor = g.floorNow[id] ?? old
                #expect((stats.hoursByAbsence[id] ?? -1) >= floor, "\(g.name), evento \(id): \(stats.hoursByAbsence[id] ?? -1) < \(floor)")
            }
        }
    }

    @Test func delayWithValue() {
        // Entrata alla 3ª con evtValue 2: coincide con l'orario (1ª e 2ª), non stimato.
        let ok = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 2)], lessons: fullMonday, timetable: week)
        #expect(ok.hoursByAbsence[1] == 2)
        #expect(!ok.isEstimated)
        // evtValue 1 alla 3ª: l'entrata dopo le 8:30 fa perdere solo la 1ª ora. Prima: 1, poi 2. Ora: 1, non stimato.
        let low = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 1)], lessons: fullMonday, timetable: week)
        #expect(low.hoursByAbsence[1] == 1)
        #expect(!low.isEstimated)
        // evtValue più alto delle ore dell'orario prima della 3ª, ma dentro le ore del giorno (6): vale evtValue.
        // Prima: 3. Con il tetto 2 (commit precedente). Ora: 3 (il numero del registro vince entro il tetto).
        let high = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3, value: 3)], lessons: fullMonday, timetable: week)
        #expect(high.hoursByAbsence[1] == 3)
        #expect(!high.isEstimated)
        // Oltre le 6 ore del lunedì: tetto a 6.
        let over = AbsenceStats(absences: [event(2, "ABR0", "2025-10-06", hPos: 3, value: 9)], lessons: fullMonday, timetable: week)
        #expect(over.hoursByAbsence[2] == 6)
    }

    @Test func delayWithoutValue() {
        // Entrata alla 3ª senza evtValue. Prima: 2. Poi: 3. Poi 2 (ore prima della 3ª). Ora: 1 (solo la 1ª ora), stimato.
        let stats = AbsenceStats(absences: [event(1, "ABR0", "2025-10-06", hPos: 3)], lessons: fullMonday, timetable: week)
        #expect(stats.hoursByAbsence[1] == 1)
        #expect(stats.isEstimated)
        // Entrata alla 5ª senza evtValue su un lunedì da 6 ore: sempre solo la 1ª ora, 1 (prima 4).
        let fifth = AbsenceStats(absences: [event(2, "ABR0", "2025-10-06", hPos: 5)], lessons: fullMonday, timetable: week)
        #expect(fifth.hoursByAbsence[2] == 1)
        #expect(fifth.isEstimated)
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
        // evtValue 3 (religione compresa): prima 2 (si toglieva la religione), ora 3 (scelta prudente: vale evtValue).
        let withReligion = AbsenceStats(absences: [event(1, "ABU0", "2025-10-06", hPos: 4, value: 3)], lessons: fullMonday,
                                        timetable: week, excludingReligion: true)
        #expect(withReligion.hoursByAbsence[1] == 3)
        // evtValue 2 (religione già esclusa dal registro): max(2, 2) = 2, invariato.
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
}
