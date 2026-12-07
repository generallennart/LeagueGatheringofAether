extends Node
## Melee swing capture harness (not part of the game): a champion attacks a still target in several directions at
## game zoom, so the swing trail and the weapon reach can be checked frame by frame. Prints "[mcap] <shot> <f0> <f1>".
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 \
##       --write-movie /tmp/m/f.png res://tools/melee_fx/preview.tscn -- --char=g --angles=0,90,180,270 --swings=2
## Options: --foe=<char> (default ember), --zoom=<camera zoom> (default the game's 0.8), --dbg (draw the blade path).

var w: World
var c: Champion
var foe: Unit
var frame := 0
var base := Vector2.ZERO


func _ready() -> void:
	process_priority = 1000
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var ch_id := str(args.get("char", "g"))
	var angles: Array = Array(str(args.get("angles", "0,90,180,270")).split(",")).map(func(s): return float(s))
	var swings := int(args.get("swings", "2"))
	Game.cmdline = {"auto": "practice", "map": "arena", "char": ch_id, "bots_red": "1", "red_char": str(args.get("foe", "ember")),
		"bots_blue": "0"}
	if args.has("dbg"):
		Game.cmdline["debug_hitboxes"] = "1"
	add_child(load("res://scenes/main.tscn").instantiate())
	await _sec(1.0)
	w = Game.world
	c = w.local_champion
	w.cam_locked = true
	if args.has("zoom"):
		w.cam_zoom = float(args.zoom)
	for u in w.champions.values():
		u.rune_state = null
		u.rune_page = {"major": [], "minor": []}
		if u != c:
			u.brain = null
			u.is_bot = false
			foe = u
	base = w.map.size * 0.5 + Vector2(-300, 120)
	c.teleport(base)
	await _sec(0.5)
	for ang in angles:
		c.attack_target = null
		c.command("stop", [])
		var reach: float = c.stats.attack_range + c.radius + foe.radius - 20.0
		foe.teleport(base + Vector2.from_angle(deg_to_rad(ang)) * reach)
		c.teleport(base)
		await _sec(0.5)
		var f0 := frame
		c.attack_target = foe
		await _sec(swings / maxf(c.stats.attack_speed, 0.2) + 0.3)
		c.attack_target = null
		c.command("stop", [])
		await _sec(0.4)
		print("[mcap] %s_%d %d %d" % [ch_id, int(ang), f0, frame])
	get_tree().quit()


func _process(_d: float) -> void:
	frame += 1
	if w == null:
		return
	if w.camera != null:
		w.camera.global_position = base + Vector2(0, -40)
	if is_instance_valid(foe):
		foe.attack_target = null
		foe.move_goal = null
		foe.path = PackedVector2Array()
		foe.stats.max_hp = 1000000.0
		foe.hp = 1000000.0
	if is_instance_valid(c):
		c.hp = c.stats.max_hp


func _sec(s: float) -> void:
	await get_tree().create_timer(s, false).timeout
