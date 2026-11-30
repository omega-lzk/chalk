# ClasseViva per macOS e iOS

App nativa (SwiftUI, macOS 26 e iOS/iPadOS 26) per il registro elettronico ClasseViva.

- **Domani** (su iPhone e iPad **Oggi**): verifiche, consegne di Google Classroom, annotazioni del registro, orario del giorno e prossimi giorni
- **Widget** Oggi/Domani su iPhone e iPad (Home piccolo e medio, schermata di blocco): prossime ore e verifiche del giorno
- **Agenda** settimanale con materia e docente per ogni annotazione, filtrabile per verifiche, compiti assegnati e annotazioni
- **Compiti** da Google Classroom, con scadenze e stato della consegna
- **Voti** per materia con grafici, **Assenze** con ore perse e percentuale sul monte ore, **Bacheca** con allegati
- **Calendario**: *ClasseViva – Agenda* (annotazioni ClasseViva) e *ClasseViva – Compiti* (consegne Classroom), aggiornati ogni 30 minuti su Mac; su iPhone e iPad all'apertura, al ritorno nell'app dopo più di 10 minuti e in background non prima di 2 ore, quando iOS lo consente. Su iPhone e iPad gli eventi si possono salvare anche in **Google Calendar**
- **Notifiche** (iPhone e iPad): nuovi voti, note e circolari, e il promemoria delle verifiche alle 18 del giorno prima; ognuna si spegne dalle Impostazioni
- **Segnala un problema** (iPhone e iPad): un testo di diagnostica senza dati personali, da inviare a chi segue l'app; l'app avvisa anche quando c'è una versione nuova

App non ufficiale, non affiliata a Gruppo Spaggiari Parma né a Google. Credenziali e token restano nel Portachiavi.

## Da dove arrivano i dati

| Dato | Fonte |
|---|---|
| Agenda, voti, assenze, lezioni, bacheca | API REST di ClasseViva (non ufficiale) |
| Orario | PDF della circolare "Orario dal …" più recente in bacheca (export Index Education), letto con PDFKit |
| Materia delle annotazioni | Ricavata da docente + orario (l'agenda ClasseViva riporta solo il docente) |
| Ore di assenza | Totale ufficiale letto dalla scheda Sintetica del registro web (mai una stima); limite 264 ore (256 per chi esce durante religione) |
| Compiti | API di Google Classroom (OAuth con PKCE, sola lettura) |

## Struttura

| Percorso | Contenuto |
|---|---|
| `ClasseViva/` | App SwiftUI multipiattaforma (viste, stato, design system); le differenze Mac/iOS sono in `#if os(...)` |
| `ClasseVivaWidget/` | Estensione del widget Oggi/Domani (solo iOS e iPadOS); i dati li prepara l'app nell'App Group |
| `ClasseVivaKit/` | Pacchetto Swift: client ClasseViva, Classroom e Google Calendar, parser dell'orario, statistiche, notifiche, sync con EventKit (+ test) |
| `ClasseViva.xcodeproj` | Progetto Xcode (usa `ClasseVivaKit` come pacchetto locale) |
| `Config/` | Info.plist ed entitlement (sandbox, rete, calendari; App Group per app e widget su iOS) |
| `scripts/` | Build senza Xcode, test, generazione icona |

## Compilare

Con Xcode: apri `ClasseViva.xcodeproj`, scegli come destinazione *My Mac*, un simulatore o il tuo iPhone e premi ⌘R.

### Su iPhone o iPad

1. Collega l'iPhone al Mac con il cavo (la prima volta) e sbloccalo.
2. In Xcode › Settings › Accounts aggiungi il tuo Apple ID.
3. Nel target *ClasseViva* › Signing & Capabilities scegli come Team il tuo "Personal Team".
4. Scegli l'iPhone come destinazione e premi ⌘R. Sull'iPhone attiva *Impostazioni › Privacy e sicurezza › Modalità sviluppatore* e,
   al primo avvio, autorizza il certificato in *Impostazioni › Generali › VPN e gestione dispositivi*.

Con un Apple ID gratuito l'app scade dopo 7 giorni: basta ricompilarla da Xcode (i dati restano).
Con l'Apple Developer Program (99 €/anno) dura un anno e si può distribuire con TestFlight.

Su iPhone le sezioni sono schede (Assenze e Bacheca in "Altro"), si aggiorna trascinando verso il basso
e le impostazioni sono nell'ingranaggio in alto. Su iPad c'è la barra laterale.

Su iPhone e iPad la prima sezione è **Oggi** nei giorni di scuola (anche dopo l'ultima ora) e il prossimo giorno di
scuola negli altri giorni. Tirando giù la pagina compare la barra ↻ · Domani · ↻: rilasciando al centro si passa
a Domani (e da lì di nuovo a Oggi), spostandosi a sinistra o a destra si ricarica.

Il **widget** mostra Oggi fino alla fine dell'ultima ora (dall'ora in corso), poi il prossimo giorno di scuola dalla 1ª ora.
Legge i dati che l'app salva nell'App Group `group.me.eurus.newreg` (con SideStore/AltStore il nome cambia e l'app
lo trova da sola); finché l'app non si è aggiornata almeno una volta mostra "Apri ClasseViva".

Senza Xcode (solo Command Line Tools). L'app viene creata in `~/Library/Developer/ClasseViva`, perché dentro una cartella sincronizzata con iCloud `codesign` fallisce:

```bash
scripts/build-app.sh --open
```

Test:

```bash
scripts/test.sh
```

## Libretto web (giustificazioni)

Da **Assenze**, accanto a ogni evento da giustificare c'è **Giustifica**: causale, motivo e, per ritardi e uscite,
l'orario (e chi ha ritirato lo studente). Prima dell'invio l'app chiede conferma. Le giustificazioni in attesa si
possono annullare finché la scuola lo permette. Serve un account abilitato (genitore o studente maggiorenne) e una
scuola che usa il libretto web: altrimenti il pulsante non compare.

Da studente non maggiorenne il libretto di solito non è disponibile con la password: in Assenze compaiono
**Accedi con CIE** (la pagina di login di ClasseViva dentro l'app; si tiene solo la sessione del sito, nel
Portachiavi, e quando scade si rifà l'accesso) e **Accesso genitore** (codice e password del genitore, usati solo
per il libretto). Il resto dell'app resta con l'account dello studente.

Il libretto web non è nell'API dell'app (`/rest/v1`, token) ma in quella del sito (`/rest/w1`), con il login web
(cookie solo in memoria, stesse credenziali). Il formato è ricostruito dalla documentazione non ufficiale: con
`CLASSEVIVA_DUMP=1` le risposte grezze finiscono nella cache come `w1-…`, utili se qualcosa non torna.

## Google Classroom

Serve un Client ID OAuth di tipo **iOS** con Bundle ID `me.eurus.newreg` e la Google Classroom API attiva
(lo stesso Client ID vale per Mac, iPhone e iPad). Per salvare gli eventi su Google Calendar (solo iPhone e iPad)
attiva anche la **Google Calendar API**: Classroom e Calendario usano un solo accesso, quindi lo stesso account Google.
L'app spiega i passaggi nella sezione Compiti. Pubblica la schermata di consenso: in modalità "Test" Google revoca l'accesso ogni 7 giorni.

## Debug

```bash
/usr/bin/log stream --predicate 'subsystem == "me.eurus.newreg"' --level debug
```

Con `open --env CLASSEVIVA_DUMP=1 ClasseViva.app` le risposte grezze dell'API vengono salvate in
`~/Library/Containers/me.eurus.newreg/Data/Library/Caches/ClasseViva/raw/`.

Se Spaggiari cambia gli header dell'API, aggiorna `ClasseVivaKit/Sources/ClasseVivaKit/API/APIConstants.swift`.
