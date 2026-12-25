extends Node
## Scuba VFX capture harness (not part of the game). Plays his abilities through the REAL kit and character.json
## on the arena at game zoom and prints the frame span of each shot ("[sccap] <name> <f0> <f1>") so
## tools/scuba_fx/capture.sh can cut a GIF + contact sheet per shot from the movie writer.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/sm/f.png res://tools/scuba_fx/preview.tscn -- --only=aa,q,w,ww,wm,e,p,r
## Shots: aa (attacks), q (loaded lunge), w (harpoon an enemy), ww (harpoon terrain), wm (harpoon misses), e (bubble,
## then attacks stack the bleed), p (an enemy hits him: blocked damage), r (charge and the Big One, enemy at the edge).

var w: World
var c: Champion
var foe: Champion
var frame := 0
var only := []
var shot := ""
var shot_f0 := 0
var base := Vector2.ZERO
var label: Label
var foe_hp := 1.0
var my_hp := 1.0
var foe_free := false
var turn := 0.0            # --turn=<degrees>: every shot turned around him


func _ready() -> void:
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	turn = deg_to_rad(float(args.get("turn", "0")))
	only = str(args.get("only", "aa,q,w,ww,wm,e,p,r")).split(",")
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "scuba", "bots_red": "1",
		"red_char": str(args.get("red_char", "g")), "bots_blue": "0"}
	add_child(load("res://scenes/main.tscn").instantiate())
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	label = Label.new()
	label.position = Vector2(16, 60)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	cl.add_child(label)
	await _sec(2.5)        # the sprite sheets load first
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
		if ch.team != c.team:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-300, 120)
	for name in only:
		shot = name
		_reset()
		await _sec(0.4)
		shot_f0 = frame
		match name:
			"aa": await _aa()
			"q": await _q()
			"w": await _w(480.0)
			"ww": await _ww()
			"wm": await _wm()
			"e": await _e()
			"p": await _p()
			"r": await _r()
		print("[sccap] %s %d %d" % [name, shot_f0, frame])
	print("[sccap] done ", frame)
	get_tree().quit()


func _process(_d: float) -> void:
	frame += 1
	if w != null and is_instance_valid(c) and w.camera != null:
		w.camera.global_position = c.global_position + Vector2(0, -40)
	if w != null:
		for ch in w.champions.values():
			if ch != c and not foe_free:
				ch.brain = null
				ch.is_bot = false
				ch.attack_target = null
				ch.move_goal = null
				ch.amove = null
				ch.path = PackedVector2Array()
		if is_instance_valid(foe):
			foe.hp = maxf(foe.hp, foe.stats.max_hp * foe_hp) if foe_hp >= 0.99 else foe.stats.max_hp * foe_hp
		if is_instance_valid(c):
			c.mana = c.stats.max_mana
			if my_hp < 0.99:
				c.hp = minf(c.hp, c.stats.max_hp * my_hp + 60.0)
	if label != null and w != null and is_instance_valid(c):
		label.text = "%s   frame %d   t %.2f s" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0]


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	foe_hp = 1.0
	my_hp = 1.0
	foe_free = false
	for ch in w.champions.values():
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.attack_target = null
		ch.command("stop", [])
	w.test_aim = null
	c.teleport(base)
	c.face_angle = turn
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(400, 0))


func _place(d: float, ang := 0.0) -> void:
	foe.teleport(c.global_position + Vector2.from_angle(ang + turn) * d)


func _aa() -> void:
	_place(200.0, 0.4)
	c.command("attack", [foe.net_id])
	await _sec(2.6)
	c.command("stop", [])


func _q() -> void:
	_place(400.0, 0.3)
	await _sec(0.2)
	c.cast("q", c.global_position, 0)
	await _sec(0.5)
	c.command("attack", [foe.net_id])
	await _sec(1.1)
	c.command("stop", [])


func _w(d: float) -> void:
	_place(d, 0.35)
	await _sec(0.2)
	c.cast("w", foe.global_position, foe.net_id)
	await _sec(1.4)


func _ww() -> void:
	c.teleport(Vector2(530, 960))
	foe.teleport(Vector2(300, 1300))
	await _sec(0.3)
	c.cast("w", Vector2(770, 480), 0)
	await _sec(1.6)


func _wm() -> void:
	foe.teleport(Vector2(300, 1300))
	await _sec(0.2)
	c.cast("w", c.global_position + Vector2(500, 60).rotated(turn), 0)
	await _sec(1.3)


func _e() -> void:
	_place(190.0, 0.3)
	await _sec(0.2)
	c.cast("e", c.global_position, 0)
	c.command("attack", [foe.net_id])
	await _sec(5.6)
	c.command("stop", [])


func _p() -> void:
	foe_free = true
	_place(190.0, 0.5)
	foe.command("attack", [c.net_id])
	c.command("stop", [])
	await _sec(2.2)


func _r() -> void:
	_place(560.0, 0.16)
	await _sec(0.2)
	c.cast("r", c.global_position + Vector2(900, 0).rotated(turn), 0)
	await _sec(2.6)
