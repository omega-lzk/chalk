# Notifiche — design

Data: 28 novembre 2026 · Piattaforme: iPhone e iPad (Mac invariato)

## Perché

Oggi per sapere se è arrivato un voto, una nota o una circolare bisogna aprire l'app. Si vuole un avviso discreto,
senza server: l'app è gratuita e non ha un backend.

## Obiettivi / non obiettivi

- **Obiettivo:** quattro tipi di notifica: nuovo voto, nuova nota, nuova circolare in bacheca, verifica domani.
- **Non obiettivi:** notifiche push da un server; notifiche su Mac; testo della nota nella notifica.
- **Anti-obiettivo:** una valanga di notifiche al primo accesso o dopo tanti giorni senza aggiornare.

## Approcci considerati

1. **Notifiche locali dopo ogni aggiornamento riuscito** (apertura dell'app o aggiornamento in background) — scelto.
2. Server che controlla il registro e manda push — scartato: servirebbero le credenziali di tutti su un server.
3. Solo promemoria delle verifiche — scartato: voti e note sono la cosa più richiesta.

## Design

### Impostazioni

- Nuova sezione **Notifiche** nelle Impostazioni iOS (`Features/Settings/SettingsView.swift`), un interruttore per tipo:
  Nuovi voti, Nuove note, Nuove circolari, Verifiche del giorno dopo. Tutti accesi di default (chiavi in `Prefs`).
- Il permesso si chiede una volta, la prima volta che l'app è pronta (`.ready`). Mai in demo, anteprime o autotest.

### ClasseVivaKit (`Sources/ClasseVivaKit/Notifications/`)

- **`NotificationLedger`** (Codable): `seenGrades` (`Grade.evtId`), `seenNotes` ("categoria-evtId", perché gli `evtId`
  delle note si ripetono tra categorie), `seenNotices` (`Notice.pubId`), `isSeeded`.
  Salvato in `Application Support/ClasseViva/notifications.json` con
  `.completeFileProtectionUntilFirstUserAuthentication`, così si legge anche a telefono bloccato.
- **`NotificationPlanner.news(snapshot:ledger:prefs:)`**, puro: restituisce gli avvisi e il registro aggiornato.
  - Registro non inizializzato → tutto segnato come visto, nessun avviso.
  - Tipo spento → le novità si segnano come viste senza avviso (riaccendendolo non arrivano arretrati).
  - **Voti:** esclusi gli annullati e Religione. Testo `Nuovo voto in Matematica: 7½` (il voto come lo scrive il registro).
  - **Note:** `Nuova nota disciplinare` (o annotazione, richiamo, sanzione) e il docente, senza testo: aprirla dall'app
    la segnerebbe come letta sul registro. Solo quelle non lette.
  - **Circolari:** `pubId` mai visti e non lette. `Nuova circolare` con il titolo.
  - Più di 3 novità dello stesso tipo → un solo riassunto (`4 nuovi voti` con le materie, `5 nuove circolari`).
- **`NotificationPlanner.testReminders(agenda:prefs:now:)`**: verifiche (categoria `.test`) dei prossimi 7 giorni, una
  notifica per giorno alle 18:00 del giorno di calendario prima (`Domani: verifica di Matematica`, con più materie
  `Domani: verifiche di Matematica, Inglese`), id `test-yyyy-MM-dd`. Gli orari già passati si scartano. La materia
  viene da `SubjectResolver` (nell'agenda di solito manca).
- **Test** (Swift Testing, suite "Notifiche"): registro vuoto → nessun avviso; voto nuovo → un avviso; 5 voti →
  riassunto; tipo spento; verifica di lunedì → domenica alle 18; orari passati scartati; verifica tolta → sparisce.

### App iOS (`ClasseViva/Features/Notifications/NotificationService.swift`, tutto in `#if os(iOS)`)

- `UNUserNotificationCenter`: permesso, notifiche immediate per le novità, e per le verifiche sostituzione di tutte le
  richieste in attesa con prefisso `test-` con quelle nuove (`UNCalendarNotificationTrigger`: arrivano anche se iOS non
  risveglia l'app).
- Il delegate si imposta all'avvio (`UIApplicationDelegateAdaptor`, solo iOS). In primo piano nessun banner. Al tocco si
  apre la sezione giusta: Voti, Note, Bacheca, oppure Oggi/Domani sul giorno della verifica.

### Aggancio in `AppState`

- Dopo `snapshot = next` di un aggiornamento riuscito: novità → notifiche, poi promemoria delle verifiche.
- Logout: si cancellano il registro e tutte le notifiche in attesa.
- `backgroundRefresh()` aspetta davvero il salvataggio dello snapshot prima di finire; il prossimo aggiornamento in
  background si chiede dopo almeno 2 ore (prima 6).
- `snapshot.json` passa a `.completeFileProtectionUntilFirstUserAuthentication`: con la protezione completa
  l'aggiornamento a telefono bloccato non poteva leggere né scrivere la cache.

## Limiti noti

- iOS decide quando concedere l'aggiornamento in background: voti, note e circolari arrivano con qualche ora di ritardo
  se l'app non viene aperta. I promemoria delle verifiche invece sono programmati e arrivano all'ora giusta.
