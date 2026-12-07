extends Node
## Hackan VFX capture harness (not part of the game). Plays every ability through the REAL kit and character.json
## (HackanKit sends the "hkfx" / "hk_state" events) on the arena at game zoom, without rune pages, and prints the frame
## span of each shot so tools/hackan_fx/capture.sh can cut a GIF + MP4 + contact sheet per shot from the movie writer.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 \
##       --write-movie /tmp/hk/f.png res://tools/hackan_fx/preview.tscn -- --only=aa,qs,w
## Shots: dbg (sockets on him in 8 directions), side (scale next to G./the enemy), aa (basic attacks + lifesteal),
## aar (the same in R: doubled motes), qs (Q standing: charge + sweep + X cuts on an enemy in the sweet spot),
## qr (Q while running: scrape sparks + groove), qx (Q seen by the enemy team: no sweet spot), w (shell: hits crack it,
## his attacks pulse it, then it shatters), e (raise + fissure + slowed victim walking away), ee (E seen by the enemy
## team), r (activation + 10 s aura while running and attacking, then the end), low (20% HP: vapor, glow, regen),
## death, five (5 Hackans casting everything: budget log).
## Prints "[hkcap] <name> <f0> <f1>", "[hkcount] ..." and "[hkcost] ..." (HackanFx CPU per frame).

var w: World
var c: Champion
var foe: Unit
var frame := 0
var only := []
var base := Vector2.ZERO
var cam_off := Vector2(0, -40)
var cam_at = null
var label: Label
var events: Array = []
var shot := ""
var shot_f0 := 0
var costs: Array[int] = []
var foe_free := false
var keep_hp := true
var dbg: SockDbg


func _ready() -> void:
	HackanFx.profile = true
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,aar,qs,qr,w,e,ee,r,low,death")).split(",")
	var five := only.has("five")
	# the death shot kills an ALLIED Hackan (the local champion dying would grey the screen)
	Game.cmdline = {"auto": "practice", "map": str(args.get("map", "arena")), "char": "hackan", "bots_red": "1",
		"red_char": str(args.get("red_char", "g")), "bots_blue": "4" if five else "1",
		"blue_char": "hackan" if (five or only.has("death")) else str(args.get("blue_char", "margulon"))}
	if not args.has("stock"):
		_final_json(Game.characters.get("hackan", {}))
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
	HackanFx.trace = func(d: Dictionary) -> void:
		events.append([frame, str(d.get("k", ""))])
		if events.size() > 6:
			events.pop_front()
	await _sec(1.0)
	w = Game.world
	c = w.local_champion
	w.cam_locked = true
	for ch in w.champions.values():
		ch.rune_state = null                      # no rune pages: rune procs are engine visuals, not Hackan's
		ch.rune_page = {"major": [], "minor": []}
		if ch != c:
			ch.brain = null
			ch.is_bot = false
		ch.max_ranks()
		for s in ["q", "w", "e", "r"]:
			ch.ranks[s] = 5 if s != "r" else 3
		if ch.team == 1:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-300, 120)
	if args.has("dbg") or only.has("dbg"):
		dbg = SockDbg.new()
		dbg.u = c
		dbg.z_index = 4000
		c.get_parent().add_child(dbg)
	_reset()
	await _sec(0.3)
	for name in only:
		shot = name
		shot_f0 = frame
		costs.clear()
		events.clear()
		var L0 := HackanFx.layer(w)
		if L0 != null:
			L0.prof = [0, 0, 0, 0]
		match name:
			"dbg": await _dbg()
			"side": await _side()
			"aa": await _aa("aa", false)
			"aar": await _aa("aar", true)
			"qs": await _q("qs", false, false)
			"qr": await _q("qr", true, false)
			"qx": await _q("qx", false, true)
			"w": await _w()
			"e": await _e("e", false)
			"ee": await _e("ee", true)
			"r": await _r()
			"low": await _low()
			"death": await _death()
			"five": await _five()
	var L := HackanFx.layer(w)
	if L != null and "kprof" in L:
		print("[hkprof] ", str(L.kprof))
	print("[hkcap] done ", frame, " peak_parts ", L.peak if L != null else 0, " peak_us ", L.peak_us if L != null else 0)
	get_tree().quit()


## Previews the JSON state NOTES.md asks the lead for (in memory only): HackanFx draws every impact, so the basic
## attack and the Q/E damage get hit style "none" (set, never removed: a missing key falls back to the engine star),
## and the W shield is "quiet" (no engine glass circle / guard pose; the iron-blood shell is the shield).
func _final_json(d) -> void:
	if d is Dictionary:
		if str(d.get("type", "")) == "damage" and d.has("vfx"):
			d["vfx"] = "none"
		if d.has("hit_vfx"):
			d["hit_vfx"] = "none"
		if str(d.get("type", "")) == "shield" and str(d.get("id", "")) == "hackan_w_shield":
			d["quiet"] = true
		for k in d.keys():
			if k == "pack" or k == "sprite" or k == "textures":
				continue
			_final_json(d[k])
	elif d is Array:
		for e in d:
			_final_json(e)


func _process(_d: float) -> void:
	frame += 1
	if w != null and is_instance_valid(c) and w.camera != null:
		w.camera.global_position = (cam_at if cam_at is Vector2 else c.global_position) + cam_off
	if w != null:
		for ch in w.champions.values():
			if ch != c:
				ch.brain = null
				ch.is_bot = false
				if ch.team == 1 and not foe_free:
					ch.attack_target = null
					ch.move_goal = null
					ch.amove = null
					ch.path = PackedVector2Array()
		if is_instance_valid(foe):
			foe.stats.max_hp = 1000000.0
			foe.hp = 1000000.0
		if keep_hp and is_instance_valid(c) and not c.dead:
			c.hp = c.stats.max_hp
	var L := HackanFx.layer(w) if w != null else null
	if L != null:
		costs.append(L.last_us)
	if label != null and w != null and is_instance_valid(c):
		var txt := "%s   frame %d   t %.2f s   client: %s   HP %d%%" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0,
			"Hackan's team" if w.local_team == c.team else "ENEMY team", int(100.0 * c.hp / maxf(c.stats.max_hp, 1.0))]
		if c.sprite != null:
			txt += "   clip: %s f%d" % [str(c.sprite.animation).get_slice("/", 0), c.sprite.frame]
		for e in events:
			txt += "\n  %+.2f s  %s" % [(int(e[0]) - shot_f0) / 30.0, str(e[1])]
		label.text = txt
	if L != null and shot == "five" and (frame - shot_f0) % 30 == 15:
		var hist := {}
		for q in L.parts:
			hist[str(q.k)] = int(hist.get(str(q.k), 0)) + 1
		var dh := {}
		for dc in L.decals:
			dh[str(dc.kind)] = int(dh.get(str(dc.kind), 0)) + 1
		print("[hkkinds] f=%d %s %s" % [frame - shot_f0, str(hist), str(dh)])
	if L != null and frame % 15 == 0:
		print("[hkcount] f=%d parts=%d decals=%d anims=%d us=%d" % [frame, L.parts.size(), L.decals.size(), L.anims.size(), L.last_us])


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	foe_free = false
	keep_hp = true
	for ch in w.champions.values():
		for sid in ["hackan_r", "hackan_w", "hackan_w_shield"]:
			ch.remove_status_id(sid)
		ch.stats_dirty = true
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.attack_target = null
		ch.command("stop", [])
	w.test_aim = null
	cam_at = null
	cam_off = Vector2(0, -40)
	c.hp = c.stats.max_hp
	c.attack_target = null
	c.teleport(base)
	c.face_angle = 0.0
	for ch in w.champions.values():
		if ch.team == 0 and ch != c:
			ch.teleport(base + Vector2(-900, 600))
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(1200, -700))


func _mark(name: String, f0: int) -> void:
	print("[hkcap] %s %d %d" % [name, f0, frame])
	if costs.size() > 4:
		var sc := costs.duplicate()
		sc.sort()
		var n := sc.size()
		print("[hkcost] %s frames=%d p50=%dus p90=%dus p99=%dus max=%dus" % [name, n, sc[n / 2], sc[n * 9 / 10], sc[mini(n - 1, n * 99 / 100)], sc[n - 1]])
		var L := HackanFx.layer(w)
		if L != null:
			print("[hkcost] %s mean update/ground/body/glow us = %s" % [name, str(L.prof.map(func(v): return v / n))])
			L.prof = [0, 0, 0, 0]
	costs.clear()


func _dbg() -> void:
	_reset()
	cam_at = base
	var f0 := frame
	for i in 8:
		c.face_angle = TAU * i / 8.0
		c.face(base + Vector2.from_angle(TAU * i / 8.0) * 100.0)
		await _sec(0.6)
	_mark("dbg", f0)
	dbg.queue_free()


func _side() -> void:
	_reset()
	cam_at = base
	foe.teleport(base + Vector2(200, 0))
	await _sec(0.5)
	var f0 := frame
	await _sec(1.0)
	c.attack_target = foe
	await _sec(1.5)
	c.attack_target = null
	_mark("side", f0)


func _aa(name: String, rage: bool) -> void:
	_reset()
	foe.teleport(base + Vector2(160, 30))
	cam_at = base + Vector2(60, 0)
	if rage:
		c.cast("r", c.global_position, 0)
		await _sec(1.4)
	c.hp = c.stats.max_hp * 0.6
	keep_hp = false
	await _sec(0.2)
	var f0 := frame
	c.attack_target = foe
	await _sec(3.6)
	c.attack_target = null
	await _sec(0.6)
	_mark(name, f0)


func _q(name: String, run: bool, enemy_view: bool) -> void:
	_reset()
	foe.teleport(base + Vector2(420, 40) if not run else base + Vector2(620, 160))
	cam_at = base + Vector2(220, 0)
	if enemy_view:
		w.local_team = 1
	await _sec(0.3)
	var f0 := frame
	var aim: Vector2 = base + Vector2(400, 30)
	w.test_aim = aim
	c.cursor_pos = aim
	c.cast("q", aim, 0)
	if run:
		await _sec(0.05)
		c.command("move", [base + Vector2(260, 140)])
	await _sec(1.9)
	w.local_team = 0
	_mark(name, f0)


func _w() -> void:
	_reset()
	foe.teleport(base + Vector2(150, 30))
	cam_at = base + Vector2(40, 0)
	await _sec(0.3)
	var f0 := frame
	c.cast("w", c.global_position, 0)
	await _sec(1.0)
	# hits on him crack the shell plate by plate; his own attacks pulse it
	c.attack_target = foe
	for i in 9:
		await _sec(0.35)
		c.take_damage(28.0, foe, "true", {"vfx": "none"})
	await _sec(1.0)
	c.attack_target = null
	_mark("w", f0)


func _e(name: String, enemy_view: bool) -> void:
	_reset()
	foe.teleport(base + Vector2(420, 20))
	cam_at = base + Vector2(330, 0)
	if enemy_view:
		w.local_team = 1
	await _sec(0.3)
	var f0 := frame
	var aim: Vector2 = base + Vector2(700, 20)
	w.test_aim = aim
	c.cursor_pos = aim
	c.cast("e", aim, 0)
	await _sec(0.75)
	cam_at = null
	cam_off = Vector2(260, 60)
	foe_free = true
	foe.command("move", [base + Vector2(560, 300)])
	await _sec(1.5)
	foe.command("move", [base + Vector2(340, 330)])
	await _sec(1.4)
	foe_free = false
	cam_off = Vector2(0, -40)
	w.local_team = 0
	_mark(name, f0)


func _r() -> void:
	_reset()
	foe.teleport(base + Vector2(520, 60))
	cam_at = base + Vector2(200, 0)
	await _sec(0.3)
	var f0 := frame
	c.cast("r", c.global_position, 0)
	await _sec(1.6)
	c.command("move", [base + Vector2(380, 200)])
	await _sec(1.3)
	c.attack_target = foe
	await _sec(2.4)
	c.attack_target = null
	c.command("move", [base + Vector2(0, -80)])
	await _sec(1.6)
	c.command("move", [base + Vector2(300, 60)])
	await _sec(4.2)
	_mark("r", f0)


func _low() -> void:
	_reset()
	cam_at = base + Vector2(60, 0)
	foe.teleport(base + Vector2(260, 20))
	keep_hp = false
	c.hp = c.stats.max_hp * 0.18
	await _sec(0.3)
	var f0 := frame
	c.face_angle = PI * 0.5
	await _sec(1.6)
	c.command("move", [base + Vector2(80, 60)])
	await _sec(1.0)
	c.attack_target = foe
	await _sec(1.8)
	c.attack_target = null
	_mark("low", f0)


func _death() -> void:
	_reset()
	var ally: Champion = null
	for ch in w.champions.values():
		if ch.team == c.team and ch != c and str(ch.def.get("id", ch.def.get("name", ""))).to_lower().contains("hackan"):
			ally = ch
	if ally == null:
		for ch in w.champions.values():
			if ch.team == c.team and ch != c:
				ally = ch
	c.teleport(base + Vector2(-420, -200))
	ally.teleport(base)
	ally.hp = ally.stats.max_hp * 0.3
	cam_at = base
	await _sec(0.5)
	var f0 := frame
	ally.take_damage(ally.hp + ally.shield + 50000.0, foe, "true", {})
	await _sec(4.0)
	_mark("death", f0)


func _five() -> void:
	_reset()
	var hs: Array = []
	for ch in w.champions.values():
		if ch.team == 0:
			hs.append(ch)
	cam_at = base + Vector2(100, 0)
	for i in hs.size():
		(hs[i] as Champion).teleport(base + Vector2(-450 + i * 230, (i % 2) * 200 - 100))
		(hs[i] as Champion).hp = (hs[i] as Champion).stats.max_hp * 0.3
	foe.teleport(base + Vector2(150, 260))
	keep_hp = false
	await _sec(0.3)
	var f0 := frame
	for i in hs.size():
		var h: Champion = hs[i]
		h.cast("r", h.global_position, 0)
	await _sec(0.4)
	for i in hs.size():
		var h: Champion = hs[i]
		h.cast("w", h.global_position, 0)
		h.cast("q", foe.global_position, 0)
	await _sec(1.4)
	for i in hs.size():
		var h: Champion = hs[i]
		h.cast("e", foe.global_position, 0)
	await _sec(0.8)
	for i in hs.size():
		var h: Champion = hs[i]
		h.attack_target = foe
	await _sec(3.0)
	for i in hs.size():
		var h: Champion = hs[i]
		h.attack_target = null
		h.command("move", [h.global_position + Vector2(200, 100)])
	await _sec(2.0)
	_mark("five", f0)


## --dbg: crosses on every socket HackanFx reads for him (names in white).
class SockDbg extends Node2D:
	var u: Unit

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if not is_instance_valid(u):
			return
		var cols := {"blade_base": Color(1, 0.6, 0.1), "blade_mid": Color(1, 1, 0), "blade_tip": Color(1, 0, 0), "hand_L": Color(0, 1, 1),
			"hand_R": Color(0, 0.5, 1), "chest": Color(1, 0, 1), "head": Color(1, 1, 1), "eyes": Color(0.5, 1, 0.5), "pauldron": Color(0, 1, 0),
			"pauldron_R": Color(0, 0.6, 0), "feet": Color(0.6, 0.6, 1)}
		for n in cols:
			var p: Vector2 = u.global_position + HackanFx.socket(u, n)
			draw_line(p - Vector2(6, 0), p + Vector2(6, 0), cols[n], 2.0)
			draw_line(p - Vector2(0, 6), p + Vector2(0, 6), cols[n], 2.0)
		draw_circle(u.global_position, 3.0, Color(1, 1, 1))
		draw_string(ThemeDB.fallback_font, u.global_position + Vector2(50, 40), "%s f%d face %.0f" % [str(u.sprite.animation) if u.sprite != null else "",
			u.sprite.frame if u.sprite != null else 0, rad_to_deg(u.face_angle)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
