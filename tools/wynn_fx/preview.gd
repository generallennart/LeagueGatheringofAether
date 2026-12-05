extends Node
## Wynn VFX capture harness (not part of the game). Plays every ability through the REAL kit (her character.json
## sends the "wfx" events) on the arena at game zoom and prints the frame span of each shot, so
## tools/wynn_fx/capture.sh can cut a GIF + contact sheet per ability from Godot's movie writer output.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/w/f.png res://tools/wynn_fx/preview.tscn -- --only=aa,p,q,w,e,ee,r
## Shots: aa (basic attacks), p (passive toward a low ally), q (river carries + stun seal), w (pond with an ally
## and two enemies inside, then stopped), e (5 s ritual + arrival, seen by her team: sigil), ee (the same seen by the
## enemy team: no sigil), r (bind + drag, cursor moves), five (5 Wynns: W x5 + Q x3 + R + E at once, budget log).
## Wynn uses her own sprite block when character.json has one; only a def without "sprite" gets the stand-in
## (tools/wynn_fx/standin.png, make_standin.py).
## Prints "[wcap] <name> <start_frame> <end_frame>" and "[wcount] f=.. parts=.. peak=.. ms=.." (particle budget).

var w: World
var c: Champion
var ally: Champion
var foe: Unit
var dummy: Unit
var frame := 0
var only := []
var base := Vector2.ZERO
var cam_off := Vector2(0, -20)
var cam_at = null
var five := false
var max_ms := 0.0
var _t_us := 0
var label: Label
var events: Array = []     # [frame, text] burned into the frames
var shot := ""
var shot_f0 := 0
var _last_peak := 0
var _last_clip := ""
var psum := [0, 0, 0, 0]
var costs: Array[int] = []   # WynnFx CPU per frame in the current shot (update + 3 draws, us)


func _ready() -> void:
	WynnFx.profile = true
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,p,q,w,e,ee,r")).split(",")
	five = only.has("five")
	Game.cmdline = {"auto": "practice", "map": str(args.get("map", "arena")), "char": "wynn", "bots_red": "1",
		"red_char": str(args.get("red_char", "margulon")), "bots_blue": "4" if five else "1",
		"blue_char": "wynn" if five else str(args.get("blue_char", "g"))}
	if not args.has("real"):
		_standin()
	if not args.has("stock"):
		_final_hits(Game.characters.get("wynn", {}))
	add_child(load("res://scenes/main.tscn").instantiate())
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	label = Label.new()
	label.position = Vector2(16, 60)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	cl.add_child(label)
	WynnFx.trace = func(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		if k == "hit":
			k = "hit:" + str(d.get("s", ""))
		events.append([frame, k])
		if events.size() > 6:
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
		if ch.team == 0 and ch != c:
			ally = ch
		elif ch.team == 1:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-300, 120)
	if args.has("dbg"):
		var dn := SockDbg.new()
		dn.u = c
		dn.z_index = 4000
		c.get_parent().add_child(dn)
	dummy = w.spawn("dummy", {"pos": base + Vector2(1400, -900), "hp": 1000000.0, "team": 1})
	_reset()
	await _sec(0.3)
	for name in only:
		shot = name
		shot_f0 = frame
		costs.clear()
		psum = [0, 0, 0, 0]
		WynnFx.sub.clear()
		events.clear()
		match name:
			"aa": await _aa()
			"p": await _p("p", false)
			"q": await _q("q", false)
			"w": await _w("w")
			"wava": await _w("wava")      # run with EXTRA="--blue_char=ava": an Ava ally inside W (quiet shield: no guard pose)
			"side": await _side()
			"wcycle": await _wcycle()
			"e": await _e("e", false)
			"ee": await _e("ee", true)
			"r": await _r("r")
			"rc": await _r("rc")
			"qx": await _q("qx", true)
			"px": await _p("px", true)
			"soak": await _soak()
			"five": await _five()
	var L := WynnFx.layer(w)
	print("[wcap] done ", frame, " peak_parts ", L.peak if L != null else 0, " wynnfx_peak_us ", L.peak_us if L != null else 0)
	get_tree().quit()


## The stand-in sprite (one direction, mirrored by the engine): built into Wynn's def before the match starts.
func _standin() -> void:
	var def: Dictionary = Game.characters.get("wynn", {})
	if def.is_empty() or def.get("sprite") != null:
		return
	var bytes := FileAccess.get_file_as_bytes("res://tools/wynn_fx/standin.png")
	if bytes.is_empty():
		return
	def.pack.files["standin.png"] = bytes
	var row := func(r: int, fps: float, extra: Dictionary) -> Dictionary:
		var d := {"sheet": "standin.png", "frame_width": 320, "frame_height": 440, "frames": 4, "fps": fps, "row": r,
			"anchor": [160, 410]}
		d.merge(extra)
		return d
	var spec := {"directions": 1, "scale": 0.5, "offset": [0, 40], "filter": "linear", "blend": 0.1, "animations": {
		"idle": row.call(0, 4.0, {}), "run": row.call(0, 8.0, {}), "attack": row.call(0, 8.0, {"hit": 2}),
		"attack2": row.call(0, 8.0, {"hit": 2}), "cast_q": row.call(0, 12.0, {"hit": 1}), "cast_w": row.call(1, 10.0, {}),
		"idle@calm": row.call(1, 4.0, {}), "cast_e": row.call(2, 8.0, {}), "idle@omni": row.call(2, 4.0, {}), "stun@omni": row.call(2, 4.0, {}),
		"e_arrive": row.call(0, 8.0, {}), "cast_r": row.call(3, 10.0, {}), "idle@pacify": row.call(3, 4.0, {}), "stun": row.call(0, 4.0, {}),
		"hurt": row.call(0, 12.0, {}), "death": row.call(0, 4.0, {}), "recall": row.call(1, 4.0, {})}}
	var errors := PackedStringArray()
	def.sprite = Content._sprite(spec, def, errors)
	if not errors.is_empty():
		print("[wcap] standin errors ", errors)


## Previews the final JSON state the README asks the lead for (in memory only): every Wynn damage effect and
## the basic attack get hit style "none" (WynnFx draws all her impacts; G.'s lesson: a missing key falls back to
## the engine's default star, so it must be "none", not removed).
func _final_hits(d) -> void:
	if d is Dictionary:
		if str(d.get("type", "")) == "damage":
			d["vfx"] = "none"
		if d.has("hit_vfx") or d.has("projectile_speed"):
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
	var now := Time.get_ticks_usec()
	if _t_us > 0 and frame > 60:
		max_ms = maxf(max_ms, (now - _t_us) / 1000.0)
	_t_us = now
	if w != null and is_instance_valid(c) and w.camera != null:
		w.camera.global_position = (cam_at if cam_at is Vector2 else c.global_position) + cam_off
	if w != null:
		for ch in w.champions.values():
			if ch != c:
				ch.brain = null
				ch.is_bot = false
				if ch.team == 1:
					ch.attack_target = null
					ch.move_goal = null
					ch.amove = null
					ch.path = PackedVector2Array()
		for u in [foe, dummy]:
			if is_instance_valid(u):
				u.hp = 1000000.0 if u.hp > 0.0 else u.hp
	if c != null and c.sprite != null:
		var clip := str(c.sprite.animation).get_slice("/", 0)
		if clip != _last_clip:
			_last_clip = clip
			if shot != "":
				events.append([frame, "clip " + clip])
				if events.size() > 6:
					events.pop_front()
	var L2 := WynnFx.layer(w) if w != null else null
	if L2 != null and shot == "five" and (frame - shot_f0) % 40 == 20:
		var hist := {}
		for q in L2.parts:
			var key := "%s/%d" % [str(q.get("kind", "")), int(q.get("layer", 1))]
			hist[key] = int(hist.get(key, 0)) + 1
		print("[wkinds] f=%d %s" % [frame - shot_f0, str(hist)])
	if L2 != null:
		costs.append(L2.last_us)
		for k in 4:
			psum[k] += int(L2.prof[k])
	if L2 != null and L2.peak_us > _last_peak:
		_last_peak = L2.peak_us
		print("[wpeak] f=%d shot=%s us=%d parts=%d split=%s" % [frame - shot_f0, shot, L2.peak_us, L2.parts.size(), str(L2.prof_peak)])
	if label != null and w != null:
		var txt := "%s   frame %d   t %.2f s   client: %s" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0,
			"Wynn's team" if w.local_team == c.team else "ENEMY team"]
		if c.sprite != null:
			txt += "   Wynn clip: %s f%d" % [str(c.sprite.animation).get_slice("/", 0), c.sprite.frame]
		for e in events:
			txt += "\n  %+.2f s  %s" % [(int(e[0]) - shot_f0) / 30.0, str(e[1])]
		label.text = txt
	if w != null and frame % 15 == 0:
		var lay := WynnFx.layer(w)
		print("[wcount] f=%d parts=%d peak=%d fx_us=%d fx_peak_us=%d fx_nodes=%d" % [frame, lay.parts.size() if lay != null else 0,
			lay.peak if lay != null else 0, lay.cost_us if lay != null else 0, lay.peak_us if lay != null else 0, w.fx_layer.get_child_count()])


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	for ch in w.champions.values():
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.mana = 99999.0
		ch.hp = ch.stats.max_hp
		ch.attack_target = null
	if is_instance_valid(foe):
		foe.stats.max_hp = 1000000.0
		foe.hp = 1000000.0
	w.test_aim = null
	for ch in w.champions.values():
		ch.command("stop", [])
	cam_at = null
	cam_off = Vector2(0, -20)
	c.attack_target = null
	c.teleport(base)
	c.face_angle = 0.0
	if is_instance_valid(ally):
		ally.teleport(base + Vector2(-900, 600))
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(1200, -700))


func _mark(name: String, f0: int) -> void:
	print("[wcap] %s %d %d" % [name, f0, frame])
	if costs.size() > 4:
		var sc := costs.duplicate()
		sc.sort()
		var n := sc.size()
		var over := 0
		for v in sc:
			over += 1 if v > 4000 else 0
		print("[wcost] %s frames=%d p50=%dus p90=%dus p99=%dus max=%dus over4ms=%d" % [name, n, sc[n / 2], sc[n * 9 / 10],
			sc[mini(n - 1, n * 99 / 100)], sc[n - 1], over])
		var subs := []
		for k in WynnFx.sub:
			subs.append("%s=%d" % [k, int(WynnFx.sub[k]) / n])
		print("[wcost] %s mean per section us: %s" % [name, " ".join(subs)])
		print("[wcost] %s mean split update/ground/body/glow us = %s" % [name, str(psum.map(func(v): return v / n))])
	costs.clear()
	psum = [0, 0, 0, 0]


func _aa() -> void:
	_reset()
	foe.teleport(base + Vector2(380, 30))
	await _sec(0.3)
	var f0 := frame
	c.attack_target = foe
	await _sec(3.4)
	c.attack_target = null
	await _sec(0.4)
	_mark("aa", f0)


## Passive: G. at 25% HP far to the right; she walks to him (thread for her team, streaks + leaves for everyone).
func _p(name: String, enemy_view: bool) -> void:
	_reset()
	ally.teleport(base + Vector2(1300, -220))
	ally.hp = ally.stats.max_hp
	if enemy_view:
		w.local_team = 1
	await _sec(0.3)
	var f0 := frame
	events.append([frame, "ally at 100% HP"])
	c.command("move", [base + Vector2(1200, -200)])
	await _sec(1.6)
	ally.hp = ally.stats.max_hp * 0.25
	events.append([frame, "ally at 25% HP"])
	await _sec(1.6)
	w.local_team = 0
	_mark(name, f0)


## Q: first point 120 in front of her, line to the right; Margulon stands 380 along it (carried 300, stunned).
func _q(name: String, enemy_view: bool) -> void:
	_reset()
	cam_at = base + Vector2(420, 0)
	foe.teleport(base + Vector2(380, 10))
	if enemy_view:
		w.local_team = 1
	await _sec(0.3)
	var f0 := frame
	c.cast("q", base + Vector2(120, 10), 0, false, base + Vector2(600, 10))
	await _sec(2.2)
	w.local_team = 0
	_mark(name, f0)


## W: G. hurt inside, Margulon and a dummy inside, channel 3 s, then pressing W again stops it.
func _w(name: String) -> void:
	_reset()
	ally.teleport(base + Vector2(-230, -120))
	ally.hp = ally.stats.max_hp * 0.4
	foe.teleport(base + Vector2(300, 90))
	dummy.teleport(base + Vector2(-120, 260))
	await _sec(0.3)
	var f0 := frame
	c.cast("w", c.global_position, 0)
	await _sec(1.2)
	ally.command("move", [base + Vector2(120, -200)])
	await _sec(1.6)
	ally.command("move", [base + Vector2(-650, -220)])
	await _sec(0.8)
	c.command("cast", ["w", c.global_position, 0])
	await _sec(0.05)
	c.command("stop", [])
	await _sec(1.0)
	dummy.teleport(base + Vector2(1400, -900))
	_mark(name, f0)


## W start -> hold -> stop, close up: cast_w (rise) -> w_loop (levitating) -> w_end (settles); the overlay
## lists each clip change.
func _wcycle() -> void:
	_reset()
	cam_at = base
	ally.teleport(base + Vector2(-170, -60))
	ally.hp = ally.stats.max_hp * 0.5
	foe.teleport(base + Vector2(1400, -900))
	await _sec(0.4)
	var f0 := frame
	c.cast("w", c.global_position, 0)
	await _sec(2.6)
	c.command("stop", [])
	await _sec(1.4)
	_mark("wcycle", f0)


## Scale check: Wynn between her ally (G. by default) and the enemy (Margulon), idle, then one basic attack.
func _side() -> void:
	_reset()
	cam_at = base
	ally.teleport(base + Vector2(-190, 0))
	foe.teleport(base + Vector2(190, 0))
	c.face_angle = 0.0
	await _sec(0.6)
	var f0 := frame
	events.append([frame, "left: %s   middle: Wynn   right: %s" % [str(ally.get("char_id")), str(foe.get("char_id"))]])
	await _sec(1.2)
	c.attack_target = foe
	await _sec(1.0)
	c.attack_target = null
	_mark("side", f0)


## E to a spot 520 to the right: the camera frames both. ee = the same moment seen by the enemy team.
func _e(name: String, enemy_view: bool) -> void:
	_reset()
	cam_at = base + Vector2(260, 0)
	await _sec(0.3)
	if enemy_view:
		w.local_team = 1
	var f0 := frame
	w.test_aim = base + Vector2(520, 40)
	c.cast("e", base + Vector2(520, 40), 0)
	await _sec(6.3)
	w.local_team = 0
	_mark(name, f0)


## R on Margulon 300 away: the cursor first pulls him up-left, then down-right.
func _r(name: String) -> void:
	_reset()
	foe.teleport(base + Vector2(320, 0))
	cam_at = base + Vector2(200, 0)
	await _sec(0.3)
	var f0 := frame
	c.cursor_pos = base + Vector2(200, -400)
	c.cast("r", foe.global_position, foe.net_id)
	await _sec(1.2)
	c.cursor_pos = base + Vector2(500, 400)
	await _sec(2.0)
	_mark(name, f0)


## 60 s W soak (bar test 9): the record count must not grow while she channels with an ally and an enemy inside.
func _soak() -> void:
	_reset()
	ally.teleport(base + Vector2(-200, -100))
	ally.hp = ally.stats.max_hp * 0.3
	foe.teleport(base + Vector2(250, 80))
	await _sec(0.3)
	var f0 := frame
	c.cast("w", c.global_position, 0)
	var lay := WynnFx.layer(w)
	for i in 60:
		await _sec(1.0)
		c.mana = c.stats.max_mana     # the channel drains ~40 mana/s; keep it going for the full minute
		if i % 5 == 4:
			ally.hp = ally.stats.max_hp * 0.3
			print("[wsoak] t=%d parts=%d ponds=%d bubbles=%d heals=%d" % [i + 1, lay.parts.size(), lay.ponds.size(),
				lay.bubbles.size(), lay.heals.size()])
	c.command("stop", [])
	await _sec(1.0)
	print("[wsoak] after stop parts=%d ponds=%d bubbles=%d" % [lay.parts.size(), lay.ponds.size(), lay.bubbles.size()])
	_mark("soak", f0)


## Budget: 5 Wynns (her + 4 bot Wynns): all channel W, three Qs, one R, one E, held for 6 s.
func _five() -> void:
	_reset()
	var wy: Array = []
	for ch in w.champions.values():
		if ch.team == 0:
			wy.append(ch)
	for i in wy.size():
		(wy[i] as Champion).teleport(base + Vector2(-500 + i * 260, (i % 2) * 180 - 90))
	foe.teleport(base + Vector2(200, 300))
	await _sec(0.3)
	var f0 := frame
	if wy.size() >= 5:
		wy[1].cast("e", base + Vector2(0, -350), 0)
		for i in [0, 3, 4]:
			wy[i].cast("q", wy[i].global_position + Vector2(100, 0), 0, false, wy[i].global_position + Vector2(900, 100))
	await _sec(0.6)
	if wy.size() >= 5:
		wy[2].cast("r", foe.global_position, foe.net_id)
		for i in [0, 3, 4]:
			wy[i].cooldowns["w"] = 0.0
			wy[i].cast("w", wy[i].global_position, 0)
	await _sec(5.0)
	for ch in wy:
		ch.cooldowns["w"] = 0.0
		ch.cast("w", ch.global_position, 0)
	await _sec(3.0)
	_mark("five", f0)


## --dbg: crosses on every socket WynnFx reads for her (names in white), to check the anchoring on the real sprite.
class SockDbg extends Node2D:
	var u: Unit

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if not is_instance_valid(u):
			return
		var cols := {"lantern": Color(1, 0.7, 0.1), "hand_L": Color(0, 1, 1), "hand_R": Color(0, 0.5, 1), "chest": Color(1, 0, 1),
			"head": Color(1, 1, 1), "staff_tip": Color(1, 1, 0), "feet": Color(1, 0, 0), "stole_a": Color(0, 1, 0), "stole_b": Color(0, 0.6, 0)}
		for n in cols:
			var p: Vector2 = u.global_position + WynnFx.socket(u, n)
			draw_line(p - Vector2(6, 0), p + Vector2(6, 0), cols[n], 2.0)
			draw_line(p - Vector2(0, 6), p + Vector2(0, 6), cols[n], 2.0)
		if u.sprite != null and str(u.sprite.animation).begins_with("attack"):
			print("[sock] %d %s f%d hand_L=%s lantern=%s" % [Engine.get_frames_drawn(), str(u.sprite.animation), u.sprite.frame,
				str(WynnFx.socket(u, "hand_L")), str(WynnFx.socket(u, "lantern"))])
		draw_string(ThemeDB.fallback_font, u.global_position + Vector2(40, 40), "%s f%d" % [str(u.sprite.animation), u.sprite.frame] if u.sprite != null else "", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
