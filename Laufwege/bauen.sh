#!/bin/zsh
# Beweist die Laufwege, baut daraus liblaufwege.dylib und schreibt deren Werte für Linux nach Linux/laufwege.c. Ohne gültigen Beweis entsteht beides nicht.
# Die fertige Bibliothek liegt bei. Rattle braucht nur, wer die Quelle ändert.
set -euo pipefail
cd "${0:A:h}"
shasum -a 256 -c --status bewiesen.sha256 && exit
rattle=$(command -v rattle) || { echo "laufwege.rt ist geändert und braucht einen neuen Beweis. Dafür fehlt der Rattle-Compiler." >&2; exit 1; }
rm -f liblaufwege.dylib Linux/laufwege.c
"${rattle:A:h:h}/rattle/bootstrap/macos/rattle-macos" prove --target arm64-macos --crate-type cdylib --crate-name laufwege \
  --soname @rpath/liblaufwege.dylib --proof Lib.antt=beweis.antt laufwege.rt -o liblaufwege.dylib
drucker=$(mktemp -d)
trap 'rm -rf "$drucker"' EXIT
cc drucken.c -o "$drucker/drucken" -L. -llaufwege -Wl,-rpath,"$PWD"
"$drucker/drucken" > "$drucker/laufwege.c"
mv "$drucker/laufwege.c" Linux/
shasum -a 256 laufwege.rt beweis.antt liblaufwege.dylib Linux/laufwege.c > bewiesen.sha256
