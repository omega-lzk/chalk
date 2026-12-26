# Classi e metodi

Riferimento ai tipi di `ClasseVivaKit` (la logica), dell'app (`ClasseViva/`) e del widget. Per ogni tipo: cosa fa e i metodi
da conoscere. Le regole dettagliate sono in [`regole-di-calcolo.md`](regole-di-calcolo.md), gli indirizzi di rete in
[`api-classeviva.md`](api-classeviva.md). I percorsi sono relativi a `ClasseVivaKit/Sources/ClasseVivaKit/`, salvo dove
indicato.

Legenda: **actor** = isolato, da usare con `await`; **puro** = senza rete né disco, si prova con un test.

---

## ClasseVivaKit

### `API/`: il client di ClasseViva

| Tipo | Cosa fa |
|---|---|
| `APIConstants` | Tutto ciò che identifica il client: `baseURL`, `userAgent`, `devApiKey`, `tokenRefreshMargin` (120 s). Primo posto da guardare se l'API smette di rispondere |
| `CVDate` | Date nel formato di ClasseViva, sempre in Europe/Rome. `calendar` (unico, settimana da lunedì), `day(_:)`, `dateTime(_:)`, `compact(_:)` (→ `20251014`), `schoolYearStart/End(containing:)`, `agendaRange(now:pastDays:)` (da 30 giorni fa al 31 agosto, mai fuori dall'anno) |
| `ClasseVivaClient` **actor** | Client di `/rest/v1`. `login`, `restore(credentials:session:)`, `logout`, `session`. Rinnova il token da solo (un login alla volta; 401 → rilogin e un nuovo tentativo). Metodi: `agenda(from:to:)`, `homework(from:to:)`, `grades()`, `absences()`, `lessons(on:)`, `lessons(from:to:)`, `noticeboard()`, `periods()`, `card()`, `attachment(of:number:)` (segna prima la circolare come letta), `markRead(_:)`, `reply(to:)`, `open(_:)` (testo e risposte, `NoticeContent`), `answer(_:with:)` con `NoticeAnswer` (`.sign(Bool)`, `.join`). Estensione: `notes()`, `read(_ note:)`, `documents()`, `file(of:)` |
| `ClasseVivaError` | `notLoggedIn`, `invalidCredentials`, `multipleProfiles`, `http(status:message:)`, `decoding`, `network`, con messaggi in italiano |

### `API/Models.swift` e `NotesAndDocuments.swift`: i modelli

Tutti `Codable` e `Sendable`, con quasi ogni campo opzionale (l'API non è documentata).

| Tipo | Note |
|---|---|
| `Session` | Risposta del login. `studentId` (solo le cifre di `ident`), `expiresAt`, `displayName` |
| `AgendaEvent` | Evento dell'agenda. `category` (`.test`, `.homework`, `.note`, ricavata dal testo), `begin`, `end`, `hasTime`, `text`, `firstLine`, `teacherName` |
| `HomeworkItem`, `HomeworksEnvelope` | Un compito di `homeworks`; `agendaEvent` lo trasforma in un `AgendaEvent` (`AGHW`) nel giorno di scadenza |
| `Grade` | Voto. `countsTowardAverage`, `subject`, `date`. Estensione di `[Grade]`: `average`, `generalAverage`, `targetGrade` |
| `Absence` | Assenza, ritardo o uscita. `kind` (`.absence`, `.delay`, `.shortDelay`, `.exit`, `.other`), `needsJustification`, `isJustificationPending` |
| `Lesson` | Lezione firmata. `subject`, `isSupport` (sostegno) |
| `Notice`, `Notice.Attachment`, `NoticeReply` | Circolare, allegato e risposta data (presa visione, adesione). `asksConfirmation`, `isRead`, `date` |
| `Period`, `StudentCard` | Quadrimestri; scheda dello studente (nome, scuola) |
| `DisciplinaryNote` (`Kind`) | Nota: annotazione, disciplinare, richiamo, sanzione (`NTTE`, `NTCL`, `NTWN`, `NTST`) |
| `SchoolDocument`, `SchoolReport` | Pagella scaricabile (per `hash`); esito dello scrutinio da aprire nel browser |
| `AttachmentFile` | Nome del file temporaneo di allegati e documenti: tiene un'estensione nota, altrimenti la ricava dal contenuto (PDF, PNG, JPG, GIF, ZIP; di base `.pdf`). `validate` dà errore se il file è vuoto |

### `Auth/`

| Tipo | Cosa fa |
|---|---|
| `Credentials` | Codice utente (ripulito dagli spazi) e password |
| `KeychainStore` | Segreti nel Portachiavi, in JSON, con accesso "dopo il primo sblocco". `save/load/delete` per le credenziali dello studente e, con `service:`, per qualunque valore `Codable` (account genitore, sessione CIE, token Google) |

### `LibrettoWeb/`: giustificazioni e ore ufficiali

| Tipo | Cosa fa |
|---|---|
| `LibrettoWebClient` **actor** | Client del sito (`/rest/w1`) con una sua sessione di cookie in memoria. `setCredentials(_:)`, `useWebSession(_:)` (sessione CIE), `config(studentId:)`, `justifications(studentId:)`, `submit(_:studentId:)`, `delete(id:studentId:)`, `officialAbsenceHours()` |
| `LibrettoConfig`, `LibrettoCausal`, `LibrettoOtherInfo` | Cosa la scuola permette (`allows(_:)` per tipo), le causali, le voci in più. Decodifica tollerante |
| `LibrettoJustification` | Giustificazione inviata. `covers(_ absence:)`, `clockTime`, `startDate`, `endDate` |
| `JustificationKind`, `JustificationRequest` | Tipo (assenza, ritardo, uscita) e corpo di invio |
| `WebSessionCookie` | Cookie della sessione del sito, salvabile. `session(from:)` tiene solo quelli di `spaggiari.eu` e richiede `PHPSESSID` |
| `LibrettoError` | `webSessionExpired` (la sessione CIE non si può rinnovare da sola) |
| `SinteticaPage` **puro** | `parse(html:)` estrae le ore dalla scheda Sintetica (`nil`, mai 0, se non c'è); `isLogin(html:)` riconosce la pagina di login |
| `OfficialAbsenceHours`, `OfficialAbsenceSummary` | Ore lette con il momento della lettura; percentuale e limite sul monte ore dell'utente (`ratio`, `isLimitReached`, `isFromToday`) |
| `ParentCode` | `isParent(_:)`: un codice che inizia per "G" è di un genitore |

### `Classroom/`: Google

| Tipo | Cosa fa |
|---|---|
| `GoogleOAuth` | Accesso con PKCE: `makeRequest(clientID:features:)`, `finish(callback:request:…)`, `refreshed(_:…)`, `scopes(for:)`, e il Portachiavi con un lucchetto (`storedTokens`, `store`, `forget`, `storeIfSameSession`, `forgetIfSameSession`) |
| `GoogleFeature`, `GoogleTokens` | `.classroom` e `.calendar` con i loro permessi; token con email e permessi concessi (`has(_:)`) |
| `GoogleLoginOutcome` **puro** | `evaluate(requested:inUse:currentEmail:tokens:)` decide cosa salvare dopo un accesso: stesso account, niente scollegamenti, permessi tolti. `connect`, `problem`, `message` |
| `GoogleTokenClient` | Protocollo dei client che usano il token (`forgetRevokedSession()`) |
| `GoogleAuthError` | `denied`, `notConnected`, `revoked`, `missingClientSecret`, `http`… |
| `ClassroomClient` **actor** | Sola lettura: `tasks(since:)` restituisce i `ClassroomTask` (corsi attivi, compiti e consegne) |
| `ClassroomTask` | Consegna con scadenza, stato (`State`), ritardo, voto. `isDone`, `isMissing`, `dueDay`, `subject` (dal nome del corso) |

### `Sync/`: calendari

| Tipo | Cosa fa |
|---|---|
| `SyncPlanner` **puro** | `specs(from: agenda…)`, `specs(from: tasks…)` costruiscono gli eventi; `plan(desired:existing:)` decide crea, aggiorna, elimina |
| `CalendarItemSpec`, `CalendarTarget`, `ExistingItem`, `SyncOptions`, `SyncPlan`, `SyncReport` | Evento atteso (con `contentHash` e `url`), calendario (`.agenda`, `.homework`), evento presente, opzioni (compiti, ore degli avvisi), piano e rapporto |
| `SyncMarker` | `parse(_ url:)`: riconosce i nostri eventi dall'URL `classeviva://evt/…` |
| `CalendarSyncService` **actor** | Apple (EventKit): `requestAccess()`, `availableSources()`, `sync(_:window:options:sourceID:)`, `removeCalendars()`. Crea i calendari "Chalk – …", non tocca eventi senza il nostro URL |
| `GoogleCalendarAPI`, `GoogleCalendarClient` **actor** | Protocollo e client di Google Calendar v3 (nuovi tentativi, ricerca dei calendari nostri). Dietro un protocollo per provarlo con un Google finto |
| `GoogleCalendarSync` | Lo stesso di `CalendarSyncService` ma su Google: `sync(_:window:options:)`, `removeCalendars()`, `hasSavedCalendars(in:)`, `isPermanent(_:)` |
| `GoogleCalendarMapping`, `GoogleEventBody`, `GoogleEvent` | Traduzione tra `CalendarItemSpec` e gli eventi di Google (`body(for:)`, `existingItem(from:target:)`) |
| `CalendarSyncError`, `GoogleCalendarError` | Permesso negato, nessun account; API non attivata nel progetto |

### `Insights/`: regole di calcolo

| Tipo | Cosa fa |
|---|---|
| `SubjectResolver` | `subject(for: AgendaEvent)`: la materia di un'annotazione da docente, orario e lezioni |
| `DayLessons`, `DayLesson` | `build(signed:planned:timetable:weekday:)`: le ore di un giorno (firmate e previste) in blocchi per l'Agenda |
| `SchoolDays`, `FocusDay` | Giorni di scuola, `schoolDay(after:)`, `defaultFocus(now:…)` |
| `PullMenuTracker`, `PullMenuItem` | Quale bottone del menu a tendina è evidenziato (`begin`, `update`, `release`) |
| `GradeRounding`, `BestSubject`, `TargetGrade` | Troncamento al decimo (iOS) e arrotondamento al mezzo voto (Mac), migliore materia, voto per il 6 |
| `AbsenceMonths`, `AbsenceMonth`, `AbsenceDay` | `months(absences:lessons:today:)`: i giorni di scuola dell'anno per mese, con lo stato di ciascuno (statistiche assenze) |
| `AnnualHours`, `WeekHour` | Monte ore e limite (1056/264, 1024/256), `limitRatio` (25%); ore settimanali dell'orario |
| `SubjectPalette`, `PaletteColor` | I 10 colori delle materie (chiaro e scuro), scelti da un hash stabile del nome |
| `WidgetFeed` (+ `WidgetDay`, `WidgetLesson`, `WidgetTest`, `WidgetFocus`) | I dati del widget: `build(snapshot:resolver:now:)`, `focus(at:)`, `timelineDates(after:)`, `isStale(at:)` |
| `WidgetFeedWriter` **actor** | Prepara e salva i dati del widget fuori dal thread principale |
| `ReligionQuestion` | La domanda sulla religione si fa una volta sola (`needsAsking`, `markAsked`) |

### `Timetable/`: l'orario dal PDF

| Tipo | Cosa fa |
|---|---|
| `TimetableSource` | Quali circolari e quali allegati provare (`notices(in:)`, `candidates(in:)`), cache locale e `fetch(_:_:client:)` |
| `TimetableParser`, `TimetableDocument`, `TimetableLookup`, `TextRun`, `Grid` | Lettura del PDF con PDFKit: righe di testo con la posizione, griglia, etichette delle classi, `timetable(forLabel:)`, `lookup(classDesc:choice:)` |
| `Timetable`, `TimetableSlot` | L'orario della classe: lezioni con giorno, ora, durata, sigla, docenti, aula, inizio e fine. `slots(on:)`, `weekdays`, `weeklyHours` |
| `ClassCode` | Abbinamento della classe del registro alle etichette del PDF (`parse`, `match`, `accepts`) |
| `TimetableSearch`, `TimetableStatus`, `TimetableClassChoice` | Ricerca fra più PDF (`consider(_:)`), esito (`ok`, `noNotice`, `classNotFound`, `ambiguous`, `unreadable`) e scelta a mano valida per una classe |
| `SubjectNames` | Nomi uniformi delle materie da sigle e nomi di ClasseViva; `isReligion`, `base` |

### `Notifications/`

| Tipo | Cosa fa |
|---|---|
| `NotificationPlanner` **puro** | `news(snapshot:ledger:prefs:)` dà le novità e il registro aggiornato; `testReminders(agenda:prefs:now:…)` i promemoria delle verifiche; `testIdentifier(for:)`, `testDay(fromIdentifier:)` |
| `NotificationLedger`, `NotificationLedgerStore` | Cosa è già stato visto; su disco accanto allo snapshot |
| `NotificationPrefs`, `LocalAlert`, `TestReminder`, `NotificationNews` | Un interruttore per tipo; notifica da mostrare; promemoria alle 18; esito di un aggiornamento |

### `Persistence/`

| Tipo | Cosa fa |
|---|---|
| `Snapshot` | Tutto quello che l'app mostra, salvato per aprirsi subito anche offline. Ogni campo ha un valore di riserva: una cache vecchia si legge ancora. `classDesc` |
| `SnapshotStore`, `SnapshotWriter` **actor** | Lettura e scrittura su disco (la seconda fuori dal thread principale, una alla volta) |
| `SharedContainer`, `WidgetFeedStore` | L'App Group (nome trovato a runtime, anche con SideStore) e `widget.json` |

### `Diagnostics/`, `Updates/`, `Demo/`, `Log`

| Tipo | Cosa fa |
|---|---|
| `Log` | `write(_ categoria, _ livello, _ messaggio)`: ripulisce con `Redactor`, scrive in `os.Logger` e, su iOS, nel registro circolare |
| `Redactor` **puro** | `redact(_:)`: toglie codici, email, token e ID dal testo |
| `DiagnosticLog` **actor** | Registro circolare (300 righe, 7 giorni) in `Application Support/Diagnostica/log.txt` |
| `DiagnosticReport` | Il testo di "Segnala un problema": `text(note:now:)` |
| `UpdateChecker`, `AvailableUpdate` | `fetchLatest()`, `latest(in:)`, `update(_:currentBuild:ignoredBuild:)`, `isDue(lastCheck:)` sulle release di GitHub |
| `DemoData` | Dati inventati per demo, anteprime e CI: `snapshot(now:full:)`, `librettoConfig`, `justifications(now:)` |

---

## App (`ClasseViva/`)

### `App/`

| Tipo | Cosa fa |
|---|---|
| `ClasseVivaApp` | Punto d'ingresso. Su Mac una `Window` con comandi da tastiera (⌘R, ⌘1…⌘8) e `Settings`; su iOS un `WindowGroup`, il controllo del ritorno in primo piano e `backgroundTask` |
| `AppState` | L'unico stato (vedi sotto) |
| `AppSection`, `IRCChoice`, `Phase`, `CalendarDestination`, `Prefs` | Sezioni dell'app, scelta sulla religione, fasi, dove salvare gli eventi, chiavi delle impostazioni |
| `RootView`, `MainView` | Una schermata per fase; schede (iPhone: 4 più "Altro"), barra laterale adattiva (iPad) o a colonne (Mac); banner d'errore |
| `Autotest`, `HangMonitor` | Percorso automatico della CI e misura dei blocchi dell'interfaccia (`-autotest`) |
| `WindowSnapshot` | Screenshot della finestra per la CI sul Mac (`-snapshot`) |

### `AppState`: i metodi che contano

`@MainActor @Observable`. Gruppi:

| Gruppo | Metodi e proprietà |
|---|---|
| Ciclo di vita | `bootstrap()`, `login(uid:password:)`, `logout(removeCalendars:)`, `finishCalendarOnboarding(enableSync:)`, `loadDemo(_:)` |
| Aggiornamento | `refresh()`, `refreshIfStale()` (iOS), `backgroundRefresh()` e `scheduleBackgroundRefresh()` (iOS), `refreshClassroom()`, `chooseTimetableClass(_:)` |
| Dati derivati | `snapshot` (il `didSet` richiama `rebuildDerived`), `subject(for:)`, `lessons(on:)`, `items(on:)`, `tasks(dueOn:)`, `absences(on:)`, `grades`, `shownDay`, `focusDay`, `nextSchoolDay`, `officialAbsence` |
| Calendario | `syncCalendar()` (una alla volta), `calendarDestination`, `setCalendarDestination(_:removeFromPrevious:)`, `removeCalendarsFromCurrentDestination()` (iOS) |
| Google | `classroomRequest()`, `finishClassroomLogin(callback:request:)`, `disconnectClassroom()`, `googleLoginRequest(features:)`, `finishGoogleLogin(callback:request:)`, `disconnectGoogle()` |
| Bacheca e note | `answer(_:with:)`, `open(_ notice:)`, `download(_:of:)`, `needsConfirmation(_:)`, `noticesToConfirm`, `markNoticeRead(_:)`, `read(_ note:)`, `unreadNotes` |
| Giustificazioni | `loadLibretto()`, `justificationState(_:)`, `canJustify(_:)`, `submitJustification(_:)`, `deleteJustification(_:)`, `useParentAccount(_:)`, `signOutParent()`, `useCIESession(_:)`, `signOutCIE()`, `librettoAccess` |
| Compiti | `isDone(_:)`, `toggleDone(_:)`, `missingTasks` |
| Notifiche (iOS) | `requestNotificationPermission()`, `rescheduleTestReminders()`, `open(_:identifier:)` |

### `DesignSystem/DesignSystem.swift`

Colori con variante scura e chiara (`Palette`: stati, materie, voti, assenze), formattazione italiana (`Fmt`), `isCompact`
(larghezza stretta: iPhone), e i componenti riusati: `Card`, `CardHeader`, `TileRow`, `Pill`, `GradeBadge`, `GradeRing`,
`AnnotationRow`, `ClassroomTaskRow`, `PageHeader`, `EmptyHint`, `DoneToggle`, `SubjectDot`, `tileBackground()`,
`pagePadding()`, `plainTextEntry()`; più `Clipboard` e le anteprime di Xcode (`previewEnvironment`).

### `Features/`: le schermate

| Cartella | Schermate |
|---|---|
| `Tomorrow/` | `TomorrowView` (Oggi/Domani: verifiche, consegne, registro, orario, prossimi giorni, riepilogo); `PullMenu` (menu a tendina, iOS); `TimetableClassList`/`TimetableClassSheet` (scelta della classe, iOS) |
| `Agenda/` | `AgendaView`: Mac a colonne, iOS un giorno per pagina con la riga dei giorni; banner di assenza, lezioni, compiti |
| `Grades/` | `GradesView`: riepilogo, grafico generale, materie e dettaglio con grafico |
| `Absences/` | `AbsencesView` (ore ufficiali, riquadri, giustificazioni inviate, bolla "Nuova giustificazione" su iOS), `AbsenceRow` (riga condivisa), `AbsenceListView` (elenco per tipo, iOS), `JustifySheet`, `CIELoginSheet`, `ParentLoginSheet` |
| `Homework/` | `HomeworkView` (Classroom) e `ClassroomSetupCard` |
| `Notes/`, `Documents/`, `Noticeboard/` | Note, pagelle, bacheca (su iOS dettaglio con testo e popup degli allegati, `NoticeDetailView`, `NoticeAttachmentsSheet`; `NoticeActions` per presa visione e adesione) |
| `Onboarding/` | `LoginView`, `CalendarOnboardingView` (religione, dove salvare gli eventi), `GoogleCalendarLoginCard` (iOS) |
| `Settings/` | `SettingsView` (Calendario, Notifiche, Classroom, Account), `SupportViews` (aggiornamenti, segnalazione, ingranaggio), `UpdateModel` (controllo versione, iOS) |
| `Notifications/` | `LocalNotifications` (permesso, notifiche, promemoria) e `NotificationRouter` (tocco sulla notifica), solo iOS |

---

## Widget (`ClasseVivaWidget/`)

| Tipo | Cosa fa |
|---|---|
| `ClasseVivaWidgetBundle`, `TodayWidget` | Il widget "Oggi" (piccolo, medio, rettangolare sulla schermata di blocco) |
| `TodayProvider`, `TodayEntry` | Legge `WidgetFeedStore`, crea le voci della timeline alle date di `timelineDates`; senza dati una voce con invito ad aprire l'app e nuovo tentativo dopo 6 ore |
| `TodayWidgetView` (+ viste per taglia) | Disegno; colori delle materie come nell'app (`SubjectPalette`); icona se i dati sono vecchi |
| `SampleFeed` | Dati inventati per l'anteprima nella galleria |
