import Foundation

/// Ore di assenza e percentuali. ClasseViva non le espone: si ricostruiscono dalle lezioni firmate.
///
/// - Assenza (ABA0): tutte le ore di lezione di quel giorno.
/// - Entrata in ritardo (ABR0) e uscita anticipata (ABU0): `evtValue` è il numero di ore perse;
///   se manca, si contano le ore prima dell'ingresso o dopo l'uscita.
/// - Ritardo breve (ABR1): nessuna ora persa.
public struct AbsenceStats: Sendable, Equatable {
    public let absentHours: Int
    /// Ore di lezione svolte finora (ogni ora contata una volta, anche con più docenti).
    public let heldHours: Int
    /// Monte ore annuo: quello dell'istituto, altrimenti ore settimanali × 33 settimane.
    public let annualHours: Int?
    public let hoursByAbsence: [Int: Int]

    /// Oltre il 25% del monte ore l'anno non è valido (salvo deroghe).
    public static let limitRatio = 0.25
    public static let schoolWeeks = 33
    /// ITT "Vito Volterra", San Donà di Piave: Regolamento d'Istituto, "Monte ore annuali ai fini
    /// dell'ammissione allo scrutinio finale" (1056 ore, massimo 264 di assenza).
    public static let instituteAnnualHours = 1056
    /// Chi non si avvale dell'IRC ed esce da scuola in quell'ora: massimo 256 ore di assenza,
    /// cioè il 25% di 1024.
    public static let instituteAnnualHoursLeavingIRC = 1024

    public var ratioOfHeld: Double? { heldHours > 0 ? Double(absentHours) / Double(heldHours) : nil }
    public var ratioOfAnnual: Double? { annualHours.map { Double(absentHours) / Double(max($0, 1)) } }
    public var maxAbsentHours: Int? { annualHours.map { Int((Double($0) * Self.limitRatio).rounded(.down)) } }
    public var remainingHours: Int? { maxAbsentHours.map { max(0, $0 - absentHours) } }

    /// - Parameter excludingReligion: chi esce da scuola durante l'IRC: le ore di religione non sono sue,
    ///   quindi non contano né fra le ore svolte né fra quelle di assenza (un giorno di assenza vale
    ///   le ore di quel giorno senza religione).
    public init(absences: [Absence], lessons: [Lesson], timetable: Timetable?,
                annualHours: Int? = AbsenceStats.instituteAnnualHours, excludingReligion: Bool = false) {
        // Ore svolte per giorno: posizioni orarie distinte.
        var hoursByDay: [String: Set<Int>] = [:]
        var religionByDay: [String: Set<Int>] = [:]
        for lesson in lessons {
            guard let pos = lesson.evtHPos else { continue }
            let range = pos..<(pos + max(1, lesson.evtDuration ?? 1))
            if excludingReligion && SubjectNames.base(lesson.subject) == "Religione" {
                religionByDay[lesson.evtDate, default: []].formUnion(range)
            } else {
                hoursByDay[lesson.evtDate, default: []].formUnion(range)
            }
        }
        // Un'ora firmata sia da religione sia da un'altra materia resta un'ora di lezione.
        for (day, hours) in religionByDay { religionByDay[day] = hours.subtracting(hoursByDay[day] ?? []) }
        heldHours = hoursByDay.values.reduce(0) { $0 + $1.count }
        self.annualHours = annualHours ?? timetable.map { $0.weeklyHours * Self.schoolWeeks }

        func dayHours(_ absence: Absence) -> Set<Int> {
            if let hours = hoursByDay[absence.evtDate], !hours.isEmpty { return hours }
            guard let timetable, let date = absence.date else { return [] }
            let weekday = CVDate.calendar.component(.weekday, from: date)
            return Set(timetable.slots(on: weekday)
                .filter { !excludingReligion || SubjectNames.base($0.subject) != "Religione" }
                .flatMap { $0.hour..<($0.hour + $0.span) })
        }

        var byAbsence: [Int: Int] = [:]
        for absence in absences {
            let hours: Int
            switch absence.kind {
            case .absence:
                hours = dayHours(absence).count
            case .delay:
                let religion = (religionByDay[absence.evtDate] ?? []).filter { $0 < (absence.evtHPos ?? 1) }.count
                hours = absence.evtValue.map { max(0, $0 - religion) }
                    ?? dayHours(absence).filter { $0 < (absence.evtHPos ?? 1) }.count
            case .exit:
                let religion = (religionByDay[absence.evtDate] ?? []).filter { $0 >= (absence.evtHPos ?? 99) }.count
                hours = absence.evtValue.map { max(0, $0 - religion) }
                    ?? dayHours(absence).filter { $0 >= (absence.evtHPos ?? 99) }.count
            case .shortDelay, .other:
                hours = 0
            }
            byAbsence[absence.evtId] = hours
        }
        hoursByAbsence = byAbsence
        absentHours = byAbsence.values.reduce(0, +)
    }
}
