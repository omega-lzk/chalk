import Foundation

/// Quali notifiche vuole lo studente: un interruttore per tipo, tutti accesi di default.
public struct NotificationPrefs: Sendable, Equatable {
    public var grades: Bool
    public var notes: Bool
    public var notices: Bool
    public var tests: Bool
    /// Niente valore del voto né tipo e docente della nota: si leggono anche a schermo bloccato.
    public var hideDetails: Bool

    public init(grades: Bool = true, notes: Bool = true, notices: Bool = true, tests: Bool = true, hideDetails: Bool = false) {
        self.grades = grades
        self.notes = notes
        self.notices = notices
        self.tests = tests
        self.hideDetails = hideDetails
    }
}

/// Una notifica da mostrare subito. Senza `body` il testo intero sta nel titolo.
public struct LocalAlert: Sendable, Hashable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case grade, note, notice, test
    }

    public let id: String
    public let kind: Kind
    public let title: String
    public let body: String?

    public init(id: String, kind: Kind, title: String, body: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
    }
}

/// Promemoria di una verifica, alle 18 del giorno prima: si programma con un orario fisso,
/// così arriva anche se iOS non risveglia l'app.
public struct TestReminder: Sendable, Hashable, Identifiable {
    /// "test-2026-11-30"
    public let id: String
    /// Il giorno della verifica (mezzanotte).
    public let day: Date
    public let fireDate: Date
    public let title: String

    public init(id: String, day: Date, fireDate: Date, title: String) {
        self.id = id
        self.day = day
        self.fireDate = fireDate
        self.title = title
    }
}

/// Le novità di un aggiornamento e il registro con tutto segnato come visto.
public struct NotificationNews: Sendable, Equatable {
    public let alerts: [LocalAlert]
    public let ledger: NotificationLedger
}

/// Decide cosa notificare confrontando lo snapshot appena scaricato con il registro di ciò che è già stato visto.
public enum NotificationPlanner {
    /// Oltre questo numero di novità dello stesso tipo arriva un solo riassunto ("4 nuovi voti").
    public static let maxSingleAlerts = 3
    public static let testIDPrefix = "test-"
    public static let testReminderHour = 18

    // MARK: Voti, note, circolari

    /// Registro non inizializzato: segna tutto come visto, senza avvisi. Tipo spento: segnato come visto, senza avviso.
    public static func news(snapshot: Snapshot, ledger: NotificationLedger, prefs: NotificationPrefs) -> NotificationNews {
        var ledger = ledger
        let newGrades = snapshot.grades.filter { !ledger.seenGrades.contains($0.evtId) }
        let newNotes = snapshot.notes.filter { !ledger.seenNotes.contains(NotificationLedger.key(for: $0)) }
        let newNotices = snapshot.notices.filter { !ledger.seenNotices.contains($0.pubId) }

        ledger.seenGrades.formUnion(newGrades.map(\.evtId))
        ledger.seenNotes.formUnion(newNotes.map(NotificationLedger.key(for:)))
        ledger.seenNotices.formUnion(newNotices.map(\.pubId))

        guard ledger.isSeeded else {
            ledger.isSeeded = true
            return NotificationNews(alerts: [], ledger: ledger)
        }

        var alerts: [LocalAlert] = []
        if prefs.grades { alerts += gradeAlerts(newGrades, hideValue: prefs.hideDetails) }
        if prefs.notes { alerts += noteAlerts(newNotes.filter { !$0.isRead }, hideKind: prefs.hideDetails) }
        if prefs.notices { alerts += noticeAlerts(newNotices.filter { !$0.isRead }) }
        return NotificationNews(alerts: alerts, ledger: ledger)
    }

    /// Senza voti annullati e senza Religione (si valuta con un giudizio ed è esclusa da tutta l'app).
    /// `hideValue`: solo la materia, senza il voto.
    static func gradeAlerts(_ grades: [Grade], hideValue: Bool = false) -> [LocalAlert] {
        let grades = grades
            .filter { $0.canceled != true && !SubjectNames.isReligion($0.subject) }
            .sorted { ($0.date ?? .distantPast, $0.evtId) < ($1.date ?? .distantPast, $1.evtId) }
        guard !grades.isEmpty else { return [] }
        if grades.count > maxSingleAlerts {
            return [LocalAlert(id: "grades-\(grades.map(\.evtId).max() ?? 0)", kind: .grade,
                               title: "\(grades.count) nuovi voti", body: uniqueList(grades.map(\.subject)))]
        }
        return grades.map { grade in
            let shown = hideValue ? nil : value(of: grade)
            let title = shown.map { "Nuovo voto in \(grade.subject): \($0)" } ?? "Nuovo voto in \(grade.subject)"
            return LocalAlert(id: "grade-\(grade.evtId)", kind: .grade, title: title)
        }
    }

    /// Solo il tipo e il docente: il testo arriva aprendo la nota, che così risulterebbe letta.
    /// `hideKind`: solo "Nuova nota", senza il tipo (disciplinare, richiamo…) né il docente.
    static func noteAlerts(_ notes: [DisciplinaryNote], hideKind: Bool = false) -> [LocalAlert] {
        guard !notes.isEmpty else { return [] }
        if notes.count > maxSingleAlerts {
            return [LocalAlert(id: "notes-\(notes.map(\.evtId).max() ?? 0)", kind: .note, title: "\(notes.count) nuove note")]
        }
        return notes.map { note in
            hideKind
                ? LocalAlert(id: "note-\(NotificationLedger.key(for: note))", kind: .note, title: "Nuova nota")
                : LocalAlert(id: "note-\(NotificationLedger.key(for: note))", kind: .note, title: title(of: note), body: note.teacherName)
        }
    }

    static func noticeAlerts(_ notices: [Notice]) -> [LocalAlert] {
        guard !notices.isEmpty else { return [] }
        if notices.count > maxSingleAlerts {
            return [LocalAlert(id: "notices-\(notices.map(\.pubId).max() ?? 0)", kind: .notice,
                               title: "\(notices.count) nuove circolari")]
        }
        return notices.map { LocalAlert(id: "notice-\($0.pubId)", kind: .notice, title: "Nuova circolare", body: $0.title) }
    }

    static func title(of note: DisciplinaryNote) -> String {
        switch note.kind {
        case .teacher: "Nuova annotazione"
        case .disciplinary: "Nuova nota disciplinare"
        case .warning: "Nuovo richiamo"
        case .sanction: "Nuova sanzione"
        case nil: "Nuova nota"
        }
    }

    /// Il voto come lo scrive il registro ("7½", "6-"); altrimenti dal valore numerico.
    static func value(of grade: Grade) -> String? {
        if let display = grade.displayValue?.nonEmpty { return display }
        guard let value = grade.decimalValue else { return nil }
        let whole = value.rounded(.down)
        let fraction = value - whole
        if fraction < 0.01 { return "\(Int(whole))" }
        if abs(fraction - 0.5) < 0.01 { return "\(Int(whole))½" }
        return value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "it_IT")))
    }

    private static func uniqueList(_ items: [String]) -> String {
        var seen: Set<String> = []
        return items.filter { seen.insert($0).inserted }.joined(separator: ", ")
    }

    // MARK: Verifiche

    /// Verifiche dei prossimi 7 giorni: una notifica per giorno alle 18 del giorno prima, senza quelle già passate.
    /// `subject` ricava la materia (nell'agenda di solito manca); senza, si usa quella del registro.
    public static func testReminders(agenda: [AgendaEvent], prefs: NotificationPrefs, now: Date,
                                     calendar: Calendar = CVDate.calendar,
                                     subject: ((AgendaEvent) -> String?)? = nil) -> [TestReminder] {
        guard prefs.tests else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let limit = calendar.date(byAdding: .day, value: 8, to: today) else { return [] }

        var byDay: [Date: [AgendaEvent]] = [:]
        for event in agenda where event.category == .test {
            guard let begin = event.begin, begin >= today, begin < limit else { continue }
            byDay[calendar.startOfDay(for: begin), default: []].append(event)
        }

        return byDay.compactMap { entry -> TestReminder? in
            let (day, events) = entry
            guard let eve = calendar.date(byAdding: .day, value: -1, to: day),
                  let fire = calendar.date(bySettingHour: testReminderHour, minute: 0, second: 0, of: eve),
                  fire > now else { return nil }
            let sorted = events.sorted { ($0.begin ?? .distantPast, $0.evtId) < ($1.begin ?? .distantPast, $1.evtId) }
            let names = sorted.compactMap { event in
                subject?(event) ?? event.subjectDesc?.nonEmpty.map(SubjectNames.name(forClasseViva:))
            }
            return TestReminder(id: testIdentifier(for: day, calendar: calendar), day: day, fireDate: fire,
                                title: testTitle(subjects: names, count: sorted.count))
        }
        .sorted { $0.fireDate < $1.fireDate }
    }

    /// "Domani: verifica di Matematica" · "Domani: verifiche di Matematica, Inglese" · "Domani: 2 verifiche".
    static func testTitle(subjects: [String], count: Int) -> String {
        var seen: Set<String> = []
        let names = subjects.filter { seen.insert($0).inserted }
        switch names.count {
        case 0: return count > 1 ? "Domani: \(count) verifiche" : "Domani: verifica"
        case 1: return "Domani: verifica di \(names[0])"
        default: return "Domani: verifiche di \(names.joined(separator: ", "))"
        }
    }

    /// "test-2026-11-30"
    public static func testIdentifier(for day: Date, calendar: Calendar = CVDate.calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return testIDPrefix + String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Il giorno della verifica da "test-2026-11-30" (per aprire la pagina giusta al tocco).
    public static func testDay(fromIdentifier identifier: String, calendar: Calendar = CVDate.calendar) -> Date? {
        guard identifier.hasPrefix(testIDPrefix) else { return nil }
        let parts = identifier.dropFirst(testIDPrefix.count).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
