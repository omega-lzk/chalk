#!/bin/bash
# IPA non firmato per iPhone/iPad, da installare con Sideloadly o AltStore (che lo firmano con il tuo Apple ID).
# Serve Xcode. Uso: scripts/build-ipa.sh [cartella di uscita]   (predefinita: build)
# RUN_NUMBER diventa il numero di build (CFBundleVersion), SHORT_SHA il commit mostrato in "Segnala un problema".
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build}"
ARCHIVE="$OUT/ClasseViva.xcarchive"
rm -rf "$ARCHIVE" "$OUT/ipa" "$OUT/ClasseViva.ipa"
mkdir -p "$OUT"

xcodebuild -quiet -project ClasseViva.xcodeproj -scheme ClasseViva -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  CURRENT_PROJECT_VERSION="${RUN_NUMBER:-1}" CV_COMMIT="${SHORT_SHA:-dev}"

# Un IPA è uno zip con l'app dentro Payload/.
mkdir -p "$OUT/ipa/Payload"
cp -R "$ARCHIVE/Products/Applications/ClasseViva.app" "$OUT/ipa/Payload/"
(cd "$OUT/ipa" && zip -qry ../ClasseViva.ipa Payload)
rm -rf "$OUT/ipa"
echo "✓ $OUT/ClasseViva.ipa ($(du -h "$OUT/ClasseViva.ipa" | cut -f1))"
