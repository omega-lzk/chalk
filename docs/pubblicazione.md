# Pubblicare l'app per i compagni

Gli IPA si pubblicano nelle **Releases** di questo repository (`omega-lzk/chalk`), che è pubblico. Non servono token
né altri repository: la workflow usa quello che GitHub le dà in automatico. L'app legge l'ultima release per dire
"Versione … disponibile" nelle Impostazioni.

## Pubblicare una versione

1. **Actions → IPA → Run workflow**, scegli il ramo (di solito `main`).
2. Spunta **Pubblica una release su GitHub per i compagni** e scrivi le **Note della versione** (cosa cambia, una riga).
3. Avvia. In circa un minuto nasce la release `b<numero del run>` con `ClasseViva.ipa`.
4. Entro un giorno l'app dei compagni mostra "Versione … disponibile" nelle Impostazioni.

Senza la spunta l'IPA si compila lo stesso e resta negli artifact del run (30 giorni).

Il numero di build dell'app è il numero del run (es. `Versione 0.1.0 (57)` in fondo alle Impostazioni): l'app confronta
quel numero con quello del tag (`b57`). La versione "0.1.0" si cambia in Xcode (`MARKETING_VERSION`).

## Per i compagni

- **Scaricare l'ultima versione:** `https://github.com/omega-lzk/chalk/releases/latest`.
- **Segnala un problema:** Impostazioni → Segnala un problema → scrivi cosa è successo → Invia. Il testo non contiene
  nome, scuola, classe, voti né credenziali.
