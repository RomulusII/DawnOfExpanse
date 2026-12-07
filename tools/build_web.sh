#!/usr/bin/env bash
## Web (HTML5) disa aktarimi: build/web/ altina index.html + .wasm + .pck uretir.
##
##   GODOT=".../Godot_v4.7.2-stable_win64_console.exe" tools/build_web.sh
##
## Gereksinim: Godot 4.7.2 export sablonlari (web_nothreads_*.zip) kurulu olmali.
## Ayarlar export_presets.cfg icindeki "Web" on ayarindadir (thread yok -> sunucuda
## COOP/COEP basligi gerekmez).
set -euo pipefail

cd "$(dirname "$0")/.."
: "${GODOT:?GODOT degiskeni Godot konsol exe yolunu gostermeli (bkz. README)}"

OUT=build/web
rm -rf "$OUT"
mkdir -p "$OUT"

# Surum elle (project.godot), build numarasi commit sayisi (meta/build_info.gd).
VERSION=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
BUILD=$(git rev-list --count HEAD)
COMMIT="$(git rev-parse --short HEAD)$(git diff --quiet HEAD || echo '-dirty')"
# Oyun build kimligini res://build_info.json'dan okur; yalnizca export icin yazilir.
printf '{"build": %s, "commit": "%s", "date": "%s"}\n' "$BUILD" "$COMMIT" "$(date -u +%Y-%m-%d)" > build_info.json
trap 'rm -f build_info.json' EXIT
"$GODOT" --headless --path . --export-release "Web" "$OUT/index.html"

# Hangi surumun yayinda oldugu belli olsun.
{
  echo "version=$VERSION"
  echo "build=$BUILD"
  echo "commit=$COMMIT"
  echo "built=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$OUT/version.txt"

ls -la "$OUT"
cat "$OUT/version.txt"
