extends Node
## Lilly VFX capture harness (not part of the game). Plays every ability through the REAL kit (her character.json
## sends the "lilly" fx events) on the arena at game zoom and prints the frame span of each shot, so
## tools/lilly_fx/capture.sh can cut a GIF + MP4 + contact sheet per shot from Godot's movie writer output.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/l/f.png res://tools/lilly_fx/preview.tscn -- --only=aa,q,z,w1,e,r
## Shots: side, aa, q (X on Sir Bonk + minions on the arms), qx (the same from the enemy client), z (marked minions
## die and rise, two zombies crumble), w1..w6 (pick UI -> held -> load -> throw -> impact per card; w4 kills a
## minion for the coin fountain, w6 splits to minions), wd (a loaded card burns at the 10 s timeout, shortened),
## e (E line, hands, hunt brand, hunting zombies' tethers), ee (enemy client), r (R on the enemy champion, ticks,
## dies -> thrall rises, order), ra (R on an ally, lethal hit -> stasis cocoon -> revive burst), dr (death, recall
## throne), crowd (2 Lillys + 24 zombies, Q/E/W/R at once: the budget log).
## Lilly uses her own sprite block when character.json has one; only a def without "sprite" gets the stand-in
## (tools/lilly_fx/standin.png, make_standin.py). LillyKit's "draw" hook is removed in the harness because LillyFx
## draws the card over her head and the pick UI (see the drop's NOTES.md).
## Prints "[lcap] <name> <start_frame> <end_frame>" and "[lcost]"/"[lcount]" budget lines.

var w: World
var c: Champion
var ally: Champion
var foe: Champion
var dummy: Unit
var frame := 0
var only := []
var base := Vector2.ZERO
var cam_off := Vector2(0, -40)
var cam_at = null
var crowd := false
var stock := false
var label: Label
var events: Array = []
var shot := ""
var shot_f0 := 0
var psum := [0, 0, 0, 0, 0]
var costs: Array[int] = []
var hold_foe := true


func _ready() -> void:
	LillyFx.profile = true
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,q,z,w1,e,r")).split(",")
	crowd = only.has("crowd")
	Game.cmdline = {"auto": "practice", "map": str(args.get("map", "arena")), "char": "lilly", "bots_red": "1",
		"red_char": str(args.get("red_char", "sir_bonk")), "bots_blue": "1",
		"blue_char": "lilly" if crowd else str(args.get("blue_char", "g"))}
	if not args.has("real"):
		_standin()
	stock = args.has("stock")
	if not stock:
		_final_hits(Game.characters.get("lilly", {}))
	add_child(load("res://scenes/main.tscn").instantiate())
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	label = Label.new()
	label.position = Vector2(16, 60)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	cl.add_child(label)
	LillyFx.trace = func(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		if k == "hit":
			k = "hit:" + str(d.get("s", ""))
			if events.size() > 0 and str(events[events.size() - 1][1]) == k:
				return
		events.append([frame, k])
		if events.size() > 7:
			events.pop_front()
	await _sec(1.0)
	w = Game.world
	c = w.local_champion
	w.cam_locked = true
	for ch in w.champions.values():
		ch.rune_state = null
		ch.rune_page = {"major": [], "minor": []}
		if ch != c:
			ch.brain = null
			ch.is_bot = false
		for k in (17 if crowd else 10):
			ch.cheat("level")   # level 11: up to 7 zombies (TEST.md runs at 11 too)
		ch.max_ranks()
		for s in ["q", "w", "e", "r"]:
			ch.ranks[s] = 5 if s != "r" else 3
		if str(ch.char_id) == "lilly":
			ch.hooks.erase("draw")   # LillyFx draws the held card and the pick UI
		if ch.team == 0 and ch != c:
			ally = ch
		elif ch.team == 1:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-300, 120)
	dummy = w.spawn("dummy", {"pos": base + Vector2(1400, -900), "hp": 1000000.0, "team": 1})
	_reset()
	await _sec(0.3)
	for name in only:
		shot = name
		shot_f0 = frame
		costs.clear()
		psum = [0, 0, 0, 0, 0]
		LillyFx.sub.clear()
		events.clear()
		match name:
			"side": await _side()
			"aa": await _aa()
			"q": await _q("q", false)
			"qx": await _q("qx", true)
			"z": await _z()
			"w1", "w2", "w3", "w4", "w5", "w6": await _w(name, int(name.substr(1)))
			"wd": await _wd()
			"e": await _e("e", false)
			"ee": await _e("ee", true)
			"r": await _r()
			"ra": await _ra()
			"dr": await _dr()
			"rc": await _rc()
			"zl": await _zl()
			"crowd": await _crowd()
			"ey": await _ey()
			"le": await _le()
			"hero": await _hero()
	var L := LillyFx.layer(w)
	print("[lcap] done ", frame, " peak_parts ", L.peak if L != null else 0, " lillyfx_peak_us ", L.peak_us if L != null else 0)
	get_tree().quit()


func _standin() -> void:
	var def: Dictionary = Game.characters.get("lilly", {})
	if def.is_empty() or def.get("sprite") != null:
		return
	var bytes := FileAccess.get_file_as_bytes("res://tools/lilly_fx/standin.png")
	if bytes.is_empty():
		return
	def.pack.files["standin.png"] = bytes
	var row := func(r: int, fps: float, extra: Dictionary) -> Dictionary:
		var d := {"sheet": "standin.png", "frame_width": 320, "frame_height": 440, "frames": 4, "fps": fps, "row": r,
			"anchor": [160, 410]}
		d.merge(extra)
		return d
	var spec := {"directions": 1, "scale": 0.5, "offset": [0, 40], "filter": "linear", "blend": 0.0, "animations": {
		"idle": row.call(0, 4.0, {}), "run": row.call(0, 8.0, {}), "attack": row.call(2, 10.0, {"hit": 2}),
		"attack2": row.call(2, 10.0, {"hit": 2}), "attack_finisher": row.call(2, 10.0, {"hit": 2}),
		"cast_q": row.call(1, 8.0, {"hit": 3}), "cast_w": row.call(1, 10.0, {}), "cast_e": row.call(2, 8.0, {"hit": 3}),
		"cast_r": row.call(2, 10.0, {"hit": 2}), "stun": row.call(0, 4.0, {}), "hurt": row.call(0, 12.0, {}),
		"death": row.call(0, 4.0, {}), "recall": row.call(0, 4.0, {})}}
	var errors := PackedStringArray()
	def.sprite = Content._sprite(spec, def, errors)
	if not errors.is_empty():
		print("[lcap] standin errors ", errors)


## Previews the final JSON state NOTES.md asks the lead for (in memory only): every Lilly damage effect, the cards'
## hit styles and the basic attack get hit style "none" (LillyFx draws all her impacts).
func _final_hits(d) -> void:
	if d is Dictionary:
		if str(d.get("type", "")) == "damage":
			d["vfx"] = "none"
		if d.has("hit_vfx") or d.has("projectile_speed"):
			d["hit_vfx"] = "none"
		if str(d.get("type", "")) == "beam":
			d["show"] = false   # E: LillyFx draws the line and the strike (the stock green beam would cover it)
		if d.has("short") and d.has("vfx"):
			d["vfx"] = "none"   # W card blocks: the thrown card's attack hit style
		for k in d.keys():
			if k == "pack" or k == "sprite" or k == "textures":
				continue
			_final_hits(d[k])
	elif d is Array:
		for e in d:
			_final_hits(e)


func _process(_d: float) -> void:
	frame += 1
	if w != null and is_instance_valid(c) and w.camera != null:
		w.camera.global_position = (cam_at if cam_at is Vector2 else c.global_position) + cam_off
	if w != null:
		for ch in w.champions.values():
			if ch != c and not crowd:
				ch.brain = null
				ch.is_bot = false
				if ch.team == 1:
					ch.attack_target = null
					ch.move_goal = null
					ch.amove = null
					ch.path = PackedVector2Array()
		if hold_foe and is_instance_valid(foe) and not foe.dead:
			foe.hp = maxf(foe.hp, foe.stats.max_hp * 0.6)
		if is_instance_valid(dummy):
			dummy.hp = 1000000.0 if dummy.hp > 0.0 else dummy.hp
		for u in w.units:
			# final look: the zombie's stock "claw" hit sprite is replaced by LillyFx's rake (lead removes it in lilly_zombie.gd)
			if u is LillyZombie and not stock and u.attack_def != null:
				u.attack_def.hit_vfx = "none"
			if u is Minion and not u.dead:
				u.move_goal = null
				u.attack_target = null
				if u.get("path") != null:
					u.path = PackedVector2Array()
	var L2 := LillyFx.layer(w) if w != null else null
	if L2 != null:
		costs.append(L2.last_us)
		for k in 5:
			psum[k] += int(L2.prof[k])
	if label != null and w != null:
		var txt := "%s   frame %d   t %.2f s   client: %s" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0,
			"Lilly's team" if w.local_team == c.team else "ENEMY team"]
		if L2 != null:
			txt += "   fx records %d" % L2.parts.size()
		for e in events:
			txt += "\n  %+.2f s  %s" % [(int(e[0]) - shot_f0) / 30.0, str(e[1])]
		label.text = txt
	if w != null and frame % 15 == 0 and L2 != null:
		print("[lcount] f=%d shot=%s parts=%d peak=%d fx_us=%d zombies=%d" % [frame, shot, L2.parts.size(), L2.peak, L2.last_us, L2.zombies.size()])


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	for ch in w.champions.values():
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.mana = 99999.0
		ch.hp = ch.stats.max_hp
		ch.attack_target = null
	w.test_aim = null
	for ch in w.champions.values():
		ch.command("stop", [])
	cam_at = null
	cam_off = Vector2(0, -40)
	hold_foe = true
	LillyFx.mouse_override = Vector2.INF
	c.attack_target = null
	c.teleport(base)
	c.face_angle = 0.0
	if is_instance_valid(ally) and not ally.dead:
		ally.teleport(base + Vector2(-900, 600))
	if is_instance_valid(foe) and not foe.dead:
		foe.teleport(base + Vector2(1200, -700))
	for u in w.units.duplicate():
		if (u is Minion or u is LillyZombie) and not u.dead:
			u.die(null)


func _mark(name: String, f0: int) -> void:
	print("[lcap] %s %d %d" % [name, f0, frame])
	if costs.size() > 4:
		var sc := costs.duplicate()
		sc.sort()
		var n := sc.size()
		print("[lcost] %s frames=%d p50=%dus p90=%dus p99=%dus max=%dus" % [name, n, sc[n / 2], sc[n * 9 / 10],
			sc[mini(n - 1, n * 99 / 100)], sc[n - 1]])
		var subs := []
		for k in LillyFx.sub:
			subs.append("%s=%d" % [k, int(LillyFx.sub[k]) / n])
		print("[lcost] %s mean per section us: %s" % [name, " ".join(subs)])
		print("[lcost] %s mean split update/ground/body/glow/ui us = %s" % [name, str(psum.map(func(v): return v / n))])
	costs.clear()


func _minions(at: Vector2, n: int, radius: float, team := 1) -> Array:
	var out := []
	for k in n:
		var ang := TAU * k / maxf(n, 1.0)
		out.append(w.spawn("minion", {"team": team, "lane": 0, "type": "melee" if k % 3 != 2 else "caster",
			"pos": at + Vector2(cos(ang), sin(ang) * 0.7) * radius, "scale": 1.0}))
	return out


func _kill_minions() -> void:
	for u in w.units.duplicate():
		if u is Minion and u.team != c.team and not u.dead:
			u.take_damage(99999.0, c, "true", {"raw": true})


func _zombies(n: int, around: Vector2, owner: Champion = null) -> Array:
	var o: Champion = owner if owner != null else c
	var out := []
	for k in n:
		var ang := TAU * k / maxf(n, 1.0)
		out.append(LillyKit.raise_zombie(o, around + Vector2(cos(ang), sin(ang) * 0.6) * (70.0 + 30.0 * (k % 3))))
	return out


func _side() -> void:
	_reset()
	cam_at = base
	ally.teleport(base + Vector2(-190, 0))
	foe.teleport(base + Vector2(220, 0))
	await _sec(0.6)
	var f0 := frame
	await _sec(1.0)
	c.attack_target = foe
	await _sec(1.6)
	c.attack_target = null
	_mark("side", f0)


func _aa() -> void:
	_reset()
	foe.teleport(base + Vector2(420, 20))
	cam_at = base + Vector2(210, 0)
	await _sec(0.3)
	var f0 := frame
	c.attack_target = foe
	await _sec(3.4)
	c.attack_target = null
	await _sec(0.5)
	_mark("aa", f0)


## Q: Sir Bonk in the centre (stun chains), minions on three arms (marks + curse flames), one in a gap.
func _q(name: String, enemy_view: bool) -> void:
	_reset()
	var at := base + Vector2(480, 0)
	foe.teleport(at)
	cam_at = at + Vector2(0, -20)
	var ms := _minions(at, 0, 0.0)
	for k in 3:
		var a := PI * 0.25 + k * PI * 0.5
		ms.append(w.spawn("minion", {"team": 1, "lane": 0, "type": "melee", "pos": at + Vector2.from_angle(a) * 190.0, "scale": 1.0}))
	ms.append(w.spawn("minion", {"team": 1, "lane": 0, "type": "caster", "pos": at + Vector2(200, 0), "scale": 1.0}))
	if enemy_view:
		w.local_team = 1
	await _sec(0.4)
	var f0 := frame
	c.cast("q", at, foe.net_id)
	await _sec(3.6)
	w.local_team = 0
	_mark(name, f0)


## Passive: four marked minions die and rise as zombies; then two zombies crumble.
func _z() -> void:
	_reset()
	var at := base + Vector2(360, 0)
	cam_at = at + Vector2(-60, 0)
	foe.teleport(base + Vector2(1400, -700))
	_minions(at, 4, 110.0)
	await _sec(0.3)
	var f0 := frame
	c.cooldowns["q"] = 0.0
	c.cast("q", at, 0)
	await _sec(1.1)
	_kill_minions()
	await _sec(2.2)
	var zs := LillyKit.zombies_of(c)
	for k in mini(2, zs.size()):
		zs[k].die(null)
		await _sec(0.4)
	await _sec(1.2)
	_mark("z", f0)


## W with card n forced on the left: pick UI (cursor swings right then back left), release left = pick, held over her
## head, recast = load, attack = throw -> impact.
func _w(name: String, n: int) -> void:
	_reset()
	var at := base + Vector2(430, 0)
	foe.teleport(at)
	cam_at = base + Vector2(200, -30)
	var victim: Unit = foe
	if n == 4:
		var ms := _minions(at + Vector2(-60, 60), 1, 0.0)
		victim = ms[0]
		victim.hp = 30.0
	if n == 6:
		_minions(at, 4, 150.0)
	await _sec(0.3)
	var f0 := frame
	c.counters["lilly_force"] = float(n)
	var press := c.global_position + Vector2(40, -40)
	LillyFx.mouse_override = press + Vector2(30, 0)
	c.cooldowns["w"] = 0.0
	c.cast("w", press, 0)
	await _sec(0.45)
	LillyFx.mouse_override = press + Vector2(-40, 0)
	await _sec(0.5)
	c.command("slot_release", ["w", press + Vector2(-40, 0)])
	await _sec(1.4)
	c.cast("w", press, 0)
	await _sec(0.9)
	c.attack_target = victim
	await _sec(1.0)
	c.attack_target = null
	await _sec(1.4)
	c.counters["lilly_force"] = 0.0
	_mark(name, f0)


## W: a loaded card burns up at its timeout (shortened to 1.2 s in the harness).
func _wd() -> void:
	_reset()
	cam_at = base
	await _sec(0.3)
	var f0 := frame
	c.counters["lilly_force"] = 3.0
	var press := c.global_position + Vector2(40, -40)
	LillyFx.mouse_override = press + Vector2(-40, 0)
	c.cast("w", press, 0)
	await _sec(0.5)
	c.command("slot_release", ["w", press + Vector2(-40, 0)])
	await _sec(0.8)
	c.cast("w", press, 0)
	var st: Dictionary = LillyKit._state(c)
	st.until = w.time + 1.2
	await _sec(2.4)
	c.counters["lilly_force"] = 0.0
	_mark("wd", f0)


## E toward Sir Bonk 900 away (minions in the line), 6 zombies near her hunt him.
func _e(name: String, enemy_view: bool) -> void:
	_reset()
	var at := base + Vector2(900, -60)
	foe.teleport(at)
	_minions(base + Vector2(500, -30), 2, 60.0)
	_zombies(6, base + Vector2(-60, 40))
	cam_at = base + Vector2(420, -20)
	await _sec(0.8)
	if enemy_view:
		w.local_team = 1
	var f0 := frame
	w.test_aim = at
	c.cast("e", at, 0)
	await _sec(3.4)
	w.local_team = 0
	_mark(name, f0)


## Zombie eyes close-up (camera zoom 1.8, the max): 6 zombies idle in front of her (green eye glows at eye_L/eye_R), then an E
## on Sir Bonk south of them makes them hunt toward the camera (red-orange glows + ember streaks).
func _ey() -> void:
	_reset()
	var at := base + Vector2(60, 520)
	foe.teleport(at)
	_zombies(6, base + Vector2(0, 90))
	cam_at = base + Vector2(0, 150)
	w.cam_zoom = 1.8
	w.camera.zoom = Vector2(1.8, 1.8)
	await _sec(1.0)
	var f0 := frame
	await _sec(1.0)
	w.test_aim = at
	c.cast("e", at, 0)
	await _sec(2.4)
	_mark("ey", f0)
	w.cam_zoom = 0.8


## R on Sir Bonk: chain lash, rings + doom diamond, ticks; he dies marked -> thrall rises; recast orders it.
func _r() -> void:
	_reset()
	var at := base + Vector2(400, 0)
	foe.teleport(at)
	cam_at = base + Vector2(220, -20)
	await _sec(0.3)
	var f0 := frame
	c.cast("r", at, foe.net_id)
	await _sec(2.6)
	hold_foe = false
	foe.take_damage(999999.0, c, "true", {"raw": true})
	await _sec(2.6)
	dummy.teleport(base + Vector2(250, 260))
	c.cast("r", dummy.global_position, dummy.net_id)
	await _sec(1.4)
	c.cast("r", base + Vector2(100, -220), 0)
	await _sec(1.0)
	dummy.teleport(base + Vector2(1400, -900))
	var th = LillyKit.thrall_of(c)
	if th != null:
		th.die(null)
	await _sec(0.8)
	_mark("r", f0)
	if foe.dead:
		foe.respawn_timer = 0.0
		await _sec(0.5)


## R on the ally (G.): gold-white chains; a lethal hit -> stasis cocoon 4 s -> revive burst.
func _ra() -> void:
	_reset()
	ally.teleport(base + Vector2(260, 0))
	cam_at = base + Vector2(130, -20)
	await _sec(0.3)
	var f0 := frame
	c.cast("r", ally.global_position, ally.net_id)
	await _sec(1.4)
	ally.take_damage(999999.0, foe, "true", {"raw": true})
	await _sec(5.2)
	_mark("ra", f0)


## Death then recall: the veil glints and violet smoke escapes; after the respawn she recalls on her bone throne.
func _dr() -> void:
	_reset()
	cam_at = base
	await _sec(0.3)
	var f0 := frame
	c.take_damage(999999.0, foe, "true", {"raw": true})
	await _sec(2.0)
	c.respawn_timer = 0.0
	await _sec(0.6)
	c.teleport(base)
	cam_at = base
	c.command("recall", [])
	await _sec(3.2)
	c.command("stop", [])
	await _sec(1.0)
	_mark("dr", f0)


## Budget: 2 Lillys with 12 zombies each, both Q + E + R, zombies fighting Sir Bonk and minions.
func _crowd() -> void:
	_reset()
	var at := base + Vector2(500, 0)
	foe.teleport(at)
	ally.teleport(base + Vector2(-40, 220))
	cam_at = base + Vector2(240, 40)
	_zombies(12, base + Vector2(100, -60), c)
	_zombies(12, base + Vector2(100, 200), ally)
	_minions(at + Vector2(80, 40), 6, 120.0)
	await _sec(0.6)
	var f0 := frame
	c.cast("q", at, foe.net_id)
	ally.cast("q", at + Vector2(60, 80), 0)
	await _sec(0.8)
	c.cast("e", at, 0)
	await _sec(0.2)
	ally.cast("e", at, 0)
	await _sec(0.7)
	c.cast("r", at, foe.net_id)
	await _sec(5.0)
	_mark("crowd", f0)


## Recall to the end with 6 zombies: the zombies sink into violet grave-mist over the last second, then all go home.
func _rc() -> void:
	_reset()
	cam_at = base
	_zombies(6, base + Vector2(40, 30))
	await _sec(1.2)
	c.command("recall", [])
	await _sec(5.6)
	var f0 := frame
	await _sec(3.6)
	_mark("rc", f0)


## Low-level army clutter: she already has her maximum of zombies, a Q kills a wave of 6 marked minions, so 6 rise and
## the limit destroys as many at once (rise-then-destroyed zombies must give one small puff, not a rise + crumble pair).
func _zl() -> void:
	_reset()
	var at := base + Vector2(380, 0)
	cam_at = at + Vector2(-120, 0)
	foe.teleport(base + Vector2(1400, -700))
	_zombies(LillyKit.max_zombies(c), base + Vector2(-40, 0))
	await _sec(1.0)
	_minions(at, 6, 80.0)
	await _sec(0.3)
	var f0 := frame
	c.cooldowns["q"] = 0.0
	c.cast("q", at, 0)
	await _sec(1.0)
	_kill_minions()
	await _sec(2.4)
	_mark("zl", f0)


## Lilly's eyes close-up (zoom 1.8): facing the camera idle (violet glints), a Q toward the camera (brighter glints +
## cast light at her hands / veil), then she turns a full circle (glints hide when the eyes face away), then an E.
func _le() -> void:
	_reset()
	cam_at = base + Vector2(0, -50)
	w.cam_zoom = 1.8
	w.camera.zoom = Vector2(1.8, 1.8)
	foe.teleport(base + Vector2(60, 420))
	c.face_angle = PI * 0.5
	await _sec(0.6)
	var f0 := frame
	await _sec(0.8)
	w.test_aim = base + Vector2(0, 300)
	c.cast("q", base + Vector2(0, 300), 0)
	await _sec(1.3)
	for k in 8:
		c.face_angle = PI * 0.5 + TAU * (k + 1) / 8.0
		await _sec(0.35)
	w.test_aim = base + Vector2(80, 400)
	c.cast("e", base + Vector2(80, 400), 0)
	await _sec(1.4)
	_mark("le", f0)
	w.cam_zoom = 0.8


## PREVIEW hero shot (run at 1600x900+): Lilly with 4 zombies, a picked card floating over her, Q on minions.
func _hero() -> void:
	_reset()
	var at := base + Vector2(330, 50)
	cam_at = base + Vector2(170, 30)
	w.cam_zoom = 1.45
	w.camera.zoom = Vector2(1.45, 1.45)
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	var hidden := []
	for u in w.units:
		if not (u is Champion or u is Minion or u is LillyZombie) and u.visible and u != dummy:
			hidden.append([u, u.global_position])
			u.teleport(base + Vector2(-2000, -2000))
	foe.teleport(base + Vector2(1200, -700))
	_zombies(4, base + Vector2(-60, -30))
	await _sec(0.6)
	print("[dbg] hero zoom ", w.cam_zoom, " ", w.camera.zoom)
	var f0 := frame
	c.counters["lilly_force"] = 1.0
	var press := c.global_position + Vector2(40, -40)
	LillyFx.mouse_override = press + Vector2(30, 0)
	c.cooldowns["w"] = 0.0
	c.cast("w", press, 0)
	await _sec(0.45)
	c.command("slot_release", ["w", press + Vector2(30, 0)])
	await _sec(1.0)
	_minions(at, 4, 95.0)
	foe.teleport(at + Vector2(30, -10))
	c.face_angle = 0.3
	w.test_aim = at
	c.cast("q", at, 0)
	await _sec(2.0)
	c.counters["lilly_force"] = 0.0
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = true
	for e in hidden:
		if is_instance_valid(e[0]):
			e[0].teleport(e[1])
	_mark("hero", f0)
	w.cam_zoom = 0.8
