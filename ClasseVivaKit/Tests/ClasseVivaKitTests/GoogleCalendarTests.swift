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

    // MARK: Traduzione degli eventi

    func rome(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        CVDate.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func spec(key: String = "1", target: CalendarTarget = .agenda, title: String = "Titolo",
              start: Date, end: Date, allDay: Bool, alarm: TimeInterval? = nil) -> CalendarItemSpec {
        CalendarItemSpec(key: key, target: target, title: title, notes: "Note inventate",
                         start: start, end: end, isAllDay: allDay, alarmOffset: alarm)
    }

    @Test func allDayEndIsExclusive() {
        let item = spec(start: rome(2026, 12, 3), end: rome(2026, 12, 4), allDay: true)
        let body = GoogleCalendarMapping.body(for: item)
        #expect(body.start.date == "2026-12-03")
        #expect(body.end.date == "2026-12-04")
        #expect(body.start.dateTime == nil && body.end.dateTime == nil)
        #expect(body.start.timeZone == nil)

        // Anche con fine uguale all'inizio la fine resta il giorno dopo.
        let same = GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3), end: rome(2026, 12, 3), allDay: true))
        #expect(same.end.date == "2026-12-04")
    }

    @Test func timedEventKeepsRomeZoneAcrossDST() {
        let spring = GoogleCalendarMapping.body(for: spec(start: rome(2026, 3, 30, 10), end: rome(2026, 3, 30, 11), allDay: false))
        #expect(spring.start.dateTime == "2026-03-30T10:00:00+02:00")
        #expect(spring.end.dateTime == "2026-03-30T11:00:00+02:00")
        #expect(spring.start.timeZone == "Europe/Rome")
        #expect(spring.start.date == nil)

        let autumn = GoogleCalendarMapping.body(for: spec(start: rome(2026, 10, 26, 10), end: rome(2026, 10, 26, 11), allDay: false))
        #expect(autumn.start.dateTime == "2026-10-26T10:00:00+01:00")
        #expect(autumn.end.timeZone == "Europe/Rome")
    }

    @Test func reminderMinutesFromOffset() {
        let body = GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3, 10), end: rome(2026, 12, 3, 11),
                                                        allDay: false, alarm: -3600))
        #expect(body.reminders.useDefault == false)
        #expect(body.reminders.overrides == [.init(method: "popup", minutes: 60)])
    }

    @Test func noReminderWhenNoOffset() {
        let body = GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3), end: rome(2026, 12, 4), allDay: true))
        #expect(body.reminders.useDefault == false)
        #expect(body.reminders.overrides == nil)
    }

    @Test func reminderIsClampedToGoogleLimit() {
        let body = GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3), end: rome(2026, 12, 4),
                                                        allDay: true, alarm: -60 * 24 * 60 * 60))
        #expect(body.reminders.overrides?.first?.minutes == 40_320)
    }

    @Test func markerRoundTrip() throws {
        let item = spec(key: "gc-77", target: .homework, start: rome(2026, 12, 3), end: rome(2026, 12, 4), allDay: true)
        let body = GoogleCalendarMapping.body(for: item)
        // Passa dal JSON come farebbe con Google.
        let json = try JSONEncoder().encode(body)
        var raw = try #require(JSONSerialization.jsonObject(with: json) as? [String: Any])
        raw["id"] = "abc123"
        let event = try JSONDecoder().decode(GoogleEvent.self, from: JSONSerialization.data(withJSONObject: raw))
        let existing = try #require(GoogleCalendarMapping.existingItem(from: event, target: .homework))
        #expect(existing.key == "gc-77")
        #expect(existing.hash == item.contentHash)
        #expect(existing.target == .homework)
        #expect(existing.identifier == "abc123")
        #expect(body.extendedProperties.private["cvTarget"] == "homework")
    }

    @Test func eventsWithoutKeyAreNotOurs() throws {
        #expect(GoogleCalendarMapping.existingItem(from: GoogleEvent(id: "x", privateProperties: nil), target: .agenda) == nil)
        #expect(GoogleCalendarMapping.existingItem(from: GoogleEvent(id: "x", privateProperties: ["cvHash": "h"]), target: .agenda) == nil)
        let plain = try JSONDecoder().decode(GoogleEvent.self, from: Data(#"{"id":"x","summary":"Dentista"}"#.utf8))
        #expect(GoogleCalendarMapping.existingItem(from: plain, target: .agenda) == nil)
    }

    // MARK: Client

    @Test func retryDelayGrowsAndStops() throws {
        let cases: [(Int, String?)] = [(429, nil), (503, nil), (403, "rateLimitExceeded"), (403, "userRateLimitExceeded")]
        for (status, reason) in cases {
            let delays = (0..<5).map { GoogleCalendarClient.retryDelay(status: status, reason: reason, attempt: $0) }
            let values = try delays.map { try #require($0) }
            #expect(values == values.sorted() && Set(values).count == 5)
            #expect(GoogleCalendarClient.retryDelay(status: status, reason: reason, attempt: 5) == nil)
            #expect(GoogleCalendarClient.retryDelay(status: status, reason: reason, attempt: 9) == nil)
        }
        #expect(GoogleCalendarClient.retryDelay(status: 403, reason: "forbidden", attempt: 0) == nil)
        #expect(GoogleCalendarClient.retryDelay(status: 403, reason: nil, attempt: 0) == nil)
        #expect(GoogleCalendarClient.retryDelay(status: 404, reason: nil, attempt: 0) == nil)
        #expect(GoogleCalendarClient.retryDelay(status: 401, reason: nil, attempt: 0) == nil)
    }

    @Test func statusMapsToNotConnected() {
        #expect(GoogleCalendarClient.error(status: 401, message: "x") == .notConnected)
        #expect(GoogleCalendarClient.error(status: 500, message: "guasto") == .http(500, "guasto"))
        #expect(GoogleCalendarClient.error(status: 403, message: nil) == .http(403, nil))
    }

    @Test func tokenWithoutCalendarScopeIsNotConnected() async {
        // Un token di sola Classroom non deve mai arrivare alla rete.
        let client = GoogleCalendarClient(clientID: clientID, clientSecret: nil, tokens: tokens(scope: nil))
        await #expect(throws: GoogleAuthError.notConnected) {
            _ = try await client.ensureCalendar(title: "ClasseViva – Agenda", knownID: nil)
        }
    }
}
