import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Libretto web: le giustificazioni online di assenze, ritardi e uscite (genitori e studenti maggiorenni).
// Non è nell'API "app" (/rest/v1, token): vive nell'API del sito (/rest/w1) e vuole i cookie del login web.
// Formato ricostruito dalla documentazione non ufficiale (open-viva/endpoints e derivati): la decodifica
// è volutamente tollerante e con CLASSEVIVA_DUMP=1 le risposte grezze finiscono nella cache, per verificarle.

/// Che cosa si giustifica: è il campo `evtType` della richiesta.
public enum JustificationKind: Int, Codable, Sendable, CaseIterable {
    case absence = 0, delay = 1, exit = 2

    public init?(_ kind: Absence.Kind) {
        switch kind {
        case .absence: self = .absence
        case .delay, .shortDelay: self = .delay
        case .exit: self = .exit
        case .other: return nil
        }
    }
}

/// Una causale ammessa dalla scuola (es. "A" Motivi di salute, "B" Motivi di famiglia).
public struct LibrettoCausal: Codable, Sendable, Hashable, Identifiable {
    public let code: String
    public let usercode: String?
    public let shortdesc: String?
    public let longdesc: String?

    public var id: String { code }
    public var title: String { longdesc?.nonEmpty ?? shortdesc?.nonEmpty ?? code }

    public init(code: String, usercode: String? = nil, shortdesc: String? = nil, longdesc: String? = nil) {
        self.code = code
        self.usercode = usercode
        self.shortdesc = shortdesc
        self.longdesc = longdesc
    }
}

/// Voci aggiuntive che la scuola può chiedere di spuntare (es. "Allego certificato").
public struct LibrettoOtherInfo: Codable, Sendable, Hashable, Identifiable {
    public let id: Int
    public let desc: String?

    public init(id: Int, desc: String?) {
        self.id = id
        self.desc = desc
    }
}

/// `GET absences/librettowebconf`: che cosa la scuola permette di giustificare e con quali causali.
public struct LibrettoConfig: Decodable, Sendable, Equatable {
    public var isEnabled: Bool
    public var allowed: [JustificationKind: Bool]
    public var autoApprove: [JustificationKind: Bool]
    public var maxDaysFuture: Int?
    public var maxPeriodDays: Int
    public var causals: [LibrettoCausal]
    public var otherInfo: [LibrettoOtherInfo]

    public init(isEnabled: Bool = true, allowed: [JustificationKind: Bool] = [.absence: true, .delay: true, .exit: true],
                autoApprove: [JustificationKind: Bool] = [:], maxDaysFuture: Int? = nil, maxPeriodDays: Int = 15,
                causals: [LibrettoCausal], otherInfo: [LibrettoOtherInfo] = []) {
        self.isEnabled = isEnabled
        self.allowed = allowed
        self.autoApprove = autoApprove
        self.maxDaysFuture = maxDaysFuture
        self.maxPeriodDays = maxPeriodDays
        self.causals = causals
        self.otherInfo = otherInfo
    }

    public func allows(_ kind: JustificationKind) -> Bool { isEnabled && allowed[kind] != false }

    private enum Keys: String, CodingKey {
        case params, enableJustM, enableJustA, enableJustR, enableJustU, autoApproveA, autoApproveR, autoApproveU
        case maxDaysFuture, maxPeriodDays, causals, otherInfo
    }

    public init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: Keys.self)
        // I campi possono stare in cima o dentro `params[0]`; le causali in cima o lì dentro.
        var params: KeyedDecodingContainer<Keys>?
        if var list = try? root.nestedUnkeyedContainer(forKey: .params), !list.isAtEnd {
            params = try? list.nestedContainer(keyedBy: Keys.self)
        }
        func bool(_ key: Keys) -> Bool? { params?.flexibleBool(key) ?? root.flexibleBool(key) }
        func int(_ key: Keys) -> Int? { params?.flexibleInt(key) ?? root.flexibleInt(key) }

        isEnabled = bool(.enableJustM) ?? true
        allowed = [.absence: bool(.enableJustA) ?? true, .delay: bool(.enableJustR) ?? true, .exit: bool(.enableJustU) ?? true]
        autoApprove = [.absence: bool(.autoApproveA) ?? false, .delay: bool(.autoApproveR) ?? false,
                       .exit: bool(.autoApproveU) ?? false]
        maxDaysFuture = int(.maxDaysFuture)
        maxPeriodDays = int(.maxPeriodDays) ?? 15
        causals = (try? root.decode([LibrettoCausal].self, forKey: .causals))
            ?? (try? params?.decode([LibrettoCausal].self, forKey: .causals)) ?? []
        otherInfo = (try? root.decode([LibrettoOtherInfo].self, forKey: .otherInfo))
            ?? (try? params?.decode([LibrettoOtherInfo].self, forKey: .otherInfo)) ?? []
    }
}

/// Una giustificazione già inviata (`GET absences/librettoweb`).
public struct LibrettoJustification: Decodable, Sendable, Hashable, Identifiable {
    public let evtId: Int
    public let evtType: JustificationKind?
    public let causalCode: String?
    public let dateStart: String?
    public let dateEnd: String?
    public let time: String?
    public let reason: String?
    public let isEditable: Bool
    public let isDeletable: Bool
    public let isRejected: Bool
    public let rejectReason: String?
    /// G = genitore, X = secondo genitore, S = studente.
    public let authorType: String?

    public var id: Int { evtId }
    public var startDate: Date? { CVDate.day(dateStart) }

    /// Ora indicata nella giustificazione ("11:10"), qualunque sia il formato del server ("11:10:00", data e ora…).
    public var clockTime: String? {
        guard let time, let match = time.firstMatch(of: #/(\d{1,2}):(\d{2})/#) else { return nil }
        return String(format: "%d:%@", Int(match.1) ?? 0, String(match.2))
    }
    public var endDate: Date? { CVDate.day(dateEnd ?? dateStart) }

    private enum Keys: String, CodingKey {
        case evtId, id, evtType, causalCode, dateStart, dateEnd, evtDate, time, evtTime, reason
        case isEditable, isDeletable, isRejected, rejectReason, authorType
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        guard let id = c.flexibleInt(.evtId) ?? c.flexibleInt(.id) else {
            throw DecodingError.keyNotFound(Keys.evtId, .init(codingPath: c.codingPath, debugDescription: "id mancante"))
        }
        evtId = id
        evtType = c.flexibleInt(.evtType).flatMap(JustificationKind.init(rawValue:))
        causalCode = try? c.decodeIfPresent(String.self, forKey: .causalCode)
        dateStart = (try? c.decodeIfPresent(String.self, forKey: .dateStart)) ?? (try? c.decodeIfPresent(String.self, forKey: .evtDate))
        dateEnd = try? c.decodeIfPresent(String.self, forKey: .dateEnd)
        time = (try? c.decodeIfPresent(String.self, forKey: .time)) ?? (try? c.decodeIfPresent(String.self, forKey: .evtTime))
        reason = try? c.decodeIfPresent(String.self, forKey: .reason)
        isEditable = c.flexibleBool(.isEditable) ?? false
        isDeletable = c.flexibleBool(.isDeletable) ?? false
        isRejected = c.flexibleBool(.isRejected) ?? false
        rejectReason = try? c.decodeIfPresent(String.self, forKey: .rejectReason)
        authorType = try? c.decodeIfPresent(String.self, forKey: .authorType)
    }

    /// Se riguarda un certo evento del registro (stesso tipo, data compresa nell'intervallo).
    public func covers(_ absence: Absence) -> Bool {
        guard let kind = JustificationKind(absence.kind), kind == evtType,
              let day = absence.date, let start = startDate, let end = endDate else { return false }
        return day >= start && day <= end
    }
}

/// Corpo di `POST absences/librettoweb`.
public struct JustificationRequest: Encodable, Sendable, Equatable {
    public struct Info: Encodable, Sendable, Equatable { public let id: Int }

    public let evtType: JustificationKind
    public let causalCode: String
    public let dateStart: String
    public let dateEnd: String
    public let reason: String
    public let otherInfo: [Info]
    /// Solo ritardi e uscite: "HH:MM" di ingresso o uscita.
    public let time: String?
    /// Solo uscite: chi è venuto a prendere lo studente.
    public let pickup: String?

    public init(kind: JustificationKind, causalCode: String, start: Date, end: Date? = nil, reason: String,
                otherInfo: [Int] = [], time: Date? = nil, pickup: String? = nil) {
        evtType = kind
        self.causalCode = causalCode
        dateStart = Self.day(start)
        dateEnd = kind == .absence ? Self.day(end ?? start) : Self.day(start)
        self.reason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        self.otherInfo = otherInfo.map(Info.init(id:))
        self.time = kind == .absence ? nil : time.map(Self.clock)
        let who = pickup?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.pickup = kind == .exit ? who?.nonEmpty : nil
    }

    private static func day(_ date: Date) -> String {
        let c = CVDate.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func clock(_ date: Date) -> String {
        let c = CVDate.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

// MARK: - Sessione del sito (accesso con CIE/SPID)

/// Un cookie della sessione del sito, salvabile nel Portachiavi. Con CIE o SPID non ci sono credenziali da
/// ripresentare: si tiene la sessione ottenuta dal login web e la si usa finché il server la accetta.
public struct WebSessionCookie: Codable, Sendable, Equatable {
    public let name: String
    public let value: String
    public let domain: String
    public let path: String
    public let expires: Date?
    public let isSecure: Bool

    public init(name: String, value: String, domain: String, path: String = "/", expires: Date? = nil, isSecure: Bool = true) {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
        self.expires = expires
        self.isSecure = isSecure
    }

    public init(_ cookie: HTTPCookie) {
        name = cookie.name
        value = cookie.value
        domain = cookie.domain
        path = cookie.path
        expires = cookie.expiresDate
        isSecure = cookie.isSecure
    }

    public var httpCookie: HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name, .value: value, .domain: domain, .path: path.isEmpty ? "/" : path
        ]
        if let expires { properties[.expires] = expires }
        if isSecure { properties[.secure] = "TRUE" }
        return HTTPCookie(properties: properties)
    }

    /// I cookie che servono: quelli di web.spaggiari.eu, con la sessione PHP dentro.
    public static func session(from cookies: [HTTPCookie]) -> [WebSessionCookie]? {
        let mine = cookies.filter { $0.domain.hasSuffix("spaggiari.eu") }.map(WebSessionCookie.init)
        return mine.contains { $0.name == "PHPSESSID" } ? mine : nil
    }
}

public enum LibrettoError: LocalizedError, Equatable, Sendable {
    case webSessionExpired

    public var errorDescription: String? {
        switch self {
        case .webSessionExpired: "L'accesso con CIE è scaduto. Accedi di nuovo con CIE per giustificare."
        }
    }
}

// MARK: - Client

/// Client del libretto web. Ha una sessione sua (cookie in memoria) e rifà il login web da solo.
public actor LibrettoWebClient {
    static let loginURL = URL(string: "https://web.spaggiari.eu/auth-p7/app/default/AuthApi4.php?a=aLoginPwd")!
    static let baseURL = URL(string: "https://web.spaggiari.eu/rest/w1/")!
    static let sinteticaURL = URL(string: "https://web.spaggiari.eu/tic/app/default/consultasingolo.php")!
    static let menuURL = URL(string: "https://web.spaggiari.eu/home/app/default/menu_webinfoschool_studenti.php")!
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    private let urlSession: URLSession
    private let cookies: HTTPCookieStorage
    private var credentials: Credentials?
    private var loggedIn = false
    /// Sessione del sito ottenuta con CIE/SPID: se c'è, non si fa mai il login con la password.
    private var webSession: [WebSessionCookie]?

    public init() {
        let configuration = URLSessionConfiguration.ephemeral // cookie solo in memoria, mai su disco
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpShouldSetCookies = true
        configuration.timeoutIntervalForRequest = 30
        cookies = configuration.httpCookieStorage! // le sessioni effimere ne hanno uno in memoria
        urlSession = URLSession(configuration: configuration)
    }

    public func setCredentials(_ credentials: Credentials?) {
        if credentials != self.credentials, webSession == nil { loggedIn = false }
        self.credentials = credentials
    }

    /// Usa la sessione del login web con CIE (nil per tornare alla password).
    public func useWebSession(_ session: [WebSessionCookie]?) {
        guard session != webSession else { return }
        cookies.cookies?.forEach(cookies.deleteCookie)
        webSession = session
        session?.compactMap(\.httpCookie).forEach(cookies.setCookie)
        loggedIn = session != nil
    }

    public func config(studentId: String) async throws -> LibrettoConfig {
        let data = try await call("students/\(studentId)/absences/librettowebconf")
        do { return try JSONDecoder().decode(LibrettoConfig.self, from: data) } catch {
            throw ClasseVivaError.decoding("configurazione del libretto web")
        }
    }

    public func justifications(studentId: String) async throws -> [LibrettoJustification] {
        let data = try await call("students/\(studentId)/absences/librettoweb")
        struct Wrapped: Decodable { let events: [Lossy]?; let justifications: [Lossy]?; let items: [Lossy]? }
        // Un elemento che non si decodifica non deve far sparire tutti gli altri.
        struct Lossy: Decodable {
            let value: LibrettoJustification?
            init(from decoder: Decoder) throws { value = try? LibrettoJustification(from: decoder) }
        }
        if let list = try? JSONDecoder().decode([Lossy].self, from: data) { return list.compactMap(\.value) }
        if let wrapped = try? JSONDecoder().decode(Wrapped.self, from: data) {
            return (wrapped.events ?? wrapped.justifications ?? wrapped.items ?? []).compactMap(\.value)
        }
        throw ClasseVivaError.decoding("giustificazioni del libretto web")
    }

    public func submit(_ request: JustificationRequest, studentId: String) async throws {
        _ = try await call("students/\(studentId)/absences/librettoweb", method: "POST", body: try JSONEncoder().encode(request))
    }

    public func delete(id: Int, studentId: String) async throws {
        _ = try await call("students/\(studentId)/absences/librettoweb/\(id)", method: "DELETE")
    }

    /// Totale ufficiale di ore di assenza dalla scheda Sintetica del registro web (un solo GET, nessuna scrittura).
    /// `nil` se la pagina non contiene il numero: chi chiama tiene il valore precedente, mai 0.
    /// Con CIE/SPID non si rifà il login (lancia `webSessionExpired`); con password si rifà una sola volta.
    public func officialAbsenceHours() async throws -> OfficialAbsenceHours? {
        var didLogin = false
        if !loggedIn {
            if webSession != nil { throw LibrettoError.webSessionExpired }
            try await login()
            didLogin = true
        }
        var page = try await fetchPage(Self.sinteticaURL)
        if page.isLogin {
            loggedIn = false
            if webSession != nil { throw LibrettoError.webSessionExpired }
            if !didLogin {
                Log.write(.api, .info, "sintetica: sessione scaduta, rifaccio il login web")
                try await login()
                page = try await fetchPage(Self.sinteticaURL)
            }
            if page.isLogin {
                // Subito dopo un login riuscito: un GET (in lettura) del menu studenti, poi la Sintetica una volta.
                Log.write(.api, .info, "sintetica: ancora il login, apro il menu studenti")
                _ = try await fetchPage(Self.menuURL)
                page = try await fetchPage(Self.sinteticaURL)
                if page.isLogin {
                    loggedIn = false
                    Log.write(.api, .error, "sintetica: login web senza effetto")
                    return nil
                }
            }
        }
        guard let hours = SinteticaPage.parse(html: page.html) else {
            Log.write(.api, .error, "sintetica: numero non trovato")
            return nil
        }
        return OfficialAbsenceHours(hours: hours, readAt: .now)
    }

    private func fetchPage(_ url: URL) async throws -> (html: String, isLogin: Bool) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("text/html,application/xhtml+xml,*/*", forHTTPHeaderField: "Accept")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await send(request)
        Log.write(.api, .info, "pagina web → \(response.statusCode)")
        guard (200..<300).contains(response.statusCode) else {
            throw ClasseVivaError.http(status: response.statusCode, message: nil)
        }
        let html = String(decoding: data, as: UTF8.self)
        // La sessione scaduta risponde 200 dopo un redirect alla pagina di login.
        let redirected = response.url?.path.contains("login.php") ?? false
        return (html, redirected || SinteticaPage.isLogin(html: html))
    }

    // MARK: Login web e richieste

    private func call(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        if !loggedIn {
            if webSession != nil { throw LibrettoError.webSessionExpired }
            try await login()
        }
        for attempt in 0..<2 {
            var request = URLRequest(url: Self.baseURL.appending(path: path))
            request.httpMethod = method
            request.httpBody = body
            request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("https://web.spaggiari.eu", forHTTPHeaderField: "Origin")
            let (data, response) = try await send(request)
            ClasseVivaClient.dump(data, path: "w1-\(method)-\(path)", contentType: response.value(forHTTPHeaderField: "Content-Type"))
            switch response.statusCode {
            case 200..<300:
                Log.write(.api, .info, "libretto \(method) \(path) → \(response.statusCode)")
                return data
            case 401 where webSession != nil, 403 where webSession != nil:
                // Con CIE non si può rifare il login da soli: serve un nuovo accesso dall'utente.
                loggedIn = false
                throw LibrettoError.webSessionExpired
            case 401 where attempt == 0, 403 where attempt == 0:
                Log.write(.api, .info, "libretto \(path) → \(response.statusCode), rifaccio il login web")
                try await login()
            default:
                let message = Self.message(in: data)
                Log.write(.api, .error, "libretto \(method) \(path) → \(response.statusCode): \(message ?? "-")")
                throw ClasseVivaError.http(status: response.statusCode, message: message)
            }
        }
        throw ClasseVivaError.notLoggedIn
    }

    private func login() async throws {
        guard let credentials else { throw ClasseVivaError.notLoggedIn }
        var request = URLRequest(url: Self.loginURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = Self.form(["uid": credentials.uid, "pwd": credentials.password, "cid": "", "pin": "", "target": ""])
        let (data, response) = try await send(request)
        Log.write(.api, .info, "login web → \(response.statusCode)")
        guard (200..<300).contains(response.statusCode) else {
            throw ClasseVivaError.http(status: response.statusCode, message: Self.message(in: data))
        }
        // {"data":{"auth":{"loggedIn":true,"verified":true,...}},"error":[...]}
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let auth = (json?["data"] as? [String: Any])?["auth"] as? [String: Any]
        let ok = (auth?["loggedIn"] as? Bool) ?? false
        let verified = (auth?["verified"] as? Bool) ?? false
        if !ok {
            loggedIn = false
            // Credenziali giuste ma account con più profili (es. genitore con più figli).
            throw verified ? ClasseVivaError.multipleProfiles : ClasseVivaError.invalidCredentials
        }
        loggedIn = true
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ClasseVivaError.network("risposta non HTTP") }
            return (data, http)
        } catch let error as ClasseVivaError {
            throw error
        } catch {
            throw ClasseVivaError.network(error.localizedDescription)
        }
    }

    /// Form urlencoded a mano: URLComponents non codifica `&`, `=` e `+`, che possono stare nella password.
    static func form(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return fields.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&")
            .data(using: .utf8)!
    }

    private static func message(in data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in ["message", "info", "error", "msg"] {
            if let text = json[key] as? String, !text.isEmpty { return text }
            if let list = json[key] as? [String], let first = list.first { return first }
        }
        return nil
    }
}

// MARK: - Decodifica tollerante

extension KeyedDecodingContainer {
    /// true/false, 1/0 oppure "1"/"0"/"true".
    func flexibleBool(_ key: Key) -> Bool? {
        if let value = try? decodeIfPresent(Bool.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value != 0 }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return ["1", "true", "s", "si", "sì", "y", "yes"].contains(value.lowercased())
        }
        return nil
    }

    func flexibleInt(_ key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(String.self, forKey: key) { return Int(value) }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return Int(value) }
        return nil
    }
}
