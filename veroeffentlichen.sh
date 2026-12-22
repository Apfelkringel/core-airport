#!/bin/zsh
# Legt die Fassung aus VERSION zum Herunterladen auf GitHub. Danach bietet jede ältere App sie als Update an.
set -euo pipefail
cd "${0:A:h}"
repo=Apfelkringel/core-airport
version=$(<VERSION)
marke=v$version
text=Neuigkeiten/$version.md
stopp() { print -r -u2 -- "Nicht veröffentlicht: $1"; exit 1 }

[[ -s $text ]] || stopp "$text fehlt."
[[ -z $(git status --porcelain) ]] || stopp "Es gibt Änderungen ohne Commit."
git fetch -q origin main
stand=$(git rev-parse HEAD)
[[ $stand == $(git rev-parse origin/main) ]] || stopp "GitHub hat einen anderen Stand."
[[ -z $(git ls-remote --tags origin "$marke") ]] || stopp "$marke gibt es schon. Erst VERSION erhöhen."
namen="$(git rev-parse --git-common-dir)/private-namen"
[[ -s $namen ]] || stopp "$namen fehlt."

./testen.sh
bau=$(mktemp -d)
trap 'rm -rf "$bau"' EXIT
./bauen.sh "$bau"
if treffer=$(LC_ALL=C /usr/bin/grep -raiolE -f "$namen" "$bau"); then stopp $'private Namen in der fertigen App:\n'"$treffer"; fi
ditto -c -k --keepParent "$bau/Core Airport.app" "$bau/Core-Airport.zip"
ditto -c -k --keepParent "$bau/Kernflughafen.app" "$bau/Kernflughafen.zip"

gh release create "$marke" "$bau/Core-Airport.zip" "$bau/Kernflughafen.zip" --repo "$repo" --target "$stand" --title "Core Airport $version" --notes-file "$text"
for paket in Core-Airport Kernflughafen; do
  oben=$(gh api "repos/$repo/releases/latest" --jq ".assets[] | select(.name == \"$paket.zip\") | .digest")
  [[ $oben == "sha256:$(shasum -a 256 "$bau/$paket.zip" | cut -d' ' -f1)" ]] || stopp "$paket.zip kam verändert an."
done
echo "Veröffentlicht: https://github.com/$repo/releases/tag/$marke"
