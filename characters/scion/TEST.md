# Scion (1:1 copy of Sion, patch 12.8): scripted tests with expected values

Run from the game folder (Godot 4.7.2 on PATH). Every hit and status is printed (`[dmg]`, `[status]`, `[itemtest]`
lines). **All numbers below come from running these exact commands headless** on branch `sion-polish` (kit worker,
2026-12-06).

**G's deliberate deviation:** `rules.q_startup` = **0.1 s** (character.json): Q's charge (and its telegraph) starts
0.1 s after the key press. League has no such delay; set it to 0 for the exact League timing. Every Q time below
counts the charge from the end of that delay.

## 1. Kit selftest
`godot --headless --path . -- --auto=practice --map=arena --char=scion --selftest=scion` -> prints **`[scion] passed`**
(rank 1 everywhere, level 1, no runes: AD 68). It checks, with these printed values:
- stats: attack range **175**, windup **24.909%**, `q_startup` 0.1.
- Q zone (`SionKit.q_zone`): reach in front of his centre **500 / 675 / 850** at 0 / 1 / 2 s (outer radius from the
  apex 1300 / 1475 / 1650 = `center_max`, step 0 / 4 / 8, ready from 1 s), 543.75 at 0.25 s; the cone itself (`outer`)
  ends 1550 from the apex (750 in front, 12.8 castConeDistance); the hit test counts the centre for the reach, the edge
  for the 16 degree cone, and cuts the inner 720 (units behind him). Sir Bonk (radius 80) at 845 in front is missed.
- Q damage steps: **60.6** (tap) / **85.9** (0.6 s, step 2) / 111.2 (1 s) / **161.8** (2 s, + stun, 2.03 s of it left
  when checked); a dummy 350 to the side is never hit; tap = 50% slow 0.25 s, no stun.
- 0.25 s after the release nothing can be done, **W included** (12.8 bug); during the charge W and Ghost work, Flash
  and E don't; attack-move during the charge releases it (step 1: **73.25**); an interruption = 2 s cooldown.
- W: +4 / +15 / +15 stacks (max HP 579), shield 117.9, no detonation before 3 s, detonation **140** on both dummies
  (radius 525); W's cooldown is **0 while the shield holds** and **15** right at the detonation; a break starts it too
  (> 14.9 right after); expiry detonates; **dying with the shield up detonates it (140)**.
- E: 65 magic to the champion, slow, armor 32 -> **25.6** (x0.8), the minion it hits is stunned and flies to x **2300**;
  for 0.25 s after the missile no attack (lockout); a Q cast in it charges, and a move command in the 0.25 s after
  the lockout ends the charge at once (12.8 bug); raptors and
  minions can be hurled, drakes can't.
- R: speed 345 / 345 (0.09 s) / 385 (0.1 s) / 745 (1 s) / 945 (1.5 s) / **950** cap; stun tiers collision
  **0.25 / 0.75 / 1.25 / 1.75**, leap **0.75 / 1.083 / 1.417 / 1.75**; no movement in the first 0.05 s; ignores stuns and
  knockbacks, ghosted, early recast refused, E in the first 0.25 s keeps the camera free; into a champion after
  **0.88 s**: immediate slam, stun **0.23 s left** (0.25), cooldown **140** from the end; steering **9.13 degrees in
  1.10 s** (8.3/s), the camera follows, recast leaps **300.0** units and slams; R then Q at once: forced leap, stun
  **0.73 s left** (0.75); terrain: stops at x **742**, Sion stunned **0.50 s**; a turret does not stop it.
- Zombie: 0 mana, 1.75 attack speed, 100% life steal, ghosted, 60 s cap (the test shortens it: dies at 0); no
  summoner spells, no shop, `heal(100)` = 0; attack of 50 on hits: dummy **125** (50 + 75 cap), life steal **50.00**
  (the on-hit bonus is excluded), turret **35.71** (no bonus), inhibitor **104.17** (bonus applies, 12.8 bug),
  champion 79.17; Death Surge 0.67 -> 0.59 after 0.264 s -> 0.03 -> 0 at 2.376 s; decay ticks 2 / 3.4 (level 1),
  19 / 45.6 (level 18, ticks 1 and 3); one kill only; permanent health kept.

## 2. Item test scripts
Common start: `godot --headless --path . -- --auto=practice --map=arena --char=scion --itemtest= --steps=...`
(level 11, Q/W/E rank 5, R rank 3, the default rune page: Sion AD **103.1** (no bonus AD), AP **79.2**, HP 1250; enemy
Sir Bonk HP 1620, armor 58.3 (physical x0.6317), MR 38.8 (magic x0.7205)).

| # | steps | expected |
|---|---|---|
| 1 | `--level=18`, `stats` | HP **1851** (545 + 17 x 73, +65 runes), mana **1044**, AD **136**, AS 0.92, armor 83, MR 53.2, ms **345**, range **175** |
| 2 | `cast_now:q,cmdarg:sion_release=x,wait:0.5,estat,astat` | tap: **118.3** physical (187.3 x 0.6317) 0.1 s after the press, `slow 0.25s 0.5`, no stun; Q cooldown **5.4** at astat (6 s from the release) |
| 3 | `cast_now:q,wait:2.2,estat` | auto-release at 2 s of charge (t 2.70): **355.0** (562.0 x 0.6317), `stun 2.25s` |
| 4 | `cast_now:q,wait:1.1,amove:0,wait:0.05,estat` | the attack-move releases it at ~1.05 s (step 4): **236.6**, `stun 1.25s` |
| 5 | `cast_now:e,wait:0.3,astat,cast_now:q,wait:0.2,walk:0/0/0.1,wait:0.1,estat,astat` | E **179.1** magic, `slow 2.50s 0.6`, `buff:sion_roar 4.00s` (armor x0.8); the Q cast inside E's lockout charges normally; the move command in the 0.25 s after the lockout ends it at once (12.8 bug): **127.7** at t 1.22 (the tap on the shredded armor), only `slow 0.25s`; Q cooldown 5.8 |
| 6 | `cast_now:w,wait:3.5,astat,try:w,astat` | shield **366.8** (160 + 40% AP + 14% of 1250); W cooldown **0.0** while it holds; recast: **287.2** magic (140 + 31.7 + 14% of 1620, x0.7205), W cooldown **10.9** right after (11 s from the detonation) |
| 7 | `cast_now:w,wait:1,hurtt:600,wait:0.1,astat` | 600 true damage breaks the shield (no blast); W cooldown **10.6** at astat (started at the break) |
| 8 | `monster:raptor,mcast:e,wait:0.3,mhp` | Raptor **248.6** magic, `slow 2.50s`, `buff:sion_roar 4.00s`, **`stun 0.75s`** (hurled), HP 151.4/400 after |
| 9 | `far:600,cast_now:r,wait:1.5,estat,astat` | the charge hits Sir Bonk after ~0.88 s: **423.7** (670.7 x 0.6317), `stun 0.25s` (collision tier under 1 s); R cooldown **59.4** at astat (60 s from the slam) |
| 10 | `far:3000,cursor:0/-2000,cast_now:r,wait:1.2,pos,try:r,wait:0.6,pos,astat` | before the recast A at **(1582, 681)** (turning up at 8.3 deg/s); the recast leaps to **(1877, 630)** (300 units) |
| 11 | `far:330,cast_now:r,try:q,wait:0.7,estat,astat` | Q within 0.25 s: forced leap; slam at t 1.22 (0.55 s later): **284.2** (450 x 0.6317, minimum), **`stun 0.75s`** (12.8 bug); Q not used (cooldown 0) |
| 12 | `far:3000,tp:640/380,cursor:600/0,cast_now:r,wait:0.4,astat,pos` | runs into the wall: stops at **(742, 389)**, Sion has `stun` (0.4 s left of 0.5), R cooldown 59.9 |
| 13 | `hurtt:5000,wait:1.6,astat,stats,cast_now:q,walk:600/0/2.5` | dies, rises after 1.5 s: mana **1** (0 at rise + regen), AS **1.75**, ls **1.00**; Death Surge: move speed bonus **0.51 / 0.43 / 0.27 / 0.11 / 0.00** at 0.55 / 1.05 / 1.55 / 2.05 / 2.55 s (67%, -8 points every 0.264 s), ms 490 / 477 / 434 / 383 / 345 |

## 3. Bots
`--auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --aitest=watch --bot_char=scion --speed=8 --every=120`:
10 game minutes, six Sion bots, no script errors; they cast Q (released after 1.25 s of charge), W, E and R (R steered
at the nearest champion ahead, recast when it slips past or after 3 s with nobody ahead).

## 4. Not copied
The 12.8 "can't attack for 0.25 s after entering champion combat" bug is in (SionKit.combat_attack_lock). The random
"attacks sometimes cancel themselves" bug is not copied (no reproducible rule is documented). The kit worker's `KIT.md` lists every mechanic and what is not done.

## 5. Look
Pick Scion in practice: 16-direction sprites, Q charge and eruption, W heat shell, E roar, R charge and slam, die once
to see the zombie form. `tools/sion_fx/capture.sh` records every effect to GIFs.
