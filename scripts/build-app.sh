#!/bin/zsh
# Compila ClasseViva.app senza Xcode (bastano i Command Line Tools) e la firma ad-hoc.
# Uso: scripts/build-app.sh [--open]
set -euo pipefail

ROOT=${0:A:h:h}
# Fuori da Documenti: se la cartella è sincronizzata con iCloud Drive, File Provider
# aggiunge attributi estesi al bundle e codesign fallisce ("detritus not allowed").
OUT="${CLASSEVIVA_BUILD_DIR:-$HOME/Library/Developer/ClasseViva}"
APP="$OUT/ClasseViva.app"
BUNDLE_ID="me.massimojanconte.chalk"
VERSION="0.1.0"

cd "$ROOT"
swift build -c release --product ClasseViva
BIN="$(swift build -c release --show-bin-path)/ClasseViva"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClasseViva"

# Info.plist con le variabili di Xcode sostituite.
sed -e "s/\$(EXECUTABLE_NAME)/ClasseViva/" \
    -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$BUNDLE_ID/" \
    -e "s/\$(PRODUCT_NAME)/ClasseViva/" \
    -e "s/\$(MARKETING_VERSION)/$VERSION/" \
    -e "s/\$(CURRENT_PROJECT_VERSION)/1/" \
    -e "s/\$(MACOSX_DEPLOYMENT_TARGET)/26.0/" \
    Config/Info.plist > "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"

# Senza actool (solo in Xcode) l'icona si costruisce con iconutil.
ICONSET="$OUT/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
cp ClasseViva/Assets.xcassets/AppIcon.appiconset/*.png "$ICONSET/"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

xattr -cr "$APP"
codesign --force --sign - --entitlements Config/ClasseViva.entitlements --options runtime "$APP"
echo "✓ $APP"

if [[ "${1:-}" == "--open" ]]; then open "$APP"; fi
