# Izzerator Izzetine the Unstable - scripted tests

Every command runs in the project folder (Godot 4.7.2, headless). Prefix:

```
godot --headless --path . -- --auto=practice --map=arena --char=izzetine --itemtest= --level=11
```

then add the `--steps=...` below. The enemy is Sir Bonk (MR 38.8 at level 11, so magic damage is multiplied by
100 / 138.8 = 0.7205). The default rune page gives 18 AP and +65 HP. Start every reaction test with `far:650` or more:
at the default 150 units the enemy stands inside his own puddle and inside Izzetine's reach at once.
(Headless Godot may print "corrupted size vs. prev_size" when it quits after an itemtest; that happens for every
character and is not from this kit.)

W picks: `cast:w` then `cmdarg:izz_pick=q` (Tap-Out, red), `cmdarg:izz_pick=e` (Draw-Go, blue) or
`cmdarg:izz_pick=w` (End Turn). In the game the Q / W / E keys or the three HUD buttons pick.

## Stats
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 625 (560 + 65 runes), mana 480, AD 52, AS 0.62, range 525, MS 335 |
| `--level=21 --steps=stats` | HP 2687, mana 1216, AD 115.1. The game grows stats on League's curve (level 18 = the sheet's linear numbers), so level 21 is a little above the sheet's 2520 HP / 1180 mana |

## Q (rank 5)
| Steps | Expected |
|---|---|
| `cast:q,wait:1` | Shock: 158.5 magic `aoe ab:q` (220 x 0.7205); R stack counter `izz_storm` 1 |
| `cast:w,cmdarg:izz_pick=e,cast:q,wait:1.5` | Thought Scour: 7 hits of 44.8 (62.2 x 0.7205), 0.1 s apart, each `slow:izz_scour_slow 1.00s 0.5`; the colour is used up (`izz_color` 0) |
| `far:700,cast:w,cmdarg:izz_pick=q,cast:q,wait:1.2` | Lightning Bolt: 0.5 s channel, then 204.9 (284.4 x 0.7205); Tap-Out cost 40 mana at once and 5% HP over 1.5 s |

## E (rank 5)
| Steps | Expected |
|---|---|
| `far:650,cast:e,wait:1` | Stifle: 0.6 s later 68.1 and `silence 0.50s`, a colorless puddle stays |
| `far:650,cast:w,cmdarg:izz_pick=e,cast:e` | Counterspell: at once 150.0, `stun:izz_counter 0.25s`, then `silence 0.50s`; the blue puddle slows 20% (`izz_pud_slow` every 0.5 s); W cooldown refunded |
| `far:650,cast:w,cmdarg:izz_pick=q,cast:e,wait:1.2` | Reiterate: 0.6 s later 172.9 and `slow 1.00s 0.15`, then the red puddle burns 16.0 every 0.5 s |

## Puddle reactions
| Steps | Expected |
|---|---|
| `far:650,cast:w,cmdarg:izz_pick=q,cast:e,wait:1.2,cast:q,wait:1.5` | Shock reaches the red puddle: 158.5 in its area, stacking burn 13.3 per 0.5 s, then the puddle re-fires a Shock 0.25 s later (another 158.5) |
| `far:650,cast:w,cmdarg:izz_pick=e,cast:e,wait:0.3,cast:w,cmdarg:izz_pick=e,cast:q,wait:2` | the first Scour missile pops the blue puddle: `stun:izz_blue_stun 1.00s`, then `slow:izz_blue_slow 3.00s 0.2`; Q damage reaches each enemy once per chain |
| `far:650,cast:e,wait:1,cast:q,wait:1` | the Shock flies through the colorless puddle: the puddle pops for 67.4 in 250 and the Shock flies on |

## R
| Steps | Expected |
|---|---|
| (after 5 casts) `cast:r,wait:1.3,kit,cast:q,wait:1.5,kit,wait:3.5,stats` | 1 s channel: `slow:izz_rch_slow 1.00s 0.66`, `unstoppable`, `invulnerable`; `izz_rep` = 5 stacks; the next Q is cast 5 extra times at 20% (31.7 each where a copy hits); 3 s after the channel `stun:izz_storm_stun 3.00s`; stacks reset to 0 |

R can be cast with 0 stacks (it then only gives the channel and the 3 s stun).
