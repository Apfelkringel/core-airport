#!/bin/zsh
# Mit den Command Line Tools allein findet `swift test` das Testing-Framework nicht.
set -euo pipefail
cd "${0:A:h}"
Laufwege/bauen.sh
F=/Library/Developer/CommandLineTools/Library/Developer
# Optimiert laufen die langen Hallentests zehnmal so schnell.
swift test -c release --scratch-path .build/tests -Xswiftc -enable-testing -Xswiftc -F -Xswiftc $F/Frameworks -Xlinker -F -Xlinker $F/Frameworks -Xlinker -rpath -Xlinker $F/Frameworks -Xlinker -rpath -Xlinker $F/usr/lib "$@"
