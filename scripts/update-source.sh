#!/bin/bash
# Aggiunge una versione in cima a source.json (formato SideStore/AltStore) del repository pubblico omega-lzk/classeviva-app.
# Se il file non c'è lo crea. Una versione con lo stesso numero di build viene sostituita.
# Uso: scripts/update-source.sh <source.json> <versione> <build> <data AAAA-MM-GG> <byte> <sha256> <url IPA> [note]
# Serve jq.
set -euo pipefail

if [ $# -lt 7 ]; then
  echo "uso: $0 <source.json> <versione> <build> <data> <byte> <sha256> <url> [note]" >&2
  exit 2
fi

FILE="$1" VERSION="$2" BUILD="$3" DATE="$4" SIZE="$5" SHA="$6" URL="$7" NOTES="${8:-}"
REPO_RAW="https://raw.githubusercontent.com/omega-lzk/classeviva-app/main"

if [ ! -s "$FILE" ]; then
  jq -n --arg raw "$REPO_RAW" '{
    name: "ClasseViva",
    identifier: "me.eurus.newreg.source",
    sourceURL: ($raw + "/source.json"),
    apps: [{
      name: "ClasseViva",
      bundleIdentifier: "me.eurus.newreg",
      developerName: "Massimo Jan Conte",
      iconURL: ($raw + "/icon.png"),
      localizedDescription: "Registro ClasseViva per iPhone e iPad. App non ufficiale, non affiliata a Gruppo Spaggiari Parma.",
      versions: []
    }],
    news: []
  }' > "$FILE"
fi

TMP="$(mktemp)"
jq --arg version "$VERSION" --arg build "$BUILD" --arg date "$DATE" --argjson size "$SIZE" \
   --arg sha "$SHA" --arg url "$URL" --arg notes "$NOTES" '
  .apps[0].versions = ([{
      version: $version,
      buildVersion: $build,
      date: $date,
      localizedDescription: $notes,
      size: $size,
      sha256: $sha,
      downloadURL: $url,
      minOSVersion: "26.0"
    }] + ((.apps[0].versions // []) | map(select(.buildVersion != $build))))[:30]
' "$FILE" > "$TMP"
mv "$TMP" "$FILE"
echo "✓ $FILE: versione $VERSION ($BUILD)"
