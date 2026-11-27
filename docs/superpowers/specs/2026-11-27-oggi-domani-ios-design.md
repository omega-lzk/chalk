# Oggi / Domani con il menu a tendina (iOS e iPadOS)

## Perché
Su iPhone e iPad la prima pagina mostra il prossimo giorno di scuola. Vogliamo vedere prima la giornata in corso
("Oggi") e passare a "Domani" con un gesto veloce, simile al menu che appare tirando giù la pagina in Chrome per iOS.
Su Mac per ora non cambia niente.

## Obiettivi
- La sezione "Domani" diventa **"Oggi"** su iOS e iPadOS.
- Tirando giù la pagina dalla cima compare una barra con tre bottoni: **↻ · Domani · ↻**.
  - Se rilasci al **centro**, passi tra Oggi e il prossimo giorno di scuola. Su Domani il bottone centrale si chiama "Oggi".
  - Se trascini a **sinistra o a destra** e rilasci, i dati si ricaricano (`state.refresh()`).
  - Se rilasci senza aver tirato abbastanza, non succede niente.
  - Una vibrazione leggera ogni volta che il bottone evidenziato cambia.
- Quando il giorno cambia, cambiano anche icona e nome nella scheda in basso (iPhone) o nella barra laterale/schede
  (iPad), con un'animazione: "Oggi" ☀️ (`sun.max`) ↔ "Domani" 🌅 (`sunrise`).

## Regole del giorno (decise)
- **Giorno di scuola** (venerdì compreso): all'apertura si vede **Oggi**, anche dopo l'ultima ora. Domani = prossimo
  giorno di scuola, quindi il venerdì è lunedì.
- **Giorno senza scuola** (weekend, giorni fuori dall'orario): all'apertura si vede **Domani** (prossimo giorno di scuola).
  Il bottone centrale porta a "Oggi", che mostra la pagina vuota ("Oggi niente lezioni") con sotto i prossimi giorni.
- Il titolo segue la logica attuale: "Oggi" / "Domani", oppure il nome del giorno quando il prossimo giorno di scuola
  non è domani (es. "Lunedì").

## Fuori dall'obiettivo
- Mac: pagina, nome della sezione e comportamento restano identici.
- Nessun cambiamento ai dati, all'API o a ClasseVivaKit.
- Le vacanze non si ricavano dal calendario scolastico. "Giorno di scuola" vuol dire, come adesso, un giorno della
  settimana presente nell'orario.

## Da evitare (anche se tecnicamente funzionasse)
- Uno scroll normale che a inizio pagina risulta diverso, scattoso o che si blocca.
- Ricariche o cambi di giorno partiti per sbaglio durante uno scroll normale.

## Approcci considerati
- **A. Agganciarsi allo scroll esistente (scelto).** Si legge di quanto la pagina viene tirata oltre la cima
  (`onScrollGeometryChange`) e, nello stesso momento, la posizione orizzontale del dito (gesto simultaneo).
  La barra sta nello spazio che si scopre. Il rimbalzo di iOS non cambia. Tutto in SwiftUI.
- **B. Gesto fatto da zero:** lo scroll si blocca e il movimento lo gestiamo noi. Scartato perché rischia di
  rendere strano lo scroll normale.
- **C. UIKit sotto (UIScrollView / pan gesture):** il più preciso. È il **ripiego** se in A SwiftUI non legge bene
  il dito.

Il primo passo è una prova veloce di A su un dispositivo vero, per verificare la lettura del dito e l'animazione
della scheda. Se il movimento orizzontale non arriva in modo affidabile si passa a C.

## Come (decisioni prese)
- Su questa sezione, in iOS e iPadOS, il nuovo gesto **sostituisce** `.refreshable`. Le altre sezioni mantengono il
  trascinamento per aggiornare.
- Il numerino sulla scheda conta le verifiche del **giorno mostrato**.
- Lo stato "giorno mostrato" (oggi / prossimo giorno di scuola) vive in `AppState`, così pagina, titolo, badge
  e icona della scheda lo condividono. Il valore iniziale si ricalcola all'apertura dell'app e quando torna in primo piano.
- Su Mac `AppSection.tomorrow` mantiene nome, icona e la logica di `nextSchoolDay`.

## Lasciato a chi costruisce
- Soglia di trascinamento per attivare la barra e ampiezza delle zone sinistra/centro/destra.
- Aspetto preciso della barra (vetro Liquid Glass, cerchio evidenziato come in Chrome), coerente con `DesignSystem`.
- Transizione del contenuto della pagina al cambio di giorno (es. dissolvenza o scorrimento).
- Se la barra di sistema non anima l'icona della scheda, va bene una semplice dissolvenza.
- Accessibilità: un'azione VoiceOver equivalente ("Mostra domani" / "Mostra oggi", "Aggiorna").
