# The Riot Warrior - scripted tests

Godot 4.7.2, headless, in the project folder. Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=riotwarrior --itemtest= --level=11 --debug
```

then add `--steps=...`. `cmd:ranks` maxes all ranks (Q/W/E 5, R 3). The enemy is Sir Bonk (1620 HP, MR 38.8 at level 11,
so magic damage x 100 / 138.8 = 0.720). The default rune page adds +65 HP, +5.4 bonus AD and +13% attack speed.
Passive at level 11: 7 + 3.25 x 10 + 17% x 5.4 = 40.4 magic -> 29.1 after MR.

| Steps | Expected |
|---|---|
| `stats` | HP 1397, mana 513, AD 82.7, AS 0.90, armor 65.1, MR 44.8, MS 330, range 125 |
| `hp:0.5,attack:1.2` | each hit: 52.2 physical + 29.1 magic `ab:passive`, heal +29.1 (100% at half HP) |
| `cmd:ranks,far:400,cast_now:q,release:q/0,wait:0.6,pos,astat` | tap: 176.6 magic `ab:q` (9% x 1620 + 1.2 x 82.7) + passive 29.1; he stays at 400; Q cooldown 7 |
| `cmd:ranks,far:400,cast_now:q,wait:0.25,release:q/0,wait:0.8,pos` | lunge at 0.18s, bite at contact (~0.33s), stops in front (dist ~150) |
| `cmd:ranks,far:400,cast_now:q,wait:1.2,pos` | held: lunge, bite, rides along to 0.8s, then lands on the far side (A x 1490, B x 1300) |
| `cmd:ranks,far:400,self_cc:stun,try:q` | `try q -> false` (not while stunned) |
| `cmd:ranks,far:400,self_cc:root,cast_now:q,wait:1.2,pos` | castable while rooted; no lunge; bites from 400 at the end of the hold |
| `cmd:ranks,far:1500,ehp:0.3,walk:400/0/1` | MS bonus 1.153 (65% x 1.4^1.71) toward the 30% HP enemy |
| `cmd:ranks,far:1500,ehp:0.6,cast:w,walk:400/0/0.6` | W marks Sir Bonk (`[riot] W marks`); MS bonus 0.650 (factor 1); walking away: 0 |
| `cmd:ranks,ehp:0.3,attack:1.5,kit,stats` | `rw_as` = 110% x factor (2.50 when Sir Bonk is at 19% HP), AS 2.57 |
| `cmd:ranks,far:300,cast_now:e,wait:1.2,try:e,wait:0.2,estat` | recast at 1.2s works: Sir Bonk `fear(0.7s)`, `slow 0.7`, walked away (dist ~458) |
| `cmd:ranks,far:300,cast_now:e,wait:2.9,estat` | fires on its own at 2.75s: fear + slow |
| `cmd:ranks,far:600,hp:0.5,cast_now:e,cast_now:r,wait:0.1,estat,pos,wait:1.8` | blink behind (A x 1625 > B x 1500), `stun:riot_r_sup` 1.5s, 5 x 62.1 magic `ab:r` each healing 18.6 (30%) + passive; E fires on landing, not on the R target |
| `cmd:ranks,far:700,try:r` | false (range = max(650, 2 x 330) = 660) |
| `cmd:ranks,far:640,self_cc:root,try:r` | false (a dash: not while rooted) |

Self-test (`--selftest --only=riotwarrior`): Q and R show cast=false (Q is press/release, R needs a champion); the
itemtests above cover them.
