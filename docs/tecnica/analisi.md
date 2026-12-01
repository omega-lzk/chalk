# Analisi del lavoro

Fotografia del progetto all'inizio di dicembre 2026, alla vigilia del primo release per gli studenti. È una lettura del
codice, dei test e della storia del repository, non un collaudo: dove una cosa non è stata provata con un account vero lo
dico.

## 1. In breve

Chalk è un client non ufficiale del registro ClasseViva per iPhone, iPad e Mac, scritto in Swift e SwiftUI da una sola
persona in pochi mesi. Fa quello che fa il registro (agenda, compiti, voti, assenze, bacheca, note, pagelle) e aggiunge
quello che il registro non fa: una pagina Oggi/Domani, un widget, notifiche, l'orario letto dai PDF della scuola, la
sincronizzazione con Calendario e Google Calendar, le giustificazioni dal libretto web.

| Misura | Valore |
|---|---|
| Codice dell'app | 26 file, circa 7400 righe |
| Pacchetto `ClasseVivaKit` | 44 file, circa 5900 righe |
| Widget | 3 file, circa 350 righe |
| Test | 242 test in 34 suite, circa 3100 righe (più di metà del codice del pacchetto) |
| Commit | circa 175, 11 pull request |
| Server propri | nessuno: tutto gira sul dispositivo |
| Dipendenze esterne | nessuna (solo framework di Apple) |

## 2. Cosa funziona e quanto è provato

La base è solida su ciò che si può provare senza rete: le regole di calcolo, il piano di sincronizzazione, le notifiche,
la lettura dell'orario e il controllo versione hanno test dedicati. Molte funzioni sono state provate dall'autore
sul telefono con il proprio account, in particolare la pagina Oggi/Domani, l'agenda, i compiti assegnati, gli elenchi
delle assenze e il pulsante per giustificare.

Secondo `docs/riepilogo.md` **non sono ancora state verificate con un account vero**:

- presa visione e adesione in Bacheca (controllare poi sul sito che risultino confermate);
- apertura e lettura delle note, e le pagelle;
- accesso al libretto con CIE e con l'account genitore, e l'ora di uscita presa dalla giustificazione;
- il confronto della media generale con quella di ClasseViva;
- Google Classroom, Google Calendar (creazione dei calendari, seconda sincronizzazione senza doppioni, cambio di posto,
  uscita con rimozione) e i nomi esatti dei permessi in Google Cloud;
- il widget installato con SideStore (App Group rinominato) e l'aggiornamento al cambio d'ora;
- **il controllo versione con una release vera**: finché non esiste la prima release non può mostrare niente, e non è mai
  stato eseguito insieme alla pubblicazione.

## 3. Punti di forza

- **Logica separata dall'interfaccia.** Il pacchetto non conosce SwiftUI. Le regole sono funzioni pure e si provano
  senza rete: pianificazione dei calendari, notifiche, ore del giorno, abbinamento della classe all'orario, esito di un
  accesso a Google.
- **Dati incerti trattati con cautela.** L'API non è documentata, quindi i campi sono opzionali, la decodifica è tollerante
  (booleani come 0/1/stringhe, elementi malformati scartati uno per uno, cache vecchie ancora leggibili) e una richiesta
  facoltativa che fallisce non butta via i dati di prima. L'app non mostra mai un numero inventato: le ore ufficiali sono
  "non disponibili" se la pagina non risponde, e le ore ricostruite sono state tolte perché non si potevano garantire.
- **Mai a caso sulla classe.** L'orario sbagliato è il rischio peggiore: se la classe non si abbina con certezza, l'app
  lo dice e fa scegliere.
- **Sincronizzazione senza database.** Gli eventi si riconoscono da un segno scritto dentro l'evento stesso (URL su
  Apple, proprietà private su Google), quindi funziona dopo una reinstallazione e su più dispositivi, e non tocca mai
  eventi di altri.
- **Privacy per costruzione.** Nessun server, credenziali nel Portachiavi, cookie del libretto solo in memoria, log
  ripuliti prima di essere scritti, e una segnalazione dei problemi che non parte da sola e non contiene dati personali
  (con un test che lo controlla).
- **Account Google trattato con cura.** Un solo token per due funzioni, con regole esplicite: stesso account, niente
  scollegamenti di nascosto, un rinnovo vecchio non cancella un accesso nuovo.

## 4. Limiti noti e rischi

### Dipendenza dall'API di ClasseViva

È il rischio principale. Tutto poggia su un'API **non ufficiale**: intestazioni, chiave e User-Agent copiati dall'app
Android (`APIConstants`), indirizzi e formati ricostruiti. Spaggiari può cambiarli senza avviso e una parte dell'app
smetterebbe di funzionare. C'è un solo posto da aggiornare per le intestazioni, ma i formati sono sparsi nei modelli.
Anche l'uso del nome e dell'API di un servizio altrui, pur senza scopo di lucro, è una questione da tenere presente:
"ClasseViva" è un marchio di Spaggiari e l'app lo dice chiaramente di non essere ufficiale.

### Parti basate su euristiche

| Cosa | Rischio |
|---|---|
| Categoria di un evento dall'elenco di parole nel testo | Una verifica senza le parole giuste finisce tra le annotazioni, un'annotazione con "pag" tra i compiti |
| Materia di un'annotazione da docente e orario | Con un docente con più materie e un testo ambiguo può sbagliare (vince la più ore) |
| Orario dal PDF di Index Education | Dipende dal formato dell'esportazione e dal modo in cui la scuola lo pubblica; funziona sulle classi viste, non c'è garanzia per altre scuole |
| Monte ore e limite fissi (1056/264, 1024/256) | Corretti per la scuola di partenza, **sbagliati altrove**: non c'è modo di cambiarli |
| Compiti da `homeworks` | Si usano solo testo, materia, docente e scadenza; non lo stato "fatto", l'ora né i messaggi |

### Accesso e sessioni

- Il token dura circa 90 minuti e non c'è un refresh token: si rifà il login con la password tenuta nel Portachiavi.
- Il libretto web funziona con la password solo per account abilitati (genitori e maggiorenni). Per gli altri serve la
  CIE (la sessione dura circa 90 minuti e non si rinnova da sola) o un account genitore.
- Con un account genitore l'app funziona ma il totale ufficiale delle ore di assenza non si legge.

### Distribuzione

- L'IPA non è firmato: si installa con SideStore, AltStore o Sideloadly, e con un Apple ID gratuito **scade dopo 7
  giorni**. Non c'è App Store né TestFlight. Richiede iOS/iPadOS 26.
- Il controllo versione legge le release di GitHub senza accesso: 60 richieste l'ora per indirizzo, e l'app ne fa una al
  giorno. Confronta solo il numero di build.
- Google Classroom e Calendar richiedono che **ogni studente crei un proprio progetto Google Cloud** e un Client ID: è
  la barriera più alta per chi non è pratico, e per questo sono facoltativi.

### Parità fra le piattaforme

Il Mac è rimasto indietro di proposito: non ha il menu a tendina, il widget, le notifiche, il registro di diagnostica, il
controllo versione né Google Calendar. Non si distribuisce un Mac pronto: si compila dal codice.

## 5. Debito tecnico

In ordine di quanto conviene affrontarlo.

1. **`AppState` è troppo grande** (circa 1660 righe, un solo `@Observable`). Tiene ciclo di vita, aggiornamento, Google,
   libretto, calendari, notifiche e preferenze. Funziona e si legge, ma ogni modifica rischia di toccare altro. Candidati
   naturali a diventare oggetti a parte: l'accesso a Google, il libretto web (CIE e genitore), la sincronizzazione del
   calendario.
2. **Un errore su una richiesta obbligatoria ferma tutto l'aggiornamento.** Agenda, voti, assenze, bacheca e periodi fanno
   fallire `refresh()` se una sola non risponde. Una politica "aggiorna quello che si può" darebbe più dati utili.
3. **Codice conservato ma non più usato.** `AbsenceStats` (di cui l'app usa solo `limitRatio`) e `LegacyAbsenceCount`
   restano con i loro test per non perdere le regole: sono il pezzo più complesso del pacchetto e non servono a niente
   nell'interfaccia. O si cancellano o si documenta perché restano.
4. **Compilazione condizionale diffusa** (circa 100 `#if os(...)` nell'app): è il prezzo di tenere il Mac fermo. Se il Mac
   dovesse allinearsi, molti sparirebbero.
5. **Duplicazioni nell'interfaccia**: `ClassroomSetupCard` e `GoogleCalendarLoginCard` sono quasi la stessa scheda, una
   per il Mac e una per iOS.
6. **`try!` e simili**: pochi (4 nel pacchetto: espressioni regolari fisse e dati demo), accettabili, ma un errore
   lì chiuderebbe l'app.
7. **Niente test del target dell'app.** Tutto ciò che sta nelle viste e in `AppState` è coperto solo dall'autotest della
   CI, che misura i blocchi dell'interfaccia e non la correttezza.
8. **Stringhe in italiano scritte nel codice**, senza localizzazione. Va bene per l'uso previsto.
9. **Nomi interni** (progetto, moduli, Bundle ID `me.eurus.newreg`) restano quelli di prima del nome Chalk. Cambiarli ora
   non dà vantaggi agli utenti e costerebbe il Client ID di Google, l'App Group e i dati salvati.

### La CI

- I test e le build passano. L'**autotest su iPhone simulato è instabile**: sui Mac virtuali senza grafica il primo disegno
  di una schermata supera a volte il limite di 1 secondo (ha fallito anche su `main`, senza modifiche all'interfaccia),
  e la build risulta rossa. Va reso meno rigido sul primo disegno o misurato in altro modo.
- L'IPA si costruisce in circa un minuto; la prima release dalle Actions non è ancora stata fatta.

## 6. Sicurezza e privacy: cosa ho guardato

Letti `KeychainStore`, `LibrettoWebClient`, `GoogleOAuth`, `Redactor`, `DiagnosticReport` e le viste di accesso.

**Bene**
- Credenziali, sessione CIE, account genitore e token Google nel Portachiavi (accesso dopo il primo sblocco).
- Cookie del libretto in una sessione effimera, in memoria; il `WKWebView` della CIE non è persistente.
- PKCE per Google, `state` verificato, schema di ritorno legato al Client ID.
- Log ripuliti prima di ogni scrittura; la segnalazione dei problemi non invia niente da sola e non prende nome, scuola,
  classe, voti né ID dallo snapshot.
- Nessuna analisi dell'uso, nessuna chiamata a servizi di terzi oltre ai tre dichiarati nel README.
- Nel repository non risultano segreti né dati personali nei file attuali; nella cronologia ho cercato file sensibili
  (snapshot, PDF d'orario, IPA, cookie) senza trovarne.

**Da sapere o da valutare**
- Il **Client ID e il client secret di Google** stanno in `UserDefaults` (`@AppStorage`), non nel Portachiavi. Per le app
  installate il secret non è riservato, ma resta un valore dell'utente in chiaro sul dispositivo.
- La **chiave dello sviluppatore** di ClasseViva è nel codice (è quella pubblica dell'app Android).
- `CLASSEVIVA_DUMP=1` scrive le risposte grezze, con dati personali, nella cache: serve solo a chi sviluppa, ma i file
  non vanno mai nel repository.
- Il registro di diagnostica su iOS è protetto "fino al primo sblocco", leggibile a telefono bloccato (serve
  all'aggiornamento in background).
- Nei riferimenti interni di una vecchia pull request (la #2) restano commit antecedenti a una riscrittura della
  cronologia, con righe di attribuzione e l'email personale (sostituita nel resto della storia). Si possono togliere solo
  chiedendo all'assistenza di GitHub.

## 7. Prima del primo release: cosa farei

1. Fare **una release di prova** dalle Actions (con "Pubblica") e controllare che un'app con una build più vecchia mostri
   "Versione … disponibile" e che il link scarichi l'IPA.
2. Provare con un account vero le funzioni non ancora verificate (sezione 2), almeno Bacheca (presa visione), Note e
   Pagelle, e leggere cosa serve davvero agli studenti di altre classi: orario e monte ore sono i punti più legati alla
   scuola di partenza.
3. Rendere affidabile l'autotest della CI, o toglierlo dai controlli obbligatori, perché una CI rossa a ogni push
   nasconde i problemi veri.
4. Decidere se il monte ore diventa un'impostazione (per scuola e per chi esce da religione) o se resta fisso e dichiarato.
5. Valutare un aggiornamento parziale (punto 2 del debito) e, quando c'è tempo, spezzare `AppState`.
6. Tenere a portata di mano la procedura per quando Spaggiari cambia l'API: `CLASSEVIVA_DUMP=1`, le note in
   [`api-classeviva.md`](api-classeviva.md) e i test come rete di sicurezza.
