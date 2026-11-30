# Classe giusta nell'orario — design breve

Data: 28 novembre 2026 · Piattaforme: logica per tutte; interfaccia nuova solo iPhone e iPad (Mac: solo testi corretti)

## Perché

L'orario viene dal PDF della circolare in bacheca e la riga della classe si sceglieva con la prima etichetta che
*iniziava* con il codice: uno studente di "1A" senza riga "1A" vedeva in silenzio l'orario di "1AG". Il codice si
ricavava dalla prima parola del registro ("1^A", "1 A" fallivano), si guardava solo il primo allegato con "classi",
e "orari" prendeva anche gli orari di ricevimento. Se la classe mancava, l'app diceva solo "Orario non ancora
disponibile" e al cambio d'anno restava l'orario della classe vecchia. Deve funzionare per tutte le classi del Volterra.

## Obiettivi / non obiettivi

- **Obiettivo:** mai l'orario di un'altra classe senza che lo studente lo sappia; quando l'abbinamento non è sicuro,
  dirlo e far scegliere la riga.
- **Non obiettivi:** nuova interfaccia su Mac; leggere PDF di formati diversi da quello di EDT; monte ore e
  conteggio delle assenze (lavoro separato).

## Design

### Codice della classe — `ClassCode` (ClasseVivaKit)

- `parse(classDesc)`: dal primo numero, saltando separatori (`^ ° ª - _ . /` e spazi), più le lettere che seguono:
  "1^A" → "1A", "1 A" → "1A", "4C INFORMATICA" → "4C". Le parole dopo il codice ("INFORMATICA") restano come *indizio*.
- Etichette confrontate **normalizzate**: solo lettere e cifre, maiuscole ("4C_INF" → "4CINF").

### Abbinamento — `ClassCode.match`

1. Etichetta uguale al codice → presa.
2. Altrimenti le etichette "codice + sole lettere" ("1AG", "4CI"; non "1A2", non "11A"):
   - se **una sola** ha le lettere in più confermate dall'indizio del registro ("I"/"INF" di "INFORMATICA", o le
     iniziali di più parole) → presa;
   - se sono due o più → `.ambiguous([etichette])`;
   - una sola **non confermata** → `.notFound`.
3. Nessuna → `.notFound(code)`.

Mai una scelta silenziosa. *Decisione presa in implementazione:* la regola "una sola etichetta → presa" da sola
avrebbe rifatto l'errore "1A" → "1AG"; i casi di prova chiedono sia "1A" con solo "1AG" → non trovata, sia "4C" con
"4CI" → presa. Le distingue l'indizio: "4C INFORMATICA" conferma la "I", "1A" non conferma la "G". Se il registro non
ha l'indirizzo, lo studente sceglie la riga una volta.

### PDF — `TimetableDocument` e `TimetableParser.read`

- `TimetableParser.read(url:)` legge tutte le pagine; `TimetableDocument` espone **tutte le etichette** (`labels`),
  l'orario di un'etichetta (`timetable(forLabel:)`) e `lookup(classDesc:choice:)`.
- `Timetable.className` è l'etichetta normalizzata della riga usata ("1A", "4CI").
- `Grid` e `TextRun` sono `internal` per costruire pagine sintetiche nei test; le parti PDFKit sono sotto
  `#if canImport(PDFKit)`.

### Circolari — `TimetableSource.candidates`

- Circolari con "orari" nel titolo ma senza "ricevimento" o "segreteria", dalla più recente (al massimo 3).
- Per ciascuna: prima **tutti** gli allegati con "classi" nel nome, poi gli altri PDF (nome ".pdf" o senza estensione).
- `TimetableSearch` li prova in ordine (download e lettura nell'app) e si ferma alla classe trovata o ambigua.
  Se un download fallisce e la classe non si è trovata, non si cambia nulla e si riprova al prossimo aggiornamento.

### Stato — `TimetableStatus` (salvato nello snapshot)

`.ok`, `.noNotice`, `.classNotFound(code, labels)`, `.ambiguous(labels)`, `.unreadable`; più `timetableLabels`, le
classi del PDF usato.

- `.ok` → orario nuovo. `.classNotFound` / `.ambiguous` → nessun orario (meglio di quello di un'altra classe).
  `.noNotice` / `.unreadable` → resta l'orario salvato, se è della classe.
- L'orario salvato si **scarta** se `className` non corrisponde più alla classe del registro (`Timetable.belongs`):
  cambio d'anno.

### Scelta a mano — `TimetableClassChoice`

- Preferenze `timetableClassOverride` (etichetta) e `timetableClassOverrideClass` (classDesc con cui è stata scelta).
- Vale solo per quel classDesc: se cambia, la scelta si cancella. Se l'etichetta non c'è nel PDF nuovo, si torna
  all'abbinamento automatico. All'uscita dall'account si cancella.

### Interfaccia

- **Testi (Mac e iOS)** nella scheda Orario: "Nessuna circolare con l'orario in bacheca", "Classe 1A non trovata
  nell'orario in bacheca", "Più classi possibili nell'orario: 5AI, 5AT", "Orario in bacheca non leggibile";
  "Nessuna lezione in orario" se l'orario c'è ma quel giorno è vuoto.
- **iOS / iPadOS**: pulsante "Scegli la classe" nella scheda Orario di Oggi (foglio con l'elenco) per
  non trovata/ambigua; in Impostazioni › Account, sezione "Orario" con classe, motivo e "Scegli la classe" (anche per
  tornare ad "Automatica" dopo una scelta a mano).

## Test (Swift Testing, dati inventati)

`TimetableClassTests.swift`: parse di "1^A", "1 A", "4C INFORMATICA"; "1A" contro ["1A","1AG"] → 1A; ["1AG"] →
non trovata; ["5AI","5AT"] con "5A" → ambigua; "4C INFORMATICA" con ["4CI"] → 4CI; righe giuste da una griglia
sintetica; ricerca su più PDF; candidati (ricevimento e segreteria esclusi, tutti gli allegati "classi"); scelta
cancellata al cambio classe; orario salvato scartato per un'altra classe; stato salvato nello snapshot.
