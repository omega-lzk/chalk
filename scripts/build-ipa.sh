#!/bin/bash
# IPA per iPhone/iPad con firma ad-hoc, da installare con Sideloadly, SideStore o AltStore (che lo firmano con il tuo Apple ID).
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

# Firma ad-hoc con gli entitlements (App Group condiviso tra app e widget): SideStore, AltStore e Sideloadly
# rifirmano con l'Apple ID e leggono da qui quali gruppi servono. Prima il widget, poi l'app che lo contiene
# (senza --deep, che darebbe al widget gli entitlements dell'app).
APP="$OUT/ipa/Payload/ClasseViva.app"
APPEX="$APP/PlugIns/ClasseVivaWidget.appex"
[[ -d "$APPEX" ]] || { echo "::error::widget mancante nell'app ($APPEX)"; exit 1; }
codesign -f -s - --entitlements Config/ClasseVivaWidget.entitlements "$APPEX"
codesign -f -s - --entitlements Config/ClasseViva-iOS.entitlements "$APP"
for bundle in "$APPEX" "$APP"; do
  if ! codesign -d --entitlements - "$bundle" 2>&1 | grep -q "group.me.massimojanconte.chalk"; then
    echo "::error::App Group mancante negli entitlements di $(basename "$bundle")"
    exit 1
  fi
done
(cd "$OUT/ipa" && zip -qry ../ClasseViva.ipa Payload)
rm -rf "$OUT/ipa"
echo "✓ $OUT/ClasseViva.ipa ($(du -h "$OUT/ClasseViva.ipa" | cut -f1))"
