extends Node

var world: World
var caster: Champion
var target: Champion
var failed := false
var shots := ""
var caption: Label


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[rune_feedback] " + message)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func effects(id: int, kind := "") -> Array:
	return world.fx_layer.get_children().filter(func(node):
		return node is RuneFx and node.id == id and node.k == kind and not node.is_queued_for_deletion())


func select_rune(id: int) -> void:
	caster.rune_state = RuneState.new(caster, {"major": [id], "minor": [], "shards": []})
	caster.recompute_stats()
	target.remove_status_id("press_the_attack")
	target.hp = target.stats.max_hp


func _ready() -> void:
	shots = str(Game.cmdline.get("audit_shots", ""))
	Game.prefs.compact_textures = false
	Content.wait_for_sprites = true
	Game.cmdline.merge({"auto": "practice", "map": "arena", "char": "gizmo", "compact": "0"}, true)
	add_child(load("res://scenes/main.tscn").instantiate())
	await frames(36)
	world = Game.world
	caster = world.local_champion
	check(Game.content_errors.is_empty(), "the complete personal roster loads without content errors")
	caster.teleport(Vector2(1200, 900))
	caster.command("stop", [])
	caster.ranks.q = 1
	target = world.spawn("champion", {"peer": 9301, "team": 1, "character": "g",
		"name": "Rune target", "pos": Vector2(1600, 900)})
	target.rune_state = null
	target.base_stats.max_hp = 20000.0
	target.base_stats.hp_regen = 0.0
	target.recompute_stats()
	target.hp = target.stats.max_hp
	world.cam_locked = false
	world.edge_pan = false
	world.camera.global_position = Vector2(1450, 850)
	world.cam_zoom = 1.0
	await frames(60)

	select_rune(8005)
	target.take_damage(5.0, caster, "true", {"attack": true})
	var marks := effects(8005, "stack")
	check(marks.size() == 1 and int(marks[0].d.stacks) == 1, "first attack displays one target stack")
	await shot("pta-1", "PRESS THE ATTACK  |  Hit 1 of 3")
	await frames(16)
	target.take_damage(5.0, caster, "true", {"attack": true})
	marks = effects(8005, "stack")
	check(marks.size() == 1 and int(marks[0].d.stacks) == 2, "second attack replaces the marker with two stacks")
	await shot("pta-2", "PRESS THE ATTACK  |  Hit 2 of 3")
	if marks.size() == 1:
		var before := target.hp
		Kits.play_fx(world, "rune", marks[0].d.duplicate(true))
		check(effects(8005, "stack").size() == 1 and is_equal_approx(target.hp, before),
			"client FX playback replaces stack markers without applying gameplay damage")
	await frames(16)
	target.take_damage(5.0, caster, "true", {"attack": true})
	check(effects(8005, "stack").is_empty() and effects(8005, "exposed").size() == 1
		and not target.find_status("press_the_attack").is_empty(), "third hit bursts and exposes the target for six seconds")
	await frames(12)
	await shot("pta-3", "PRESS THE ATTACK  |  Third-hit burst + exposed target")
	await frames(48)
	check(effects(8005, "exposed").size() == 1, "exposed marker persists after the brief proc animation")
	await shot("pta-exposed", "PRESS THE ATTACK  |  Persistent six-second exposure")
	var exposure := effects(8005, "exposed")
	if exposure.size() == 1:
		target.hide()
		exposure[0]._process(0.0)
		check(not exposure[0].visible, "target markers do not reveal a hidden target")
		target.show()
		exposure[0]._process(0.0)
		check(exposure[0].visible, "target markers return when their target becomes visible")
		target.dead = true
		exposure[0]._process(0.0)
		target.dead = false
		check(effects(8005, "exposed").is_empty(), "target death removes its persistent marker")

	var other: Champion = world.spawn("champion", {"peer": 9302, "team": 1, "character": "ember",
		"name": "Nearby enemy", "pos": target.global_position + Vector2(110, 0)})
	other.rune_state = null
	other.base_stats.max_hp = 20000.0
	other.base_stats.hp_regen = 0.0
	other.recompute_stats()
	other.hp = other.stats.max_hp
	select_rune(8005)
	target.take_damage(5.0, caster, "true", {"attack": true})
	other.take_damage(5.0, caster, "true", {"attack": true})
	marks = effects(8005, "stack")
	check(int(caster.rune_state.state.pta) == 1 and marks.size() == 1 and int(marks[0].d.t) == other.net_id,
		"switching targets resets the count and removes the previous target's stack marker")
	world.time += 4.01
	check(int(caster.rune_state.keystone_view()[3]) == 0, "expired Press the Attack stacks disappear from the HUD")
	for marker in marks:
		marker._process(4.1)
	check(effects(8005, "stack").is_empty(), "expired target markers are removed")

	select_rune(6362)
	target.take_damage(1.0, caster, "true", {"attack": true})
	world.time += 4.9
	target.take_damage(1.0, caster, "true", {"ability": "q"})
	world.time += 4.9
	target.take_damage(1.0, caster, "true", {"ability": "w"})
	check(not caster.rune_state.timers.has(6362), "Thunderlord requires three hits inside one five-second window, not a refreshed chain")
	await frames(60)
	select_rune(6362)
	var nearby_hp := other.hp
	target.take_damage(1.0, caster, "true", {"attack": true})
	await frames(16)
	target.take_damage(1.0, caster, "true", {"ability": "q"})
	check(not caster.rune_state.timers.has(6362) and is_equal_approx(other.hp, nearby_hp),
		"Thunderlord does not strike before the third hit")
	await frames(16)
	target.take_damage(1.0, caster, "true", {"ability": "w"})
	check(caster.rune_state.timers.has(6362) and other.hp < nearby_hp and effects(6362).size() == 1,
		"Thunderlord third hit damages nearby enemies and plays its lightning effect")
	await frames(7)
	await shot("thunderlord", "THUNDERLORD'S DECREE  |  Third-hit lightning + area damage")
	nearby_hp = other.hp
	target.take_damage(1.0, caster, "true", {"ability": "e"})
	check(is_equal_approx(other.hp, nearby_hp), "Thunderlord cannot proc again during its shared cooldown")

	var page := Runes.preset("assassin")
	page.major[0] = 6362
	check(Runes.valid(page), "Thunderlord's Decree is available in a valid rune page")
	var editor := RunePageEditor.new()
	add_child(editor)
	editor.open("Legacy rune selection", page, func(_chosen): pass)
	var keystone := editor.fields.get_child(1).get_child(1) as OptionButton
	check(keystone.get_selected_id() == 6362, "the rune editor actually selects Thunderlord's Decree")
	await shot("thunderlord-selection", "LEGACY RUNES  |  Thunderlord's Decree is selectable")
	editor.queue_free()

	select_rune(8229)
	target.take_damage(1.0, caster, "true", {"ability": "q"})
	await frames(26)
	await shot("comet", "ARCANE COMET  |  Flight from caster to the target's hit position")
	select_rune(8214)
	target.take_damage(1.0, caster, "true", {"attack": true})
	await frames(15)
	await shot("aery", "SUMMON AERY  |  Outbound flight, followed by return")
	check(Game.content_errors.is_empty(), "rune casts introduce no content errors")
	if shots != "":
		write_inventory()
	print("[rune_feedback] ", "FAIL" if failed else "PASS")
	world.shutdown()
	await frames(2)
	get_tree().quit(1 if failed else 0)


func shot(name: String, title: String) -> void:
	if shots == "":
		return
	if caption == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		caption = Label.new()
		caption.position = Vector2(28, 24)
		caption.add_theme_font_size_override("font_size", 25)
		caption.add_theme_color_override("font_color", Color("#f3d991"))
		caption.add_theme_color_override("font_outline_color", Color("#111c26"))
		caption.add_theme_constant_override("outline_size", 9)
		layer.add_child(caption)
	caption.text = title
	var error := DirAccess.make_dir_recursive_absolute(shots)
	check(error == OK, "screenshot output directory is writable")
	await RenderingServer.frame_post_draw
	error = get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))
	check(error == OK, "screenshot saved: " + name)


func write_inventory() -> void:
	var inventory := {"characters": [], "items": [], "runes": [], "maps": []}
	for id in Game.sorted_character_ids():
		var definition: Dictionary = Game.characters[id]
		var abilities := []
		for slot in Content.SLOTS:
			var ability = definition.abilities.get(slot)
			abilities.append("%s: %s" % [slot.to_upper(), ability.name if ability is Dictionary else "(none)"])
		var size := 0
		for file in definition.pack.files.values():
			size += file.size()
		inventory.characters.append({"id": id, "name": definition.name, "abilities": "; ".join(abilities),
			"preset": ", ".join(BotKit.preset_build(definition)), "sprite": definition.get("sprite") is Dictionary,
			"pack_mb": snappedf(size / 1048576.0, 0.01)})
	for id in Game.item_ids:
		var item: Dictionary = Game.items[id]
		inventory.items.append({"id": id, "name": item.name, "rarity": item.rarity, "cost": item.cost,
			"icon": item.icon != null, "holder_looks": item.looks.size(), "passives": item.passives.size(),
			"active": item.active is Dictionary, "description": item.description})
	for tree in Runes.TREES:
		for row in 4:
			for entry in Runes.row(tree, row):
				var id := int(entry[0])
				inventory.runes.append({"id": id, "name": entry[1], "tree": tree, "row": row,
					"legacy": not Runes.TREES[tree][row].has(entry), "patch": Runes.PATCHES.get(id, ""),
					"named_fx": RuneFx.DURS.has(id), "description": entry[2]})
	for id in Game.maps:
		inventory.maps.append({"id": id, "name": Game.maps[id].get("name", id)})
	var file := FileAccess.open(shots.get_base_dir().path_join("inventory.json"), FileAccess.WRITE)
	check(file != null, "inventory output is writable")
	if file != null:
		file.store_string(JSON.stringify(inventory, "\t"))
