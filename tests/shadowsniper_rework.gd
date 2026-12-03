extends Node

var failed := false
var world: World
var ch: Champion
var target: Dummy
var enemy: Champion
var center := Vector2(1440, 900)


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("[shadowsniper_rework] " + message)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func ready_cast() -> void:
	ch.attack_target = null
	ch.cancel_attack_windup(true)
	ch.recovery_lock = 0.0
	ch.mana = ch.stats.max_mana
	for slot in ch.cooldowns:
		ch.cooldowns[slot] = 0.0


func reset_target(offset := Vector2(100, 0)) -> void:
	target.statuses.clear()
	target.teleport(ch.global_position + offset)
	target.home = target.global_position
	target.total_taken = 0.0
	target.hp = target.stats.max_hp
	ch.stats.crit_chance = 0.0


func _ready() -> void:
	Game.cmdline = {"auto": "practice", "map": "arena", "char": "shadowsniper"}
	add_child(load("res://scenes/main.tscn").instantiate())
	await frames(36)
	world = Game.world
	ch = world.local_champion
	ch.rune_state = null
	ch.max_ranks()
	ch.recompute_stats()
	ch.teleport(center)
	target = world.spawn("dummy", {"pos": center + Vector2(100, 0), "hp": 1000000.0})
	enemy = world.spawn("champion", {"peer": 9101, "team": 1, "character": "sir_bonk", "name": "Hunt target", "pos": center + Vector2(400, 0)})
	enemy.set_physics_process(false)
	enemy.base_stats.max_hp = 1000000.0
	enemy.recompute_stats()
	enemy.hp = enemy.stats.max_hp
	await test_q_and_r()
	await test_w()
	await test_e()
	await test_passive()
	check(Game.content_errors.is_empty(), "all content and expressions load")
	print("[shadowsniper_rework] ", "FAIL" if failed else "PASS")
	get_tree().quit(int(failed))


func test_q_and_r() -> void:
	ch.counters.ssk_takedowns = 2.0
	ready_cast()
	reset_target(Vector2(200, 0))
	check(ch.cast("q", target.global_position, target.net_id), "Q casts at two takedowns")
	await frames(12)
	check(not ch.find_status("ssk_q_attack").is_empty(), "Q stores the upgraded attack after the dash")
	var q := ch.find_status("ssk_q_attack")
	var time_before := float(q.time)
	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	check(ch.statuses.filter(func(s): return s.get("id") == "ssk_q_attack").size() == 1 \
		and float(ch.find_status("ssk_q_attack").time) > time_before, "another Q refreshes one charge, not a stack")
	ch.recompute_stats()
	check(is_equal_approx(ch.stats.attack_range, 137.5), "Q adds exactly 25 attack range")

	reset_target(Vector2(200, 0))
	ch.attack_def.on_hit = [{"type": "damage", "amount": 30, "damage_type": "true", "onhit": true}]
	ch.stats.crit_chance = 1.0
	var ad := float(ch.stats.attack_damage)
	var crit := float(ch.stats.crit_damage)
	ch.perform_attack(target, 0.25)
	check(ch.forced != null and target.total_taken == 0.0, "Q's empowered attack leaps before landing")
	await frames(10)
	check(is_equal_approx(target.total_taken, ad * crit * 2.0 + 60.0), "Q doubles the crit attack and on-hit damage")
	check(ch.find_status("ssk_q_attack").is_empty(), "Q charge is consumed by its hit")
	await frames(2)
	ch.attack_def.on_hit = []

	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	ready_cast()
	check(ch.cast("r", ch.global_position, 0), "R begins its fade")
	check(ch.find_status("ssk_r_stealth").is_empty(), "R is not instantly invisible")
	await frames(30)
	check(not ch.find_status("ssk_r_stealth").is_empty(), "R grants stealth after its delay")
	ch.recompute_stats()
	check(is_equal_approx(ch.stats.attack_range, 400.0), "R range overrides rather than stacks with Q")
	reset_target()
	ch.stats.attack_speed = 5.0
	ch.attack_cd = 0.0
	ch.attack_target = target
	await frames(2)
	check(ch.attack_starting and ch.windup_duration >= 0.25 and target.total_taken == 0.0, "R stab keeps startup even at high attack speed")
	check(ch.anim_span >= 0.25, "R stab's recovery animation remains paced at high attack speed")
	ch.cancel_attack_windup(true)
	ch.attack_target = null
	ad = ch.stats.attack_damage
	var q_left := float(ch.find_status("ssk_q_attack").time)
	ch.perform_attack(target, 0.25)
	check(is_equal_approx(target.total_taken, ad * 2.0), "R attack is 200% AD, not multiplied again by Q")
	check(ch.find_status("ssk_r_attack").is_empty() and not ch.find_status("ssk_q_attack").is_empty(), "R consumes only its own attack")
	check(ch.recovery_lock >= 0.24, "R stab has post-hit recovery")
	await frames(3)
	check(float(ch.find_status("ssk_q_attack").time) < q_left, "Q's timer keeps ticking while R is held/used")
	ch.recompute_stats()
	reset_target()
	ad = ch.stats.attack_damage
	ch.perform_attack(target, 0.25)
	check(is_equal_approx(target.total_taken, ad * 2.0) and ch.find_status("ssk_q_attack").is_empty(), "stored Q is next after R")

	Effects.run([{"type": "ssk_charge"}], {"caster": ch})
	await frames(306)
	check(ch.find_status("ssk_q_attack").is_empty(), "Q expires after five seconds")
	ch.teleport(center)
	enemy.teleport(center + Vector2(2000, 0))
	ready_cast()
	var before := ch.global_position
	check(ch.cast("r", center + Vector2(1000, 0), 0), "R recast begins")
	await frames(6)
	check(ch.global_position == before, "R recast waits for its startup")
	await frames(21)
	check(is_equal_approx(ch.global_position.distance_to(before), 360.0), "R recast dashes 360 units")
	check(ch.recovery_lock > 0.0, "R recast has recovery even on a miss")
	await frames(20)
	for slot in ch.recasts.keys():
		ch._close_recast(slot)


func test_w() -> void:
	ch.teleport(center)
	enemy.teleport(center + Vector2(400, 0))
	ch.counters.ssk_takedowns = 0.0
	ready_cast()
	reset_target(Vector2(400, 0))
	target.add_status({"type": "shield", "time": 5.0, "amount": 500.0, "dtype": "all"}, ch, "test")
	var ad: float = ch.stats.attack_damage - ch.base_stats.attack_damage
	ch.base_stats.ability_power = 100.0
	ch.recompute_stats()
	check(ch.cast("w", target.global_position, 0), "base W casts")
	await frames(25)
	check(target.has_status("grievous") and target.has_status("slow") and not target.has_status("silence"), "base W applies debuffs without the upgrade")
	check(not target.has_status("shield"), "base W breaks shields")
	check(is_equal_approx(target.total_taken, 210.0 + 0.7 * ad + 60.0), "W initial hit has 60% AP scaling")
	await frames(35)
	reset_target()
	check(ch.cast("w", target.global_position, 0), "base W recasts")
	await frames(45)
	check(target.has_status("stun"), "base W recast still stuns")
	check(is_equal_approx(target.total_taken, 240.0 + 0.8 * ad + 100.0), "W recast has 100% AP scaling")
	await frames(30)
	ch.teleport(center)
	ch.counters.ssk_takedowns = 4.0
	ready_cast()
	reset_target(Vector2(900, 0))
	check(ch.cast("w", target.global_position, 0), "upgraded W reaches 900 units without approaching")
	await frames(23)
	check(target.has_status("silence"), "upgraded sweep silences")
	var slow := target.find_status("ssk_w_decay", ch)
	check(not slow.is_empty() and float(slow.amount) > 0.8, "upgraded W starts near a 90% slow")
	await frames(30)
	slow = target.find_status("ssk_w_decay", ch)
	check(not slow.is_empty() and float(slow.amount) > 0.45 and float(slow.amount) < 0.65, "slow decays toward 25%, not zero")
	await frames(37)
	check(target.find_status("ssk_w_decay", ch).is_empty() and not target.find_status("ssk_w_slow", ch).is_empty(), "25% slow remains after the first second")
	await frames(125)


func test_e() -> void:
	ch.teleport(center)
	ch.counters.ssk_takedowns = 0.0
	enemy.teleport(center + Vector2(900, 0))
	enemy.hp = enemy.stats.max_hp * 0.5
	await frames(8)
	check(ShadowFx.feedback(world, ch.net_id).get("eligible", []).has(enemy.display_name), "E identifies eligible enemies before casting")
	var start_hunt := func() -> void:
		ready_cast()
		ch.enter_combat()
		check(ch.cast("e", ch.global_position, 0), "E casts in combat")
	start_hunt.call()
	check(ShadowFx.feedback(world, ch.net_id).get("warn", []).has(enemy.net_id), "eligible enemy is warned immediately")
	await frames(2)
	check(ch.has_status("stealth") and not ch.can_attack() and ch.can_move(), "E is invisible/disarmed but movable")
	check(ch.find_status("ssk_e_channel").mult.move_speed == 0.7, "E moves at 70% speed")
	ch.command("cast", ["e", center, 0])
	check(ch.find_status("ssk_e_stealth").is_empty() and ch.cooldowns.e > 0.0, "recasting E cancels and retains cooldown")
	await frames(125)
	check(enemy.find_status("ssk_hunt", ch).is_empty(), "cancelled E never completes later")
	start_hunt.call()
	await frames(10)
	ch.command("attack", [enemy.net_id])
	check(ch.find_status("ssk_e_channel").is_empty(), "attacking cancels E")
	ch.attack_target = null
	start_hunt.call()
	ch.add_status({"type": "silence", "time": 0.2}, enemy)
	await frames(2)
	check(ch.find_status("ssk_e_channel").is_empty(), "silence cancels E and stealth")
	await frames(15)
	start_hunt.call()
	ch.move_goal = center + Vector2(100, 0)
	await frames(60)
	check(not ch.find_status("ssk_e_channel").is_empty() and enemy.find_status("ssk_hunt", ch).is_empty(), "E has not completed after one second")
	check(ch.global_position.distance_to(center) >= 90.0, "E allows actual movement while channeling")
	await frames(65)
	check(not enemy.find_status("ssk_hunt", ch).is_empty() and ch.find_status("ssk_e_stealth").is_empty(), "E marks warned targets only after two seconds")
	ch.move_goal = null
	enemy.remove_status_id("ssk_hunt", ch)
	enemy.hp = enemy.stats.max_hp
	start_hunt.call()
	enemy.hp = enemy.stats.max_hp * 0.5
	await frames(125)
	check(enemy.find_status("ssk_hunt", ch).is_empty(), "enemies becoming eligible mid-channel cannot be marked without the initial warning")
	ch.counters.ssk_takedowns = 6.0
	enemy.remove_status_id("ssk_hunt", ch)
	await frames(8)
	check(not enemy.find_status("ssk_hunt", ch).is_empty(), "automatic hunts unlock at six takedowns")
	ch.counters.ssk_takedowns = 8.0
	ch.cooldowns.r = 10.0
	ShadowKit.on_kill(ch, enemy)
	check(ch.cooldowns.r == 0.0, "R kill reset unlocks at eight takedowns")


func test_passive() -> void:
	ready_cast()
	ch.counters.ssk_takedowns = 0.0
	var dot: Dictionary = ch.def.passive.triggers[1].effects[0]
	var monster: Monster = world.spawn("monster", {"kind": "gromp", "pos": center + Vector2(1000, 0)})
	monster.set_physics_process(false)
	ch.level = 1
	ch.recompute_stats()
	ch.stats.ability_power = 100.0
	var context := {"caster": ch, "team": ch.team, "target": monster, "rank": 1}
	var full: float = 10.0 + 0.25 * ch.stats.attack_damage + 60.0
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full * 0.5), "level-one bleed includes 60% AP and halves monster damage")
	monster.hp = monster.stats.max_hp * 0.1
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full * 1.5), "bleed reaches 3x at 10% health")
	ch.level = 18
	ch.recompute_stats()
	monster.hp = monster.stats.max_hp
	full = 30.0 + 0.25 * ch.stats.attack_damage + 0.6 * ch.stats.ability_power
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full), "monster damage penalty is gone at level 18")
	ch.counters.ssk_takedowns = 10.0
	check(is_equal_approx(Effects.dmg_num(dot.amount, context) * 2.0, full * 2.0) \
		and Effects.damage_type(dot.damage_type, context) == "true", "ten takedowns doubles bleed as true damage")
	ch.counters.ssk_takedowns = 0.0
	ch.level = 21
	monster.hp = 200.0
	monster.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	monster.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(monster.dead, "flat execute threshold reaches 250 at level 21")
	var epic: Monster = world.spawn("monster", {"kind": "baron", "pos": center + Vector2(1500, 0)})
	epic.set_physics_process(false)
	epic.hp = 20.0
	epic.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	epic.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(not epic.dead, "epic monsters cannot be executed")
	var large: Monster = world.spawn("monster", {"kind": "gromp", "bonus_hp": 10000, "pos": center + Vector2(1800, 0)})
	large.set_physics_process(false)
	large.hp = 300.0
	large.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	large.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(large.dead, "5% max HP wins when higher than the flat execute threshold")
	enemy.hp = 10.0
	enemy.add_status({"type": "dot", "id": "ssk_bleed", "time": 2, "amount": 1, "interval": 0.25, "tick": 0.25, "dtype": "physical"}, ch, "test_bleed")
	enemy.take_damage(1, ch, "true", {"dot": true, "ability": "passive"})
	check(not enemy.dead, "champions cannot be executed")
