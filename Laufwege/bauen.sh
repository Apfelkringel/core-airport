#!/bin/zsh
# Beweist die Laufwege und baut daraus liblaufwege.dylib. Ohne gültigen Beweis entsteht keine Bibliothek.
# Die fertige Bibliothek liegt bei. Rattle braucht nur, wer die Quelle ändert.
set -euo pipefail
cd "${0:A:h}"
shasum -a 256 -c --status bewiesen.sha256 && exit
rattle=$(command -v rattle) || { echo "laufwege.rt ist geändert und braucht einen neuen Beweis. Dafür fehlt der Rattle-Compiler." >&2; exit 1; }
rm -f liblaufwege.dylib
"${rattle:A:h:h}/rattle/bootstrap/macos/rattle-macos" prove --target arm64-macos --crate-type cdylib --crate-name laufwege \
  --soname @rpath/liblaufwege.dylib --proof Lib.antt=beweis.antt laufwege.rt -o liblaufwege.dylib
shasum -a 256 laufwege.rt beweis.antt liblaufwege.dylib > bewiesen.sha256
