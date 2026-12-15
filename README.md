# Chalk

Chalk è un'app per leggere il registro elettronico **ClasseViva** da iPhone e iPad (e dal Mac, compilandola da sé):
agenda, compiti, voti, assenze, bacheca e orario in un'unica app, con notifiche e widget.

È un progetto di uno studente, gratuito e senza scopo di lucro. **Non è un'app ufficiale**: non è affiliata a
Gruppo Spaggiari Parma né a Google. "ClasseViva" è un marchio di Spaggiari.

## Cosa fa

- **Oggi / Domani**: le verifiche, i compiti, le annotazioni e l'orario del giorno. Nei giorni di scuola si apre su
  Oggi (anche dopo l'ultima ora), negli altri sul prossimo giorno di scuola. Tirando giù la pagina compare la barra
  ↻ · Domani · ↻: rilasciando al centro si cambia giorno, spostandosi a sinistra o a destra si ricarica.
- **Widget** Oggi/Domani (Home piccolo e medio, schermata di blocco): le prossime ore e le verifiche.
- **Agenda**: un giorno per pagina con le lezioni firmate (materia, argomento, docenti), i compiti assegnati, le
  verifiche e le annotazioni, e in cima assenze, ritardi e uscite del giorno.
- **Voti**: media generale (calcolata come in ClasseViva), grafico dell'andamento, media per materia e il voto che
  serve per arrivare al 6.
- **Assenze**: ore di assenza ufficiali e percentuale sul monte ore. Toccando Assenze, Ritardi o Uscite si apre
  l'elenco di quel tipo, con lo stato di ognuno e la giustifica di quelli mancanti. Si possono anche creare
  giustificazioni in anticipo.
- **Note, Pagelle e Bacheca**: note e richiami, pagelle e allegati delle circolari, con presa visione e adesione.
- **Classroom** (facoltativo): le consegne di Google Classroom con scadenza e stato.
- **Calendario** (facoltativo): agenda e compiti in due calendari, "Chalk – Agenda" e "Chalk – Compiti", nel Calendario
  di sistema oppure su Google Calendar.
- **Notifiche**: nuovi voti, note e circolari, e il promemoria delle verifiche alle 18 del giorno prima. Si spengono
  una per una dalle Impostazioni.

## Installare

Serve un iPhone o iPad con **iOS / iPadOS 26**. L'app non è sull'App Store: si installa da un file `.ipa`, firmato
con il tuo Apple ID da uno di questi strumenti (scegli quello che preferisci, ognuno ha le sue istruzioni):

- **SideStore**
- **AltStore**
- **Sideloadly**

1. Scarica l'ultimo `ClasseViva.ipa` da [Releases](https://github.com/omega-lzk/chalk/releases/latest).
2. Installalo con lo strumento che hai scelto.
3. Con un Apple ID gratuito l'app scade dopo **7 giorni** e va reinstallata o rinnovata dallo stesso strumento: i
   dati restano.

Nelle Impostazioni, quando c'è una versione nuova, compare "Versione … disponibile" con il link per scaricarla.
L'app controlla al massimo una volta al giorno.

Sul Mac non c'è un file pronto: si compila dal codice (vedi sotto).

## Primo accesso

1. Accedi con il **codice utente** e la **password** di ClasseViva (quelli del sito del registro).
2. Rispondi alla domanda sulla religione: se esci da scuola durante l'ora, il limite di assenze è più basso.
3. Scegli se collegare il Calendario (di sistema o Google). Si può saltare e farlo dopo dalle Impostazioni.

Con l'account di un genitore l'app funziona, ma il totale ufficiale delle ore di assenza non viene letto.

## Privacy

- Le credenziali e le sessioni stanno nel **Portachiavi** del tuo dispositivo. I dati del registro sono salvati solo
  sul dispositivo: non c'è nessun server dell'app. Fanno eccezione gli eventi che scegli di salvare nel Calendario (di sistema
  o Google), che finiscono nel calendario che hai scelto.
- L'app parla con **ClasseViva** (`web.spaggiari.eu`), con **Google** solo se colleghi Classroom o Calendar, e con
  **GitHub** una volta al giorno per vedere se c'è una versione nuova.
- **Segnala un problema** (Impostazioni) prepara un testo con versione, dispositivo e ultime righe del registro
  degli eventi, ripulite da codici, email e token. **Niente parte da sola**: lo invii tu, se vuoi, e puoi leggerlo
  prima.

## Limiti noti

- L'API di ClasseViva non è documentata né ufficiale: se Spaggiari cambia qualcosa, una parte dell'app può smettere di
  funzionare finché non viene aggiornata.
- Il **monte ore** (1056 ore, massimo 264 di assenza; 256 per chi esce durante religione) segue il regolamento
  della scuola per cui è nata l'app. Per un'altra scuola la percentuale e il limite possono non essere giusti.
- L'**orario** viene letto dal PDF della circolare "Orario dal …" in bacheca: se la tua scuola lo pubblica in altro
  modo, o la classe non si trova, l'app te lo dice e ti fa scegliere la riga.
- **Giustificare** dall'app funziona solo se la scuola usa il libretto web e il tuo account è abilitato. Da studente
  non maggiorenne di solito serve l'accesso con la **CIE** o con l'account del genitore, che l'app propone.
- **Google Classroom e Calendar** richiedono un tuo Client ID (la guida passo passo è nell'app) e hanno un solo
  account Google per tutte e due le funzioni.

## Segnalare un problema o proporre una cosa

Dall'app: Impostazioni › Segnala un problema. Oppure apri una
[segnalazione](https://github.com/omega-lzk/chalk/issues/new/choose) qui su GitHub.

---

## Per chi sviluppa

Licenza [MIT](LICENSE). La documentazione di progetto è in [`docs/`](docs/): il riepilogo è `docs/riepilogo.md` e la
**documentazione tecnica** (architettura, API di ClasseViva, classi e metodi, regole di calcolo, analisi del lavoro) è in
[`docs/tecnica/`](docs/tecnica/README.md).

### Struttura

| Percorso | Contenuto |
|---|---|
| `ClasseViva/` | App SwiftUI multipiattaforma (viste, stato, design system); le differenze Mac/iOS sono in `#if os(...)` |
| `ClasseVivaWidget/` | Estensione del widget Oggi/Domani (solo iOS e iPadOS); i dati li prepara l'app nell'App Group |
| `ClasseVivaKit/` | Pacchetto Swift: client ClasseViva, Classroom e Google Calendar, parser dell'orario, statistiche, notifiche, sync con EventKit (+ test) |
| `ClasseViva.xcodeproj` | Progetto Xcode (usa `ClasseVivaKit` come pacchetto locale) |
| `Config/` | Info.plist ed entitlement (sandbox, rete, calendari; App Group per app e widget su iOS) |
| `scripts/` | Build senza Xcode, test, IPA, autotest, screenshot, generazione icona |
| `docs/` | Riepilogo, pubblicazione delle release, note sulle API, specifiche e piani |

I nomi interni (progetto, moduli) sono rimasti quelli di prima del nome Chalk. Il Bundle ID è `me.massimojanconte.chalk`
(fino alla release b94 era `me.eurus.newreg`: chi aveva quella versione installa la nuova come app separata, rifà l'accesso e cancella la vecchia).

### Da dove arrivano i dati

| Dato | Fonte |
|---|---|
| Agenda, voti, assenze, lezioni, bacheca, note | API REST di ClasseViva (non ufficiale, `/rest/v1`) |
| Compiti assegnati | `homeworks` della stessa API |
| Orario | PDF della circolare "Orario dal …" più recente in bacheca (export Index Education), letto con PDFKit |
| Materia delle annotazioni | Ricavata da docente + orario (l'agenda riporta solo il docente) |
| Ore di assenza | Totale ufficiale letto dalla scheda Sintetica del registro web (mai una stima) |
| Giustificazioni | Libretto web (`/rest/w1`, con i cookie del login web) |
| Classroom e Calendar | API di Google (OAuth con PKCE) |

### Compilare

Con Xcode: apri `ClasseViva.xcodeproj`, scegli come destinazione *My Mac*, un simulatore o il tuo iPhone e premi ⌘R.

Su iPhone o iPad: collega il dispositivo, in Xcode › Settings › Accounts aggiungi il tuo Apple ID, nel target
*ClasseViva* › Signing & Capabilities scegli come Team il tuo "Personal Team", scegli il dispositivo e premi ⌘R. Sul
telefono attiva *Modalità sviluppatore* e, al primo avvio, autorizza il certificato in *Impostazioni › Generali ›
VPN e gestione dispositivi*. Con un Apple ID gratuito l'app scade dopo 7 giorni.

Senza Xcode (solo Command Line Tools), per il Mac. L'app viene creata in `~/Library/Developer/ClasseViva`, perché dentro
una cartella sincronizzata con iCloud `codesign` fallisce:

```bash
scripts/build-app.sh --open
```

Test del pacchetto:

```bash
scripts/test.sh
```

### Widget e App Group

Il widget legge i dati che l'app salva nell'App Group `group.me.massimojanconte.chalk`. Con SideStore o AltStore il nome del
gruppo cambia e l'app lo trova da sola; finché l'app non si è aggiornata almeno una volta il widget mostra "Apri
Chalk".

### Libretto web

Il libretto web non è nell'API dell'app (`/rest/v1`, token) ma in quella del sito (`/rest/w1`), con il login web
(cookie solo in memoria, stesse credenziali). Il formato è ricostruito dalla documentazione non ufficiale: con
`CLASSEVIVA_DUMP=1` le risposte grezze finiscono nella cache come `w1-…`, utili se qualcosa non torna. La
giustificazione si invia con un solo tocco, senza seconda conferma.

### Google Classroom e Calendar

Serve un Client ID OAuth di tipo **iOS** con Bundle ID `me.massimojanconte.chalk`, con la Google Classroom API attiva e, per
Google Calendar (solo iPhone e iPad), anche la Google Calendar API. Lo stesso Client ID vale per Mac, iPhone e iPad.
Pubblica la schermata di consenso: in modalità "Test" Google revoca l'accesso ogni 7 giorni.

### Release

Le release si fanno dalle Actions (IPA › Run workflow, con "Pubblica"): vedi `docs/pubblicazione.md`.

### Debug

```bash
/usr/bin/log stream --predicate 'subsystem == "me.massimojanconte.chalk"' --level debug
```

Con `open --env CLASSEVIVA_DUMP=1 ~/Library/Developer/ClasseViva/ClasseViva.app` le risposte grezze dell'API vengono
salvate in `~/Library/Containers/me.massimojanconte.chalk/Data/Library/Caches/ClasseViva/raw/`.

Se Spaggiari cambia gli header dell'API, aggiorna `ClasseVivaKit/Sources/ClasseVivaKit/API/APIConstants.swift`.
