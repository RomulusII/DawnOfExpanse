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

"$GODOT" --headless --path . --export-release "Web" "$OUT/index.html"

# Hangi surumun yayinda oldugu belli olsun.
{
  echo "commit=$(git rev-parse --short HEAD)$(git diff --quiet HEAD || echo '-dirty')"
  echo "built=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$OUT/version.txt"

ls -la "$OUT"
cat "$OUT/version.txt"
