# Chalk — note per Claude

App SwiftUI (macOS 26, iOS/iPadOS 26) di nome Chalk, per il registro ClasseViva, con il pacchetto locale `ClasseVivaKit`.
L'utente è uno studente che la distribuirà gratis ai compagni di scuola (progetto educativo, senza scopo di lucro).
Si parla in italiano.

## Regole fisse

- Risposte sempre in italiano. Riepilogo completo del progetto: `docs/riepilogo.md`; documentazione tecnica (architettura, API,
  classi, regole di calcolo, analisi): `docs/tecnica/`. Se cambi una regola o un'API, aggiorna anche quel file.
- Commit a nome di **Massimo Jan Conte <121957438+omega-lzk@users.noreply.github.com>** (`git config user.name/user.email`), **senza righe
  Co-Authored-By o Claude-Session** e senza attribuzione a Claude nei commit e nelle PR.
- **Nessun dato personale nel repository** (è pubblico): snapshot, PDF dell'orario, risposte grezze del server (`CLASSEVIVA_DUMP`), email personali.
  Nei test e nei commenti **niente nomi di docenti, né veri né inventati**: usa etichette come "DOCA".
- Il nome dell'app nell'interfaccia è **Chalk**; "ClasseViva" indica solo il registro. I nomi interni (progetto, moduli,
  Portachiavi, cartelle dei dati) restano quelli di prima. Bundle ID: `me.massimojanconte.chalk` su iOS, Mac e Android
  (widget `.widget`, App Group `group.me.massimojanconte.chalk`); fino alla release b94 su iOS e Mac era `me.eurus.newreg`.
- Si lavora su **rami e pull request**: `main` non si tocca direttamente; si unisce solo quando l'utente lo dice.
- Niente sottotitoli o testi superflui nell'interfaccia. Il tema scuro viene prima del chiaro.
- Le giustificazioni si gestiscono in Assenze; in Agenda c'è solo il pulsante Giustifica sulle singole assenze.

- **IPA: manda sempre il link DIRETTO all'artifact**, non la pagina del run:
  `https://github.com/omega-lzk/chalk/actions/runs/<run_id>/artifacts/<artifact_id>`
  (ricavalo con `gh api repos/omega-lzk/chalk/actions/runs/<run_id>/artifacts` oppure con `actions_list` → `list_workflow_run_artifacts`).
- **Mac per ora intatto**: le novità sono per iOS e iPadOS, dentro `#if os(iOS)`. Non cambiare comportamento o aspetto su Mac.
- Non leggere mai per intero `ClasseViva/DesignSystem/DesignSystem.swift` (~600 righe): cercaci dentro o leggi solo le righe che servono.
- Prima di dire "caricato", controlla che il push sia riuscito (`git status -sb` senza commit in sospeso).

## Compilare e verificare

- Sul Mac dell'utente ci sono Swift e Xcode: `swift test --package-path ClasseVivaKit`, `xcodebuild … -destination 'generic/platform=iOS Simulator'`
  e `scripts/build-app.sh`. Nelle sessioni cloud no: si verifica solo con la CI su GitHub (macOS).
- Le workflow partono da sole solo su `main`; sugli altri branch si lanciano a mano (`workflow_dispatch`):
  - `ipa.yml`: IPA non firmato, ~1 minuto. È anche il controllo più veloce che il codice iOS compili.
  - `ci.yml`: test di ClasseVivaKit, build macOS e iOS, autotest su iPhone simulato (~15 minuti). L'autotest è instabile:
    sui Mac virtuali il primo disegno supera a volte il limite di 1 secondo, anche su `main` e senza modifiche all'interfaccia.
  - Release: `ipa.yml` con "Pubblica" crea la release `b<run>` nelle Releases di questo repository (`docs/pubblicazione.md`);
    l'app controlla da lì le versioni nuove (`UpdateChecker`).
- I file nuovi in `ClasseViva/` entrano da soli nel progetto Xcode (gruppi sincronizzati con il file system).
- La logica testabile va in `ClasseVivaKit` (Swift Testing); il target dell'app non ha test.

## Com'è fatta l'app (punti utili)

- **Oggi / Domani (iOS e iPadOS)**: la prima sezione mostra Oggi nei giorni di scuola (anche dopo l'ultima ora), altrimenti
  il prossimo giorno di scuola. Menu a tendina tirando giù (↻ · giorno · ↻): al centro cambia giorno, ai lati ricarica.
  Si apre anche da metà pagina partendo dalla striscia in alto. Codice: `Features/Tomorrow/PullMenu.swift`,
  `ClasseVivaKit/.../Insights/SchoolDays.swift`, `PullMenuTracker.swift`. Spec e piano in `docs/superpowers/`.
- **Orario**: PDF della circolare "orari" più recente in bacheca (allegato "…Classi…"); la classe viene dal `classDesc`
  di agenda/lezioni dello studente ("3B INFORMATICA" → "3B"). Quindi ogni studente vede la sua classe.
- **Compiti assegnati**: stanno in `homeworks` (non in `agenda/all`), si trasformano in eventi AGHW nel giorno di scadenza e finiscono
  in Agenda e Oggi/Domani su iOS e iPadOS (`ClasseVivaClient.homework`, `HomeworkItem`).
- **Ore di assenza**: il numero mostrato è quello ufficiale della scheda Sintetica (`docs/sintetica-ore-assenza.md`); la ricostruzione
  dall'orario (`AbsenceStats`, `LegacyAbsenceCount`) è stata rimossa e si recupera dal commit `4e700a6`. In Assenze (iOS) i riquadri aprono l'elenco per tipo.
- **Google**: un solo token per Classroom e Calendar (`GoogleLoginOutcome`); Google Calendar solo su iOS e iPadOS.
- **Aggiornamenti**: all'apertura, al ritorno nell'app dopo più di 10 minuti, a mano; in background su iOS non prima di 2 ore
  (su Mac ogni 30 minuti).

## Accesso e CIE (deciso finora)

- L'accesso principale è con codice e password: l'API delle app (`/rest/v1`, token `Z-Auth-Token`) si ottiene solo così.
- La CIE oggi serve solo al **libretto web** (giustificazioni, API del sito `/rest/w1` con i cookie). La scheda
  "Accedi con CIE / Accesso genitore" in Assenze compare solo se con le credenziali da studente il libretto non funziona.
- Fare tutta l'app con la CIE è stato scartato: nessun modo noto per avere un token v1 da una sessione CIE, e la sessione
  del sito dura circa 90 minuti (niente background né Calendario).
- **Idea aperta**: "Accedi con CIE" come secondo metodo che serve a collegare l'account (ricavare il codice utente con
  `misc/whoami`/`card`, far impostare la password sul sito) e poi fare il login normale. Da verificare con un accesso vero
  prima di scrivere codice.

## Skill del progetto

- **ponytail** (plugin attivato in `.claude/settings.json`): la soluzione più semplice che funziona. Livelli:
  `/ponytail:ponytail lite|full|ultra`.
- **napkin** (`.claude/skills/napkin/`): a inizio sessione leggi e riordina `.claude/napkin.md`. Nelle sessioni cloud
  committalo insieme al resto, altrimenti si perde con il container.

## Model routing (chi cucina cosa)

- Ricerche, rinomine, boilerplate → subagent `code-searcher` (Haiku 5.5, low)
- Costruire una funzione già pianificata → subagent `implementer` (Sonnet 5.5, medium)
- Test → subagent `test-runner` (Sonnet 5.5, low)
- UI, accesso e pagamenti, bug difficili → questa sessione su Opus 5.5 (xhigh per accesso e pagamenti; max solo se bloccati)
- Piani e audit di sicurezza → questa sessione su Opus 5.5 (xhigh per i piani, max per gli audit)
- Revisione del codice → subagent `reviewer` (Opus 5.5, high). Mai rivedere con il modello che ha scritto il codice.
