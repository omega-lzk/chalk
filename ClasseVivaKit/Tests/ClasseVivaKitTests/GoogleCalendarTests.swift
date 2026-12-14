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

    @Test func missingScopeFallsBackToRequested() throws {
        let request = try GoogleOAuth.makeRequest(clientID: clientID, features: [.calendar])
        #expect(request.features == [.calendar])
        #expect(request.scope == query(request)["scope"])
        #expect(try GoogleOAuth.makeRequest(clientID: clientID).features == [.classroom])

        // Google non manda "scope": valgono i permessi chiesti.
        let fallback = GoogleOAuth.grantedScope(nil, request: request)
        #expect(fallback == request.scope)
        #expect(tokens(scope: fallback).has(.calendar))
        #expect(!tokens(scope: fallback).has(.classroom))
        #expect(GoogleOAuth.grantedScope("", request: request) == request.scope)

        // Se lo manda, vale quello di Google (anche con meno permessi di quelli chiesti).
        let granted = (["openid"] + classroomScopes).joined(separator: " ")
        #expect(GoogleOAuth.grantedScope(granted, request: request) == granted)
    }

    @Test func everyScopeOfTheFeatureIsNeeded() {
        let partial = tokens(scope: "openid https://www.googleapis.com/auth/calendar.app.created")
        #expect(!partial.has(.calendar))
        let all = tokens(scope: (classroomScopes + calendarScopes).joined(separator: " "))
        #expect(all.has(.classroom) && all.has(.calendar))
    }

    // MARK: Esito dell'accesso

    func login(email: String?, _ features: [GoogleFeature]) -> GoogleTokens {
        GoogleTokens(accessToken: "finto-access", refreshToken: "finto-refresh-nuovo",
                     expiresAt: Date(timeIntervalSinceReferenceDate: 0), email: email,
                     scope: (["openid", "email"] + features.flatMap(\.scopes)).joined(separator: " "))
    }

    @Test func loginConnectsRequestedAndFeaturesInUse() {
        // Classroom già collegato, si collega anche il Calendario con lo stesso account.
        let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [.classroom],
                                                  currentEmail: "studente@example.com",
                                                  tokens: login(email: "studente@example.com", [.classroom, .calendar]))
        #expect(outcome == GoogleLoginOutcome(connect: [.classroom, .calendar], problem: nil))
        #expect(outcome.storesTokens)
        #expect(outcome.message == nil)

        // Primo accesso, nessuna funzione in uso.
        let first = GoogleLoginOutcome.evaluate(requested: [.calendar, .classroom], inUse: [], currentEmail: nil,
                                                tokens: login(email: "studente@example.com", [.classroom, .calendar]))
        #expect(first.connect == [.calendar, .classroom])
        #expect(first.problem == nil)
    }

    @Test func otherAccountIsRejectedWithAWayOut() throws {
        let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [.classroom],
                                                  currentEmail: "studente@example.com",
                                                  tokens: login(email: "altro@example.com", [.classroom, .calendar]))
        #expect(outcome.connect.isEmpty)
        #expect(!outcome.storesTokens)
        #expect(outcome.problem == .otherAccount(current: "studente@example.com"))
        let message = try #require(outcome.message)
        #expect(message.contains("studente@example.com"))
        #expect(message.contains("scollega prima Classroom e Google Calendar nelle Impostazioni"))
    }

    @Test func sameAccountIgnoresCase() {
        let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [.classroom],
                                                  currentEmail: "Studente@Example.com",
                                                  tokens: login(email: "studente@example.com", [.classroom, .calendar]))
        #expect(outcome.connect == [.classroom, .calendar])
        #expect(outcome.problem == nil)
    }

    @Test func unknownEmailCannotBeComparedSoLoginIsAllowed() {
        // L'account in uso non si conosce (token salvati senza email): non si può confrontare, l'accesso è ammesso.
        for current in [nil, ""] as [String?] {
            for chosen in ["altro@example.com", nil] as [String?] {
                let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [.classroom], currentEmail: current,
                                                          tokens: login(email: chosen, [.classroom, .calendar]))
                #expect(outcome.connect == [.classroom, .calendar])
                #expect(outcome.problem == nil)
            }
        }
    }

    @Test func missingNewEmailIsRejectedWhenTheAccountInUseIsKnown() throws {
        // Lettura dell'email fallita: con l'account in uso noto non si può controllare che sia lo stesso.
        for chosen in [nil, ""] as [String?] {
            let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [.classroom],
                                                      currentEmail: "studente@example.com",
                                                      tokens: login(email: chosen, [.classroom, .calendar]))
            #expect(outcome.connect.isEmpty)
            #expect(!outcome.storesTokens)
            #expect(outcome.problem == .accountNotVerified(current: "studente@example.com"))
            let message = try #require(outcome.message)
            #expect(message.contains("riprova"))
            #expect(message.contains("studente@example.com"))
        }
        // Senza funzioni in uso non serve il controllo.
        let first = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [], currentEmail: "studente@example.com",
                                                tokens: login(email: nil, [.calendar]))
        #expect(first.connect == [.calendar])
        #expect(first.problem == nil)
    }

    @Test func accountRuleOnlyWithFeaturesInUse() {
        // Niente in uso: qualunque account va bene.
        let outcome = GoogleLoginOutcome.evaluate(requested: [.classroom], inUse: [],
                                                  currentEmail: "studente@example.com",
                                                  tokens: login(email: "altro@example.com", [.classroom]))
        #expect(outcome.connect == [.classroom])
        #expect(outcome.problem == nil)
    }

    @Test func featureInUseNotCoveredKeepsTheOldToken() throws {
        // Google non manda "scope": valgono solo i permessi chiesti (Calendario), non quelli di Classroom in uso.
        let request = try GoogleOAuth.makeRequest(clientID: clientID, features: [.calendar])
        var granted = login(email: "studente@example.com", [])
        granted.scope = GoogleOAuth.grantedScope(nil, request: request)
        let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [.classroom],
                                                  currentEmail: "studente@example.com", tokens: granted)
        #expect(outcome.connect.isEmpty)
        #expect(!outcome.storesTokens)
        #expect(outcome.problem == .wouldDisconnect([.classroom]))
        #expect(outcome.message?.contains("Google Classroom") == true)
    }

    @Test func partialGrantConnectsWhatWasGranted() {
        let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar, .classroom], inUse: [], currentEmail: nil,
                                                  tokens: login(email: "studente@example.com", [.calendar]))
        #expect(outcome.connect == [.calendar])
        #expect(outcome.problem == .notGranted([.classroom]))
        #expect(outcome.message == "Non hai concesso il permesso per Google Classroom: accedi di nuovo e lascia selezionate tutte le caselle.")
    }

    @Test func nothingGrantedSavesNothing() {
        // Il token ha solo Classroom (concesso in passato), ma Classroom non è né chiesto né in uso.
        let outcome = GoogleLoginOutcome.evaluate(requested: [.calendar], inUse: [], currentEmail: nil,
                                                  tokens: login(email: "studente@example.com", [.classroom]))
        #expect(outcome.connect.isEmpty)
        #expect(!outcome.storesTokens)
        #expect(outcome.problem == .notGranted([.calendar]))

        let both = GoogleLoginOutcome.evaluate(requested: [.classroom, .calendar], inUse: [], currentEmail: nil,
                                               tokens: login(email: nil, []))
        #expect(both.problem == .notGranted([.classroom, .calendar]))
        #expect(both.message?.contains("Google Classroom e Google Calendar") == true)
    }

    // MARK: Rinnovo e Portachiavi

    @Test func renewedTokensAreStoredOnlyForTheSameSession() throws {
        // Nel Portachiavi: l'accesso più recente, con anche il Calendario.
        let stored = GoogleTokens(accessToken: "finto-vecchio", refreshToken: "finto-refresh",
                                  expiresAt: Date(timeIntervalSinceReferenceDate: 0), email: "studente@example.com",
                                  scope: (classroomScopes + calendarScopes).joined(separator: " "))
        // Il client che rinnova conosce ancora i permessi di prima (solo Classroom) e niente email.
        let renewed = GoogleTokens(accessToken: "finto-nuovo", refreshToken: "finto-refresh",
                                   expiresAt: Date(timeIntervalSinceReferenceDate: 3600), email: nil, scope: nil)
        let next = try #require(GoogleOAuth.tokensToStore(renewed: renewed, usedRefreshToken: "finto-refresh", stored: stored))
        #expect(next.accessToken == "finto-nuovo")
        #expect(next.expiresAt == renewed.expiresAt)
        #expect(next.refreshToken == "finto-refresh")
        // Permessi ed email restano quelli salvati.
        #expect(next.scope == stored.scope)
        #expect(next.email == "studente@example.com")
        #expect(next.has(.calendar) && next.has(.classroom))

        // Dopo uno scollegamento o un'uscita il Portachiavi è vuoto: il token non risorge.
        #expect(GoogleOAuth.tokensToStore(renewed: renewed, usedRefreshToken: "finto-refresh", stored: nil) == nil)
        // Dopo un nuovo accesso c'è un altro refresh token: quello nuovo non si sovrascrive.
        var other = stored
        other.refreshToken = "finto-altro-refresh"
        #expect(GoogleOAuth.tokensToStore(renewed: renewed, usedRefreshToken: "finto-refresh", stored: other) == nil)
    }

    @Test func revokedSessionIsForgottenOnlyIfStillStored() {
        // `forgetIfSameSession` cancella solo se nel Portachiavi c'è ancora il refresh token usato dal client.
        let stored = tokens(scope: nil)
        #expect(GoogleOAuth.isSameSession(stored: stored, usedRefreshToken: "finto-refresh"))
        // Già cancellato (scollegato, uscito o revocato da un altro client): niente da fare.
        #expect(!GoogleOAuth.isSameSession(stored: nil, usedRefreshToken: "finto-refresh"))
        // Un accesso più recente, o un token rinnovato (ruotato) da un altro client: non si cancella.
        var newer = stored
        newer.refreshToken = "finto-piu-recente"
        #expect(!GoogleOAuth.isSameSession(stored: newer, usedRefreshToken: "finto-refresh"))
        // Stessa regola del salvataggio dopo un rinnovo.
        #expect(GoogleOAuth.tokensToStore(renewed: stored, usedRefreshToken: "finto-refresh", stored: newer) == nil)
    }

    @Test func rotatedRefreshTokenIsSaved() throws {
        let stored = tokens(scope: nil)
        var renewed = stored
        renewed.accessToken = "finto-nuovo"
        renewed.refreshToken = "finto-ruotato"
        // Il confronto è con il refresh token usato per il rinnovo, non con quello nuovo.
        let next = try #require(GoogleOAuth.tokensToStore(renewed: renewed, usedRefreshToken: stored.refreshToken, stored: stored))
        #expect(next.refreshToken == "finto-ruotato")
        #expect(next.accessToken == "finto-nuovo")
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

    @Test func longDescriptionIsTruncated() {
        let long = String(repeating: "a", count: 9_000)
        let item = CalendarItemSpec(key: "1", target: .agenda, title: "T", notes: long, start: rome(2026, 12, 3),
                                    end: rome(2026, 12, 4), isAllDay: true, alarmOffset: nil)
        #expect(GoogleCalendarMapping.body(for: item).description.count == 8_000)
        #expect(GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3), end: rome(2026, 12, 4), allDay: true)).description == "Note inventate")
    }

    @Test func transparencyFollowsAllDay() throws {
        let allDay = GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3), end: rome(2026, 12, 4), allDay: true))
        let timed = GoogleCalendarMapping.body(for: spec(start: rome(2026, 12, 3, 10), end: rome(2026, 12, 3, 11), allDay: false))
        #expect(allDay.transparency == "transparent")
        #expect(timed.transparency == "opaque")
        let raw = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(allDay)) as? [String: Any])
        #expect(raw["transparency"] as? String == "transparent")
    }

    @Test func hashCarriesTheTranslationVersion() throws {
        let item = spec(key: "7", start: rome(2026, 12, 3), end: rome(2026, 12, 4), allDay: true)
        let body = GoogleCalendarMapping.body(for: item)
        #expect(body.extendedProperties.private["cvHash"] == "g1-" + item.contentHash)

        // Un evento creato con un'altra versione (o senza prefisso) risulta diverso e si aggiorna.
        for stale in ["g0-" + item.contentHash, item.contentHash, ""] {
            let event = GoogleEvent(id: "a", privateProperties: ["cvKey": "7", "cvHash": stale])
            let existing = try #require(GoogleCalendarMapping.existingItem(from: event, target: .agenda))
            #expect(existing.hash != item.contentHash)
        }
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

    @Test func limitIsNotAnAllowedStatus() {
        for reason in ["rateLimitExceeded", "userRateLimitExceeded", "quotaExceeded", "dailyLimitExceeded"] {
            #expect(GoogleCalendarClient.isLimit(status: 403, reason: reason))
            #expect(!GoogleCalendarClient.isLimit(status: 404, reason: reason))
        }
        #expect(!GoogleCalendarClient.isLimit(status: 403, reason: "forbidden"))
        #expect(!GoogleCalendarClient.isLimit(status: 403, reason: nil))
        // Quota esaurita: errore, ma nessun nuovo tentativo.
        #expect(GoogleCalendarClient.retryDelay(status: 403, reason: "dailyLimitExceeded", attempt: 0) == nil)
        #expect(GoogleCalendarClient.retryDelay(status: 403, reason: "quotaExceeded", attempt: 0) == nil)
    }

    @Test func retryDelayAddsJitterAndHonorsRetryAfter() throws {
        #expect(GoogleCalendarClient.retryDelay(status: 429, reason: nil, attempt: 2) == 4)
        #expect(GoogleCalendarClient.retryDelay(status: 429, reason: nil, attempt: 2, random: 1) == 5)
        #expect(GoogleCalendarClient.retryDelay(status: 429, reason: nil, attempt: 2, random: 7) == 5)
        let jittered = try #require(GoogleCalendarClient.retryDelay(status: 503, reason: nil, attempt: 3, random: 0.5))
        #expect(jittered > 8 && jittered < 10)
        // Retry-After vince se è più lungo, ma non oltre 60 secondi.
        #expect(GoogleCalendarClient.retryDelay(status: 429, reason: nil, attempt: 0, retryAfter: 30) == 30)
        #expect(GoogleCalendarClient.retryDelay(status: 429, reason: nil, attempt: 4, retryAfter: 3) == 16)
        #expect(GoogleCalendarClient.retryDelay(status: 429, reason: nil, attempt: 0, retryAfter: 3600) == 60)
        for status in [500, 502, 504] {
            #expect(GoogleCalendarClient.retryDelay(status: status, reason: nil, attempt: 0) == 1)
        }
        #expect(GoogleCalendarClient.retryDelay(status: 501, reason: nil, attempt: 0) == nil)
        #expect(GoogleCalendarClient.parseRetryAfter("30") == 30)
        #expect(GoogleCalendarClient.parseRetryAfter(" 2 ") == 2)
        #expect(GoogleCalendarClient.parseRetryAfter("Wed, 21 Oct 2026 07:28:00 GMT") == nil)
        #expect(GoogleCalendarClient.parseRetryAfter("-5") == nil)
        #expect(GoogleCalendarClient.parseRetryAfter(nil) == nil)
    }

    @Test func plusInQueryIsEncoded() {
        let url = GoogleCalendarClient.makeURL("calendars/x/events", query: ["pageToken": "ab+c/d=", "maxResults": "2500"])
        let text = url.absoluteString
        #expect(text.contains("pageToken=ab%2Bc"))
        #expect(!text.contains("+"))
        #expect(text.hasPrefix("https://www.googleapis.com/calendar/v3/calendars/x/events?maxResults=2500&"))
        #expect(GoogleCalendarClient.makeURL("calendars/x", query: [:]).absoluteString == "https://www.googleapis.com/calendar/v3/calendars/x")
    }

    @Test func statusMapsToNotConnected() {
        #expect(GoogleCalendarClient.error(status: 401, message: "x") == .notConnected)
        #expect(GoogleCalendarClient.error(status: 500, message: "guasto") == .http(500, "guasto"))
        #expect(GoogleCalendarClient.error(status: 403, message: nil) == .http(403, nil))
    }

    @Test func notEnabledApiGetsItsOwnError() {
        let notEnabled = GoogleCalendarClient.failure(status: 403, reason: "accessNotConfigured", message: "x")
        #expect(notEnabled as? GoogleCalendarError == .apiNotEnabled)
        #expect((notEnabled as? GoogleCalendarError)?.errorDescription
                == "Attiva Google Calendar API nel progetto Google Cloud (Libreria › Google Calendar API).")
        #expect(GoogleCalendarClient.failure(status: 403, reason: "forbidden", message: "no") as? GoogleAuthError == .http(403, "no"))
        #expect(GoogleCalendarClient.failure(status: 404, reason: "accessNotConfigured", message: nil) as? GoogleAuthError == .http(404, nil))
        #expect(GoogleCalendarClient.failure(status: 401, reason: nil, message: nil) as? GoogleAuthError == .notConnected)
    }

    @Test func refusedRenewalMeansRevoked() {
        // `invalid_grant` nel rinnovo: il token è morto per tutte le funzioni.
        #expect(GoogleOAuth.renewalError(GoogleAuthError.notConnected) as? GoogleAuthError == .revoked)
        #expect(GoogleOAuth.renewalError(GoogleAuthError.http(500, "guasto")) as? GoogleAuthError == .http(500, "guasto"))
        #expect(GoogleOAuth.renewalError(GoogleAuthError.missingClientSecret) as? GoogleAuthError == .missingClientSecret)
        #expect(GoogleOAuth.renewalError(URLError(.notConnectedToInternet)) is URLError)
        // Un 401 dell'API resta "non collegato", non "revocato".
        #expect(GoogleCalendarClient.error(status: 401, message: nil) == .notConnected)
    }

    @Test func errorMessagesFitClassroomAndCalendar() {
        #expect(GoogleAuthError.notConnected.errorDescription == "Google non è collegato.")
        #expect(GoogleAuthError.revoked.errorDescription == "L'accesso a Google è scaduto o è stato revocato: collegati di nuovo.")
        let forbidden = GoogleAuthError.http(403, nil).errorDescription ?? ""
        #expect(forbidden.hasPrefix("Google ha negato l'accesso (403)"))
        #expect(!forbidden.contains("Classroom"))
    }

    @Test func tokenWithoutCalendarScopeIsNotConnected() async {
        // Un token di sola Classroom non deve mai arrivare alla rete.
        let client = GoogleCalendarClient(clientID: clientID, clientSecret: nil, tokens: tokens(scope: nil))
        await #expect(throws: GoogleAuthError.notConnected) {
            _ = try await client.ensureCalendar(title: "Chalk – Agenda", knownID: nil)
        }
    }

    // MARK: Sincronizzazione (con un finto Google in memoria)

    func freshDefaults() -> (UserDefaults, cleanup: () -> Void) {
        let name = "test.google.calendar." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        return (defaults, { defaults.removePersistentDomain(forName: name) })
    }

    let window = DateInterval(start: Date(timeIntervalSinceReferenceDate: 0), duration: 400 * 86_400)

    func day(_ n: Int, key: String, title: String = "Verifica", target: CalendarTarget = .agenda) -> CalendarItemSpec {
        let start = CVDate.calendar.date(byAdding: .day, value: n, to: window.start)!
        let next = CVDate.calendar.date(byAdding: .day, value: 1, to: start)!
        return spec(key: key, target: target, title: title, start: start, end: next, allDay: true)
    }

    @Test func firstSyncCreatesEverything() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        let specs = (1...9).map { day($0, key: "\($0)") } + [day(3, key: "gc-1", target: .homework)]
        let report = try await sync.sync(specs, window: window, options: SyncOptions())
        #expect(report.created == 10)
        #expect(report.updated == 0 && report.deleted == 0)
        #expect(await fake.calendarTitles().sorted() == ["Chalk – Agenda", "Chalk – Compiti"])
        let agenda = try #require(defaults.string(forKey: "google.calendar.agenda.id"))
        let homework = try #require(defaults.string(forKey: "google.calendar.homework.id"))
        #expect(await fake.eventCount(agenda) == 9)
        #expect(await fake.eventCount(homework) == 1)
    }

    @Test func secondSyncDoesNothing() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        let specs = (1...6).map { day($0, key: "\($0)") } + [day(3, key: "gc-1", target: .homework)]
        _ = try await sync.sync(specs, window: window, options: SyncOptions())
        let writes = await fake.writeCount()
        let again = try await sync.sync(specs, window: window, options: SyncOptions())
        #expect(again.created == 0 && again.updated == 0 && again.deleted == 0)
        #expect(await fake.writeCount() == writes)
        #expect(await fake.calendarTitles().count == 2)
    }

    @Test func changedEventIsPatched() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "2")], window: window, options: SyncOptions())
        let report = try await sync.sync([day(1, key: "1", title: "Interrogazione"), day(2, key: "2")],
                                         window: window, options: SyncOptions())
        #expect(report.updated == 1 && report.created == 0 && report.deleted == 0)
        #expect(await fake.patches() == 1)
        #expect(await fake.summaries().sorted() == ["Interrogazione", "Verifica"].sorted())
    }

    @Test func removedEventIsDeleted() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "2")], window: window, options: SyncOptions())
        let report = try await sync.sync([day(1, key: "1")], window: window, options: SyncOptions())
        #expect(report.deleted == 1 && report.created == 0 && report.updated == 0)
        let agenda = try #require(defaults.string(forKey: "google.calendar.agenda.id"))
        #expect(await fake.eventCount(agenda) == 1)
    }

    @Test func foreignEventsAreNeverTouched() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1")], window: window, options: SyncOptions())
        let agenda = try #require(defaults.string(forKey: "google.calendar.agenda.id"))
        await fake.addForeignEvent(calendarID: agenda, id: "mio", summary: "Dentista")
        let homework = try #require(defaults.string(forKey: "google.calendar.homework.id"))
        await fake.addForeignEvent(calendarID: homework, id: "mio2", summary: "Calcetto")

        // Con altri specs, con nessuno spec e con i compiti spenti: gli eventi dell'utente restano.
        _ = try await sync.sync([day(5, key: "5")], window: window, options: SyncOptions())
        _ = try await sync.sync([], window: window, options: SyncOptions())
        _ = try await sync.sync([], window: window, options: SyncOptions(includeHomework: false))
        #expect(await fake.summaries(calendarID: agenda) == ["Dentista"])
        #expect(await fake.summaries(calendarID: homework) == ["Calcetto"])
        #expect(await fake.foreignTouches() == 0)
    }

    @Test func homeworkCalendarCleanedWhenDisabled() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "gc-1", target: .homework), day(3, key: "gc-2", target: .homework)],
                                window: window, options: SyncOptions())
        let homework = try #require(defaults.string(forKey: "google.calendar.homework.id"))
        await fake.addForeignEvent(calendarID: homework, id: "mio", summary: "Calcetto")

        let report = try await sync.sync([day(1, key: "1"), day(2, key: "gc-1", target: .homework)],
                                         window: window, options: SyncOptions(includeHomework: false))
        #expect(report.deleted == 2 && report.created == 0)
        #expect(await fake.summaries(calendarID: homework) == ["Calcetto"])
    }

    @Test func homeworkCalendarNotCreatedWhenDisabled() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1")], window: window, options: SyncOptions(includeHomework: false))
        #expect(await fake.calendarTitles() == ["Chalk – Agenda"])
    }

    @Test func windowEndIsExclusive() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        let atStart = spec(key: "inizio", title: "Inizio", start: window.start,
                           end: window.start.addingTimeInterval(3600), allDay: false)
        let atEnd = spec(key: "fine", title: "Fine", start: window.end,
                         end: window.end.addingTimeInterval(3600), allDay: false)
        let report = try await sync.sync([atStart, atEnd], window: window, options: SyncOptions())
        #expect(report.created == 1)
        #expect(await fake.summaries() == ["Inizio"])
    }

    @Test func onlyPermanentRejectionsAreSkipped() {
        #expect(GoogleCalendarSync.isPermanent(GoogleAuthError.http(400, nil)))
        #expect(GoogleCalendarSync.isPermanent(GoogleAuthError.http(404, nil)))
        #expect(GoogleCalendarSync.isPermanent(GoogleAuthError.http(422, nil)))
        for status in [401, 403, 429, 500, 503] {
            #expect(!GoogleCalendarSync.isPermanent(GoogleAuthError.http(status, nil)))
        }
        #expect(!GoogleCalendarSync.isPermanent(GoogleAuthError.notConnected))
        #expect(!GoogleCalendarSync.isPermanent(GoogleAuthError.revoked))
        #expect(!GoogleCalendarSync.isPermanent(GoogleCalendarError.apiNotEnabled))
        #expect(!GoogleCalendarSync.isPermanent(CancellationError()))
    }

    @Test func oneRejectedEventDoesNotBlockTheOthers() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        await fake.reject(summary: "Rifiutato", status: 400)
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        let specs = (1...6).map { day($0, key: "\($0)") } + [day(7, key: "7", title: "Rifiutato")]
        let report = try await sync.sync(specs, window: window, options: SyncOptions())
        #expect(report.created == 6)
        let agenda = try #require(defaults.string(forKey: "google.calendar.agenda.id"))
        #expect(await fake.eventCount(agenda) == 6)

        // Alla sincronizzazione successiva si riprova (qui Google ora lo accetta).
        await fake.reject(summary: "Rifiutato", status: nil)
        let again = try await sync.sync(specs, window: window, options: SyncOptions())
        #expect(again.created == 1 && again.updated == 0 && again.deleted == 0)
        #expect(await fake.eventCount(agenda) == 7)
    }

    @Test func rejectedUpdateIsNotCounted() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "2")], window: window, options: SyncOptions())
        await fake.reject(summary: "Nuovo", status: 422)
        let report = try await sync.sync([day(1, key: "1", title: "Nuovo"), day(2, key: "2", title: "Altro")],
                                         window: window, options: SyncOptions())
        #expect(report.updated == 1)
        #expect(await fake.summaries().sorted() == ["Altro", "Verifica"])
    }

    @Test func authAndRateLimitErrorsStopTheSync() async throws {
        for status in [401, 403, 429, 500] {
            let (defaults, cleanup) = freshDefaults()
            defer { cleanup() }
            let fake = FakeGoogleCalendar()
            await fake.reject(summary: "Rifiutato", status: status)
            let sync = GoogleCalendarSync(api: fake, defaults: defaults)
            await #expect(throws: GoogleAuthError.self) {
                _ = try await sync.sync([day(1, key: "1", title: "Rifiutato")], window: window, options: SyncOptions())
            }
        }
    }

    @Test func homeworkCalendarDeletedByHandIsNotRecreatedWhenDisabled() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "gc-1", target: .homework)], window: window, options: SyncOptions())
        let homework = try #require(defaults.string(forKey: "google.calendar.homework.id"))
        await fake.removeCalendarByHand(homework)

        _ = try await sync.sync([day(1, key: "1")], window: window, options: SyncOptions(includeHomework: false))
        #expect(await fake.calendarTitles() == ["Chalk – Agenda"])
        #expect(defaults.string(forKey: "google.calendar.homework.id") == nil)
    }

    @Test func foreignCalendarWithSameTitleIsNeverUsed() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let foreign = await fake.addForeignCalendar(title: "Chalk – Agenda")
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1")], window: window, options: SyncOptions())
        let agenda = try #require(defaults.string(forKey: "google.calendar.agenda.id"))
        #expect(agenda != foreign)
        #expect(await fake.eventCount(foreign) == 0)
        #expect(await fake.eventCount(agenda) == 1)

        // Neanche la pulizia finale lo tocca.
        try await sync.removeCalendars()
        #expect(await fake.foreignCalendarCount() == 1)
    }

    @Test func removeCalendarsFindsThemByTitleWhenIDsAreLost() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "gc-1", target: .homework)], window: window, options: SyncOptions())
        // Reinstallazione: gli id salvati si perdono, i calendari su Google restano.
        defaults.removeObject(forKey: "google.calendar.agenda.id")
        defaults.removeObject(forKey: "google.calendar.homework.id")
        #expect(await fake.calendarTitles().count == 2)
        try await sync.removeCalendars()
        #expect(await fake.calendarTitles().isEmpty)
    }

    @Test func savedCalendarsAreKnownUntilRemoved() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        #expect(!GoogleCalendarSync.hasSavedCalendars(in: defaults))
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1")], window: window, options: SyncOptions(includeHomework: false))
        // Basta il calendario Agenda.
        #expect(GoogleCalendarSync.hasSavedCalendars(in: defaults))
        try await sync.removeCalendars()
        #expect(!GoogleCalendarSync.hasSavedCalendars(in: defaults))
    }

    @Test func removeCalendarsDeletesBoth() async throws {
        let (defaults, cleanup) = freshDefaults()
        defer { cleanup() }
        let fake = FakeGoogleCalendar()
        let sync = GoogleCalendarSync(api: fake, defaults: defaults)
        _ = try await sync.sync([day(1, key: "1"), day(2, key: "gc-1", target: .homework)], window: window, options: SyncOptions())
        #expect(await fake.calendarTitles().count == 2)
        try await sync.removeCalendars()
        #expect(await fake.calendarTitles().isEmpty)
        #expect(defaults.string(forKey: "google.calendar.agenda.id") == nil)
        #expect(defaults.string(forKey: "google.calendar.homework.id") == nil)
    }
}

/// Un Google Calendar finto, in memoria. Gli eventi si riconoscono dalle proprietà private, come sul vero.
actor FakeGoogleCalendar: GoogleCalendarAPI {
    struct Stored {
        var summary: String
        var properties: [String: String]?
    }

    struct StoredCalendar {
        var title: String
        var events: [String: Stored] = [:]
        /// Un calendario non nostro (stesso nome, o creato con un altro Client ID): per Google non si può leggere.
        var foreign = false
    }

    private var calendars: [String: StoredCalendar] = [:]
    private var counter = 0
    private var inserts = 0
    private var patchCalls = 0
    private var deletes = 0
    private var touchedForeign = 0
    /// Titoli degli eventi che il finto Google rifiuta, con lo stato HTTP da restituire.
    private var rejected: [String: Int] = [:]

    private func nextID(_ prefix: String) -> String {
        counter += 1
        return "\(prefix)\(counter)"
    }

    func findCalendar(title: String, knownID: String?) async throws -> String? {
        if let knownID, let known = calendars[knownID], !known.foreign { return knownID }
        return calendars.first(where: { $0.value.title == title && !$0.value.foreign })?.key
    }

    func ensureCalendar(title: String, knownID: String?) async throws -> String {
        if let found = try await findCalendar(title: title, knownID: knownID) { return found }
        let id = nextID("cal")
        calendars[id] = StoredCalendar(title: title)
        return id
    }

    func events(calendarID: String, window: DateInterval) async throws -> [GoogleEvent] {
        (calendars[calendarID]?.events ?? [:]).map { GoogleEvent(id: $0.key, privateProperties: $0.value.properties) }
    }

    func insert(_ body: GoogleEventBody, calendarID: String) async throws {
        if let status = rejected[body.summary] { throw GoogleAuthError.http(status, "finto") }
        inserts += 1
        let id = nextID("evt")
        calendars[calendarID]?.events[id] = Stored(summary: body.summary, properties: body.extendedProperties.private)
    }

    func patch(eventID: String, body: GoogleEventBody, calendarID: String) async throws {
        if let status = rejected[body.summary] { throw GoogleAuthError.http(status, "finto") }
        patchCalls += 1
        if calendars[calendarID]?.events[eventID]?.properties?["cvKey"] == nil { touchedForeign += 1 }
        calendars[calendarID]?.events[eventID] = Stored(summary: body.summary, properties: body.extendedProperties.private)
    }

    func delete(eventID: String, calendarID: String) async throws {
        deletes += 1
        if calendars[calendarID]?.events[eventID]?.properties?["cvKey"] == nil { touchedForeign += 1 }
        calendars[calendarID]?.events[eventID] = nil
    }

    func deleteCalendar(id: String) async throws {
        calendars[id] = nil
    }

    // Per i test.

    func addForeignEvent(calendarID: String, id: String, summary: String) {
        calendars[calendarID]?.events[id] = Stored(summary: summary, properties: nil)
    }

    func addForeignCalendar(title: String) -> String {
        let id = nextID("altrui")
        calendars[id] = StoredCalendar(title: title, foreign: true)
        return id
    }

    func reject(summary: String, status: Int?) { rejected[summary] = status }
    func removeCalendarByHand(_ id: String) { calendars[id] = nil }
    func foreignCalendarCount() -> Int { calendars.values.filter(\.foreign).count }

    func calendarTitles() -> [String] { calendars.values.filter { !$0.foreign }.map(\.title) }
    func eventCount(_ calendarID: String) -> Int { calendars[calendarID]?.events.count ?? 0 }
    func summaries(calendarID: String) -> [String] { (calendars[calendarID]?.events.values.map(\.summary) ?? []).sorted() }
    func summaries() -> [String] { calendars.values.flatMap { $0.events.values.map(\.summary) } }
    func writeCount() -> Int { inserts + patchCalls + deletes }
    func patches() -> Int { patchCalls }
    func foreignTouches() -> Int { touchedForeign }
}
