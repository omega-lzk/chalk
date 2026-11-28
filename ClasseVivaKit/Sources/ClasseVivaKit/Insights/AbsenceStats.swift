import Foundation

/// Ore di assenza e percentuali. ClasseViva non le espone: si ricostruiscono dalle lezioni firmate,
/// dall'orario e dai campi `evtHPos`/`evtValue` degli eventi.
///
/// **Regola di prudenza:** quando il dato non è certo si contano più ore di assenza, mai meno.
/// Sottostimare è l'errore pericoloso (oltre il 25% del monte ore l'anno non è valido).
/// Le ore contate per eccesso sono "stimate" (`estimatedAbsences`, `isEstimated`).
///
/// Ore "del giorno": l'**unione** delle ore firmate e di quelle previste (non il massimo dei due conteggi:
/// se le due liste non coincidono, ogni ora che compare in una sola va contata). Le previste vengono
/// dall'orario e dalle ore firmate negli altri giorni con lo stesso giorno della settimana (si prende
/// quello con più ore); senza orario, solo da queste ultime.
///
/// - Assenza (ABA0): l'unione delle ore firmate e previste; stimata se le firme non coprono tutte le
///   ore previste. Se il giorno non è noto (nessuna firma né ora prevista), oppure ha solo firme, non
///   compare nell'orario e ne ha meno di un giorno medio: almeno le ore medie giornaliere dell'orario
///   (per eccesso) o 7, e il dato è stimato.
/// - Entrata in ritardo (ABR0) e uscita anticipata (ABU0):
///   - con `evtValue` e `evtHPos`: il massimo fra `evtValue` e le ore prima dell'ingresso
///     (o dall'ora di uscita in poi) calcolate sul giorno;
///   - senza `evtValue`: l'interpretazione di `evtHPos` che conta più ore (entrata: ore fino a
///     `evtHPos` compresa; uscita: da `evtHPos` compresa), stimata;
///   - senza `evtHPos` né `evtValue`: le ore del giorno meno una, stimata.
/// - Ritardo breve (ABR1): nessuna ora persa (da verificare sul regolamento).
public struct AbsenceStats: Sendable, Equatable {
    public let absentHours: Int
    /// Ore di lezione svolte finora (ogni ora contata una volta, anche con più docenti).
    public let heldHours: Int
    /// Monte ore annuo (vedi `AnnualHours`).
    public let annualHours: Int?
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
    public var ratioOfAnnual: Double? { annualHours.map { Double(absentHours) / Double(max($0, 1)) } }
    public var maxAbsentHours: Int? { annualHours.map { Int((Double($0) * Self.limitRatio).rounded(.down)) } }
    public var remainingHours: Int? { maxAbsentHours.map { max(0, $0 - absentHours) } }

    /// - Parameters:
    ///   - timetable: orario della classe dello studente (`nil` se manca o è di un'altra classe).
    ///   - annualHours: monte ore già calcolato (`AnnualHours`); `nil` = dall'orario con i ripieghi.
    ///   - excludingReligion: chi esce da scuola durante l'IRC: le ore di religione non sono sue, quindi
    ///     non contano né fra le ore svolte né fra quelle di assenza. Un'ora firmata sia da religione sia
    ///     da un'altra materia resta un'ora di lezione.
    public init(absences: [Absence], lessons: [Lesson], timetable: Timetable?,
                annualHours: Int? = nil, excludingReligion: Bool = false) {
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
        self.annualHours = annualHours ?? AnnualHours.resolve(
            timetable: timetable, classDesc: lessons.lazy.compactMap(\.classDesc).first, lastValid: nil, manual: nil
        ).total(leavingReligion: excludingReligion)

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
        for absence in absences {
            let signed = signedByDay[absence.evtDate] ?? []
            let ttPlan = timetablePlan(absence)
            let plan = ttPlan.union(otherDaysSigned(absence))
            let knowsDay = !signed.isEmpty || !plan.isEmpty
            /// Ore del giorno che soddisfano `filter`: l'unione di firmate e previste
            /// (giorno sconosciuto: le ore 1…media).
            func count(_ filter: (Int) -> Bool) -> Int {
                guard knowsDay else { return (1...averageDay).filter(filter).count }
                return signed.union(plan).filter(filter).count
            }
            /// Religione firmata quel giorno nelle ore considerate (solo per chi esce).
            func religion(_ filter: (Int) -> Bool) -> Int { (religionByDay[absence.evtDate] ?? []).filter(filter).count }

            let hours: Int
            var isEstimate = false
            switch absence.kind {
            case .absence:
                var counted = count { _ in true }
                // Confermato solo se le firme coprono tutte le ore previste.
                isEstimate = signed.isEmpty || !plan.isSubset(of: signed)
                // Giorno non coperto dall'orario e senza firme proprie: mai sotto la media per eccesso,
                // anche se altri giorni uguali hanno meno ore. Con firme proprie ma senza orario per quel
                // giorno (solo con un orario) e meno ore di un giorno medio: potrebbero mancare firme.
                if (signed.isEmpty && ttPlan.isEmpty) || (timetable != nil && ttPlan.isEmpty && signed.count < averageDay) {
                    counted = max(counted, averageDay)
                    isEstimate = true
                }
                hours = counted
            case .delay, .exit:
                let isDelay = absence.kind == .delay
                if let pos = absence.evtHPos {
                    if let value = absence.evtValue {
                        // Lettura normale di evtHPos: entrata = ore prima di evtHPos, uscita = da evtHPos in poi.
                        let missed: (Int) -> Bool = isDelay ? { $0 < pos } : { $0 >= pos }
                        if knowsDay {
                            let computed = count(missed)
                            // Religione firmata in quelle ore: si toglie da evtValue solo se l'orario di quel
                            // giorno conferma le altre ore (il risultato non scende mai sotto `computed`).
                            // Se il piano viene solo da altri giorni, si tiene evtValue intero.
                            let official = ttPlan.isEmpty ? value : max(0, value - religion(missed))
                            hours = max(official, computed)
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
                    // Né ora né numero di ore: tutto il giorno tranne un'ora.
                    hours = max(1, count { _ in true } - 1)
                    isEstimate = true
                }
            case .shortDelay, .other:
                hours = 0
            }
            byAbsence[absence.evtId] = hours
            if isEstimate { estimated.insert(absence.evtId) }
        }

        // Prudenza: mai meno del conteggio di 09d7403 (`LegacyAbsenceCount`). Dove il nuovo conteggio
        // aggiunge ore (unione, media per eccesso) il dato è stimato; dove vince il vecchio, resta stimato
        // se lo era uno dei due.
        let legacy = LegacyAbsenceCount.hours(absences: absences, lessons: lessons, timetable: timetable,
                                              excludingReligion: excludingReligion)
        for (id, old) in legacy.hours {
            let new = byAbsence[id] ?? 0
            if new > old {
                estimated.insert(id)
            } else if old > new {
                byAbsence[id] = old
                if legacy.estimated.contains(id) { estimated.insert(id) }
            }
        }
        hoursByAbsence = byAbsence
        estimatedAbsences = estimated
        absentHours = byAbsence.values.reduce(0, +)
    }
}
