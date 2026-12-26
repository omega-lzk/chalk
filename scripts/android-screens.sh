#!/bin/bash
# Percorre le schede dell'app sull'emulatore (già acceso e con l'app installata) e salva uno screenshot per ciascuna
# in <cartella> (predefinita /tmp/chalk-screens). Le coordinate sono per uno schermo da 1080x2400 (Pixel 6).
set -euo pipefail
source "$HOME/Developer/Android/env.sh"
out="${1:-/tmp/chalk-screens}"
mkdir -p "$out"
adb shell am force-stop me.massimojanconte.chalk
adb shell am start -n me.massimojanconte.chalk/chalk.probe.MainActivity > /dev/null
sleep "${WAIT:-10}"
shot() { adb exec-out screencap -p > "$out/$1.png"; }
tap() { adb shell input tap "$1" "$2"; sleep "${TAPWAIT:-4}"; }
shot 1-domani
tap 320 2230; shot 2-agenda
tap 540 2230; shot 3-classroom
tap 760 2230; shot 4-voti
tap 980 2230; shot 5-altro
echo "screenshot in $out"; ls "$out"
adb logcat -d -s AndroidRuntime:E | head -5
