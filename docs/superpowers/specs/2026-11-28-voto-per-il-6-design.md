# "Per il 6 serve almeno…" — design breve

Data: 28 novembre 2026 · Piattaforme: iPhone e iPad (Mac invariato)

## Perché

L'app ora è per i compagni, non solo per chi l'ha scritta. Nella pagina di una materia si vuole sapere, a colpo d'occhio,
quanto serve alla prossima verifica per raggiungere il voto successivo. Deve essere un dato discreto, non invasivo.

## Obiettivi / non obiettivi

- **Obiettivo:** una riga piccola e grigia in fondo alla pagina della materia, sotto l'elenco dei voti.
- **Non obiettivi:** simulatore di voti ipotetici; dato nella lista delle materie; modifiche su Mac.
- **Anti-obiettivo:** un riquadro o un testo vistoso che compete con la media e il grafico.

## Approcci considerati

1. **Calcolo in `ClasseVivaKit` + riga nella vista** — scelto. Testabile con Swift Testing e riusabile per il porting
   Android.
2. Calcolo dentro la vista SwiftUI — scartato: non testabile, da riscrivere su Android.
3. Dato nella lista delle materie accanto all'anello — scartato: troppo affollato.
4. Simulatore interattivo — rimandato: solo se i compagni lo chiedono.

## Design

- **Dove:** `SubjectDetail` in `ClasseViva/Features/Grades/GradesView.swift`, in fondo, dopo la card dei voti.
  Testo piccolo (`.footnote`), colore secondario, centrato, senza card. Solo dentro `#if os(iOS)`.
- **Obiettivo:** il primo intero strettamente sopra la media vera (5,40 → 6; 6,8 → 7; 6,0 → 7).
  Si usa la media vera, non quella arrotondata dell'anello: "Per il 6" sparisce solo quando l'anello diventa verde.
- **Calcolo:** il voto `x` a peso pieno tale che la nuova media della materia raggiunga l'obiettivo, con le stesse regole
  della media attuale (`weightFactor` in percentuale, voti "non fa media" esclusi). Arrotondato per eccesso al mezzo voto
  (7,3 → 7½). Poiché l'obiettivo è sopra la media, il voto richiesto è sempre almeno pari all'obiettivo.
- **Testi:**
  - un voto basta: `Per il 6 serve almeno 7½`
  - serve più di 10: `Per il 6 servono due voti da 8` (due voti uguali a peso pieno, arrotondati al mezzo voto)
  - neanche due 10 bastano, nessun voto che fa media, materia esclusa (Religione), obiettivo oltre 10: nessuna riga.
- **Formato voto:** stesso stile dei voti dell'app (7½ per 7,5; numeri interi senza decimali).

## Lasciato a chi costruisce

- Nome e firma della funzione in `ClasseVivaKit` (es. un'estensione accanto a `average` in `API/Models.swift` o un file
  in `Insights/`), purché riusi lo stesso calcolo dei pesi della media.
- Test: media sotto il 6, media appena sopra un intero, caso "due voti", caso nascosto, pesi diversi, voti "non fa media".
