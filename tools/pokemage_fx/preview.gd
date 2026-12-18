extends Node
## Poke-Mage VFX capture harness (not part of the game). Plays every ability through the REAL kit and character.json
## on the arena at game zoom and prints "[pmcap] <shot> <f0> <f1>" so tools/pokemage_fx/capture.sh can cut a GIF,
## MP4 and contact sheet per shot from the movie writer.
##   tools/pokemage_fx/capture.sh <out_dir> [side,aa,q,w,e,r]
## Shots: side (idle next to the enemy, then walking), aa (basic attack pokes: marks), q (Q through the marked
## enemy: the hand flies, the mark explodes "POKE!"), w (far taps on the enemy), e (E shove: "YOU!", push, stun),
## r (the held beam for 3 s, then "Stop Poking").

var w: World
var c: Champion
var foe: Unit
var frame := 0
var only := []
var base := Vector2.ZERO
var cam_at = null
var cam_off := Vector2(0, -40)
var label: Label
var events: Array = []
var shot := ""
var shot_f0 := 0


func _ready() -> void:
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "side,aa,q,w,e,r")).split(",")
	Game.cmdline = {"auto": "practice", "map": str(args.get("map", "arena")), "char": "pokemage", "bots_red": "1",
		"red_char": str(args.get("red_char", "hackan")), "bots_blue": "0"}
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
	PokeMageFx.trace = func(d: Dictionary) -> void:
		events.append([frame, str(d.get("k", "")) + ("/" + str(d.get("s")) if d.has("s") else "")])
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
		if ch.team == 1:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-300, 120)
	_reset()
	await _sec(0.3)
	for name in only:
		shot = name
		shot_f0 = frame
		events.clear()
		match name:
			"side": await _side()
			"aa": await _aa()
			"q": await _q()
			"w": await _w()
			"e": await _e()
			"r": await _r()
	print("[pmcap] done ", frame)
	get_tree().quit()


func _process(_d: float) -> void:
	frame += 1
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
		if is_instance_valid(foe):
			foe.hp = foe.stats.max_hp
		if is_instance_valid(c) and not c.dead:
			c.hp = c.stats.max_hp
			c.mana = c.stats.max_mana
	if label != null and w != null and is_instance_valid(c):
		var txt := "%s   frame %d   t %.2f s" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0]
		if c.sprite != null:
			txt += "   clip: %s f%d" % [str(c.sprite.animation).get_slice("/", 0), c.sprite.frame]
		for e in events:
			txt += "\n  %+.2f s  %s" % [(int(e[0]) - shot_f0) / 30.0, str(e[1])]
		label.text = txt


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	for ch in w.champions.values():
		for sid in ["pm_r", "pm_r_link", "pm_r_pose"]:
			ch.remove_status_id(sid)
		ch.stats_dirty = true
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.attack_target = null
		ch.command("stop", [])
	cam_at = null
	c.attack_target = null
	c.teleport(base)
	c.face_angle = 0.0
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(1400, -800))
	c.set_meta("pm_cds", {})


func _mark(name: String, f0: int) -> void:
	print("[pmcap] %s %d %d" % [name, f0, frame])


func _cast(slot: String, pos: Vector2, tid := 0) -> void:
	c.command("cast", [slot, pos, tid])


func _side() -> void:
	_reset()
	foe.teleport(base + Vector2(220, 0))
	cam_at = base + Vector2(110, 0)
	var f0 := frame
	await _sec(1.5)
	c.command("move", [base + Vector2(-300, 120)])
	await _sec(1.6)
	c.command("move", [base])
	await _sec(1.6)
	_mark("side", f0)


func _aa() -> void:
	_reset()
	foe.teleport(base + Vector2(420, 40))
	cam_at = base + Vector2(210, 0)
	await _sec(0.2)
	var f0 := frame
	c.attack_target = foe
	await _sec(3.2)
	c.attack_target = null
	await _sec(0.6)
	_mark("aa", f0)


func _q() -> void:
	_reset()
	foe.teleport(base + Vector2(600, 60))
	cam_at = base + Vector2(420, 0)
	await _sec(0.2)
	var f0 := frame
	c.attack_target = foe
	await _sec(1.0)
	c.attack_target = null
	_cast("q", foe.global_position)
	await _sec(1.8)
	_mark("q", f0)


func _w() -> void:
	_reset()
	foe.teleport(base + Vector2(700, 40))
	cam_at = base + Vector2(380, 0)
	await _sec(0.2)
	var f0 := frame
	_cast("w", foe.global_position)
	await _sec(2.6)
	_mark("w", f0)


func _e() -> void:
	_reset()
	foe.teleport(base + Vector2(330, 40))
	cam_at = base + Vector2(400, 0)
	await _sec(0.2)
	var f0 := frame
	c.attack_target = foe
	await _sec(0.9)
	c.attack_target = null
	_cast("e", foe.global_position, foe.net_id)
	await _sec(2.2)
	_mark("e", f0)


func _r() -> void:
	_reset()
	foe.teleport(base + Vector2(800, 120))
	cam_at = base + Vector2(400, 0)
	await _sec(0.2)
	var f0 := frame
	_cast("r", foe.global_position, foe.net_id)
	await _sec(1.5)
	foe.teleport(foe.global_position + Vector2(-200, -260))
	await _sec(1.6)
	_cast("r", foe.global_position, foe.net_id)
	await _sec(0.8)
	_mark("r", f0)
