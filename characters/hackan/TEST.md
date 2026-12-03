# Hackan the Slasher - scripted tests

Every command runs in the project folder (Godot 4.7.2, headless). Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=hackan --itemtest= --level=11
```

then add the `--steps=...` below. `cmd:ranks` maxes all ranks (Q/W/E 5, R 3). The enemy is Sir Bonk (armor 58.3 at
level 11, so physical damage is multiplied by 100 / 158.3). The default rune page adds +65 HP, +5.4 AD and +13% attack
speed; the rune HP counts as bonus HP for the passive.

At level 11 Hackan has 1734 HP, 10.9% lifesteal (5% + 10% x 10/17) and 224.6 AD: 69 + 3.8 x 10 + 5.4 from runes, plus
116.9 from the passive (10.9% of 1734 - 660 bonus HP). Self-test: `godot --headless --path . -- --auto=practice --map=arena
--selftest --only=hackan`.

## Stats
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 725 (660 + 65), AD 77.7 (69 + 5.4 + 3.25 from 65 bonus HP), AS 0.68 (0.6 + 13%), armor 38, MR 32, MS 340, range 157.5, mana 0, ls 0.05 |
| `--level=18 --steps=stats` | HP 2680, AD 442.0 (133.6 + 5.4 + 303.0 = 15% of 2020 bonus HP), AS 1.05 (0.967 + 13%), armor 102.6, MR 66.8, MS 357, ls 0.15 |

Without runes the level 18 numbers are the spec's: 2615 HP, 1955 bonus HP, 293 AD from the passive, 427 AD in total.

## Passive - Bloodshed
| Steps | Expected |
|---|---|
| `far:150,attack:2` | each attack 141.9 physical (224.6 after armor) and a heal of 15.4 (10.9% lifesteal); `p0 'Bloodshed' on attack` procs |
| `far:900,hp:0.5,wait:3.05` | one heal per second: +8.7, +8.5, +8.4 (1 HP per 100 missing HP) |

## Q - Slashing
| Steps | Expected |
|---|---|
| `cmd:ranks,far:460,cast_now:q,wait:1.6,stats` | 1s after the cast: 37.9 physical `aoe ab:q` (60 after armor), then 3 full basic attacks of 141.9, 0.12s apart, each healing 15.4 (the third sets off Press the Attack: they are real attacks). Q cooldown 6. Hackan paid 86.7 HP (5% of 1734) |
| `cmd:ranks,far:100,cast_now:q,wait:1.3` | inner half: only 37.9 `ab:q`, no attacks |
| `cmd:ranks,far:460,cast_now:q,aface:180,wait:1.3` | turning away during the charge does not change the clicked cast direction; the sweep and extra attacks still hit |

Q now reaches **560** with a **280-560** sweet spot (previously 280 and 140-280).
The charge warning, sweep and aiming preview all use the clicked direction.

## W - Massacre
| Steps | Expected |
|---|---|
| `cmd:ranks,far:150,cast_now:w,wait:0.1,stats,attack:2,stats` | shield 159 (90 + 4% of 1734) for 5s, `buff:hackan_w` +90% attack speed (AS 1.41), +25% move speed (432 after the soft cap). After 2s and 3 attacks the W cooldown is 14.8 (20 - 2 - 3) |

## E - Bleed with me
| Steps | Expected |
|---|---|
| `cmd:ranks,far:600,cast_now:e,wait:0.2,pos,wait:0.4,estat,wait:1.5,estat` | 0.4s channel (he doesn't move), then 66.3 physical `aoe ab:e` (60 + 20% of 224.6, after armor) and `slow 3.00s 0.99`; the enemy's speed is 126 right after and 211 about 1.5s later (the slow fades) |
| `cmd:ranks,far:900,cast_now:e,wait:0.6` | out of reach: nothing (the line is 700 long and hits anyone whose hitbox touches it) |

## R - Hackan will Hacken (level 18)
| Steps | Expected |
|---|---|
| `--level=18 --steps=cmd:ranks,far:900,cast_now:r,wait:0.1,stats,cast_now:q,cast_now:w,self_cc:stun,stats,hp:0.5,wait:1.05,stats` | `buff:hackan_r` 10s: ls 0.45, AD 1048 (909 from HP = 45% of 2020), MS 587, `hk_boost` 2. Q and W cost nothing (HP stays 2680). The stun lasts 0.75s instead of 1.5s. At half health the passive heals 40.1 per second (3 per 100 missing) |
| `--level=18 --steps=far:900,self_cc:stun,stats` | without R the same stun lasts 1.5s |

## Tooltips
`cmd:ranks,tips,cast_now:r,wait:0.1,tips`: the short passive text says 10.9% / 117 AD, and 33% / 351 AD during R.
