#!/bin/zsh
# Rendert alle Modelle neu nach Sources/Kernflughafen/Bilder. Ohne Angabe alles, sonst nur die genannten Teile.
set -euo pipefail
cd "${0:A:h}"
ziel="${PWD:h}/Sources/Kernflughafen/Bilder"
roh=$(mktemp -d)
trap 'rm -rf "$roh"' EXIT
mkdir -p "$ziel"
(( $# )) || set -- reisende einrichtung flugzeuge halle symbol
for teil in "$@"; do
  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 --python $teil.py -- "$roh" 96 | grep -E 'Saved|GRUND|Error' || { echo "$teil ist gescheitert"; exit 1 }
done
for bild in "$roh"/{halle,vorfeld}-*.png(N); do
  sips -s format jpeg -s formatOptions 88 "$bild" --out "$ziel/${bild:t:r}.jpg" >/dev/null
done
rm -f "$roh"/{halle,vorfeld}-*.png(N)
[[ -f $roh/symbol.png ]] && mv "$roh/symbol.png" "${PWD:h}/symbol.png"
for bild in "$roh"/*.png(N); do mv "$bild" "$ziel/"; done
