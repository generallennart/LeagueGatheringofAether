# Scuba - scripted tests

Godot 4.7.2, headless, in the project folder. Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=scuba --itemtest= --level=11 --debug
```

then add `--steps=...`. `cmd:ranks` maxes all ranks (Q/W/E 5, R 3). The enemy is Sir Bonk (1620 HP, MR 38.8 at level 11,
so magic damage x 100 / 138.8 = 0.720).

| Steps | Expected |
|---|---|
| `stats` | HP 1745 (with the default runes), flat block 32.5 at level 11 (10 at level 1, 55 at level 21) |
| `cmd:ranks,far:400,cast_now:q,attack:1` | he lunges about 130 units, 86.5 magic `ab:q` + the attack, stun 0.7s |
| `cmd:ranks,far:600,cast_now:w,wait:1,pos` | Sir Bonk is dragged 240 toward him, he flies the rest (207), 165.7 magic, 40 units between them, then the stun ends |
| `cmd:ranks,far:300,cast_now:w,wait:1,pos` | the same, they meet closer to him |
| `cmd:ranks,cast_now:w` at terrain up to 650 away | he flies to the wall (661 at most), no damage |
| `cmd:ranks,cast_now:w` at nothing | he is free again as soon as the harpoon is back |
| `cmd:ranks,cast_now:e,attack:6` | shield 170 + 25% bonus resists; each hit +33.9 magic (`ab:e`); the bleed gains 2s per hit up to 12s and runs on after the 7s |
| `cmd:ranks,far:600,cast_now:r,wait:2,pos` | 0.5s charge (he can walk, slowed), dash of 1000; an enemy 110 beside the line ends on the line where he met it (not at its end), 288 magic, stun 1s |
| `cmd:ranks,cast_now:r` + a stun during the charge | no dash |
| `cmd:ranks,cast_now:r` + a stun during the dash | the dash goes on (unstoppable) |
| 100 true damage taken at level 11 | 67.5; 20 true damage: 0. `sc_blocked` counts what was blocked |

Epic monsters are never moved by W: he flies the whole way to them.

Captures of every effect: `tools/scuba_fx/capture.sh <out_dir> [aa,q,w,ww,wm,e,p,r]`.
