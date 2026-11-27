#!/bin/bash
# IPA non firmato per iPhone/iPad, da installare con Sideloadly o AltStore (che lo firmano con il tuo Apple ID).
# Serve Xcode. Uso: scripts/build-ipa.sh [cartella di uscita]   (predefinita: build)
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build}"
ARCHIVE="$OUT/ClasseViva.xcarchive"
rm -rf "$ARCHIVE" "$OUT/ipa" "$OUT/ClasseViva.ipa"
mkdir -p "$OUT"

xcodebuild -quiet -project ClasseViva.xcodeproj -scheme ClasseViva -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# Un IPA è uno zip con l'app dentro Payload/.
mkdir -p "$OUT/ipa/Payload"
cp -R "$ARCHIVE/Products/Applications/ClasseViva.app" "$OUT/ipa/Payload/"
(cd "$OUT/ipa" && zip -qry ../ClasseViva.ipa Payload)
rm -rf "$OUT/ipa"
echo "✓ $OUT/ClasseViva.ipa ($(du -h "$OUT/ClasseViva.ipa" | cut -f1))"
