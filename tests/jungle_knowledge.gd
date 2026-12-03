extends Node
## Run: godot --headless --path . tests\jungle_knowledge.tscn

var world: World
var failures := 0


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _has_timer_ping(pos: Vector2) -> bool:
	return world.hud._score_boxes.any(func(box): return box[1] == "ping" and box[2][0] == "timer" and box[2][1] == pos)


func _run() -> void:
	var game = get_node("/root/Game")
	game.start_practice()
	game.set_map("rift")
	game.match_started.connect(func(cfg):
		world = World.new()
		get_tree().root.add_child(world)
		world.start(cfg)
	)
	game.start_match()
	_check(world != null and world.jungle != null, "Rift world failed to start")
	if world == null or world.jungle == null:
		get_tree().quit(1)
		return
	var jg := world.jungle
	var blue := world.local_champion
	var red: Champion = world.spawn("champion", {"peer": 4242, "team": 1, "character": blue.char_id, "name": "Red", "pos": world.map.spawn_point(1)})
	for unit in world.units:
		if unit != blue and unit != red:
			unit.stats.vision = 0.0
	world.time = 110.0
	jg.tick(0.01)
	var camp: Dictionary = jg.camps.filter(func(c): return c.kind == "blue" and c.side == 1)[0]
	var monster: Monster = camp.alive[0]
	_check(jg.known_deadline(camp.id, 0) == -2.0 and jg.known_deadline(camp.id, 1) == -2.0, "normal initial timers must be unknown")
	blue.teleport(monster.global_position)
	world.fog._collect(0)
	world.fog._compute(0)
	_check(world.fog.sees(monster, 0), "setup must populate cached visibility")
	blue.teleport(world.map.spawn_point(0))
	red.teleport(monster.global_position)
	monster.die()
	var deadline := float(camp.next)
	_check(jg.known_deadline(camp.id, 0) == -2.0, "stale visibility must not reveal a death")
	_check(is_equal_approx(jg.known_deadline(camp.id, 1), deadline), "witnessing team must receive timer")
	var blue_state: Dictionary = jg.state(0)
	var red_state: Dictionary = jg.state(1)
	_check(blue_state.next[camp.id] == -2.0 and is_equal_approx(red_state.next[camp.id], deadline), "snapshots must be team-sanitized")
	world.set_physics_process(false)
	world.hud.show_scores(true)
	world.hud.scores.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var dragon: Dictionary = jg.camps.filter(func(c): return c.kind == "dragon")[0]
	_check(_has_timer_ping(dragon.pos), "scoreboard test must draw public timer pings")
	_check(not _has_timer_ping(camp.pos), "unknown scoreboard row must not create a timer ping")
	var wolves: Dictionary = jg.camps.filter(func(c): return c.kind == "wolves" and c.side == 0)[0]
	red.teleport(world.map.spawn_point(1))
	for i in 2:
		wolves.alive[0].die()
	_check(jg.known_deadline(wolves.id, 0) == -2.0 and float(wolves.next) < 0.0, "partial clear must not create a timer")
	var last: Monster = wolves.alive[0]
	blue.teleport(last.global_position)
	last.die()
	_check(jg.known_deadline(wolves.id, 0) > world.time and jg.known_deadline(wolves.id, 1) == -2.0, "only witnessing the final monster creates a timer")
	var gromp: Dictionary = jg.camps.filter(func(c): return c.kind == "gromp" and c.side == 1)[0]
	var hidden: Monster = gromp.alive[0]
	blue.teleport(world.map.spawn_point(0))
	world.fog.add_sight(0, hidden.global_position, 500.0, 5.0)
	hidden.add_status({"type": "stealth", "time": 5.0}, null, "test_stealth")
	hidden.die()
	_check(jg.known_deadline(gromp.id, 0) == -2.0, "ground vision alone must not reveal a stealthed monster's death")
	var no_fog_camp: Dictionary = jg.camps.filter(func(c): return c.kind == "red" and c.side == 1)[0]
	var no_fog_monster: Monster = no_fog_camp.alive[0]
	no_fog_monster.add_status({"type": "stealth", "time": 5.0}, null, "test_stealth")
	world.fog.enabled = false
	_check(world.fog.witnesses_death(no_fog_monster, 0) and world.fog.point_visible(no_fog_monster.global_position, 0), "disabled fog must make deaths visible")
	no_fog_monster.die()
	_check(jg.known_deadline(no_fog_camp.id, 0) > world.time and jg.known_deadline(no_fog_camp.id, 1) > world.time, "disabled fog must share the death with both teams")
	world.fog.enabled = true
	camp.next = deadline + 77.0
	_check(is_equal_approx(jg.known_deadline(camp.id, 1), deadline), "hidden actual changes must not change last known deadline")
	camp.next = deadline
	world.time = deadline
	_check(jg.known_deadline(camp.id, 1) == -2.0, "expired normal timer must not claim the camp is up")
	jg.tick(0.01)
	monster = camp.alive[0]
	blue.teleport(monster.global_position)
	red.teleport(world.map.spawn_point(1))
	monster.die()
	_check(jg.known_deadline(camp.id, 0) > world.time and jg.known_deadline(camp.id, 1) == -2.0, "enemy camp visibility must work symmetrically")
	_check(is_equal_approx(float(camp.known_next[1]), deadline) and float(camp.next) > deadline, "hidden new kill must not replace the expired remembered deadline")
	_check(jg.state(1).next[camp.id] == -2.0, "hidden new kill must not leak its new deadline")
	world.hud.scores.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_has_timer_ping(camp.pos), "witnessed scoreboard timer must be pingable")
	world.local_team = 1
	world.hud.scores.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not _has_timer_ping(camp.pos), "expired timer must remain unpingable after an unseen new kill")
	world.local_team = 0
	var epic: Dictionary = jg.camps.filter(func(c): return c.kind == "dragon")[0]
	if epic.alive.is_empty():
		jg._spawn(epic)
	blue.teleport(world.map.spawn_point(0))
	epic.alive[0].die()
	_check(is_equal_approx(jg.known_deadline(epic.id, 0), epic.next) and is_equal_approx(jg.known_deadline(epic.id, 1), epic.next), "epic deaths must be public")
	var snapshots := [jg.state(0), jg.state(1)]
	var clients := [Jungle.new(world), Jungle.new(world)]
	world.is_server = false
	for team in 2:
		world.local_team = team
		clients[team].apply_state(snapshots[team])
		var actual: float = clients[team].known_deadline(camp.id, team)
		_check(is_equal_approx(actual, camp.next) if team == 0 else actual == -2.0, "client %d must receive only its team's camp knowledge" % team)
		_check(is_equal_approx(clients[team].known_deadline(epic.id, team), epic.next), "client %d must receive the public epic timer" % team)
	world.is_server = true
	world.local_team = 0
	print("[jungle knowledge] %s" % ("passed" if failures == 0 else "%d failures" % failures))
	get_tree().quit(1 if failures else 0)
