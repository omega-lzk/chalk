# Chalk per Android: cosa provare (beta)

Questa è una versione di prova. Funziona sull'emulatore con dati inventati, ma **quasi nulla è stato provato con un account vero**:
è qui che servono i tester. Grazie!

## Installare

1. Scarica `Chalk.apk` dalla pagina **Releases** del progetto (l'ultima versione).
2. Aprilo dal telefono. Android chiederà di consentire l'installazione da questa origine: è normale, la chiede per ogni app
   che non viene dal Play Store. Se compare un avviso di Play Protect, scegli "Installa comunque".
3. Aggiornare: scarica il nuovo file e installalo sopra, senza disinstallare (i dati restano). In Impostazioni, in fondo, l'app dice
   "Versione … disponibile" quando c'è una release nuova.

Serve Android 9 o successivo. Per l'accesso con Google e con la CIE serve **Chrome aggiornato** (versione 137 o più recente).

## Come segnalare un problema

**Impostazioni → Segnala un problema**, scrivi cosa è successo, poi **Apri su GitHub**. Si apre il modulo già compilato con la
versione dell'app, il modello del telefono e un registro tecnico **senza nome, scuola, classe, voti né password**. Controlla il
testo e premi Invia. Se il registro è troppo lungo, viene copiato negli appunti: incollalo nel campo "Diagnostica".

Non scrivere mai password, codici utente o voti nella descrizione.

## Da provare, in ordine di importanza

Metti una crocetta e segnala solo ciò che **non** funziona.

### 1. Accesso e aggiornamento dei dati
- [ ] Accesso con codice utente e password (studente).
- [ ] Accesso con le credenziali del **genitore** (codice che inizia per `G`): vedi la sezione dedicata più sotto.
- [ ] Dopo l'accesso compaiono Oggi/Domani, Agenda, Voti, Assenze, Note, Pagelle, Bacheca.
- [ ] Il pulsante ↻ in alto aggiorna i dati; tirando la pagina verso il basso si aggiorna.
- [ ] Chiudi l'app e riaprila: resti dentro senza rifare l'accesso.
- [ ] Impostazioni → Account → Esci: torna alla schermata di accesso.

### 2. Voti, Agenda, Oggi
- [ ] I voti e le medie coincidono con quelli del registro (controlla almeno due materie).
- [ ] Toccando una materia si apre il dettaglio con grafico e voti.
- [ ] Agenda: lezioni, compiti, verifiche e assenze del giorno giusto.
- [ ] Oggi/Domani: il pulsante in alto a sinistra passa da Oggi a Domani; il giorno proposto è quello giusto (nei giorni di scuola Oggi, altrimenti il prossimo giorno di scuola).

### 3. Assenze
- [ ] Giorni di assenza, ritardi e uscite coincidono con il registro.
- [ ] Il grafico in alto a destra apre **Statistiche**: un punto per giorno di scuola, mese apribile con gli eventi. Verifica i colori e che i giorni di vacanza e le domeniche non compaiano.
- [ ] **Ore di assenza ufficiali** (riquadro in alto): con l'account dello studente deve esserci la percentuale; confrontala con quella della scheda del registro.
- [ ] Giustificare un'assenza (se il libretto web è abilitato). Se non lo è, l'app propone la CIE o l'account genitore.

### 4. Notifiche e Calendario
- [ ] Alla prima apertura l'app chiede il permesso per le notifiche.
- [ ] Impostazioni → Notifiche: i quattro interruttori. Dopo un nuovo voto, una nota o una circolare arriva la notifica (può servire fino a 2 ore: l'aggiornamento in background non è immediato).
- [ ] La sera prima di una verifica arriva il promemoria.
- [ ] Impostazioni → Calendario → **Concedi accesso**: nell'app Calendario del telefono compaiono "Chalk – Agenda" e, se attivi, "Chalk – Compiti". Gli eventi non sono doppi dopo aver aggiornato più volte.
- [ ] "Rimuovi calendari Chalk" toglie i due calendari.

### 5. Bacheca, Pagelle, allegati
- [ ] Le circolari si aprono; "Presa visione" e "Aderisci" funzionano dove richiesti.
- [ ] Toccando un allegato (PDF) il telefono propone l'app con cui aprirlo.
- [ ] Le pagelle si aprono.

### 6. Orario
- [ ] Nell'Agenda e in Oggi/Domani le ore dei giorni futuri sono quelle del tuo orario (viene letto dal PDF della circolare "orari" in bacheca, per la tua classe).

### 7. Google Classroom (facoltativo, richiede un tuo Client ID)
- [ ] Impostazioni → Classroom: incolla il Client ID e premi **Accedi con Google**. Si apre Chrome, accedi e torni nell'app.
- [ ] I compiti di Classroom compaiono in Classroom, Agenda e Oggi.

## Account del genitore (codice `G…`): cosa può non andare

Molti studenti usano l'accesso del genitore. Per questi account **alcune cose sono diverse o non provate**. Segnala in particolare:

- [ ] **Ore di assenza ufficiali**: con l'account genitore l'app *non* legge il numero (la pagina del registro per i genitori è diversa e non è mai stata verificata). Nel riquadro in alto delle Assenze compare "Non disponibile". Dimmi se ti aspetteresti di vedere un numero.
- [ ] **Più figli sullo stesso account**: se il genitore ha più di un figlio, l'accesso può fallire con un errore invece di farti scegliere il profilo. Segnala il messaggio esatto.
- [ ] **Giustificazioni**: con le credenziali del genitore dovrebbero funzionare subito, senza CIE.
- [ ] Voti, Agenda, Note, Bacheca e Pagelle: devono essere quelli dello studente giusto, non di un altro.

## Limiti noti (non serve segnalarli)

- **Solo tema scuro.** Il tema chiaro non c'è ancora.
- **Accesso con Google**: va solo con Chrome aggiornato. Con un altro browser predefinito (per esempio Samsung Internet) può non completarsi.
- **Google Calendar** non c'è su Android: il Calendario del telefono sincronizza già i calendari del tuo account Google.
- **Accesso con CIE**: la pagina del registro si apre, ma non è mai stato provato con una CIE vera. Se la usi, dimmi come va, anche se funziona.
- **Aggiornamento in background**: ogni circa 2 ore, ma Android può ritardarlo (risparmio batteria). Su alcuni telefoni (Xiaomi, Huawei, Samsung) devi togliere Chalk dall'ottimizzazione della batteria.
- Il canale delle notifiche si chiama `tools.skip.firebase.messaging` nelle impostazioni di sistema: è un nome tecnico, non un errore.
- Il widget non c'è.
- I riquadri dei Voti e delle Assenze stanno su una colonna sola.

## Cosa mi aiuta di più

1. Una **descrizione corta**: cosa hai toccato, cosa ti aspettavi, cosa è successo.
2. Il modello del telefono e la versione di Android (la segnalazione dall'app li mette da sola).
3. Se l'app si chiude da sola: riaprila e invia subito "Segnala un problema", prima di fare altro.
