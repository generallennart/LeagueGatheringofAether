extends Node
## Sion VFX capture harness (not part of the game). Plays every ability through the REAL kit (SionKit sends the
## "sfx" events) on the arena at game zoom and prints the frame span of each shot, so tools/sion_fx/capture.sh can
## cut a GIF + MP4 + contact sheet per shot from Godot's movie writer output.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 \
##       --write-movie /tmp/s/f.png res://tools/sion_fx/preview.tscn -- --only=aa,q,qt,w,wb,ws,e,r,rf,p,five
## Shots: aa (alive cleave/chop), q (full 2 s charge -> stun eruption), qt (tap + 0.7 s charge), qc (charge cancelled
## by a stun), w (shield, damaged, recast at 3.3 s -> blast), wb (shield broken by damage), ws (W health stacks: two
## minion kills + a champion takedown), e (roar on a minion -> hurled through the enemy), r (short R into the enemy),
## rf (full-power R, recast after 3.6 s), p (death -> rise -> zombie hacks -> Death Surge -> crumble),
## five (5 Sions: Q + W + E + R at once, budget log).
## Pass 2: qg (Q geometry check: the telegraph held at steps 0, 4, 8 under an independently computed exact outline,
## thin white; prints "[sgeo] <step> <frame>"), rl (R recast leap: r_leap + r_impact, emulated until the kit sends
## them), rw (R into terrain: r_wall alone, so the layer's own fallback slam plays), qf (flail at 0.5 s, then a 1.0 s
## slam, close camera).
## Prints "[scap] <name> <start_frame> <end_frame>", "[scount] ..." and "[scost] ..." (SionFx CPU per frame).
## --stock keeps the JSON hit styles as shipped; by default they are set to "none" in memory (NOTES.md request).

var w: World
var c: Champion
var foe: Champion
var frame := 0
var only := []
var base := Vector2.ZERO
var cam_off := Vector2(0, -30)
var cam_at = null
var follow: Node2D = null   # camera target other than Sion (the p shot)
var label: Label
var events: Array = []
var shot := ""
var shot_f0 := 0
var costs: Array[int] = []
var psum := [0, 0, 0, 0]
var kinds := {}
var kinds_frame := false   # the frame just drawn timed every record kind (overhead): not counted in the percentiles
var extra: Array = []      # units spawned by a shot (despawned by _reset)
var geo_hold := false
var geo: GeoOverlay = null


func _ready() -> void:
	SionFx.profile = true
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,q,qt,w,wb,ws,e,r,rf,p")).split(",")
	var five := only.has("five")
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "scion", "bots_red": "1",
		"red_char": str(args.get("red_char", "margulon")), "bots_blue": "4" if five else "0",
		"blue_char": "scion"}
	if not args.has("stock"):
		_final_hits(Game.characters.get("scion", {}))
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
	SionFx.trace = func(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		if k == "hit":
			k = "hit:" + str(d.get("s", ""))
			if str(d.get("s", "")) == "aa" and shot == "aa":
				print("[shit] %d %s %s" % [frame, shot, k])
		elif k in ["q_smash", "w_boom", "w_break", "w_stack", "e_hurl", "r_impact", "z_rise", "z_crumble", "z_surge"]:
			print("[shit] %d %s %s" % [frame, shot, k])
		for key in ["frac", "power", "held"]:
			if d.has(key):
				k += " %s=%.2f" % [key, float(d[key])]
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
		ch.max_ranks()
		for s in ["q", "w", "e", "r"]:
			ch.ranks[s] = 5 if s != "r" else 3
		if ch.team == 1:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-260, 60)
	for u in w.units.duplicate():
		if u is Dummy:
			w.despawn(u)
	_reset()
	await _sec(0.3)
	for name in only:
		shot = name
		shot_f0 = frame
		costs.clear()
		events.clear()
		match name:
			"aa": await _aa()
			"q": await _q()
			"qt": await _qt()
			"qc": await _qc()
			"w": await _w()
			"wb": await _wb()
			"ws": await _ws()
			"e": await _e()
			"r": await _r()
			"rf": await _rf()
			"p": await _p()
			"five": await _five()
			"qg": await _qg()
			"rl": await _rl()
			"rw": await _rw()
			"qf": await _qf()
	var L := SionFx.layer(w)
	print("[scap] done ", frame, " peak_parts ", L.peak if L != null else 0, " sionfx_peak_us ", L.peak_us if L != null else 0)
	get_tree().quit()


## Previews the JSON state NOTES.md asks the lead for (in memory only): the basic attack and every Sion damage
## effect get hit style "none" (SionFx draws all impacts; a missing key falls back to the default star).
func _final_hits(d) -> void:
	if d is Dictionary:
		if str(d.get("type", "")) == "damage":
			d["vfx"] = "none"
		if str(d.get("type", "")) == "shield" and str(d.get("id", "")) == "sion_furnace":
			d["quiet"] = true   # no engine shield circle / guard pose: SionFx draws the furnace shell
		if d.has("hit_vfx") or d.has("ranged"):
			d["hit_vfx"] = "none"
		for k in d.keys():
			if k == "pack" or k == "sprite" or k == "textures":
				continue
			_final_hits(d[k])
	elif d is Array:
		for e in d:
			_final_hits(e)


func _process(_d: float) -> void:
	frame += 1
	if geo_hold and is_instance_valid(c) and c.sion != null and c.sion.action == 1:
		c.sion.elapsed = 0.3   # never reaches the auto release: the telegraph is drawn at SionFx.debug_held
	if w != null and is_instance_valid(c) and w.camera != null:
		w.camera.global_position = (follow.global_position if is_instance_valid(follow) else (cam_at if cam_at is Vector2 else c.global_position)) + cam_off
	if w != null:
		for ch in w.champions.values():
			if is_instance_valid(ch) and ch != c:
				ch.brain = null
				ch.is_bot = false
				if ch.team == 1:
					ch.attack_target = null
					ch.move_goal = null
					ch.amove = null
					ch.path = PackedVector2Array()
		if is_instance_valid(foe) and not foe.dead:
			foe.hp = maxf(foe.hp, foe.stats.max_hp * 0.5)
	var L := SionFx.layer(w) if w != null else null
	if L != null and shot != "":
		if not kinds_frame:
			costs.append(L.last_us)
			if L.last_us > 6000:
				print("[sspike] f=%d shot=%s us=%d parts=%d upd/ground/body/glow=%s" % [frame, shot, L.last_us, L.parts.size(), str(L.prof)])
			for k in 4:
				psum[k] += int(L.prof[k])
		if frame % 10 == 0:
			for q in L.parts:
				var kk := str(q.get("kind", "tex"))
				kinds[kk] = int(kinds.get(kk, 0)) + 1
	kinds_frame = frame % 4 == 0
	SionFx.profile_kinds = kinds_frame
	if label != null and w != null and is_instance_valid(c):
		var txt := "%s   frame %d   t %.2f s" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0]
		if c.sion != null:
			txt += "   form %d  action %d  shield %.0f  hp %.0f/%.0f" % [c.sion.form, c.sion.action, c.shield, c.hp, c.stats.max_hp]
		if L != null:
			txt += "   records %d" % L.parts.size()
		for e in events:
			txt += "\n  %+.2f s  %s" % [(int(e[0]) - shot_f0) / 30.0, str(e[1])]
		label.text = txt
	if L != null and frame % 15 == 0:
		print("[scount] f=%d shot=%s parts=%d peak=%d us=%d peak_us=%d" % [frame, shot, L.parts.size(), L.peak, L.last_us, L.peak_us])


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	for u in extra:
		if is_instance_valid(u) and not u.dead:
			w.despawn(u)
	extra.clear()
	for ch in w.champions.values():
		if is_instance_valid(ch) and ch.dead and ch.display_name != "Zombie":
			ch.respawn()
	for ch in w.champions.values():
		if not is_instance_valid(ch):
			continue
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.mana = 99999.0
		ch.attack_target = null
		ch.command("stop", [])
	if is_instance_valid(foe):
		foe.stats.max_hp = 100000.0
		foe.hp = 100000.0
	w.test_aim = null
	cam_at = null
	cam_off = Vector2(0, -30)
	c.teleport(base)
	c.face_angle = 0.0
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(1300, -700))


func _minion(at: Vector2, kind := "melee", still := true) -> Minion:
	var m: Minion = w.spawn("minion", {"pos": at, "team": 1, "type": kind})
	if still:
		m.base_stats.move_speed = 0.0
		m.recompute_stats()
	extra.append(m)
	return m


func _dummy(at: Vector2) -> Unit:
	var d: Unit = w.spawn("dummy", {"pos": at, "hp": 1000000.0, "team": 1})
	extra.append(d)
	return d


func _mark(name: String, f0: int) -> void:
	print("[scap] %s %d %d" % [name, f0, frame])
	if costs.size() > 4:
		var sc := costs.duplicate()
		sc.sort()
		var n := sc.size()
		print("[scost] %s frames=%d p50=%dus p90=%dus p99=%dus max=%dus" % [name, n, sc[n / 2], sc[n * 9 / 10],
			sc[mini(n - 1, n * 99 / 100)], sc[n - 1]])
		print("[scost] %s mean update/ground/body/glow us = %s  record kinds (sampled) %s" % [name, str(psum.map(func(v): return v / n)), str(kinds)])
		var keys := SionFx.sub.keys()
		keys.sort_custom(func(a, b): return int(SionFx.sub[a]) > int(SionFx.sub[b]))
		var parts_txt := []
		for k in keys.slice(0, 12):
			parts_txt.append("%s=%d" % [k, int(SionFx.sub[k]) * 3 / n])
		print("[scost] %s mean us by kind: %s" % [name, " ".join(parts_txt)])
	SionFx.sub.clear()
	costs.clear()
	psum = [0, 0, 0, 0]
	kinds.clear()


func _aa() -> void:
	_reset()
	foe.teleport(base + Vector2(230, 20))
	cam_at = base + Vector2(110, 0)
	await _sec(0.3)
	var f0 := frame
	c.attack_target = foe
	await _sec(3.6)
	c.attack_target = null
	await _sec(0.5)
	_mark("aa", f0)


## Q: full 2 s charge to the right; Margulon at 420, a dummy at 650 (edge), a minion at 300 off-axis inside.
func _q() -> void:
	_reset()
	cam_at = base + Vector2(380, 0)
	foe.teleport(base + Vector2(420, 40))
	_dummy(base + Vector2(660, -150))
	_minion(base + Vector2(280, 70))
	await _sec(0.3)
	var f0 := frame
	c.cast("q", base + Vector2(600, 0), 0)
	await _sec(3.3)
	_mark("q", f0)


## A tap (0.25 s) then a 0.7 s charge (no stun) up-right.
func _qt() -> void:
	_reset()
	cam_at = base + Vector2(380, -80)
	foe.teleport(base + Vector2(420, -150))
	_minion(base + Vector2(300, -40))
	await _sec(0.3)
	var f0 := frame
	c.cast("q", base + Vector2(600, -150), 0)
	c.command("sion_release", [])
	await _sec(1.3)
	c.cooldowns.q = 0.0
	c.cast("q", base + Vector2(600, -150), 0)
	await _sec(0.7)
	c.command("sion_release", [])
	await _sec(1.3)
	_mark("qt", f0)


## Charge interrupted by a stun at 0.9 s.
func _qc() -> void:
	_reset()
	cam_at = base + Vector2(300, 0)
	await _sec(0.3)
	var f0 := frame
	c.cast("q", base + Vector2(600, 100), 0)
	await _sec(0.9)
	c.add_status({"type": "stun", "time": 0.4}, foe)
	await _sec(1.3)
	_mark("qc", f0)


## W: shield on, Margulon hits Sion every 0.7 s (cracks), ready at 3 s, recast at 3.3 s -> blast hits him + dummies.
func _w() -> void:
	_reset()
	cam_at = base
	foe.teleport(base + Vector2(300, 60))
	_dummy(base + Vector2(-260, -160))
	_minion(base + Vector2(120, 300))
	await _sec(0.3)
	var f0 := frame
	c.cast("w", base, 0)
	for i in 4:
		await _sec(0.7)
		c.take_damage(c.shield * 0.17, foe, "true")
	await _sec(0.6)
	c.cast("w", base, 0)
	await _sec(1.4)
	_mark("w", f0)


## W broken by damage after 1 s.
func _wb() -> void:
	_reset()
	cam_at = base
	foe.teleport(base + Vector2(300, 60))
	await _sec(0.3)
	var f0 := frame
	c.cast("w", base, 0)
	await _sec(0.9)
	c.take_damage(c.shield * 0.5, foe, "true")
	await _sec(0.5)
	c.take_damage(c.shield + 50.0, foe, "true")
	await _sec(1.3)
	_mark("wb", f0)


## W stacks: a melee minion kill (+4) right, a siege minion kill (+15) up-left, a champion takedown (+15).
func _ws() -> void:
	_reset()
	cam_at = base
	foe.teleport(base + Vector2(420, 220))
	var m1 := _minion(base + Vector2(300, -40))
	var m2 := _minion(base + Vector2(-340, -260), "siege")
	await _sec(0.3)
	var f0 := frame
	m1.die(c)
	await _sec(0.6)
	m2.die(c)
	await _sec(0.7)
	c.on_takedown(foe, true)
	await _sec(1.4)
	_mark("ws", f0)


## E: roar to the right; a melee minion at 260 is hurled 1350 through Margulon at 800 and a dummy at 1200.
func _e() -> void:
	_reset()
	c.teleport(base + Vector2(-450, 0))
	cam_at = base + Vector2(50, 0)
	cam_off = Vector2(0, -30)
	_minion(base + Vector2(-190, 10))
	foe.teleport(base + Vector2(300, 30))
	_dummy(base + Vector2(700, -20))
	await _sec(0.3)
	var f0 := frame
	c.cast("e", base + Vector2(400, 0), 0)
	await _sec(1.6)
	c.cooldowns.e = 0.0
	c.cast("e", foe.global_position, 0)
	await _sec(1.6)
	_mark("e", f0)


## Short R: Margulon 650 ahead (impact at low power).
func _r() -> void:
	_reset()
	c.teleport(base + Vector2(-300, 0))
	cam_at = base + Vector2(100, 0)
	foe.teleport(base + Vector2(380, 0))
	_minion(base + Vector2(0, 30))
	w.test_aim = foe.global_position
	await _sec(0.3)
	var f0 := frame
	c.cast("r", foe.global_position, 0)
	await _sec(2.6)
	_mark("r", f0)


## Full-power R: diagonally across the arena (top-left to bottom-right), minions trampled on the way, recast at 3.3 s.
func _rf() -> void:
	_reset()
	var start := Vector2(560, 380)
	var dir := (Vector2(w.map.size.x - 300, w.map.size.y - 280) - start).normalized()
	c.teleport(start)
	foe.teleport(start + dir * 2300.0 + dir.orthogonal() * 300.0)
	w.test_aim = start + dir * 3000.0
	_minion(start + dir * 700.0)
	_minion(start + dir * 1500.0 + dir.orthogonal() * 20.0)
	_minion(start + dir * 1560.0 - dir.orthogonal() * 30.0)
	await _sec(0.3)
	var f0 := frame
	c.cast("r", w.test_aim, 0)
	await _sec(3.3)
	c.cast("r", c.global_position, 0)
	await _sec(1.6)
	_mark("rf", f0)


## Passive, on a second (non-local) Sion so the screen is not greyed by the local death overlay: he dies (gutter),
## rises (cold fire), hacks Margulon as a zombie, uses Death Surge and runs, then the zombie form dies (crumble).
func _p() -> void:
	_reset()
	var z: Champion = w.spawn("champion", {"peer": 1002, "team": 0, "character": "scion", "name": "Zombie", "pos": base})
	z.brain = null
	z.is_bot = false
	z.max_ranks()
	extra.append(z)
	c.teleport(base + Vector2(-900, 500))
	cam_at = base + Vector2(100, 0)
	foe.teleport(base + Vector2(230, 0))
	await _sec(0.3)
	var f0 := frame
	z.die(foe)
	await _sec(1.9)
	z.attack_target = foe
	await _sec(1.6)
	z.attack_target = null
	z.cast("q", base, 0)
	follow = z
	z.command("move", [base + Vector2(-500, -150)])
	await _sec(1.0)
	if not z.dead:
		z.die(foe)
	await _sec(1.8)
	_mark("p", f0)
	follow = null
	extra.erase(z)   # a spawned champion stays registered: leave him (dead) instead of despawning


## Budget: 5 Sions (him + 4 bot Sions) all fire Q, W, E and R together; one more W blast at the end.
func _five() -> void:
	_reset()
	var si: Array = []
	for ch in w.champions.values():
		if is_instance_valid(ch) and ch.team == 0 and ch.char_id == "scion" and not ch.dead and ch.display_name != "Zombie":
			si.append(ch)
	cam_at = base + Vector2(200, 0)
	for i in si.size():
		(si[i] as Champion).teleport(base + Vector2(-400 + i * 200, (i % 2) * 220 - 110))
	foe.teleport(base + Vector2(700, 300))
	for i in 4:
		_minion(base + Vector2(200 + i * 90, -260))
	await _sec(0.3)
	var f0 := frame
	for i in si.size():
		var s: Champion = si[i]
		s.cast("w", s.global_position, 0)
		s.cast("q", s.global_position + Vector2(600, 0), 0)
	await _sec(2.3)
	for i in si.size():
		var s: Champion = si[i]
		s.cooldowns.e = 0.0
		s.cast("e", s.global_position + Vector2(600, -200), 0)
	await _sec(0.6)
	for i in si.size():
		var s: Champion = si[i]
		s.cooldowns.w = 0.0
		s.cast("w", s.global_position, 0)
		s.cast("r", s.global_position + Vector2(-800, 300 * (i % 2) - 150), 0)
	await _sec(2.0)
	for s in si:
		(s as Champion).cast("r", (s as Champion).global_position, 0)
	await _sec(1.5)
	_mark("five", f0)


## Q geometry check: the telegraph held at steps 0, 4 and 8 (SionFx.debug_held 0.0 / 1.0 / 2.0), with the exact
## League outline computed here independently of SionFx/SionKit (apex 800 behind his centre, +-8 deg, radii 720 and
## 800 + 500 + 43.75 x step) drawn on top as a thin white line, plus his centre and 100-unit ticks along the axis.
func _qg() -> void:
	_reset()
	cam_at = base + Vector2(385, 0)
	cam_off = Vector2.ZERO
	await _sec(0.3)
	var f0 := frame
	geo = GeoOverlay.new()
	geo.z_index = 50
	w.fx_layer.add_child(geo)
	geo.c = c
	geo_hold = true
	SionFx.debug_held = 0.0
	c.cast("q", base + Vector2(600, 0), 0)
	for st in [0, 4, 8]:
		SionFx.debug_held = st * 0.25
		geo.step = st
		await _sec(0.5)
		print("[sgeo] %d %d" % [st, frame])
		print("[shit] %d qg step%d" % [frame - 3, st])
		await _sec(0.2)
	SionFx.debug_held = -1.0
	geo_hold = false
	geo.queue_free()
	geo = null
	c.command("sion_release", [])
	await _sec(1.4)
	_mark("qg", f0)


class GeoOverlay extends Node2D:
	var c: Champion
	var step := 0

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if not is_instance_valid(c):
			return
		var o := c.global_position
		var dir := Vector2.RIGHT   # the shot aims straight right
		var apex := o - dir * 800.0
		var half := deg_to_rad(8.0)
		var r1 := 800.0 + 500.0 + 43.75 * step
		var pts := PackedVector2Array()
		for i in 33:
			pts.append(apex + Vector2.from_angle(-half + 2.0 * half * i / 32.0) * 720.0)
		for i in 33:
			pts.append(apex + Vector2.from_angle(half - 2.0 * half * i / 32.0) * r1)
		pts.append(pts[0])
		draw_polyline(pts, Color.WHITE, 1.5, true)
		draw_line(o + Vector2(-12, 0), o + Vector2(12, 0), Color.WHITE, 1.5)
		draw_line(o + Vector2(0, -12), o + Vector2(0, 12), Color.WHITE, 1.5)
		for k in range(-1, 10):
			var x := o + dir * (100.0 * k)
			draw_line(x + Vector2(0, -6), x + Vector2(0, 6), Color(1, 1, 1, 0.7), 1.0)
		var font := ThemeDB.fallback_font
		var w0 := 2.0 * 800.0 * tan(half)
		draw_string(font, o + Vector2(-70, -150), "step %d  reach %.2f  outer r %.2f  (exact outline: white)" % [step, r1 - 800.0, r1],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		draw_string(font, o + Vector2(-70, -128), "width at centre %.1f, at far corners %.1f" % [w0, 2.0 * r1 * sin(half)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


## R recast leap (emulated until the kit sends r_leap: the harness stops the rush, sends r_leap, moves him 300 over
## 0.55 s with a lift arc, then sends r_impact at the landing).
func _rl() -> void:
	_reset()
	c.teleport(base + Vector2(-700, 0))
	cam_at = base + Vector2(0, 0)
	_minion(base + Vector2(330, 80))
	_minion(base + Vector2(250, -200))
	w.test_aim = base + Vector2(2000, 0)
	await _sec(0.3)
	var f0 := frame
	c.cast("r", w.test_aim, 0)
	await _sec(1.4)
	c.sion.action = 0
	var from := c.global_position
	var to := from + Vector2(300, 0)
	SionFx.play(w, {"k": "r_leap", "c": c.net_id, "p": from, "to": to, "dur": 0.55, "always": true})
	var t0 := 0.0
	while t0 < 0.55:
		await get_tree().process_frame
		t0 += 1.0 / 30.0
		var k := clampf(t0 / 0.55, 0.0, 1.0)
		c.global_position = from.lerp(to, k * k * (3.0 - 2.0 * k))
		c.lift = sin(k * PI) * 110.0
	c.lift = 0.0
	SionFx.play(w, {"k": "r_impact", "c": c.net_id, "p": to, "dir": Vector2.RIGHT, "power": 0.47, "r": 500.0,
		"stun_r": 300.0, "always": true})
	await _sec(1.8)
	_mark("rl", f0)


## R into terrain (emulated: the rush is stopped, then r_wall alone; the layer's fallback slam follows 0.12 s later).
func _rw() -> void:
	_reset()
	c.teleport(base + Vector2(-500, 0))
	cam_at = base + Vector2(100, 0)
	w.test_aim = base + Vector2(2000, 0)
	await _sec(0.3)
	var f0 := frame
	c.cast("r", w.test_aim, 0)
	await _sec(1.2)
	c.sion.action = 0
	SionFx.play(w, {"k": "r_wall", "c": c.net_id, "p": c.global_position, "dir": Vector2.RIGHT, "always": true})
	await _sec(1.8)
	_mark("rw", f0)


## Flail (0.5 s, slow only) then a 1.0 s slam (minimum stun), camera on the zone.
func _qf() -> void:
	_reset()
	cam_at = base + Vector2(385, 0)
	foe.teleport(base + Vector2(520, 30))
	_minion(base + Vector2(300, -50))
	await _sec(0.3)
	var f0 := frame
	c.cast("q", base + Vector2(600, 0), 0)
	await _sec(0.5)
	c.command("sion_release", [])
	await _sec(1.4)
	c.cooldowns.q = 0.0
	c.cast("q", base + Vector2(600, 0), 0)
	await _sec(1.03)
	c.command("sion_release", [])
	await _sec(1.6)
	_mark("qf", f0)
