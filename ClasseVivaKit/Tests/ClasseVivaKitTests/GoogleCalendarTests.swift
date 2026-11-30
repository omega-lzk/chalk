import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Google Calendar")
struct GoogleCalendarTests {
    // Solo valori inventati.
    let clientID = "123-finto.apps.googleusercontent.com"
    let classroomScopes = [
        "https://www.googleapis.com/auth/classroom.courses.readonly",
        "https://www.googleapis.com/auth/classroom.coursework.me.readonly"
    ]
    let calendarScopes = [
        "https://www.googleapis.com/auth/calendar.app.created",
        "https://www.googleapis.com/auth/calendar.calendarlist.readonly"
    ]

    func query(_ request: GoogleOAuth.Request) -> [String: String] {
        let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }

    func tokens(scope: String?) -> GoogleTokens {
        GoogleTokens(accessToken: "finto-access", refreshToken: "finto-refresh",
                     expiresAt: Date(timeIntervalSinceReferenceDate: 0), email: nil, scope: scope)
    }

    // MARK: Permessi

    @Test func scopesPerFeature() {
        let calendar = Set(GoogleOAuth.scopes(for: [.calendar]))
        #expect(calendar.isSuperset(of: ["openid", "email"] + calendarScopes))
        #expect(calendar.isDisjoint(with: classroomScopes))

        let both = GoogleOAuth.scopes(for: [.classroom, .calendar])
        #expect(both == ["openid", "email"] + classroomScopes + calendarScopes)
    }

    @Test func classroomScopesAreTheSameAsBefore() {
        #expect(GoogleOAuth.scopes(for: [.classroom]) == ["openid", "email"] + classroomScopes)
    }

    @Test func requestAsksIncrementalConsent() throws {
        let request = try GoogleOAuth.makeRequest(clientID: clientID, features: [.calendar])
        #expect(request.url.absoluteString.contains("include_granted_scopes=true"))
        #expect(request.url.absoluteString.contains("calendar.app.created"))
        let items = query(request)
        #expect(items["include_granted_scopes"] == "true")
        let scopes = Set((items["scope"] ?? "").split(separator: " ").map(String.init))
        #expect(scopes.contains("https://www.googleapis.com/auth/calendar.app.created"))
        #expect(scopes.isSuperset(of: calendarScopes))
        #expect(scopes.isDisjoint(with: classroomScopes))
    }

    @Test func defaultRequestAsksClassroomOnly() throws {
        let request = try GoogleOAuth.makeRequest(clientID: clientID)
        let items = query(request)
        #expect(items["scope"] == (["openid", "email"] + classroomScopes).joined(separator: " "))
        #expect(items["include_granted_scopes"] == "true")
        #expect(items["access_type"] == "offline")
        #expect(items["prompt"] == "consent")
        #expect(items["code_challenge_method"] == "S256")
        #expect(items["redirect_uri"] == "com.googleusercontent.apps.123-finto:/oauth2redirect")
        #expect(request.callbackScheme == "com.googleusercontent.apps.123-finto")
    }

    // MARK: Token

    @Test func legacyTokensCountAsClassroomOnly() throws {
        // Come li salvava nel Portachiavi la versione precedente: senza "scope".
        let json = Data(#"{"accessToken":"finto-access","refreshToken":"finto-refresh","expiresAt":0}"#.utf8)
        let legacy = try JSONDecoder().decode(GoogleTokens.self, from: json)
        #expect(legacy.scope == nil)
        #expect(legacy.has(.classroom))
        #expect(!legacy.has(.calendar))
        #expect(tokens(scope: nil).has(.classroom))
        #expect(!tokens(scope: nil).has(.calendar))
    }

    @Test func tokensWithCalendarScope() throws {
        let calendar = tokens(scope: (["openid", "https://www.googleapis.com/auth/userinfo.email"] + calendarScopes)
            .joined(separator: " "))
        #expect(calendar.has(.calendar))
        #expect(!calendar.has(.classroom))

        // Nel Portachiavi i permessi restano.
        let decoded = try JSONDecoder().decode(GoogleTokens.self, from: JSONEncoder().encode(calendar))
        #expect(decoded == calendar)
        #expect(decoded.has(.calendar))
    }

    @Test func everyScopeOfTheFeatureIsNeeded() {
        let partial = tokens(scope: "openid https://www.googleapis.com/auth/calendar.app.created")
        #expect(!partial.has(.calendar))
        let all = tokens(scope: (classroomScopes + calendarScopes).joined(separator: " "))
        #expect(all.has(.classroom) && all.has(.calendar))
    }
}
