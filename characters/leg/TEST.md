# Son Goku's Drittes Bein - scripted tests

NOT FOR COMPETITIVE PLAY. Nothing here is balanced, on purpose.

Every command runs in the project folder (Godot 4.7.2, headless). Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=leg --itemtest= --level=11
```

then add the `--steps=...` below. The enemy is Sir Bonk (armor 58.3 at level 11). All ranks are maxed (Q/W/E 5, R 3).
The default rune page adds +65 HP, +5.4 AD and +13% attack speed (they count as bonus stats). At level 11 the leg has
AD 295.4. `hits:1` first puts the leg in combat, so its aura doesn't decay during the test (out of combat it loses 3
per second). Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=leg`
(Q/W cast = true; E and R = false against the dummy: E's 1.25s wind-up outlasts the self-test, R needs aura).

## Stats (runes on top)
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 1065 (1000 + 65), AD 85.4 (80 + 5.4), AS 0.79 (0.70 + 13%), armor 50, MR 40, MS 325, range 150, mana 0 |
| `--level=18 --steps=stats` | HP 8715 (8650), AD 442.4 (437), AS 2.04 (1.805), armor 262.5, MR 261 |
| `--level=21 --steps=stats` | HP 10065 (10000), AD 505.4 (500), AS 2.26 (2.00), armor 300, MR 300, `leg_stat_sum` 11747.7 |

## Passive - Wide Putin
| Steps | Expected |
|---|---|
| `hits:3,kit,hits:10,kit,mhits:10,kit,wait:1.1,mhits:10,kit` | aura 6 (3 champion hits x 2), then 10 (capped at 10 per second), still 10 (the cap is reached), then 15 (minions: at most 5 per second) |
| `counter:leg_aura=50,wait:2,kit,hits:1,wait:4,kit,wait:2,kit` | out of combat: about 44 after 2s (-3 per second); a hit (+2) stops the decay for 5s; then it drops again |
| `hits:1,counter:leg_aura=60,self_cc:stun,stats,counter:leg_aura=40,self_cc:stun,stats` | at 60 aura: no stun in the statuses, MS 385 (325 + 60); at 40: `stun` lands |

## Q - Walk
| Steps | Expected |
|---|---|
| `far:200,pos,cast_now:q,wait:0.2,pos,wait:0.6,pos,stats,attack:1.5,stats` | "dashes 400", "grabs Sir Bonk", B is carried in front of A, then flung 300 further: 364.6 physical `ab:q` (400 + 0.6 x 295.4, after armor). Then `buff:leg_q_speed` (+60% fading over 1s), `stealth:leg_q_stealth` 3s, `buff:leg_q_ready`. The next attack deals its normal hit plus a bonus physical hit of 25% of `leg_bonus_stats`, and the stealth ends when it attacks |
| `tp:1000/324,etp:1060/324,cast_now:q,wait:1,pos` | slammed into the arena's wall: "lands in a wall (x1.50 damage)", 546.9 physical |
| `hits:1,counter:leg_aura=100,far:200,cast_now:q,wait:1,pos` | the dash is 800 long (400 + 4 per aura) |

## W - Jump
| Steps | Expected |
|---|---|
| `far:900,cast_now:w,wait:1.5,stats,try:q,cast_now:w,wait:0.6,pos,estat,stats` | 1.3s wind-up, "jumps into the sky", statuses `mark:sky_jump`, `untargetable`, `invulnerable`, `stealth`, `disarm`, `no_summoners`; `try q -> false`; the recast "falls toward (1800, 750)" with a 0.4s warning, "lands", 534.0 physical `aoe ab:w` (550 + 295.4, after armor) and `knockup 5.00s`; W cooldown 30 |
| `cast_now:w,wait:7.8,pos,stats` | no spot picked: "drops back where it jumped" 6s after the jump |
| `cast_now:w,wait:0.4,self_cc:silence,wait:1.5,stats` | "silence interrupts the W wind-up", no jump, W on its full cooldown |

## E - Kick
| Steps | Expected |
|---|---|
| `far:400,hits:1,counter:leg_aura=0,cast:e` | "spends 0", 239.1 true `ab:e` (180 + 0.2 x 295.4) |
| `far:400,hits:1,counter:leg_aura=12,cast:e` | "spends 10", 507.7 true (360 + 0.5 x 295.4), no knockback |
| `far:400,hits:1,counter:leg_aura=22,cast:e,pos` | "spends 20", 507.7 and B knocked about 400 away |
| `far:400,hits:1,counter:leg_aura=32,cast:e` | "spends 30", 507.7, knockback, `move_speed_bonus +0.5 fading over 1.50s` |
| `far:400,hits:1,counter:leg_aura=42,cast:e` | "spends 40", 1243.1 true (800 + 1.5 x 295.4), knockback, speed |
| `far:400,hits:1,counter:leg_aura=52,cast:e,kit` | "spends 50", "Sir Bonk is executed (no revive)", 1621.2 true raw (all his HP), speed; E's cooldown is 0 again |
| `--enemy_items=guardian_angel --steps=far:400,hits:1,counter:leg_aura=52,cast:e` | the same: there is NO `guardian_angel ... on lethal` proc line (compare `--steps=kill`, where it procs) |
| `far:400,monster:baron,hits:1,counter:leg_aura=52,mcast:e,mhp` | Baron executed: 14401.0 true, `dead=true` |

## R - White Beam
| Steps | Expected |
|---|---|
| `hits:1,counter:leg_aura=80,try:r,counter:leg_aura=81,try:r` | `false` at 80, `true` at 81 |
| `far:500,hits:1,counter:leg_aura=100,kit,cast_now:r,wait:5.3,kit` | "fires a beam: 5.00s, length 1537, width 150, 427.1 damage per second" (`leg_stat_sum` 6832.9 x 0.0625; length x 0.225), ticks of 106.8 true `aoe ab:r` every 0.25s, "the beam ends" 5s later; aura spent (it gains some back from the beam's own hits) |
| (level 21, no runes, no items, 100 aura) | 11777 stat points, 736 damage per second, 2650 range (tripled from the original spec) |

## Tooltips
`--steps=tips` prints the short texts with live numbers and the Shift texts.

## Bot match
```
godot --headless --path . -- --auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --blue_char=leg,ember,mender
    --red_char=leg,sir_bonk,gizmo --aitest=watch --every=120 --speed=8 --quit_at=600
```
No script errors.
