#!/bin/bash
# Captures Hackan's effects in game (see preview.gd) and cuts, per shot, at NATIVE resolution (no scaling):
#   <shot>.mp4          full frame, e.g. 1600x900, 30 fps (x264 crf 16)
#   <shot>_crop.mp4     1:1 crop (half width x half height) centred on the action, close shots only
#   <shot>.gif          the 1:1 crop (close shots) or the full frame at 1/2 nearest (wide shots, size); shots <= 200 frames
#   <shot>_sheet.jpg    12 frames of the 1:1 crop (close shots) / full frames at 1/2 (wide shots), tiled 4x3
#   tools/hackan_fx/capture.sh <out_dir> [dbg,aa,aar,qs,qr,qx,w,e,ee,r,low,death,five] [resolution]
# Needs xvfb-run, ffmpeg. GODOT=<binary> overrides `godot`; EXTRA="--red_char=margulon" passes harness args.
# THREADS=<n> caps ffmpeg threads (default 2). The PNG frames stay in <out_dir>/frames for stills.
set -e
OUT=${1:-/tmp/hkcap}; ONLY=${2:-aa,aar,qs,qr,w,e,ee,r,low,death}; RES=${3:-1600x900}; GODOT=${GODOT:-godot}
TH=${THREADS:-2}
FR=$OUT/frames; rm -rf "$FR"; mkdir -p "$FR"
cd "$(dirname "$0")/../.."
uptime | sed 's/^/[hkload] before /' | tee "$OUT/load.txt"
timeout 3600 xvfb-run -a -s "-screen 0 ${RES}x24" "$GODOT" --path . --rendering-driver opengl3 --resolution "$RES" \
  --fixed-fps 30 --disable-vsync --write-movie "$FR/f.png" res://tools/hackan_fx/preview.tscn -- --only="$ONLY" $EXTRA \
  2>&1 | grep -E "^\[hk|SCRIPT ERROR|ERROR: .*hackan|at: .*hackan|Parse Error" | tee "$OUT/log.txt"
uptime | sed 's/^/[hkload] after /' | tee -a "$OUT/load.txt"
W=${RES%x*}; H=${RES#*x}
grep "^\[hkcap\] [a-z0-9_]* [0-9]* [0-9]*$" "$OUT/log.txt" | while read -r _ name f0 f1; do
  n=$((f1 - f0))
  CW=$((W / 2)); CH=$((H / 2))
  case $name in
    aa|aar|low|dbg|w|death|side) CLOSE=1; CROPF="crop=$CW:$CH:$((W / 4)):$((H / 4 - H / 20))";;
    *) CLOSE=0; CROPF="null";;
  esac
  ffmpeg -nostdin -threads $TH -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -c:v libx264 -threads $TH -preset medium -pix_fmt yuv420p -crf 16 "$OUT/$name.mp4"
  if [ $CLOSE = 1 ]; then
    ffmpeg -nostdin -threads $TH -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" -vf "$CROPF" \
      -c:v libx264 -threads $TH -pix_fmt yuv420p -crf 16 "$OUT/${name}_crop.mp4"
    GV="$CROPF"
  else
    GV="scale=iw/2:-2:flags=neighbor"
  fi
  if [ $n -le 200 ]; then
    ffmpeg -nostdin -threads $TH -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
      -vf "fps=30,$GV,split[a][b];[a]palettegen=max_colors=230:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a" "$OUT/$name.gif"
  fi
  step=$(( (n + 11) / 12 )); [ $step -lt 1 ] && step=1
  if [ $CLOSE = 1 ]; then SV="$CROPF"; else SV="scale=iw/2:-2:flags=neighbor"; fi
  ffmpeg -nostdin -threads $TH -loglevel error -y -start_number "$f0" -i "$FR/f%08d.png" -frames:v "$n" \
    -vf "$SV,select='not(mod(n\,$step))',tile=4x3:padding=4:color=black" -frames:v 1 -q:v 2 "$OUT/${name}_sheet.jpg"
  echo "$name: frames $f0-$f1 -> $OUT/$name.mp4"
done
echo "frames kept in $FR (delete when done)"
