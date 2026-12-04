#!/bin/bash
# Captures Margulon's effects in game (see preview.gd) and cuts one GIF + one contact sheet per ability.
#   tools/margulon_fx/capture.sh <out_dir> [aa,q,w,e,e2,r,hover] [resolution]
set -e
OUT=${1:-/tmp/mgcap}; ONLY=${2:-aa,q,w,e,r,hover}; RES=${3:-1280x720}
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 1500 xvfb-run -a -s "-screen 0 ${RES}x24" godot --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/margulon_fx/preview.tscn -- --only="$ONLY" \
  2>&1 | grep -E "^\[mg|SCRIPT ERROR|ERROR: .*margulon|at: .*margulon" | tee "$OUT/log.txt"
grep "^\[mgcap\] [a-z0-9]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=200:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" \
    "$OUT/$name.gif"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/$name.mp4"
  echo "$name: frames $f0-$f1 -> $OUT/$name.gif"
done
