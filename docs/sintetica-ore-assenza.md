# Ore di assenza ufficiali (registro web, scheda Sintetica)

Verificato il 29/11/2026 con un account studente, in sola lettura. Gli esempi usano numeri inventati.

## 1. Pagina

- URL: `https://web.spaggiari.eu/tic/app/default/consultasingolo.php`, senza parametri. Il `#eventi` dei link del
  sito è solo un'ancora per il browser.
- Dal sito: menu studenti (`/home/app/default/menu_webinfoschool_studenti.php`) → **Assenze** ("Le mie assenze") →
  pagina "Consulta" → icona **Sintetica**.
- Eventi, Sintetica e Calendario sono tutti nell'HTML della risposta, scritto dal server. La Sintetica è la tabella
  `<table id="skeda_sintesi" class="griglia_tab switching_tab group_sintesi" …>`, che il JavaScript nasconde
  all'apertura. Basta un GET: non serve cliccare né eseguire JavaScript.
- Un clic sui tab chiama `consultasingolo_switch.php?osv=<tab>` (il sito ricorda il tab scelto): l'app non deve farlo.
- `cvv/app/default/gestione_assenze_dettaglio.php` è per i docenti: a uno studente risponde "OPERATION NOT PERMITTED".

## 2. Sessione

- È la sessione del sito: cookie `PHPSESSID` e gli altri di `web.spaggiari.eu`, come per il libretto web.
- Il login con password del sito (`/home/app/default/login.php`, script `/auth/lib/js/jquery-AuthApi2.js`) usa lo
  stesso `POST https://web.spaggiari.eu/auth-p7/app/default/AuthApi4.php?a=aLoginPwd` di `LibrettoWebClient`.
  Nella stessa sessione si aprono sia `fml/app/default/librettoweb_eventi.php` sia questa pagina: non serve un altro login.
- Senza sessione, o con la sessione scaduta, il GET finisce (dopo un redirect, con stato 200) su
  `/home/app/default/login.php`, titolo "Login CVV Classeviva…", senza `skeda_sintesi`. Si riconosce dall'URL
  finale o dalla mancanza della tabella, non dallo stato HTTP.
- Nell'app (`LibrettoWebClient.officialAbsenceHours`): GET della pagina; se arriva `login.php` si rifà il login una volta (con
  password) e, se ancora `login.php`, si apre prima `menu_webinfoschool_studenti.php` e si riprova. Se non funziona, il valore
  precedente resta e non si mostra mai 0.
- Con CIE o SPID (`WebSessionCookie`) la sessione è la stessa del sito, quindi dovrebbe funzionare allo stesso modo,
  con la stessa scadenza (circa 90 minuti).
- Risposta: `text/html; charset=utf-8`, circa 135 KB, `Cache-Control: max-age=0, no-cache, no-store`.

## 3. Testo e regex

```html
<td colspan=17 class="griglia_sep_gray">
<p  align="center">   <font class="graytext" style="">  dalle firme nel registro risultano (la percentuale è calcolata rispetto al monte ore annuale) </font>
<p class="double" align="center" style="">  ore di assenza: 37  (3.50 %)
</td>
```

- "ore di assenza" compare una sola volta nella pagina. Fra il numero e la parentesi ci sono due spazi; la
  percentuale ha il punto decimale e uno spazio prima di `%`. La "è" è in UTF-8, non come entità.

```swift
let regex = #/ore di assenza:(?:\s|&nbsp;)*(\d+(?:[.,]\d+)?)(?:\s|&nbsp;)*\((?:\s|&nbsp;)*(\d+(?:[.,]\d+)?)(?:\s|&nbsp;)*%(?:\s|&nbsp;)*\)/#
// match.1 = ore, match.2 = percentuale
```

Per `NSRegularExpression` o JavaScript:
`ore di assenza:(?:\s|&nbsp;)*(\d+(?:[.,]\d+)?)(?:\s|&nbsp;)*\((?:\s|&nbsp;)*(\d+(?:[.,]\d+)?)(?:\s|&nbsp;)*%(?:\s|&nbsp;)*\)`

- Provata sulla pagina vera (una corrispondenza, valori giusti) e su esempi inventati: `0  (0 %)`, decimali con la
  virgola, `&nbsp;` al posto degli spazi, pagina senza la frase (nessuna corrispondenza).
- Le ore possono avere decimali: la stampa "Asz. Materie" le scrive con un decimale (`12.0`), quindi la regex li accetta.
- La percentuale è calcolata sul monte ore annuo impostato nel registro: per l'account verificato torna con 1056.

### Varianti

- **Nessuna assenza**: non verificato. Probabilmente `ore di assenza: 0  (0.00 %)`. Se la frase manca, l'app non deve
  mostrare il numero (e non deve mostrare 0).
- **Più periodi**: la scheda vale per l'intero anno scolastico ("Scheda sintetica anno AAAA AAAA"), con tabelle per mese e
  per giorno della settimana. Nella pagina non ci sono selettori di periodo o di anno (nessun `<select>`, nessun
  quadrimestre o trimestre): il numero è annuale.
- **Anni precedenti**: nella pagina non ci sono link.
- **Account genitore**: non verificato, quindi l'app non legge il numero con un account genitore (`ParentCode`). Il menu dei
  genitori è un'altra pagina, e un account con più figli deve prima scegliere il profilo (`ClasseVivaError.multipleProfiles`).

## 4. Richieste di rete (nessuna API JSON)

Controllato con il registro delle richieste di Chrome, ricaricando la pagina, e leggendo il suo JavaScript.

- All'apertura c'è **una sola richiesta di dati**: `GET /tic/app/default/consultasingolo.php`, senza parametri, con i
  cookie della sessione. Tutte le altre sono CSS, script, immagini e font. Nessuna richiesta XHR o fetch, nessun JSON.
- Il numero arriva solo dentro quell'HTML. Il tab Sintetica non carica niente: mostra la tabella `.group_sintesi`, che
  c'è già nella pagina.
- Il JavaScript della pagina fa richieste solo dopo un clic, e nessuna porta il numero:

| Quando | Richiesta | Che cosa fa |
|---|---|---|
| clic su Eventi / Sintetica / Calendario | `GET consultasingolo_switch.php?osv=eventi\|sintesi\|calendario` | risposta non usata (il sito ricorda il tab) |
| clic su un evento | `GET consultasingolo_info.php?id_ori=…` | HTML della finestra "Info Evento" |
| stampa | `POST stampa_certificato.php` (`ope=RPT`, studente, report, `dal`, `al`, …) | genera una stampa |
| giustificazione | `regassenzeins_giu.php` | **scrive** una giustificazione: l'app non deve mai chiamarlo da qui |

- L'altra fonte ufficiale con lo stesso totale è la stampa "Asz. Materie" (`tools/app/default/stampacy.php`,
  report `RegistroOreStudente_master`). È un PDF allegato, con parametri firmati dal server, non JSON.

## 5. Quando cambia il numero

- Contiene solo le ore **firmate** dai docenti in cui lo studente era fuori: assenza, entrata dopo l'ora, uscita prima.
  È stato verificato materia per materia con la stampa "Asz. Materie", un PDF allegato generato da
  `tools/app/default/stampacy.php` (report `RegistroOreStudente_master`).
- Cambia quando un docente firma una lezione (anche di un giorno passato), quando si aggiunge, modifica o cancella
  un'assenza, un ritardo o un'uscita, e quando un docente cambia la presenza su una sua lezione.
- **Non** cambia col passare dei giorni: un'ora non firmata non conta finché il docente non la firma. Non contano
  nemmeno le supplenze, le assemblee di classe e le ore con la sola firma in compresenza.
- La pagina viene generata a ogni richiesta (`no-store`). Non è verificato se il numero si ricalcola subito o a
  intervalli: si può controllare guardandolo prima e dopo una firma, nello stesso giorno.
