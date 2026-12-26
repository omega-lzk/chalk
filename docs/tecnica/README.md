# Documentazione tecnica di Chalk

Come è fatta l'app, come parla con ClasseViva e con Google, e perché certe cose sono scritte così. Si legge in questo
ordine, ma ogni file regge da solo.

| File | Contenuto |
|---|---|
| `README.md` (questo file) | Moduli, livelli, flusso di aggiornamento, dati su disco, concorrenza, differenze Mac e iOS |
| [`api-classeviva.md`](api-classeviva.md) | L'API di ClasseViva (`/rest/v1`), il libretto web (`/rest/w1`), la scheda Sintetica, Google e le release di GitHub |
| [`classi-e-metodi.md`](classi-e-metodi.md) | Riferimento: i tipi di `ClasseVivaKit`, dell'app e del widget, uno per uno |
| [`regole-di-calcolo.md`](regole-di-calcolo.md) | Le regole che trasformano i dati grezzi in quello che si vede (medie, ore, materie, orario, notifiche, sync) |
| [`analisi.md`](analisi.md) | Analisi del lavoro: cosa c'è, cosa funziona, limiti noti, debito tecnico e rischi |

Documenti vicini: [`../riepilogo.md`](../riepilogo.md) (storia e decisioni), [`../pubblicazione.md`](../pubblicazione.md)
(release), [`../sintetica-ore-assenza.md`](../sintetica-ore-assenza.md) (la pagina delle ore di assenza), e
`../superpowers/` (specifiche e piani di ogni funzione, storici).

---

## Architettura

Chalk è un'app SwiftUI per macOS 26 e iOS/iPadOS 26. Tre parti:

| Parte | Cartella | Cosa è |
|---|---|---|
| **App** | `ClasseViva/` (26 file, circa 7400 righe) | Viste, stato (`AppState`), design system. Le differenze Mac/iOS sono in `#if os(...)` |
| **Pacchetto** | `ClasseVivaKit/` (42 file, circa 5600 righe, più 2600 di test) | Tutta la logica: client di rete, modelli, regole di calcolo, sincronizzazioni, persistenza |
| **Widget** | `ClasseVivaWidget/` (3 file) | Il widget Oggi/Domani, solo iOS e iPadOS |

Il pacchetto non dipende dall'app. L'app dipende dal pacchetto, ed è l'unico punto che tocca l'interfaccia. Il target
dell'app non ha test: la logica che si vuole provare va nel pacchetto (Swift Testing, 213 test in 33 suite).

Il `Package.swift` nella radice serve solo a `scripts/build-app.sh` (compilare il Mac senza Xcode); si lavora con
`ClasseViva.xcodeproj`, dove i file nuovi in `ClasseViva/` entrano da soli (gruppi sincronizzati con il file system).

### Livelli

```
 Viste SwiftUI (Features/…)            leggono AppState, lo modificano con i suoi metodi
        │
 AppState  (@MainActor @Observable)    unico stato: fase, snapshot, preferenze, derivati
        │
 Client  (actor)                       ClasseVivaClient, LibrettoWebClient, ClassroomClient,
        │                              GoogleCalendarClient, CalendarSyncService
 Regole pure (struct / enum)           Insights, Timetable, Notifications, Sync: senza rete né disco
        │
 Persistenza                           SnapshotStore, NotificationLedgerStore, WidgetFeedStore,
                                       KeychainStore, UserDefaults
```

Le regole sono funzioni pure, quindi si provano senza rete: `SyncPlanner`, `NotificationPlanner`, `DayLessons`,
`SubjectResolver`, `TimetableDocument`, `WidgetFeed.build`, `GoogleLoginOutcome`, `UpdateChecker.latest`. I client sono
`actor` per non toccare mai il thread principale con la rete.

### Fasi dell'app

`AppState.phase` ha quattro valori e `RootView` mostra una schermata per ognuno:

| Fase | Quando | Schermata |
|---|---|---|
| `launching` | Prima di `bootstrap()` | Indicatore di attesa |
| `loggedOut` | Nessuna credenziale nel Portachiavi | `LoginView` |
| `calendarOnboarding` | Dopo il primo accesso, finché non si sceglie il Calendario | `CalendarOnboardingView` |
| `ready` | Uso normale | `MainView` (schede su iOS, barra laterale su Mac) |

`bootstrap()` carica lo snapshot da disco (in un thread a parte), apre subito la schermata con i dati vecchi, rimette
le credenziali nel client e lancia `refresh()`. Così l'app si apre subito anche senza rete.

### Flusso di aggiornamento (`AppState.refresh`)

Parte all'apertura, al ritorno nell'app dopo più di 10 minuti, a mano, e in background (iOS non prima di 2 ore, Mac ogni
30 minuti). Una sola alla volta (`isRefreshing`).

1. Si chiedono in parallelo: agenda (e su iOS i compiti assegnati), voti, assenze, lezioni dall'inizio dell'anno,
   bacheca, periodi, scheda dello studente, note e documenti. Lezioni, scheda dello studente, note e documenti sono facoltativi (`try?`): se falliscono
   resta il valore di prima. Su iOS vale lo stesso per le altre cinque (agenda, voti, assenze, bacheca, periodi), ma si dice
   quali non sono arrivate e `updatedAt` non cambia; l'aggiornamento fallisce solo se mancano tutte e cinque. Su Mac ne
   basta una per farlo fallire.
2. Si costruisce un nuovo `Snapshot` (copia del vecchio con i campi aggiornati) e si cerca l'orario in bacheca
   (`updateTimetable`).
3. `snapshot = next` (il `didSet` ricalcola i dati derivati, `rebuildDerived`) e `persist(next)` scrive su disco in un
   `actor` (una scrittura alla volta) e aggiorna il widget.
4. Su iOS `deliverNotifications`: confronto con il registro delle notifiche e promemoria delle verifiche.
5. Si caricano le risposte alle comunicazioni (`loadNoticeReplies`) e il totale ufficiale delle ore di assenza
   (`refreshOfficialHours`, che non fa mai fallire l'aggiornamento).
6. Classroom (se collegato) e poi la sincronizzazione del Calendario (se la fase è `ready`).

Se il login risponde "credenziali non valide" l'app esce da sola (`logout`) e lo dice nella schermata di accesso. Su iOS esce
solo se la password è rifiutata ancora dopo almeno 10 minuti (`passwordRejectedAt`): l'uscita cancella tutti i dati, e con il
server in difficoltà un rifiuto isolato può non dipendere dalla password.

### Dati derivati

`rebuildDerived()` ricalcola, a ogni cambio dello snapshot o delle impostazioni che contano: il `SubjectResolver`,
gli eventi dell'agenda e i compiti per giorno, le lezioni firmate e quelle unite in blocchi (`DayLessons`), le assenze
per giorno. Le viste li chiedono giorno per giorno a ogni ridisegno, quindi sono dizionari già pronti e un
`Calendar` unico (`CVDate.calendar`, fuso Europe/Rome, settimana da lunedì).

### Dati su disco

| Cosa | Dove | Note |
|---|---|---|
| Snapshot (tutto quello che si vede) | `Application Support/ClasseViva/snapshot.json` | Ogni campo è facoltativo: una cache di una versione vecchia si legge ancora |
| Registro delle notifiche | `Application Support/ClasseViva/notifications.json` | Cosa è già stato visto |
| Orari scaricati | `Application Support/ClasseViva/timetable/<pubId>-<n>.pdf` | In cache, uno per allegato |
| Dati del widget | `widget.json` nell'App Group | Scritti dall'app, letti dal widget |
| Registro di diagnostica | `Application Support/Diagnostica/log.txt` | Solo iOS: 300 righe, 7 giorni |
| Credenziali | Portachiavi, servizio `ClasseViva.credentials` | Codice e password dello studente |
| Account genitore | Portachiavi, `ClasseViva.parent` | Solo per il libretto web |
| Sessione CIE | Portachiavi, `ClasseViva.cie` | Cookie del sito, non credenziali |
| Token Google | Portachiavi, `ClasseViva.google` | Un solo token per Classroom e Calendar |
| Impostazioni | `UserDefaults` (chiavi in `Prefs`) | Calendario, promemoria, notifiche, religione, Client ID di Google |

Su iOS i file sono scritti con protezione "fino al primo sblocco", perché li legge anche l'aggiornamento in background a
telefono bloccato. Le voci del Portachiavi su iOS sono "dopo il primo sblocco, solo questo dispositivo": non passano a un
telefono nuovo con il backup (`KeychainStore.restrictToThisDevice()` aggiorna all'avvio quelle salvate prima). Alla disconnessione si cancellano snapshot, registro delle notifiche, widget, credenziali, sessione
CIE e account genitore, e Google si scollega (token e destinazione del calendario): chi entra dopo non vede i compiti
Classroom né usa i calendari Google di chi è uscito. Resta solo il Client ID.

### Concorrenza

- Tutti i client di rete e di sincronizzazione sono `actor`. Il rinnovo del token di ClasseViva (`relogin`) e quello di
  Google Calendar (`refreshing`) sono un solo `Task` condiviso: richieste in parallelo ne aspettano uno.
- `AppState.syncCalendar()` esegue **una sincronizzazione alla volta**; una richiesta arrivata durante un'altra ne
  accoda una sola, con i dati di quel momento (su Google due insieme creerebbero due calendari uguali).
- Lo snapshot e il widget si scrivono in `SnapshotWriter` e `WidgetFeedWriter`: ognuna aspetta la scrittura precedente.
- La lettura del PDF dell'orario, la preparazione degli eventi per il calendario e la generazione dei dati demo girano
  in `Task.detached` fuori dal thread principale, perché sull'iPhone lo bloccavano per secondi.
- Durante l'uscita (`isLoggingOut`) nessuna scrittura né sincronizzazione parte: userebbe i dati di chi esce.

### Mac e iOS

Una sola base di codice. Le novità sono per iPhone e iPad, dentro `#if os(iOS)`, e **il Mac non cambia** se non è
chiesto. Solo iOS: menu a tendina di Oggi/Domani, widget, notifiche, aggiornamento in background (`BGTaskScheduler`),
Google Calendar, registro di diagnostica, segnalazione dei problemi e controllo versione, elenchi delle assenze per
tipo e pulsante "Nuova giustificazione" in basso, scelta della classe dell'orario, "voto per il 6" e grafico della
media senza punti. Solo Mac: aggiornamento ogni 30 minuti con `NSBackgroundActivityScheduler`, apertura al login,
finestra unica con barra laterale e comandi da tastiera.

### Modalità demo e autotest

- `-demo` (o `CLASSEVIVA_DEMO=1`): `AppState` carica `DemoData`, con tutto inventato, senza rete, Calendario, disco né
  Portachiavi. Serve per le anteprime di Xcode e gli screenshot della CI.
- `-autotest` (solo simulatore): dati demo di un anno intero, ma con salvataggio e sincronizzazione del Calendario
  veri. `Autotest.run` percorre tutte le schermate e `HangMonitor` misura quanto il thread principale resta bloccato;
  esce con codice 1 se supera 1 secondo.
- `-section <nome>` apre una sezione; `-snapshot <file.png>` (Mac) salva uno screenshot della finestra.

### Registro e privacy

Ogni messaggio passa da `Log.write`, che lo ripulisce con `Redactor` (codici utente, ID, email, token, tagliato a 120
caratteri) prima di mandarlo a `os.Logger` e, su iOS, al registro circolare. "Segnala un problema" rielabora ancora le
righe e prende dallo snapshot solo la data dell'ultimo aggiornamento: niente nome, scuola, classe, voti o ID.

### CI e distribuzione

| Cosa | Dove |
|---|---|
| Test, build Mac e iOS, autotest | `.github/workflows/ci.yml` (su `main`, o a mano) |
| IPA non firmato e release | `.github/workflows/ipa.yml`, `scripts/build-ipa.sh`, [`../pubblicazione.md`](../pubblicazione.md) |
| Screenshot della demo | `scripts/screenshots.sh`, branch `ci-screenshots` |

L'IPA è firmato "ad hoc" con gli entitlement dell'App Group; SideStore, AltStore e Sideloadly lo rifirmano con l'Apple
ID dell'utente. Il numero di build è il numero del run della workflow (il tag della release è `b<numero>`).
