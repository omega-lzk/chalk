# Pubblicare l'app per i compagni

Il repository `omega-lzk/classeviva-mac` è privato: i compagni non vedono né gli artifact né le release. Per loro c'è un
secondo repository, **pubblico**, che contiene solo gli IPA (nelle Releases) e il file `source.json` per SideStore e
AltStore. L'app legge lo stesso file per dire "Versione nuova disponibile" nelle Impostazioni.

## 1. Creare il repository pubblico (una volta)

1. Su GitHub: **New repository** → proprietario `omega-lzk`, nome `classeviva-app`, **Public**.
2. Spunta **Add a README file** (serve un branch `main` già esistente).
3. Niente altro: `source.json` e `icon.png` li aggiunge la workflow alla prima pubblicazione.

## 2. Creare il token (una volta, poi va rinnovato alla scadenza)

1. GitHub → **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.
2. **Resource owner:** `omega-lzk`. **Expiration:** quella che preferisci (es. 1 anno).
3. **Repository access:** *Only select repositories* → solo `omega-lzk/classeviva-app`.
4. **Permissions → Repository permissions → Contents: Read and write.** Nient'altro.
5. Copia il token.

## 3. Salvarlo come secret (una volta)

1. Nel repository **privato** `omega-lzk/classeviva-mac`: **Settings → Secrets and variables → Actions → New repository
   secret**.
2. Nome `RELEASE_TOKEN`, valore il token del punto 2.

Senza questo secret la pubblicazione si salta con un avviso: l'IPA si compila lo stesso e resta negli artifact.

## 4. Pubblicare una versione

1. **Actions → IPA → Run workflow**, scegli il branch.
2. Spunta **Pubblica per i compagni** e scrivi le **Note della versione** (cosa cambia, una riga).
3. Avvia. In circa un minuto:
   - nasce la release `b<numero del run>` in `omega-lzk/classeviva-app` con `ClasseViva.ipa`;
   - `source.json` riceve la nuova versione in cima;
   - entro un giorno l'app dei compagni mostra "Versione … disponibile" nelle Impostazioni.

Il numero di build dell'app è il numero del run (es. `Versione 0.1.0 (57)` in fondo alle Impostazioni). La versione
"0.1.0" si cambia in Xcode (`MARKETING_VERSION`).

## Per i compagni

- **Scaricare l'ultima versione:** `https://github.com/omega-lzk/classeviva-app/releases/latest`.
- **SideStore / AltStore:** aggiungi la fonte
  `https://raw.githubusercontent.com/omega-lzk/classeviva-app/main/source.json` per installare e aggiornare dall'app.
- **Segnala un problema:** Impostazioni → Segnala un problema → scrivi cosa è successo → Invia. Il testo non contiene
  nome, scuola, classe, voti né credenziali.
