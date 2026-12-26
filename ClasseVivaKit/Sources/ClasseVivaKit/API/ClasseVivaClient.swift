import Foundation

public enum ClasseVivaError: LocalizedError, Equatable, Sendable {
    case notLoggedIn
    case invalidCredentials
    case multipleProfiles
    case http(status: Int, message: String?)
    case decoding(String)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            "Sessione scaduta. Accedi di nuovo."
        case .invalidCredentials:
            "Codice utente o password non corretti."
        case .multipleProfiles:
            "Questo account ha più profili. Usa il codice personale dello studente (es. S1234567X)."
        case .http(let status, let message):
            if status == 400 || status == 403 {
                "ClasseViva ha rifiutato la richiesta (\(status)). Il servizio potrebbe aver cambiato qualcosa."
            } else {
                "Errore del server (\(status))\(message.map { ": \($0)" } ?? "")."
            }
        case .decoding(let what):
            "Risposta inattesa da ClasseViva (\(what))."
        case .network(let message):
            "Connessione non riuscita: \(message)"
        }
    }
}

/// Client dell'API REST di ClasseViva. Gestisce da solo il rinnovo del token.
public actor ClasseVivaClient {
    private let urlSession: URLSession
    private var credentials: Credentials?
    public private(set) var session: Session?
    private var loginTask: Task<Session, Error>?
    /// Attese prima di ripetere una lettura (GET) finita con un errore temporaneo del server; vuoto = nessun nuovo tentativo.
    private let retryDelays: [Duration]

    public init(urlSession: URLSession = .shared, retryDelays: [Duration] = []) {
        self.urlSession = urlSession
        self.retryDelays = retryDelays
    }

    // MARK: Autenticazione

    @discardableResult
    public func login(_ credentials: Credentials) async throws -> Session {
        self.credentials = credentials
        return try await relogin()
    }

    public func restore(credentials: Credentials, session: Session?) {
        self.credentials = credentials
        self.session = session
    }

    public func logout() {
        credentials = nil
        session = nil
        loginTask?.cancel()
        loginTask = nil
    }

    /// Un solo login alla volta, anche se più richieste trovano il token scaduto insieme.
    private func relogin() async throws -> Session {
        if let loginTask { return try await loginTask.value }
        guard let credentials else { throw ClasseVivaError.notLoggedIn }
        let urlSession = self.urlSession
        let task = Task { try await Self.performLogin(credentials, urlSession: urlSession) }
        loginTask = task
        // Dopo un `logout()` il login in corso non è più il nostro: non azzera quello nuovo né rimette la sessione.
        defer { if loginTask == task { loginTask = nil } }
        let session = try await task.value
        guard loginTask == task else { throw ClasseVivaError.notLoggedIn }
        self.session = session
        return session
    }

    private static func performLogin(_ credentials: Credentials, urlSession: URLSession) async throws -> Session {
        var request = baseRequest(path: "auth/login", method: "POST")
        request.httpBody = try JSONEncoder().encode(LoginRequest(uid: credentials.uid, pass: credentials.password))
        let (data, response) = try await send(request, urlSession: urlSession)
        Log.write(.api, .info, "login → \(response.statusCode)")
        switch response.statusCode {
        case 200..<300:
            if let session = try? JSONDecoder().decode(Session.self, from: data) { return session }
            if String(decoding: data, as: UTF8.self).contains("choices") { throw ClasseVivaError.multipleProfiles }
            throw ClasseVivaError.decoding("login")
        case 401, 422:
            throw ClasseVivaError.invalidCredentials
        default:
            throw ClasseVivaError.http(status: response.statusCode, message: serverMessage(data))
        }
    }

    private func validSession() async throws -> Session {
        if let session, let expiry = session.expiresAt,
           expiry.timeIntervalSinceNow > APIConstants.tokenRefreshMargin {
            return session
        }
        if let session, session.expiresAt == nil { return session }
        return try await relogin()
    }

    // MARK: Richieste

    private static func baseRequest(path: String, method: String = "GET") -> URLRequest {
        var request = URLRequest(url: APIConstants.baseURL.appending(path: path))
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(APIConstants.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(APIConstants.devApiKey, forHTTPHeaderField: "Z-Dev-Apikey")
        return request
    }

    private static func send(_ request: URLRequest, urlSession: URLSession) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ClasseVivaError.network("risposta non HTTP") }
            return (data, http)
        } catch let error as ClasseVivaError {
            throw error
        } catch {
            Log.write(.api, .error, "rete: \(error.localizedDescription)")
            throw ClasseVivaError.network(error.localizedDescription)
        }
    }

    private static func serverMessage(_ data: Data) -> String? {
        struct Body: Decodable { let message: String?; let info: String? }
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else { return nil }
        return body.info ?? body.message
    }

    /// Errori che di solito passano da soli: il server a volte risponde 500 a una richiesta a caso tra quelle in parallelo.
    private static let temporaryStatuses: Set<Int> = [500, 502, 503, 504]

    /// Chiamata autenticata sotto `students/{id}/`; al primo 401 rifà il login e riprova.
    /// Le GET si ripetono anche dopo un errore temporaneo del server (`retryDelays`); le POST mai, possono scrivere.
    /// Per le estensioni del client in altri file.
    func rawStudentData(_ path: String, method: String = "GET") async throws -> Data {
        try await studentData(path, method: method)
    }

    private func studentData(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        var session = try await validSession()
        var renewed = false
        var delays = method == "GET" ? retryDelays[...] : []
        while true {
            var request = Self.baseRequest(path: "students/\(session.studentId)/\(path)", method: method)
            request.setValue(session.token, forHTTPHeaderField: "Z-Auth-Token")
            request.httpBody = body
            let (data, response) = try await Self.send(request, urlSession: urlSession)
            switch response.statusCode {
            case 200..<300:
                Log.write(.api, .debug, "\(method) \(path) → \(response.statusCode) (\(data.count) byte)")
                Self.dump(data, path: path, contentType: response.value(forHTTPHeaderField: "Content-Type"))
                return data
            case 401 where !renewed:
                renewed = true
                Log.write(.api, .info, "\(path) → 401, rinnovo il token")
                session = try await relogin()
            case let status where Self.temporaryStatuses.contains(status) && !delays.isEmpty:
                Log.write(.api, .info, "\(method) \(path) → \(status), riprovo")
                try await Task.sleep(for: delays.removeFirst())
            default:
                let message = Self.serverMessage(data)
                Log.write(.api, .error, "\(method) \(path) → \(response.statusCode): \(message ?? "-")")
                throw ClasseVivaError.http(status: response.statusCode, message: message)
            }
        }
    }

    /// Con la variabile d'ambiente CLASSEVIVA_DUMP=1 salva le risposte grezze nella cache
    /// dell'app, per studiare il formato reale dei dati. Spento di default.
    private static let dumpDirectory: URL? = {
        guard ProcessInfo.processInfo.environment["CLASSEVIVA_DUMP"] != nil else { return nil }
        let dir = URL.cachesDirectory.appending(path: "ClasseViva/raw", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func dump(_ data: Data, path: String, contentType: String?) {
        guard let dir = dumpDirectory else { return }
        let ext = contentType?.contains("json") == true ? "json" : (contentType?.contains("pdf") == true ? "pdf" : "bin")
        let name = path.replacingOccurrences(of: "/", with: "_")
        try? data.write(to: dir.appending(path: "\(name).\(ext)"))
    }

    private func decode<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T {
        let data = try await studentData(path)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            Log.write(.api, .error, "decodifica \(path): \(String(describing: error))")
            throw ClasseVivaError.decoding(path.split(separator: "/").first.map(String.init) ?? path)
        }
    }

    // MARK: Endpoint

    public func agenda(from start: Date, to end: Date) async throws -> [AgendaEvent] {
        try await decode(AgendaEnvelope.self, "agenda/all/\(CVDate.compact(start))/\(CVDate.compact(end))").agenda
    }

    /// Compiti assegnati: `agenda/all` non li include, stanno in `homeworks`. Si restituiscono come eventi
    /// dell'agenda (giorno di scadenza) con scadenza dentro l'intervallo.
    public func homework(from start: Date, to end: Date) async throws -> [AgendaEvent] {
        try await decode(HomeworksEnvelope.self, "homeworks").items
            .compactMap(\.agendaEvent)
            .filter { event in event.begin.map { $0 >= start && $0 <= end } ?? false }
    }

    public func grades() async throws -> [Grade] {
        try await decode(GradesEnvelope.self, "grades").grades
    }

    public func absences() async throws -> [Absence] {
        try await decode(AbsencesEnvelope.self, "absences/details").events
    }

    public func lessons(on day: Date) async throws -> [Lesson] {
        try await decode(LessonsEnvelope.self, "lessons/\(CVDate.compact(day))").lessons
    }

    public func lessons(from start: Date, to end: Date) async throws -> [Lesson] {
        try await decode(LessonsEnvelope.self, "lessons/\(CVDate.compact(start))/\(CVDate.compact(end))").lessons
    }

    public func noticeboard() async throws -> [Notice] {
        try await decode(NoticeboardEnvelope.self, "noticeboard").items
    }

    public func periods() async throws -> [Period] {
        try await decode(PeriodsEnvelope.self, "periods").periods
    }

    public func card() async throws -> StudentCard {
        try await decode(CardEnvelope.self, "card").card
    }

    /// Il server risponde 404 "item must first be read" se la circolare non è stata aperta:
    /// si segna come letta prima di scaricare (il flag in cache può non essere aggiornato).
    public func attachment(of notice: Notice, number: Int) async throws -> Data {
        try? await markRead(notice)
        return try await studentData("noticeboard/attach/\(notice.evtCode)/\(notice.pubId)/\(number)")
    }

    public func markRead(_ notice: Notice) async throws {
        _ = try await reply(to: notice)
    }

    /// Apre la comunicazione (la segna come letta) e restituisce cosa è già stato risposto.
    public func reply(to notice: Notice) async throws -> NoticeReply {
        try await open(notice).reply
    }

    /// Apre la comunicazione (la segna come letta): testo completo e risposte già date.
    public func open(_ notice: Notice) async throws -> NoticeContent {
        let data = try await studentData("noticeboard/read/\(notice.evtCode)/\(notice.pubId)/101", method: "POST")
        return (try? JSONDecoder().decode(NoticeReadEnvelope.self, from: data))?.content ?? NoticeContent()
    }

    public enum NoticeAnswer: Sendable {
        /// Presa visione: `true` conferma, `false` rifiuta.
        case sign(Bool)
        case join
    }

    /// Conferma la presa visione o l'adesione, poi rilegge la risposta salvata dal server
    /// (come fa il sito: un'azione per chiamata, poi la stessa chiamata senza corpo).
    public func answer(_ notice: Notice, with answer: NoticeAnswer) async throws -> NoticeReply {
        let body: [String: Bool] = switch answer {
        case .sign(let accept): ["sign": accept]
        case .join: ["join": true]
        }
        _ = try await studentData("noticeboard/read/\(notice.evtCode)/\(notice.pubId)/101", method: "POST",
                                  body: try JSONEncoder().encode(body))
        return try await reply(to: notice)
    }
}
