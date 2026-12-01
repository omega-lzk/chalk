import Foundation

/// Quale giorno mostra la prima pagina su iPhone e iPad.
public enum FocusDay: Sendable, Hashable {
    case today, nextSchoolDay
}

/// Regole dei giorni di scuola: un giorno di scuola è un giorno della settimana presente nell'orario.
public enum SchoolDays {
    /// Lun–ven (`Calendar` conta da domenica = 1), quando l'orario non c'è.
    public static let defaultWeekdays: [Int] = [2, 3, 4, 5, 6]

    public static func weekdays(fromTimetable days: [Int]) -> [Int] {
        days.isEmpty ? defaultWeekdays : days
    }

    public static func isSchoolDay(_ date: Date, weekdays: [Int], calendar: Calendar) -> Bool {
        weekdays.contains(calendar.component(.weekday, from: date))
    }

    /// Il primo giorno di scuola dopo `date`: domani, ma il venerdì si guarda al lunedì.
    public static func schoolDay(after date: Date, weekdays: [Int], calendar: Calendar) -> Date {
        var day = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
        for _ in 0..<7 where !isSchoolDay(day, weekdays: weekdays, calendar: calendar) {
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return day
    }

    /// I giorni (a inizio giornata, in ordine cronologico) i cui eventi compaiono nella pagina `day`:
    /// `day` stesso più i giorni non mostrati che lo precedono (al massimo 6). Vuoto se `day` non è mostrato.
    public static func sourceDays(for day: Date, shownWeekdays: [Int], calendar: Calendar) -> [Date] {
        let start = calendar.startOfDay(for: day)
        guard isSchoolDay(start, weekdays: shownWeekdays, calendar: calendar) else { return [] }
        var days = [start]
        var current = start
        for _ in 0..<6 {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: current),
                  !isSchoolDay(previous, weekdays: shownWeekdays, calendar: calendar) else { break }
            days.append(previous)
            current = previous
        }
        return days.reversed()
    }

    /// "da sabato" ecc. se l'evento cade in un giorno diverso da quello della pagina, altrimenti `nil`.
    public static func fromLabel(eventDay: Date, shownOn day: Date, calendar: Calendar) -> String? {
        let event = calendar.startOfDay(for: eventDay)
        guard event != calendar.startOfDay(for: day) else { return nil }
        let names = ["domenica", "lunedì", "martedì", "mercoledì", "giovedì", "venerdì", "sabato"]
        return "da " + names[calendar.component(.weekday, from: event) - 1]
    }

    /// Nei giorni di scuola si apre su Oggi (anche dopo l'ultima ora), negli altri sul prossimo giorno di scuola.
    public static func defaultFocus(now: Date, weekdays: [Int], calendar: Calendar) -> FocusDay {
        isSchoolDay(now, weekdays: weekdays, calendar: calendar) ? .today : .nextSchoolDay
    }
}
