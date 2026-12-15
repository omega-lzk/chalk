import Foundation

/// Tutto ciò che l'app mostra, salvato su disco per aprirsi subito anche offline.
public struct Snapshot: Codable, Sendable, Equatable {
    public var studentName: String?
    public var card: StudentCard?
    public var agenda: [AgendaEvent] = []
    public var grades: [Grade] = []
    public var absences: [Absence] = []
    /// Lezioni firmate dall'inizio dell'anno: servono per ore di assenza e materie dei docenti.
    public var yearLessons: [Lesson] = []
    public var notices: [Notice] = []
    /// Risposte già date alle comunicazioni che chiedono presa visione o adesione, per `pubId`.
    public var noticeReplies: [Int: NoticeReply] = [:]
    /// Testo completo delle comunicazioni già aperte, per `pubId` (arriva solo aprendole).
    public var noticeTexts: [Int: String] = [:]
    public var periods: [Period] = []
    public var notes: [DisciplinaryNote] = []
    public var documents: [SchoolDocument] = []
    public var schoolReports: [SchoolReport] = []
    public var timetable: Timetable?
    /// Esito dell'ultima ricerca dell'orario (`nil` = mai cercato) ed etichette delle classi del PDF usato.
    public var timetableStatus: TimetableStatus?
    public var timetableLabels: [String] = []
    public var classroom: [ClassroomTask] = []
    public var classroomUpdatedAt: Date?
    /// Ultimo totale ufficiale di ore di assenza letto dal registro web (mai una stima).
    public var officialAbsenceHours: OfficialAbsenceHours?
    public var updatedAt: Date?

    public init() {}

    /// Ogni campo è facoltativo: una cache scritta da una versione precedente resta leggibile.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        studentName = try? c.decodeIfPresent(String.self, forKey: .studentName)
        card = try? c.decodeIfPresent(StudentCard.self, forKey: .card)
        agenda = (try? c.decodeIfPresent([AgendaEvent].self, forKey: .agenda)) ?? []
        grades = (try? c.decodeIfPresent([Grade].self, forKey: .grades)) ?? []
        absences = (try? c.decodeIfPresent([Absence].self, forKey: .absences)) ?? []
        yearLessons = (try? c.decodeIfPresent([Lesson].self, forKey: .yearLessons)) ?? []
        notices = (try? c.decodeIfPresent([Notice].self, forKey: .notices)) ?? []
        noticeReplies = (try? c.decodeIfPresent([Int: NoticeReply].self, forKey: .noticeReplies)) ?? [:]
        noticeTexts = (try? c.decodeIfPresent([Int: String].self, forKey: .noticeTexts)) ?? [:]
        periods = (try? c.decodeIfPresent([Period].self, forKey: .periods)) ?? []
        notes = (try? c.decodeIfPresent([DisciplinaryNote].self, forKey: .notes)) ?? []
        documents = (try? c.decodeIfPresent([SchoolDocument].self, forKey: .documents)) ?? []
        schoolReports = (try? c.decodeIfPresent([SchoolReport].self, forKey: .schoolReports)) ?? []
        timetable = try? c.decodeIfPresent(Timetable.self, forKey: .timetable)
        timetableStatus = try? c.decodeIfPresent(TimetableStatus.self, forKey: .timetableStatus)
        timetableLabels = (try? c.decodeIfPresent([String].self, forKey: .timetableLabels)) ?? []
        classroom = (try? c.decodeIfPresent([ClassroomTask].self, forKey: .classroom)) ?? []
        classroomUpdatedAt = try? c.decodeIfPresent(Date.self, forKey: .classroomUpdatedAt)
        officialAbsenceHours = try? c.decodeIfPresent(OfficialAbsenceHours.self, forKey: .officialAbsenceHours)
        updatedAt = try? c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    /// "3B INFORMATICA", dall'agenda o dalle lezioni.
    public var classDesc: String? {
        agenda.lazy.compactMap(\.classDesc).first ?? yearLessons.lazy.compactMap(\.classDesc).first
    }
}

public enum SnapshotStore {
    private static var url: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "ClasseViva", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "snapshot.json")
    }

    public static func load() -> Snapshot {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return Snapshot() }
        return snapshot
    }

    /// Leggibile anche a telefono bloccato (dopo il primo sblocco): serve all'aggiornamento in background.
    public static func save(_ snapshot: Snapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public static func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Scrive lo snapshot su disco fuori dal thread principale, una scrittura alla volta.
public actor SnapshotWriter {
    public init() {}

    public func save(_ snapshot: Snapshot) {
        SnapshotStore.save(snapshot)
    }
}
