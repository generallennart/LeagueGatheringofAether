# Sion (peak era, patch 12.8): scripted tests with expected values

Run from the game folder (Godot 4.7.2 on PATH). Checked headless on branch `sion-polish`.

1. Kit selftest (all of Sion's rules, with exact numbers):
   `godot --headless --path . -- --auto=practice --map=arena --char=sion --selftest=sion` -> prints **`[sion] passed`**.
   It checks: tap Q 60.6 damage and no stun; full Q 161.8 + stun, only inside the axe area, cooldown starts on release;
   interrupted Q = 2 s cooldown; W stacks +4 / +15 / +15 (max HP 579); W shield **117.9** at rank 1 (60 + 10% max HP,
   patch 12.8), no early detonate, detonation 140, a broken shield can't detonate, expiry detonates; E 65 damage,
   slow, armor x0.8 and the minion hurled past E range; R ignores stuns/knockbacks, impacts a champion, steers,
   stops at walls, early recast keeps the cooldown; death -> rises after 1.5 s at 1.75 attack speed and 100% lifesteal,
   Death Surge shared by all keys, zombie decays, zombie death gives no second kill, permanent health kept.
2. `--itemtest= --level=18 --steps=stats` -> Sion **hp 1851** (545 + 17 x 73, +65 runes), mana **1044**, ms **345**.
3. `--itemtest= --level=11 --steps=cast:w,astat` -> `shield:sion_furnace` **366.8** (160 + 40% AP + 14% of 1250 HP), 6 s.
4. Look: pick Sion in practice: 16-direction sprites, Q charge cracks and eruption, W heat shell, E roar, R charge
   and slam, die once to see the cold-fire zombie form. `tools/sion_fx/capture.sh` records every effect to GIFs.
