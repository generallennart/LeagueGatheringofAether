# Margulon: scripted tests

All runs: `godot --headless --path . -- --auto=practice --map=arena --itemtest=none --char=margulon <args>`
(enemy Sir Bonk, level 11 unless `--level` is given, default runes). Lines starting `[kit]` come from MargulonKit.
Numbers below were measured on Godot 4.7.2; small timing differences (±0.02 s) are frame rounding.

## 1. Tooltips (both versions)
`--steps=tips`
- Q short ends "explodes for 304 magic damage in a large area." (rank 5 at level 11: 290 + 75% of 18 AP)
- E short "deals 518 magic damage", R short "fires 60 shots ... each dealing 41 magic damage".
- Shift texts are the spec's PART 2 word for word.

## 2. Passive: bursts of four, AP bulk
`--steps=far:400,attack:2`
- One `fires a burst of 4 ... over 0.44s` (0.5 s x 0.50 / 0.57 AS), four `bullet N hits Sir Bonk` about 0.15 s apart.
- Each bullet: 30% AD physical + 5% AP magic (0.6 at 18 AP); only the first is tagged `attack`.
`--level=1 --itemtest=rabadons_deathcap --steps=wait:0.2,stats`
- `ap 193.2`, `hp 976` (725 + 1.3 x 193.2), `armor 45.6` (34 + 0.06 x 193.2), `mr 43.6`, `as 0.50`, `ad 45.0`, `ms 325`, `range 400`.

## 3. Q Fireball
Impact: `--level=1 --itemtest=rabadons_deathcap --steps=far:700,cast:q,wait:2`
- `throws a grenade 700 units`, then `the grenade hits Sir Bonk in flight` (he stands on the path), `Sir Bonk gets stun 0.75s`,
  and the blast at once: `325.5 magic aoe ab:q` (max ranks: 230 + 1.0 x 193.2, after 30 MR).
Landing fuse: `--steps=far:1200,cast:q,wait:3` (target out of range, the grenade lands short of him)
Wall bounce: `--steps=etp:3000/1400,tp:1000/250,cast_at:q/0/-950,wait:4` -> `throws a grenade 1300 units (1 bounce(s))`
(950 aimed + 350 for the first bounce; then +200 / 100 / 50 / 25). Contact: hit_width 12 + 25% of the champion radius.
- `the grenade lands, fuse 0.35s`, explodes 0.35-0.37 s later after a short hop.
Range: 850 at level 1 up to 1050 at level 18 (967 at level 11). Wall bounce: next to a wall shows `(1 bounce(s))`.

## 4. W Channeled Will (rank 5, no time limit, no cap)
`--steps=far:600,cast:w,wait:12,astat,try:w,wait:1.2,astat`
- `locks onto Sir Bonk (no time limit)`; burst lengths keep shrinking (0.18 s -> 0.15 s near 12 s), the attack speed cap is
  lifted while locked. Move speed after 12 s about 142 (slow 15% + 5%/s, up to 95%).
- `try:w` -> `lock ends (recast)`, then no attacks for 1 s. A stun pauses the bursts; a silence ends the lock.

## 5. E Magic Missile (press_cast: hold E, release fires)
Homing: `--steps=far:900,ecursor:0/0,cast_now:e,wait:1,release:e/0,wait:2.5,astat`
- `aims the rocket launcher`, `locks the rocket onto Sir Bonk` ~0.47 s later, release -> `fires a homing rocket`
  (40 mana), `the rocket ignites` ~0.37 s later, explodes `(hit Sir Bonk)` for 373 magic. Cooldown ~14.8 left.
Early release: `--steps=far:900,cast_now:e,wait:0.2,release:e/0,wait:2` -> fires at the arm time (0.6 s x AS factor,
  0.53 s here), not at the release.
Steered: `--steps=far:900,cursor:1500/300,cast_now:e,wait:0.3,release:e/0,wait:1.5,try:e`
- `fires a steered rocket`, ignites, `try:e` -> `explodes (recast)`, then the end lag.
Abort: `--steps=far:900,cast_now:e,wait:0.5,cmd:stop,astat` -> `puts the launcher away (stop), cooldown 5.0`,
  `busy:mg_e_away` for 0.35 s, no mana back. move / attack / amove abort the same way.
Lock reach 1450 from Margulon; lock tolerance 120 + 10% of the Margulon-to-cursor distance. Homing rockets explode in
place 4 s after ignition.

## 6. R Summon Familiar
`--level=1 --itemtest=rabadons_deathcap --steps=far:700,cast:r,wait:4`
- (max ranks) `calls a gunship ... (radius 900, 180 shots, 18.5s)` 0.5 s after the cast, first shot 0.6 s later, then
  one every 1 / (10 + 0.8 x AP / 100) s (at most 14 a second). Vision over the whole circle.

## 7. Cast buffer
`--steps=far:400,attack:0.5,try:q,wait:2`
- `buffers Q until the lock window ends`, then `casts buffered Q -> true` right as the burst's recovery ends.
