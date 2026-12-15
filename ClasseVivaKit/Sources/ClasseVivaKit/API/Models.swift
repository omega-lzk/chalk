import Foundation

// Modelli che rispecchiano il JSON di ClasseViva. Quasi tutto è opzionale:
// l'API non è documentata e i campi mancano o cambiano tipo da scuola a scuola.

// MARK: - Login

struct LoginRequest: Encodable {
    let uid: String
    let pass: String

    enum CodingKeys: String, CodingKey { case ident, uid, pass }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeNil(forKey: .ident)
        try c.encode(uid, forKey: .uid)
        try c.encode(pass, forKey: .pass)
    }
}

public struct Session: Codable, Sendable, Equatable {
    public let ident: String
    public let token: String
    public let firstName: String?
    public let lastName: String?
    public let expire: String?

    /// "S1234567X" → "1234567"
    public var studentId: String { Self.studentId(from: ident) }

    public var expiresAt: Date? { CVDate.dateTime(expire) }

    public var displayName: String {
        [firstName, lastName].compactMap { $0?.capitalized }.joined(separator: " ")
    }

    public static func studentId(from ident: String) -> String {
        ident.filter(\.isNumber)
    }
}

// MARK: - Agenda

public struct AgendaEvent: Codable, Sendable, Hashable, Identifiable {
    public let evtId: Int
    public let evtCode: String
    public let evtDatetimeBegin: String
    public let evtDatetimeEnd: String?
    public let isFullDay: Bool?
    public let notes: String?
    public let authorName: String?
    public let classDesc: String?
    public let subjectId: Int?
    public let subjectDesc: String?

    public var id: Int { evtId }

    public var begin: Date? { CVDate.dateTime(evtDatetimeBegin) }
    public var end: Date? { CVDate.dateTime(evtDatetimeEnd) }

    /// Tipo di annotazione. ClasseViva usa quasi sempre AGNT ("annotazione del docente")
    /// anche per compiti e verifiche: si riconoscono dal testo.
    public enum Category: String, Sendable, CaseIterable, Codable {
        case test, homework, note
    }

    public var category: Category {
        if evtCode == "AGHW" { return .homework }
        let t = " " + text.lowercased() + " "
        let tests = ["verific", "compito in classe", "interrogazion", " test ", "test pratico", "prova scritta",
                     "prova orale", "prova pratica", "simulazione", "compito scritto"]
        if tests.contains(where: t.contains) { return .test }
        let homework = [" es ", " es.", " es:", "esercizi", "esercizio", " pag", " p. ", "leggere", "rispondere",
                        "svolgere", "studiare", "ripassare", "compito di", "compiti", "quaderno", "consegna",
                        "completare", "scrivere", "riassunto", "ricerca"]
        if homework.contains(where: t.contains) { return .homework }
        return .note
    }

    /// "COGNOME NOME" → "Cognome Nome"
    public var teacherName: String? {
        authorName?.nonEmpty?.localizedCapitalized
    }

    public var hasTime: Bool { isFullDay != true }

    public var text: String { notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    public var firstLine: String {
        text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
    }
}

struct AgendaEnvelope: Decodable { let agenda: [AgendaEvent] }

/// Un compito assegnato (`homeworks`): campi usati, il resto (messaggi, file, stato) si ignora.
struct HomeworkItem: Decodable {
    let evtId: Int
    /// Giorno di scadenza, "2026-12-01".
    let expiryDate: String?
    let homeworkDesc: String?
    let subjectDesc: String?
    let teacherName: String?

    /// Come evento dell'agenda di tutto il giorno, nel giorno di scadenza; nil senza una data valida.
    var agendaEvent: AgendaEvent? {
        guard let expiryDate, CVDate.day(expiryDate) != nil else { return nil }
        return AgendaEvent(evtId: evtId, evtCode: "AGHW", evtDatetimeBegin: expiryDate, evtDatetimeEnd: nil,
                           isFullDay: true, notes: homeworkDesc, authorName: teacherName, classDesc: nil,
                           subjectId: nil, subjectDesc: subjectDesc)
    }
}

struct HomeworksEnvelope: Decodable { let items: [HomeworkItem] }

// MARK: - Voti

public struct Grade: Codable, Sendable, Hashable, Identifiable {
    public let evtId: Int
    public let evtCode: String?
    public let evtDate: String
    public let subjectId: Int?
    public let subjectDesc: String?
    public let decimalValue: Double?
    public let displayValue: String?
    public let notesForFamily: String?
    public let color: String?
    public let canceled: Bool?
    public let periodPos: Int?
    public let periodDesc: String?
    public let componentDesc: String?
    public let weightFactor: Double?
    /// Il docente l'ha escluso dalla media (oltre ai voti blu).
    public let noAverage: Bool?

    public var id: Int { evtId }
    public var date: Date? { CVDate.day(evtDate) }
    public var subject: String { subjectDesc?.nonEmpty.map(SubjectNames.name(forClasseViva:)) ?? "Materia" }

    /// Un voto "conta" se ha un valore numerico, non è annullato e non è blu (non fa media).
    public var countsTowardAverage: Bool {
        decimalValue != nil && canceled != true && noAverage != true && color?.lowercased() != "blue"
    }
}

struct GradesEnvelope: Decodable { let grades: [Grade] }

public extension Array where Element == Grade {
    /// Media ponderata sui voti che fanno media; nil se non ce ne sono.
    /// Il peso arriva in percentuale (100 = peso pieno): un peso mancante vale come pieno.
    var average: Double? {
        let w = weightedGrades
        let total = w.weights.reduce(0, +)
        guard total > 0 else { return nil }
        return zip(w.values, w.weights).reduce(0) { $0 + $1.0 * $1.1 } / total
    }

    /// Voti che fanno media con i loro pesi, e il peso "pieno" nella stessa scala (100 o 1).
    internal var weightedGrades: (values: [Double], weights: [Double], full: Double) {
        let valid = filter(\.countsTowardAverage)
        let full = valid.contains { ($0.weightFactor ?? 0) > 1 } ? 100.0 : 1.0
        let weights = valid.map { ($0.weightFactor ?? 0) > 0 ? $0.weightFactor! : full }
        return (valid.map { $0.decimalValue ?? 0 }, weights, full)
    }

    /// Media generale come la calcola ClasseViva: la media delle medie delle materie
    /// (ogni materia pesa uguale, qualunque sia il numero dei suoi voti).
    var generalAverage: Double? {
        let bySubject = Dictionary(grouping: self) { SubjectNames.base($0.subject) }
        let averages = bySubject.values.compactMap(\.average)
        guard !averages.isEmpty else { return nil }
        return averages.reduce(0, +) / Double(averages.count)
    }
}

// MARK: - Assenze

public struct Absence: Codable, Sendable, Hashable, Identifiable {
    public let evtId: Int
    public let evtCode: String
    public let evtDate: String
    public let evtHPos: Int?
    public let evtValue: Int?
    public let isJustified: Bool?
    public let justifReasonDesc: String?
    /// Giustificazione inviata dal libretto web: 1 = in attesa che il docente la approvi.
    public let webJustifStatus: Int?

    public var id: Int { evtId }
    public var date: Date? { CVDate.day(evtDate) }

    /// Da giustificare e senza una richiesta già in attesa.
    public var needsJustification: Bool { isJustified == false && webJustifStatus != 1 }
    public var isJustificationPending: Bool { isJustified != true && webJustifStatus == 1 }

    public enum Kind: Sendable, CaseIterable { case absence, delay, shortDelay, exit, other }

    public var kind: Kind {
        switch evtCode {
        case "ABA0": .absence
        case "ABR0": .delay
        case "ABR1": .shortDelay
        case "ABU0": .exit
        default: .other
        }
    }
}

struct AbsencesEnvelope: Decodable { let events: [Absence] }

// MARK: - Lezioni

public struct Lesson: Codable, Sendable, Hashable, Identifiable {
    public let evtId: Int
    public let evtDate: String
    public let classDesc: String?
    public let evtCode: String?
    public let evtHPos: Int?
    public let evtDuration: Int?
    public let authorName: String?
    public let subjectId: Int?
    public let subjectDesc: String?
    public let lessonType: String?
    public let lessonArg: String?

    public var id: Int { evtId }
    public var subject: String { subjectDesc?.nonEmpty.map(SubjectNames.name(forClasseViva:)) ?? "Lezione" }
    public var date: Date? { CVDate.day(evtDate) }

    /// Ora firmata dall'insegnante di sostegno (tipo di lezione o materia "Sostegno").
    public var isSupport: Bool {
        [lessonType, subjectDesc].contains { $0?.localizedCaseInsensitiveContains("sostegno") == true }
    }
}

struct LessonsEnvelope: Decodable { let lessons: [Lesson] }

// MARK: - Bacheca

public struct Notice: Codable, Sendable, Hashable, Identifiable {
    public let pubId: Int
    public let pubDT: String?
    public var readStatus: Bool?
    public let evtCode: String
    public let cntTitle: String?
    public let cntCategory: String?
    public let cntHasAttach: Bool?
    public let cntValidFrom: String?
    public let cntValidTo: String?
    public let attachments: [Attachment]?
    /// Cosa chiede la comunicazione: presa visione, adesione, una risposta scritta, un file.
    public let needSign: Bool?
    public let needJoin: Bool?
    public let needReply: Bool?
    public let needFile: Bool?

    public struct Attachment: Codable, Sendable, Hashable, Identifiable {
        public let fileName: String?
        public let attachNum: Int
        public var id: Int { attachNum }
    }

    public var id: Int { pubId }
    public var date: Date? { CVDate.dateTime(pubDT) ?? CVDate.day(cntValidFrom) }
    public var title: String { cntTitle?.nonEmpty ?? "Comunicazione" }
    public var isRead: Bool { readStatus ?? false }

    /// Chiede presa visione o adesione (le due cose che si fanno dall'app).
    public var asksConfirmation: Bool { needSign == true || needJoin == true }
}

/// Cosa lo studente ha già risposto a una comunicazione: arriva solo aprendola (`noticeboard/read`).
public struct NoticeReply: Codable, Sendable, Hashable {
    public var replJoin: Bool?
    public var replText: String?
    public var replSign: Bool?

    enum CodingKeys: String, CodingKey { case replJoin, replText, replSign }

    public init(replJoin: Bool? = nil, replText: String? = nil, replSign: Bool? = nil) {
        self.replJoin = replJoin
        self.replText = replText
        self.replSign = replSign
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        replJoin = Self.flag(c, .replJoin)
        replSign = Self.flag(c, .replSign)
        replText = try? c.decodeIfPresent(String.self, forKey: .replText)
    }

    /// Il server manda booleani, ma a volte 0/1 o "0"/"1".
    private static func flag(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Bool? {
        if let value = try? c.decodeIfPresent(Bool.self, forKey: key) { return value }
        if let value = try? c.decodeIfPresent(Int.self, forKey: key) { return value != 0 }
        if let value = try? c.decodeIfPresent(String.self, forKey: key) { return value == "1" || value.lowercased() == "true" }
        return nil
    }
}

/// Una comunicazione aperta: il testo completo (spesso è tutto lì, senza allegati) e le risposte già date.
public struct NoticeContent: Sendable, Hashable {
    public var text: String?
    public var reply: NoticeReply

    public init(text: String? = nil, reply: NoticeReply = NoticeReply()) {
        self.text = text
        self.reply = reply
    }
}

struct NoticeReadEnvelope: Decodable {
    let item: Item?
    let reply: NoticeReply?

    struct Item: Decodable {
        let title: String?
        let text: String?
    }

    var content: NoticeContent {
        NoticeContent(text: NoticeText.plain(item?.text), reply: reply ?? NoticeReply())
    }
}

/// Il testo delle comunicazioni a volte arriva in HTML (`<p>`, `<br>`, `&agrave;`): diventa testo semplice.
public enum NoticeText {
    public static func plain(_ raw: String?) -> String? {
        guard var text = raw else { return nil }
        if text.contains("<") {
            text = text.replacingOccurrences(of: #"(?i)<br\s*/?>|</p\s*>|</div\s*>|</li\s*>"#, with: "\n",
                                             options: .regularExpression)
            text = text.replacingOccurrences(of: #"(?i)<li[^>]*>"#, with: "• ", options: .regularExpression)
            text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        }
        if text.contains("&") { text = decodeEntities(text) }
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
    }

    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "agrave": "à", "egrave": "è", "eacute": "é", "igrave": "ì", "ograve": "ò", "ugrave": "ù",
        "Agrave": "À", "Egrave": "È", "Eacute": "É", "Igrave": "Ì", "Ograve": "Ò", "Ugrave": "Ù",
        "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "ndash": "–", "mdash": "—", "hellip": "…",
        "euro": "€", "deg": "°",
    ]

    private static func decodeEntities(_ text: String) -> String {
        var result = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            result += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(10).firstIndex(of: ";") {
                let name = String(after[..<semi])
                var decoded: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    decoded = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    decoded = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else {
                    decoded = entities[name]
                }
                if let decoded {
                    result += decoded
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            result += "&"
            rest = after
        }
        return result + rest
    }
}

struct NoticeboardEnvelope: Decodable { let items: [Notice] }

// MARK: - Periodi e scheda

public struct Period: Codable, Sendable, Hashable, Identifiable {
    public let periodCode: String?
    public let periodPos: Int
    public let periodDesc: String?
    public let isFinal: Bool?
    public let dateStart: String?
    public let dateEnd: String?

    public var id: Int { periodPos }
    public var title: String { periodDesc?.nonEmpty?.localizedCapitalized ?? "Periodo \(periodPos)" }

    /// "PRIMO QUADRIMESTRE" → "1° quadrimestre", per i selettori stretti.
    public var shortTitle: String {
        let last = periodDesc?.split(separator: " ").last.map { $0.lowercased() } ?? "periodo"
        return "\(periodPos)° \(last)"
    }
}

struct PeriodsEnvelope: Decodable { let periods: [Period] }

public struct StudentCard: Codable, Sendable, Hashable {
    public let firstName: String?
    public let lastName: String?
    public let schName: String?
    public let schDedication: String?
    public let schCity: String?

    public var schoolDescription: String {
        [schName, schDedication].compactMap { $0?.nonEmpty?.localizedCapitalized }.joined(separator: " ")
    }
}

struct CardEnvelope: Decodable { let card: StudentCard }

// MARK: -

extension String {
    var nonEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
