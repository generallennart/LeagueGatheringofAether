# Maul - scripted tests

Current playtest changes: base attack speed **0.425** (was 0.5), growth **3.4%** per level
(was 2%), recovering approximately the old level-18 attack speed. Base attack range is **135**
(was 150), before her passive's size multiplier. Historical speed/range and attack-count values
below predate this tuning. All four abilities now make a cast sound even when they hit no enemy;
E landing and R wall impact have additional impact audio. Check whiffs without `--headless`.

Every command runs in the project folder (Godot 4.7.2, headless). Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=maul --itemtest= --level=11
```

then add the `--steps=...` below. The enemy is Sir Bonk (armor 58.3 at level 11). All ranks are maxed (Q/W/E 5, R 3).
The default rune page adds +65 HP, +5.4 AD and +13% attack speed. At level 11 Maul has 1808 HP, AD 106.9, armor 85.6,
so her size is 1 + 0.0004 x 85.6 + 0.0004 x 106.9 + 0.0001 x 1808 = 1.258 (+26%).
Note: a `[status] ... gets stun` line is printed before the engine decides whether it lands. When a test checks that
something was blocked, look at the `statuses=[...]` line, which lists what really landed.
Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=maul` (all four casts true).

## Stats and size (runes on top)
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 755 (690 + 65), AD 67.4 (62 + 5.4), AS 0.56 (0.5 + 13%), armor 40, MR 32, MS 340, mana 300, range 168 (size 1.118) |
| `--level=18 --steps=stats` | HP 2795 (2730), AD 143.9 (138.5), AS 0.74 (0.67), armor 128.4, MR 66.8, mana 1065, range 208 (size 1.389) |
| `--level=18 --steps=buy:thornmail,buy:randuins_omen,buy:warmogs_armor,wait:0.1,stats` | armor 284.4 (item armor x 1.2 from R rank 3), HP 4345, range 241 (size 1.606) |
| `--level=11 --steps=buy:thornmail,wait:0.1,stats` | armor 169.6 = 85.6 + 70 x 1.2 |

## Passive - Titanic Presence
| Steps | Expected |
|---|---|
| `minions:2,attack:2.5` | the attack: 67.5 physical on Sir Bonk and `slow:maul_p_slow 0.50s 0.2588` (20% + 10% x 10/17 at level 11); each minion next to him: 53.4 physical `onhit aoe ab:attack` (50% of AD) and the same slow |

## Q - Skullbashing
| Steps | Expected |
|---|---|
| `far:300,cast:q` | after the 0.3s wind-up: 103.3 physical `attack onhit aoe ab:q` (30 + 1.25 x 106.9 = 163.6 before armor), `stun 1.00s`, the passive slow. No splash hits |
| `far:300,minions:3,cast:q` | Sir Bonk (103.3) and the three minions in the circle (radius 200 x 1.258, 250 x 1.258 in front of her; 163.6 each, they have no armor) are all hit and stunned 1.00s |

## W - True Juggernaut
| Steps | Expected |
|---|---|
| `cast:w,self_cc:stun,self_cc:slow,stats,hurt:300` | `buff:maul_w` 8s (`move_speed` x 0.7, `damage_taken_mult` x 0.5) and `cc_immunity:maul_w_imm` 8s. The stun and slow don't land: `statuses=` shows only the two W statuses and MS is 238 (340 x 0.7). The hit: 80.8 physical (half of 161.6) |
| `cast:w,wait:1.2,astat,cast:w,astat` | the second cast is the recast: the statuses are gone, MS 340, W's cooldown starts then (12s) |
| `--enemy=maul --steps=far:400,cast:w,enemy_cast:e,wait:1.5,pos,stats` | the enemy Maul's leap lands on her: 100.0 physical (half of 200), no knockup and no stun in `statuses=` |
| `--enemy=maul --steps=far:400,enemy_cast:e,wait:1.5,pos` | (comparison, no W) 200.0 physical, `knockup 1.50s`, `stun 1.50s` |

## E - Seismic Leap
| Steps | Expected |
|---|---|
| `far:500,minions:3,cast:e,wait:1,pos,estat` | she flies 500 units at speed 900 (lands after 0.56s). Sir Bonk in the center: 237.2 physical (290 + 0.8 x 106.9 = 375.5 before armor), `knockup 1.50s`, `stun 1.50s`. Minions: 375.5 in the center, or 243.4 (190 + 0.5 x 106.9), `stun 0.50s` and pushed 150 away in the outer ring |

## R - Hands On
| Steps | Expected |
|---|---|
| `far:300,cast:r,wait:1,pos,estat` | "grabs Sir Bonk and carries it 600"; no damage; afterwards B is about 186 units in front of A, 600 further than he was |
| `tp:1000/324,etp:1100/324,cast:r,wait:1,pos` | "carries it 247 into a wall", "slams Sir Bonk into the wall": 371.6 physical `ab:r` (400 + 0.8 x 106.9 + 1.2 x 85.6 = 588.2 before armor), `stun 1.50s` |
| `far:300,monster:baron,mcast:r,mhp` | `cast r at monster -> false` (epic monsters can't be grabbed), Baron untouched |

## Visual checks (with a window)
Run any line above without `--headless` to watch it. Stunned enemies get bronze rivets circling over the head,
slowed ones a dust ripple under the feet, W shows the bronze-gold ring and a gold flash on each hit she takes.

## Tooltips
`--steps=tips` prints the short texts with live numbers (level 11: Q 164, E 243 / 376, R 588, size +26%, attack range
189, splash radius 220, slow 26%) and the Shift texts.

## Bot match
```
godot --headless --path . -- --auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --blue_char=maul,ember,mender
    --red_char=maul,sir_bonk,gizmo --aitest=watch --every=120 --speed=8 --quit_at=600
```
No script errors.
