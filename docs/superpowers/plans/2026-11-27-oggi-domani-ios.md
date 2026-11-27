# Oggi / Domani con menu a tendina — Piano di implementazione

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** su iOS e iPadOS la sezione "Domani" diventa "Oggi". Tirando giù la pagina si apre una barra ↻ · Domani/Oggi · ↻ che cambia il giorno (al centro) o ricarica (a sinistra o a destra). Icona e nome della scheda cambiano con un'animazione.

**Architecture:** le regole del giorno e la classificazione del gesto sono funzioni pure in ClasseVivaKit, testate con Swift Testing. `AppState` tiene il giorno mostrato (`focusDay`). Un modifier SwiftUI (`PullMenu`) legge di quanto la pagina viene tirata oltre la cima (`onScrollGeometryChange`) e la posizione del dito (`simultaneousGesture(DragGesture)`). Su Mac tutto resta com'è grazie a `#if os(iOS)`.

**Tech Stack:** Swift 6, SwiftUI (iOS/iPadOS 26, macOS 26), Swift Testing, pacchetto locale ClasseVivaKit.

**Spec:** `docs/superpowers/specs/2026-11-27-oggi-domani-ios-design.md`

## Global Constraints

- Mac: nome "Domani", icona `sunrise`, contenuto (`nextSchoolDay`) e trascinamento per aggiornare **invariati**. Tutto il nuovo codice dell'interfaccia va dentro `#if os(iOS)`.
- iPhone **e** iPad hanno il nuovo comportamento (`phoneTabs` e `padTabs`).
- Testi dell'interfaccia in italiano: "Oggi", "Domani", "Aggiorna", "Oggi niente lezioni", "Mostra domani", "Mostra oggi".
- Icone: Oggi = `sun.max`, Domani = `sunrise`.
- Il caso `AppSection.tomorrow` mantiene questo nome: cambiano solo `title` e `symbol` su iOS. Così le scorciatoie e `launchSection` continuano a funzionare.
- Su Linux non c'è il toolchain Swift e ClasseVivaKit importa EventKit e PDFKit: la verifica si fa sulla CI macOS (vedi Task 5) e sul dispositivo dell'utente.

## Review Focus

1. **Scroll normale in cima** (piccolo rimbalzo sotto la soglia): non deve apparire nessuna azione, né cambiare il giorno o ricaricare. → test `pullBelowThresholdIsIdle` (Task 1).
2. **Tirare oltre la soglia e poi risalire prima di rilasciare** annulla l'azione. → test `pullBackBelowThresholdCancels` (Task 1).
3. **App lasciata aperta oltre la mezzanotte, o riaperta il giorno dopo**: il giorno mostrato si ricalcola al ritorno in primo piano. → test `defaultFocusFollowsDate` (Task 1) e chiamata in `scenePhase == .active` (Task 2).
4. **Ricarica chiesta mentre ne è già in corso una**: non ne parte una seconda. → guardia `!state.isRefreshing` (Task 3), verificata a mano (passo 6 del Task 3).
5. **Orario assente** (prima sincronizzazione): si usa lun–ven come oggi e "Oggi" nel weekend mostra "Oggi niente lezioni". → test `defaultFocusWithoutTimetableUsesWeekdays` (Task 1).

---

### Task 1: Regole del giorno e classificazione del gesto in ClasseVivaKit

**Files:**
- Create: `ClasseVivaKit/Sources/ClasseVivaKit/Insights/SchoolDays.swift`
- Create: `ClasseVivaKit/Sources/ClasseVivaKit/Insights/PullMenuTracker.swift`
- Modify: `ClasseViva/App/AppState.swift:845-860` (`schoolWeekdays`, `nextSchoolDay`, `schoolDay(after:)` delegano a `SchoolDays`)
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/SchoolDaysTests.swift`, `ClasseVivaKit/Tests/ClasseVivaKitTests/PullMenuTrackerTests.swift`

**Interfaces:**
- Produces:
  - `public enum FocusDay: Sendable, Hashable { case today, nextSchoolDay }`
  - `public enum SchoolDays`:
    - `static let defaultWeekdays: [Int] = [2, 3, 4, 5, 6]`
    - `static func weekdays(fromTimetable days: [Int]) -> [Int]`: se `days` è vuoto restituisce i giorni di default
    - `static func schoolDay(after date: Date, weekdays: [Int], calendar: Calendar) -> Date`: stesso algoritmo di `AppState.schoolDay(after:)`
    - `static func isSchoolDay(_ date: Date, weekdays: [Int], calendar: Calendar) -> Bool`
    - `static func defaultFocus(now: Date, weekdays: [Int], calendar: Calendar) -> FocusDay`: `.today` se oggi c'è scuola (a qualunque ora), altrimenti `.nextSchoolDay`
  - `public enum PullMenuItem: Sendable, Hashable { case reloadLeft, switchDay, reloadRight }`
  - `public struct PullMenuTracker: Sendable, Equatable`:
    - `public static let armThreshold: Double = 72` (punti di trascinamento oltre la cima)
    - `public static let sideThreshold: Double = 60` (spostamento orizzontale dal punto di partenza)
    - `public init()`
    - `public mutating func update(pull: Double, horizontalOffset: Double)`: `pull` ≥ 0 è quanto la pagina è tirata oltre la cima, `horizontalOffset` è la x attuale del dito meno la x di partenza
    - `public var highlighted: PullMenuItem?`: `nil` sotto la soglia; sopra la soglia `.reloadLeft` se offset ≤ −60, `.reloadRight` se ≥ 60, altrimenti `.switchDay`
    - `public mutating func release() -> PullMenuItem?`: restituisce `highlighted` e azzera lo stato

- [ ] **Step 1: Scrivi i test che falliscono**

```swift
// SchoolDaysTests.swift — calendario Europe/Rome (usa CVDate.calendar)
@Test func defaultFocusOnSchoolDayIsTodayEvenAfterSchool()   // venerdì 2026-11-27 17:30 → .today
@Test func defaultFocusOnWeekendIsNextSchoolDay()            // sabato 2026-11-28 10:00 → .nextSchoolDay
@Test func fridayNextSchoolDayIsMonday()                     // schoolDay(after: venerdì) == lunedì 2026-11-30
@Test func defaultFocusFollowsDate()                         // dom 23:59 → .nextSchoolDay; lun 00:01 → .today
@Test func defaultFocusWithoutTimetableUsesWeekdays()        // weekdays(fromTimetable: []) == [2,3,4,5,6]; sabato → .nextSchoolDay
@Test func saturdaySchoolWhenTimetableHasIt()                // weekdays [2...7], sabato → .today

// PullMenuTrackerTests.swift
@Test func pullBelowThresholdIsIdle()        // update(pull: 71, h: 0) → highlighted == nil; release() == nil
@Test func centerSwitchesDay()               // update(pull: 80, h: 30) → .switchDay
@Test func sidesReload()                     // h: -60 → .reloadLeft; h: 60 → .reloadRight
@Test func pullBackBelowThresholdCancels()   // pull 90 poi pull 40 → release() == nil
@Test func releaseResets()                   // dopo release(), highlighted == nil
```

- [ ] **Step 2:** i test non compilano finché i tipi non esistono (sulla CI: `swift test --package-path ClasseVivaKit` → errore "cannot find 'SchoolDays'").
- [ ] **Step 3:** implementa `SchoolDays` e `PullMenuTracker` con le firme qui sopra. Poi fai delegare ad `AppState` (`schoolWeekdays` → `SchoolDays.weekdays(fromTimetable:)`, `schoolDay(after:)` → `SchoolDays.schoolDay(after:weekdays:calendar:)`), senza cambiarne il comportamento.
- [ ] **Step 4:** verifica sulla CI (Task 5, passo 1): `Test ClasseVivaKit` verde.
- [ ] **Step 5: Commit** — `git commit -m "SchoolDays e PullMenuTracker: regole di Oggi/Domani e classificazione del gesto, con test"`

---

### Task 2: Giorno mostrato in AppState e pagina Oggi

**Files:**
- Modify: `ClasseViva/App/AppState.swift` (enum `AppSection` righe 15-38, proprietà nuove vicino a `nextSchoolDay`)
- Modify: `ClasseViva/App/ClasseVivaApp.swift:54-60` (in `.active` chiama `state.resetFocusDay()`)
- Modify: `ClasseViva/App/AppState.swift:221` e `:275` (dopo aver impostato `section`, chiama `resetFocusDay()`)
- Modify: `ClasseViva/Features/Tomorrow/TomorrowView.swift:11-53`
- Modify: `ClasseViva/App/RootView.swift:186-191` (badge di `.tomorrow` su `state.shownDay`)

**Interfaces:**
- Consumes: `FocusDay`, `SchoolDays.defaultFocus`, `SchoolDays.isSchoolDay` (Task 1)
- Produces (in `AppState`):
  - `var focusDay: FocusDay = .nextSchoolDay`: su Mac non cambia mai
  - `var shownDay: Date`: `.today` → `startOfDay(.now)`, `.nextSchoolDay` → `nextSchoolDay`
  - `func resetFocusDay()`: su iOS `focusDay = SchoolDays.defaultFocus(now: .now, …)`, su Mac non fa nulla
  - `func toggleFocusDay()`: alterna `.today` / `.nextSchoolDay` dentro `withAnimation(.smooth)`
  - `var focusTitle: String`: `.today` → "Oggi"; `.nextSchoolDay` → "Domani" se è domani, altrimenti `Fmt.weekday(day)`
  - `AppSection.title` / `symbol` per `.tomorrow`: su iOS "Oggi"/`sun.max` se `focusDay == .today`, altrimenti "Domani"/`sunrise`. Sono proprietà dell'enum senza accesso allo stato, quindi aggiungi `func title(focus: FocusDay) -> String` e `func symbol(focus: FocusDay) -> String`. `title` e `symbol` restano con i valori Mac attuali.

- [ ] **Step 1:** aggiungi le proprietà e i metodi qui sopra. `TomorrowView` usa `state.shownDay` e `state.focusTitle` (su Mac continua a usare `nextSchoolDay` e il titolo attuale, perché `focusDay` lì resta `.nextSchoolDay` e "Domani"/giorno coincide).
- [ ] **Step 2:** se `focusDay == .today` e oggi non c'è scuola (`!SchoolDays.isSchoolDay`), `TomorrowView` mostra al posto delle schede un `ContentUnavailableView("Oggi niente lezioni", systemImage: "sun.max")`, seguito da `UpcomingDaysCard(after: shownDay)` e `StatsStrip()`.
- [ ] **Step 3:** in `RootView` usa `section.title(focus: state.focusDay)` e `section.symbol(focus: state.focusDay)` per le etichette delle schede (phone e pad). Il badge di `.tomorrow` conta le verifiche di `state.shownDay`.
- [ ] **Step 4:** compila per macOS e iOS sulla CI (Task 5, passo 1), oppure in Xcode sul Mac dell'utente. Tutti e due i build devono essere verdi.
- [ ] **Step 5: Commit** — `git commit -m "iOS: la sezione Domani diventa Oggi, con il giorno mostrato in AppState"`

---

### Task 3: Menu a tendina (prova sul dispositivo per prima)

**Files:**
- Create: `ClasseViva/Features/Tomorrow/PullMenu.swift` (solo `#if os(iOS)`)
- Modify: `ClasseViva/Features/Tomorrow/TomorrowView.swift` (applica `.pullMenu(...)` allo `ScrollView`)
- Modify: `ClasseViva/App/RootView.swift:164-175` (`stack(refreshable: Bool = true, …)`; per `.tomorrow` su iOS passa `false`)

**Interfaces:**
- Consumes: `PullMenuTracker`, `PullMenuItem` (Task 1); `state.toggleFocusDay()`, `state.focusDay`, `state.refresh()`, `state.isRefreshing` (Task 2)
- Produces: `extension View { func pullMenu(centerTitle: String, centerSymbol: String, onSwitch: @escaping () -> Void, onReload: @escaping () -> Void) -> some View }`

- [ ] **Step 1: Prova (approccio A).** In `PullMenu.swift` un `ViewModifier` che:
  - legge il trascinamento oltre la cima con `.onScrollGeometryChange(for: Double.self) { max(0, -($0.contentOffset.y + $0.contentInsets.top)) }`;
  - legge il dito con `.simultaneousGesture(DragGesture(minimumDistance: 0))`: `horizontalOffset = value.location.x - value.startLocation.x` e su `onEnded` chiama `tracker.release()`;
  - mostra in `.overlay(alignment: .top)` la barra con tre bottoni (↻ `arrow.clockwise` · centro · ↻), visibile in proporzione a `pull / armThreshold`. Il bottone evidenziato ha un cerchio `glassEffect`, come in Chrome;
  - esegue `.sensoryFeedback(.selection, trigger: tracker.highlighted)`;
  - al rilascio: `.switchDay` → `onSwitch()`; `.reloadLeft`/`.reloadRight` → `onReload()`.
  Centro: su Oggi "Domani" con `sunrise`, su Domani "Oggi" con `sun.max`.
- [ ] **Step 2:** in `TomorrowView` aggiungi `.pullMenu(…, onSwitch: state.toggleFocusDay, onReload: { guard !state.isRefreshing else { return }; Task { await state.refresh() } })`. In `RootView` togli `.refreshable` solo dalla scheda `.tomorrow` su iOS.
- [ ] **Step 3: Verifica sul dispositivo (l'utente, con IPA della CI o Xcode).** Controlla che:
  (a) lo scroll normale sia identico a prima;
  (b) tirando giù appaia la barra e il cerchio segua il dito a sinistra, al centro e a destra;
  (c) rilasciando al centro cambi il giorno e ai lati si ricarichi;
  (d) risalendo prima di rilasciare non succeda nulla.
  **Se (b) non funziona** (il gesto simultaneo non riceve il movimento orizzontale mentre la pagina scorre), passa all'approccio C: un `UIViewRepresentable` invisibile che trova la `UIScrollView` antenata e aggiunge un target al suo `panGestureRecognizer` per leggere `location(in:)`. Il resto del modifier non cambia.
- [ ] **Step 4:** su iPad prova sia in orizzontale sia con la barra laterale: stesso comportamento.
- [ ] **Step 5:** VoiceOver. Sullo `ScrollView` aggiungi `.accessibilityAction(named: "Mostra domani"/"Mostra oggi")` e `.accessibilityAction(named: "Aggiorna")`.
- [ ] **Step 6:** prova a mano il Review Focus 4: avvia una ricarica e ripeti subito il gesto. Non deve partire una seconda ricarica (l'indicatore di caricamento resta uno solo).
- [ ] **Step 7: Commit** — `git commit -m "iOS: menu a tendina su Oggi per cambiare giorno o ricaricare"`

---

### Task 4: Animazione della scheda e transizione della pagina

**Files:**
- Modify: `ClasseViva/App/RootView.swift` (etichette delle schede)
- Modify: `ClasseViva/Features/Tomorrow/TomorrowView.swift`
- Modify: `ClasseViva/App/Autotest.swift:68-72`

**Interfaces:**
- Consumes: `state.focusDay`, `AppSection.title(focus:)`, `symbol(focus:)` (Task 2)

- [ ] **Step 1:** nell'etichetta della scheda `.tomorrow` usa `Label { Text(title) } icon: { Image(systemName: symbol).contentTransition(.symbolEffect(.replace)) }` e `.animation(.smooth, value: state.focusDay)`. Se la barra di sistema non anima l'icona, va bene il cambio semplice (lo dice la spec).
- [ ] **Step 2:** il contenuto della pagina cambia con `.id(state.focusDay)` e `.transition(.push(from: focusDay == .today ? .leading : .trailing))`: Domani entra da destra, Oggi da sinistra.
- [ ] **Step 3:** nell'autotest, dopo il giro delle sezioni, aggiungi `state.section = .tomorrow; state.toggleFocusDay(); await step("Domani dal menu")` e poi `state.toggleFocusDay(); await step("di nuovo Oggi")`. Il passo si limita a non bloccare l'interfaccia per più di un secondo.
- [ ] **Step 4:** verifica sulla CI (Task 5) che l'autotest iOS sia verde, poi sul dispositivo che l'animazione si veda.
- [ ] **Step 5: Commit** — `git commit -m "iOS: animazione Oggi/Domani sulla scheda e sulla pagina; passo nell'autotest"`

---

### Task 5: Verifica sulla CI e IPA

- [ ] **Step 1:** la CI parte da sola solo su `main`. Avvia a mano il workflow **CI** sul branch `claude/sharp-cannon-pjt6av` (GitHub › Actions › CI › Run workflow, o `actions_run_trigger` con `ref` il branch). Devono essere verdi: Test ClasseVivaKit, Build macOS, Build iOS, autotest iPhone.
- [ ] **Step 2:** avvia **IPA** sullo stesso branch e passa all'utente il link agli artifact per la prova sul telefono (Task 3, passo 3).
- [ ] **Step 3:** aggiorna il README (riga "**Domani**" e paragrafo iPhone): su iPhone e iPad la prima sezione è "Oggi", tirando giù si passa a Domani o si ricarica. Commit `"README: Oggi e menu a tendina su iPhone e iPad"`.
