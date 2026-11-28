import Foundation

/// Ore di assenza e percentuali. ClasseViva non le espone: si ricostruiscono dall'orario e dai campi
/// `evtHPos`/`evtValue` degli eventi; le lezioni firmate servono solo per le ore svolte e per i giorni
/// che l'orario non copre.
///
/// **Tetto per giorno.** Se il giorno compare nell'orario, il conto non supera mai le ore dell'orario di
/// quel giorno (senza le ore di sola religione per chi esce). Le firme non aggiungono mai ore fuori
/// dall'orario, e se il docente non ha firmato il conto resta lo stesso.
/// - Assenza (ABA0): tutte le ore dell'orario del giorno.
/// - Entrata in ritardo (ABR0) alla Nª ora: le ore dell'orario prima della Nª, almeno 1 (l'ingresso dopo
///   le 8:30 fa perdere la 1ª ora); con `evtValue`, il maggiore dei due, entro le ore del giorno.
/// - Uscita anticipata (ABU0) dalla Nª ora: le ore dell'orario dalla Nª in poi; con `evtValue`, il maggiore.
/// - Senza `evtHPos` ma con `evtValue`: `evtValue`, al massimo le ore del giorno. Senza nessuno dei due:
///   le ore del giorno meno una (stimato).
/// - Ritardo breve (ABR1): nessuna ora persa.
/// - Con `evtValue` diverso dal conto, o assente, il dato è "stimato" (`~`), ma il numero resta quello dell'orario.
///
/// **Giorno fuori orario** (o senza orario): stima prudente, sempre segnata come stimata. Assenza: l'unione
/// delle ore firmate quel giorno e di quelle firmate negli altri giorni uguali della settimana (il giorno più
/// pieno), almeno le ore medie giornaliere dell'orario per eccesso, o 7 senza orario. Entrate e uscite: il
/// massimo fra `evtValue` e le ore calcolate sul giorno, e mai meno del conteggio di 09d7403
/// (`LegacyAbsenceCount`), che qui vale ancora solo perché non c'è un orario che faccia da tetto.
public struct AbsenceStats: Sendable, Equatable {
    public let absentHours: Int
    /// Ore di lezione svolte finora (ogni ora contata una volta, anche con più docenti).
    public let heldHours: Int
    /// Monte ore annuo fisso (vedi `AnnualHours`).
    public let annualHours: Int
    public let hoursByAbsence: [Int: Int]
    /// Eventi le cui ore non sono confermate dal registro (firme complete o `evtValue`): contate per eccesso.
    public let estimatedAbsences: Set<Int>

    /// Qualche ora è stimata: nell'interfaccia il totale va segnato con "~".
    public var isEstimated: Bool { !estimatedAbsences.isEmpty }

    /// Oltre il 25% del monte ore l'anno non è valido (salvo deroghe).
    public static let limitRatio = 0.25
    /// Ore di un giorno di scuola quando non si sa nulla di quel giorno (32 ore in 5 giorni, per eccesso).
    public static let fallbackDailyHours = 7

    public var ratioOfHeld: Double? { heldHours > 0 ? Double(absentHours) / Double(heldHours) : nil }
    public var ratioOfAnnual: Double? { Double(absentHours) / Double(max(annualHours, 1)) }
    public var maxAbsentHours: Int? { Int((Double(annualHours) * Self.limitRatio).rounded(.down)) }
    public var remainingHours: Int? { maxAbsentHours.map { max(0, $0 - absentHours) } }

    /// - Parameters:
    ///   - timetable: orario della classe dello studente (`nil` se manca o è di un'altra classe).
    ///   - excludingReligion: chi esce da scuola durante l'IRC: le ore di religione non sono sue, quindi
    ///     non contano né fra le ore svolte né fra quelle di assenza. Un'ora firmata sia da religione sia
    ///     da un'altra materia resta un'ora di lezione.
    public init(absences: [Absence], lessons: [Lesson], timetable: Timetable?, excludingReligion: Bool = false) {
        let cal = CVDate.calendar

        // Ore firmate per giorno: posizioni orarie distinte (senza religione per chi esce).
        // Le ore di religione firmate, a parte: servono a non contarle due volte in `evtValue`.
        var signedByDay: [String: Set<Int>] = [:]
        var religionByDay: [String: Set<Int>] = [:]
        for lesson in lessons {
            guard let pos = lesson.evtHPos else { continue }
            let range = pos..<(pos + max(1, lesson.evtDuration ?? 1))
            if excludingReligion && SubjectNames.isReligion(lesson.subject) {
                religionByDay[lesson.evtDate, default: []].formUnion(range)
            } else {
                signedByDay[lesson.evtDate, default: []].formUnion(range)
            }
        }
        for (day, hours) in religionByDay { religionByDay[day] = hours.subtracting(signedByDay[day] ?? []) }
        heldHours = signedByDay.values.reduce(0) { $0 + $1.count }
        self.annualHours = AnnualHours.total(leavingReligion: excludingReligion)

        // Riferimento per giorno della settimana: ore firmate di ogni giorno, senza firme anomale
        // (ore fuori da 1…12, lezioni di più di 3 ore).
        var signedByWeekday: [Int: [String: Set<Int>]] = [:]
        for lesson in lessons {
            guard let pos = lesson.evtHPos, let date = CVDate.day(lesson.evtDate) else { continue }
            let duration = max(1, lesson.evtDuration ?? 1)
            if duration > 3 || (excludingReligion && SubjectNames.isReligion(lesson.subject)) { continue }
            let hours = (pos..<(pos + duration)).filter { (1...12).contains($0) }
            signedByWeekday[cal.component(.weekday, from: date), default: [:]][lesson.evtDate, default: []].formUnion(hours)
        }

        /// Ore firmate negli ALTRI giorni con lo stesso giorno della settimana: quelle del giorno più pieno
        /// (a parità di ore, l'unione), perché un'assenza intera con poche firme non è un giorno corto.
        /// Con almeno 3 giorni, il più pieno si scarta se supera il successivo di 3 ore o più (giorno anomalo).
        func otherDaysSigned(_ absence: Absence) -> Set<Int> {
            guard let date = absence.date else { return [] }
            var others = (signedByWeekday[cal.component(.weekday, from: date)] ?? [:])
                .filter { $0.key != absence.evtDate }.values.sorted { $0.count > $1.count }
            if others.count >= 3, others[0].count - others[1].count >= 3 { others.removeFirst() }
            guard let most = others.first?.count else { return [] }
            return others.filter { $0.count == most }.reduce(into: Set<Int>()) { $0.formUnion($1) }
        }

        /// Ore previste dall'orario in quel giorno della settimana (vuoto senza orario o se il giorno non c'è).
        func timetablePlan(_ absence: Absence) -> Set<Int> {
            guard let timetable, let date = absence.date else { return [] }
            return Set(timetable.slots(on: cal.component(.weekday, from: date))
                .filter { !(excludingReligion && $0.isReligion) }
                .flatMap(\.hours))
        }

        /// Ore di sola religione dell'orario in quel giorno (solo per chi esce): non sono sue, ma il numero
        /// del registro (`evtValue`) può includerle.
        func timetableReligion(_ absence: Absence, plan: Set<Int>) -> Set<Int> {
            guard excludingReligion, let timetable, let date = absence.date else { return [] }
            return Set(timetable.slots(on: cal.component(.weekday, from: date)).filter(\.isReligion).flatMap(\.hours))
                .subtracting(plan)
        }

        /// Ore medie di un giorno di scuola, per eccesso: per i giorni di cui non si sa nulla.
        let averageDay: Int = {
            guard let timetable, !timetable.weekdays.isEmpty else { return Self.fallbackDailyHours }
            let weekly = timetable.occupiedHours(excludingReligion: excludingReligion).count
            let days = timetable.weekdays.count
            let average = (weekly + days - 1) / days
            return average > 0 ? average : Self.fallbackDailyHours
        }()

        var byAbsence: [Int: Int] = [:]
        var estimated = Set<Int>()
        /// Eventi su giorni che l'orario non copre: per questi vale la stima prudente (senza tetto).
        var fallbackIds = Set<Int>()
        for absence in absences {
            let signed = signedByDay[absence.evtDate] ?? []
            let ttPlan = timetablePlan(absence)
            /// Ore dell'orario di quel giorno che soddisfano `filter` (solo con il giorno nell'orario).
            func planned(_ filter: (Int) -> Bool) -> Int { ttPlan.filter(filter).count }
            /// Religione firmata quel giorno nelle ore considerate (solo per chi esce).
            func religion(_ filter: (Int) -> Bool) -> Int { (religionByDay[absence.evtDate] ?? []).filter(filter).count }

            let hours: Int
            var isEstimate = false
            if !ttPlan.isEmpty {
                // Giorno nell'orario: il conto è sulle ore dell'orario, mai oltre.
                fallbackIds.remove(absence.evtId)
                switch absence.kind {
                case .absence:
                    hours = ttPlan.count
                case .delay, .exit:
                    let isDelay = absence.kind == .delay
                    if let pos = absence.evtHPos {
                        let missed: (Int) -> Bool = isDelay ? { $0 < pos } : { $0 >= pos }
                        var computed = planned(missed)
                        // Un'entrata o un'uscita in un'ora dell'orario perde almeno un'ora:
                        // l'ingresso dopo le 8:30 fa perdere la 1ª ora (regolamento, punto 4).
                        if ttPlan.contains(pos) { computed = max(computed, 1) }
                        // Il numero del registro conta se è dentro le ore del giorno (tolta la religione, firmata o dell'orario).
                        let religionHours = max(religion(missed), timetableReligion(absence, plan: ttPlan).filter(missed).count)
                        let official = absence.evtValue.map { max(0, $0 - religionHours) }
                        hours = min(max(computed, official ?? 0), ttPlan.count)
                        isEstimate = official != hours
                    } else if let value = absence.evtValue {
                        hours = min(value, ttPlan.count)
                        isEstimate = value > ttPlan.count
                    } else {
                        // Né ora né numero di ore: tutto il giorno tranne un'ora.
                        hours = max(1, ttPlan.count - 1)
                        isEstimate = true
                    }
                case .shortDelay, .other:
                    hours = 0
                }
            } else {
                // Giorno fuori orario (o senza orario): stima prudente da firme e giorni uguali.
                fallbackIds.insert(absence.evtId)
                let plan = otherDaysSigned(absence)
                let knowsDay = !signed.isEmpty || !plan.isEmpty
                /// Ore del giorno che soddisfano `filter`: l'unione di firmate e previste
                /// (giorno sconosciuto: le ore 1…media).
                func count(_ filter: (Int) -> Bool) -> Int {
                    guard knowsDay else { return (1...averageDay).filter(filter).count }
                    return signed.union(plan).filter(filter).count
                }
                switch absence.kind {
                case .absence:
                    // Mai sotto la media per eccesso: senza firme proprie, o (con un orario che non ha quel
                    // giorno) con meno firme di un giorno medio, potrebbero mancare ore.
                    let floor = (signed.isEmpty || (timetable != nil && signed.count < averageDay)) ? averageDay : 0
                    hours = max(count { _ in true }, floor)
                    isEstimate = true
                case .delay, .exit:
                    let isDelay = absence.kind == .delay
                    if let pos = absence.evtHPos {
                        if let value = absence.evtValue {
                            let missed: (Int) -> Bool = isDelay ? { $0 < pos } : { $0 >= pos }
                            if knowsDay {
                                // Il piano viene solo da firme: si tiene evtValue intero (religione compresa).
                                hours = max(value, count(missed))
                                isEstimate = hours != value
                            } else {
                                hours = value
                            }
                        } else {
                            // Senza evtValue non si sa se l'ora di evtHPos è persa: si conta.
                            let missed: (Int) -> Bool = isDelay ? { $0 <= pos } : { $0 >= pos }
                            hours = count(missed)
                            isEstimate = true
                        }
                    } else if let value = absence.evtValue {
                        hours = value
                    } else {
                        hours = max(1, count { _ in true } - 1)
                        isEstimate = true
                    }
                case .shortDelay, .other:
                    hours = 0
                }
            }
            byAbsence[absence.evtId] = hours
            if isEstimate { estimated.insert(absence.evtId) } else { estimated.remove(absence.evtId) }
        }

        // Solo per i giorni fuori orario (nessun tetto): mai meno del conteggio di 09d7403.
        let legacy = LegacyAbsenceCount.hours(absences: absences, lessons: lessons, timetable: timetable,
                                              excludingReligion: excludingReligion)
        for id in fallbackIds {
            let old = legacy.hours[id] ?? 0
            let new = byAbsence[id] ?? 0
            if old > new {
                byAbsence[id] = old
                if legacy.estimated.contains(id) { estimated.insert(id) }
            }
        }
        hoursByAbsence = byAbsence
        estimatedAbsences = estimated
        absentHours = byAbsence.values.reduce(0, +)
    }
}
