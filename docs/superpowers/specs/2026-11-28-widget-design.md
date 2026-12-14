# Widget Oggi/Domani — design

Data: 28 novembre 2026 · Piattaforme: iPhone e iPad (Mac invariato)

## Perché

La domanda più frequente è "che ore ho adesso / domani, e c'è una verifica?". Aprire l'app per saperlo è un passaggio in
più: un widget sulla Home e sulla schermata di blocco risponde con un'occhiata.

## Obiettivi / non obiettivi

- **Obiettivo:** le prossime ore del giorno giusto (Oggi o il prossimo giorno di scuola) e le verifiche di quel giorno.
- **Non obiettivi:** consegne di Classroom, annotazioni, voti, assenze; widget configurabili (scelta del giorno);
  aggiornamento dei dati dal widget (li scarica solo l'app); widget su Mac.
- **Anti-obiettivo:** testi superflui, sottotitoli, date per esteso.

## Taglie e contenuto

| Taglia | Dove | Contenuto |
|---|---|---|
| Piccolo (`systemSmall`) | Home | Titolo, fino a 4 ore (ora, inizio, materia nel suo colore, ✎ se c'è verifica). Senza ore: le verifiche. |
| Medio (`systemMedium`) | Home | Titolo; a sinistra fino a 4 ore; a destra le verifiche (materia e testo), o le ore dalla 5ª in poi se non ce ne sono. |
| Rettangolare (`accessoryRectangular`) | Schermata di blocco | Titolo con ✎ (e il numero se più di una), le prossime 2 ore. Colori decisi dal sistema. |

- Sfondo di sistema (`.containerBackground(.background, for: .widget)`).
- Colori delle materie dalla stessa tavolozza dell'app (`SubjectPalette` in ClasseVivaKit), **variante scura per prima**:
  la chiara solo con il tema chiaro.
- L'ora in corso ha la materia in grassetto. Il simbolo della verifica è la matita di SF Symbols (`pencil`), nel colore
  delle verifiche.
- Senza dati (mai aperta l'app, dopo il logout, senza contenitore condiviso): icona dell'app e "Apri ClasseViva".
- Dati più vecchi di 2 giorni: icona discreta (`arrow.triangle.2.circlepath`, grigio terziario) accanto al titolo.

## Quale giorno

- Giorno di scuola, **prima della fine dell'ultima ora** → **Oggi**, dalle ore in corso (quelle finite spariscono).
- **Dopo l'ultima ora**, o giorno senza scuola → **prossimo giorno di scuola** dalla 1ª ora, con il titolo "Domani" se
  è domani, altrimenti il nome del giorno ("Lunedì").
- Se l'orario non dice quando finisce l'ultima ora (orario mancante), Oggi vale fino alle 14:00.
- Giorni di scuola: quelli dell'orario (`SchoolDays`), lun–ven se manca. Ore: `DayLessons` con le firme del giorno e
  `timetable.slots(on:)` per le ore non firmate (senza ore di sostegno). Verifiche: agenda, categoria `.test`; la ✎ va
  sulle ore della materia della verifica, come in `ScheduleCard` della pagina Oggi.

## Architettura

- **ClasseVivaKit**
  - `Insights/WidgetFeed.swift`: `WidgetFeed`, `WidgetDay`, `WidgetLesson`, `WidgetTest` (Codable).
    `build(snapshot:resolver:now:calendar:)` prepara oggi (se è giorno di scuola) e i prossimi 6 giorni di scuola;
    `focus(at:)` sceglie giorno e ore da mostrare; `timelineDates(after:)` dà i momenti in cui il widget cambia;
    `isStale(at:)`. `WidgetFeedWriter` (actor) prepara e salva fuori dal thread principale.
  - `Persistence/SharedContainer.swift`: App Group trovato a runtime, nell'ordine
    1. `ALTAppGroups` nell'Info.plist, il primo che inizia per `group.me.massimojanconte.chalk` (SideStore/AltStore);
    2. gruppi negli entitlements di `embedded.mobileprovision`;
    3. `group.me.massimojanconte.chalk`.
    Vale il primo per cui `containerURL` non è nil. `WidgetFeedStore` scrive `<gruppo>/widget.json` con
    `.completeFileProtectionUntilFirstUserAuthentication` (il widget legge anche a telefono bloccato); senza gruppo non fa niente.
  - `Insights/SubjectPalette.swift`: colori delle materie e delle verifiche come RGB. `Palette` dell'app li usa invariati.
- **App (solo iOS, `#if os(iOS)`)**: dopo ogni salvataggio dello snapshot (refresh, Classroom…) e dopo il caricamento
  della cache all'avvio salva il feed e chiama `WidgetCenter.shared.reloadAllTimelines()`; al logout lo cancella.
  Mai in demo né nell'autotest.
- **Estensione `ClasseVivaWidget/`** (cartella in radice, gruppo sincronizzato): `WidgetBundle`, `TimelineProvider`
  statico con un'entrata a ogni inizio e fine ora di oggi e domani (quindi anche alla fine dell'ultima ora) e a mezzanotte,
  politica `.atEnd`; senza dati ricarica dopo 6 ore (ma l'app la sveglia appena salva).
- **Progetto**: target `ClasseVivaWidget` (app extension, solo iOS: `SDKROOT = iphoneos`, `TARGETED_DEVICE_FAMILY = 1,2`,
  bundle id `me.massimojanconte.chalk.widget`, `Config/ClasseVivaWidget-Info.plist`, `Config/ClasseVivaWidget.entitlements`).
  Nel target dell'app: fase "Embed Foundation Extensions" e dipendenza dal widget con `platformFilter = ios`, così la
  build per Mac non lo tocca; `CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]` = `Config/ClasseViva-iOS.entitlements`.
- **IPA** (`scripts/build-ipa.sh`): dopo l'archivio, firma ad-hoc con gli entitlements prima del widget e poi dell'app
  (senza `--deep`), e fallisce se il widget o l'App Group mancano. Chi installa con SideStore/AltStore/Sideloadly
  rifirma con il proprio Apple ID: il gruppo prende un nome diverso, che l'app trova a runtime.

## Test (Swift Testing, ClasseVivaKit)

- `build`: venerdì → lunedì, solo verifiche (non i compiti), ✎ sull'ora giusta; nel weekend si parte dal lunedì.
- `focus`: prima e dopo l'ultima ora (anche al minuto), ora in corso, weekend (sabato "Lunedì", domenica "Domani"),
  dati troppo vecchi → nil.
- `timelineDates`, andata e ritorno in JSON, stabilità della tavolozza.
- `SharedContainer`: gruppo da un Info.plist finto (`ALTAppGroups`) e da un profilo di provisioning finto.

## Rischi

- Il pbxproj è scritto a mano: la verifica vera è la CI (`ipa.yml`, `ci.yml`).
- Con un Apple ID gratuito gli App Group contano tra i limiti dell'account; se il gruppo non c'è il widget mostra
  "Apri ClasseViva" e l'app funziona come prima.
