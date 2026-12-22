#!/bin/zsh
# Baut Kernflughafen.app und die englische Fassung Core Airport.app. Ohne Angabe eines Ordners landen beide in ~/Applications.
set -euo pipefail
ziel=${1:-$HOME/Applications}
ziel=${ziel:A}
cd "${0:A:h}"
version=${VERSION:-$(<VERSION)}
bau=$(mktemp -d)
trap 'rm -rf "$bau"' EXIT
Laufwege/bauen.sh
swift build -c release --product Kernflughafen
programm="$(swift build -c release --show-bin-path)/Kernflughafen"
mkdir "$bau/icon.iconset"
for g in 16 32 128 256 512; do
  sips -s format png -z $g $g symbol.png --out "$bau/icon.iconset/icon_${g}x${g}.png" >/dev/null
  sips -s format png -z $((g * 2)) $((g * 2)) symbol.png --out "$bau/icon.iconset/icon_${g}x${g}@2x.png" >/dev/null
done
iconutil -c icns "$bau/icon.iconset" -o "$bau/icon.icns"

baue() { # Name, Kennung, Sprache
  local app="$bau/$1.app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks" "$ziel"
  cp "$programm" "$app/Contents/MacOS/"
  # Angaben zur Fehlersuche und diese Suchwege verraten nur Ordner des Rechners, der baut.
  strip -S -x "$app/Contents/MacOS/Kernflughafen"
  otool -l "$programm" | awk '$1 == "path" && $2 ~ "^/" && $2 !~ "^/usr/lib/" {print $2}' | while read -r weg; do
    install_name_tool -delete_rpath "$weg" "$app/Contents/MacOS/Kernflughafen" 2>/dev/null
  done
  cp Laufwege/liblaufwege.dylib "$app/Contents/Frameworks/"
  cp Sources/Kernflughafen/Logos/*.svg Sources/Kernflughafen/Bilder/* "$bau/icon.icns" "$app/Contents/Resources/"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$1</string>
<key>CFBundleIdentifier</key><string>$2</string>
<key>CFBundleDevelopmentRegion</key><string>$3</string>
<key>CFBundleExecutable</key><string>Kernflughafen</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
  codesign --force -s - "$app"
  rm -rf "$ziel/$1.app"
  ditto "$app" "$ziel/$1.app"
  echo "Fertig: $ziel/$1.app"
}
baue "Kernflughafen" local.kernflughafen de
baue "Core Airport" local.coreairport en
