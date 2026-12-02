# Android, fase 0: rapporto della prova

Stato: **in corso** (task 1 concluso; task 2–5 da fare). Piano: `docs/superpowers/plans/2026-12-02-android.md`.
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

_Da fare._

## 3. App di prova e screenshot (task 3)

_Da fare._

## 4. Testo del PDF con le posizioni (task 4)

_Da fare._

## 5. Decisione (task 5)

_Da fare._
