#!/bin/bash
# Captures Hackan's effects in game (see preview.gd) and cuts one GIF + MP4 + 8-frame contact sheet per shot.
#   tools/hackan_fx/capture.sh <out_dir> [dbg,aa,aar,qs,qr,w,e,ee,r,low,death,five] [resolution]
# Crops: aa/aar/low/dbg/w/death a 2x crop centred on him; q/e/r/five the full frame minus the HUD.
# Needs xvfb-run, ffmpeg. GODOT=<binary> overrides `godot`; EXTRA="--red_char=margulon" passes harness args.
set -e
OUT=${1:-/tmp/hkcap}; ONLY=${2:-aa,aar,qs,qr,w,e,ee,r,low,death}; RES=${3:-1600x900}; GODOT=${GODOT:-godot}
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
timeout 1800 xvfb-run -a -s "-screen 0 ${RES}x24" "$GODOT" --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/hackan_fx/preview.tscn -- --only="$ONLY" $EXTRA \
  2>&1 | grep -E "^\[hk|SCRIPT ERROR|ERROR: .*hackan|at: .*hackan|Parse Error" | tee "$OUT/log.txt"
grep "^\[hkcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  case $name in
    aa|aar|low|dbg|w|death|side) CROPF="crop=iw/2:ih/2:iw/4:ih/4-ih/20";;
    *) CROPF="crop=iw:ih*0.84:0:0";;
  esac
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,$CROPF,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=230:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" \
    "$OUT/$name.gif"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -vf "$CROPF,scale=1280:-2:flags=lanczos" \
    -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/$name.mp4"
  step=$(( (n + 11) / 12 )); [ $step -lt 1 ] && step=1
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "$CROPF,select='not(mod(n\,$step))',scale=640:-1:flags=lanczos,tile=4x3:padding=4:color=black" -frames:v 1 -q:v 3 "$OUT/${name}_sheet.jpg"
  echo "$name: frames $f0-$f1 -> $OUT/$name.gif"
done
