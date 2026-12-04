#!/bin/bash
# Crea (o con --check, controlla) i link simbolici dei file di ClasseViva/ elencati in android/shared-sources.txt
# dentro android/Sources/ChalkProbe/Shared/, con le stesse sottocartelle. Uso: scripts/link-android-sources.sh [--check]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
list="$root/android/shared-sources.txt"
dest="$root/android/Sources/ChalkProbe/Shared"
check=0; [ "${1:-}" = "--check" ] && check=1
problems=0

expected=$(grep -vE '^\s*(#|$)' "$list" | sort)

# Ogni file dell'elenco deve esistere e avere il suo link.
while IFS= read -r file; do
  [ -z "$file" ] && continue
  source="$root/ClasseViva/$file"
  link="$dest/$file"
  [ -f "$source" ] || { echo "manca il file: ClasseViva/$file"; problems=1; continue; }
  depth=$(awk -F/ '{print NF-1}' <<<"$file")
  up=""; for _ in $(seq 1 $((depth + 4))); do up="../$up"; done   # Shared/<sottocartelle> → radice del repository
  target="${up}ClasseViva/$file"
  if [ "$(readlink "$link" 2>/dev/null || true)" = "$target" ]; then continue; fi
  if [ $check -eq 1 ]; then echo "link mancante o sbagliato: $file"; problems=1; continue; fi
  mkdir -p "$(dirname "$link")"
  rm -f "$link"
  ln -s "$target" "$link"
  echo "link: $file"
done <<<"$expected"

# Nessun link in più rispetto all'elenco.
if [ -d "$dest" ]; then
  while IFS= read -r link; do
    rel="${link#$dest/}"
    grep -qxF "$rel" <<<"$expected" && continue
    if [ $check -eq 1 ]; then echo "link non in elenco: $rel"; problems=1; else rm -f "$link"; echo "tolto: $rel"; fi
  done < <(find "$dest" -type l)
  [ $check -eq 0 ] && find "$dest" -type d -empty -delete 2>/dev/null || true
fi
exit $problems
