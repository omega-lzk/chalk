# Regole di calcolo

Come i dati grezzi diventano quello che si vede. Le regole stanno quasi tutte in `ClasseVivaKit` come funzioni pure, con
i test accanto; il nome del file è indicato a ogni sezione. I numeri e le soglie sono quelli del codice.

## 1. Giorni di scuola e pagina iniziale

`Insights/SchoolDays.swift`, `Insights/PullMenuTracker.swift`.

- Un **giorno di scuola** è un giorno della settimana presente nell'orario. Senza orario valgono lunedì–venerdì
  (`defaultWeekdays`, con domenica = 1).
- Su iPhone e iPad la prima pagina è **Oggi** nei giorni di scuola, anche dopo l'ultima ora; negli altri è il **prossimo
  giorno di scuola** (domani, ma il venerdì il lunedì). Al ritorno in primo piano il giorno si ricalcola dopo più di 10
  minuti o se è cambiata la data; un salto veloce in un'altra app non annulla la scelta fatta con il menu.
- **Menu a tendina**: si arma quando la pagina è tirata oltre la cima di almeno **72 punti** (`armThreshold`). Rilasciando
  con il dito entro 60 punti dal punto di partenza si cambia giorno (`switchDay`); a sinistra o a destra di almeno
  **60 punti** si ricarica. Con il trackpad dell'iPad non si attiva (serve un tocco). Si può aprire anche trascinando
  dalla striscia alta 56 punti in cima alla pagina.

## 2. Agenda: categoria, materia, lezioni

### Categoria di un evento (`AgendaEvent.category`)

`AGHW` è sempre un compito. Per gli altri (quasi tutti `AGNT`) si guarda il testo, in minuscolo e con uno spazio ai
lati, nell'ordine: **verifica** se contiene `verific`, `compito in classe`, `interrogazion`, ` test `, `test pratico`,
`prova scritta`, `prova orale`, `prova pratica`, `simulazione`, `compito scritto`; **compito** se contiene ` es `,
` es.`, ` es:`, `esercizi`, `esercizio`, ` pag`, ` p. `, `leggere`, `rispondere`, `svolgere`, `studiare`, `ripassare`,
`compito di`, `compiti`, `quaderno`, `consegna`, `completare`, `scrivere`, `riassunto`, `ricerca`; altrimenti
**annotazione**. È un'euristica: l'agenda non distingue.

I compiti di `homeworks` diventano eventi `AGHW` di tutto il giorno, nel giorno di scadenza (`HomeworkItem.agendaEvent`).

### Materia di un'annotazione (`SubjectResolver`)

Nell'agenda la materia manca quasi sempre. In ordine:

1. se l'evento ha `subjectDesc`, si usa quello (nome leggibile);
2. senza docente, nessuna materia;
3. si cercano nell'orario le lezioni del docente. Il confronto (`matches`) toglie dal nome nell'orario le parole che
   finiscono con un punto ("COGNOME N." diventa "COGNOME") e accetta un autore uguale o che inizia con quel nome seguito
   da uno spazio (quindi "DOCA" non vale per "DOCAB ALFA");
4. un'annotazione **con orario** prende la lezione in corso in quel momento (giorno della settimana e minuti);
5. altrimenti le materie del docente pesano per le ore dell'orario; se l'orario non ne ha, per le ore firmate nelle
   lezioni (si ignorano "SOSTEGNO", "SUPPLENZA", "EDUCAZIONE CIVICA");
6. con una sola candidata vince; con più, vince quella le cui **parole chiave** sono nel testo (per esempio "equazion" per
   Matematica, "c++" per Informatica). Una parola chiave vale solo se inizia all'inizio di una parola del testo (la fine
   può continuare: sono radici), quindi "tema" non scatta in "sistema". Tra le candidate con una parola chiave vince
   quella con la parola chiave più lunga ("complementi di matematica" dà Complementi di matematica, non Matematica); a
   parità la più ore, poi il nome in ordine alfabetico. Senza parole chiave: la più ore, a parità la prima in ordine
   alfabetico.

### Nomi e colori delle materie (`SubjectNames`, `SubjectPalette`)

- Le sigle dell'orario ("L.SIS.RETI", "Sc.Mot.") e i nomi di ClasseViva ("LINGUA E LETTERATURA ITALIANA") diventano un
  nome uniforme ("Lab. sistemi e reti", "Scienze motorie", "Italiano"). Il nome lungo di TPSIT è riconosciuto in tre
  forme. **Religione** si riconosce da sigla o nome (`isReligion`: REL, IRC, RC, REL/ALT, "Religione cattolica"…).
- Il **laboratorio** ha il colore e il raggruppamento della teoria (`SubjectNames.base`).
- Il colore è uno di 10 della tavolozza, scelto con un hash **djb2** del nome (`hashValue` di Swift è casuale a ogni
  avvio): stesso nome, stesso colore nell'app e nel widget. Ogni colore ha una variante scura (quella principale) e una
  chiara.

### Ore del giorno (`DayLessons.build`)

1. Le firme della stessa ora e materia (docente più compresenza) diventano una riga con più docenti e più argomenti.
2. Ore consecutive della stessa materia, con gli stessi docenti, lo stesso tipo e argomenti compatibili (uguali o uno
   vuoto), diventano un blocco ("1ª–2ª"). Argomenti diversi restano separati.
3. Le **ore previste dall'orario che non hanno firme** si aggiungono in grigio (`isPlanned`): solo per oggi e i giorni
   futuri, e per i giorni passati che hanno almeno una firma (un docente non ha ancora firmato). Un giorno passato senza
   firme resta vuoto (gita, sciopero). Un blocco di tre ore con la centrale firmata dà due righe grigie, non una.
4. L'orario di inizio e fine di ogni ora viene dall'orario della classe (quello dello stesso giorno, altrimenti di un
   giorno qualsiasi). Le ore di sostegno si nascondono, a meno che le attivi.

## 3. Voti

`API/Models.swift`, `Insights/DayLessons.swift` (`GradeRounding`), `BestSubject.swift`, `TargetGrade.swift`.

- Un voto **fa media** se ha un valore numerico, non è annullato, non è escluso dal docente (`noAverage`) e non è blu
  (`countsTowardAverage`). **Religione** è sempre esclusa (`AppState.grades`): si valuta con un giudizio.
- **Media di una materia**: ponderata. I pesi arrivano in percentuale (100 = pieno); se qualche voto ha un peso maggiore
  di 1 la scala è 100, altrimenti 1; un peso mancante o 0 vale come pieno.
- **Media generale**: come ClasseViva, la media **delle medie** delle materie (ogni materia pesa uguale, qualunque sia il
  numero dei voti). Il vecchio calcolo (media di tutti i voti) dava 6,59 dove ClasseViva mostrava 6,18; questa è la regola di ClasseViva, ma la corrispondenza esatta va ancora confrontata con un account vero.
- **Cifre mostrate** (iPhone e iPad): la media di una materia ha **un decimale, troncato** e non arrotondato
  (`GradeRounding.truncatedToTenth`: 4,75 → 4,7; 5,96 → 5,9), così sotto il 6 non si legge mai 6,0; la media generale ne ha
  due. Vale solo per il testo: calcoli, colori e riempimento dell'anello usano la media vera.
- **Arrotondamento al mezzo voto** (`GradeRounding.halfStep`), ormai solo nell'anello su **Mac**: prima al decimo, poi al
  mezzo voto **superiore** (5,45 → 5,5; 5,55 → 6; 5,2 → 5,5). La media vera sotto il 6 resta del colore del 5 anche se il
  numero mostrato è 6.
- **Colori**: rosso sotto il 5, giallo per i voti che iniziano per 5, verde dal 6 in su.
- **Migliore materia** (iPhone e iPad): conta solo chi ha almeno **3 voti** che fanno media; se nessuno li ha (inizio
  periodo) si guardano tutte; a parità vince la prima.
- **Voto per il 6** (iPhone e iPad): con la media della materia sotto il 6 si cerca il minimo numero `n` di voti uguali,
  a peso pieno, tale che la media arrivi a 6; il voto richiesto è arrotondato per eccesso al mezzo voto e non supera 10
  (fino a 1000 voti). Testi: "Per il 6 serve almeno 7½", "Per il 6 servono due voti da 8½", "Per il 6 servono 25 voti da
  10".
- **Grafico generale**: a ogni voto che fa media, la media generale fino a quel giorno; su iPhone e iPad è una linea senza
  punti, sopra le linee delle materie.

## 4. Assenze e ore

### Il numero mostrato: ore ufficiali

`LibrettoWeb/SinteticaPage.swift`, `OfficialAbsenceSummary.swift`, `Insights/AnnualHours.swift`.

L'app mostra il **totale letto dalla scheda Sintetica** del registro web: mai una stima. Se la pagina non risponde
resta l'ultimo valore, con la data ("aggiornato il …" se non è di oggi). Con un account genitore non si legge.

- **Monte ore fisso** (`AnnualHours`, regolamento della scuola): 1056 ore e massimo **264** di assenza (25%) per chi
  frequenta religione; 1024 e **256** per chi esce da scuola durante l'ora (la domanda si fa una sola volta, nell'onboarding).
  Chi fa l'attività alternativa resta a 264. Niente calcolo dall'orario e niente valore per scuola.
- **Percentuale** = ore ÷ monte ore dell'utente (non quello impostato nel registro), **troncata** al primo decimale. L'anello
  è pieno al 25%, il limite oltre il quale l'anno non è valido (salvo deroghe, che l'app non applica).
- **Colore**: verde sotto il 15%, arancione sotto il 25%, rosso dal 25% in su (`Palette.absenceTint`).

### Stati della giustificazione (`AppState.justificationState`)

Giustificata se l'evento lo è. Altrimenti, se una giustificazione inviata dal libretto lo **copre** (stesso tipo e
giorno dentro il suo intervallo): rifiutata o in attesa. Altrimenti in attesa se `webJustifStatus == 1`, da giustificare
se `isJustified == false`. Si può giustificare dall'app (`canJustify`) se la scuola permette quel tipo
(`LibrettoConfig.allows`) e l'evento è da giustificare o rifiutato. Una giustificazione inviata risulta "approvata" quando
l'evento corrispondente risulta giustificato.

### Statistiche per mese (`AbsenceMonths`, iPhone e iPad)

In Assenze, il pulsante in alto a destra apre un riquadro per mese dell'anno scolastico (settembre–agosto), con un punto
per giorno di scuola. Un giorno passato conta se ha lezioni firmate o eventi del registro; un giorno futuro (o oggi senza
dati) se è feriale, perché le vacanze non si conoscono. Colore del giorno, in ordine di priorità: assenza (rosso), uscita
(azzurro), ritardo o ritardo breve (arancione), altrimenti presenza (verde); i giorni futuri sono grigi. Toccando il mese
si vede l'elenco dei suoi eventi. I mesi senza giorni non compaiono.

### Ricostruzione delle ore: rimossa

Prima del numero ufficiale l'app ricostruiva le ore dall'orario e dai campi `evtHPos` ed `evtValue` (`AbsenceStats`, con
`LegacyAbsenceCount` come minimo di prudenza). Il significato di quei campi per entrate e uscite non si è potuto
confermare con il registro, quindi la ricostruzione è stata sostituita dal totale ufficiale e poi **tolta dal codice**.
Chi ne avesse bisogno la trova nella storia, fino al commit `4e700a6` (`Insights/AbsenceStats.swift` e
`LegacyAbsenceCount.swift`, con i test in `AbsenceHoursTests`); la spiegazione delle regole è in
`docs/superpowers/specs/2026-11-28-monte-ore-e-assenze-design.md`. Senza il numero ufficiale (account genitore, pagina
che non risponde) l'app dice "non disponibile": non fa stime.

## 5. Orario dal PDF

`Timetable/` (`TimetableSource`, `TimetableParser`, `ClassCode`, `TimetableStatus`).

### Quale PDF

La scuola pubblica l'orario in bacheca come PDF. Si prendono le circolari con "orari" nel titolo ma non "ricevimento" né
"segreteria", dalla più recente, **al massimo 3**; per ognuna prima gli allegati con "classi" nel nome, poi gli altri che
possono essere PDF (nome che finisce in `.pdf` o senza estensione). Si scarica solo se non è già in cache e si controlla
che inizi con `%PDF`. La ricerca si ferma al primo PDF che contiene la classe (`TimetableSearch`).

### Leggere la griglia

I PDF sono esportati da Index Education (EDT): una griglia con le classi sulle righe e giorni × ore sulle colonne. Con
PDFKit si leggono le **righe di testo con la loro posizione** (le posizioni dei singoli caratteri non sono affidabili in
questi file) e si riuniscono i frammenti attaccati. Poi (`Grid`):

- si cerca la riga con più etichette orarie come "8h10" (almeno 6); un'etichetta attaccata alla successiva è la **fine**
  dell'ora precedente; un nuovo giorno comincia quando l'orario torna indietro; almeno 5 colonne, altrimenti la pagina
  non ha una griglia;
- le etichette delle classi sono a sinistra della griglia, sotto l'intestazione, e iniziano con un numero;
- la riga di una classe va a metà strada dalle etichette vicine; le righe di una cella hanno lo stesso centro orizzontale
  (tolleranza 6 punti): la prima è la sigla, le successive i docenti (separati da virgole), l'ultima è l'aula se ha forma
  di aula ("2_33", "LIG", "Pal2");
- una cella di un'ora ha il testo al centro della colonna, una di due ore sul bordo tra le due (celle unite).

### Quale riga è la classe (`ClassCode`)

Il registro scrive la classe in modi diversi ("3B INFORMATICA", "1^A", "1 A"); il PDF ha etichette come "1A", "1AG",
"3BI". Si confrontano solo lettere e cifre maiuscole e **non si sceglie mai a caso**:

1. etichetta uguale al codice → presa ("1A" prende "1A", non "1AG");
2. altrimenti le etichette "codice più sole lettere" ("1AG", "3BI"): una sola con le lettere in più **confermate** dalle
   parole dopo il codice nel registro ("I" o "INF" per "INFORMATICA") → presa; due o più → ambigua; una sola non confermata
   → non trovata, perché mostrare in silenzio l'orario di un'altra classe è l'errore peggiore;
3. nessuna → non trovata.

Se la classe non si trova o è ambigua, lo stato (`TimetableStatus`) lo dice e lo studente sceglie la riga
("Scegli la classe"); la scelta vale solo finché non cambia la classe nel registro (`TimetableClassChoice`). Al cambio
d'anno un orario di un'altra classe si scarta. Se il PDF non si legge o non c'è nessuna circolare, resta l'orario salvato.

## 6. Widget Oggi/Domani

`Insights/WidgetFeed.swift`, `Persistence/SharedContainer.swift`.

- L'app prepara i dati (`WidgetFeed.build`) a ogni aggiornamento e li scrive in `widget.json` nell'App Group: **oggi** (se è
  giorno di scuola) e i **prossimi 6 giorni di scuola**, con le ore come in Agenda (firme più orario) e le **verifiche**
  dall'agenda. L'estensione li legge e non fa rete.
- `focus(at:)`: fino alla fine dell'ultima ora (14:00 se l'orario non la dice) mostra Oggi dall'ora in corso; dopo, o nei
  giorni senza scuola, il prossimo giorno di scuola dalla 1ª ora ("Domani", altrimenti il nome del giorno).
- `timelineDates`: il widget cambia a inizio e fine di ogni ora di oggi e domani e a ogni mezzanotte; c'è sempre almeno
  una data futura. Dati più vecchi di 2 giorni mostrano un'icona discreta (`isStale`).
- Il nome dell'App Group si trova a runtime (`SharedContainer.resolve`): prima `ALTAppGroups` nell'Info.plist (lo scrivono
  SideStore e AltStore), poi i gruppi del profilo di provisioning incluso, infine `group.me.massimojanconte.chalk`.

## 7. Notifiche (iPhone e iPad)

`Notifications/`, `Features/Notifications/NotificationService.swift`.

- Locali, senza server: si decidono dopo ogni aggiornamento riuscito (anche in background) confrontando lo snapshot con il
  **registro di ciò che è già stato visto** (`NotificationLedger`: voti per `evtId`, note per `categoria-evtId`, circolari
  per `pubId`).
- Il **primo aggiornamento segna tutto come visto** senza avvisi. Un tipo spento si segna come visto senza avviso, così
  riaccendendolo non arriva una valanga.
- Più di **3** novità dello stesso tipo arrivano in un solo riassunto ("4 nuovi voti"). Niente avvisi per voti annullati né
  per Religione. Le note dicono solo tipo e docente (aprirle le segnerebbe come lette); si avvisa solo per note e
  circolari non lette. Con "Nascondi voto e tipo di nota" (`NotificationPrefs.hideDetails`, spento di default) i voti
  dicono solo la materia e le note solo "Nuova nota", perché si leggono anche a schermo bloccato.
- **Verifiche**: una notifica per giorno alle **18 del giorno prima**, per le verifiche di oggi e dei prossimi 7 giorni,
  scartando quelle già passate. È programmata con un orario fisso (`UNCalendarNotificationTrigger`), quindi arriva anche
  se iOS non risveglia l'app. Il titolo elenca le materie ("Domani: verifiche di Matematica, Inglese").
- Con l'app in primo piano le novità non mostrano il banner (si vedono già), il promemoria delle verifiche sì; al tocco
  si apre la sezione giusta (per una verifica, il giorno della verifica).

## 8. Sincronizzazione con i calendari

`Sync/SyncPlanner.swift`, `CalendarSyncService.swift`, `GoogleCalendarSync.swift`, `GoogleCalendarMapping.swift`.

### Cosa si scrive (`SyncPlanner.specs`)

- **Agenda** (calendario "Chalk – Agenda"): ogni evento dell'agenda. Titolo "`<icona> <materia o docente>: <prima riga>`"
  con 📝 verifica, 📚 compito, 📌 annotazione (prima riga tagliata a 90 caratteri). Note: il testo, l'autore, "Da
  ClasseViva". È "tutto il giorno" se lo dice l'evento o se la fine non è dopo l'inizio; l'avviso c'è solo per gli eventi
  con orario ("minuti prima", scelto dall'utente).
- **Compiti** ("Chalk – Compiti"): le consegne di Classroom, nel giorno di scadenza, tutto il giorno. Titolo con 📚 o ✅
  (consegnato); l'avviso "il giorno prima alle N" (18 per impostazione) solo se non consegnato. I compiti segnati come fatti
  solo nell'app (`doneTasks`) risultano consegnati.
- Finestra: da 30 giorni fa (non prima del 1° settembre) al 31 agosto, estremo compreso.

### Cosa fare (`SyncPlanner.plan`)

Gli eventi nostri si riconoscono dall'**URL** `classeviva://evt/<chiave>?h=<impronta>` su Apple e dalle proprietà private
`cvKey`/`cvHash`/`cvTarget` su Google: così la sincronizzazione non ha un database e ritrova i suoi eventi dopo una
reinstallazione o su un altro dispositivo. L'impronta è lo SHA-256 (8 byte) di calendario, titolo, note, inizio, fine,
"tutto il giorno" e avviso. Il piano è:

- chiave nuova → **crea**; stessa chiave con impronta diversa → **aggiorna**; chiave scomparsa → **elimina**;
- stessa chiave in due eventi (per esempio due Mac) → si tiene uno e si elimina l'altro;
- stessa chiave ma calendario diverso → si elimina e si ricrea.

Gli eventi senza i nostri segni non si toccano mai. Un calendario doppio con lo stesso nome (creato per errore) si elimina
solo se vuoto.

## 9. Diagnostica

- `Redactor` applica nell'ordine: email → `•@•`; UUID → `#`; `students/<codice>/` → `students/•/`; `notes/<4 maiuscole>/` → `notes/•/` (il tipo di nota); dopo `Bearer` e dopo
  token, pass, pwd, Authorization → `•`; codici utente e numeri di 6 o più cifre → `•`; esadecimali lunghi e sequenze di 4
  o più cifre → `#`; poi si taglia a 120 caratteri.
- Il registro circolare tiene al massimo 300 righe e 7 giorni (`DiagnosticLog`). Il testo di "Segnala un problema" ha
  versione, build, commit, modello, sistema, lingua, tema, se c'è accesso, il tipo di libretto, il permesso del Calendario,
  l'ultimo aggiornamento e le ultime 100 righe; le righe si ripuliscono di nuovo.

## 10. Religione

`ReligionQuestion`: la domanda "Esci da scuola durante l'ora di religione?" si fa una sola volta nell'onboarding. Si
ricorda con una chiave propria (`religionAsked`), perché `ircChoice` non basta: l'app può scriverla da sola al primo
avvio. Chi aveva già salvato la scelta in una versione precedente non viene più interrogato. Senza risposta vale "no".
