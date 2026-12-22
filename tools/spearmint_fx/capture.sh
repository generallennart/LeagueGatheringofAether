#!/bin/bash
# Captures Spearmint's effects in game (preview.gd): per shot a GIF (half-size crop) and a 4x3 contact sheet.
#   tools/spearmint_fx/capture.sh <out_dir> [aa,q,qs,w,e,ef,r]
set -e
OUT=${1:-/tmp/smcap}; ONLY=${2:-aa,q,qs,w,e,ef,r}; GODOT=${GODOT:-godot}
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 1800 xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path . --rendering-driver opengl3 --resolution 1280x720 \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/spearmint_fx/preview.tscn -- --only="$ONLY" \
  2>&1 | grep -E "^\[sm|SCRIPT ERROR|ERROR: .*spearmint|at: .*spearmint" | tee "$OUT/log.txt"
grep "^\[smcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  ffmpeg -nostdin -threads 2 -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,crop=800:500:240:80,split[a][b];[a]palettegen=max_colors=200:stats_mode=diff[p];[b][p]paletteuse" "$OUT/$name.gif"
  step=$(( n / 12 > 0 ? n / 12 : 1 ))
  ffmpeg -nostdin -threads 2 -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "select='not(mod(n\,$step))',crop=800:500:240:80,scale=400:-1,tile=4x3" -frames:v 1 "$OUT/${name}_sheet.jpg"
  echo "$name: frames $f0-$f1"
done
