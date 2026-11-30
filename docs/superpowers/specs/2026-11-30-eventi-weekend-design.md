# Eventi del weekend sul primo giorno utile (iOS e iPadOS)

## Perché

A volte i prof segnano annotazioni, compiti o verifiche di sabato o di domenica. Su iPhone e iPad l'Agenda ha
pagine solo dal lunedì al venerdì e Oggi/Domani mostra solo i giorni di scuola: quegli eventi oggi non si vedono da
nessuna parte.

## Cosa cambia

- Su iOS e iPadOS un evento dell'agenda ClasseViva che cade in un giorno non mostrato compare sul primo giorno
  mostrato dopo (di solito il lunedì).
- Accanto all'evento spostato c'è un'etichetta piccola e grigia a destra: "da sabato" / "da domenica" (il nome del
  giorno originale).
- "Giorno mostrato" dipende dalla schermata:
  - **Agenda (pager iOS)**: lun–ven (`pageWeekdays`). Un evento del sabato va al lunedì.
  - **Oggi/Domani**: i giorni di scuola (`schoolWeekdays`). In una classe con lezione il sabato, gli eventi del
    sabato restano sul sabato; quelli della domenica vanno al lunedì.
- Il numero delle verifiche sulla scheda Oggi/Domani in basso è stato tolto su iOS (su Mac resta nella barra laterale).

```
Lunedì 1
 📌 Annotazione · Rossi           da sabato
    Portare il libro di laboratorio
 📝 Verifica · Matematica
```

## Cosa non cambia

- **Mac**: niente, comportamento e aspetto identici (tutto dentro `#if os(iOS)`).
- **Calendario (EventKit)**: le date restano quelle vere, perché il Calendario mostra già i weekend.
- **Compiti di Classroom**: restano nel giorno di consegna. Spostare una scadenza di domenica al lunedì farebbe
  credere di avere un giorno in più. *(Scelta da confermare.)*
- La data dell'evento salvata (`AgendaEvent.begin`) non si tocca: lo spostamento è solo nella visualizzazione.

## Approcci considerati

- **A. Spostare solo nelle schermate dell'app su iOS** — scelto. Risolve il problema dove c'è, non tocca Mac né
  Calendario.
- B. Spostare anche nel Calendario — scartato: il Calendario mostra i weekend, si falserebbero le date e cambierebbe
  il Mac.
- C. Aggiungere le pagine del weekend all'Agenda iOS — scartato: è il contrario di quello che si vuole.

## Come (indicazioni per chi lo costruisce)

- Logica pura e testata in `ClasseVivaKit/Insights` (Swift Testing): dato un giorno e i giorni mostrati, il giorno in
  cui va visualizzato (il giorno stesso se è mostrato, altrimenti il primo mostrato dopo, entro 7 giorni). Può
  riusare `SchoolDays.schoolDay(after:)`.
- In `AppState`, su iOS, gli eventi di un giorno vanno raccolti anche dai giorni non mostrati che lo precedono
  (es. per il lunedì: sabato e domenica), con l'insieme di giorni della schermata che chiede.
- L'etichetta compare solo quando il giorno originale dell'evento è diverso da quello della pagina.
- Testi in italiano, minuscolo: "da sabato", "da domenica".
