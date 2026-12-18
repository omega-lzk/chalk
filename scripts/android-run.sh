#!/bin/bash
# Compila l'app Android, la installa sull'emulatore (avviandolo se serve) e salva uno screenshot.
# Uso: scripts/android-run.sh [uscita.png]   (serve ~/Developer/Android/env.sh)
set -euo pipefail
source "$HOME/Developer/Android/env.sh"
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-/tmp/android-app.png}"
cd "$root/android"
gradle -p Android assembleDebug > "$HOME/Developer/Android/dl/build-last.log" 2>&1 || {
  sed 's/\x1b\[[0-9;]*m//g' "$HOME/Developer/Android/dl/build-last.log" | grep -E "\.swift:[0-9]+:[0-9]+: error: " | sed -E 's#.*/((Shared|Sources)/[A-Za-z/_]+\.swift:[0-9]+:[0-9]+): error: #\1 | #' | sort -u | head -30
  echo "BUILD FALLITA"; exit 1; }
if ! adb devices | grep -q emulator; then
  nohup emulator -avd chalk -no-snapshot -no-audio -no-boot-anim > "$HOME/Developer/Android/dl/emu.log" 2>&1 &
  for _ in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
fi
adb install -r .build/Android/app/outputs/apk/debug/app-debug.apk > /dev/null
adb logcat -c
adb shell am force-stop me.massimojanconte.chalk
adb shell am start -n me.massimojanconte.chalk/chalk.probe.MainActivity > /dev/null
sleep "${WAIT:-12}"
adb exec-out screencap -p > "$out"
adb logcat -d -s AndroidRuntime:E | head -8
echo "screenshot: $out"
