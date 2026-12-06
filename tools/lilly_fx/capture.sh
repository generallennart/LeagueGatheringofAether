#!/bin/bash
# Captures Lilly's effects in game (see preview.gd) and cuts one GIF + MP4 + 8-frame contact sheet per shot,
# plus a full-resolution still at chosen moments (the "_still" PNGs are the crisp reference; GIFs are palette-reduced).
#   tools/lilly_fx/capture.sh <out_dir> [side,aa,q,qx,z,w1..w6,wd,e,ee,r,ra,dr,crowd] [resolution]
# Needs xvfb-run, ffmpeg. GODOT=<binary> overrides `godot`; EXTRA="--red_char=..." passes harness args.
set -e
OUT=${1:-/tmp/lcap}; ONLY=${2:-side,aa,q,z,w1,e,r}; RES=${3:-1280x720}; GODOT=${GODOT:-godot}
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 2400 xvfb-run -a -s "-screen 0 ${RES}x24" "$GODOT" --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/lilly_fx/preview.tscn -- --only="$ONLY" $EXTRA \
  2>&1 | grep -E "^\[dbg|^\[lcap|^\[lcount|^\[lcost|SCRIPT ERROR|ERROR: .*lilly|at: .*lilly" | tee "$OUT/log.txt"
grep "^\[lcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  CROPF="crop=iw:ih*0.86:0:ih*0.07"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,$CROPF,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=230:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" \
    "$OUT/$name.gif"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -vf "$CROPF" \
    -c:v libx264 -pix_fmt yuv420p -crf 16 "$OUT/$name.mp4"
  step=$(( (n + 11) / 12 )); [ $step -lt 1 ] && step=1
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "$CROPF,select='not(mod(n\,$step))',scale=640:-1:flags=lanczos,tile=3x4:padding=4:color=black" -frames:v 1 -q:v 3 "$OUT/${name}_sheet.jpg"
  echo "$name: frames $f0-$f1 -> $OUT/$name.gif"
done
