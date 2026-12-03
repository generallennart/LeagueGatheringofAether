extends Node
## Run: godot --headless --path . res://tests/darkrai_feedback.tscn

var failed := false


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[darkrai_feedback] " + message)


func _ready() -> void:
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "darkrai"}
	add_child(load("res://scenes/main.tscn").instantiate())
	await get_tree().create_timer(0.5).timeout
	var w: World = Game.world
	var c: Champion = w.local_champion
	c.max_ranks()
	var base := float(c.stats.move_speed)
	for rank in range(1, 6):
		c.ranks.w = rank
		var expected: float = base * ([2.2, 2.4, 2.6, 2.8, 3.0][rank - 1] + 0.001 * float(c.stats.ability_power))
		check(is_equal_approx(DarkraiKit._top_speed(c), expected), "W cap at rank %d" % rank)
	c.ranks.w = 1
	check(DarkraiKit._start_w(c), "W starts")
	var overlay := DarkraiFx.overlay(w)
	var state: Dictionary = overlay.states.get(c.net_id, {})
	check(state.get("w", false) and is_equal_approx(state.get("near_range", 0.0), 1000.0), "W syncs detection radius")
	DarkraiKit._end_w(c, "death")

	var start := w.map.size * 0.5
	c.teleport(start)
	var wall := Vector2.INF
	for x in range(0, int(w.map.size.x), 50):
		for y in range(0, int(w.map.size.y), 50):
			var p := Vector2(x, y)
			if w.map.is_wall(p):
				wall = p
				break
		if wall.is_finite():
			break
	check(wall.is_finite(), "test map contains a wall")
	if wall.is_finite():
		c.teleport(wall)
		var projected := DarkraiFx.rise_origin(w, c)
		c._settle_on_open_ground()
		check(projected == c.global_position, "E warning projects the same landing point as wall settlement")
	c.teleport(start)
	var dummy: Dummy = w.spawn("dummy", {"pos": start + Vector2(550, 0), "hp": 1000000.0})
	var rise: Dictionary = c.def.abilities.e.effects[0]
	var ctx := {"caster": c, "team": c.team, "rank": 5, "dir": Vector2.RIGHT, "pos": start}
	DarkraiKit._rise(rise, ctx)
	state = overlay.states.get(c.net_id, {})
	check(state.get("rise", false) and state.get("rise_dir", Vector2.ZERO) == Vector2.RIGHT, "E syncs cast direction")
	check(state.get("rise_offset", 0.0) == 450.0 and state.get("rise_radius", 0.0) == 350.0 and state.get("rise_center", 0.0) == 75.0, "E syncs actual hitbox geometry")
	c.teleport(start + Vector2(100, 0))
	await get_tree().create_timer(0.3).timeout
	check(dummy.total_taken == 0.0 and DarkraiKit.rising(c), "E warns before damage")
	await get_tree().create_timer(1.0).timeout
	check(dummy.total_taken > 0.0 and not overlay.states[c.net_id].rise, "E damages at moved center and clears warning")

	dummy.statuses.clear()
	var before := dummy.total_taken
	DarkraiKit._rise(rise, ctx)
	c.add_status({"type": "silence", "time": 2.0}, c)
	await get_tree().create_timer(0.1).timeout
	check(not DarkraiKit.rising(c) and not overlay.states[c.net_id].rise, "interrupted E clears warning")
	await get_tree().create_timer(1.1).timeout
	check(is_equal_approx(dummy.total_taken, before), "interrupted E deals no damage")
	print("[darkrai_feedback] ", "FAIL" if failed else "PASS")
	get_tree().quit(int(failed))
