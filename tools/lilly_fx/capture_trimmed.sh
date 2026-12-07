#!/bin/bash
# usage: CHARS="wynn" EX="--blue_char=wynn" cap.sh OUT SHOTS [RES]
# Captures in the trimmed tree /tmp/lilly/vfx/capt (only lilly + sir_bonk + $CHARS loaded: ~1-2 GB instead of 8.7 GB)
R=/tmp/lilly/vfx/repo; C=/tmp/lilly/vfx/capt
cp $R/scripts/vfx/lilly_fx.gd $C/scripts/vfx/; cp $R/tools/lilly_fx/preview.gd $C/tools/lilly_fx/
for c in g wynn margulon; do [ -d $C/characters/$c ] && mv $C/characters/$c /tmp/lilly/vfx/chars_off/; done
for c in $CHARS; do mv /tmp/lilly/vfx/chars_off/$c $C/characters/; done
cd $C
for i in 1 2 3; do
  for w in $(seq 1 360); do a=$(( (14338465792 - $(cat /sys/fs/cgroup/memory/process_api/01a248ce-c4cf-7481-ba2d-f40576300d46/memory.usage_in_bytes)) / 1048576 )); [ $a -gt 9200 ] && break; sleep 5; done
  EXTRA="--real --blue_char=sir_bonk $EX" GODOT=/tmp/godot/Godot_v4.7.2-stable_linux.x86_64 taskset -c 0,1 bash tools/lilly_fx/capture.sh "$1" "$2" ${3:-1280x720} > "$1.log" 2>&1
  n=$(grep -sc '^\[lcap\] [a-z0-9_]* [0-9]* [0-9]*$' "$1/log.txt")
  want=$(echo "$2" | tr ',' '\n' | wc -l)
  echo "try $i: $n/$want shots"
  [ "$n" -ge "$want" ] && break
done
