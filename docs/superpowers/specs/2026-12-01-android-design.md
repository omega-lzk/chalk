# Chalk per Android: design

Stato: **approvato**. Fase 0 conclusa il 2 dicembre 2026 con raccomandazione A (Skip Fuse): vedi `docs/tecnica/android-fase0.md`. Il lavoro è un progetto grande, a fasi. Scritto il 1° dicembre 2026.

## 1. Intento e perché

Gli studenti della scuola che non hanno un iPhone non possono usare Chalk. Si vuole una versione Android per i compagni,
**completa tranne il widget**, gratuita come quella iOS.

Dev'essere riconoscibile come Chalk (colori, schede, pillole, anelli dei voti, tema scuro per primo) ma con i
**componenti di sistema in stile Android (Material)**: una finta app iOS su Android stona.

## 2. Obiettivi, non obiettivi, anti-obiettivi

**Obiettivi**
- Tutte le sezioni di oggi: Oggi/Domani, Agenda, Voti, Assenze (con elenchi per tipo e giustifica), Note, Pagelle, Bacheca,
  Classroom, Impostazioni; accesso con codice e password; aggiornamenti; notifiche; Calendario di sistema e Google
  Calendar; login Google; CIE e account genitore per il libretto; orario dal PDF; "Segnala un problema"; controllo versione.
- **Una sola base di codice** per la logica: una regola (ore, orario, sincronizzazione) si scrive e si prova una volta.
- Distribuzione come per iOS: un file nelle Releases di GitHub, senza Play Store.

**Non obiettivi**
- Il **widget** (rimandato).
- Il Play Store, e layout apposta per tablet e pieghevoli.
- Cambiare le regole di calcolo o i dati: l'Android fa ciò che fa l'iOS.

**Anti-obiettivi** (fallirebbe anche se "funziona")
- Due basi di codice che divergono col tempo.
- Un'app che finge di essere iOS.
- Dare ai compagni, senza dirlo, funzioni di sistema mai viste funzionare.
- **Rompere o rallentare l'app iOS**: è quella già in uso e deve restare com'è finché l'Android non è provato.

## 3. Vincoli

- **Nessun telefono né emulatore locale.** Si può verificare solo con GitHub Actions (il repository è pubblico: minuti
  gratuiti su tutti i runner).
- **Tester reali, ma a risposta lenta**: i giri di prova con persone vere sono pochi e non immediati.
- Uno sviluppatore solo e un'API non ufficiale (come per iOS).
- Il repository è pubblico: nessun dato personale, nessun nome di docente, nessuna chiave privata.
- Tutto in italiano, licenza MIT, tema scuro prima del chiaro, niente testi superflui nell'interfaccia.

## 4. Approcci considerati

| | Cosa è | Pro | Contro |
|---|---|---|---|
| **A. Swift su Android con Skip** (scelta) | `ClasseVivaKit` compilato per Android con lo Swift SDK for Android; l'interfaccia SwiftUI diventa Jetpack Compose con Skip Fuse | Una base di codice, regole una volta sola, molto riuso (circa 13.000 righe) | Ecosistema giovane; parti di SwiftUI mancanti da riscrivere; costi e licenza di Skip da verificare |
| B. Riscrittura Kotlin/Compose | Tutto in Kotlin, da `docs/tecnica/` come specifica | Android nativo, nessuna dipendenza nuova | Due basi, regole scritte due volte, lavoro maggiore |
| C. Logica Swift, interfaccia Kotlin | `ClasseVivaKit` su Android, interfaccia in Compose scritta a mano | Regole una volta, interfaccia pienamente nativa | Due linguaggi e due strumenti di compilazione insieme |
| Flutter, React Native | Riscrittura in un altro linguaggio | — | Nessun riuso: scartate |

**Scelta: A**, perché uno sviluppatore solo vuole una base di codice. **Criterio di uscita**: se la fase 0 mostra che
il pacchetto non compila o non gira su Android, o che Skip non regge le schermate principali, si passa a **C** (la logica
resta condivisa) e si rivede questo documento.

## 5. Cosa è deciso

### Struttura del repository (mia scelta, da verificare in fase 0)
L'app iOS resta come è, nel suo progetto Xcode. L'Android vive in una cartella a parte, con un suo `Package.swift` che
**include gli stessi file** di `ClasseViva/` e usa lo stesso `ClasseVivaKit`, senza spostarli, così l'iOS non cambia. Se
Skip richiede di spostare il codice dell'interfaccia in un pacchetto condiviso, la fase 0 lo dice e si decide con questo
vincolo: il comportamento e la compilazione dell'iOS non devono peggiorare.

### Aspetto
- **Material 3** per barra in basso, barra in alto, fogli, selettori e avvisi. Identità di Chalk su colori, carte,
  pillole, anelli e grafici.
- **Font e icone**: i simboli SF e il carattere arrotondato non esistono su Android. Si include un font aperto e si usano
  icone Material equivalenti.
- **Da riscrivere** perché non coperti da Skip: grafici dei voti, anelli (`Circle().trim`), sfondo animato dell'accesso,
  il menu a tendina di Oggi (riprogettato per lo scorrimento di Android), viste mancanti come `ContentUnavailableView` e
  `LabeledContent`, l'anteprima dei PDF (si apre in un visualizzatore esterno).

### Sostituzioni dei framework Apple (proposte, da verificare)

| Oggi | Su Android (proposta) |
|---|---|
| Portachiavi | Android Keystore con archivio cifrato |
| EventKit (Calendario di sistema) | `CalendarContract`: calendari **locali al telefono** (non sincronizzati come iCloud). Google Calendar resta uguale |
| PDFKit (testo con posizione) | Una libreria che estrae il testo con le coordinate (per esempio PdfBox-Android), dietro un protocollo, per riusare il lettore della griglia |
| CryptoKit | `swift-crypto` |
| Notifiche locali e `BGTaskScheduler` | Notifiche di Android (permesso richiesto) e `WorkManager` (minimo 15 minuti: i 2 ore attuali vanno bene) |
| `WKWebView` (CIE) | `WebView` con gestione dei cookie |
| `ASWebAuthenticationSession` (Google) | Custom Tabs con ritorno sul nostro schema |
| `os.Logger` | `logcat` |

Le parti Apple dentro il pacchetto si isolano dietro protocolli, con `#if` per piattaforma, senza duplicare le regole.

### Google su Android
Il Client ID dev'essere di tipo **Android**, registrato con il nome del pacchetto e l'**impronta SHA-1 della chiave con
cui si firma l'APK**: è più laborioso di iOS per chi si crea il proprio progetto Google Cloud. La guida nell'app va
riscritta per Android. Se la fase 0 mostra che è troppo, Classroom e Calendar restano facoltativi e dichiarati tali.

### Distribuzione
- Un **APK firmato** con una chiave tenuta stabile come secret delle Actions (se si perde, tutti reinstallano).
- Stesse Releases (`b<numero>`), con l'APK come secondo file; il controllo versione sceglie il file giusto per piattaforma.
- Si installa dal file, abilitando l'installazione da origini sconosciute: niente scadenza di 7 giorni. Il numero di build è
  quello del run, come su iOS.
- Compatibilità: l'Android minimo è **quello richiesto da Skip** (da verificare in fase 0).

### Verifica
- **Test della logica** di `ClasseVivaKit` eseguiti per Android in CI.
- **Emulatore in CI**: APK compilato su runner Mac (Skip richiede Xcode), avviato su un emulatore su Linux; con la
  **modalità demo** (dati inventati, senza rete) si apre ogni schermata e si salva uno screenshot, che si guarda
  per correggere l'interfaccia. Che la catena giri in CI è da dimostrare in fase 0.
- **Tester reali, a blocchi**: pochi giri, ognuno con una lista di controllo corta e specifica per quella fase, e
  "Segnala un problema" portato anche su Android per avere i log. Le funzioni che solo i tester possono provare sono
  accesso vero a ClasseViva, CIE, login Google, notifiche e Calendario.
- La **prima versione Android si chiama beta**.

### Fasi, con cosa si deve vedere per passare alla successiva
0. **Prova usa e getta**: (a) `ClasseVivaKit` compila e i suoi test passano su Android in CI; (b) un APK con una
   schermata di prova (anche con un grafico) si avvia su un emulatore in CI e ne esce uno screenshot; (c) l'estrazione del
   testo dal PDF con le posizioni funziona sull'orario di prova; (d) Android minimo, costi e licenza di Skip noti. Si decide
   A o C.
1. **Nucleo**: accesso, aggiornamento, Oggi/Domani, Agenda, Voti, Assenze, con la modalità demo che le mostra tutte.
2. **Resto delle sezioni**: Note, Pagelle, Bacheca, Classroom, Impostazioni.
3. **Parti di sistema**: notifiche, Calendario (di sistema e Google), login Google, CIE e genitore, orario dal PDF,
   segnalazione dei problemi. Primo giro con i tester.
4. **Distribuzione**: firma, release con l'APK, controllo versione e documentazione.

## 6. Cosa si lascia a chi costruisce

Struttura dei moduli e dei progetti, scelta delle librerie dei grafici e del PDF, mappa esatta delle icone, nome del
pacchetto (proposta: lo stesso Bundle ID `me.eurus.newreg`), dettagli di navigazione e animazioni, organizzazione dei
job di CI.

## 7. Da verificare in fase 0
- Quali parti di `ClasseVivaKit` non compilano per Android oltre a quelle elencate.
- Licenza e costi di Skip per un progetto pubblico e gratuito.
- Che la CI regga APK, test ed emulatore con screenshot.
- Estrazione del testo del PDF con le posizioni: stessa griglia dell'iOS?
- Se la configurazione di Google Android è fattibile da uno studente.
- Se il progetto Android può usare i file di `ClasseViva/` dove stanno, senza toccare il progetto Xcode.
