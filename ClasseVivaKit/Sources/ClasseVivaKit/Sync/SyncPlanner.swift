import Foundation

public enum CalendarTarget: String, Sendable, CaseIterable {
    case agenda, homework
}

/// Un evento come dovrebbe apparire nel Calendario.
public struct CalendarItemSpec: Sendable, Equatable {
    /// "123" per l'agenda ClasseViva, "gc-456" per Classroom.
    public let key: String
    public let target: CalendarTarget
    public let title: String
    public let notes: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    /// Secondi rispetto all'inizio dell'evento (negativo = prima).
    public let alarmOffset: TimeInterval?

    public init(key: String, target: CalendarTarget, title: String, notes: String,
                start: Date, end: Date, isAllDay: Bool, alarmOffset: TimeInterval?) {
        self.key = key
        self.target = target
        self.title = title
        self.notes = notes
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.alarmOffset = alarmOffset
    }

    /// Firma del contenuto: se cambia, l'evento va aggiornato.
    public var contentHash: String {
        let raw = [target.rawValue, title, notes,
                   String(start.timeIntervalSince1970), String(end.timeIntervalSince1970),
                   String(isAllDay), alarmOffset.map { String($0) } ?? "-"].joined(separator: "\u{1F}")
        return Digest.sha256(Data(raw.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// L'URL dell'evento porta id e firma: così la sync non ha bisogno di un database
    /// e ritrova i propri eventi anche dopo una reinstallazione o su un altro Mac (iCloud).
    public var url: URL {
        var components = URLComponents()
        components.scheme = SyncMarker.scheme
        components.host = "evt"
        components.path = "/" + key
        components.queryItems = [URLQueryItem(name: "h", value: contentHash)]
        return components.url!
    }
}

public enum SyncMarker {
    public static let scheme = "classeviva"

    /// Estrae (chiave, hash) da un URL scritto da noi; nil per eventi creati dall'utente.
    public static func parse(_ url: URL?) -> (key: String, hash: String)? {
        guard let url, url.scheme == scheme, url.host() == "evt" else { return nil }
        let id = url.lastPathComponent
        guard !id.isEmpty, id != "/" else { return nil }
        let hash = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "h" }?.value ?? ""
        return (id, hash)
    }
}

/// Un evento già presente in uno dei nostri calendari.
public struct ExistingItem: Sendable, Equatable {
    public let identifier: String
    public let key: String
    public let hash: String
    public let target: CalendarTarget

    public init(identifier: String, key: String, hash: String, target: CalendarTarget) {
        self.identifier = identifier
        self.key = key
        self.hash = hash
        self.target = target
    }
}

public struct SyncOptions: Sendable, Equatable {
    public var includeHomework: Bool
    /// Ora del giorno prima in cui ricordare i compiti (nil = nessun avviso).
    public var homeworkReminderHour: Int?
    /// Minuti prima di verifiche/eventi con orario (nil = nessun avviso).
    public var eventReminderMinutes: Int?

    public init(includeHomework: Bool = true, homeworkReminderHour: Int? = 18, eventReminderMinutes: Int? = nil) {
        self.includeHomework = includeHomework
        self.homeworkReminderHour = homeworkReminderHour
        self.eventReminderMinutes = eventReminderMinutes
    }
}

public struct SyncPlan: Sendable, Equatable {
    public var create: [CalendarItemSpec] = []
    public var update: [(identifier: String, spec: CalendarItemSpec)] = []
    public var delete: [String] = []

    public var isEmpty: Bool { create.isEmpty && update.isEmpty && delete.isEmpty }

    public static func == (a: SyncPlan, b: SyncPlan) -> Bool {
        a.create == b.create && a.delete == b.delete
            && a.update.map(\.identifier) == b.update.map(\.identifier)
            && a.update.map(\.spec) == b.update.map(\.spec)
    }
}

public struct SyncReport: Sendable, Equatable {
    public var created = 0
    public var updated = 0
    public var deleted = 0
    public var date = Date.now

    public init() {}

    public var summary: String {
        if created + updated + deleted == 0 { return "Calendario già aggiornato" }
        return [created > 0 ? "\(created) aggiunti" : nil,
                updated > 0 ? "\(updated) aggiornati" : nil,
                deleted > 0 ? "\(deleted) rimossi" : nil].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Logica pura: da agenda + stato attuale del Calendario a una lista di operazioni.
public enum SyncPlanner {
    /// Tutta l'agenda ClasseViva va nel calendario Agenda; la materia, se nota, finisce nel titolo.
    public static func specs(from agenda: [AgendaEvent], options: SyncOptions,
                             subject: (AgendaEvent) -> String? = { _ in nil }) -> [CalendarItemSpec] {
        let cal = CVDate.calendar
        return agenda.compactMap { event -> CalendarItemSpec? in
            guard let begin = event.begin else { return nil }
            let end = event.end ?? begin
            let allDay = event.isFullDay == true || end <= begin
            let start = allDay ? cal.startOfDay(for: begin) : begin
            let finish = allDay ? cal.date(byAdding: .day, value: 1, to: start)! : end
            let icon = switch event.category { case .test: "📝"; case .homework: "📚"; case .note: "📌" }
            let label = subject(event) ?? event.teacherName ?? "ClasseViva"
            let alarm = allDay ? nil : options.eventReminderMinutes.map { -TimeInterval($0 * 60) }
            return CalendarItemSpec(
                key: String(event.evtId), target: .agenda,
                title: "\(icon) \(label): \(truncated(event.firstLine))",
                notes: notes(for: event),
                start: start, end: finish, isAllDay: allDay, alarmOffset: alarm)
        }
    }

    /// Compiti di Classroom nel calendario Compiti, nel giorno di consegna.
    public static func specs(from tasks: [ClassroomTask], options: SyncOptions) -> [CalendarItemSpec] {
        guard options.includeHomework else { return [] }
        let cal = CVDate.calendar
        return tasks.compactMap { task -> CalendarItemSpec? in
            guard let day = task.dueDay else { return nil }
            let alarm = task.isDone ? nil : options.homeworkReminderHour.map { -TimeInterval((24 - $0) * 3600) }
            var notes = [task.details ?? ""]
            if task.hasDueTime, let due = task.due {
                notes.append("Scadenza alle \(due.formatted(.dateTime.hour().minute().locale(Locale(identifier: "it_IT"))))")
            }
            if let link = task.link { notes.append(link.absoluteString) }
            notes.append("Da Google Classroom · \(task.courseName)")
            return CalendarItemSpec(
                key: "gc-\(task.id)", target: .homework,
                title: "\(task.isDone ? "✅" : "📚") \(task.subject): \(truncated(task.title))",
                notes: notes.filter { !$0.isEmpty }.joined(separator: "\n\n"),
                start: day, end: cal.date(byAdding: .day, value: 1, to: day)!,
                isAllDay: true, alarmOffset: alarm)
        }
    }

    public static func plan(desired: [CalendarItemSpec], existing: [ExistingItem]) -> SyncPlan {
        var plan = SyncPlan()
        var byKey: [String: ExistingItem] = [:]
        for item in existing {
            // Duplicati (es. due Mac che sincronizzano insieme): ne teniamo uno solo.
            if byKey[item.key] != nil { plan.delete.append(item.identifier) } else { byKey[item.key] = item }
        }
        for spec in desired {
            if let current = byKey.removeValue(forKey: spec.key) {
                if current.target != spec.target {
                    plan.delete.append(current.identifier)
                    plan.create.append(spec)
                } else if current.hash != spec.contentHash {
                    plan.update.append((current.identifier, spec))
                }
            } else {
                plan.create.append(spec)
            }
        }
        plan.delete.append(contentsOf: byKey.values.sorted { $0.key < $1.key }.map(\.identifier))
        return plan
    }

    private static func truncated(_ s: String, limit: Int = 90) -> String {
        s.count > limit ? String(s.prefix(limit - 1)) + "…" : s
    }

    private static func notes(for event: AgendaEvent) -> String {
        var lines = [event.text]
        if let author = event.authorName?.nonEmpty { lines.append("— \(author.localizedCapitalized)") }
        lines.append("Da ClasseViva")
        return lines.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}
