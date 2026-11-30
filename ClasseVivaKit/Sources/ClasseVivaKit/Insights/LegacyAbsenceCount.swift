import Foundation

/// Conteggio delle ore di assenza com'era in 09d7403 (massimo fra firmate e previste), tenuto come MINIMO:
/// `AbsenceStats` non conta mai meno di questo (regola di prudenza). Non modificare per togliere ore.
enum LegacyAbsenceCount {
    static func hours(absences: [Absence], lessons: [Lesson], timetable: Timetable?,
                      excludingReligion: Bool) -> (hours: [Int: Int], estimated: Set<Int>) {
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

        // Senza orario: per ogni giorno della settimana, il massimo di ore firmate in un giorno.
        var signedMaxByWeekday: [Int: Int] = [:]
        if timetable == nil {
            for (day, hours) in signedByDay {
                guard let date = CVDate.day(day) else { continue }
                let weekday = cal.component(.weekday, from: date)
                signedMaxByWeekday[weekday] = max(signedMaxByWeekday[weekday] ?? 0, hours.count)
            }
        }

        /// Ore previste quel giorno: dall'orario, altrimenti 1…N dalle firme degli altri giorni.
        func planned(_ absence: Absence) -> Set<Int> {
            guard let date = absence.date else { return [] }
            let weekday = cal.component(.weekday, from: date)
            if let timetable {
                return Set(timetable.slots(on: weekday)
                    .filter { !(excludingReligion && $0.isReligion) }
                    .flatMap(\.hours))
            }
            let count = signedMaxByWeekday[weekday] ?? 0
            return count > 0 ? Set(1...count) : []
        }

        /// Ore medie di un giorno di scuola, per eccesso: per i giorni di cui non si sa nulla.
        let averageDay: Int = {
            guard let timetable, !timetable.weekdays.isEmpty else { return AbsenceStats.fallbackDailyHours }
            let weekly = timetable.occupiedHours(excludingReligion: excludingReligion).count
            let days = timetable.weekdays.count
            let average = (weekly + days - 1) / days
            return average > 0 ? average : AbsenceStats.fallbackDailyHours
        }()

        var byAbsence: [Int: Int] = [:]
        var estimated = Set<Int>()
        for absence in absences {
            let signed = signedByDay[absence.evtDate] ?? []
            let plan = planned(absence)
            let knowsDay = !signed.isEmpty || !plan.isEmpty
            /// Ore del giorno che soddisfano `filter`: il massimo fra firmate e previste
            /// (giorno sconosciuto: le ore 1…media).
            func count(_ filter: (Int) -> Bool) -> Int {
                guard knowsDay else { return (1...averageDay).filter(filter).count }
                return max(signed.filter(filter).count, plan.filter(filter).count)
            }
            /// Religione firmata quel giorno nelle ore considerate (solo per chi esce).
            func religion(_ filter: (Int) -> Bool) -> Int { (religionByDay[absence.evtDate] ?? []).filter(filter).count }

            let hours: Int
            var isEstimate = false
            switch absence.kind {
            case .absence:
                hours = count { _ in true }
                // Confermato solo se le firme coprono almeno le ore previste.
                isEstimate = signed.isEmpty || plan.count > signed.count
            case .delay, .exit:
                let isDelay = absence.kind == .delay
                if let pos = absence.evtHPos {
                    if let value = absence.evtValue {
                        // Lettura normale di evtHPos: entrata = ore prima di evtHPos, uscita = da evtHPos in poi.
                        let missed: (Int) -> Bool = isDelay ? { $0 < pos } : { $0 >= pos }
                        if knowsDay {
                            let computed = count(missed)
                            // Religione firmata in quelle ore: si toglie da evtValue solo se l'orario
                            // conferma le altre ore (il risultato non scende mai sotto `computed`).
                            let official = plan.isEmpty ? value : max(0, value - religion(missed))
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
        return (byAbsence, estimated)
    }
}
