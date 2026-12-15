#!/bin/bash
# Screenshot dell'app in modalità demo (dati inventati) su iPhone, iPad e Mac.
# Usato dalla CI; funziona anche in locale su un Mac con Xcode e i simulatori iOS.
# Uso: scripts/screenshots.sh [cartella di uscita]   (predefinita: build/screenshots)
set -uo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/screenshots}"
DD="${DERIVED_DATA:-build/DD}"
BUNDLE_ID="me.massimojanconte.chalk"
SECTIONS=(tomorrow agenda homework grades absences notes documents noticeboard)
mkdir -p "$OUT"

# Il simulatore più recente il cui nome contiene $1 ("iPhone", "iPad").
simulator() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys, re
want = sys.argv[1]
devices = json.load(sys.stdin)["devices"]
def version(runtime):
    return [int(x) for x in re.findall(r"\d+", runtime.split("iOS")[-1])]
best = None
for runtime, items in devices.items():
    if "iOS" not in runtime: continue
    for d in items:
        if want in d["name"] and (best is None or version(runtime) > best[0]):
            best = (version(runtime), d["udid"], d["name"])
if best: print(best[1])
' "$1"
}

shoot_ios() {
  local kind="$1" prefix="$2" appearance="${3:-light}" udid
  udid="$(simulator "$kind")"
  if [[ -z "$udid" ]]; then echo "nessun simulatore $kind"; return; fi
  echo "▸ $kind: $udid"
  xcrun simctl boot "$udid" 2>/dev/null
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --wifiBars 3 --cellularBars 4 2>/dev/null
  xcrun simctl ui "$udid" appearance "$appearance" 2>/dev/null
  xcrun simctl install "$udid" "$DD/Build/Products/Debug-iphonesimulator/ClasseViva.app"
  # Il primo avvio è lento (e il sistema mostra i suoi avvisi): uno a vuoto.
  xcrun simctl launch "$udid" "$BUNDLE_ID" -demo >/dev/null
  sleep 15
  for section in "${SECTIONS[@]}"; do
    xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -demo -section "$section" >/dev/null
    sleep 6
    xcrun simctl io "$udid" screenshot "$OUT/$prefix-$section.png" >/dev/null 2>&1
  done
  xcrun simctl shutdown "$udid"
}

# Sul Mac è l'app a salvare la propria finestra (vedi WindowSnapshot.swift): la scrive nel suo
# contenitore sandbox, da cui la si copia.
shoot_mac() {
  local prefix="${1:-mac}" extra=()
  [[ "$prefix" == *dark* ]] && extra=(-dark)
  local app="$DD/Build/Products/Debug/ClasseViva.app"
  [[ -d "$app" ]] || { echo "app Mac non compilata"; return; }
  echo "▸ $prefix"
  for section in "${SECTIONS[@]}"; do
    # Avviata direttamente (non con `open`) per vedere nel log dove scrive l'immagine.
    "$app/Contents/MacOS/ClasseViva" -demo -section "$section" -snapshot "snapshot-$section.png" ${extra[@]+"${extra[@]}"} &
    local pid=$!
    for _ in $(seq 1 30); do kill -0 $pid 2>/dev/null || break; sleep 1; done
    kill $pid 2>/dev/null
    # Con la sandbox finisce nel contenitore dell'app, senza in ~/Library/Caches.
    local file
    file=$(ls -t "$HOME/Library/Containers/$BUNDLE_ID/Data/Library/Caches/snapshot-$section.png" \
                 "$HOME/Library/Caches/snapshot-$section.png" 2>/dev/null | head -1)
    if [[ -n "$file" ]]; then mv "$file" "$OUT/$prefix-$section.png"; else echo "manca $prefix-$section"; fi
  done
}

if [[ -d "$DD/Build/Products/Debug-iphonesimulator/ClasseViva.app" ]]; then
  # Prima la modalità scura: è il tema principale.
  shoot_ios iPhone iphone-dark dark
  shoot_ios iPad ipad-dark dark
  shoot_ios iPhone iphone
  shoot_ios iPad ipad
else
  echo "app iOS non compilata"
fi
shoot_mac mac-dark
shoot_mac mac
ls -1 "$OUT"
