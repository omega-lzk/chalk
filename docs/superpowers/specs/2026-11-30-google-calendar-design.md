# Google Calendar come posto dove salvare gli eventi (iPhone e iPad)

## Perché

Chi usa Google Calendar come calendario principale non vuole gli eventi di scuola in quello di sistema. Al primo avvio
dopo l'accesso a ClasseViva l'utente **non è ancora collegato a Google**: quindi l'accesso a Google deve far parte della
configurazione iniziale, non essere una cosa che si fa dopo (come oggi Classroom).

## Cosa cambia

- Nella configurazione iniziale compare **"Dove salvare gli eventi"**: *Calendario di sistema* (come oggi) oppure
  *Google Calendar*.
- Scegliendo **Google Calendar** la configurazione iniziale prosegue così: Client ID di Google (con la guida) → "Accedi
  con Google" → interruttore "Includi i compiti di Classroom" → "Sincronizza e inizia". **Non chiede** il permesso del
  Calendario di sistema.
- Su Google l'app crea due calendari secondari, **"ClasseViva – Agenda"** e **"ClasseViva – Compiti"**, con gli stessi
  eventi e gli stessi avvisi di oggi.
- In Impostazioni › Calendario si può cambiare posto. Al cambio l'app chiede se togliere i calendari ClasseViva dal posto
  vecchio.
- Un solo accesso Google serve sia al Calendario sia a Classroom: se in configurazione iniziale si lascia attivo
  "Includi i compiti di Classroom", il login chiede anche Classroom e quella scheda risulta già collegata.
- "Esci e rimuovi i calendari" toglie i calendari anche da Google.

## Cosa non cambia

- **Mac**: niente (opzione e codice dentro `#if os(iOS)`). Calendario di sistema, contenuto e avvisi degli eventi, compiti
  di Classroom: come prima. Chi sceglie Calendario di sistema non vede differenze.

## Approcci considerati

- **A. API di Google Calendar con accesso diretto** — scelto. È l'unico modo che dà un vero "Accedi con Google" nella
  configurazione iniziale e permette all'app di creare i suoi calendari.
- B. Usare l'account Google aggiunto nelle Impostazioni dell'iPhone tramite il Calendario di sistema — scartato: non
  prevede nessun accesso nella configurazione iniziale e, a quanto risulta (da verificare), iOS non consente di creare
  calendari nuovi in un account Google.

## Decisioni (scelte di Claude da confermare)

- **Client ID**: come per Classroom, ognuno usa il proprio progetto Google Cloud. La guida aggiunge un passo: attivare
  **Google Calendar API**. Così non c'è il limite dei 100 utenti né la verifica di Google.
- **Permessi richiesti**: `calendar.app.created` (crea calendari secondari e gestisce i loro eventi) più
  `calendar.calendarlist.readonly` (ritrovare i calendari già creati dopo una reinstallazione). L'app non vede né tocca
  gli altri calendari dell'utente. *Da verificare in Google Cloud Console.*
- **Riconoscere i propri eventi**: proprietà private dell'evento (`cvKey`, `cvHash`, `cvTarget`), come oggi l'indirizzo
  `classeviva://` su Apple. Un evento senza `cvKey` non si tocca mai.
- Nessun colore dei calendari (servirebbe un permesso in più); i due calendari prendono il colore predefinito di Google.
- Le scritture vanno a gruppi (massimo 4 richieste insieme) con nuovi tentativi se Google risponde "troppe richieste".

## Fuori dal piano

Scegliere un calendario Google già esistente; sincronizzazione nell'altro verso (da Google a ClasseViva); Google Calendar
su Mac.
