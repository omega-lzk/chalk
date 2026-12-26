# Riepilogo del progetto: Chalk per iPhone, iPad e Mac

Repository `omega-lzk/chalk` (pubblico, licenza MIT). L'app si chiama **Chalk**; i nomi interni del progetto e dei moduli (ClasseViva, ClasseVivaKit) sono rimasti quelli di prima. Bundle ID `me.massimojanconte.chalk` su tutte le piattaforme (fino alla release b94 su iOS e Mac era `me.eurus.newreg`).

- **Prima fase:** ramo `main-1zi8sm`, unito a `main` con la PR #1 (37 commit, 56 file).
- **Seconda fase (27 novembre 2026):** Oggi/Domani con il menu a tendina, Giustifica in Agenda e altro (PR #2).
- **Fine novembre 2026:** routing dei modelli (PR #3), napkin e ponytail (#4), ore di assenza ufficiali, notifiche, widget e segnalazioni (#5), Google Calendar (#6), compiti assegnati e grafico della media (#7).
- **Verso il primo release (inizio dicembre 2026):** licenza MIT e pulizia dei dati personali (#8), nome Chalk ed eventi del weekend (#9), elenchi delle assenze per tipo e controllo versione dalle release di GitHub (#10), README per gli studenti e documenti aggiornati (#11).
- **Storia pulita:** la cronologia di `main` è stata riscritta: tutti i commit sono a nome di Massimo Jan Conte con l'email noreply di GitHub, senza righe di attribuzione. I rami di lavoro già uniti si cancellano.
- Si lavora su **rami e pull request**: `main` non si tocca direttamente.

---

## 1. Dal Mac all'iPhone

- Un solo progetto SwiftUI per Mac, iPhone e iPad. Bundle ID `me.massimojanconte.chalk`.
- Su iPhone ci sono quattro schede (Oggi, Agenda, Classroom, Voti) più **Altro** (Assenze, Note, Pagelle, Bacheca, Impostazioni). Su iPad c'è la barra laterale, su Mac la finestra a colonne.
- **Installazione:** IPA non firmata, compilata da GitHub Actions. Si installa con **SideStore + LocalDevVPN**, o con Sideloadly. Con un Apple ID gratuito va rinnovata ogni 7 giorni.
- **Problemi risolti lungo la strada:**
  - errore "ADI -45063" di SideStore;
  - pulsanti del Calendario che non rispondevano;
  - app bloccata da una funzione che richiamava se stessa;
  - riquadri vuoti in modalità scura.

## 2. Controlli automatici (CI)

- A ogni push la CI esegue, su un Mac virtuale con macOS 26:
  - i test del pacchetto ClasseVivaKit;
  - la build per Mac e per il simulatore iOS;
  - l'**autotest** su iPhone simulato: percorso completo con i dati di un anno intero, e la build fallisce se l'interfaccia resta bloccata più di 1 secondo.
- Le workflow partono da sole solo su `main`; sugli altri branch si avviano a mano (Actions › Run workflow).
- `[shots]` nel messaggio del commit genera gli screenshot nel branch `ci-screenshots`: iPhone, iPad e Mac, **prima in scuro** e poi in chiaro.
- `[ipa]` nel messaggio del commit compila l'IPA da installare.
- Non avendo un Mac a disposizione, ogni modifica è stata verificata così: CI e poi screenshot guardati uno per uno.

## 3. Funzioni aggiunte o rifatte

### Oggi / Domani
- Su Mac resta **Domani**: il riepilogo del prossimo giorno di scuola.
- **Su iPhone e iPad la sezione è Oggi:**
  - nei giorni di scuola mostra la giornata in corso, anche dopo l'ultima ora;
  - nei giorni senza scuola si apre sul prossimo giorno di scuola;
  - se oggi non c'è scuola e si sceglie Oggi, compare "Oggi niente lezioni".
- **Menu a tendina**, ispirato a quello di Chrome per iOS. Tirando giù la pagina compare la barra ↻ · Domani · ↻:
  - rilasciando **al centro** si passa tra Oggi e il prossimo giorno di scuola; il venerdì il centro dice "Lunedì";
  - spostandosi **a sinistra o a destra** e rilasciando, si ricarica;
  - si apre anche **da metà pagina**, trascinando dalla striscia in alto: la pagina scende e la barra compare nello spazio libero;
  - si può cambiare giorno più volte di fila, con una vibrazione forte a ogni cambio di bottone;
  - con il trackpad dell'iPad non cambia mai giorno per sbaglio.
- **Animazioni:** la pagina scorre di lato al cambio di giorno. La scheda in basso passa da ☀️ "Oggi" a 🌅 "Domani", e resta sempre "Domani" anche il venerdì.
- Il numerino con le verifiche sulla scheda è stato tolto su iPhone e iPad; su Mac resta nella barra laterale.
- **Prossimi giorni:** solo l'icona al posto della scritta "Verifica", così c'è più spazio per materia e argomento.
- Il riquadro delle consegne si chiama **Classroom**, con l'icona.

### Eventi del weekend (iPhone e iPad)

- I prof a volte segnano annotazioni, compiti o verifiche di sabato o di domenica. Quegli eventi compaiono sul **primo giorno mostrato dopo** (di solito il lunedì), con a destra la scritta grigia **"da sabato"** o **"da domenica"**.
- Vale in Agenda (pagine lun–ven) e in Oggi/Domani (giorni dell'orario: se la classe fa lezione il sabato, il sabato resta sabato).
- La data vera dell'evento non cambia. Mac, Calendario e compiti di Classroom restano come prima.
- Una verifica spostata dal weekend non segna come "Verifica" l'ora di lezione del lunedì: compare solo nel riquadro delle verifiche.
- Spec e piano in `docs/superpowers/`.

### Widget Oggi/Domani (iPhone e iPad)
- Piccolo e medio sulla Home, rettangolare sulla schermata di blocco: le prossime ore (ora, inizio, materia nel suo
  colore, ✎ se c'è una verifica) e le verifiche del giorno. Sfondo di sistema, colori delle materie come nell'app.
- Fino alla fine dell'ultima ora mostra **Oggi** dall'ora in corso; dopo, o nei giorni senza scuola, il prossimo giorno
  di scuola ("Domani", il venerdì "Lunedì") dalla 1ª ora. Senza dati: icona e "Apri ClasseViva"; dati vecchi di oltre
  2 giorni: icona discreta accanto al titolo.
- L'app salva i dati nell'App Group a ogni aggiornamento (il nome del gruppo lo trova da sola, anche con SideStore); al
  logout li cancella. Nell'IPA app e widget sono firmati ad-hoc con l'App Group. Spec in `docs/superpowers/specs/`.

### Google Calendar (iPhone e iPad)
- Nella **configurazione iniziale** si sceglie dove salvare gli eventi: *Calendario di sistema* (come prima) oppure *Google Calendar*. Si può cambiare in Impostazioni › Calendario.
- Con Google: Client ID (stessa guida di Classroom, più "attiva Google Calendar API") → "Accedi con Google" → "Sincronizza e inizia". Non chiede il permesso del Calendario di sistema.
- L'app crea su Google due calendari, **"Chalk – Agenda"** e **"Chalk – Compiti"**, con gli stessi eventi e avvisi. Non tocca mai gli altri tuoi calendari né gli eventi che non ha creato lei.
- **Un solo accesso Google** per Classroom e Calendario: serve lo stesso account. Per cambiarlo si scollegano prima le due funzioni in Impostazioni.
- Cambiando posto, i calendari si tolgono dal vecchio solo dopo che il nuovo ha sincronizzato. "Esci e rimuovi i calendari" li toglie anche da Google (cancella il calendario intero, eventi aggiunti a mano compresi, come su Apple). Uscendo, Google si scollega sempre (anche Classroom, anche su Mac).
- Il Mac non cambia. Spec e piano in `docs/superpowers/`.

### Agenda
- Su iPhone un giorno per pagina, con la riga dei 5 giorni in alto.
- In cima alla pagina c'è la **fascia di assenza, ritardo o uscita**:
  - "Assente";
  - "Entrata alla 3ª ora";
  - "Uscita alla 5ª ora", oppure "Uscita alle 11:10" se l'ora si ricava dalla giustificazione;
  - lo stato della giustificazione.
- Poi le **lezioni firmate**:
  - ora e orario, materia, argomento, docenti;
  - firme doppie unite in una riga, ore consecutive unite in un blocco.
- Le **ore non firmate compaiono in grigio**, prese dall'orario: da oggi in poi, e nei giorni passati che hanno almeno una firma.
- Sulle assenze da giustificare (o rifiutate) c'è il pulsante **Giustifica**, che apre la stessa schermata di Assenze. Sulle altre si vede lo stato: in attesa, giustificata o rifiutata.
- Sotto ci sono i **compiti**: verifiche, compiti assegnati (letti da `homeworks`, con scadenza nel giorno indicato), annotazioni e consegne di Classroom.
- Le **ore di sostegno** sono nascoste, a meno che le attivi nelle Impostazioni.

### Classroom
- È la vecchia sezione "Compiti", rinominata.
- Ha un'**icona disegnata apposta**: la lavagna con le persone, a un solo colore, che segue il tema.

### Voti
- **Media generale come ClasseViva:** la media delle medie delle materie, con i pesi dei voti in percentuale e senza i voti segnati come "non fa media". Prima l'app dava 6,59 contro il 6,18 di ClasseViva.
- Nella lista delle materie c'è un **anello** con la media della materia:
  - **numero mostrato:** su iPhone e iPad la media vera con un solo decimale, troncato (4,75 → 4,7), anche nel dettaglio e nel riquadro "Migliore"; la media generale resta a due decimali. Su Mac l'anello è ancora arrotondato al mezzo voto superiore (5,55 → 6);
  - **riempimento:** l'anello si riempie fino al voto, quindi 10 è il cerchio pieno;
  - **colore:** rosso sotto il 5, giallo per i voti che iniziano per 5, verde dal 6 in su; si guarda sempre la media vera.
- **Religione è sempre esclusa.**
- **TPSIT** è una materia sola: il nome lungo del registro ora viene riconosciuto.
- **Grafico della media generale**: su iPhone e iPad è una linea continua senza i punti (sul Mac restano), che segue l'andamento delle medie delle materie.

### Assenze e libretto web
- **Monte ore fisso** (regolamento della scuola, uguale per tutte le classi): **1056, massimo 264** per chi frequenta religione; **1024, massimo 256** per chi esce durante l'ora. Niente calcolo dall'orario, niente 33 ore per le seconde, niente valore personalizzato (`AnnualHours`).
- **Ore di assenza ufficiali**: il numero mostrato è il totale letto dalla scheda Sintetica del registro web (`docs/sintetica-ore-assenza.md`), con percentuale e limite dell'utente; mai una stima, mai 0 se la pagina non risponde (resta l'ultimo valore, con la data). Non si legge con l'account genitore. La ricostruzione delle ore dall'orario (`AbsenceStats`, `LegacyAbsenceCount`, tetto per giorno, stima prudente) è stata rimossa perché non più mostrata: si recupera dal commit `4e700a6`. Dettagli storici in `docs/superpowers/specs/2026-11-28-monte-ore-e-assenze-design.md` (superata sul monte ore).
- **Religione**: la domanda "Esci da scuola durante l'ora di religione?" (Sì/No) si fa una volta sola nell'onboarding, su tutte le piattaforme (Mac compreso, chiave `religionAsked`), e non si può saltare; la scelta si cambia sempre in Impostazioni › Account (Aderente / Non aderente e, per chi non aderisce, "Resto a scuola" o "Esco da scuola"), anche su Mac; senza risposta vale No. Con "Sì" l'ora di religione è esclusa dai conteggi, ma solo quando è davvero religione.
- **Libretto web**, nel menu Assenze (e il pulsante Giustifica in Agenda):
  - giustificazioni anche in anticipo, con il pulsante **Nuova giustificazione**: su iPhone e iPad è una bolla in basso al centro, sopra la barra delle schede; su Mac sta nella barra degli strumenti;
  - su iPhone e iPad i riquadri Assenze, Ritardi e Uscite aprono l'elenco di quel tipo, con la bolla di stato e il tasto Giustifica per quelli mancanti;
  - elenco delle giustificazioni, con la possibilità di ritirarle;
  - accesso con la **CIE** o con l'**account genitore**. La scheda per sceglierli compare solo se con le credenziali da studente il libretto non funziona.
- La giustificazione si invia **senza la seconda conferma**.

### Note (nuova sezione)
- Annotazioni, note disciplinari, richiami e sanzioni.
- Le non lette sono evidenziate e le segni come lette solo quando vuoi tu.

### Pagelle (nuova sezione)
- La pagella si apre nell'app. Gli esiti degli scrutini pubblicati sul sito si aprono nel browser.

### Bacheca
- **Presa visione** con un tocco, senza conferma. **Aderisci** compare solo se la circolare chiede l'adesione, con la conferma: è un impegno (uscita, corso…), non un "letto".
- Filtro "Da confermare". Pallino arancione sulle comunicazioni ancora in sospeso.
- **iOS e iPadOS**: toccando una comunicazione si apre il dettaglio con il testo completo (anche quelle senza allegati);
  aprirla la segna come letta. Nella lista degli allegati si vede solo il numero (📎 2): toccandolo, o dal dettaglio,
  si apre un popup con gli allegati, che si aprono in anteprima. Su Mac la Bacheca resta com'era (allegati sotto il titolo).

### Orario e aggiornamenti
- **Orario:** viene dal PDF della circolare "orari" più recente in bacheca (non gli orari di ricevimento o segreteria); si provano tutti gli allegati "…Classi…", poi gli altri PDF. La classe viene dal registro dello studente ("3B INFORMATICA", "1^A", "1 A" → "3B", "1A"), quindi ogni compagno vede la sua classe.
  - Mai l'orario di un'altra classe in silenzio: "1A" non prende "1AG"; "3B INFORMATICA" prende "3BI" perché la "I" la conferma l'indirizzo.
  - Se la classe non si trova o è ambigua (es. "5AI" e "5AT"), la scheda Orario lo dice; su iPhone e iPad c'è "Scegli la classe" (anche in Impostazioni › Account). La scelta vale finché non cambia la classe nel registro.
  - Al cambio d'anno l'orario della classe vecchia si scarta.
- **Aggiornamenti:**
  - all'apertura;
  - tornando nell'app dopo più di 10 minuti;
  - a mano;
  - in background su iPhone non prima di 2 ore (decide poi iOS);
  - su Mac ogni 30 minuti.

### Notifiche (iPhone e iPad)
- Nuovo voto ("Nuovo voto in Matematica: 7½"), nuova nota (tipo e docente, senza testo), nuova circolare, verifica domani.
- Notifiche locali, senza server: si controllano dopo ogni aggiornamento riuscito, anche in background.
- Al primo aggiornamento tutto risulta già visto; più di 3 novità dello stesso tipo arrivano in un solo riassunto.
- Le verifiche sono programmate alle 18 del giorno prima, quindi arrivano anche se iOS non risveglia l'app.
- Un interruttore per tipo in Impostazioni › Notifiche, più "Nascondi voto e tipo di nota" per lo schermo bloccato. Toccando la notifica si apre la sezione giusta.
- Spec in `docs/superpowers/specs/2026-11-28-notifiche-design.md`.

### Segnala un problema e versione nuova (iPhone e iPad)
- **Segnala un problema** nelle Impostazioni: campo "Cosa è successo?", diagnostica in sola lettura (versione, build,
  commit, modello, iOS, stato, ultime 100 righe del registro), Invia e Copia. Niente nome, scuola, classe, voti, ID.
- I log passano dal `Redactor` (ID, email, token → `•`/`#`) e su iOS finiscono anche in un registro circolare
  (300 righe, 7 giorni).
- **Versione nuova:** l'app legge l'ultima release di GitHub del repository (`omega-lzk/chalk`) al massimo una volta
  al giorno; riga "Versione … disponibile" nelle Impostazioni e pallino sull'ingranaggio. Build = numero del run.
  Come pubblicare: `docs/pubblicazione.md`.

## 4. Tema scuro

- Tutti i colori dell'app hanno una variante scura, che è quella principale: materie, voti, stati e colore principale.
- I colori di sistema sparsi qua e là sono stati sostituiti con quelli della tavolozza dell'app.
- Le anteprime di Xcode e gli screenshot della CI partono in scuro.

## 5. Altro

- **Documentazione tecnica** in `docs/tecnica/`: architettura, API di ClasseViva e dei servizi esterni, classi e metodi, regole di calcolo, analisi del lavoro.
- **Licenza MIT**, repository pubblico e `README.md` scritto per gli studenti (installazione, privacy, limiti noti). Le release si pubblicano nelle Releases di GitHub: `docs/pubblicazione.md`.
- I **plugin superpowers e ponytail** sono dichiarati in `.claude/settings.json` e si attivano in ogni sessione sul progetto.
- La skill **napkin** (`.claude/skills/napkin/`) tiene in `.claude/napkin.md` un promemoria degli errori da non ripetere.
- **`CLAUDE.md`** raccoglie le regole e le decisioni prese, perché l'assistente non ricorda le sessioni precedenti.
- **Accesso con la CIE a tutta l'app: scartato.** Dalla CIE non si ottiene il token dell'API delle app, e la sessione del sito dura circa 90 minuti. Resta aperta l'idea di usare la CIE per collegare l'account la prima volta (dettagli in `CLAUDE.md`).
- Spec e piano di Oggi/Domani sono in `docs/superpowers/`.

## 6. Da provare con l'account vero

Queste funzioni sono state costruite sulla documentazione non ufficiale delle API di ClasseViva, quindi nessuna è ancora verificata su un account reale:

- presa visione e adesione in Bacheca (controlla poi sul sito che risultino confermate);
- apertura e lettura delle note;
- pagelle;
- accesso al libretto con CIE e con l'account genitore;
- ora di uscita presa dalla giustificazione;
- media generale uguale a ClasseViva (6,18);
- controllo versione con una release vera: la prima release deve far comparire "Versione … disponibile" su un'app con build più vecchia;
- Google Classroom;
- Google Calendar: scelta nella configurazione iniziale con login Google, creazione dei due calendari, seconda sincronizzazione senza duplicati, cambio di posto, "Esci e rimuovi i calendari";
- **permessi in Google Cloud Console**: `calendar.app.created` e `calendar.calendarlist.readonly` (nomi da verificare), e se `calendarList` elenca solo i calendari creati dall'app;
- aspetto della scheda di accesso a Google nella configurazione iniziale su iPhone piccolo, in tema scuro;
- pulsante Giustifica in Agenda;
- gesto e animazioni di Oggi/Domani su iPad (barra laterale e trackpad);
- eventi del weekend spostati sul lunedì, con l'etichetta "da sabato" / "da domenica".
- widget Oggi/Domani installato con SideStore (App Group rinominato) e aggiornamento al cambio d'ora.

## 7. Regole fissate per il progetto

- Risposte sempre **in italiano**.
- Autore dei commit: **Massimo Jan Conte <121957438+omega-lzk@users.noreply.github.com>**, senza righe di attribuzione nei commit e nelle PR.
- **Nessun dato personale nel repository**: snapshot, PDF dell'orario, risposte grezze del server.
- Niente sottotitoli o testi superflui nell'interfaccia.
- Le giustificazioni si gestiscono nel menu Assenze; in Agenda c'è solo il pulsante Giustifica sulle singole assenze.
- Il libretto web supporta sia la CIE sia l'account genitore.
- **Il tema scuro viene prima del chiaro.**
- Il **Mac per ora non si tocca**: le novità sono per iPhone e iPad.
- Si lavora su rami e PR; il nome dell'app nell'interfaccia è **Chalk**, "ClasseViva" indica solo il registro.
- Quando c'è un IPA nuovo, va mandato il **link diretto all'artifact**.
