#!/bin/bash
# Captures Wynn's effects in game (see preview.gd) and cuts one GIF + MP4 + 8-frame contact sheet per shot.
#   tools/wynn_fx/capture.sh <out_dir> [aa,p,q,w,e,ee,r,five] [resolution]
# Crops: aa/p 2x crop centred on her; q/w/e/ee/r/five the full frame minus the HUD (W is 1000 wide).
# Needs xvfb-run, ffmpeg. GODOT=<binary> overrides `godot`; EXTRA="--red_char=mender" passes harness args.
set -e
OUT=${1:-/tmp/wcap}; ONLY=${2:-aa,p,q,w,e,ee,r}; RES=${3:-1280x720}; GODOT=${GODOT:-godot}
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 1500 xvfb-run -a -s "-screen 0 ${RES}x24" "$GODOT" --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/wynn_fx/preview.tscn -- --only="$ONLY" $EXTRA \
  2>&1 | grep -E "^\[wcap|^\[wcount|^\[wsoak|^\[wpeak|^\[wcost|SCRIPT ERROR|ERROR: .*wynn_fx|at: .*wynn_fx" | tee "$OUT/log.txt"
grep "^\[wcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  case $name in
    aa|p|side|wcycle) CROPF="crop=iw/2:ih/2:iw/4:ih/4";;
    *) CROPF="crop=iw:ih*0.8:0:0";;
  esac
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,$CROPF,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=220:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" \
    "$OUT/$name.gif"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -vf "$CROPF,scale=1280:-2:flags=lanczos" \
    -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/$name.mp4"
  step=$(( (n + 7) / 8 )); [ $step -lt 1 ] && step=1
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "$CROPF,select='not(mod(n\,$step))',scale=640:-1:flags=lanczos,tile=4x2:padding=4:color=black" -frames:v 1 -q:v 3 "$OUT/${name}_sheet.jpg"
  echo "$name: frames $f0-$f1 -> $OUT/$name.gif"
done
