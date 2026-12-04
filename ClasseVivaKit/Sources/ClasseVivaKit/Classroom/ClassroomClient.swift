import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Un compito di Google Classroom con lo stato della tua consegna.
public struct ClassroomTask: Codable, Sendable, Hashable, Identifiable {
    public enum State: String, Codable, Sendable {
        case new = "NEW", created = "CREATED", turnedIn = "TURNED_IN", returned = "RETURNED"
        case reclaimed = "RECLAIMED_BY_STUDENT", unknown = "SUBMISSION_STATE_UNSPECIFIED"
    }

    public let id: String
    public let courseId: String
    public let courseName: String
    public let title: String
    public let details: String?
    /// Scadenza nel fuso italiano. Se manca l'orario è la mezzanotte del giorno di consegna.
    public let due: Date?
    public let hasDueTime: Bool
    public let link: URL?
    public let state: State?
    public let late: Bool
    public let maxPoints: Double?
    public let grade: Double?

    public init(id: String, courseId: String, courseName: String, title: String, details: String?, due: Date?,
                hasDueTime: Bool, link: URL?, state: State?, late: Bool, maxPoints: Double?, grade: Double?) {
        self.id = id
        self.courseId = courseId
        self.courseName = courseName
        self.title = title
        self.details = details
        self.due = due
        self.hasDueTime = hasDueTime
        self.link = link
        self.state = state
        self.late = late
        self.maxPoints = maxPoints
        self.grade = grade
    }

    public var isDone: Bool { state == .turnedIn || state == .returned }
    public var isMissing: Bool { !isDone && (late || (due.map { $0 < .now } ?? false)) }

    /// Giorno di consegna (mezzanotte, ora italiana).
    public var dueDay: Date? { due.map { CVDate.calendar.startOfDay(for: $0) } }

    /// Materia ricavata dal nome del corso ("4C Informatica 2026/27" → "Informatica").
    public var subject: String {
        let name = courseName.lowercased()
        let known = ["Informatica", "Sistemi e reti", "Telecomunicazioni", "TPSIT", "Matematica", "Italiano",
                     "Storia", "Inglese", "Religione", "Scienze motorie", "Educazione civica"]
        if let hit = known.first(where: { name.contains($0.lowercased()) }) { return hit }
        if name.contains("letteratura") { return "Italiano" }
        if name.contains("english") { return "Inglese" }
        return courseName
    }
}

/// Client dell'API di Google Classroom (sola lettura). Rinnova da solo l'access token.
public actor ClassroomClient: GoogleTokenClient {
    private let clientID: String
    private let clientSecret: String?
    private var tokens: GoogleTokens

    public init(clientID: String, clientSecret: String? = nil, tokens: GoogleTokens) {
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.tokens = tokens
    }

    /// Un rinnovo fallito non cambia `tokens`: il refresh token è quello usato.
    public func forgetRevokedSession() -> Bool {
        GoogleOAuth.forgetIfSameSession(usedRefreshToken: tokens.refreshToken)
    }

    private func accessToken() async throws -> String {
        if tokens.expiresAt.timeIntervalSinceNow < 120 {
            let used = tokens.refreshToken
            tokens = try await GoogleOAuth.refreshed(tokens, clientID: clientID, clientSecret: clientSecret)
            // Solo se nel Portachiavi c'è ancora questa sessione (non dopo uno scollegamento o un nuovo accesso).
            GoogleOAuth.storeIfSameSession(tokens, usedRefreshToken: used)
        }
        return tokens.accessToken
    }

    private func get<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String] = [:]) async throws -> T {
        var components = URLComponents(string: "https://classroom.googleapis.com/v1/\(path)")!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(APIFailure.self, from: data))?.error?.message
            Log.write(.api, .error, "classroom \(path) → \(status): \(message ?? "-")")
            throw GoogleAuthError.http(status, message)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Tutte le pagine di un elenco.
    private func all<T: Decodable & Sendable>(_ path: String, key: KeyPath<Page<T>, [T]?>, query: [String: String] = [:],
                                              maxPages: Int = 5) async throws -> [T] {
        var items: [T] = []
        var token: String?
        for _ in 0..<maxPages {
            var q = query
            q["pageSize"] = "100"
            if let token { q["pageToken"] = token }
            let page = try await get(Page<T>.self, path, query: q)
            items += page[keyPath: key] ?? []
            guard let next = page.nextPageToken, !next.isEmpty else { break }
            token = next
        }
        return items
    }

    /// Compiti con scadenza da `since` in poi (più tutti quelli senza scadenza non consegnati).
    public func tasks(since: Date) async throws -> [ClassroomTask] {
        let courses: [Course] = try await all("courses", key: \.courses, query: ["studentId": "me", "courseStates": "ACTIVE"])
        return try await withThrowingTaskGroup(of: [ClassroomTask].self) { group in
            for course in courses {
                group.addTask { try await self.tasks(in: course, since: since) }
            }
            var result: [ClassroomTask] = []
            for try await batch in group { result += batch }
            return result.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        }
    }

    private func tasks(in course: Course, since: Date) async throws -> [ClassroomTask] {
        async let work: [CourseWork] = all("courses/\(course.id)/courseWork", key: \.courseWork,
                                           query: ["orderBy": "dueDate desc"], maxPages: 3)
        async let submissions: [Submission] = all("courses/\(course.id)/courseWork/-/studentSubmissions",
                                                  key: \.studentSubmissions, query: ["userId": "me"], maxPages: 3)
        let byWork = Dictionary(try await submissions.map { ($0.courseWorkId, $0) }, uniquingKeysWith: { a, _ in a })
        return try await work.compactMap { item -> ClassroomTask? in
            let due = item.dueDateValue
            let submission = byWork[item.id]
            if let due, due < since { return nil }
            if due == nil, submission?.state == "TURNED_IN" || submission?.state == "RETURNED" { return nil }
            return ClassroomTask(
                id: item.id, courseId: course.id, courseName: course.name,
                title: item.title ?? "Compito", details: item.description,
                due: due, hasDueTime: item.dueTime?.hours != nil,
                link: item.alternateLink.flatMap(URL.init(string:)),
                state: submission.flatMap { ClassroomTask.State(rawValue: $0.state ?? "") },
                late: submission?.late ?? false,
                maxPoints: item.maxPoints, grade: submission?.assignedGrade)
        }
    }

    // MARK: JSON

    struct APIFailure: Decodable { struct Body: Decodable { let message: String? }; let error: Body? }

    struct Page<T: Decodable & Sendable>: Decodable, Sendable {
        let courses: [T]?
        let courseWork: [T]?
        let studentSubmissions: [T]?
        let nextPageToken: String?
    }

    struct Course: Decodable, Sendable { let id: String; let name: String }

    struct DateParts: Decodable, Sendable { let year: Int?; let month: Int?; let day: Int? }
    struct TimeParts: Decodable, Sendable { let hours: Int?; let minutes: Int? }

    struct CourseWork: Decodable, Sendable {
        let id: String
        let title: String?
        let description: String?
        let dueDate: DateParts?
        let dueTime: TimeParts?
        let alternateLink: String?
        let maxPoints: Double?

        /// Classroom esprime la scadenza in UTC.
        var dueDateValue: Date? {
            guard let d = dueDate, let y = d.year, let m = d.month, let day = d.day else { return nil }
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC")!
            if let t = dueTime, t.hours != nil || t.minutes != nil {
                return utc.date(from: DateComponents(year: y, month: m, day: day, hour: t.hours ?? 0, minute: t.minutes ?? 0))
            }
            return CVDate.calendar.date(from: DateComponents(year: y, month: m, day: day))
        }
    }

    struct Submission: Decodable, Sendable {
        let courseWorkId: String
        let state: String?
        let late: Bool?
        let assignedGrade: Double?
    }
}
