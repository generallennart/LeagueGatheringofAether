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
- One `fires a burst of 4 ... over 0.44s` (0.5 s x 0.55 / 0.62 AS), four `bullet N hits Sir Bonk` about 0.15 s apart.
- Each bullet: 16.0 physical (33% of 76.6 AD after 58 armor) + 0.6 magic; only the first is tagged `attack`.
`--level=1 --itemtest=rabadons_deathcap --steps=wait:0.2,stats`
- `ap 193.2` ((18 + 120) x 1.4), `hp 1014` (725 before AP, i.e. 660 + rune shard, + 1.5 x 193.2), `armor 49.5` (34 + 0.08 x 193.2), `mr 47.5`.

## 3. Q Fireball
`--level=1 --itemtest=rabadons_deathcap --steps=far:700,cast:q,wait:2`
- `throws a grenade 700 units (0 bounce(s)), 0.89s` at t+0.4 (cast time), explodes 0.89 s later.
- Sir Bonk takes `334.5 magic aoe ab:q` (the harness gives max ranks: 290 + 0.75 x 193.2 = 434.9, after his 30 MR).
Wall bounce: `--steps=tp:X/Y,...` next to a wall shows `(1 bounce(s))` and a `q_bounce` point.

## 4. W Channeled Will (rank 5, no time limit)
`--steps=far:600,cast:w,wait:3,try:w,wait:1.2,astat`
- `locks onto Sir Bonk (no time limit)`, first burst 0.02 s later, bursts every 1/AS with AS ramping
  (burst lengths 0.38, 0.34, 0.31, 0.28 s).
- `try:w` -> `lock ends (recast) after 4.5s; cooldown 10.9` (12 s with 10 haste), then no attacks for 1 s.

## 5. E Magic Missile
Homing: `--steps=far:900,ecursor:0/0,cast_now:e,wait:1,try:e,wait:2.5,astat`
- `aims the rocket launcher`, `locks the rocket onto Sir Bonk` 0.75 s later, `fires a homing rocket`,
  explodes `(hit Sir Bonk)` about 0.8 s later for 373 magic. Cooldown starts at the explosion (~14.6 left 1.8 s later).
Steered: `--steps=far:900,cursor:1500/300,cast_now:e,wait:0.3,try:e,wait:1.5,try:e`
- `fires a steered rocket`, second `try:e` -> `explodes (recast)`, then 1 s end lag.
Cancel: `--steps=far:900,cast_now:e,wait:0.5,cmd:stop,astat` -> `puts the launcher away (cancelled, 100 mana back)`, E cooldown 0.8 s left.
Lock range: an enemy farther than 1300 from Margulon can't be locked (the shot goes out steered).
Homing rockets explode in place after 4 s.

## 6. R Summon Familiar
`--level=1 --itemtest=rabadons_deathcap --steps=far:700,cast:r,wait:4`
- (max ranks) `calls a gunship ... (radius 900, 60 shots, 12s)` 0.5 s
  after the cast, first shot 0.6 s later, then one every 0.2 s, each `46.9 magic ab:r` ((40 + 0.08 x 193.2) after 30 MR).

## 7. Cast buffer
`--steps=far:400,attack:0.5,try:q,wait:2`
- `buffers Q until the lock window ends`, then `casts buffered Q -> true` right as the burst's recovery ends.
