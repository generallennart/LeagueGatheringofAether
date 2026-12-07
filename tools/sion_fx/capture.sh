#!/bin/bash
# Captures Sion's effects in game (see preview.gd) and cuts one GIF + MP4 + 12-frame contact sheet per shot
# (<shot>_sheet.jpg = the whole frame, <shot>_zoom.jpg = the centre 56 % around the action).
#   tools/sion_fx/capture.sh <out_dir> [aa,q,qt,qc,qf,qg,w,wb,ws,e,r,rf,rl,rw,p,five] [resolution]
# Needs xvfb-run, ffmpeg, python3+Pillow (qg). GODOT=<binary> overrides `godot`; EXTRA="--stock" passes harness args.
set -e
OUT=${1:-/tmp/scap}; ONLY=${2:-aa,q,qt,qc,w,wb,ws,e,r,rf,p}; RES=${3:-1600x900}; GODOT=${GODOT:-godot}
FR=$OUT/frames
cd "$(dirname "$0")/../.."
# CUT_ONLY=1 re-cuts the sheets from an earlier run's frames + log.txt without running the game again
[ -z "$CUT_ONLY" ] && rm -rf "$FR" && mkdir -p "$FR" && timeout 2400 xvfb-run -a -s "-screen 0 ${RES}x24" "$GODOT" --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/sion_fx/preview.tscn -- --only="$ONLY" $EXTRA \
  2>&1 | grep -E "^\[sspike|^\[scap|^\[sgeo|^\[shit|^\[scount|^\[scost|SCRIPT ERROR|ERROR: .*sion|at: .*sion" | tee "$OUT/log.txt"
true
grep "^\[scap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  case $name in
    aa|ws|wb) CROPF="crop=iw*0.6:ih*0.6:iw*0.2:ih*0.18";;
    *) CROPF="crop=iw:ih*0.84:0:0";;
  esac
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "fps=30,$CROPF,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=220:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" \
    "$OUT/$name.gif"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -vf "$CROPF,scale=1280:-2:flags=lanczos" \
    -c:v libx264 -pix_fmt yuv420p -crf 18 "$OUT/$name.mp4"
  step=$(( (n + 11) / 12 )); [ $step -lt 1 ] && step=1
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "$CROPF,select='not(mod(n\,$step))',scale=640:-1:flags=lanczos,tile=4x3:padding=4:color=black" -frames:v 1 -q:v 3 "$OUT/${name}_sheet.jpg"
  ffmpeg -nostdin -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "crop=iw*0.5625:ih*0.5625:iw*0.21875:ih*0.1667,select='not(mod(n\,$step))',scale=600:-1:flags=lanczos,tile=4x3:padding=3:color=black" -frames:v 1 -q:v 3 "$OUT/${name}_zoom.jpg"
  # close-ups: 12 frames (every 2nd) from 3 frames before each of the first 3 key events of the shot ([shit] lines)
  k=0
  for h in $(grep "^\[shit\] [0-9]* $name " "$OUT/log.txt" | awk '{print $2}' | head -3 || true); do
    k=$((k + 1))
    ffmpeg -nostdin -loglevel error -y -start_number "$((h - 3))" -i "$FR/f%08d.png" -frames:v 24 \
      -vf "crop=iw*0.5625:ih*0.5625:iw*0.21875:ih*0.1667,select='not(mod(n\,2))',scale=600:-1:flags=lanczos,tile=4x3:padding=3:color=black" -frames:v 1 -q:v 3 "$OUT/${name}_hit$k.jpg"
  done
  echo "$name: frames $f0-$f1 -> $OUT/$name.gif"
done
# Q geometry check sheet (qg shot): exact outline vs. the in-game telegraph at steps 0 / 4 / 8
grep -q "^\[sgeo\]" "$OUT/log.txt" && python3 "$(pwd)/tools/sion_fx/geo_sheet.py" "$OUT" || true
