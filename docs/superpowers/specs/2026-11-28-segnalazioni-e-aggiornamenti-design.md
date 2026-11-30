# "Segnala un problema" e avviso "versione nuova" — design

Data: 28 novembre 2026 · Piattaforme: iPhone e iPad (Mac invariato)

## Perché

L'app passa ai compagni. Quando qualcosa non va serve sapere cosa è successo senza chiedere screenshot o dati personali,
e chi ha installato l'IPA deve accorgersi che ne esiste uno nuovo. Il repository `omega-lzk/classeviva-mac` è privato:
i compagni non vedono né gli artifact né le release.

## Obiettivi / non obiettivi

- **Obiettivi:** un testo di diagnostica che lo studente invia lui (Messaggi, Mail, WhatsApp…), senza dati personali;
  un avviso discreto nelle Impostazioni quando c'è una build più recente.
- **Non obiettivi:** invio automatico, server propri, aggiornamento automatico dell'app, cambiamenti su Mac.
- **Anti-obiettivo:** avvisi a comparsa.

## A) Segnala un problema

### Registro
- `Log` (in `ClasseVivaKit`) diventa una facciata: `Log.write(.api, .info, "…")`. Ogni riga passa dal `Redactor`, poi va
  sempre su OSLog; su iOS anche in un registro circolare `Application Support/Diagnostica/log.txt`
  (`DiagnosticLog`, actor): al massimo 300 righe e 7 giorni.
- Formato della riga: `2026-11-28 10:15:03 api error: messaggio` (ora italiana).

### Redactor (Kit, testato)
- `students/<x>/` → `students/•/`
- email → `•@•`
- dopo `token`, `pass`, `pwd`, `Authorization` (anche `Bearer …`) → `•`
- codici utente `[A-Z]?\d{6,}[A-Z]?` → `•`
- UUID, hash esadecimali (8+ caratteri con cifre e lettere) e sequenze di 4+ cifre → `#`
- testo tagliato a 120 caratteri.
- Tolti dai log anche la classe dell'orario e il nome del file della circolare.

### DiagnosticReport (Kit, testato)
- App: versione, build, commit (`CVCommit` in Info.plist).
- Dispositivo: modello (`uname`), versione di iOS, iPhone/iPad, lingua, tema.
- Stato: accesso sì/no, tipo di accesso al libretto (studente, genitore, CIE, non disponibile), Calendario autorizzato,
  ultimo aggiornamento relativo ("3 ore fa").
- Ultime 100 righe del registro.
- Dallo snapshot si legge solo `updatedAt`: niente nome, scuola, classe, voti, ID, credenziali. Un test lo verifica con
  lo snapshot demo completo.

### Interfaccia (iOS)
- Impostazioni → sezione con "Segnala un problema", sotto le voci Calendario, Classroom, Account.
- Foglio: campo facoltativo "Cosa è successo?", testo della diagnostica in sola lettura, `ShareLink` "Invia" e "Copia".
  Niente invio automatico.

## B) Versione nuova

### Numero di build
- Build = numero del run di GitHub Actions: `scripts/build-ipa.sh` passa `CURRENT_PROJECT_VERSION=${RUN_NUMBER:-1}` e
  `CV_COMMIT=${SHORT_SHA:-dev}`; `ipa.yml` li esporta. Info.plist: `CVCommit = $(CV_COMMIT)`.

### Distribuzione pubblica
- Repository pubblico separato `omega-lzk/classeviva-app` (lo crea l'utente) con le Releases e un `source.json` nel
  formato SideStore/AltStore (`name`, `identifier`, `sourceURL`, `apps[…versions[…]]`, `news`).
- `ipa.yml` ha due input: `pubblica` (booleano, falso) e `note` (testo). Con `pubblica` e il secret `RELEASE_TOKEN`:
  `gh release create b<run>` nel repository pubblico con l'IPA, poi `scripts/update-source.sh` (jq) aggiunge la versione
  in cima a `source.json`. Senza secret il passo si salta con un avviso e la build resta verde.

### UpdateChecker (Kit, testato)
- Legge `https://raw.githubusercontent.com/omega-lzk/classeviva-app/main/source.json` al massimo ogni 24 ore, all'apertura
  e al ritorno nell'app. Errori ignorati.
- Aggiornamento se `buildVersion` della prima versione della prima app è maggiore di `CFBundleVersion` locale. Non si
  confronta il bundle ID (SideStore lo cambia). La versione ignorata resta salvata.

### Interfaccia (iOS)
- Impostazioni: in cima la riga "Versione X disponibile" con le note, "Scarica IPA" (Safari) e "Ignora questa versione".
- Pallino sull'ingranaggio delle Impostazioni (iPhone e iPad) e sulla scheda Altro (iPhone).
- In fondo alle Impostazioni: "Versione 0.1.0 (57)".
- Nessun avviso a comparsa.

## Rischi

- Nessun SDK Apple nelle sessioni cloud: la logica pura è provata con Swift per Linux, il resto solo dalla CI su macOS.
- `raw.githubusercontent.com` tiene in cache il file per qualche minuto: l'avviso può arrivare con un po' di ritardo.
