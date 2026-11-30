# Ore di assenza ufficiali dal registro web — Piano

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mostrare nelle Assenze il totale ufficiale di ore di assenza letto dalla scheda Sintetica del registro web, aggiornato a ogni sincronizzazione, senza stime.

**Architecture:** Una funzione pura in `ClasseVivaKit` estrae "ore di assenza: N" dall'HTML; `LibrettoWebClient` scarica la pagina con la sessione web già usata per il libretto; `AppState.refresh()` salva l'ultimo valore valido nello snapshot; la scheda Assenze mostra quel valore (con data se non è di oggi) o "Non disponibile".

**Tech Stack:** Swift 6.2, SwiftUI, Swift Testing. Qui non c'è l'SDK Apple: la logica pura si prova con Swift per Linux in una cartella scratch; la verifica vera è la CI su macOS (minuti GitHub esauriti fino al 1° dicembre).

**Spec:** `docs/superpowers/specs/2026-11-29-ore-assenza-ufficiali-design.md` (pagina, sessione, regex e varianti in `docs/sintetica-ore-assenza.md`).

## Global Constraints

- Mai mostrare un numero ricostruito: niente "~" e niente ore per singolo evento. Valore mancante = ultimo valore ufficiale con la data, oppure `Non disponibile`. Mai 0 al posto del dato mancante.
- Il limite resta 264 (frequenta o attività alternativa) e 256 (esce durante religione): `AnnualHours.maxAbsentHours(leavingReligion:)`. La percentuale si calcola sul monte ore dell'utente (1056 o 1024), non su quella del registro.
- Pagina: `GET https://web.spaggiari.eu/tic/app/default/consultasingolo.php`, nessun parametro. Mai chiamare `regassenzeins_giu.php` né altre richieste che scrivono.
- Account genitore: non si legge il numero (non verificato); resta l'ultimo valore o `Non disponibile`.
- Con CIE/SPID non si rifà il login; con password si rifà una volta.
- Commit a nome di Massimo Jan Conte, in italiano, senza righe Co-Authored-By o Claude-Session. Niente push finché la revisione non è fatta.
- Niente sottotitoli o testi superflui nell'interfaccia. Il numero cambia anche su Mac (accettato dall'utente).

## Review Focus

1. La pagina risponde 200 ma è il login (sessione scaduta): nessun numero, un solo nuovo tentativo con password, mai 0.
2. Frase assente (nessuna assenza o pagina cambiata): `nil`, il valore precedente resta, non diventa 0.
3. Numero con decimali, virgola o `&nbsp;`: letto bene.
4. CIE scaduta: nessun nuovo login automatico, l'ultimo valore resta con la sua data.
5. Logout o cambio account: il valore salvato sparisce (un altro studente sullo stesso telefono non vede le ore del precedente).

---

### Task 1: Lettura della pagina Sintetica (ClasseVivaKit)

**Files:**
- Create: `ClasseVivaKit/Sources/ClasseVivaKit/LibrettoWeb/SinteticaPage.swift`
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/SinteticaPageTests.swift`

**Interfaces:**
- Produces:
  - `public struct OfficialAbsenceHours: Codable, Sendable, Equatable { public let hours: Double; public let readAt: Date; public init(hours: Double, readAt: Date) }`
  - `public enum SinteticaPage { public static func parse(html: String) -> Double?; public static func isLogin(html: String) -> Bool }`

- [ ] **Step 1: Write the failing tests** (Swift Testing, HTML inventato)
  - `parsesIntegerHours`: `ore di assenza: 37  (3.50 %)` → 37.
  - `parsesDecimalWithComma`: `ore di assenza: 12,5  (1,18 %)` → 12.5.
  - `parsesNonBreakingSpaces`: `ore di assenza:&nbsp;37&nbsp;(&nbsp;3.50&nbsp;%&nbsp;)` → 37.
  - `parsesZero`: `ore di assenza: 0  (0.00 %)` → 0 (un vero zero è valido).
  - `missingPhraseIsNil`: pagina con `skeda_sintesi` ma senza la frase → nil.
  - `loginPageIsDetected`: HTML con titolo `Login CVV Classeviva` e senza `skeda_sintesi` → `isLogin` true; pagina con `skeda_sintesi` → false.
- [ ] **Step 2: Run to verify they fail.** Run: harness Linux (`swiftc` sul file + test), oppure `ci.yml`. Expected: FAIL, `SinteticaPage` non esiste.
- [ ] **Step 3: Implement** `SinteticaPage.parse(html:)` con l'espressione di `docs/sintetica-ore-assenza.md` (match.1 come `Double`, virgola → punto) e `isLogin(html:)` = contiene "Login CVV" e non contiene `skeda_sintesi`.
- [ ] **Step 4: Run to verify they pass.** Expected: PASS.
- [ ] **Step 5: Commit** `git add ClasseVivaKit/Sources/ClasseVivaKit/LibrettoWeb/SinteticaPage.swift ClasseVivaKit/Tests/ClasseVivaKitTests/SinteticaPageTests.swift` e `git commit -m "Sintetica: lettura delle ore di assenza ufficiali dalla pagina del registro web"`.

### Task 2: Download della pagina e salvataggio nello snapshot

**Files:**
- Modify: `ClasseVivaKit/Sources/ClasseVivaKit/LibrettoWeb/LibrettoWeb.swift` (dentro `LibrettoWebClient`)
- Modify: `ClasseVivaKit/Sources/ClasseVivaKit/Persistence/SnapshotStore.swift` (`Snapshot`)
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/SinteticaPageTests.swift`

**Interfaces:**
- Consumes: `SinteticaPage.parse`, `SinteticaPage.isLogin`, `OfficialAbsenceHours` (Task 1).
- Produces:
  - `LibrettoWebClient.officialAbsenceHours() async throws -> OfficialAbsenceHours?` — `nil` se la pagina non contiene il numero.
  - `Snapshot.officialAbsenceHours: OfficialAbsenceHours?`, letto con `decodeIfPresent` (cache vecchie leggibili).

- [ ] **Step 1: Write the failing test** `snapshotWithoutOfficialHoursStillDecodes`: un JSON di `Snapshot` senza il campo si decodifica con `officialAbsenceHours == nil`; con il campo, andata e ritorno invariati.
- [ ] **Step 2: Run to verify it fails.** Expected: FAIL, campo mancante.
- [ ] **Step 3: Implement** `Snapshot.officialAbsenceHours` (propria `CodingKeys`/`init(from:)` come gli altri campi) e `LibrettoWebClient.officialAbsenceHours()`: se non c'è sessione fa `login()` (con CIE lancia `LibrettoError.webSessionExpired`); GET dell'URL sopra con gli header del client; se `SinteticaPage.isLogin` e non c'è CIE, `login()` una volta e riprova; con CIE scaduta lancia `webSessionExpired`; altrimenti `SinteticaPage.parse` → `OfficialAbsenceHours(hours:readAt: .now)`. Nessuna richiesta che scrive. Log con `Log.write(.api, ...)` senza numeri o ID.
- [ ] **Step 4: Run to verify it passes.** Expected: PASS (la parte di rete si vede in revisione e con un accesso vero).
- [ ] **Step 5: Commit** `git commit -m "Ore ufficiali: download della scheda Sintetica e salvataggio nello snapshot"`.

### Task 3: Aggiornamento a ogni sincronizzazione

**Files:**
- Modify: `ClasseViva/App/AppState.swift` (`refresh()` e `logout`)

**Interfaces:**
- Consumes: `LibrettoWebClient.officialAbsenceHours()`, `Snapshot.officialAbsenceHours` (Task 2).
- Produces: `AppState.officialAbsenceHours: OfficialAbsenceHours?` (legge `snapshot.officialAbsenceHours`).

- [ ] **Step 1:** In `refresh()`, dopo `persist(next)`, chiama `await refreshOfficialHours()`. Il menu a tendina (↻ ai lati) e il ricaricamento manuale usano già `refresh()`.
- [ ] **Step 2: Implement** `private func refreshOfficialHours() async`: esce in demo; esce se `parentCredentials != nil`; imposta `libretto.useWebSession(cieSession)` e `setCredentials(credentials)`; se `officialAbsenceHours()` restituisce un valore lo mette in `snapshot.officialAbsenceHours` e salva con `persist`; errori e `nil` lasciano il valore precedente (log senza dati). Non deve mai far fallire `refresh()`.
- [ ] **Step 3:** `logout` azzera `snapshot` (già fa `SnapshotStore.clear()` e `snapshot = Snapshot()`): verifica che il valore ufficiale sparisca anche in memoria.
- [ ] **Step 4: Verify.** Run: `ipa.yml` (compila) e, dopo il 1° dicembre, `ci.yml`. Expected: successo. Con un accesso vero: il numero coincide con quello del registro.
- [ ] **Step 5: Commit** `git commit -m "Ore ufficiali: lettura a ogni sincronizzazione, anche dal menu a tendina"`.

### Task 4: Scheda Assenze senza stime

**Files:**
- Modify: `ClasseViva/Features/Absences/AbsencesView.swift` (`HoursCard`, riga dell'assenza)

**Interfaces:**
- Consumes: `AppState.officialAbsenceHours`, `AppState.absenceStats.annualHours`/`maxAbsentHours` (limite 264/256), `AnnualHours.maxAbsentHours(leavingReligion:)`.

- [ ] **Step 1:** `HoursCard` mostra le ore ufficiali al posto di `stats.absentHours`; niente "~". La percentuale = ore ufficiali / monte ore dell'utente; barra e "N / 264" (o 256) con le ore ufficiali; "Limite raggiunto" a ore ≥ limite.
- [ ] **Step 2:** Se la data di lettura non è oggi, una riga piccola "aggiornato il 27/11" (formato breve, locale italiano). Senza dato: al posto del numero "Non disponibile", anello vuoto e "–" nella percentuale.
- [ ] **Step 3:** Nelle righe delle singole assenze non si mostrano più ore ricostruite né "~" (resta la data, il tipo e lo stato della giustificazione).
- [ ] **Step 4: Verify.** Run: `ipa.yml`, poi `ci.yml` con gli screenshot della pagina Assenze. Expected: compilazione verde; schermata con numero, data se vecchio, "Non disponibile" nei dati demo (in demo non si legge la pagina).
- [ ] **Step 5: Commit** `git commit -m "Assenze: totale ufficiale del registro al posto della stima"`.
