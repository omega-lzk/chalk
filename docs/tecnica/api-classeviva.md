# L'API di ClasseViva e dei servizi esterni

L'app parla con quattro servizi. Nessuno ha una documentazione pubblica affidabile: **l'API di ClasseViva non è
ufficiale**. Il formato è ricostruito da progetti della comunità e da risposte vere (si salvano con `CLASSEVIVA_DUMP=1`,
vedi in fondo). Per questo quasi ogni campo dei modelli è opzionale. La decodifica tollerante, che scarta un elemento malformato
senza perdere gli altri (`Lossy`), c'è solo nel libretto web: in `/rest/v1` un elemento con un campo obbligatorio nullo
fa fallire l'intero elenco (e quell'aggiornamento).

| Servizio | Indirizzo | Usato per |
|---|---|---|
| API delle app di ClasseViva | `https://web.spaggiari.eu/rest/v1/` | Quasi tutto: agenda, compiti, voti, assenze, lezioni, bacheca, note, pagelle |
| Sito di ClasseViva | `https://web.spaggiari.eu/…` (`rest/w1`, `tic/…`, `auth-p7/…`) | Giustificazioni (libretto web) e ore di assenza ufficiali |
| Google | Classroom v1, Calendar v3, OAuth 2.0 | Consegne e Calendario (facoltativi) |
| GitHub | `api.github.com/repos/omega-lzk/chalk/releases/latest` | Controllo versione nuova |

---

## 1. API delle app (`/rest/v1`)

Codice: `ClasseVivaKit/Sources/ClasseVivaKit/API/` (`ClasseVivaClient`, `Models`, `NotesAndDocuments`, `CVDate`,
`APIConstants`).

### Intestazioni

| Intestazione | Valore | Nota |
|---|---|---|
| `Content-Type` | `application/json` | Su tutte le richieste |
| `User-Agent` | `CVVS/std/4.2.3 Android/12` | Quello dell'app Android ufficiale |
| `Z-Dev-Apikey` | chiave in `APIConstants.devApiKey` | La stessa dell'app Android, nota nella comunità |
| `Z-Auth-Token` | token del login | Dopo l'accesso, su ogni richiesta dello studente |

Se ClasseViva smette di rispondere (400 o 403 al login), `APIConstants` è il primo posto da aggiornare: User-Agent, chiave
e versione sono lì. Il timeout di ogni richiesta è 30 secondi.

### Login e token

`POST auth/login` con corpo `{"ident": null, "uid": "<codice utente>", "pass": "<password>"}`.

| Risposta | Significato nell'app |
|---|---|
| 200 con `ident`, `token`, `firstName`, `lastName`, `expire` | Accesso riuscito (`Session`) |
| 200 senza sessione ma con la parola `choices` | L'account ha più profili (`ClasseVivaError.multipleProfiles`): serve il codice dello studente |
| 401 o 422 | Credenziali sbagliate (`invalidCredentials`) |
| altro | `ClasseVivaError.http(status, messaggio)` (400 e 403: "il servizio potrebbe aver cambiato qualcosa") |

- `ident` è il codice utente ("S1234567X"); l'**ID dello studente** per gli indirizzi è solo la parte numerica
  (`Session.studentId` → "1234567").
- Il token dura circa 90 minuti (`expire`, ISO 8601). Si rinnova con un margine di 2 minuti
  (`APIConstants.tokenRefreshMargin`) rifacendo il login con le credenziali tenute in memoria: non c'è un refresh token.
- Se una richiesta riceve **401**, si rifà il login e si ripete **una volta**. Più richieste che trovano il token scaduto
  insieme aspettano lo stesso login (`loginTask`).
- Su iOS una **GET** che riceve 500, 502, 503 o 504 si ripete fino a 2 volte, dopo 0,5 e 1,5 secondi (`retryDelays`). Le POST mai.
- Gli errori del server arrivano con `info` o `message` nel corpo: finiscono nel messaggio dell'errore.

### Date

L'API ragiona sempre in **ora italiana** (`CVDate.timeZone`, Europe/Rome). Nelle richieste le date sono `yyyyMMdd`
(`CVDate.compact`). Nelle risposte: `2025-10-14` (solo giorno) oppure `2025-10-14T09:00:00+02:00`, con o senza
frazioni di secondo (`CVDate.day`, `CVDate.dateTime`).

**L'anno scolastico va dal 1° settembre al 31 agosto** e le richieste con date fuori da quell'intervallo sono rifiutate
(404). Per questo l'app chiede l'agenda da 30 giorni fa (non prima del 1° settembre) fino al 31 agosto
(`CVDate.agendaRange`) e le lezioni dall'inizio dell'anno a oggi.

### Indirizzi

Tutti sotto `students/{studentId}/`.

| Metodo e indirizzo | Risposta | Metodo del client |
|---|---|---|
| `GET agenda/all/{da}/{a}` | `{"agenda": [AgendaEvent]}` | `agenda(from:to:)` |
| `GET homeworks` | `{"items": [compito]}` | `homework(from:to:)` |
| `GET grades` | `{"grades": [Grade]}` | `grades()` |
| `GET absences/details` | `{"events": [Absence]}` | `absences()` |
| `GET lessons/{giorno}` o `lessons/{da}/{a}` | `{"lessons": [Lesson]}` | `lessons(on:)`, `lessons(from:to:)` |
| `GET noticeboard` | `{"items": [Notice]}` | `noticeboard()` |
| `POST noticeboard/read/{evtCode}/{pubId}/101` | `{"item": {"title", "text"}, "reply": {…}}` | `open(_:)` → `NoticeContent`, `reply(to:)`, `markRead(_:)` |
| `POST` lo stesso, con corpo `{"sign": true}` o `{"join": true}` | come sopra, poi si rilegge | `answer(_:with:)` |
| `GET noticeboard/attach/{evtCode}/{pubId}/{n}` | il file (di solito PDF) | `attachment(of:number:)` |
| `GET periods` | `{"periods": [Period]}` | `periods()` |
| `GET card` | `{"card": {…}}` | `card()` |
| `GET notes/all` | oggetto: una lista per categoria (`NTTE`, `NTCL`, `NTWN`, `NTST`) | `notes()` |
| `POST notes/{categoria}/read/{evtId}` | `{"event": {"evtText": …}}` | `read(_ note:)` |
| `POST documents` | `{"documents": […], "schoolReports": […]}` | `documents()` |
| `POST documents/check/{hash}` e `POST documents/read/{hash}` | il PDF | `file(of:)` |

### Cose da sapere (stranezze verificate)

- **Compiti assegnati**: `agenda/all` non li contiene e `agenda/AGHW/…` risponde con la lista vuota. Stanno in
  `homeworks` (verificato con una risposta vera). Ogni elemento ha, tra gli altri, `evtId`, `evtCode` (`NEWDC`),
  `assignmentDate` e `assignmentTime`, `expiryDate` e `expiryTime`, `homeworkDesc` (il testo), `homeworkDone`,
  `subjectDesc`, `teacherName`, `newMessages` e gli elenchi di file e messaggi. L'app usa solo `evtId`, `expiryDate`
  (il giorno in cui compare), `homeworkDesc`, `subjectDesc` e `teacherName`; non usa lo stato "fatto", l'ora, i messaggi
  né i file. Nelle risposte viste `expiryDate` è sempre una data e `assignmentTime` ed `expiryTime` possono essere `null`; senza una data valida l'elemento si scarta (`HomeworkItem.agendaEvent`).
- **Agenda**: quasi tutto arriva come `AGNT` ("annotazione del docente"), anche compiti e verifiche. La categoria
  (verifica, compito, annotazione) si ricava dal testo (`AgendaEvent.category`, vedi
  [`regole-di-calcolo.md`](regole-di-calcolo.md)). La materia di solito manca: c'è solo il docente.
- **Voti**: `weightFactor` è in percentuale (100 = peso pieno, ma a volte la scala è 1); `noAverage` e il colore `blue`
  escludono il voto dalla media; `canceled` lo annulla.
- **Assenze**: `evtCode` `ABA0` assenza, `ABR0` entrata in ritardo, `ABR1` ritardo breve, `ABU0` uscita. `evtHPos`
  (ora) ed `evtValue` (ore) hanno un significato **non confermato** dal registro; l'app non li usa più per il numero
  mostrato. `webJustifStatus == 1` vuol dire giustificazione inviata dal libretto web e in attesa.
- **Lezioni**: `evtHPos` e `evtDuration` dicono ora e durata; `lessonType` ("Lezione", "Laboratorio", "Compresenza",
  "Sostegno"…). L'ora di sostegno si riconosce da `lessonType` o `subjectDesc`.
- **Bacheca**: il testo completo della comunicazione (`item.text`) arriva solo aprendola; a volte è HTML
  (`<p>`, `<br>`, `&egrave;`) e `NoticeText.plain` lo riduce a testo semplice. Si salva in `Snapshot.noticeTexts`.
  Per scaricare un allegato la circolare deve essere stata aperta, altrimenti il server risponde 404 "item
  must first be read": `attachment(of:number:)` la segna prima come letta. Le risposte (`replSign`, `replJoin`,
  `replText`) arrivano solo aprendo la circolare e possono essere booleani, 0/1 o "0"/"1" (`NoticeReply`). `needSign`,
  `needJoin`, `needReply` e `needFile` dicono cosa chiede; l'app sa confermare solo presa visione e adesione.
- **Note**: la categoria è la chiave del gruppo nella risposta, non un campo dell'elemento: `notes()` la copia dentro
  ogni nota. Gli `evtId` si ripetono tra categorie, quindi la chiave unica è `categoria-evtId`
  (`NotificationLedger.key(for:)`). Aprire una nota la segna come letta, quindi l'app lo fa solo se lo chiede lo studente.
- **Orario**: non ha un indirizzo. È un PDF allegato a una circolare "orari" in bacheca (vedi
  [`regole-di-calcolo.md`](regole-di-calcolo.md)).
- Le risposte che non si decodificano danno `ClasseVivaError.decoding(<primo pezzo dell'indirizzo>)` e l'errore completo
  finisce nel registro.

### Errori (`ClasseVivaError`)

| Caso | Messaggio all'utente (in sintesi) |
|---|---|
| `notLoggedIn` | Sessione scaduta, accedi di nuovo |
| `invalidCredentials` | Codice o password non corretti |
| `multipleProfiles` | Più profili: usa il codice dello studente |
| `http(status, messaggio)` | 400/403: il servizio ha rifiutato la richiesta; altro: errore del server |
| `decoding(cosa)` | Risposta inattesa |
| `network(testo)` | Connessione non riuscita |

---

## 2. Il sito: libretto web e Sintetica

Codice: `ClasseVivaKit/Sources/ClasseVivaKit/LibrettoWeb/` (`LibrettoWebClient`, `SinteticaPage`,
`OfficialAbsenceSummary`).

Il libretto web **non è** nell'API delle app: sta nell'API del sito (`/rest/w1`) e vuole i **cookie del login web**.
`LibrettoWebClient` ha una sua sessione `URLSession` effimera (cookie solo in memoria, mai su disco) e un
`User-Agent` da browser.

### Login web

`POST https://web.spaggiari.eu/auth-p7/app/default/AuthApi4.php?a=aLoginPwd`, form urlencoded con `uid`, `pwd`, `cid`,
`pin`, `target` (gli ultimi tre sempre vuoti). La risposta è `{"data":{"auth":{"loggedIn":…,"verified":…}}}`. Se `loggedIn` è falso:
con `verified` vero l'account ha più profili (`multipleProfiles`), altrimenti credenziali sbagliate. Il corpo del form
si codifica a mano perché `URLComponents` non codifica `&`, `=` e `+`, che possono stare nella password.

### Giustificazioni (`/rest/w1/students/{id}/absences/…`)

| Metodo e indirizzo | Cosa fa |
|---|---|
| `GET librettowebconf` | Cosa la scuola permette (assenze, ritardi, uscite), le causali, i giorni in anticipo, la durata massima |
| `GET librettoweb` | Le giustificazioni già inviate |
| `POST librettoweb` | Invia una giustificazione (`JustificationRequest`) |
| `DELETE librettoweb/{id}` | Ritira una giustificazione |

- Corpo di invio: `evtType` (0 assenza, 1 ritardo, 2 uscita), `causalCode`, `dateStart`, `dateEnd`, `reason`,
  `otherInfo: [{"id": n}]`, e solo per ritardi e uscite `time` ("HH:MM"), solo per le uscite `pickup`. Per ritardi e
  uscite `dateEnd` è sempre uguale a `dateStart`.
- La configurazione può avere i campi in cima o dentro `params[0]`, e booleani come `true`, `1` o `"1"`; gli id come
  numeri o stringhe. `LibrettoConfig` e `LibrettoJustification` decodificano tutto in modo tollerante, e un elemento
  della lista che non si decodifica non fa sparire gli altri (`Lossy`).
- Su 401 o 403 si rifà il login web una volta; con la sessione della CIE no (`LibrettoError.webSessionExpired`).
- Il libretto funziona con la password solo se l'account è abilitato (genitore o studente maggiorenne). Altrimenti l'app
  propone la **CIE** o l'**account genitore** (solo per il libretto, il resto resta allo studente).

### Accesso con la CIE

`CIELoginSheet` apre in un `WKWebView` non persistente la pagina di login vera
(`https://web.spaggiari.eu/home/app/default/login.php`). Quando il sito arriva su una pagina di `spaggiari.eu` che non è
di login, l'app legge i cookie e, se c'è `PHPSESSID`, tiene i cookie di `spaggiari.eu` nel Portachiavi
(`WebSessionCookie`, servizio `ClasseViva.cie`). Non si tengono mai credenziali. La sessione dura circa 90 minuti: a
scadenza l'app lo dice e si rifà l'accesso.

### Ore di assenza ufficiali (scheda Sintetica)

`GET https://web.spaggiari.eu/tic/app/default/consultasingolo.php`, senza parametri, con la stessa sessione del libretto.
Il totale è una frase nell'HTML ("ore di assenza: 21  (1.99 %)"), letta con una regola precisa (`SinteticaPage.parse`).
Dettagli, regola, varianti e perché basta un GET: [`../sintetica-ore-assenza.md`](../sintetica-ore-assenza.md).

Flusso (`LibrettoWebClient.officialAbsenceHours`): se non c'è sessione si fa il login web (con la CIE si lancia
`webSessionExpired`); se la risposta è la pagina di login (si riconosce dall'indirizzo o dall'assenza della tabella
`skeda_sintesi`, non dallo stato) si rifà il login una volta; se ancora login, si apre il menu studenti e si riprova una
volta. Se il numero non c'è l'app **tiene il valore di prima** (mai 0, mai una stima). Con un account genitore non si
legge (`ParentCode`).

---

## 3. Google

Codice: `ClasseVivaKit/Sources/ClasseVivaKit/Classroom/` e `Sync/`. Ogni funzione ha il suo client, ma il **token è uno
solo** (Portachiavi, `ClasseViva.google`).

### Accesso (`GoogleOAuth`)

OAuth 2.0 per app installate con **PKCE**.

- Autorizzazione: `https://accounts.google.com/o/oauth2/v2/auth` con `response_type=code`, `code_challenge` (SHA-256),
  `state`, `access_type=offline`, `prompt=consent`, `include_granted_scopes=true` (così il token nuovo tiene anche i
  permessi già concessi).
- Ritorno: lo schema è il Client ID **invertito** (`123-abc.apps.googleusercontent.com` →
  `com.googleusercontent.apps.123-abc:/oauth2redirect`), intercettato da `ASWebAuthenticationSession`.
- Token: `POST https://oauth2.googleapis.com/token`. Se Google chiede un `client_secret` (client di tipo "App desktop")
  lo si passa: per le app installate non è riservato. Dopo il login si legge l'email da
  `https://openidconnect.googleapis.com/v1/userinfo`.
- Permessi (`GoogleFeature.scopes`): Classroom `classroom.courses.readonly` e `classroom.coursework.me.readonly`;
  Calendar `calendar.app.created` e `calendar.calendarlist.readonly`; sempre `openid` e `email`.
- Il token si rinnova 2 minuti prima della scadenza. `invalid_grant` nel rinnovo diventa `GoogleAuthError.revoked`: il
  token è morto per tutte le funzioni. Lo si cancella dal Portachiavi solo se è ancora quello usato dal client
  (`forgetIfSameSession`), per non far risorgere o cancellare un accesso più recente.
- Regola dello stesso account: se una funzione è già in uso, il nuovo accesso deve essere dello stesso account e non può
  scollegare niente (`GoogleLoginOutcome`).
- Serve un Client ID dell'utente (tipo **iOS**, Bundle ID `me.massimojanconte.chalk`) con le API attive nel suo progetto Google
  Cloud, e la schermata di consenso pubblicata (in modalità "Test" Google revoca l'accesso ogni 7 giorni).

### Classroom (`ClassroomClient`, sola lettura)

`courses?studentId=me&courseStates=ACTIVE`, poi per ogni corso `courseWork` e `courseWork/-/studentSubmissions?userId=me`
(100 per pagina; al massimo 5 pagine di corsi, 3 di compiti e 3 di consegne per corso). Per ogni compito: scadenza (Classroom la dà in UTC), stato della consegna,
ritardo, voto. Le scadenze senza ora valgono la mezzanotte italiana del giorno. Si prendono i compiti con scadenza da 30
giorni fa in poi e quelli senza scadenza non consegnati.

### Calendar (`GoogleCalendarClient` e `GoogleCalendarSync`)

API v3 (`https://www.googleapis.com/calendar/v3/`). L'app crea due calendari propri ("Chalk – Agenda" e "Chalk –
Compiti") e li riconosce così: un calendario è nostro solo se `GET calendars/{id}` risponde 2xx (con `calendar.app.created`
Google risponde solo per i calendari creati da questa app). Gli eventi nostri si riconoscono dalle proprietà private
`cvKey`, `cvHash` (con prefisso di versione `g1-`), `cvTarget`: gli altri non si toccano mai.

- Aggiornamento con `PUT` (non `PATCH`), perché con `PATCH` un avviso tolto o il passaggio da "tutto il giorno" a "con
  orario" resterebbero a metà.
- Nuovi tentativi su 429, 500, 502, 503, 504 e su 403 `rateLimitExceeded`: fino a 5, con attesa di 1, 2, 4, 8, 16
  secondi più fino al 25% di casuale, e `Retry-After` se maggiore (al massimo 60 secondi).
- 403 `accessNotConfigured` vuol dire "API non attivata nel progetto" (`GoogleCalendarError.apiNotEnabled`).
- Le scritture vanno a gruppi di 4. Un rifiuto permanente di un solo evento (400, 404, 422…) lo salta e si riprova alla
  sincronizzazione dopo; 401, 403, 429 e gli errori di rete o del server fermano tutto.
- I `+` nei parametri (per esempio un `pageToken`) vanno codificati `%2B`, altrimenti Google li legge come spazi.

---

## 4. GitHub: versione nuova

`UpdateChecker` chiede `GET https://api.github.com/repos/omega-lzk/chalk/releases/latest` (senza cache, al massimo una
volta al giorno, errori ignorati). Il tag è `b<numero di build>` (lo crea `ipa.yml`), la versione ("0.1.0") è il primo
numero con punti nel titolo, le note sono il testo della release, il link è quello dell'IPA (o la pagina della release).
Se non c'è nessuna release (404) non succede niente. Le richieste senza accesso sono limitate da GitHub (60 l'ora per
indirizzo): una al giorno non le raggiunge.

---

## 5. Salvare le risposte grezze

Con la variabile d'ambiente `CLASSEVIVA_DUMP=1` ogni risposta dell'API delle app e del libretto web finisce nella cache
dell'app (`Library/Caches/ClasseViva/raw/`, con nomi come `agenda_all_20261031_20270831.json` e `w1-GET-…`). Sul Mac:

```bash
open --env CLASSEVIVA_DUMP=1 ~/Library/Developer/ClasseViva/ClasseViva.app
```

I file contengono dati personali: **non vanno mai nel repository**.
