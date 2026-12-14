import Foundation

/// Quello che serve della API di Google Calendar. Dietro un protocollo, così la sincronizzazione
/// si prova con un finto client in memoria.
public protocol GoogleCalendarAPI: Sendable {
    /// Il calendario `knownID` se esiste ancora ed è nostro, altrimenti uno nostro con lo stesso titolo. Non crea mai nulla.
    func findCalendar(title: String, knownID: String?) async throws -> String?
    /// Come `findCalendar`; se non trova niente crea il calendario.
    func ensureCalendar(title: String, knownID: String?) async throws -> String
    func events(calendarID: String, window: DateInterval) async throws -> [GoogleEvent]
    func insert(_ body: GoogleEventBody, calendarID: String) async throws
    func patch(eventID: String, body: GoogleEventBody, calendarID: String) async throws
    func delete(eventID: String, calendarID: String) async throws
    func deleteCalendar(id: String) async throws
}

/// Errori del client di Google Calendar che non sono "accesso non valido".
public enum GoogleCalendarError: LocalizedError, Equatable {
    /// L'API di Calendar non è attivata nel progetto Google Cloud dell'utente.
    case apiNotEnabled

    public var errorDescription: String? {
        switch self {
        case .apiNotEnabled: "Attiva Google Calendar API nel progetto Google Cloud (Libreria › Google Calendar API)."
        }
    }
}

/// Client dell'API di Google Calendar v3. Rinnova da solo l'access token (come `ClassroomClient`).
public actor GoogleCalendarClient: GoogleCalendarAPI, GoogleTokenClient {
    private let clientID: String
    private let clientSecret: String?
    private var tokens: GoogleTokens
    /// Il rinnovo in corso: le richieste in parallelo ne aspettano uno solo.
    private var refreshing: Task<GoogleTokens, Error>?

    private static let base = "https://www.googleapis.com/calendar/v3/"
    private static let maxAttempts = 5
    private static let maxRetryAfter: TimeInterval = 60

    public init(clientID: String, clientSecret: String?, tokens: GoogleTokens) {
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.tokens = tokens
    }

    // MARK: Regole pure (provate nei test)

    /// 403 per limite di richieste o di quota: non vuol dire "non è tuo", si tratta come un errore.
    static func isLimit(status: Int, reason: String?) -> Bool {
        guard status == 403, let reason else { return false }
        return ["rateLimitExceeded", "userRateLimitExceeded", "quotaExceeded", "dailyLimitExceeded"].contains(reason)
    }

    /// Attesa in secondi prima di riprovare, o `nil` se non si deve riprovare.
    /// `attempt` parte da 0 (la prima richiesta appena fallita): si fa 1 richiesta + 5 nuovi tentativi,
    /// con attese di 1, 2, 4, 8, 16 secondi. `random` (0...1) aggiunge fino al 25% di attesa in più, così le
    /// richieste che hanno fallito insieme non ripartono insieme (nei test è 0). Se Google manda `Retry-After`
    /// si aspetta almeno quello (al massimo 60 secondi).
    static func retryDelay(status: Int, reason: String?, attempt: Int,
                           retryAfter: TimeInterval? = nil, random: Double = 0) -> TimeInterval? {
        guard attempt >= 0, attempt < maxAttempts else { return nil }
        let limited = [429, 500, 502, 503, 504].contains(status)
            || (isLimit(status: status, reason: reason) && reason != "quotaExceeded" && reason != "dailyLimitExceeded")
        guard limited else { return nil }
        let delay = pow(2, Double(attempt)) * (1 + 0.25 * min(max(random, 0), 1)) // 1, 2, 4, 8, 16 secondi
        guard let retryAfter, retryAfter > 0 else { return delay }
        return max(delay, min(retryAfter, maxRetryAfter))
    }

    /// `Retry-After` in secondi ("30"); le date HTTP non si usano.
    static func parseRetryAfter(_ value: String?) -> TimeInterval? {
        guard let value, let seconds = TimeInterval(value.trimmingCharacters(in: .whitespaces)),
              seconds.isFinite, seconds >= 0 else { return nil }
        return seconds
    }

    /// L'indirizzo della richiesta. I `+` (per esempio in un `pageToken`) vanno codificati `%2B`:
    /// altrimenti Google li legge come spazi (stesso rimedio di `GoogleOAuth.tokenRequest`).
    static func makeURL(_ path: String, query: [String: String]) -> URL {
        var components = URLComponents(string: base + path)!
        if !query.isEmpty {
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        return components.url!
    }

    /// 401 = accesso scaduto o revocato: l'app dice di collegarsi di nuovo.
    static func error(status: Int, message: String?) -> GoogleAuthError {
        status == 401 ? .notConnected : .http(status, message)
    }

    /// L'errore da mostrare per una risposta non riuscita: 403 `accessNotConfigured` = API non attivata nel progetto.
    static func failure(status: Int, reason: String?, message: String?) -> any Error {
        if status == 403, reason == "accessNotConfigured" { return GoogleCalendarError.apiNotEnabled }
        return error(status: status, message: message)
    }

    // MARK: Token

    /// Un rinnovo fallito non cambia `tokens`: il refresh token è quello usato.
    public func forgetRevokedSession() -> Bool {
        GoogleOAuth.forgetIfSameSession(usedRefreshToken: tokens.refreshToken)
    }

    private func accessToken() async throws -> String {
        // Un token salvato senza i permessi del Calendario (es. solo Classroom) conta come non collegato.
        guard tokens.has(.calendar) else { throw GoogleAuthError.notConnected }
        if tokens.expiresAt.timeIntervalSinceNow < 120 {
            let task: Task<GoogleTokens, Error>
            if let running = refreshing {
                task = running
            } else {
                task = Task { [tokens, clientID, clientSecret] in
                    let renewed = try await GoogleOAuth.refreshed(tokens, clientID: clientID, clientSecret: clientSecret)
                    // Solo se nel Portachiavi c'è ancora questa sessione (non dopo uno scollegamento o un nuovo accesso).
                    GoogleOAuth.storeIfSameSession(renewed, usedRefreshToken: tokens.refreshToken)
                    return renewed
                }
                refreshing = task
            }
            // Si azzera solo se è ancora il nostro rinnovo (un altro potrebbe averlo già sostituito).
            defer { if refreshing == task { refreshing = nil } }
            tokens = try await task.value
        }
        return tokens.accessToken
    }

    // MARK: Richieste

    private struct Failure: Decodable {
        struct Detail: Decodable { let reason: String? }
        struct Body: Decodable { let message: String?; let errors: [Detail]? }
        let error: Body?
    }

    private static func segment(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? id
    }

    /// Esegue la richiesta con i nuovi tentativi. Gli stati in `allowing` tornano senza errore.
    @discardableResult
    private func send(_ method: String, _ path: String, query: [String: String] = [:], body: Data? = nil,
                      allowing: Set<Int> = []) async throws -> (data: Data, status: Int) {
        let url = Self.makeURL(path, query: query)
        var attempt = 0
        while true {
            var request = URLRequest(url: url)
            request.httpMethod = method
            request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
            if let body {
                request.httpBody = body
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            if (200..<300).contains(status) { return (data, status) }

            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            let reason = failure?.error?.errors?.first?.reason
            // API non attivata: mai trattarla come "non trovato", anche se il 403 è tra gli stati ammessi.
            if status == 403, reason == "accessNotConfigured" {
                Log.write(.api, .error, "google calendar \(method) → 403: API non attivata nel progetto")
                throw Self.failure(status: status, reason: reason, message: failure?.error?.message)
            }
            if let delay = Self.retryDelay(
                status: status, reason: reason, attempt: attempt,
                retryAfter: Self.parseRetryAfter(http?.value(forHTTPHeaderField: "Retry-After")),
                random: Double.random(in: 0...1)) {
                attempt += 1
                Log.write(.api, .info, "google calendar \(method) → \(status), nuovo tentativo tra \(delay) s")
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                continue
            }
            // Un limite di richieste non è mai uno stato ammesso (per `isOurs` sarebbe "calendario non nostro").
            if !Self.isLimit(status: status, reason: reason), allowing.contains(status) { return (data, status) }
            Log.write(.api, .error, "google calendar \(method) → \(status): \(failure?.error?.message ?? "-")")
            throw Self.failure(status: status, reason: reason, message: failure?.error?.message)
        }
    }

    // MARK: JSON

    private struct CalendarInfo: Decodable { let id: String }

    private struct CalendarList: Decodable {
        struct Entry: Decodable { let id: String; let summary: String?; let accessRole: String?; let deleted: Bool? }
        let items: [Entry]?
        let nextPageToken: String?
    }

    private struct EventsPage: Decodable {
        let items: [GoogleEvent]?
        let nextPageToken: String?
    }

    /// RFC 3339 in UTC ("2026-09-01T00:00:00Z"), senza "+" da codificare nell'URL.
    private static func utc(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    // MARK: GoogleCalendarAPI

    /// Un calendario è nostro solo se `GET calendars/{id}` risponde 2xx. 403, 404 e 410 = non esiste o non è nostro
    /// (un 403 per limite di richieste no: quello è un errore, altrimenti se ne creerebbe un secondo):
    /// con `calendar.app.created` Google risponde 2xx solo per i calendari creati da questa app (con questo Client ID).
    private func isOurs(_ id: String) async throws -> Bool {
        let (data, status) = try await send("GET", "calendars/\(Self.segment(id))", allowing: [403, 404, 410])
        return (200..<300).contains(status) && (try? JSONDecoder().decode(CalendarInfo.self, from: data)) != nil
    }

    public func findCalendar(title: String, knownID: String?) async throws -> String? {
        if let knownID, try await isOurs(knownID) { return knownID }
        // L'elenco può contenere anche calendari non nostri (stesso nome, o creati con un altro Client ID):
        // ogni candidato si accetta solo dopo la conferma di `isOurs`.
        var pageToken: String?
        for _ in 0..<10 {
            var query = ["minAccessRole": "owner", "maxResults": "250"]
            if let pageToken { query["pageToken"] = pageToken }
            let page = try JSONDecoder().decode(CalendarList.self, from: try await send("GET", "users/me/calendarList", query: query).data)
            for entry in page.items ?? []
            where entry.summary == title && entry.deleted != true && (entry.accessRole ?? "owner") == "owner" && entry.id != knownID {
                if try await isOurs(entry.id) { return entry.id }
            }
            guard let next = page.nextPageToken, !next.isEmpty else { break }
            pageToken = next
        }
        return nil
    }

    public func ensureCalendar(title: String, knownID: String?) async throws -> String {
        if let found = try await findCalendar(title: title, knownID: knownID) { return found }
        let body = try JSONEncoder().encode(["summary": title, "timeZone": CVDate.timeZone.identifier])
        let created = try await send("POST", "calendars", body: body).data
        let info = try JSONDecoder().decode(CalendarInfo.self, from: created)
        Log.write(.sync, .info, "creato il calendario Google \(title)")
        return info.id
    }

    public func events(calendarID: String, window: DateInterval) async throws -> [GoogleEvent] {
        var result: [GoogleEvent] = []
        var pageToken: String?
        for _ in 0..<40 {
            var query = [
                "maxResults": "2500", "singleEvents": "true",
                "timeMin": Self.utc(window.start), "timeMax": Self.utc(window.end)
            ]
            if let pageToken { query["pageToken"] = pageToken }
            let data = try await send("GET", "calendars/\(Self.segment(calendarID))/events", query: query).data
            let page = try JSONDecoder().decode(EventsPage.self, from: data)
            result += page.items ?? []
            guard let next = page.nextPageToken, !next.isEmpty else { break }
            pageToken = next
        }
        return result
    }

    public func insert(_ body: GoogleEventBody, calendarID: String) async throws {
        try await send("POST", "calendars/\(Self.segment(calendarID))/events", body: JSONEncoder().encode(body))
    }

    /// Usa `PUT` (events.update) e non `PATCH`: con `PATCH` un avviso tolto o il passaggio da "tutto il giorno"
    /// a "con orario" resterebbero a metà, perché i campi assenti non si toccano. Le proprietà private si rimandano.
    public func patch(eventID: String, body: GoogleEventBody, calendarID: String) async throws {
        try await send("PUT", "calendars/\(Self.segment(calendarID))/events/\(Self.segment(eventID))",
                       body: JSONEncoder().encode(body))
    }

    /// Un evento già assente (404/410) non è un errore.
    public func delete(eventID: String, calendarID: String) async throws {
        try await send("DELETE", "calendars/\(Self.segment(calendarID))/events/\(Self.segment(eventID))", allowing: [404, 410])
    }

    public func deleteCalendar(id: String) async throws {
        try await send("DELETE", "calendars/\(Self.segment(id))", allowing: [404, 410])
    }
}
