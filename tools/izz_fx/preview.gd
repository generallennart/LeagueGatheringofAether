extends Node
## Izzetine VFX capture harness (not part of the game). Plays her abilities through the REAL kit and character.json
## on the arena at game zoom, without rune pages, and prints "[izcap] <name> <f0> <f1>" per shot so
## tools/izz_fx/capture.sh can cut a GIF + MP4 + contact sheet per shot from the movie writer.
## Shots: aa (attacks colorless, then red, then blue), q (Shock), qb (Thought Scour), qr (Lightning Bolt),
## w (dash + the three picks one after another), e (Stifle), eb (Counterspell), er (Reiterate),
## pn (Shock through a colorless puddle), pr (red puddle pop + re-fire), pb (blue chain through 3 puddles), r (Storm).

var w: World
var c: Champion
var foe: Unit
var frame := 0
var only := []
var base := Vector2.ZERO
var cam_off := Vector2(0, -40)
var cam_at = null
var label: Label
var shot := ""
var shot_f0 := 0


func _ready() -> void:
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,q,qb,qr,w,e,eb,er,pn,pr,pb,r")).split(",")
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "izzetine", "bots_red": "1",
		"red_char": str(args.get("red_char", "g")), "bots_blue": "1", "blue_char": "margulon"}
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
		if s_has(ch):
			ch.ranks["w"] = 6
		if ch.team == 1:
			foe = ch
	base = w.map.size * 0.5 + Vector2(-300, 120)
	_reset()
	await _sec(0.3)
	for name in only:
		shot = name
		shot_f0 = frame
		match name:
			"aa": await _aa()
			"q": await _q("q", "")
			"qb": await _q("qb", "e")
			"qr": await _q("qr", "q")
			"w": await _w()
			"e": await _e("e", "")
			"eb": await _e("eb", "e")
			"er": await _e("er", "q")
			"pn": await _pud("pn", "", "")
			"pr": await _pud("pr", "q", "")
			"pb": await _chain()
			"r": await _r()
	print("[izcap] done ", frame)
	get_tree().quit()


func s_has(ch) -> bool:
	return ch.char_id == "izzetine"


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
					ch.path = PackedVector2Array()
		if is_instance_valid(foe):
			foe.stats.max_hp = 1000000.0
			foe.hp = 1000000.0
		if is_instance_valid(c) and not c.dead:
			c.hp = c.stats.max_hp
			c.mana = c.stats.max_mana
	if label != null and w != null and is_instance_valid(c):
		var txt := "%s   frame %d   t %.2f s   colour %d" % [shot, frame - shot_f0, (frame - shot_f0) / 30.0,
			int(c.counters.get("izz_color", 0.0))]
		if c.sprite != null:
			txt += "   clip: %s f%d" % [str(c.sprite.animation).get_slice("/", 0), c.sprite.frame]
		label.text = txt


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


func _reset() -> void:
	for ch in w.champions.values():
		ch.stats_dirty = true
		for s in ch.cooldowns:
			ch.cooldowns[s] = 0.0
		ch.attack_target = null
		ch.command("stop", [])
	w.test_aim = null
	cam_at = null
	cam_off = Vector2(0, -40)
	c.attack_target = null
	c.counters["izz_pick"] = 0.0            # every shot starts colorless (q / e inherited blue from aa / w)
	IzzetineKit.set_color(c, IzzetineKit.NONE)
	IzzetineKit._sync(c)
	c.teleport(base)
	c.face_angle = 0.0
	for ch in w.champions.values():
		if ch.team == 0 and ch != c:
			ch.teleport(base + Vector2(-900, 600))
	if is_instance_valid(foe):
		foe.teleport(base + Vector2(1200, -700))


func _cd() -> void:
	for s in c.cooldowns:
		c.cooldowns[s] = 0.0


## W then a pick ("q" red, "e" blue); "" = stay colorless.
func _colour(pick: String) -> void:
	if pick == "":
		return
	_cd()
	c.cast("w", c.global_position + Vector2(-60, 0), 0)
	await _sec(0.45)
	IzzetineKit.choose(c, pick)
	await _sec(0.5)
	c.teleport(base)
	_cd()


func _mark(name: String, f0: int) -> void:
	print("[izcap] %s %d %d" % [name, f0, frame])


func _aa() -> void:
	_reset()
	foe.teleport(base + Vector2(420, 30))
	cam_at = base + Vector2(200, 0)
	var f0 := frame
	for pick in ["", "q", "e"]:
		await _colour(pick)
		c.attack_target = foe
		await _sec(2.2)
		c.attack_target = null
	_mark("aa", f0)


func _q(name: String, pick: String) -> void:
	_reset()
	foe.teleport(base + Vector2(620, 40))
	cam_at = base + Vector2(320, 0)
	await _colour(pick)
	var f0 := frame
	var aim: Vector2 = foe.global_position
	w.test_aim = aim
	c.cursor_pos = aim
	c.cast("q", aim, 0)
	await _sec(2.0)
	_mark(name, f0)


func _w() -> void:
	_reset()
	foe.teleport(base + Vector2(600, 30))
	cam_at = base + Vector2(150, 0)
	var f0 := frame
	for pick in ["q", "e", "w"]:
		_cd()
		c.cast("w", c.global_position + Vector2(200, 0), 0)
		await _sec(0.5)
		IzzetineKit.choose(c, pick)
		await _sec(2.6 if pick == "w" else 1.6)
		c.teleport(base)
	_mark("w", f0)


func _e(name: String, pick: String) -> void:
	_reset()
	foe.teleport(base + Vector2(520, 30))
	cam_at = base + Vector2(260, 0)
	await _colour(pick)
	var f0 := frame
	c.cast("e", foe.global_position, foe.net_id)
	await _sec(2.4)
	_mark(name, f0)


func _pud(name: String, pick: String, _q2: String) -> void:
	_reset()
	foe.teleport(base + Vector2(650, 30))
	cam_at = base + Vector2(330, 0)
	await _colour(pick)
	c.cast("e", foe.global_position, foe.net_id)
	await _sec(1.0)
	_cd()
	var f0 := frame
	c.cast("q", foe.global_position, 0)
	await _sec(2.2)
	_mark(name, f0)


func _chain() -> void:
	_reset()
	foe.teleport(base + Vector2(700, 0))
	cam_at = base + Vector2(400, 0)
	for p in [base + Vector2(450, -200), base + Vector2(700, 0), base + Vector2(650, 260)]:
		IzzetineKit.spawn_puddle(c, p, IzzetineKit.BLUE, 5, c._make_ctx(c.def.abilities.e, p, 0))
	await _sec(0.3)
	await _colour("e")
	var f0 := frame
	c.cast("q", base + Vector2(450, -200), 0)
	await _sec(2.5)
	_mark("pb", f0)


func _r() -> void:
	_reset()
	foe.teleport(base + Vector2(600, 30))
	cam_at = base + Vector2(250, 0)
	for i in 5:
		_cd()
		c.cast("q", foe.global_position, 0)
		await _sec(0.3)
	_cd()
	var f0 := frame
	c.cast("r", c.global_position, 0)
	await _sec(1.4)
	_cd()
	c.cast("q", foe.global_position, 0)
	await _sec(2.0)
	c.command("move", [base + Vector2(-200, 100)])
	await _sec(2.2)
	_mark("r", f0)
