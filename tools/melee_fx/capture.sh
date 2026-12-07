#!/bin/bash
# Captures melee swings in game (preview.gd) and writes one contact sheet + GIF per direction.
#   tools/melee_fx/capture.sh <out_dir> <char> [angles] [extra preview args]
set -e
OUT=${1:-/tmp/mcap}; CH=${2:-g}; ANG=${3:-0,90,180,270}; shift 3 || true
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/melee_fx/preview.tscn -- --char="$CH" --angles="$ANG" "$@" \
  2>&1 | grep -E "^\[mcap|SCRIPT ERROR|ERROR:" | tee "$OUT/log.txt"
grep "^\[mcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,${CROP:-crop=560:400:360:120},scale=840:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=200:stats_mode=diff[p];[b][p]paletteuse" "$OUT/$name.gif"
  echo "$name: frames $f0-$f1"
done
