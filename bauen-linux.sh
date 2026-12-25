#!/bin/bash
# Baut Kernflughafen für Linux und richtet ihn für diesen Benutzer ein. Ohne Angabe eines Ordners landet alles in ~/.local.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
ziel=$(realpath -m "${1:-$HOME/.local}")
bau=${BAU:-$PWD/.build}
# Die Swift-Bibliotheken kommen mit, damit das Programm auch ohne Swift läuft. Nur ein RPATH gilt auch für die Bibliotheken untereinander.
schalter=(-c release --product Kernflughafen --scratch-path "$bau" -Xlinker --disable-new-dtags -Xlinker -rpath -Xlinker '$ORIGIN/../lib/kernflughafen')
swift build "${schalter[@]}"
programm="$(swift build "${schalter[@]}" --show-bin-path)/Kernflughafen"

mkdir -p "$ziel/bin" "$ziel/lib/kernflughafen" "$ziel/share/kernflughafen" "$ziel/share/applications" "$ziel/share/icons/hicolor/512x512/apps"
install -m 644 Sources/Kernflughafen/Logos/*.svg Sources/Kernflughafen/Bilder/* VERSION "$ziel/share/kernflughafen/"
install -m 644 symbol-linux.png "$ziel/share/icons/hicolor/512x512/apps/local.kernflughafen.png"
ldd "$programm" | awk '$3 ~ /\/lib(swift|_?Foundation|_Internal|dispatch|BlocksRuntime)[^\/]*$/ { print $3 }' | xargs -rd '\n' install -m 755 -t "$ziel/lib/kernflughafen"
# Erst daneben, dann umbenennen: So lässt sich auch ein laufendes Programm ersetzen.
install -m 755 -s "$programm" "$ziel/bin/.kernflughafen.neu"
mv "$ziel/bin/.kernflughafen.neu" "$ziel/bin/kernflughafen"
cat > "$ziel/share/applications/local.kernflughafen.desktop" <<START
[Desktop Entry]
Type=Application
Name=Core Airport
Name[de]=Kernflughafen
Comment=Shows which programs are queueing for the processor
Comment[de]=Zeigt, welche Programme vor dem Prozessor anstehen
Exec="$ziel/bin/kernflughafen"
Icon=local.kernflughafen
Categories=System;Monitor;
StartupNotify=true
START
command -v update-desktop-database >/dev/null && update-desktop-database -q "$ziel/share/applications" || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -qtf "$ziel/share/icons/hicolor" || true
echo "Fertig: $ziel/bin/kernflughafen"
