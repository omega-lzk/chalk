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

## Android (APK)

L'APK si firma con una chiave tenuta fuori dal repository (`~/Developer/Android/keys/`, con una copia di sicurezza: se si
perde, tutti devono reinstallare l'app). Nelle impostazioni del repository servono:

- secret `ANDROID_KEYSTORE_BASE64`: il keystore in base64 (`base64 -i chalk-release.keystore | gh secret set ANDROID_KEYSTORE_BASE64`);
- secret `ANDROID_KEYSTORE_PASSWORD`: la password (store e chiave hanno la stessa, alias `chalk`);
- variabile `ANDROID_CERT_SHA256` (facoltativa): l'impronta SHA-256 del certificato; se c'è e il file è firmato con un'altra chiave, la workflow fallisce.

Per pubblicare: **Actions → Android app → Run workflow**, spunta la pubblicazione e scrivi il **tag della release** (es. `b57`,
lo stesso della release iOS). Il numero di build dell'APK diventa quello del tag, così "Versione disponibile" funziona come su
iOS, e `Chalk.apk` viene allegato a quella release (la crea se non esiste). Senza i secret la workflow firma con la chiave di
debug e rifiuta di pubblicare.

Nelle note della release Android scrivi il link alla guida per i tester: `docs/test-android.md` (cosa provare, limiti noti, come segnalare).
