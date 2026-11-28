import Foundation

/// Com'è andata l'ultima ricerca dell'orario in bacheca.
public enum TimetableStatus: Codable, Sendable, Equatable {
    case ok
    /// Nessuna circolare d'orario in bacheca.
    case noNotice
    /// La classe non c'è in nessun PDF: `labels` sono le classi del PDF più recente.
    case classNotFound(code: String, labels: [String])
    /// La classe corrisponde a più righe del PDF.
    case ambiguous(labels: [String])
    /// Ci sono circolari, ma nessun PDF con una griglia leggibile.
    case unreadable

    /// Per i log: il caso, senza classe né etichette.
    public var logLabel: String {
        switch self {
        case .ok: "ok"
        case .noNotice: "nessuna circolare"
        case .classNotFound: "classe non trovata"
        case .ambiguous: "classe ambigua"
        case .unreadable: "PDF illeggibile"
        }
    }

    /// Lo studente deve scegliere la sua riga nel PDF.
    public var needsChoice: Bool {
        switch self {
        case .classNotFound(_, let labels): !labels.isEmpty
        case .ambiguous: true
        default: false
        }
    }

    /// Etichette fra cui scegliere.
    public var labels: [String] {
        switch self {
        case .classNotFound(_, let labels), .ambiguous(let labels): labels
        default: []
        }
    }
}

/// Riga del PDF scelta a mano, valida solo per la classe con cui è stata scelta: al cambio d'anno (o di classe)
/// si cancella e si torna all'abbinamento automatico.
public struct TimetableClassChoice: Codable, Sendable, Equatable {
    public let label: String
    public let classDesc: String

    public init(label: String, classDesc: String) {
        self.label = label
        self.classDesc = classDesc
    }

    public func applies(to classDesc: String) -> Bool {
        Self.key(self.classDesc) == Self.key(classDesc)
    }

    /// La scelta se vale ancora per `classDesc`, altrimenti `nil` (va cancellata). Senza classe nota la si tiene.
    public static func validated(_ choice: TimetableClassChoice?, for classDesc: String?) -> TimetableClassChoice? {
        guard let choice else { return nil }
        guard let classDesc else { return choice }
        return choice.applies(to: classDesc) ? choice : nil
    }

    private static func key(_ text: String) -> String { ClassCode.normalize(text) }
}

extension Timetable {
    /// L'orario salvato è ancora quello della classe attuale (o della riga scelta a mano per questa classe)?
    public func belongs(to classDesc: String, choice: TimetableClassChoice?) -> Bool {
        if let choice, choice.applies(to: classDesc),
           ClassCode.normalize(choice.label) == ClassCode.normalize(className) { return true }
        return ClassCode.accepts(label: className, classDesc: classDesc)
    }
}

/// Ricerca della classe nei PDF candidati (vedi `TimetableSource.candidates`), uno alla volta, dal più recente.
/// Chi scarica passa ogni documento letto a `consider`, finché non restituisce `true`.
public struct TimetableSearch: Sendable {
    public let classDesc: String
    public let choice: String?
    public private(set) var timetable: Timetable?
    /// Etichette del primo PDF con una griglia (quelle da proporre se la classe non si trova).
    public private(set) var labels: [String] = []
    private var ambiguous: [String]?
    private var considered = 0

    public init(classDesc: String, choice: String?) {
        self.classDesc = classDesc
        self.choice = choice
    }

    /// `document` è `nil` se l'allegato non era un PDF leggibile. `true` = ricerca finita.
    public mutating func consider(_ document: TimetableDocument?) -> Bool {
        considered += 1
        guard let document, document.hasGrid else { return false }
        if labels.isEmpty { labels = document.labels }
        switch document.lookup(classDesc: classDesc, choice: choice) {
        case .found(let found):
            timetable = found
            labels = document.labels
            return true
        case .ambiguous(let candidates):
            // La classe c'è ma divisa in più righe: non si cerca in PDF più vecchi.
            ambiguous = candidates
            labels = document.labels
            return true
        case .notFound:
            return false
        }
    }

    public var status: TimetableStatus {
        if timetable != nil { return .ok }
        if let ambiguous { return .ambiguous(labels: ambiguous) }
        if !labels.isEmpty { return .classNotFound(code: TimetableParser.classCode(from: classDesc), labels: labels) }
        return considered == 0 ? .noNotice : .unreadable
    }
}
