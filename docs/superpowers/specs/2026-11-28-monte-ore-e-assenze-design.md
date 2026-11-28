# Monte ore dall'orario e revisione delle ore di assenza: design

Data: 28 novembre 2026 · Logica in `ClasseVivaKit` (tutte le piattaforme) · Interfaccia nuova solo su iPhone e iPad

## Perché

Dalle ore di assenza e dal limite dipende l'ammissione allo scrutinio: oltre il 25% del monte ore l'anno non è valido,
salvo deroghe. Fino a oggi l'app usava sempre 1056/1024 ore fisse (`IRCChoice.annualHours`), mai il calcolo dall'orario.
In più, in alcuni casi il conteggio delle ore di assenza dava **meno** ore di quelle vere.

**Regola di prudenza (approvata dall'utente): quando l'app non è sicura conta PIÙ ore di assenza, mai meno.**
Sottostimare è l'errore pericoloso: uno studente potrebbe credersi al sicuro e non esserlo.

## Monte ore (`AnnualHours`)

Fonte: piano dell'offerta formativa della scuola, "L'orario settimanale è di 32 ore (33 ore per le classi seconde) in 5 giorni".

- **Ore settimanali** = coppie (giorno, ora) distinte dell'orario (`Timetable.weeklyHours`). Prima si sommavano le
  celle, quindi due celle nella stessa ora (classe divisa, compresenza scritta due volte) contavano due volte.
  Le ore sono posizioni (1ª, 2ª…), non minuti (ore da 50 minuti).
- **Monte ore** = ore settimanali × 33 (32 → 1056, massimo 264; 33 → 1089, massimo 272).
- **Chi esce da scuola durante religione**: monte ore − ore di religione settimanali × 32
  (32 ore con 1 di religione → 1024, massimo 256, come il regolamento d'istituto). Se l'orario non mostra religione
  si toglie comunque 1 ora a settimana: togliere meno alzerebbe il limite.
- **Ore di religione settimanali** = coppie (giorno, ora) con una lezione di religione. Religione si riconosce con
  `SubjectNames.isReligion(_:)`: "REL", "IRC", "I.R.C.", "RC", "REL/ALT", "Religione", "RELIGIONE CATTOLICA…".
  La stessa funzione sostituisce i confronti con "Religione" in `AbsenceStats`, `GradesView` e `AppState`.
- **Limite** = 25% del monte ore, troncato.

### Quando l'orario non vale (provenienza `.timetable` / `.fallback` / `.manual`)

L'orario non si usa per il monte ore se:

- manca;
- è di un'altra classe (prima parola di `Timetable.className` diversa da quella di `classDesc`, "3B INFORMATICA" → "3B");
- ha ore settimanali fuori da 20…40 (lettura sbagliata del PDF);
- è dichiarato provvisorio nel titolo ("provvisori…") e ha meno di 30 ore (orario ridotto delle prime settimane).

In questi casi si usa l'**ultimo valore valido della stessa classe** (salvato in `UserDefaults`, chiave
`lastWeeklyHours`; provenienza `.timetable`), altrimenti il **ripiego del PTOF**: 32 ore, 33 se la classe è una seconda
(`classDesc` inizia per "2"), con 1 ora di religione (provenienza `.fallback`: nell'interfaccia "~").

Con un orario di un'altra classe anche il conteggio delle assenze lo ignora (non dice quali ore ha perso lo studente).

**Personalizzato** (solo iOS, Impostazioni › Account, sotto Religione): "Monte ore: Automatico (1056 h) / Personalizzato"
con un campo numerico. Il valore scritto (100…2000) è il monte ore dello studente e si usa così com'è, anche per chi
esce durante religione. Il valore indovinato è mostrato come "Automatico (~1056 h)".

### Numeri della demo (3B, invariati)

32 ore, 1 di religione → 1056/264; chi esce durante religione 1024/256.

## Ore di assenza (`AbsenceStats`)

"Ore del giorno":

- **firmate**: posizioni distinte delle lezioni firmate (senza religione per chi esce; un'ora firmata sia da religione
  sia da un'altra materia resta un'ora di lezione);
- **previste**: dall'orario di quel giorno della settimana (senza le ore di sola religione per chi esce); **senza
  orario**, le ore 1…N dove N è il massimo di ore firmate in quel giorno della settimana durante l'anno.

Le ore contate per eccesso o non confermate dal registro sono **stimate** (`estimatedAbsences`, `isEstimated`).
Su iPhone e iPad il totale in Assenze e la riga del singolo evento mostrano "~" (es. "~42 ore", "~6 ore").

| Caso | Prima | Ora | Stimato |
|---|---|---|---|
| Assenza (ABA0), lunedì da 6 ore, firmate solo 1ª–3ª | 3 | max(3, 6) = **6** | sì |
| Assenza, giorno senza firme e senza orario | 0 in silenzio | **7** (ripiego) | sì |
| Assenza, giorno senza firme, orario che non ha quel giorno (11 ore in 2 giorni) | 0 | media per eccesso = **6** | sì |
| Assenza, senza orario, venerdì con 2 ore firmate, un altro venerdì da 6 | 2 | **6** | sì |
| Entrata alla 3ª con `evtValue` 2 (orario: 2 ore prima) | 2 | 2 | no |
| Entrata alla 3ª con `evtValue` 1 (orario: 2 ore prima) | 1 | max(1, 2) = **2** | sì |
| Entrata alla 3ª senza `evtValue` | 2 (1ª e 2ª) | **3** (anche la 3ª) | sì |
| Entrata o uscita senza `evtHPos` né `evtValue`, giorno da 6 ore | 0 | 6 − 1 = **5** | sì |
| Entrata o uscita senza `evtHPos`, con `evtValue` 2 | 2 | 2 | no |
| Uscita alla 4ª con `evtValue` 2, giorno da 6 ore | 2 | max(2, 3) = **3** | sì |
| Uscita alla 5ª senza `evtValue`, giorno da 6 ore | 2 | 2 | sì |
| Chi esce durante religione: esce alla 4ª (religione), `evtValue` 2 (religione già esclusa dal registro) | 2 − 1 = 1 | max(1, 2) = **2** | sì |
| Ritardo breve (ABR1) | 0 | 0 | no |

Regole in dettaglio:

1. **Assenza (ABA0)**: il massimo fra ore firmate e ore previste. Se il giorno non è noto (né firme né ore previste):
   le ore medie giornaliere dell'orario per eccesso (ore settimanali / giorni di scuola), o 7 senza orario. Confermata
   (non stimata) solo se le firme coprono almeno le ore previste.
2. **Entrata (ABR0) e uscita (ABU0) con `evtHPos` e `evtValue`**: il massimo fra `evtValue` e le ore calcolate sul giorno
   con la lettura normale di `evtHPos` (entrata: ore prima di `evtHPos`; uscita: da `evtHPos` in poi). Se il giorno non
   è noto, `evtValue`. Stimata se il risultato è diverso da `evtValue`.
3. **Senza `evtValue`**: non si sa se l'ora `evtHPos` è persa; si sceglie l'interpretazione che conta più ore
   (entrata: fino a `evtHPos` compresa; uscita: da `evtHPos` compresa). Sempre stimata.
4. **Senza `evtHPos`**: con `evtValue` si usa quello; senza, tutte le ore del giorno meno una (stimata).
5. **Religione per chi esce**: le ore di religione non si contano, ma solo quando sono davvero religione:
   - un'ora di religione firmata anche da un'altra materia (supplenza, scambio) resta un'ora persa;
   - da `evtValue` si tolgono le ore di religione firmate in quell'intervallo solo se le ore previste del giorno sono
     note, e il risultato non scende mai sotto le ore non di religione calcolate sul giorno. Prima si toglieva sempre:
     se il registro aveva già escluso religione da `evtValue`, l'ora veniva tolta due volte.
6. **Ritardo breve (ABR1)**: 0 ore. **Da verificare sul regolamento**: se un ritardo breve vale una frazione d'ora o si
   somma (es. 3 ritardi brevi = 1 ora), il conteggio va cambiato.
7. **Altri codici** (`.other`): 0 ore. Se ClasseViva usa codici di assenza diversi da ABA0/ABR0/ABR1/ABU0 vanno aggiunti.

`heldHours` (ore svolte) non cambia: posizioni firmate distinte, senza religione per chi esce.

## Interfaccia

- **iPhone e iPad**: "~" davanti al totale delle ore in Assenze e alle ore delle singole righe stimate; "/ ~1056 h"
  sotto la percentuale se il monte ore è indovinato; riga "Monte ore" nelle Impostazioni.
- **Mac**: nessuna interfaccia nuova; usa il monte ore calcolato e il conteggio rivisto.

## Prove

Swift Testing in `ClasseVivaKit/Tests/ClasseVivaKitTests/AbsenceHoursTests.swift`, dati inventati, valori calcolati a mano
(un test per ogni riga della tabella e per ogni ramo del monte ore). Aggiornato `absenceHours` in `ClasseVivaKitTests.swift`:
l'entrata alla 2ª senza `evtValue` passa da 1 a 2 ore (stimata).

## Da verificare con un account vero

1. **Totale ufficiale**: confrontare le ore di assenza dell'app con il totale del sito ClasseViva (se mostrato) o con
   quello del coordinatore. Se l'app conta di meno, è un errore grave da correggere subito; se conta di più, capire
   quale regola di prudenza scatta (righe con "~").
2. **Significato di `evtHPos`** per entrate e uscite: ora di ingresso/uscita o prima/ultima ora persa? Con
   "Entrata alla 2ª", `evtValue` vale 1? Con "Uscita alla 5ª" in un giorno da 6 ore, `evtValue` vale 2?
3. **Quanto spesso manca `evtValue`** nelle risposte vere (nel fixture di prova è `null`): se manca sempre, le entrate
   contano un'ora in più e saranno tutte stimate.
4. **Religione per chi esce**: il registro segna un'uscita (ABU0) quando lo studente esce per religione? `evtValue`
   comprende l'ora di religione?
5. **Ritardo breve (ABR1)**: vale 0 ore secondo il regolamento?
6. **Monte ore**: 32 ore × 33 = 1056 per una classe vera; verificare che l'orario letto dal PDF dia 32 ore (non 31 o 33 per
   celle doppie o mancanti) e 33 per una seconda.
7. **Orario provvisorio**: com'è scritto il titolo del PDF provvisorio di settembre (contiene "provvisorio"?).
8. **Firme in ritardo**: i giorni di assenza recenti con firme incomplete appaiono come "~" finché i docenti non firmano.
