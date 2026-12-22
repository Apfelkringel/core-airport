#!/bin/zsh
# Dreht den englischen Film mit Ton nach Video/core-airport.mp4 und legt eine kleine Fassung für Twitter daneben.
# `drehen.sh ton` mischt nur den Ton zum schon gedrehten Bild neu.
set -euo pipefail
cd "${0:A:h}/../Video"
if [[ ${1:-} != ton ]]; then
  ~/Applications/"Core Airport.app"/Contents/MacOS/Kernflughafen --film "$PWD/bild.mp4"
fi
if [[ ! ton -nt ../Film/ton.rt ]]; then
  rattle=$(command -v rattle)
  l="${rattle:A:h:h}/rattle/library"
  rattle build --unproved -O3 --whole-program --no-fallback --target arm64-macos --crate-name ton --output ton --threads 4 \
    --library-crates core,os,access,heap,global,alloc,std \
    core=$l/core/src/lib.rt os=$l/os/src/lib.rt,core global=$l/global/src/lib.rt,core access=$l/access/src/lib.rt,core,os \
    alloc=$l/alloc/src/lib.rt,core,global heap=$l/heap/src/lib.rt,core,os,access,alloc \
    std=$l/std/src/lib.rt,core,os,access,heap,global,alloc ton=../Film/ton.rt,core,os,std
fi
./ton bild.json ton.wav
ffmpeg -loglevel error -y -i bild.mp4 -i ton.wav -c:v copy -c:a aac -b:a 256k -shortest -movflags +faststart core-airport.mp4
ffmpeg -loglevel error -y -i bild.mp4 -i ton.wav -c:v h264_videotoolbox -b:v 4400k -maxrate 8000k -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -movflags +faststart core-airport-klein.mp4
ls -la
