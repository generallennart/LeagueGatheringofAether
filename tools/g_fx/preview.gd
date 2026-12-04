extends Node
## G. VFX capture harness (not part of the game). Plays every ability through the REAL kit (GKit sends the "gfx"
## events) in a busy practice scene at game zoom and prints the frame span of each shot, so tools/g_fx/capture.sh
## can cut a GIF per ability from Godot's movie writer output.
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/g/f.png res://tools/g_fx/preview.tscn -- --only=aa,q,w,e,r
## Prints "[gcap] <name> <start_frame> <end_frame>" and "[gcount] f=.. parts=.." (particle budget).

var w: World
var c: Champion
var foes: Array = []
var frame := 0
var only := []
var base := Vector2.ZERO
var homes := {}
var peak := 0


func _ready() -> void:
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	only = str(args.get("only", "aa,q,qe,w,e,em,ee,r,re,stack,lvl")).split(",")
	Game.cmdline = {"auto": "practice", "map": str(args.get("map", "arena")), "char": "g", "bots_red": "1",
		"red_char": str(args.get("red_char", "margulon"))}
	add_child(load("res://scenes/main.tscn").instantiate())
	await _sec(1.0)
	w = Game.world
	c = w.local_champion
	w.cam_locked = true
	c.max_ranks()
	for s in ["q", "w", "e", "r"]:
		c.ranks[s] = 5 if s != "r" else 3
	if not args.has("runes"):   # no rune page: rune procs are engine visuals, not G.'s
		for ch in w.champions.values():
			ch.rune_state = null
			ch.rune_page = {"major": [], "minor": []}
	base = w.map.size * 0.5 + Vector2(-350, 120)
	if args.has("strip"):   # old stand-in mode; character.json now ships the final state (all hit styles "none")
		_strip_stock(c.def)
	await _scene_setup()
	for name in only:
		match name:
			"aa": await _aa()
			"q": await _q(false)
			"qe": await _q(true)
			"w": await _w(false)
			"we": await _w(true)
			"e": await _e("e", false, 560.0)
			"em": await _e("em", false, -1.0)
			"ee": await _e("ee", true, 1050.0)
			"r": await _r(false)
			"re": await _r(true)
			"stack": await _stack()
			"lvl": await _lvl()
	print("[gcap] done ", frame, " peak_parts ", peak)
	get_tree().quit()


## Removes the stock effects GFx replaces (in memory only): damage "vfx" strings, attack.hit_vfx, "vfx" effects
## of kind particles/ring/telegraph, and "show" on the empowered-R pull area.
func _strip_stock(d) -> void:
	if d is Dictionary:
		if d.has("hit_vfx"):
			d["hit_vfx"] = ""
		if str(d.get("type", "")) == "damage" and d.has("vfx"):
			d.erase("vfx")
		if str(d.get("type", "")) == "area":
			d["show"] = false
			d.erase("vfx")
		for k in d.keys():
			var v = d[k]
			if v is Array:
				var keep: Array = []
				for e in v:
					if e is Dictionary and str(e.get("type", "")) == "vfx" and str(e.get("kind", "")) in ["particles", "ring", "telegraph"]:
						continue
					if e is Dictionary and str(e.get("type", "")) == "text":
						continue
					keep.append(e)
					_strip_stock(e)
				d[k] = keep
			elif v is Dictionary:
				_strip_stock(v)


func _process(_d: float) -> void:
	frame += 1
	if w != null and is_instance_valid(c) and w.camera != null:
		w.camera.global_position = c.global_position + Vector2(0, -50)   # G. dead centre (runs after World: priority)
	if w != null:
		_keep_foes()
		var lay := GFx.layer(w)
		if lay != null:
			peak = maxi(peak, lay.parts.size())
	if w != null and frame % 15 == 0:
		var lay := GFx.layer(w)
		print("[gcount] f=%d parts=%d fx_nodes=%d fps=%d" % [frame, lay.parts.size() if lay != null else 0,
			w.fx_layer.get_child_count(), Engine.get_frames_per_second()])


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


## Clean stage (reviewer R2 P0-1): one target dummy for AA/Q/W, one frozen champion for the E/R pulls, no minions.
func _scene_setup() -> void:
	c.teleport(base)
	var d: Dummy = w.spawn("dummy", {"pos": base + Vector2(250, 30), "hp": 1000000.0, "team": 1})
	homes[d] = d.global_position
	foes.append(d)
	_foe(base + Vector2(560, -200))
	c.mana = 99999.0
	await _sec(0.2)


func _reset(emp := "") -> void:
	for s in c.cooldowns:
		c.cooldowns[s] = 0.0
	c.mana = 99999.0
	c.hp = c.stats.max_hp
	w.test_aim = null
	c.attack_target = null
	for s in ["q", "w", "e", "r"]:
		c.counters["emp_" + s] = 1.0 if s == emp else 0.0
	c.counters["g_stacks"] = 120.0 if emp != "" else 20.0
	c.stats_dirty = true
	GKit._refresh(c)
	c.teleport(base)
	foes[0].teleport(homes[foes[0]])
	foes[1].teleport(homes[foes[1]])


## An enemy champion standing still (a red bot with its AI off) with lots of health.
func _foe(at: Vector2) -> Unit:
	for ch in w.champions.values():
		if ch.team == 1 and not foes.has(ch) and not ch.dead:
			ch.brain = null
			ch.is_bot = false
			ch.teleport(at)
			homes[ch] = at
			ch.stats.max_hp = 1000000.0
			ch.hp = 1000000.0
			foes.append(ch)
			return ch
	var d: Dummy = w.spawn("dummy", {"pos": at, "hp": 1000000.0, "team": 1})
	homes[d] = at
	foes.append(d)
	return d


func _keep_foes() -> void:
	for f in foes:
		if is_instance_valid(f):
			f.hp = 1000000.0
	if is_instance_valid(c):
		c.hp = c.stats.max_hp


func _mark(name: String, f0: int) -> void:
	print("[gcap] %s %d %d" % [name, f0, frame])


func _aa() -> void:
	_reset()
	var t: Unit = foes[1]
	homes[t] = base + Vector2(150, 20)
	t.teleport(homes[t])
	var f0 := frame
	c.attack_target = t
	await _sec(3.0)
	c.attack_target = null
	await _sec(0.5)
	homes[t] = base + Vector2(560, -200)
	t.teleport(homes[t])
	_mark("aa", f0)


func _q(emp: bool) -> void:
	_reset("q" if emp else "")
	var t: Unit = foes[1]
	var at: Vector2 = base + (Vector2(330, 20) if emp else Vector2(170, 20))
	homes[t] = at
	t.teleport(at)
	await _sec(0.3)
	var f0 := frame
	c.cast("q", t.global_position, t.net_id)
	await _sec(1.6)
	homes[t] = base + Vector2(560, -200)
	t.teleport(homes[t])
	_mark("qe" if emp else "q", f0)


func _w(emp: bool) -> void:
	_reset("w" if emp else "")
	var f0 := frame
	w.test_aim = base + Vector2(450, 160)
	c.cast("w", w.test_aim, 0)
	await _sec(1.6)
	# then hit a few times: the attack-speed pips go out one per attack
	var t: Unit = foes[1]
	t.teleport(c.global_position + Vector2(140, 10))
	c.attack_target = t
	await _sec(3.2)
	c.attack_target = null
	await _sec(0.4)
	t.teleport(homes[t])
	_mark("we" if emp else "w", f0)


## E: hit a champion at `dist` (or miss when dist < 0).
func _e(name: String, emp: bool, dist: float) -> void:
	_reset("e" if emp else "")
	var t: Unit = foes[1]
	var dir := Vector2(1, -0.15).normalized()
	if dist > 0.0:
		t.teleport(base + dir * dist)
		homes[t] = t.global_position
	await _sec(0.2)
	var f0 := frame
	var aim: Vector2 = base + (dir if dist > 0.0 else Vector2(-0.2, 1).normalized()) * 600.0
	w.test_aim = aim
	c.cursor_pos = aim
	c.cast("e", aim, 0)
	await _sec(2.4)
	homes[t] = base + Vector2(560, -200)
	t.teleport(homes[t])
	_mark(name, f0)


func _r(emp: bool) -> void:
	_reset("r" if emp else "")
	var f0 := frame
	c.cast("r", c.global_position, 0)
	await _sec(1.2)
	c.command("move", [base + Vector2(220, 60)])
	await _sec(2.0)
	c.command("move", [base + Vector2(0, -60)])
	await _sec(2.6)
	_mark("re" if emp else "r", f0)


## Farming: 4 minion kills in a row (the last a cannon: +3), the dummy moved out of the way.
func _stack() -> void:
	_reset()
	var d: Unit = foes[0]
	d.teleport(base + Vector2(-600, -400))
	var f0 := frame
	for i in 4:
		var at := base + Vector2.from_angle(-0.6 + i * 0.45) * 150.0
		var m = w.spawn("minion", {"pos": at, "team": 1, "type": "siege" if i == 3 else "melee"})
		await _sec(0.05)
		for k in 40:
			if not is_instance_valid(m) or m.dead:
				break
			m.hp = minf(m.hp, 1.0)
			m.teleport(at)
			c.attack_target = m
			await _sec(0.05)
		c.attack_target = null
		await _sec(0.45)
	await _sec(0.6)
	d.teleport(homes[d])
	_mark("stack", f0)


func _lvl() -> void:
	_reset()
	c.counters["g_stacks"] = 50.0
	GKit._refresh(c)
	await _sec(0.3)
	var f0 := frame
	GKit.empower(c, "w")
	await _sec(1.6)
	_mark("lvl", f0)
