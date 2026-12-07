extends Node
## Size line-up: every champion, the four lane minions and a turret side by side, to check that their
## proportions stay League-like (champions ~1x, melee/caster minions ~0.55x, siege ~0.7x, super ~1x,
## outer turret ~2.5-3x a champion's height). Prints each one's drawn height in world units and its ratio to
## the median champion. With a window it also takes screenshots, e.g.:
##   godot --path . -- --auto=practice --map=rift --sizetest --cam=6350,8330 --zoom=0.55 --shots=3 --shot=/tmp/lineup --quit_at=4
##   [--only=hackan,g,wynn]   only these champions (default: all)
##   [--dead_tower]           destroy the turret first (its rubble footprint stays)

const TOWER_POS := Vector2(5950, 8550)   # Summoner's Rift: blue mid outer turret

var world: World


func _ready() -> void:
	await get_tree().create_timer(0.4).timeout
	world = Game.world
	if world == null:
		print("[sizetest] no world")
		get_tree().quit(1)
		return
	for e in world.entities.values():
		if e is Dummy:
			world.despawn(e)
	var tower: Tower = null
	for u in world.units:
		if u is Tower and not u.is_nexus and not u.is_inhibitor and (tower == null or u.global_position.distance_to(TOWER_POS) < tower.global_position.distance_to(TOWER_POS)):
			tower = u
	var ids: Array = Game.characters.keys()
	if Game.cmdline.has("only"):
		ids = Array(str(Game.cmdline.only).split(",", false)).filter(func(i): return Game.characters.has(i))
	ids.sort()
	var origin := (tower.global_position if tower != null else TOWER_POS) + Vector2(260, -40)
	var champs: Array = []
	var me: Champion = world.local_champion
	for i in ids.size():
		var pos := origin + Vector2((i % 9) * 150.0, (i / 9) * 230.0)
		var c: Champion
		if me != null and me.char_id == ids[i]:
			c = me
			c.teleport(pos)
		else:
			c = world.spawn("champion", {"peer": 7000 + i, "team": 0, "character": ids[i], "name": ids[i], "pos": pos, "gold": 0.0})
		champs.append(c)
	if me != null and not champs.has(me):
		me.teleport(origin + Vector2(-400, 600))
	var minions: Array = []
	var k := 0
	for type in ["melee", "ranged", "siege", "super"]:
		var m = world.spawn("minion", {"team": 0, "lane": 1, "type": type, "pos": origin + Vector2(-60 + k * 130.0, 470), "scale": 1.0})
		minions.append(m)
		k += 1
	await get_tree().create_timer(0.2).timeout
	for m in minions:
		m.set_physics_process(false)
		m.facing = 1.0
	for c in champs:
		c.set_physics_process(false)
	if Game.cmdline.has("dead_tower") and tower != null:
		tower.take_damage(1e9, null, "true", {"raw": true})
	# Heights in world units: a champion's drawn height is its sheet's "top" (pixels above the feet) times its
	# scale and size; minions and turrets report theirs.
	var heights := {}
	for c in champs:
		if c.sprite_info != null:
			heights[c.char_id] = float(c.sprite_info.top) * float(c.sprite_info.scale) * c.stats.size
	var vals: Array = heights.values()
	vals.sort()
	var median: float = vals[vals.size() / 2] if not vals.is_empty() else 1.0
	print("[sizetest] median champion height %.0f" % median)
	for id in heights:
		print("[sizetest] champion %-14s height %4.0f  x%.2f%s" % [id, heights[id], heights[id] / median,
			"   <- check" if absf(heights[id] / median - 1.0) > 0.35 else ""])
	for m in minions:
		print("[sizetest] minion   %-14s height %4.0f  x%.2f  radius %.0f" % [m.minion_type, m.art_height(), m.art_height() / median, m.radius])
	if tower != null:
		print("[sizetest] turret   %-14s height %4.0f  x%.2f  radius %.0f  footprint %.0f  reach vs champion %.0f" % ["outer", tower.art_height(), tower.art_height() / median,
			tower.radius, tower.footprint_radius(), tower.attack_reach(champs[0]) if not champs.is_empty() else 0.0])
	print("[sizetest] done")
