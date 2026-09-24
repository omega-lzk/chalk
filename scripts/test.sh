#!/bin/zsh
# Esegue i test di ClasseVivaKit. Con Xcode installato basta `swift test`;
# con i soli Command Line Tools servono i percorsi del framework Testing.
set -euo pipefail
cd "${0:A:h:h}/ClasseVivaKit"
if xcode-select -p | grep -q CommandLineTools; then
  F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
  swift test -Xswiftc -F -Xswiftc $F -Xlinker -F -Xlinker $F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
else
  swift test
fi
