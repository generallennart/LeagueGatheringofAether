extends Node
## Margulon VFX capture harness (not part of the game). Plays every ability through the REAL kit in a busy practice
## scene (minions fighting, two enemy champions) at real game zoom and prints the frame time of each shot, so
## tools/margulon_fx/capture.sh can cut a GIF per ability from Godot's movie writer output.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/mg/f.png res://tools/margulon_fx/preview.tscn -- --only=aa,q,w,e,r
## Prints "[mgcap] <name> <start_frame> <end_frame>" and "[mgcount] t=.. parts=.. nodes=.." (particle budget).

const FPS := 30.0
var w: World
var c: Champion
var foes: Array = []
var frame := 0
var only := []
var base := Vector2.ZERO
var homes := {}


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,q,w,e,r,hover")).split(",")
	Game.cmdline = {"auto": "practice", "map": str(args.get("map", "arena")), "char": "margulon", "bots_red": "2",
		"red_char": "hackan,maul"}
	add_child(load("res://scenes/main.tscn").instantiate())
	await _sec(1.0)
	w = Game.world
	c = w.local_champion
	c.max_ranks()
	for s in ["q", "w", "e", "r"]:
		c.ranks[s] = 5 if s != "r" else 3
	base = w.map.size * 0.5 + Vector2(-350, 120)
	_standin()
	await _scene_setup()
	for name in only:
		match name:
			"aa": await _aa()
			"q": await _q()
			"w": await _w()
			"e": await _e()
			"e2": await _e_steer()
			"r": await _r()
			"rv": await _r_enemy_view()
			"qh": await _q_hit_synthetic()
			"recall": await _recall()
			"hover": await _hover()
			"aa4": await _aa_dirs()
			"runs": await _runs()
			"death": await _death()
			"size": await _size()
	print("[mgcap] done ", frame)
	get_tree().quit()


func _process(_d: float) -> void:
	frame += 1
	if w != null:
		_keep_foes()
	if w != null and frame % 15 == 0:
		var lay := MargulonFx.layer(w)
		print("[mgcount] f=%d parts=%d fx_nodes=%d nodes=%d fps=%d" % [frame, lay.parts.size() if lay != null else 0,
			w.fx_layer.get_child_count(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Engine.get_frames_per_second()])


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


## Until the anim thread ships sprites: show a still from the lead's first-pass render on the placeholder body.
func _standin() -> void:
	if c.def.has("sprite"):
		return
	var p := "res://tools/margulon_fx/standin.png"
	if not ResourceLoader.exists(p):
		return
	var s := Sprite2D.new()
	s.texture = load(p)
	s.offset = Vector2(0, -s.texture.get_height() * 0.5 + 20)
	s.name = "Standin"
	c.add_child(s)
	for ch in c.get_children():   # hide the placeholder orb
		if ch is CanvasItem and ch != s and not (ch is Control) and ch.name != "Standin" and not ch.get_class().contains("Label"):
			pass


func _scene_setup() -> void:
	c.teleport(base)
	_foe("hackan", base + Vector2(420, 40))
	_foe("maul", base + Vector2(560, -200))
	c.mana = 99999.0
	# a melee fight in front of him: blue and red minions brawling
	for i in 4:
		w.spawn("minion", {"pos": base + Vector2(420 + i * 40, -120 + i * 70), "team": 0, "type": "melee" if i < 3 else "caster"})
		w.spawn("minion", {"pos": base + Vector2(560 + i * 40, -110 + i * 70), "team": 1, "type": "melee" if i < 3 else "caster"})
	await _sec(0.2)


func _reset() -> void:
	for s in c.cooldowns:
		c.cooldowns[s] = 0.0
	c.mana = 99999.0
	c.hp = c.stats.max_hp
	w.test_aim = null


## An enemy champion standing still (a red bot with its AI switched off) with lots of health.
func _foe(char_id: String, at: Vector2) -> Unit:
	for ch in w.champions.values():
		if ch.team == 1 and not foes.has(ch):
			ch.brain = null
			ch.is_bot = false
			ch.teleport(at)
			homes[ch] = at
			ch.stats.max_hp = 1000000.0
			ch.hp = 1000000.0
			foes.append(ch)
			return ch
	var d: Dummy = w.spawn("dummy", {"pos": at, "hp": 1000000.0, "team": 1})
	foes.append(d)
	return d


func _keep_foes() -> void:
	for f in foes:
		if is_instance_valid(f):
			f.hp = 1000000.0
			if homes.has(f) and f.global_position.distance_to(homes[f]) > 2.0:
				f.attack_target = null
				f.teleport(homes[f])
	if is_instance_valid(c):
		c.hp = c.stats.max_hp


func _mark(name: String, f0: int) -> void:
	print("[mgcap] %s %d %d" % [name, f0, frame])


func _aa() -> void:
	_reset()
	var t: Unit = foes[0]
	var f0 := frame
	c.attack_target = t
	await _sec(3.2)
	c.attack_target = null
	await _sec(0.6)
	_mark("aa", f0)


func _q() -> void:
	_reset()
	var f0 := frame
	w.test_aim = base + Vector2(700, -60)
	c.cast("q", w.test_aim, 0)
	await _sec(2.4)
	w.test_aim = base + Vector2(-500, 380)
	c.cast("q", w.test_aim, 0)
	await _sec(2.4)
	_mark("q", f0)


func _w() -> void:
	_reset()
	var t: Unit = foes[0]
	var f0 := frame
	c.cast("w", t.global_position, t.net_id)
	await _sec(4.5)
	c.cast("w", t.global_position, t.net_id)   # recast: the 1 s end animation (steam)
	await _sec(1.6)
	_mark("w", f0)


func _e() -> void:
	_reset()
	var t: Unit = foes[1]
	homes[t] = base + Vector2(650, -150)
	t.teleport(homes[t])
	var f0 := frame
	w.test_aim = t.global_position
	c.cursor_pos = w.test_aim
	c.cast("e", w.test_aim, t.net_id)
	await _sec(1.1)
	c.cast("e", w.test_aim, t.net_id)
	await _sec(2.4)
	_mark("e", f0)


func _e_steer() -> void:
	_reset()
	var f0 := frame
	w.test_aim = base + Vector2(0, -600)
	c.cursor_pos = w.test_aim
	c.cast("e", w.test_aim, 0)
	await _sec(0.5)
	c.cast("e", w.test_aim, 0)
	for i in 40:
		var a := -PI / 2 + i * 0.08
		w.test_aim = base + Vector2.from_angle(a) * 500.0
		c.cursor_pos = w.test_aim
		await _sec(0.05)
	c.cast("e", w.test_aim, 0)
	await _sec(2.0)
	_mark("e2", f0)


func _r() -> void:
	_reset()
	var f0 := frame
	var at := base + Vector2(300, 0)
	w.test_aim = at
	c.cast("r", at, 0)
	await _sec(7.0)
	_mark("r", f0)


func _hover() -> void:
	_reset()
	var f0 := frame
	for s in ["q", "w", "e", "r"]:
		w.aim_slot = s
		for i in 20:
			w.test_aim = base + Vector2.from_angle(i * 0.12 - 0.8) * (500.0 + i * 12.0)
			await _sec(0.05)
	w.aim_slot = ""
	_mark("hover", f0)


## R seen by an enemy inside the area: the local player becomes the frozen enemy champion, so the exit chevrons
## (enemy-only) and the minimap area show. Then W from the locked enemy's side (the dashed break ring).
func _r_enemy_view() -> void:
	_reset()
	var f0 := frame
	var t: Unit = foes[0]
	var at := t.global_position + Vector2(-250, 120)
	w.test_aim = at
	c.cast("r", at, 0)
	await _sec(0.3)
	var me = w.local_champion
	w.local_champion = t
	await _sec(3.0)
	c.cast("w", t.global_position, t.net_id)
	await _sec(2.0)
	w.local_champion = me
	_mark("rv", f0)


## The v2 Q in-flight champion hit, played from synthetic events (until the kit sends q_hit / q_land).
func _q_hit_synthetic() -> void:
	_reset()
	var f0 := frame
	var t: Unit = foes[0]
	MargulonFx.play(w, {"k": "q_hit", "p": t.global_position, "u": t.net_id})
	await _sec(0.1)
	MargulonFx.play(w, {"k": "q_boom", "p": t.global_position, "r": 300.0})
	await _sec(1.4)
	_mark("qh", f0)


## Recall (zippo + drags + exhales on the anim's clip events): 4 s of the loop, then cancelled by a stop.
func _recall() -> void:
	_reset()
	var f0 := frame
	c.start_recall()
	await _sec(4.2)
	c.command("stop", [])
	if c.has_method("_cancel_recall"):
		c.call("_cancel_recall")   # "stop" alone doesn't end a recall: don't let it take him to the fountain
	await _sec(0.6)
	_mark("recall", f0)


## Basic attacks in 8 directions (the muzzle socket per facing): the target circles him, one burst per spot.
func _aa_dirs() -> void:
	_reset()
	c.teleport(base)
	var f0 := frame
	var t: Unit = foes[0]
	var home: Vector2 = homes.get(t, t.global_position)
	for i in 8:
		var at := c.global_position + Vector2.from_angle(i * TAU / 8.0) * 380.0
		homes[t] = at
		t.teleport(at)
		c.attack_target = t
		await _sec(1.25)
		c.attack_target = null
		await _sec(0.15)
	homes[t] = home
	t.teleport(home)
	await _sec(0.4)
	_mark("aa4", f0)


## The same little walk twice: plain "run", then "run@w" while W is locked on the target (cut side by side).
func _runs() -> void:
	for take in ["run", "runw"]:
		_reset()
		c.teleport(base)
		await _sec(0.3)
		var f0 := frame
		if take == "runw":
			c.cast("w", foes[0].global_position, foes[0].net_id)
			await _sec(0.25)
		# a square (E, S, W, N) plus two diagonals; run@w gets ~2 s of it
		var legs := [Vector2(300, 0), Vector2(0, 230), Vector2(-300, 0), Vector2(0, -230), Vector2(230, 170), Vector2(-230, -170)]
		if take == "runw":
			legs = legs.slice(0, 3)
		for d in legs:
			c.command("move", [c.global_position + d])
			await _sec(0.8)
		c.command("stop", [])
		await _sec(0.4)
		_mark(take, f0)
	await _sec(1.0)


## Death clip (lands on his back, hat rolls), then a respawn back at the spot.
func _death() -> void:
	_reset()
	c.teleport(base)
	await _sec(0.3)
	var f0 := frame
	c.die()
	await _sec(2.6)
	c.respawn()
	c.teleport(base)
	_reset()
	await _sec(0.5)
	_mark("death", f0)


## Size check: Margulon between Hackan and Maul, idle, then all three walk a step.
func _size() -> void:
	_reset()
	c.teleport(base)
	var spots := [base + Vector2(-190, 0), base + Vector2(190, 0)]
	for i in mini(2, foes.size()):
		homes[foes[i]] = spots[i]
		foes[i].teleport(spots[i])
		print("[mgsize] %s at %s" % [str(foes[i].def.get("id", foes[i].name)) if foes[i] is Champion else "dummy", str(spots[i])])
	await _sec(0.3)
	var f0 := frame
	await _sec(2.0)
	c.command("move", [base + Vector2(0, 120)])
	await _sec(1.2)
	_mark("size", f0)
