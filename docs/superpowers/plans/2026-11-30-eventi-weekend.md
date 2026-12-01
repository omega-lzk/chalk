# Eventi del weekend sul primo giorno utile — Piano di implementazione

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** su iPhone e iPad un evento dell'agenda caduto in un giorno non mostrato (sabato, domenica, un giorno senza lezione) compare sul primo giorno mostrato dopo, con l'etichetta grigia "da sabato" / "da domenica".

**Architecture:** la regola ("da quali giorni prende gli eventi questo giorno" e il testo dell'etichetta) è logica pura in `ClasseVivaKit` (`SchoolDays`), testata con Swift Testing. `AppState` espone tre funzioni che la applicano agli eventi già raggruppati per giorno (`agendaByDay`, che non cambia). Le viste di Oggi/Domani e dell'Agenda leggono da lì e mostrano l'etichetta. La data salvata dell'evento non si tocca; su Mac le funzioni restituiscono quello di prima.

**Tech Stack:** Swift 6, SwiftUI (iOS/iPadOS 26, macOS 26), Swift Testing, pacchetto locale ClasseVivaKit.

**Spec:** `docs/superpowers/specs/2026-11-30-eventi-weekend-design.md`

## Global Constraints

- **Mac intatto**: nessun cambio di comportamento o aspetto. Il nuovo codice che cambia cosa si vede sta dentro `#if os(iOS)`; su Mac `items(on:)` e il resto restano come sono.
- **Calendario (EventKit) invariato**: `SyncPlanner` e `CalendarSyncService` non si toccano; le date restano quelle vere.
- **Compiti di Classroom invariati**: `tasks(dueOn:)` resta nel giorno di consegna.
- **`AgendaEvent.begin` e `agendaByDay` non si modificano**: lo spostamento è solo nella visualizzazione.
- **Giorni mostrati**: Agenda iOS = lun–ven (`pageWeekdays`, cioè `2...6`); Oggi/Domani = `AppState.schoolWeekdays` (sabato resta sabato se è nell'orario).
- **Etichetta**: testo `da sabato` / `da domenica` (nome del giorno originale, minuscolo, italiano), piccola, grigia (`.secondary`), a destra della riga dell'evento. Compare solo se il giorno originale è diverso da quello della pagina.
- Nessun sottotitolo o testo superfluo nell'interfaccia; nessun dato personale nel repository (i test usano date inventate).
- Commit a nome di Massimo Jan Conte (già impostato nel repository), **senza** righe Co-Authored-By o Claude-Session. Non si firmano (`commit.gpgsign` è già `false` qui).
- Su Linux non c'è Swift: i test e la compilazione si verificano con la CI su GitHub (vedi Task 1 e 4).

## Review Focus

1. **Evento a tarda sera del sabato (es. 23:30)**: resta del sabato, quindi etichetta "da sabato" sul lunedì; un evento di domenica 00:30 è "da domenica". → test `lateSaturdayEventKeepsSaturdayLabel` (Task 1).
2. **Nessun doppione e nessuna perdita**: ogni giorno compare in una sola pagina; il sabato e la domenica non producono pagine proprie. → test `everyDayAppearsOnExactlyOnePage` e `hiddenDayHasNoPage` (Task 1).
3. **Classe con lezione il sabato**: sabato resta sabato, la domenica va al lunedì. → test `saturdaySchoolKeepsSaturday` (Task 1).
4. **Giorno senza lezione in mezzo alla settimana** (orario senza mercoledì): gli eventi del mercoledì vanno al giovedì. → test `midweekHiddenDayGoesToNextShownDay` (Task 1).
5. **Mac e Calendario**: nessun cambio. → controllo con la CI macOS e rilettura del diff (Task 4).

---

### Task 1: Regola dei giorni e etichetta (ClasseVivaKit)

**Files:**
- Modify: `ClasseVivaKit/Sources/ClasseVivaKit/Insights/SchoolDays.swift`
- Test: `ClasseVivaKit/Tests/ClasseVivaKitTests/SchoolDaysTests.swift`

**Interfaces:**
- Produces:
  - `SchoolDays.sourceDays(for day: Date, shownWeekdays: [Int], calendar: Calendar) -> [Date]`: i giorni (inizio giornata) i cui eventi compaiono nella pagina `day`, in ordine cronologico; l'ultimo è `day`. Vuoto se `day` non è un giorno mostrato. I giorni non mostrati che precedono `day` si prendono all'indietro, al massimo 6.
  - `SchoolDays.fromLabel(eventDay: Date, shownOn day: Date, calendar: Calendar) -> String?`: `"da sabato"` ecc. se `eventDay` e `day` cadono in giorni diversi (si confrontano a inizio giornata), `nil` se è lo stesso giorno. Nomi: domenica, lunedì, martedì, mercoledì, giovedì, venerdì, sabato.

- [ ] **Step 1: Scrivere i test** in `SchoolDaysTests` (usa `cal`, `week`, `date(...)` già presenti; 28 nov 2026 è sabato, 30 nov lunedì):
  - `mondayCollectsWeekend`: `sourceDays(for: 30/11, week)` == `[28/11, 29/11, 30/11]`.
  - `midweekDayIsAlone`: martedì 1/12 → `[1/12]`.
  - `hiddenDayHasNoPage`: sabato 28/11 e domenica 29/11 con `week` → `[]`.
  - `saturdaySchoolKeepsSaturday`: con `[2,3,4,5,6,7]`, sabato 28/11 → `[28/11]` e lunedì 30/11 → `[29/11, 30/11]`.
  - `midweekHiddenDayGoesToNextShownDay`: con `[2,3,5,6]` (niente mercoledì), giovedì 3/12 → `[2/12, 3/12]`.
  - `everyDayAppearsOnExactlyOnePage`: con `week`, per i giorni dal 28/11 all'11/12 le pagine sono i giorni lun–ven; unendo i loro `sourceDays` si ottengono tutti i 14 giorni, ciascuno una volta sola.
  - `labelNamesOriginalWeekday`: `fromLabel(eventDay: 28/11, shownOn: 30/11)` == `"da sabato"`; con `29/11` == `"da domenica"`.
  - `noLabelOnOwnDay`: `fromLabel(eventDay: 30/11 10:00, shownOn: 30/11)` == `nil`.
  - `lateSaturdayEventKeepsSaturdayLabel`: `fromLabel(eventDay: 28/11 23:30, shownOn: 30/11)` == `"da sabato"`.

- [ ] **Step 2: Implementare** le due funzioni in `SchoolDays` con le firme sopra. `sourceDays`: se `day` non è mostrato restituisce `[]`; altrimenti parte da `day` e aggiunge i giorni precedenti finché non sono mostrati (max 6), poi inverte l'ordine. `fromLabel`: confronta `startOfDay` dei due giorni, il nome viene da `calendar.component(.weekday, from:)` (1 = domenica).

- [ ] **Step 3: Commit e push** (`git add` dei due file; messaggio: "Giorni dei weekend: regola ed etichetta in ClasseVivaKit, con test").

- [ ] **Step 4: Verificare con la CI**: lanciare `ci.yml` sul branch (`gh api -X POST repos/omega-lzk/classeviva-mac/actions/workflows/ci.yml/dispatches -f ref=code/eventi-weekend`). Atteso: il job "Test ClasseVivaKit" è verde con i 9 test nuovi. Se è rosso, correggere e rilanciare.

### Task 2: Oggi/Domani su iPhone e iPad

**Files:**
- Modify: `ClasseViva/App/AppState.swift` (vicino a `items(on:)`, riga ~950)
- Modify: `ClasseViva/Features/Tomorrow/TomorrowView.swift` (`DayCards` ~riga 65, `DayLine` ~riga 307, `UpcomingItem` ~riga 340, `TestsBanner`, `RegisterCard`)
- Modify: `ClasseViva/DesignSystem/DesignSystem.swift` (`AnnotationRow`, riga ~390)

**Interfaces:**
- Consumes: `SchoolDays.sourceDays`, `SchoolDays.fromLabel` (Task 1).
- Produces (in `AppState`):
  - `func items(on day: Date, shownWeekdays: [Int]) -> [AgendaEvent]`, solo `#if os(iOS)`: `SchoolDays.sourceDays(...)` poi `items(on:)` di ciascun giorno, in ordine.
  - `func focusItems(on day: Date) -> [AgendaEvent]`: su iOS `items(on: day, shownWeekdays: schoolWeekdays)`, su Mac `items(on: day)`.
  - `func fromLabel(for event: AgendaEvent, on day: Date) -> String?`: su iOS `event.begin.flatMap { SchoolDays.fromLabel(eventDay: $0, shownOn: day, calendar: CVDate.calendar) }`, su Mac `nil`.
  - `AnnotationRow`, `UpcomingItem` e (Task 3) `EventTile` ricevono `var from: String? = nil`.

- [ ] **Step 1: In `AppState`** aggiungere le tre funzioni sopra (la prima dentro `#if os(iOS)`).
- [ ] **Step 2: In `AnnotationRow`** aggiungere `var from: String? = nil`; se presente, mostrare `Text(from)` con `.font(.caption).foregroundStyle(.secondary)` nella parte destra della riga, prima dell'orario/data già presenti (che restano).
- [ ] **Step 3: In `TomorrowView`**: `DayCards` e `DayLine` usano `state.focusItems(on: day)` al posto di `state.items(on: day)`. `TestsBanner` e `RegisterCard` ricevono anche `day` e passano `from: state.fromLabel(for: event, on: day)` ad `AnnotationRow`. `DayLine` passa `from:` a `UpcomingItem`, che lo mostra come l'`AnnotationRow`.
- [ ] **Step 4: Compilare**: push e lancio di `ipa.yml` (`gh api -X POST repos/omega-lzk/classeviva-mac/actions/workflows/ipa.yml/dispatches -f ref=code/eventi-weekend`). Atteso: run `success` (circa 1 minuto).
- [ ] **Step 5: Commit** (messaggio: "Oggi/Domani su iOS: eventi del weekend sul primo giorno utile, con etichetta").

### Task 3: Agenda su iPhone e iPad

**Files:**
- Modify: `ClasseViva/Features/Agenda/AgendaView.swift` (`events(on:)` riga ~175, `DayPage` riga ~286, `EventTile` riga ~468)

**Interfaces:**
- Consumes: `AppState.items(on:shownWeekdays:)`, `AppState.fromLabel(for:on:)` (Task 2).

- [ ] **Step 1: `events(on:)`**: su iOS usare `state.items(on: day, shownWeekdays: Array(Self.pageWeekdays))`, su Mac `state.items(on: day)` (`#if os(iOS)` / `#else`). Filtro e ordinamento restano uguali.
- [ ] **Step 2: `DayPage`** riceve `day: Date` (il pager lo passa) e passa `from: state.fromLabel(for: event, on: day)` a `EventTile`. `EventTile` mostra `from` nell'intestazione, accanto all'orario, con lo stesso stile del Task 2. Le chiamate di `DayPage` e `EventTile` su Mac (`DayColumn`) restano senza `from`.
- [ ] **Step 3: Compilare** come nel Task 2, Step 4. Atteso: `success`.
- [ ] **Step 4: Commit** (messaggio: "Agenda su iOS: eventi del weekend sul lunedì, con etichetta").

### Task 4: Verifica completa e documenti

**Files:**
- Modify: `docs/riepilogo.md` (sezione delle funzioni, una riga)

- [ ] **Step 1: Rileggere il diff** (`git diff origin/main --stat` e `git diff origin/main -- ClasseViva ClasseVivaKit`): niente in `SyncPlanner`, `CalendarSyncService`, `tasks(dueOn:)`; ogni cambio di comportamento visibile è dentro `#if os(iOS)` o restituisce il valore di prima su Mac.
- [ ] **Step 2: CI completa**: lanciare `ci.yml` sul branch. Atteso: tutti e quattro i job verdi (Test ClasseVivaKit, Build macOS, Build iOS, autotest iPhone).
- [ ] **Step 3: Riepilogo**: aggiungere in `docs/riepilogo.md` una riga: su iPhone e iPad gli eventi di sabato e domenica compaiono sul lunedì, con l'etichetta "da sabato" / "da domenica".
- [ ] **Step 4: Commit, push, IPA**: commit "Riepilogo: eventi del weekend", push, lancio di `ipa.yml`; poi trovare l'artifact (`gh api repos/omega-lzk/classeviva-mac/actions/runs/<run_id>/artifacts`) e dare il **link diretto** `https://github.com/omega-lzk/classeviva-mac/actions/runs/<run_id>/artifacts/<artifact_id>`.
- [ ] **Step 5: Prova a mano su iPhone** (con l'account vero, a cura dell'utente): un'annotazione di sabato compare sul lunedì in Oggi/Domani e in Agenda con "da sabato"; sul Mac l'Agenda mostra ancora sabato e domenica.
