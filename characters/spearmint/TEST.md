# Spearmint - scripted tests

Every command runs in the project folder (Godot 4.7.2, headless). Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=spearmint --itemtest= --level=11
```

then add the `--steps=...` below. `cmd:ranks` maxes all ranks (Q/W/E 5, R 3). The enemy is Sir Bonk (armor 58.3 at
level 11, so physical damage is multiplied by 100 / 158.3 = 0.632). The default rune page adds +65 HP (bonus HP),
+5.4 AD (bonus AD) and +13% attack speed.

At level 11 his passive amount is 26.14 = 25 (10 + 30 x 10/20) + 0.98 (1.5% of 65 bonus HP) + 0.16 (3% of 5.4 AD).
Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=spearmint` (E shows 0 damage
and R cast=false there because both are held/charged; the itemtests below cover them).

## Stats
| Command | Expected |
|---|---|
| `--steps=stats` | HP 1625 (580 + 98 x 10 + 65), mana 790, AD 97.4 (60 + 32 + 5.4), AS 0.81, armor 73, MR 48, MS 340, range 275 |

## Passive - Poking
| Steps | Expected |
|---|---|
| `cmd:ranks,far:650,cast_now:q,wait:0.6,pos,stats` | 0.2s startup, dash 300 (dist 650 -> 350); at the end of the dash the spearhead zone (the last 100 of the spear, 80 wide) catches him: 172.6 physical `ab:q` (273.2 before armor) and `stun 0.80s`; Q cooldown 6 |
| `cmd:ranks,far:500,cast_now:q,wait:0.6,pos` | an enemy the moving spear reaches before the end of the dash gets the shaft only: 86.3 physical and `slow 0.80s 0.3` (dist 500 -> 200) |
| `--level=16 --steps=cmd:ranks,far:900,assist,wait:0.5,astat` | the assist hit procs once (33.6), the kill twice (shield 100.9 = 33.6 + 67.3, stacked) |

## Q - Stabby
| Steps | Expected |
|---|---|
| `cmd:ranks,far:500,cast_now:q,wait:0.6,pos,stats` | 0.2s startup, then the spearhead: 172.6 physical `ab:q` (273.2 after armor) and `stun 0.80s`; he dashed 300 (dist 500 -> 200); `busy 0.10s` after the dash; Q cooldown 6 |
| `cmd:ranks,far:150,cast_now:q,wait:0.6,stats` | the shaft: 86.3 physical (half) and `slow 0.80s 0.3` |

## W - Slashy
| Steps | Expected |
|---|---|
| `cmd:ranks,far:300,cast_now:w,wait:0.1,stats,wait:1,stats,wait:1.5,stats,wait:3,stats` | 59.9 physical `aoe ab:w` (94.8 = 90 + 2.2 + 2.6); MS 589, 513, 435 (flat +400 falling to +100 over 2s, League soft caps), then 340 after 5s |
| `cmd:ranks,far:300,cast_now:w,wait:0.2,pos` | knocked back about 150 (dist 300 -> 462) |

## E - Impaley
| Steps | Expected |
|---|---|
| `cmd:ranks,far:900,cast_now:e,wait:0.8,release:e,wait:0.2,pos,wait:0.3,pos,wait:0.5,pos` | held 0.8s (MS 221 = 35% slower: 20% + 15% ramping with the charge), full range 1100: 72.9 physical (115.4) and `stun 0.30s`, then pulled 500 toward him (dist ~400, the pull carries over walls), `stun 0.20s` on arrival |
| `cmd:ranks,far:550,cast_now:e,wait:0.05,stats,release:e,wait:1.0` | damage ramps with the hold: a 0.05s hold (MS 267) hits for 41.3 (0.5 + 0.5 x charge of the full 72.9); a 0.4s hold at 900 hits for 58.3 |
| `cmd:ranks,far:300,cast_now:e,wait:0.2,release:e,wait:1.2,pos` | an enemy 300 away flips to his other side (B x 1200 -> 679) |
| `cmd:ranks,far:900,cast_now:e,wait:0.1,release:e,wait:1.2,pos` | a short hold (range ~580) misses an enemy 900 away |
| `cmd:ranks,far:900,cast_now:e,wait:4.3,astat` | held over 4s: cancelled, 35 mana back, E cooldown 5.5 (half) |

## R - Evisceratey (level 16)
| Steps | Expected |
|---|---|
| `--level=16 --steps=cmd:ranks,far:1500,ehp:0.5,ecursor:0/0,cast_now:r,wait:2.8` | stands still 2s, then 220.8 true (20% of missing HP) and 316.0 physical `ab:r`; one passive proc; `busy 0.30s` |
| `--level=16 --steps=cmd:ranks,far:1500,ecursor:0/600,cast_now:r,wait:2.6` | thrown at the cursor (600 to the side of the enemy): misses |

## Bots
`godot --headless --path . -- --auto=practice --map=arena --aitest=cast --char=spearmint --enemy=wynn --level=11 --secs=60`
prints how often the bot casts each ability.
