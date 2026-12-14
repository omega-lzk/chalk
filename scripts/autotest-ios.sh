#!/bin/bash
# Autotest sul simulatore iPhone: avvia l'app con -autotest (dati demo di un anno, salvataggio e Calendario
# veri), aspetta il resoconto e fallisce se l'interfaccia si è bloccata più di un secondo.
# Uso: scripts/autotest-ios.sh   (dopo aver compilato per il simulatore in build/DD)
set -uo pipefail
cd "$(dirname "$0")/.."

DD="${DERIVED_DATA:-build/DD}"
APP="$DD/Build/Products/Debug-iphonesimulator/ClasseViva.app"
BUNDLE_ID="me.massimojanconte.chalk"
LOG="build/autotest.txt"
[[ -d "$APP" ]] || { echo "app iOS non compilata ($APP)"; exit 1; }

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys, re
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    if "iOS" not in runtime: continue
    v = [int(x) for x in re.findall(r"\d+", runtime.split("iOS")[-1])]
    for d in items:
        if "iPhone" in d["name"] and (best is None or v > best[0]): best = (v, d["udid"])
print(best[1] if best else "")')
[[ -n "$UDID" ]] || { echo "nessun simulatore iPhone"; exit 1; }
echo "▸ simulatore $UDID"

xcrun simctl boot "$UDID" 2>/dev/null
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$APP"
# Accesso al Calendario già concesso, come se l'utente avesse premuto "Consenti".
xcrun simctl privacy "$UDID" grant calendar "$BUNDLE_ID" || echo "permesso Calendario non concesso"

mkdir -p build
rm -f "$LOG"
xcrun simctl launch --terminate-running-process --stdout="$PWD/$LOG" --stderr="$PWD/build/autotest-err.txt" \
  "$UDID" "$BUNDLE_ID" -autotest >/dev/null

for _ in $(seq 1 120); do
  grep -q "AUTOTEST FINE" "$LOG" 2>/dev/null && break
  sleep 1
done
cat "$LOG" 2>/dev/null
xcrun simctl shutdown "$UDID" 2>/dev/null

if ! grep -q "AUTOTEST FINE" "$LOG" 2>/dev/null; then
  echo "::error::Autotest senza resoconto: l'app si è bloccata o chiusa prima della fine"
  tail -20 build/autotest-err.txt 2>/dev/null
  exit 1
fi
if grep -q "AUTOTEST FALLITO" "$LOG"; then
  echo "::error::Autotest fallito: interfaccia bloccata (dettagli sopra)"
  exit 1
fi
echo "✓ autotest superato"
