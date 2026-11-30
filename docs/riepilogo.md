# Riepilogo del progetto: ClasseViva per iPhone, iPad e Mac

Repository `omega-lzk/classeviva-mac`. Si lavora su `main`.

- **Prima fase:** branch `main-1zi8sm`, unito a `main` con la PR #1 (37 commit, 56 file).
- **Seconda fase (27 novembre 2026):** Oggi/Domani con il menu a tendina, Giustifica in Agenda e altro, unito con la PR #2.
- **Pulizia:** la storia di `main` è stata riscritta con tutti i commit a nome di Massimo Jan Conte, senza righe Co-Authored-By. I vecchi branch di lavoro sono stati cancellati.

---

## 1. Dal Mac all'iPhone

- Un solo progetto SwiftUI per Mac, iPhone e iPad. Bundle ID `me.eurus.newreg`.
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
- Il numerino sulla scheda conta le verifiche del giorno mostrato.
- **Prossimi giorni:** solo l'icona al posto della scritta "Verifica", così c'è più spazio per materia e argomento.
- Il riquadro delle consegne si chiama **Classroom**, con l'icona.

### Google Calendar (iPhone e iPad)

- Nella **configurazione iniziale** si sceglie dove salvare gli eventi: *Calendario di sistema* (come prima) oppure *Google Calendar*. Si può cambiare in Impostazioni › Calendario.
- Con Google: Client ID (stessa guida di Classroom, più "attiva Google Calendar API") → "Accedi con Google" → "Sincronizza e inizia". Non chiede il permesso del Calendario di sistema.
- L'app crea su Google due calendari, **"ClasseViva – Agenda"** e **"ClasseViva – Compiti"**, con gli stessi eventi e avvisi. Non tocca mai gli altri tuoi calendari né gli eventi che non ha creato lei.
- **Un solo accesso Google** per Classroom e Calendario: serve lo stesso account. Per cambiarlo si scollegano prima le due funzioni in Impostazioni.
- Cambiando posto, i calendari si tolgono dal vecchio solo dopo che il nuovo ha sincronizzato. "Esci e rimuovi i calendari" li toglie anche da Google (cancella il calendario intero, eventi aggiunti a mano compresi, come su Apple).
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
- Sotto ci sono i **compiti**: verifiche, compiti assegnati, annotazioni e consegne di Classroom.
- Le **ore di sostegno** sono nascoste, a meno che le attivi nelle Impostazioni.

### Classroom
- È la vecchia sezione "Compiti", rinominata.
- Ha un'**icona disegnata apposta**: la lavagna con le persone, a un solo colore, che segue il tema.

### Voti
- **Media generale come ClasseViva:** la media delle medie delle materie, con i pesi dei voti in percentuale e senza i voti segnati come "non fa media". Prima l'app dava 6,59 contro il 6,18 di ClasseViva.
- Nella lista delle materie c'è un **anello** con la media arrotondata:
  - **arrotondamento:** prima al decimo, poi al mezzo voto superiore (5,45 → 5,5; 5,55 → 6);
  - **riempimento:** l'anello si riempie fino al voto, quindi 10 è il cerchio pieno;
  - **colore:** rosso sotto il 5, giallo per i voti che iniziano per 5, verde dal 6 in su; se la media vera è sotto il 6, l'anello resta giallo anche quando il numero mostrato è 6.
- **Religione è sempre esclusa.**
- **TPSIT** è una materia sola: il nome lungo del registro ora viene riconosciuto.

### Assenze e libretto web
- Le ore di assenza sono calcolate sul monte ore della scuola: **1056 ore, massimo 264**.
- **Religione** si imposta come Aderente o Non aderente; chi non aderisce sceglie "Resto a scuola" o "Esco da scuola". Con "Esco":
  - la base diventa 1024 ore, con un massimo di 256;
  - l'ora di religione è esclusa da tutti i conteggi.
- **Libretto web**, nel menu Assenze (e il pulsante Giustifica in Agenda):
  - giustificazioni anche in anticipo, con il tasto +;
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

### Orario e aggiornamenti
- **Orario:** viene dal PDF della circolare "orari" più recente in bacheca. La classe viene dal registro dello studente ("3B INFORMATICA" → "3B"), quindi ogni compagno vede la sua classe.
- **Aggiornamenti:**
  - all'apertura;
  - tornando nell'app dopo più di 10 minuti;
  - a mano;
  - in background su iPhone non prima di 6 ore (decide poi iOS);
  - su Mac ogni 30 minuti.

## 4. Tema scuro

- Tutti i colori dell'app hanno una variante scura, che è quella principale: materie, voti, stati e colore principale.
- I colori di sistema sparsi qua e là sono stati sostituiti con quelli della tavolozza dell'app.
- Le anteprime di Xcode e gli screenshot della CI partono in scuro.

## 5. Altro

- Lo **showcase PDF** per i compagni è stato aggiornato: 8 pagine, screenshot in scuro, nuove funzioni e istruzioni di installazione.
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
- Google Classroom;
- Google Calendar: scelta nella configurazione iniziale con login Google, creazione dei due calendari, seconda sincronizzazione senza duplicati, cambio di posto, "Esci e rimuovi i calendari";
- **permessi in Google Cloud Console**: `calendar.app.created` e `calendar.calendarlist.readonly` (nomi da verificare), e se `calendarList` elenca solo i calendari creati dall'app;
- aspetto della scheda di accesso a Google nella configurazione iniziale su iPhone piccolo, in tema scuro;
- pulsante Giustifica in Agenda;
- gesto e animazioni di Oggi/Domani su iPad (barra laterale e trackpad).

## 7. Regole fissate per il progetto

- Risposte sempre **in italiano**.
- Autore dei commit: **Massimo Jan Conte <121957438+omega-lzk@users.noreply.github.com>**, senza righe di attribuzione nei commit e nelle PR.
- **Nessun dato personale nel repository**: snapshot, PDF dell'orario, risposte grezze del server.
- Niente sottotitoli o testi superflui nell'interfaccia.
- Le giustificazioni si gestiscono nel menu Assenze; in Agenda c'è solo il pulsante Giustifica sulle singole assenze.
- Il libretto web supporta sia la CIE sia l'account genitore.
- **Il tema scuro viene prima del chiaro.**
- Il **Mac per ora non si tocca**: le novità sono per iPhone e iPad.
- Quando c'è un IPA nuovo, va mandato il **link diretto all'artifact**.
