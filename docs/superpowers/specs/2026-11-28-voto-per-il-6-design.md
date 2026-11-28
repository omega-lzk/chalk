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
- **Quando:** solo se la media vera della materia è **sotto 6** (insufficiente). Con media 6 o più nessuna riga: sparisce
  insieme all'anello che diventa verde. *(Aggiornato il 28/11: prima l'obiettivo era il prossimo intero sopra la media.)*
- **Obiettivo:** sempre il 6.
- **Calcolo:** il numero **minimo** `n` di voti uguali a peso pieno che portano la media almeno a 6, e il voto `x` che
  serve, con le stesse regole della media attuale (`weightFactor` in percentuale, voti "non fa media" esclusi).
  `x` arrotondato per eccesso al mezzo voto (7,3 → 7½) e non oltre 10. Poiché la media è sotto 6, `x` è sempre
  almeno 6; al crescere di `n` scende verso 6, quindi un `n` esiste sempre.
- **Testi:**
  - `n = 1`: `Per il 6 serve almeno 7½`
  - `n ≥ 2`: `Per il 6 servono due voti da 8½`, `Per il 6 servono quattro voti da 10` (numero in lettere fino a dieci,
    in cifre oltre)
  - media 6 o più, nessun voto che fa media: nessuna riga.
- **Formato voto:** stesso stile dei voti dell'app (7½ per 7,5; numeri interi senza decimali).

## Lasciato a chi costruisce

- Nome e firma della funzione in `ClasseVivaKit` (es. un'estensione accanto a `average` in `API/Models.swift` o un file
  in `Insights/`), purché riusi lo stesso calcolo dei pesi della media.
- Test: media sotto il 6, media appena sopra un intero, caso "due voti", caso nascosto, pesi diversi, voti "non fa media".
