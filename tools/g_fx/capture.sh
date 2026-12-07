#!/bin/bash
# Captures G.'s effects in game (see preview.gd) and cuts one GIF + MP4 per ability.
#   tools/g_fx/capture.sh <out_dir> [aa,q,qe,w,we,e,em,ee,r,re,stack,lvl] [resolution]
# Output is a 2x crop centred on G. (CROP=crop=w:h:x:y overrides; CROP=null for the full frame). R/E need a wider crop.
set -e
OUT=${1:-/tmp/gcap}; ONLY=${2:-aa,q,qe,w,e,em,ee,r,re,stack,lvl}; RES=${3:-1280x720}
FR=$OUT/frames; CROPF=${CROP:-crop=640:360:320:150}; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 1500 xvfb-run -a -s "-screen 0 ${RES}x24" godot --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/g_fx/preview.tscn -- --only="$ONLY" \
  2>&1 | grep -E "^\[gcap|^\[gcount|SCRIPT ERROR|ERROR: .*g_fx|at: .*g_fx" | tee "$OUT/log.txt"
grep "^\[gcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,$CROPF,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=200:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" \
    "$OUT/$name.gif"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -vf "$CROPF,scale=1280:-2:flags=lanczos" -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/$name.mp4"
  echo "$name: frames $f0-$f1 -> $OUT/$name.gif"
done
