import Foundation

/// Date nel formato usato da ClasseViva. L'API ragiona sempre in ora italiana.
public enum CVDate {
    public static let timeZone = TimeZone(identifier: "Europe/Rome")!

    /// Creato una volta sola: lo si usa in cicli su tutta l'agenda a ogni ridisegno.
    public static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2
        return cal
    }()

    /// "2025-10-14" → mezzanotte di quel giorno (ora italiana).
    public static func day(_ string: String?) -> Date? {
        guard let string, string.count >= 10 else { return nil }
        let parts = string.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// "2025-10-14T09:00:00+02:00" → Date. Ricade su `day` se manca l'orario.
    public static func dateTime(_ string: String?) -> Date? {
        guard let string else { return nil }
        if let date = try? Date(string, strategy: .iso8601) { return date }
        let noFraction = string.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        if let date = try? Date(noFraction, strategy: .iso8601) { return date }
        return day(string)
    }

    /// Date → "20251014", il formato dei parametri negli URL.
    public static func compact(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Per ClasseViva l'anno scolastico va dal 1° settembre al 31 agosto:
    /// le richieste con date fuori da questo intervallo vengono rifiutate (404).
    public static func schoolYearStart(containing date: Date = .now) -> Date {
        let cal = calendar
        let year = cal.component(.year, from: date)
        let month = cal.component(.month, from: date)
        return cal.date(from: DateComponents(year: month >= 9 ? year : year - 1, month: 9, day: 1))!
    }

    public static func schoolYearEnd(containing date: Date = .now) -> Date {
        let start = schoolYearStart(containing: date)
        return calendar.date(from: DateComponents(year: calendar.component(.year, from: start) + 1, month: 8, day: 31))!
    }

    /// Intervallo dell'agenda da scaricare e sincronizzare: gli ultimi `pastDays` giorni
    /// fino alla fine dell'anno scolastico, senza mai uscire dall'anno in corso.
    /// `end` è la mezzanotte del 31 agosto: la sync lo estende di un giorno per includerlo.
    public static func agendaRange(now: Date = .now, pastDays: Int = 30) -> DateInterval {
        let cal = calendar
        let wanted = cal.date(byAdding: .day, value: -pastDays, to: cal.startOfDay(for: now))!
        let start = max(wanted, schoolYearStart(containing: now))
        return DateInterval(start: start, end: schoolYearEnd(containing: now))
    }
}
