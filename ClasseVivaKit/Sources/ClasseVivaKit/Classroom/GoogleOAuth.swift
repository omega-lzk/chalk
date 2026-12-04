import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization

/// Le funzioni dell'app che usano Google, ognuna con i suoi permessi. Un solo accesso le copre tutte.
public enum GoogleFeature: String, Codable, Sendable, CaseIterable {
    case classroom, calendar

    public var scopes: [String] {
        switch self {
        case .classroom: [
            "https://www.googleapis.com/auth/classroom.courses.readonly",
            "https://www.googleapis.com/auth/classroom.coursework.me.readonly"
        ]
        case .calendar: [
            "https://www.googleapis.com/auth/calendar.app.created",
            "https://www.googleapis.com/auth/calendar.calendarlist.readonly"
        ]
        }
    }

    /// Il nome nei messaggi.
    public var title: String {
        switch self {
        case .classroom: "Google Classroom"
        case .calendar: "Google Calendar"
        }
    }
}

public struct GoogleTokens: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date
    public var email: String?
    /// Permessi concessi da Google (separati da spazi). `nil` nei token salvati dalle versioni precedenti,
    /// che chiedevano solo Classroom: il campo è opzionale, così quelli nel Portachiavi si leggono ancora.
    public var scope: String?

    /// Vero se Google ha concesso tutti i permessi della funzione.
    public func has(_ feature: GoogleFeature) -> Bool {
        guard let scope else { return feature == .classroom }
        let granted = Set(scope.split(whereSeparator: \.isWhitespace).map(String.init))
        return feature.scopes.allSatisfy { granted.contains($0) }
    }
}

/// Un client che usa il token Google (Classroom o Calendario).
public protocol GoogleTokenClient: Actor {
    /// Dopo un rinnovo rifiutato (`GoogleAuthError.revoked`): cancella il token dal Portachiavi solo se è ancora
    /// quello di questo client (vedi `GoogleOAuth.forgetIfSameSession`). Restituisce `true` se l'ha cancellato.
    /// Così il refresh token non esce dal client (né finisce in un errore o in un log).
    func forgetRevokedSession() -> Bool
}

public enum GoogleAuthError: LocalizedError, Equatable {
    case missingClientID
    case invalidClientID
    case missingClientSecret
    case cancelled
    case denied(String)
    case notConnected
    /// Google ha rifiutato il rinnovo del token (`invalid_grant`): revocato o scaduto per sempre.
    /// Il token è uno solo, quindi non vale più per nessuna funzione.
    case revoked
    case http(Int, String?)

    public var errorDescription: String? {
        switch self {
        case .missingClientID: "Inserisci il Client ID di Google nelle Impostazioni."
        case .invalidClientID: "Il Client ID non è valido: deve finire con .apps.googleusercontent.com."
        case .missingClientSecret: "Google chiede il client secret: il Client ID non è di tipo iOS. Incollalo nel campo “Client secret” oppure crea un ID client di tipo iOS."
        case .cancelled: "Accesso annullato."
        case .denied(let reason): "Google ha rifiutato l'accesso: \(reason)"
        case .notConnected: "Google non è collegato."
        case .revoked: "L'accesso a Google è scaduto o è stato revocato: collegati di nuovo."
        case .http(let status, let message):
            status == 403
                ? "Google ha negato l'accesso (403). La scuola potrebbe non consentire app esterne\(message.map { ": \($0)" } ?? ".")"
                : "Errore di Google (\(status))\(message.map { ": \($0)" } ?? "")."
        }
    }
}

/// OAuth 2.0 per app installate con PKCE. Il client di tipo "iOS" non ha secret; se Google lo chiede
/// ("client_secret is missing", es. client "App desktop") lo si passa: per le app installate non è riservato.
/// Il redirect usa lo schema invertito del Client ID, che ASWebAuthenticationSession intercetta.
public enum GoogleOAuth {
    /// `openid`, `email` e i permessi delle funzioni, sempre nello stesso ordine (quello di `GoogleFeature.allCases`).
    public static func scopes(for features: Set<GoogleFeature>) -> [String] {
        ["openid", "email"] + GoogleFeature.allCases.filter { features.contains($0) }.flatMap(\.scopes)
    }
    static let keychainService = "ClasseViva.google"

    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc"
    public static func callbackScheme(clientID: String) throws -> String {
        let suffix = ".apps.googleusercontent.com"
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.hasSuffix(suffix), id.count > suffix.count else { throw GoogleAuthError.invalidClientID }
        return "com.googleusercontent.apps." + id.dropLast(suffix.count)
    }

    public static func redirectURI(clientID: String) throws -> String {
        try callbackScheme(clientID: clientID) + ":/oauth2redirect"
    }

    public struct Request: Sendable {
        public let url: URL
        public let verifier: String
        public let state: String
        public let callbackScheme: String
        /// Le funzioni chieste con questo accesso.
        public let features: Set<GoogleFeature>

        /// I permessi chiesti, come nell'URL.
        public var scope: String { GoogleOAuth.scopes(for: features).joined(separator: " ") }
    }

    /// `include_granted_scopes=true`: il nuovo token tiene anche i permessi già concessi prima (un solo accesso
    /// per Classroom e Calendario).
    public static func makeRequest(clientID: String, features: Set<GoogleFeature> = [.classroom]) throws -> Request {
        let verifier = randomString(64)
        let challenge = Data(Digest.sha256(Data(verifier.utf8))).base64URLEncoded
        let state = randomString(24)
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: try redirectURI(clientID: clientID)),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: scopes(for: features).joined(separator: " ")),
            .init(name: "include_granted_scopes", value: "true"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "access_type", value: "offline"),
            .init(name: "prompt", value: "consent")
        ]
        return Request(url: components.url!, verifier: verifier, state: state,
                       callbackScheme: try callbackScheme(clientID: clientID), features: features)
    }

    /// I permessi concessi: quelli della risposta di Google; se non li manda, quelli chiesti.
    static func grantedScope(_ responseScope: String?, request: Request) -> String {
        guard let responseScope, !responseScope.allSatisfy(\.isWhitespace) else { return request.scope }
        return responseScope
    }

    /// Dal redirect (…:/oauth2redirect?code=…&state=…) ai token.
    public static func finish(callback: URL, request: Request, clientID: String,
                              clientSecret: String? = nil) async throws -> GoogleTokens {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let error = items.first(where: { $0.name == "error" })?.value { throw GoogleAuthError.denied(error) }
        guard items.first(where: { $0.name == "state" })?.value == request.state,
              let code = items.first(where: { $0.name == "code" })?.value else { throw GoogleAuthError.cancelled }
        let body = [
            "code": code, "client_id": clientID, "redirect_uri": try redirectURI(clientID: clientID),
            "grant_type": "authorization_code", "code_verifier": request.verifier
        ]
        let response = try await tokenRequest(body, clientSecret: clientSecret)
        guard let refresh = response.refresh_token else { throw GoogleAuthError.denied("nessun refresh token") }
        var tokens = GoogleTokens(accessToken: response.access_token, refreshToken: refresh,
                                  expiresAt: .now.addingTimeInterval(TimeInterval(response.expires_in)),
                                  email: nil, scope: grantedScope(response.scope, request: request))
        tokens.email = try? await fetchEmail(accessToken: tokens.accessToken)
        return tokens
    }

    /// Un rinnovo rifiutato (`invalid_grant`) lancia `GoogleAuthError.revoked`.
    public static func refreshed(_ tokens: GoogleTokens, clientID: String,
                                 clientSecret: String? = nil) async throws -> GoogleTokens {
        let response: TokenResponse
        do {
            response = try await tokenRequest([
                "client_id": clientID, "refresh_token": tokens.refreshToken, "grant_type": "refresh_token"
            ], clientSecret: clientSecret)
        } catch {
            throw renewalError(error)
        }
        var next = tokens // email e permessi concessi restano quelli dell'accesso
        next.accessToken = response.access_token
        next.expiresAt = .now.addingTimeInterval(TimeInterval(response.expires_in))
        if let refresh = response.refresh_token { next.refreshToken = refresh }
        return next
    }

    /// Nel rinnovo `invalid_grant` (che `tokenRequest` riporta come `.notConnected`) vuol dire token revocato:
    /// diventa `.revoked`, così si distingue da un 401 di un'API. Gli altri errori restano com'erano.
    static func renewalError(_ error: any Error) -> any Error {
        (error as? GoogleAuthError) == .notConnected ? GoogleAuthError.revoked : error
    }

    // MARK: Portachiavi

    /// Letture e scritture del token una alla volta: il rinnovo di un client (lettura e poi scrittura)
    /// non deve accavallarsi a uno scollegamento o a un nuovo accesso.
    private static let keychainLock = Mutex(())

    public static func storedTokens() -> GoogleTokens? {
        keychainLock.withLock { _ in KeychainStore.load(GoogleTokens.self, service: keychainService) }
    }

    public static func store(_ tokens: GoogleTokens) {
        keychainLock.withLock { _ in _ = try? KeychainStore.save(tokens, service: keychainService) }
    }

    public static func forget() {
        keychainLock.withLock { _ in KeychainStore.delete(service: keychainService) }
    }

    /// I token da salvare dopo un rinnovo fatto con `usedRefreshToken`, oppure `nil` se nel Portachiavi non c'è più
    /// quella sessione: dopo uno scollegamento, un'uscita o un nuovo accesso, un client vecchio ancora al lavoro non
    /// deve far "risorgere" il token né sovrascrivere quello nuovo. Email e permessi restano quelli salvati, che possono
    /// essere più recenti di quelli che conosce il client (per esempio dopo aver collegato anche il Calendario).
    static func tokensToStore(renewed: GoogleTokens, usedRefreshToken: String, stored: GoogleTokens?) -> GoogleTokens? {
        guard let stored, isSameSession(stored: stored, usedRefreshToken: usedRefreshToken) else { return nil }
        var next = stored
        next.accessToken = renewed.accessToken
        next.expiresAt = renewed.expiresAt
        next.refreshToken = renewed.refreshToken // Google può mandarne uno nuovo
        return next
    }

    /// Salva i token rinnovati solo se nel Portachiavi c'è ancora la stessa sessione (vedi `tokensToStore`).
    /// `usedRefreshToken` è il refresh token usato per il rinnovo. Restituisce `true` se ha salvato.
    @discardableResult
    public static func storeIfSameSession(_ renewed: GoogleTokens, usedRefreshToken: String) -> Bool {
        keychainLock.withLock { _ -> Bool in
            let stored = KeychainStore.load(GoogleTokens.self, service: keychainService)
            guard let next = tokensToStore(renewed: renewed, usedRefreshToken: usedRefreshToken, stored: stored) else {
                return false
            }
            _ = try? KeychainStore.save(next, service: keychainService)
            return true
        }
    }

    /// Vero se nel Portachiavi c'è ancora la sessione di un client: lo stesso refresh token che il client ha usato.
    static func isSameSession(stored: GoogleTokens?, usedRefreshToken: String) -> Bool {
        guard let stored else { return false }
        return stored.refreshToken == usedRefreshToken
    }

    /// Dopo un rinnovo rifiutato (`GoogleAuthError.revoked`) con `usedRefreshToken`: cancella il token solo se nel
    /// Portachiavi c'è ancora quella sessione. Un accesso più recente, o un token già rinnovato da un altro client,
    /// non si cancella. Restituisce `true` se l'ha cancellato.
    @discardableResult
    public static func forgetIfSameSession(usedRefreshToken: String) -> Bool {
        keychainLock.withLock { _ -> Bool in
            let stored = KeychainStore.load(GoogleTokens.self, service: keychainService)
            guard isSameSession(stored: stored, usedRefreshToken: usedRefreshToken) else { return false }
            KeychainStore.delete(service: keychainService)
            return true
        }
    }

    // MARK: -

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Int
        let refresh_token: String?
        let scope: String?
    }

    private static func tokenRequest(_ body: [String: String], clientSecret: String?) async throws -> TokenResponse {
        var body = body
        if let clientSecret, !clientSecret.isEmpty { body["client_secret"] = clientSecret }
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = body.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            struct Failure: Decodable { let error: String?; let error_description: String? }
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            Log.write(.api, .error, "google token → \(status) \(failure?.error ?? "-")")
            if failure?.error == "invalid_grant" { throw GoogleAuthError.notConnected }
            if failure?.error_description?.localizedCaseInsensitiveContains("client_secret") == true {
                throw GoogleAuthError.missingClientSecret
            }
            throw GoogleAuthError.http(status, failure?.error_description ?? failure?.error)
        }
        return try JSONDecoder().decode(TokenResponse.self, from: data)
    }

    private static func fetchEmail(accessToken: String) async throws -> String? {
        var request = URLRequest(url: URL(string: "https://openidconnect.googleapis.com/v1/userinfo")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        struct Info: Decodable { let email: String? }
        return try JSONDecoder().decode(Info.self, from: data).email
    }

    private static func randomString(_ length: Int) -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in chars[Int(generator.next() % UInt64(chars.count))] })
    }
}

extension Data {
    var base64URLEncoded: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
