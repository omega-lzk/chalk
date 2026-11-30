# Ore di assenza ufficiali dal registro web — design breve

Data: 29 novembre 2026 · Piattaforme: iPhone, iPad e Mac (il numero cambia anche su Mac; l'utente ha accettato)

## Perché

Dal numero di ore di assenza dipende l'ammissione allo scrutinio. Ricostruirlo dalle lezioni dà una stima (155 contro 142 ufficiali
sull'account verificato) e l'utente non accetta stime. Il registro web scrive il totale ufficiale nella scheda Sintetica:
vedi `docs/sintetica-ore-assenza.md` (pagina, sessione, regex, varianti, nessuna API JSON).

## Obiettivi

- Mostrare il totale ufficiale letto dal registro web, mai un numero ricostruito.
- Aggiornarlo ad ogni sincronizzazione, compreso il ricaricamento dal menu a tendina (↻).
- Quando il numero non c'è: l'ultimo numero ufficiale letto, con la data ("142 · aggiornato il 27/11"); se non è mai stato letto:
  "Non disponibile". Mai il "~", mai uno 0 al posto del dato mancante.

## Non obiettivi

- Ore per singolo evento (l'API non le dà): non si mostrano ore ricostruite per evento.
- Account genitore (non verificato): per ora cade nel caso "non disponibile".
- Cambiare il limite: resta 264 (frequenta o attività alternativa) e 256 (esce durante religione), regolamento d'Istituto.

## Approcci

1. **Leggere il testo della pagina Sintetica con la sessione del libretto web — scelto.** Una sola richiesta GET, già provata.
2. Ricostruire dalle lezioni — scartato: sbaglia di ore, non ricostruibile (presenze dei docenti non esposte).
3. API JSON — scartato: non esiste (documento sopra).

## Design

- `ClasseVivaKit`: `OfficialAbsenceHours` (Codable: `hours: Double`, `readAt: Date`) e funzione pura
  `SinteticaPage.parse(html:) -> Double?` con l'espressione di `docs/sintetica-ore-assenza.md`. Nessuna corrispondenza → nil.
- `LibrettoWebClient`: `officialAbsenceHours()` fa il GET di `https://web.spaggiari.eu/tic/app/default/consultasingolo.php`.
  Se la risposta non contiene `skeda_sintesi` (sessione scaduta, finisce su `login.php`), rifà il login web una volta e riprova;
  con CIE/SPID non si rifà il login. Errori di rete o pagina senza numero → nil, senza far fallire la sincronizzazione.
- Persistenza: l'ultimo valore valido nello snapshot (solo sul dispositivo). Si cancella al logout.
- `AppState.refresh()` legge il numero dopo il resto; il ricaricamento dal menu a tendina e quello manuale usano `refresh()`.
- Interfaccia (Assenze): totale ufficiale con la data se non è di oggi; la percentuale si calcola sul limite dell'utente
  (1056 o 1024), non sul valore del registro; ore rimaste = limite − totale. Il conteggio ricostruito (`AbsenceStats`) resta nel codice
  ma non si mostra.

## Lasciato a chi costruisce

- Dove mettere la data e come scrivere lo stato "Non disponibile", senza sottotitoli superflui.
- Test su pagine HTML inventate: numero intero, con decimali e virgola, con `&nbsp;`, frase assente, pagina di login.
- Da verificare con un accesso vero: il GET subito dopo `login()` e, con CIE, la scadenza (circa 90 minuti).
