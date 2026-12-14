import Foundation

/// Un'ora dell'orario settimanale: giorno (2 = lunedì) e posizione (1ª, 2ª…).
public struct WeekHour: Hashable, Sendable {
    public let weekday: Int
    public let hour: Int

    public init(weekday: Int, hour: Int) {
        self.weekday = weekday
        self.hour = hour
    }
}

extension TimetableSlot {
    /// Ora di religione (sigla "REL", "IRC", "REL/ALT"…).
    public var isReligion: Bool { SubjectNames.isReligion(code) || SubjectNames.isReligion(subject) }

    /// Posizioni occupate dalla lezione (una cella unita di 2 ore occupa 2 posizioni).
    public var hours: Range<Int> { hour..<(hour + max(1, span)) }
}

extension Timetable {
    /// Coppie (giorno, ora) distinte: due celle nella stessa ora contano una volta.
    /// - Parameter excludingReligion: senza le ore in cui c'è *solo* religione (un'ora con religione e
    ///   un'altra materia resta un'ora di lezione).
    public func occupiedHours(excludingReligion: Bool = false) -> Set<WeekHour> {
        var result = Set<WeekHour>()
        for slot in slots where !(excludingReligion && slot.isReligion) {
            for hour in slot.hours { result.insert(WeekHour(weekday: slot.weekday, hour: hour)) }
        }
        return result
    }
}

/// Monte ore annuo e limite di assenze: valori fissi del regolamento della scuola per cui è nata l'app, uguali per tutte le classi
/// (niente calcolo dall'orario, niente 33 ore per le seconde, niente valore personalizzato).
///
/// - Chi frequenta religione: monte ore 1056, massimo 264 ore di assenza (25%).
/// - Chi esce durante religione: monte ore 1024, massimo 256 ore di assenza.
public enum AnnualHours {
    /// Oltre il 25% del monte ore l'anno non è valido (salvo deroghe).
    public static let limitRatio = 0.25
    public static let attending = 1056
    public static let leavingReligion = 1024

    public static func total(leavingReligion leaving: Bool) -> Int {
        leaving ? leavingReligion : attending
    }

    /// Ore di assenza massime: 25% del monte ore, troncato (264 e 256).
    public static func maxAbsentHours(leavingReligion leaving: Bool) -> Int {
        Int((Double(total(leavingReligion: leaving)) * limitRatio).rounded(.down))
    }
}
