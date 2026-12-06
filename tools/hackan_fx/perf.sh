#!/bin/bash
# Budget run: the same shots as capture.sh, but --headless (no GPU/llvmpipe threads competing with the main thread,
# draw callbacks still run and record their commands), fixed 30 fps simulation. Prints the [hkcost] lines.
#   tools/hackan_fx/perf.sh [shots] [runs]
ONLY=${1:-five}; RUNS=${2:-1}; GODOT=${GODOT:-godot}
cd "$(dirname "$0")/../.."
for i in $(seq 1 $RUNS); do
  uptime | sed 's/^/[hkload] /'
  timeout 900 "$GODOT" --headless --path . --fixed-fps 30 res://tools/hackan_fx/preview.tscn -- --only="$ONLY" $EXTRA 2>&1 \
    | grep -E "^\[hkcost|^\[hkprof|^\[hkcap\] done|SCRIPT ERROR|Parse Error"
done
