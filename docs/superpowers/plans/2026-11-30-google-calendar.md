# Google Calendar come destinazione degli eventi — Piano di implementazione

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** su iPhone e iPad la configurazione iniziale chiede dove salvare gli eventi (Calendario di sistema o Google Calendar); scegliendo Google l'app fa l'accesso a Google lì, crea i due calendari "ClasseViva – Agenda" e "ClasseViva – Compiti" e li sincronizza con l'API di Google Calendar.

**Architecture:** la parte che decide cosa scrivere esiste già e non cambia (`SyncPlanner.specs` produce `CalendarItemSpec`, `SyncPlanner.plan` confronta con quello che c'è). Si aggiungono in `ClasseVivaKit`: permessi Google per funzione (Classroom, Calendario), la traduzione `CalendarItemSpec` ↔ evento Google, un client dell'API dietro un protocollo (così la sincronizzazione si prova con un finto client) e la sincronizzazione `GoogleCalendarSync`. `AppState.syncCalendar()` sceglie tra Apple e Google in base a una preferenza; le schermate (configurazione iniziale e Impostazioni) sono solo iOS.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, `URLSession`, API REST di Google Calendar v3, OAuth 2.0 con PKCE già presente (`GoogleOAuth`).

**Spec:** `docs/superpowers/specs/2026-11-30-google-calendar-design.md`

## Global Constraints

- **Mac intatto**: opzione, schermate e comportamento nuovi solo dentro `#if os(iOS)`. Su Mac `calendarDestination` è sempre `.apple`.
- **Calendario di sistema invariato**: `CalendarSyncService` e `SyncPlanner` non cambiano comportamento. Chi sceglie Apple non vede differenze.
- **Un solo accesso Google** (un solo `GoogleTokens` nel Portachiavi, servizio `ClasseViva.google`) per Classroom e Calendario.
- Permessi: `https://www.googleapis.com/auth/calendar.app.created` e `https://www.googleapis.com/auth/calendar.calendarlist.readonly` per il Calendario; quelli di Classroom restano `classroom.courses.readonly` e `classroom.coursework.me.readonly`. Sempre con `include_granted_scopes=true`.
- Titoli dei calendari: `ClasseViva – Agenda` e `ClasseViva – Compiti` (identici a quelli Apple).
- Proprietà private degli eventi Google: `cvKey`, `cvHash`, `cvTarget` (`agenda` o `homework`). Un evento senza `cvKey` non si modifica né si cancella mai.
- Fuso degli eventi con orario: `Europe/Rome`. Eventi di tutto il giorno: `date` di inizio e `date` di fine **esclusiva** (giorno dopo).
- Avvisi: `reminders.useDefault = false`, un solo `popup` con `minutes = -alarmOffset / 60`, al massimo 40320 (limite di Google); nessun avviso se `alarmOffset == nil`.
- Interfaccia in italiano, niente testi superflui, tema scuro prima del chiaro. Nessun dato personale nel repository (test con dati inventati).
- Commit a nome di Massimo Jan Conte, senza righe Co-Authored-By o Claude-Session, non firmati. Link diretto all'artifact per l'IPA.
- Senza Swift in cloud: i test e la compilazione si verificano con la CI (`ci.yml` per i test, `ipa.yml` per compilare). Autotest iPhone: oggi rosso anche su `main` per blocchi del Calendario (1700 ms): non è di questo lavoro.

## Review Focus

1. **Eventi dell'utente nei nostri calendari** (aggiunti a mano dall'utente): mai modificati né cancellati. → test `foreignEventsAreNeverTouched` (Task 4).
2. **Seconda sincronizzazione senza novità**: nessuna scrittura. → test `secondSyncDoesNothing` (Task 4).
3. **Accesso scaduto o revocato**: l'app dice di collegarsi di nuovo, senza ripetere richieste all'infinito; un token vecchio senza il permesso richiesto conta come "non collegato". → test `legacyTokensCountAsClassroomOnly`, `statusMapsToNotConnected` (Task 1 e 3).
4. **Limite di richieste di Google** durante la prima sincronizzazione (centinaia di eventi): nuovi tentativi con attesa crescente, massimo 5. → test `retryDelayGrowsAndStops` (Task 3).
5. **Avvisi oltre il limite** (es. "un giorno prima" per un evento di tutto il giorno) e **orario estivo/invernale**. → test `reminderIsClampedToGoogleLimit` e `timedEventKeepsRomeZoneAcrossDST` (Task 2).
6. **Scollegare Classroom non deve scollegare il Calendario** (e viceversa), e "Esci e rimuovi i calendari" deve togliere i calendari da Google. → rilettura del reviewer e prova a mano (Task 5 e 7).

---

### Task 1: Permessi Google per funzione

**Files:**
- Modify: `ClasseVivaKit/Sources/ClasseVivaKit/Classroom/GoogleOAuth.swift`
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/GoogleCalendarTests.swift` (nuovo)

**Interfaces:**
- Produces:
  - `public enum GoogleFeature: String, Codable, Sendable, CaseIterable { case classroom, calendar }` con `public var scopes: [String]`.
  - `GoogleOAuth.scopes(for features: Set<GoogleFeature>) -> [String]`: `openid`, `email` più i permessi delle funzioni, in ordine stabile.
  - `GoogleOAuth.makeRequest(clientID: String, features: Set<GoogleFeature> = [.classroom]) throws -> Request` (aggiunge `include_granted_scopes=true`; il comportamento con il solo argomento `clientID` resta quello di oggi).
  - `GoogleTokens.scope: String?` (permessi concessi, dalla risposta di Google) e `GoogleTokens.has(_ feature: GoogleFeature) -> Bool`: se `scope == nil` (token salvato da una versione precedente) vale solo `.classroom`.

- [ ] **Step 1: Test** (in `GoogleCalendarTests`, suite "Google Calendar"): `scopesPerFeature` (`scopes(for: [.calendar])` contiene i due permessi del Calendario e non quelli di Classroom; `[.classroom, .calendar]` li contiene tutti), `requestAsksIncrementalConsent` (l'URL di `makeRequest(..., features: [.calendar])` contiene `include_granted_scopes=true` e il permesso `calendar.app.created`), `legacyTokensCountAsClassroomOnly` (token con `scope == nil`: `has(.classroom)` vero, `has(.calendar)` falso), `tokensWithCalendarScope` (`scope` con i due permessi: `has(.calendar)` vero, `has(.classroom)` falso).
- [ ] **Step 2: Implementare** firme sopra. `TokenResponse` legge anche `scope`; `finish` lo salva in `GoogleTokens.scope`; `refreshed` lo conserva. `GoogleTokens` resta decodificabile da quelli già nel Portachiavi (campo opzionale).
- [ ] **Step 3: Commit e CI**: `ci.yml` sul branch, atteso "Test ClasseVivaKit" verde.

### Task 2: Da `CalendarItemSpec` a evento Google

**Files:**
- Create: `ClasseVivaKit/Sources/ClasseVivaKit/Sync/GoogleCalendarMapping.swift`
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/GoogleCalendarTests.swift`

**Interfaces:**
- Consumes: `CalendarItemSpec`, `CalendarTarget`, `ExistingItem` (da `SyncPlanner.swift`).
- Produces:
  - `public struct GoogleEventBody: Codable, Sendable, Equatable` (summary, description, start, end, reminders, extendedProperties.private).
  - `public struct GoogleEvent: Decodable, Sendable` (`id: String`, `extendedProperties.private: [String: String]?`).
  - `GoogleCalendarMapping.body(for spec: CalendarItemSpec) -> GoogleEventBody`.
  - `GoogleCalendarMapping.existingItem(from event: GoogleEvent, target: CalendarTarget) -> ExistingItem?`: `nil` se manca `cvKey` (evento nostro non riconoscibile = non nostro); `hash` da `cvHash` (vuoto se manca); `identifier` = `event.id`.

- [ ] **Step 1: Test**: `allDayEndIsExclusive` (spec di tutto il giorno 3 dic 2026 → `start.date == "2026-12-03"`, `end.date == "2026-12-04"`, niente `dateTime`), `timedEventKeepsRomeZoneAcrossDST` (evento delle 10:00 del 30 mar 2026 e del 26 ott 2026 → `dateTime` con offset corretto e `timeZone == "Europe/Rome"`), `reminderMinutesFromOffset` (`alarmOffset == -3600` → 60), `noReminderWhenNoOffset` (`reminders.useDefault == false`, nessun override), `reminderIsClampedToGoogleLimit` (`-60 * 24 * 60 * 60` → 40320), `markerRoundTrip` (`body(for:)` poi `existingItem` dà la stessa chiave, lo stesso `contentHash` e il target), `eventsWithoutKeyAreNotOurs` (`existingItem` → `nil`).
- [ ] **Step 2: Implementare** le due funzioni e le strutture sopra; `summary` = `spec.title`, `description` = `spec.notes`, proprietà private `cvKey = spec.key`, `cvHash = spec.contentHash`, `cvTarget = spec.target.rawValue`. Le date `dateTime` in formato RFC 3339 con `CVDate.calendar`.
- [ ] **Step 3: Commit.**

### Task 3: Client dell'API di Google Calendar

**Files:**
- Create: `ClasseVivaKit/Sources/ClasseVivaKit/Sync/GoogleCalendarClient.swift`
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/GoogleCalendarTests.swift`

**Interfaces:**
- Consumes: `GoogleEventBody`, `GoogleEvent` (Task 2), `GoogleOAuth.refreshed/store`, `GoogleAuthError`.
- Produces:
  - `public protocol GoogleCalendarAPI: Sendable` con: `ensureCalendar(title: String, knownID: String?) async throws -> String`; `events(calendarID: String, window: DateInterval) async throws -> [GoogleEvent]`; `insert(_ body: GoogleEventBody, calendarID: String) async throws`; `patch(eventID: String, body: GoogleEventBody, calendarID: String) async throws`; `delete(eventID: String, calendarID: String) async throws`; `deleteCalendar(id: String) async throws`.
  - `public actor GoogleCalendarClient: GoogleCalendarAPI`, `init(clientID: String, clientSecret: String?, tokens: GoogleTokens)`. Rinnova da solo l'access token (come `ClassroomClient`) e salva con `GoogleOAuth.store`.
  - `static func retryDelay(status: Int, reason: String?, attempt: Int) -> TimeInterval?` (nil = non riprovare).
  - `static func error(status: Int, message: String?) -> GoogleAuthError` (401 → `.notConnected`; altri → `.http`).

- [ ] **Step 1: Test**: `retryDelayGrowsAndStops` (per 429, 503 e 403 con motivo `rateLimitExceeded` o `userRateLimitExceeded` l'attesa cresce con `attempt` e dopo il 5° tentativo è `nil`; per 403 `forbidden` e 404 è `nil`), `statusMapsToNotConnected` (401 → `.notConnected`, 500 → `.http(500, …)`).
- [ ] **Step 2: Implementare** il client: `ensureCalendar` prova `knownID` con `GET calendars/{id}`; se manca (404) cerca per titolo in `users/me/calendarList` (solo calendari di cui l'utente è proprietario) e, se non c'è, `POST calendars` con `summary` e `timeZone: "Europe/Rome"`. `events` legge tutte le pagine (`maxResults=2500`, `singleEvents=true`, `timeMin`/`timeMax`). `insert`, `patch`, `delete` con `retryDelay`. `delete` di un evento già assente (404/410) non è un errore.
- [ ] **Step 3: Commit.**

### Task 4: Sincronizzazione con Google

**Files:**
- Create: `ClasseVivaKit/Sources/ClasseVivaKit/Sync/GoogleCalendarSync.swift`
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/GoogleCalendarTests.swift` (con un finto `GoogleCalendarAPI` in memoria, definito nel file di test)

**Interfaces:**
- Consumes: `GoogleCalendarAPI` (Task 3), `GoogleCalendarMapping` (Task 2), `SyncPlanner.plan`, `SyncReport`, `SyncOptions`.
- Produces: `public struct GoogleCalendarSync: Sendable` con `init(api: any GoogleCalendarAPI, defaults: UserDefaults = .standard)`; `func sync(_ specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions) async throws -> SyncReport`; `func removeCalendars() async throws`. Gli ID dei calendari stanno in `defaults` con chiavi `google.calendar.agenda.id` e `google.calendar.homework.id`.

- [ ] **Step 1: Test** con il finto client (calendari in memoria, un'istanza di `UserDefaults(suiteName:)` per ogni test): `firstSyncCreatesEverything` (crea i due calendari e tutti gli eventi, `report.created == n`), `secondSyncDoesNothing` (stessi specs → `created/updated/deleted == 0`), `changedEventIsPatched` (stessa chiave, titolo diverso → una `patch`), `removedEventIsDeleted`, `foreignEventsAreNeverTouched` (un evento senza `cvKey` già nel calendario resta lì dopo qualsiasi sincronizzazione, anche se gli specs sono vuoti), `homeworkCalendarCleanedWhenDisabled` (con `includeHomework == false` gli eventi `cvTarget == homework` si cancellano, quelli dell'utente no), `removeCalendarsDeletesBoth`.
- [ ] **Step 2: Implementare** `sync`: per ogni destinazione (`agenda`, `homework` se serve o se il calendario esiste già) `ensureCalendar` e lettura eventi; `existing` = `GoogleCalendarMapping.existingItem`; `SyncPlanner.plan`; `insert` per `create`, `patch` per `update`, `delete` per `delete`, a gruppi di 4 con `withThrowingTaskGroup`. Il `SyncReport` conta come quello di Apple.
- [ ] **Step 3: Commit e CI** (`ci.yml`: "Test ClasseVivaKit" verde con tutti i test di `GoogleCalendarTests`).

### Task 5: `AppState` — accesso e destinazione

**Files:**
- Modify: `ClasseViva/App/AppState.swift` (`Prefs`, init riga ~201, `syncCalendar` riga ~411, `finishClassroomLogin`/`disconnectClassroom` riga ~545-570, `logout` riga ~273)

**Interfaces:**
- Consumes: Task 1–4.
- Produces (tutto dentro `#if os(iOS)` salvo dove detto):
  - `Prefs.calendarDestination = "calendarDestination"` (`"apple"` default o `"google"`).
  - `enum CalendarDestination: String { case apple, google }` e `var calendarDestination: CalendarDestination` (su Mac sempre `.apple`, fuori da `#if`).
  - `func googleLoginRequest(features: Set<GoogleFeature>) throws -> GoogleOAuth.Request` e `func finishGoogleLogin(callback: URL, request: GoogleOAuth.Request) async`: salva i token, aggiorna `classroom` se i token hanno `.classroom`, tiene `googleEmail: String?`.
  - `var isGoogleCalendarConnected: Bool` (token con `.calendar`).
  - `func setCalendarDestination(_ destination: CalendarDestination, removeFromPrevious: Bool) async`.
  - `func disconnectGoogle() async`.

- [ ] **Step 1: Init**: il client Classroom si crea solo se i token hanno `.classroom`; `googleEmail` dai token.
- [ ] **Step 2: `syncCalendar()`**: se `calendarDestination == .google` salta la richiesta del permesso del Calendario di sistema, costruisce `GoogleCalendarSync(api: GoogleCalendarClient(...))` e chiama `sync` con gli stessi `specs`, `window` e `options`; errori di accesso → `calendarError = "Accesso a Google scaduto: collegati di nuovo."` (`GoogleAuthError.notConnected`). Con `.apple` il codice di oggi, intatto.
- [ ] **Step 3: Classroom e Google insieme**: `disconnectClassroom()` toglie solo il client Classroom e i compiti; `GoogleOAuth.forget()` solo se il Calendario non usa Google. `disconnectGoogle()` simmetrico.
- [ ] **Step 4: Logout**: `logout(removeCalendars: true)` toglie anche i calendari da Google (`GoogleCalendarSync.removeCalendars()`) se la destinazione è Google; i token si conservano per non perdere il Client ID.
- [ ] **Step 5: Compilare**: push e `ipa.yml` `success`; commit "AppState: destinazione degli eventi e accesso a Google".

### Task 6: Configurazione iniziale e Impostazioni

**Files:**
- Modify: `ClasseViva/Features/Onboarding/OnboardingViews.swift` (`CalendarOnboardingView`)
- Modify: `ClasseViva/Features/Settings/SettingsView.swift` (`CalendarSettings`)
- Create: `ClasseViva/Features/Onboarding/GoogleCalendarLoginCard.swift` (solo iOS)

**Interfaces:**
- Consumes: Task 5.
- Produces: `GoogleCalendarLoginCard(features: Set<GoogleFeature>, onConnected: () -> Void)`: campo Client ID (e secret opzionale, `Prefs.googleClientID`/`googleClientSecret`), guida a 6 passi (gli stessi di `ClassroomSetupCard` più "attiva anche **Google Calendar API**"), pulsante "Accedi con Google" (`webAuthenticationSession`, come `ClassroomSetupCard.connect()`), errori in arancione. Non si modifica `ClassroomSetupCard` (condivisa con Mac).

- [ ] **Step 1: Configurazione iniziale (iOS)**: sopra le due `FeatureRow`, selettore a due voci "Calendario di sistema" / "Google Calendar" (`@AppStorage(Prefs.calendarDestination)`). Con Google: al posto di "Consenti accesso al Calendario" e del selettore Account compare `GoogleCalendarLoginCard` con `features = includeHomework ? [.calendar, .classroom] : [.calendar]`; a login fatto appaiono "Collegato come <email>" e "Sincronizza e inizia". Con Calendario di sistema: tutto com'è oggi. Su Mac la vista non cambia.
- [ ] **Step 2: Impostazioni › Calendario (iOS)**: sezione "Dove salvare" con lo stesso selettore; al cambio un `confirmationDialog` "Togliere i calendari ClasseViva dal posto precedente?" (due pulsanti: "Togli" e "Lascia") che chiama `setCalendarDestination(_:removeFromPrevious:)`. Con Google collegato: email, "Scollega Google" (`disconnectGoogle()`); le righe del permesso del Calendario di sistema e "Crea i calendari in" non compaiono.
- [ ] **Step 3: Compilare** (`ipa.yml` `success`) e commit.

### Task 7: Verifica e documenti

**Files:**
- Modify: `docs/riepilogo.md` (sezione "Funzioni aggiunte", una voce; sezione "Da provare con l'account vero")

- [ ] **Step 1: CI completa** (`ci.yml`): "Test ClasseVivaKit", "Build macOS", "Build iOS" verdi.
- [ ] **Step 2: Rilettura del diff**: niente di nuovo fuori da `#if os(iOS)` che cambi il Mac; `CalendarSyncService` e `SyncPlanner` invariati.
- [ ] **Step 3: Riepilogo**: voce "Google Calendar" e, in "Da provare con l'account vero": scelta in configurazione iniziale con login Google, creazione dei due calendari, seconda sincronizzazione senza duplicati, cambio destinazione, "Esci e rimuovi i calendari", e **verifica dei permessi in Google Cloud Console** (`calendar.app.created` e `calendar.calendarlist.readonly`).
- [ ] **Step 4: IPA**: `ipa.yml` e **link diretto** all'artifact.
