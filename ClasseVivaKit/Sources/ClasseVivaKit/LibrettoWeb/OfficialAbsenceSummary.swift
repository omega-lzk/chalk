import Foundation

/// Ore di assenza ufficiali messe a confronto con il limite dell'utente (264 o 256, vedi `AnnualHours`).
/// Non ricostruisce nulla: il numero è quello letto dal registro; percentuale e limite sono calcolati su di esso.
public struct OfficialAbsenceSummary: Sendable, Equatable {
    public let hours: Double
    public let readAt: Date
    /// Monte ore dell'utente (1056 o 1024), non quello impostato nel registro.
    public let annualHours: Int
    public let maxAbsentHours: Int

    public init(_ official: OfficialAbsenceHours, annualHours: Int, maxAbsentHours: Int) {
        hours = official.hours
        readAt = official.readAt
        self.annualHours = annualHours
        self.maxAbsentHours = maxAbsentHours
    }

    public var ratio: Double { hours / Double(max(annualHours, 1)) }
    public var isLimitReached: Bool { hours >= Double(maxAbsentHours) }

    /// Letto oggi (giorno di calendario italiano): altrimenti l'interfaccia mostra la data di lettura.
    public func isFromToday(now: Date = .now, calendar: Calendar = CVDate.calendar) -> Bool {
        calendar.isDate(readAt, inSameDayAs: now)
    }
}

/// Codice utente di un genitore ("G…"): per i genitori il numero non è verificato e non si legge.
public enum ParentCode {
    public static func isParent(_ uid: String) -> Bool {
        guard let first = uid.trimmingCharacters(in: .whitespaces).first else { return false }
        return first == "G" || first == "g"
    }
}
