# Poke-Mage - scripted tests

Every command runs in the project folder (Godot 4.7.2, headless). Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=pokemage --itemtest= --level=11
```

then add the `--steps=...` below. `cmd:ranks` maxes all ranks (Q/W/E 5, R 3). The enemy is Sir Bonk (MR 38.8 at level
11, so magic damage is x 100 / 138.8; armor 58.3). The default rune page adds +65 HP, 18 AP and 10 ability haste.
`press:r` is a real key press (the "cast" command); `cast_now` refills mana and resets the cooldown first.
Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=pokemage` (E and R need an
enemy champion, so they show cast=false against the dummy; that is expected).

## Stats
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 675 (610 + 65), mana 400, AD 53, AS 0.625, range 400 (G 2026-12-19: about E range, center to center), armor 22, MR 30, MS 330 |
| `--level=11 --steps=stats` | HP 1525, mana 650, AD 78.0, AS 0.73, armor 59.5, MR 40.8 |
| `--level=21 --steps=stats` | HP 2714 (2650 + 65, rounding), mana 1000, AD 113, AS 0.87, armor 112, MR 56, verified (the designer's level 21 numbers; per-level growth was set so the engine's growth curve lands on them) |

## Passive - Pokey Stick + Q - There
| Steps | Expected |
|---|---|
| `cmd:ranks,far:450,attack:1,wait:0.3,cast_now:q,wait:1.0,cast_now:q,wait:0.6,kit` | the attack (49.3 physical) marks; the first Q deals 381.2 magic `ab:q` (529 = 520 + 50% of 18 AP) and the mark explodes for 85.9 `proc ab:q` (7.36% of 1620 = 4-10% at level 11 + 2% per 100 AP); the second Q deals 381.2 and places no mark (the enemy is on the 25s re-mark cooldown): `pm_booms` 1, `pm_marks` 0 |

## W - Tap Tap (Tap Tap Tap)
| Steps | Expected |
|---|---|
| `cmd:ranks,far:1500,cast_now:w,wait:2.0,kit` | 0.25s cast, then three taps 0.4s apart (0.8 / 1.2 / 1.6s): 134.2 magic `aoe ab:w` each (186.3 = 180 + 35% AP). Taps mark but never detonate: `pm_marks` 1, no explosion |
| same at rank 4 (`--steps=cmd:ranks` then `cmdarg:rank_down`... or a level 9 bot) | only two taps (0.8 and 1.6s) |

## E - You
| Steps | Expected |
|---|---|
| `cmd:ranks,far:400,attack:1,wait:0.3,pos,cast_now:e,wait:0.25,pos,estat,wait:0.7,pos,estat,wait:1.0,estat` | 0.2s cast, 47.1 magic `ab:e` (60 + 30% AP) and the attack mark explodes for 85.9; stun 0.9s (0.4 push + 0.5); the enemy moves from 400 to 900 away (500 units in 0.4s); after the stun `slow 1.50s 0.25` (MS 255) |

## R - Poke
| Steps | Expected |
|---|---|
| `cmd:ranks,far:1200,cast_now:r,wait:2.05,press:r,wait:0.05,cast_now:q,wait:0.6` | channel `pm_r` starts, the target is revealed every 0.1s, 60.2 magic `ab:r` at 1.0s and 2.0s (80 + 20% AP), ~30 mana per second; `press:r` ends it ("recast") and gives `busy:pm_r_stop 0.10s` |
| `cmd:ranks,far:1000,minions:4,cast_now:r,wait:2.1` | a minion stands on the line: the ticks hit the Melee Minion (83.6) instead of Sir Bonk |
| `cmd:ranks,far:1200,ehp:0.02,cast_now:r,wait:1.3` | the first tick kills Sir Bonk and the channel ends ("target") |

Bots: `--aitest=cast --char=pokemage --enemy=sir_bonk` casts all four (CharBot `_pokemage` runs R).

## Voice (placeholder clips by G, 2026-12-19)
`--itemtest= --level=11 --steps=wait:7,press:q,press:q,press:q,wait:6,press:w,press:w,wait:6,press:e,press:e,wait:6,hurtt:600,wait:6,hurtt:99999,wait:60`
prints `[voice]` lines: select at 1 s, hurt (owie), death, respawn (im back). Ability lines are by chance.
Spam test (60 rounds of press:q,wait:0.5,press:w,press:e at level 18): 3 ability lines in 60 s, verified.
Taunt (J key, or `cmd:voice`): plays "hahaa" + the taunt animation on every press, no cooldown (G 2026-12-19), verified 3 presses in 0.2 s.
