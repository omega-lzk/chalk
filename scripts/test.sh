#!/bin/zsh
# Esegue i test di ClasseVivaKit. Con Xcode installato basta `swift test`;
# con i soli Command Line Tools servono i percorsi del framework Testing.
# La build va fuori dal progetto: se la cartella è sincronizzata con iCloud Drive,
# File Provider aggiunge attributi estesi e codesign fallisce ("detritus not allowed").
set -euo pipefail
cd "${0:A:h:h}/ClasseVivaKit"
SCRATCH="${CLASSEVIVA_BUILD_DIR:-$HOME/Library/Developer/ClasseViva}/test-build"
if xcode-select -p | grep -q CommandLineTools; then
  F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
  swift test --scratch-path "$SCRATCH" -Xswiftc -F -Xswiftc $F -Xlinker -F -Xlinker $F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
else
  swift test --scratch-path "$SCRATCH"
fi
