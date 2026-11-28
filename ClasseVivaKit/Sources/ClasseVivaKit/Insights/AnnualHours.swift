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

    /// Ore settimanali di religione: coppie (giorno, ora) in cui compare una lezione di religione.
    public var religionWeeklyHours: Int {
        var result = Set<WeekHour>()
        for slot in slots where slot.isReligion {
            for hour in slot.hours { result.insert(WeekHour(weekday: slot.weekday, hour: hour)) }
        }
        return result.count
    }

    /// Orario dichiarato provvisorio nel titolo ("Orario provvisorio dal 15 settembre").
    public var isProvisional: Bool { title.localizedCaseInsensitiveContains("provvisori") }
}

/// Monte ore annuo dello studente, ricavato dall'orario della sua classe.
///
/// - Monte ore = ore settimanali × 33 settimane (piano dell'offerta formativa della scuola: 32 ore, 33 per le seconde → 1056 o 1089).
/// - Chi esce da scuola durante religione: monte ore − ore di religione settimanali × 32 (1056 − 32 = 1024).
/// - Limite di assenze: il 25% troncato (264, 256, 272).
///
/// Se l'orario manca, è di un'altra classe, ha ore fuori da 20…40 o è provvisorio con meno di 30 ore,
/// si usa l'ultimo valore valido della stessa classe, altrimenti 32 ore (33 per le seconde).
public struct AnnualHours: Sendable, Equatable {
    public enum Source: String, Sendable, Codable {
        /// Dall'orario della classe (anche l'ultimo valido salvato).
        case timetable
        /// Valore indovinato dal PTOF: nell'interfaccia va segnato con "~".
        case fallback
        /// Scritto a mano dallo studente.
        case manual
    }

    /// Ore settimanali valide di una classe, da salvare per quando l'orario non è disponibile.
    public struct Record: Codable, Sendable, Equatable {
        public let className: String
        public let weeklyHours: Int
        public let religionWeeklyHours: Int

        public init(className: String, weeklyHours: Int, religionWeeklyHours: Int) {
            self.className = className
            self.weeklyHours = weeklyHours
            self.religionWeeklyHours = religionWeeklyHours
        }
    }

    public static let schoolWeeks = 33
    /// Settimane di religione: con 1 ora a settimana sono le 32 ore che separano 1056 da 1024.
    public static let religionWeeks = 32
    public static let fallbackWeeklyHours = 32
    public static let secondYearWeeklyHours = 33
    public static let validWeeklyHours = 20...40
    /// Sotto questa soglia un orario provvisorio (ridotto delle prime settimane) non vale come monte ore.
    public static let provisionalMinimumWeeklyHours = 30
    /// Monte ore scritto a mano accettato.
    public static let validManualTotal = 100...2000

    public let weeklyHours: Int
    public let religionWeeklyHours: Int
    public let source: Source
    /// Solo per `.manual`: il monte ore scritto dallo studente, usato così com'è.
    public let manualTotal: Int?
    /// Valore valido appena letto dall'orario: l'app lo salva come "ultimo valido" della classe.
    public let record: Record?

    public init(weeklyHours: Int, religionWeeklyHours: Int, source: Source, manualTotal: Int? = nil, record: Record? = nil) {
        self.weeklyHours = weeklyHours
        self.religionWeeklyHours = religionWeeklyHours
        self.source = source
        self.manualTotal = manualTotal
        self.record = record
    }

    /// Valore indovinato (da segnare con "~").
    public var isGuess: Bool { source == .fallback }

    /// Monte ore annuo. Per chi esce durante religione si toglie almeno 1 ora a settimana anche se
    /// l'orario non ne mostra (togliere meno alzerebbe il limite: errore pericoloso).
    public func total(leavingReligion: Bool) -> Int {
        if let manualTotal { return manualTotal }
        let base = weeklyHours * Self.schoolWeeks
        guard leavingReligion else { return base }
        return base - max(religionWeeklyHours, 1) * Self.religionWeeks
    }

    /// Ore di assenza massime: 25% del monte ore, troncato.
    public func maxAbsentHours(leavingReligion: Bool) -> Int {
        Int((Double(total(leavingReligion: leavingReligion)) * AbsenceStats.limitRatio).rounded(.down))
    }

    // MARK: Calcolo

    /// "3B INFORMATICA" → "3B" (prima parola, solo lettere e cifre, maiuscole).
    static func classKey(_ value: String) -> String {
        let token = value.split(whereSeparator: { $0 == " " || $0 == "_" || $0 == "-" }).first.map(String.init) ?? value
        return token.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Seconda: la classe dello studente inizia per "2" ("2B ELETTRONICA").
    public static func isSecondYear(classDesc: String?) -> Bool {
        classDesc?.trimmingCharacters(in: .whitespaces).hasPrefix("2") == true
    }

    /// L'orario è della classe dello studente? Senza classe nota non si può dire il contrario.
    public static func matchesClass(_ timetable: Timetable, classDesc: String?) -> Bool {
        guard let classDesc, !classKey(classDesc).isEmpty else { return true }
        // Il nome dell'orario può essere la riga del PDF ("3BI" per "3B INFORMATICA"): vale la stessa regola dell'orario.
        return classKey(timetable.className) == classKey(classDesc)
            || ClassCode.accepts(label: timetable.className, classDesc: classDesc)
    }

    /// Orario utilizzabile per il monte ore: della classe giusta, 20…40 ore, non provvisorio sotto 30.
    public static func isUsable(_ timetable: Timetable, classDesc: String?) -> Bool {
        let weekly = timetable.weeklyHours
        guard matchesClass(timetable, classDesc: classDesc), validWeeklyHours.contains(weekly) else { return false }
        return !(timetable.isProvisional && weekly < provisionalMinimumWeeklyHours)
    }

    /// - Parameters:
    ///   - classDesc: classe dello studente da ClasseViva ("3B INFORMATICA").
    ///   - lastValid: ultimo valore valido salvato; vale solo per la stessa classe.
    ///   - manual: monte ore scritto a mano (ignorato se fuori da `validManualTotal`).
    public static func resolve(timetable: Timetable?, classDesc: String?, lastValid: Record?, manual: Int?) -> AnnualHours {
        var auto = automatic(timetable: timetable, classDesc: classDesc, lastValid: lastValid)
        if let manual, validManualTotal.contains(manual) {
            auto = AnnualHours(weeklyHours: auto.weeklyHours, religionWeeklyHours: auto.religionWeeklyHours,
                               source: .manual, manualTotal: manual, record: auto.record)
        }
        return auto
    }

    private static func automatic(timetable: Timetable?, classDesc: String?, lastValid: Record?) -> AnnualHours {
        if let timetable, isUsable(timetable, classDesc: classDesc) {
            let record = Record(className: classKey(classDesc ?? timetable.className), weeklyHours: timetable.weeklyHours,
                                religionWeeklyHours: timetable.religionWeeklyHours)
            return AnnualHours(weeklyHours: record.weeklyHours, religionWeeklyHours: record.religionWeeklyHours,
                               source: .timetable, record: record)
        }
        if let lastValid, validWeeklyHours.contains(lastValid.weeklyHours),
           classDesc.map({ classKey($0) == lastValid.className }) ?? true {
            return AnnualHours(weeklyHours: lastValid.weeklyHours, religionWeeklyHours: lastValid.religionWeeklyHours,
                               source: .timetable)
        }
        let weekly = isSecondYear(classDesc: classDesc) ? secondYearWeeklyHours : fallbackWeeklyHours
        return AnnualHours(weeklyHours: weekly, religionWeeklyHours: 1, source: .fallback)
    }
}
