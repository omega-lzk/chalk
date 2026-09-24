# ClasseViva per macOS

App nativa (SwiftUI, macOS 26) per il registro elettronico ClasseViva.

- **Domani**: verifiche, consegne di Google Classroom, annotazioni del registro, orario del giorno e prossimi giorni
- **Agenda** settimanale con materia e docente per ogni annotazione, filtrabile per verifiche, compiti assegnati e annotazioni
- **Compiti** da Google Classroom, con scadenze e stato della consegna
- **Voti** per materia con grafici, **Assenze** con ore perse e percentuale sul monte ore, **Bacheca** con allegati
- **Calendario**: *ClasseViva – Agenda* (annotazioni ClasseViva) e *ClasseViva – Compiti* (consegne Classroom), aggiornati ogni 30 minuti

App non ufficiale, non affiliata a Gruppo Spaggiari Parma né a Google. Credenziali e token restano nel Portachiavi.

## Da dove arrivano i dati

| Dato | Fonte |
|---|---|
| Agenda, voti, assenze, lezioni, bacheca | API REST di ClasseViva (non ufficiale) |
| Orario | PDF della circolare "Orario dal …" più recente in bacheca (export Index Education), letto con PDFKit |
| Materia delle annotazioni | Ricavata da docente + orario (l'agenda ClasseViva riporta solo il docente) |
| Ore di assenza | Ricostruite dalle lezioni firmate: assenza = ore di quel giorno, ritardi/uscite = `evtValue` |
| Compiti | API di Google Classroom (OAuth con PKCE, sola lettura) |

## Struttura

| Percorso | Contenuto |
|---|---|
| `ClasseViva/` | App SwiftUI (viste, stato, design system) |
| `ClasseVivaKit/` | Pacchetto Swift: client ClasseViva e Classroom, parser dell'orario, statistiche, sync con EventKit (+ test) |
| `ClasseViva.xcodeproj` | Progetto Xcode (usa `ClasseVivaKit` come pacchetto locale) |
| `Config/` | Info.plist ed entitlement (sandbox, rete, calendari) |
| `scripts/` | Build senza Xcode, test, generazione icona |

## Compilare

Con Xcode: apri `ClasseViva.xcodeproj` e premi ⌘R.

Senza Xcode (solo Command Line Tools). L'app viene creata in `~/Library/Developer/ClasseViva`, perché dentro una cartella sincronizzata con iCloud `codesign` fallisce:

```bash
scripts/build-app.sh --open
```

Test:

```bash
scripts/test.sh
```

## Google Classroom

Serve un Client ID OAuth di tipo **iOS** con Bundle ID `local.classeviva.mac` e la Google Classroom API attiva.
L'app spiega i passaggi nella sezione Compiti. Pubblica la schermata di consenso: in modalità "Test" Google revoca l'accesso ogni 7 giorni.

## Debug

```bash
/usr/bin/log stream --predicate 'subsystem == "local.classeviva.mac"' --level debug
```

Con `open --env CLASSEVIVA_DUMP=1 ClasseViva.app` le risposte grezze dell'API vengono salvate in
`~/Library/Containers/local.classeviva.mac/Data/Library/Caches/ClasseViva/raw/`.

Se Spaggiari cambia gli header dell'API, aggiorna `ClasseVivaKit/Sources/ClasseVivaKit/API/APIConstants.swift`.
