# Android, fase 0: rapporto della prova

Stato: **in corso** (task 1 e 2 conclusi; task 3–5 da fare). Piano: `docs/superpowers/plans/2026-12-02-android.md`.
Design: `docs/superpowers/specs/2026-12-01-android-design.md`.

## 1. `ClasseVivaKit` compila per Android (task 1)

**Esito: riuscito.** La workflow `.github/workflows/android-kit.yml` compila il pacchetto per Android (`skip android build
--configuration debug`) in circa 4 minuti e mezzo su un runner `macos-26`, di cui circa 3 per installare l'SDK.

### Cosa serve in CI

| Fatto | Valore verificato |
|---|---|
| Runner | `macos-26` (Xcode 26.6, Swift 6.3.3 di Apple) |
| Skip | `brew install skip` (circa 10 secondi) |
| SDK di Swift per Android | `skip android sdk install` risolve la versione **6.4.3** |
| Prima di installare l'SDK | **`swiftly init --assume-yes --skip-install --quiet-shell-followup`**: Skip installa la toolchain con `swiftly`, che sul runner non è inizializzato; senza questo passo l'installazione fallisce subito ("Install Host Toolchain") |
| Come parte | Una workflow nuova presente solo su un ramo **non si lancia con `gh workflow run`**: parte con `push` sui rami `code/android-*` |

### Cosa non compilava e come si è risolto

Il compilatore segnala un errore alla volta, quindi una parte è stata anticipata leggendo gli import. Tutto verificato dal
build verde finale; le firme pubbliche non sono cambiate e l'iOS non è stato toccato (213 test di prima più 5 nuovi,
tutti verdi; build iOS e Mac riuscite).

| Parte Apple | Dove | Come si è isolato |
|---|---|---|
| `Security` (Portachiavi) | `Auth/KeychainStore.swift` | `#if canImport(Security)`; su Android un'implementazione che lancia "non disponibile" (arriva con la fase 3) |
| `CryptoKit` (SHA-256) | `Classroom/GoogleOAuth.swift`, `Sync/SyncPlanner.swift` | Nuovo `Digest.sha256`: CryptoKit su Apple, `PureSHA256` (scritto a mano, provato sui vettori noti e contro CryptoKit ai confini del riempimento) altrove. **Niente `swift-crypto`**: una dipendenza dichiarata si risolverebbe anche in Xcode |
| `os.Logger` | `Log.swift` | `#if canImport(os)`; su Android stderr (logcat arriva con la fase 3) |
| `EventKit`, `CoreGraphics` | `Sync/CalendarSyncService.swift` | Tutto il file dentro `#if canImport(EventKit)` (il Calendario di Android è un'altra implementazione) |
| Protezione dei file (`.completeFileProtection…`) | `SnapshotStore`, `SharedContainer`, `NotificationLedger` | `Data.WritingOptions.atomicProtected`: protezione su Darwin, solo scrittura atomica altrove |
| App Group (`containerURL`) | `Persistence/SharedContainer.swift` | `#if canImport(Darwin)`; su Android nessun gruppo (il widget è fuori ambito) |
| `URLSession`, cookie | client di rete, `LibrettoWeb.swift` | `import FoundationNetworking` quando c'è |
| `URL.cachesDirectory`, `URL.applicationSupportDirectory` | 4 file | `URL.chalkCaches` e `URL.chalkApplicationSupport` dal `FileManager`, con un test che su Apple dà lo stesso percorso di prima |
| `utsname` (modello del telefono) | `Diagnostics/DiagnosticReport.swift` | `#if canImport(Darwin)`; su Android "—" (arriva con la fase 3) |

`PDFKit` (orario) era già dietro `#if canImport(PDFKit)`: su Android quel codice non esiste, e se ne occupa il task 4.
`Synchronization` (`Mutex`), `NSRegularExpression`, `DateFormatter`, i formati di data e le espressioni regolari di Swift
compilano senza interventi.

## 2. Test del pacchetto su Android (task 2)

**Esito: riuscito.** Il job `test` della stessa workflow costruisce i test per Android, li carica su un emulatore
(API 28, x86_64, con KVM) ed esegue quelli di Swift Testing: **217 test in 36 suite passati, 0 falliti**. Su Apple i test
sono 219: i 2 in più esistono solo su Apple (il confronto del SHA-256 con CryptoKit e il confronto delle cartelle con
quelle di Foundation). Sono passati su Android anche i test che dipendono dalle fixture in `Bundle.module`, quelli sulle
date (compreso `TimezoneTests`: il fuso italiano non dipende dal fuso del dispositivo), la sincronizzazione di Google
Calendar con il Google finto, le notifiche, il widget, la lettura dell'orario da testo con posizioni e la Sintetica.

### Come si fa in CI (Linux, `ubuntu-latest`)

| Passo | Dettaglio verificato |
|---|---|
| KVM | Regola `udev` per aprire `/dev/kvm`, necessaria per un emulatore veloce |
| Skip | `brew install skip` con Homebrew su Linux (`/home/linuxbrew/.linuxbrew/bin`) |
| Dipendenze della toolchain | **`sudo apt-get update && sudo apt-get -y install binutils-gold libcurl4-openssl-dev`**: senza queste `swiftly` fallisce l'installazione della toolchain; senza `apt-get update` l'indice è vecchio e il download dei pacchetti dà 404 |
| SDK | `swiftly init …` e `skip android sdk install` |
| Test | `reactivecircus/android-emulator-runner@v2` (API 28, x86_64) con `skip android test --testing-library testing --package-path ClasseVivaKit --arch x86_64` |
| Tempo | circa 4 minuti e mezzo (job completo, emulatore compreso) |

**Attenzione a un falso positivo trovato lungo la strada**: con `… | tee file.log` come comando del passo dell'emulatore, un errore
di compilazione dei test (due righe con `HTTPCookie` senza `import FoundationNetworking`) risultava "success", perché il
passo non ha `pipefail` e vale l'uscita di `tee`. Va tolto il `tee`; lo si è fatto, e l'esito vero è quello sopra. Anche i test
vogliono `import FoundationNetworking` dove usano `HTTPCookie` e `URLError`.

Skip su Linux, per un pacchetto Swift che non è un progetto Skip, funziona: `skip android build/test` non richiede macOS.
Questo semplifica la CI: potenzialmente tutto il lavoro sul pacchetto può girare su Linux (da verificare per l'app, task 3).

## 3. App di prova e screenshot (task 3)

**Esito: la catena funziona.** `android/` contiene un'app Skip Fuse (`ChalkProbe`, scheletro di `skip init --native-app`
senza la parte `Darwin/`) con una schermata nei colori di Chalk: carta, pillola, tre anelli (`Circle().trim`), grafico a
linee disegnato con `Path`, barra di avanzamento, tema scuro. La workflow `android-app.yml` compila l'APK su macOS e lo
avvia su un emulatore su Linux (API 34, x86_64); lo screenshot mostra la schermata disegnata correttamente.

Cose imparate:
- **`skip export` non va** senza il progetto Xcode (`Darwin/`): si usa `gradle -p Android assembleDebug`.
- **Architettura**: Gradle chiama `skip android build --arch automatic`, che sul runner Mac (ARM) produce solo `arm64-v8a`;
  l'emulatore su Linux è x86_64 e l'app si chiudeva con `UnsatisfiedLinkError`. La workflow sostituisce `automatic` con
  `x86_64` (un piccolo script davanti a `skip`). Per l'APK vero serviranno tutte le architetture.
- **Tempi**: la build Gradle su CI dura circa 23-25 minuti (da zero, senza cache); l'APK debug pesa circa 235 MB.
  Va ridotta con la cache prima delle fasi successive, o compilando sul Mac dello sviluppatore.
- Skip: gratuito, Android minimo API 28 (verificato in sezione 1).

### Riuso del DesignSystem e di ClasseVivaKit dentro l'app Skip

**Esito: si può, con un link simbolico e piccoli accorgimenti, senza spostare file né cambiare l'iOS.**
`android/Sources/ChalkProbe/Shared/DesignSystem.swift` è un link simbolico a `ClasseViva/DesignSystem/DesignSystem.swift`;
il pacchetto `android/` dipende da `ClasseVivaKit` (`.package(path: "../ClasseVivaKit")`) e definisce il flag `CHALK_SHARED`.
La schermata di prova usa `Card`, `CardHeader`, `Pill`, `GradeRing` e `Palette` veri, e girano sull'emulatore.

Cosa è servito nel file condiviso (tutto con `#if`, su Apple il codice resta lo stesso; l'iOS compila sul simulatore):
- `@Entry` non è supportato → chiave d'ambiente scritta a mano (`IsCompactKey`).
- `@State`/`@Environment` `private` nelle viste → non `private` (Skip non li può collegare).
- Parti legate a `AppState`/`AppSection` (riga dei compiti Classroom, anteprime, `AppSection.label`) → dentro `#if !CHALK_SHARED`.
- API di SwiftUI mancanti in Skip, con un piccolo helper ciascuna (`chalkMonospacedDigit`, `chalkSelectable`, `chalkHelp`,
  `chalkIgnoreChildren`, `chalkSymbolReplace`, `chalkSeparatorBorder`, `Palette.tertiary`): `monospacedDigit`, `textSelection`,
  `help`, `accessibilityElement(children:)`, `contentTransition(.symbolEffect)`, `.separator`, `.tertiary`.
- Colore dinamico chiaro/scuro (`UIColor`/`NSColor`) → su Android per ora solo la variante scura.
- Appunti (`UIPasteboard`) → ramo Android vuoto, da fare in fase 1.

Resta noto: **i simboli SF non esistono su Android** (`Image(systemName:)` mostra un triangolo di avviso): serve la mappa
verso icone Material (già prevista dal design). Il file `DesignSystem.swift` è lungo ~660 righe: una sola pagina di errori
del compilatore ha mostrato in blocco tutto quello che mancava, quindi per il resto dell'app ci si aspetta lo stesso
tipo di lavoro, fatto vista per vista.

### Ciclo di sviluppo sul Mac (importante per le fasi successive)
- In **CI** ogni giro costa 6-25 minuti. In **locale** (Mac con chip Apple, emulatore ARM) l'app si ricompila in
  circa **1 minuto** dopo la prima build (12 minuti) e si installa sull'emulatore in pochi secondi.
- L'ambiente sta in `~/Developer/Android` (`env.sh`, `uninstall.sh`; la toolchain Swift e l'SDK Android per Swift stanno in
  `~/Library`, circa 16 GB in tutto con l'emulatore). Passi: `source ~/Developer/Android/env.sh`,
  poi `gradle -p Android assembleDebug` da `android/`.
- Trappole incontrate: SwiftPM scarica il binario di Skip e può restare fermo su un blocco col PIN (Portachiavi); un APK
  firmato dalla CI e uno firmato dal Mac non si aggiornano a vicenda (`adb uninstall` prima); l'APK di prova pesa ~240 MB in debug.

## 4. Testo del PDF con le posizioni (task 4)

**Esito: funziona su Android**, con un lettore scritto in Swift puro (nessuna libreria Android né ponte con Kotlin).
- `Timetable/PortablePDF.swift`: legge gli oggetti del PDF senza fidarsi della tabella xref, decomprime i flussi Flate con
  `Timetable/Inflate.swift` (deflate scritto a mano, nessuna dipendenza), interpreta gli operatori di testo (`Tf`, `Tm`, `Td`,
  `Tj`, `TJ`…) e restituisce `TextRun` con il rettangolo. Font semplici (MacRoman, WinAnsi) e Type0 con `ToUnicode`.
- `TimetableParser.read(url:)` resta con PDFKit su Apple e usa il lettore portabile altrove; `readPortable(url:)` lo espone
  su ogni piattaforma. La normalizzazione dei pezzi (`TextRun.normalize`) è condivisa: stessa regola dei frammenti ("B", "_", "20" → "B_20").
- Il PDF di prova è sintetico (`scripts/make-orario-prova.swift` → `Tests/.../Fixtures/orario-prova.pdf`, solo "DOCA", nessun dato vero).
- **Test**: nuovi in `TimetablePDFTests` (sintetico, cifrato, MD5, RC4, unione delle parole…), tutti verdi sul Mac (231/231); su Android la CI li riesegue.

Cose da sapere:
- **PDFKit fonde in una riga il testo sulla stessa linea di base** (sul PDF sintetico non trovava le etichette); il lettore
  portabile dà un pezzo per cella, ed è proprio quello che la griglia vuole. Quindi il PDF sintetico non è un riferimento per PDFKit.
### Prova su un orario vero (30 novembre 2026, 2 pagine, 43 classi)
Fatta in locale sul PDF vero (non è nel repository). Cose scoperte, in ordine:
1. **Il PDF vero è cifrato** (gestore Standard, RC4 a 40 bit, nessuna password per aprirlo, copia vietata): PDFKit lo decifra da
   solo, il lettore portabile all'inizio vedeva zero pezzi. Ora decifra (`Timetable/PDFCrypto.swift`: MD5 e RC4 a mano,
   V1/V2 e R2/R3). AES (V4/V5) non è coperto e viene segnalato come errore. Test con un PDF cifrato inventato
   (`scripts/make-orario-cifrato.py`, cifratura scritta in Python, controllata da PDFKit) e con vettori noti di MD5 e RC4.
2. **Il testo è spezzettato** in più operazioni (le sigle come "L CHIM" o "3A Inf." sono pezzi separati): PDFKit li unisce
   guardando le lettere, il lettore portabile li unisce con soglie sulla distanza (0,4 volte il corpo; uno spazio se la distanza
   supera 0,5 punti; nella colonna delle classi 0,7 volte il corpo), tarate sul PDF vero. La soglia è stretta: tra 0,3 e 0,5 il
   risultato cambia molto. **Va ricontrollata ogni volta che esce un orario nuovo** con il test sotto.
3. **Risultato**: 43/43 etichette uguali a PDFKit; **42 classi su 43 con le stesse lezioni** (giorno, ora, durata, sigla); su
   1242 ore confrontate **11 differiscono** per docente e aula (le altre sono identiche in ogni campo). Il resto va guardato in fase 3.
- Controllo a mano: `CLASSEVIVA_REAL_PDF=/percorso.pdf swift test --filter realPDF` da `ClasseVivaKit` (soglia: ≥ 97% di lezioni uguali).
- Non coperti: oggetti compressi (`ObjStm`), AES, `/Differences` (il PDF vero ne ha uno: nessun effetto visibile finora).

## 5. Decisione (task 5)

**Raccomandazione: approccio A (Swift su Android con Skip Fuse). Non serve passare a C.**

Il criterio di uscita del design era: se il pacchetto non compila o non gira su Android, o se Skip non regge le schermate
principali, si passa a C. Non è scattato:

| Domanda della fase 0 | Esito |
|---|---|
| (a) `ClasseVivaKit` compila e i test passano su Android in CI | Sì: 223/223 su emulatore Android (API 28) |
| (b) Un APK con una schermata di prova gira su emulatore | Sì, in CI (x86_64) e in locale (ARM); schermata con carta, pillola, anelli e grafico |
| (c) Testo del PDF con posizioni | Sì, in Swift puro, provato anche su un orario vero (cifrato): 42 classi su 43 con le stesse lezioni di PDFKit (sezione 4) |
| (d) Android minimo, costi, licenza di Skip | Android minimo 9 (API 28); Skip è gratuito per progetti come questo (da riverificare le condizioni di licenza prima della release) |
| Riuso dei file di `ClasseViva/` dove stanno | Sì: link simbolico + flag `CHALK_SHARED`, iOS invariato |

**Rischi che restano** (vanno nel piano delle fasi 1-4):
1. Le API di SwiftUI mancanti in Skip emergono vista per vista (11 nel DesignSystem): ogni schermata costa un giro di aggiustamenti.
2. I simboli SF vanno mappati su icone Material; il colore dinamico chiaro/scuro va fatto per Android.
3. **Non provati**: accesso vero a ClasseViva, Portachiavi/archivio cifrato, notifiche, Calendario, login Google, CIE, `WebView`. Solo i tester possono verificarli.
4. APK debug di ~240 MB: da misurare in release (con `minify` e tutte le architetture) prima di distribuire.
5. Ecosistema Skip giovane: gli aggiornamenti possono rompere la build (si fissa la versione).
6. La build in CI è lenta (6-25 minuti); lo sviluppo vero si fa in locale (sezione 3).

**Proposta per le fasi successive**: lasciare invariato il piano; nella fase 1 portare per prime le sezioni che usano
`AppState` (separando le parti legate all'app dal DesignSystem), partendo da accesso, Oggi/Domani e Voti, e controllare ogni schermata
con screenshot dall'emulatore locale.
