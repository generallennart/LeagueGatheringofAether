extends Node
## Riot Warrior VFX capture harness (not part of the game). Plays his abilities through the REAL kit and character.json
## on the arena at game zoom and prints the frame span of each shot ("[rwcap] <name> <f0> <f1>") so
## tools/riot_fx/capture.sh can cut a GIF + contact sheet per shot from the movie writer.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/sm/f.png res://tools/riot_fx/preview.tscn -- --only=aa,qt,qh,qf,w,e,r
## Shots: aa (attacks while he is low: claw rakes + gold heal), qt (Q tap from range), qh (short hold: lunge bite),
## qf (full hold: lunge through), w (howl, then the marked enemy runs: blood trail + symbol), e (bristle, recast roar),
## r (blink behind, five hits).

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


func _ready() -> void:
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,qt,qh,qf,w,e,r")).split(",")
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "riotwarrior", "bots_red": "1",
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
			"qt": await _q(380.0, 0.05)
			"qh": await _q(380.0, 0.3)
			"qf": await _q(300.0, 1.0)
			"w": await _w()
			"e": await _e()
			"r": await _r()
		print("[rwcap] %s %d %d" % [name, shot_f0, frame])
	print("[rwcap] done ", frame)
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
	c.face_angle = 0.0
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(400, 0))


func _place(d: float, ang := 0.0) -> void:
	foe.teleport(c.global_position + Vector2.from_angle(ang) * d)


func _aa() -> void:
	my_hp = 0.3
	c.hp = c.stats.max_hp * 0.3
	_place(200.0, 0.4)
	c.command("attack", [foe.net_id])
	await _sec(3.2)
	c.command("stop", [])


func _q(d: float, hold: float) -> void:
	_place(d, 0.3)
	await _sec(0.2)
	c.cast("q", foe.global_position, foe.net_id)
	await _sec(hold)
	c.command("slot_release", ["q", foe.global_position])
	await _sec(1.6)


func _w() -> void:
	_place(700.0, -0.3)
	foe_hp = 0.3
	await _sec(0.2)
	c.cast("w", c.global_position, 0)
	await _sec(0.4)
	foe_free = true
	foe.command("move", [foe.global_position + Vector2(500, 150)])
	c.command("move", [foe.global_position + Vector2(300, 100)])
	await _sec(2.6)


func _e() -> void:
	_place(220.0, 0.2)
	await _sec(0.2)
	c.cast("e", c.global_position, 0)
	await _sec(1.3)
	c.cast("e", c.global_position, 0)
	await _sec(1.6)


func _r() -> void:
	_place(600.0, 0.1)
	await _sec(0.2)
	c.cast("r", foe.global_position, foe.net_id)
	await _sec(2.4)
