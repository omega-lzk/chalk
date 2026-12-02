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

Da fare ancora in questo task: l'esperimento sul riuso dei file di `ClasseViva/DesignSystem` senza spostarli.

## 4. Testo del PDF con le posizioni (task 4)

_Da fare._

## 5. Decisione (task 5)

_Da fare._
