class_name IzzetineKit
extends RefCounted
## Character kit (see Kits) for Izzerator Izzetine the Unstable (characters/izzetine, rules block "izzetine").
## Spec: the "izzetine" rules block and the abilities' kit effects in her character.json.
##
## Colors: W opens a 2 s choice (the Q/W/E slots switch to their "pick" variants); Q = red, E = blue, W = End
## Turn. A color lasts `color_time` or until the next Q or E (that cast is its red/blue variant).
## Puddles (IzzPuddle, entity "izz_puddle") are left by every E; any Q that touches one makes it pop.
## Q missiles are IzzShot projectiles (entity "izz_shot"); Lightning Bolt is an instant line.
## R (Storm): stacks while ready; the active repeats the next Q or E once per stack at 20 % damage.
##
## State clients need lives in Champion.counters and is sent with the "izz_state" fx event:
##   izz_color  0 colorless, 1 red, 2 blue     izz_pick  1 while the W choice is open
##   izz_storm  storm stacks                     izz_rep   copies waiting for the next Q/E (R window)
##   izz_chan   1 while End Turn channels        izz_rch   1 during the R channel
## Host-only bookkeeping is a Dictionary per champion (see _st()). Everything it adds to the engine is generic.

const NONE := 0
const RED := 1
const BLUE := 2

static var _st := {}
static var _sent := {}
static var _world_id := 0


static func register() -> void:
	Kits.add_effect("izz_w", func(e: Dictionary, ctx: Dictionary) -> void: w_effect(e, ctx))
	Kits.add_effect("izz_shock", func(e: Dictionary, ctx: Dictionary) -> void: cast_q(e, ctx, "shock"))
	Kits.add_effect("izz_scour", func(e: Dictionary, ctx: Dictionary) -> void: cast_q(e, ctx, "scour"))
	Kits.add_effect("izz_bolt", func(e: Dictionary, ctx: Dictionary) -> void: cast_q(e, ctx, "bolt"))
	Kits.add_effect("izz_stifle", func(e: Dictionary, ctx: Dictionary) -> void: cast_e(e, ctx, "stifle"))
	Kits.add_effect("izz_counter", func(e: Dictionary, ctx: Dictionary) -> void: cast_e(e, ctx, "counter"))
	Kits.add_effect("izz_reiterate", func(e: Dictionary, ctx: Dictionary) -> void: cast_e(e, ctx, "reiterate"))
	Kits.add_effect("izz_storm", func(e: Dictionary, ctx: Dictionary) -> void: storm_effect(e, ctx))
	Kits.add_entity("izz_puddle", IzzPuddle)
	Kits.add_entity("izz_shot", IzzShot)
	Kits.add_fx("izz_state", func(w: World, d: Dictionary) -> void: apply_state_fx(w, d))
	Kits.add_fx("izz", func(w: World, d: Dictionary) -> void: IzzetineFx.play(w, d))
	IzzetineFx.register_looks()
	Kits.add_command("izz_pick", func(ch: Champion, args: Array) -> void:
		if not args.is_empty():
			choose(ch, str(args[0])))


static func install(ch: Champion) -> void:
	if cfg(ch).is_empty():
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: tick(c, delta)
	ch.hooks["ability_variant"] = func(c: Champion, slot: String) -> String: return ability_variant(c, slot)
	ch.hooks["cast_slot"] = func(c: Champion, slot: String, _aim: Vector2, _tid: int) -> int: return cast_slot(c, slot)
	ch.hooks["cast_done"] = func(c: Champion, slot: String) -> void: cast_done(c, slot)
	ch.hooks["move"] = func(c: Champion, _delta: float) -> bool: return move_hook(c)
	ch.hooks["draw"] = func(c: Champion, n: Node2D) -> void: IzzetineFx.draw_state(c, n)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ config / state ---

static func cfg(u) -> Dictionary:
	if is_instance_valid(u) and u is Champion:
		var r = u.def.get("rules")
		if r is Dictionary and r.get("izzetine") is Dictionary:
			return r.izzetine
	return {}


static func sec(ch: Champion, key: String) -> Dictionary:
	var d = cfg(ch).get(key)
	return d if d is Dictionary else {}


static func _check_world() -> void:
	var w = Game.world
	var id: int = w.get_instance_id() if w != null else 0
	if id != _world_id:
		_world_id = id
		_st = {}
		_sent = {}


static func _state(ch: Champion) -> Dictionary:
	_check_world()
	if not _st.has(ch.net_id):
		_st[ch.net_id] = {"color_until": 0.0, "pick_until": 0.0, "storm_last": -99.0, "rep_until": 0.0,
			"rep_mult": 0.2, "chan_until": 0.0, "chan_pos": Vector2.ZERO, "rch_until": 0.0, "refunded": {},
			"drain": [], "mana_over": [], "storm_n": 0, "bot_pick": 0.0}
	return _st[ch.net_id]


static func cnt(ch: Champion, id: String) -> int:
	return int(float(ch.counters.get(id, 0.0)))


static func color_of(ch: Champion) -> int:
	return cnt(ch, "izz_color")


static func col(ch: Champion, which: String) -> Color:
	var cols = cfg(ch).get("colors", {})
	var fallback := {"red": Color("#ff5a14"), "blue": Color("#2fb8ff"), "none": Color("#d8dde6")}
	return Content.parse_color(cols.get(which) if cols is Dictionary else null, fallback.get(which, Color.WHITE))


static func kind_color(ch: Champion, k: int) -> Color:
	return col(ch, ["none", "red", "blue"][clampi(k, 0, 2)])


static func _setc(ch: Champion, id: String, v: int) -> void:
	ch.counters[id] = float(v)


static func _now() -> float:
	return Game.world.time if Game.world != null else 0.0


# ------------------------------------------------------------------ hooks ---

static func ability_variant(ch: Champion, slot: String) -> String:
	if cnt(ch, "izz_pick") > 0 and slot in ["q", "w", "e"]:
		return "pick"
	if slot in ["q", "e"]:
		match color_of(ch):
			RED:
				return "red"
			BLUE:
				return "blue"
	return ""


## The W choice: while it is open, Q/W/E pick instead of casting.
static func cast_slot(ch: Champion, slot: String) -> int:
	if cnt(ch, "izz_pick") > 0 and slot in ["q", "w", "e"]:
		choose(ch, slot)
		return 1
	return -1


static func cast_done(ch: Champion, slot: String) -> void:
	var s := _state(ch)
	var now := _now()
	if slot in ["q", "e"]:
		if color_of(ch) != NONE:
			set_color(ch, NONE)
		_cancel_channel(ch)
	if slot in ["q", "w", "e"] and storm_ready(ch):
		var mx := int(Effects.num(sec(ch, "storm").get("max"), {"caster": ch}, 10.0))
		s.storm_n = mini(int(s.storm_n) + 1, mx)
		s.storm_last = now
		_storm_buff(ch)
	if slot == "w":
		_cancel_channel(ch)


static func move_hook(ch: Champion) -> bool:
	if cnt(ch, "izz_chan") <= 0:
		return false
	# End Turn: she stands still; a move or attack order cancels the channel (and gives nothing).
	if not ch.puppet and (not ch.path.is_empty() or ch.attack_target != null):
		_cancel_channel(ch)
		return false
	ch.velocity = Vector2.ZERO
	return true


# ------------------------------------------------------------------ tick ---

static func tick(ch: Champion, delta: float) -> void:
	if ch.puppet:
		return
	var s := _state(ch)
	var now := _now()
	if ch.dead:
		if color_of(ch) != NONE:
			set_color(ch, NONE)
		_setc(ch, "izz_pick", 0)
		_setc(ch, "izz_chan", 0)
		_setc(ch, "izz_rep", 0)
		_setc(ch, "izz_rch", 0)
		s.storm_n = 0
		s.drain = []
		s.mana_over = []
		_sync(ch)
		return
	# free first rank of W (like Yuumi): rank 1 from level 1 without a skill point
	if int(ch.ranks.get("w", 0)) <= 0:
		ch.ranks["w"] = 1
	if color_of(ch) != NONE and now >= float(s.color_until):
		set_color(ch, NONE)
	if cnt(ch, "izz_pick") > 0:
		if now >= float(s.pick_until):
			_setc(ch, "izz_pick", 0)   # nothing picked: a wasted W
		elif ch.is_bot and now >= float(s.bot_pick):
			_bot_choose(ch)
	# Tap-Out health drain and Draw-Go mana, spread over their time
	var keep := []
	for d in s.drain:
		var dt := minf(delta, float(d.until) - now + delta)
		if dt > 0.0:
			ch.hp = maxf(ch.hp - float(d.rate) * dt, 1.0)
		if now < float(d.until):
			keep.append(d)
	s.drain = keep
	keep = []
	for d in s.mana_over:
		var dt := minf(delta, float(d.until) - now + delta)
		if dt > 0.0:
			ch.restore_mana(float(d.rate) * dt)
		if now < float(d.until):
			keep.append(d)
	s.mana_over = keep
	# End Turn channel
	if cnt(ch, "izz_chan") > 0:
		if _hard_cc(ch):
			_cancel_channel(ch)
		elif now >= float(s.chan_until):
			_setc(ch, "izz_chan", 0)
			var et := sec(ch, "w").get("endturn", {}) as Dictionary
			ch.restore_mana(ch.stats.max_mana * float(et.get("mana", 0.12)))
			ch.heal(ch.stats.max_hp * float(et.get("hp", 0.08)), ch)
			ch.world.fx("izz", {"k": "endturn_done", "v": ch.net_id, "p": ch.global_position})
	# Storm stacks: only while R is ready; lost 10 s after the last cast
	var st := sec(ch, "storm")
	if int(s.storm_n) > 0 and (not storm_ready(ch) or now - float(s.storm_last) >= float(st.get("expire", 10.0))):
		if cnt(ch, "izz_rch") == 0:
			s.storm_n = 0
			_storm_buff(ch)
	_setc(ch, "izz_storm", int(s.storm_n))
	# R channel end -> spend the stacks
	if cnt(ch, "izz_rch") > 0 and now >= float(s.rch_until):
		_storm_release(ch)
	# R window end -> the stun
	if float(s.rep_until) > 0.0 and now >= float(s.rep_until):
		s.rep_until = 0.0
		_setc(ch, "izz_rep", 0)
		var stun := float(st.get("stun", 3.0))
		Effects.run([{"type": "stun", "duration": stun, "suppress": true, "id": "izz_storm_stun"}],
			{"caster": ch, "team": ch.team, "target": ch, "pos": ch.global_position, "origin": ch.global_position, "rank": 1})
		ch.world.fx("izz", {"k": "storm_end", "v": ch.net_id, "p": ch.global_position, "t": stun})
	_sync(ch)


static func _hard_cc(u: Unit) -> bool:
	for t in ["stun", "suppress", "knockup", "taunt", "sleep", "silence", "root", "airborne"]:
		if u.has_status(t):
			return true
	return u.forced != null and not bool(u.forced.get("dash", false)) if u.forced is Dictionary else false


static func _sync(ch: Champion) -> void:
	var d := {"v": ch.net_id}
	for k in ["izz_color", "izz_pick", "izz_storm", "izz_rep", "izz_chan", "izz_rch"]:
		d[k] = cnt(ch, k)
	var key := str(d)
	if _sent.get(ch.net_id, "") == key:
		return
	_sent[ch.net_id] = key
	_apply_buttons(ch)
	ch.world.fx("izz_state", d)


static func apply_state_fx(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var u = w.entities.get(int(d.get("v", 0)))
	if not (u is Champion):
		return
	var ch: Champion = u
	if ch.puppet:
		for k in d:
			if str(k).begins_with("izz_"):
				ch.counters[k] = float(d[k])
		_apply_buttons(ch)


## The W choice as HUD buttons too (clickable), on every peer.
static func _apply_buttons(ch: Champion) -> void:
	if cnt(ch, "izz_pick") > 0:
		ch.choice_buttons = [
			{"text": "Q  Tap-Out (red)", "color": col(ch, "red"), "cmd": "izz_pick", "args": ["q"]},
			{"text": "W  End Turn", "color": Color(0.92, 0.92, 0.95), "cmd": "izz_pick", "args": ["w"]},
			{"text": "E  Draw-Go (blue)", "color": col(ch, "blue"), "cmd": "izz_pick", "args": ["e"]}]
	else:
		ch.choice_buttons = []


# ------------------------------------------------------------------ colors ---

static func set_color(ch: Champion, k: int) -> void:
	var s := _state(ch)
	var c := {"caster": ch, "team": ch.team, "target": ch, "pos": ch.global_position, "origin": ch.global_position, "rank": 1}
	Effects.run([{"type": "remove", "id": "izz_red"}, {"type": "remove", "id": "izz_blue"}], c)
	_setc(ch, "izz_color", k)
	if k == NONE:
		s.color_until = 0.0
		return
	var t := float(cfg(ch).get("color_time", 6.0))
	s.color_until = _now() + t
	if k == RED:
		var ar := sec(ch, "attack_red")
		Effects.run([{"type": "buff", "target": "self", "id": "izz_red", "duration": t, "quiet_fx": true,
			"attack": {"hit_vfx": "fire", "projectile_color": "#ff5a14", "on_hit": [
				{"type": "damage", "damage_type": "magic", "amount": ar.get("bonus", "20 + 5 * level"), "vfx": "none"},
				{"type": "dot", "id": "izz_aburn", "damage_type": "magic", "duration": float(ar.get("burn_time", 2.0)),
				 "interval": 0.5, "amount": "(%s) / %s" % [str(ar.get("burn", "0.10 * ap")), str(ar.get("burn_time", 2.0))]}]}}], c)
	else:
		var ab := sec(ch, "attack_blue")
		Effects.run([{"type": "buff", "target": "self", "id": "izz_blue", "duration": t, "quiet_fx": true,
			"add": {"attack_range": float(ab.get("range", 50))},
			"attack": {"hit_vfx": "spark", "projectile_color": "#2fb8ff", "on_hit": [
				{"type": "slow", "id": "izz_aslow", "amount": float(ab.get("slow", 0.1)), "duration": float(ab.get("slow_time", 0.45))}]}}], c)


# ------------------------------------------------------------------ W ---

static func w_effect(_e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var w := sec(ch, "w")
	var s := _state(ch)
	_cancel_channel(ch)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var lock := float(w.get("lock", 0.5))
	Effects.run([{"type": "dash", "to": "direction", "distance": float(w.get("dash", 250)),
		"speed": float(w.get("dash_speed", 1400)), "buffer_casts": false,
		"on_end": [{"type": "busy", "target": "self", "duration": lock, "keep_orders": true}]}],
		Effects.sub(ctx, {"dir": dir, "pos": ch.global_position + dir * float(w.get("dash", 250))}))
	_setc(ch, "izz_pick", 1)
	s.pick_until = _now() + float(w.get("window", 2.0))
	s.bot_pick = _now() + 0.35
	s.refunded = {}
	ch.world.fx("izz", {"k": "w_dash", "v": ch.net_id, "p": ch.global_position, "d": dir.angle()})
	_sync(ch)


static func choose(ch: Champion, slot: String) -> void:
	if ch.dead or cnt(ch, "izz_pick") <= 0 or ch.puppet:
		return
	var s := _state(ch)
	var w := sec(ch, "w")
	var now := _now()
	_setc(ch, "izz_pick", 0)
	var c := {"caster": ch, "team": ch.team, "target": ch, "pos": ch.global_position, "origin": ch.global_position, "rank": 1}
	match slot:
		"q":
			var tp := w.get("tapout", {}) as Dictionary
			set_color(ch, RED)
			ch.mana = maxf(ch.mana - float(tp.get("mana", 40)), 0.0)
			var ht := float(tp.get("hp_time", 1.5))
			s.drain.append({"rate": ch.stats.max_hp * float(tp.get("hp", 0.05)) / ht, "until": now + ht})
			Effects.run([{"type": "buff", "target": "self", "id": "izz_tapout", "duration": float(tp.get("ms_time", 1.5)),
				"add": {"move_speed_bonus": float(tp.get("ms", 0.3))}, "quiet_fx": true}], c)
			ch.play_clip("w_red") if ch.has_method("play_clip") else null
			ch.world.fx("izz", {"k": "tapout", "v": ch.net_id, "p": ch.global_position})
		"e":
			var dg := w.get("drawgo", {}) as Dictionary
			set_color(ch, BLUE)
			var t := float(dg.get("time", 3.0))
			s.mana_over.append({"rate": ch.stats.max_mana * float(dg.get("mana", 0.08)) / t, "until": now + t})
			Effects.run([{"type": "buff", "target": "self", "id": "izz_drawgo", "duration": t,
				"add": {"move_speed_bonus": float(dg.get("ms", 0.2))}, "quiet_fx": true}], c)
			ch.world.fx("izz", {"k": "drawgo", "v": ch.net_id, "p": ch.global_position})
		"w":
			var et := w.get("endturn", {}) as Dictionary
			_setc(ch, "izz_chan", 1)
			s.chan_until = now + float(et.get("channel", 2.25))
			ch.path = PackedVector2Array()
			ch.attack_target = null
			ch.world.fx("izz", {"k": "endturn", "v": ch.net_id, "p": ch.global_position, "t": float(et.get("channel", 2.25))})
	_sync(ch)


static func _cancel_channel(ch: Champion) -> void:
	if cnt(ch, "izz_chan") > 0:
		_setc(ch, "izz_chan", 0)
		ch.world.fx("izz", {"k": "endturn_cancel", "v": ch.net_id, "p": ch.global_position})


static func _bot_choose(ch: Champion) -> void:
	var hp_f: float = ch.hp / maxf(ch.stats.max_hp, 1.0)
	var mana_f: float = ch.mana / maxf(ch.stats.max_mana, 1.0)
	var enemies: int = ch.world.query(ch.global_position, 1100.0, ch.team, "enemies").filter(func(u): return u.is_champion).size()
	if enemies == 0 and (hp_f < 0.6 or mana_f < 0.4):
		choose(ch, "w")
	elif mana_f > 0.35 and hp_f > 0.3:
		choose(ch, "q")
	else:
		choose(ch, "e")


## W refund: the first red/blue Q or E hit of one cast on a champion, epic or large monster or a large minion.
static func on_empowered_hit(ch: Champion, u: Unit, ctx: Dictionary) -> void:
	if ch == null or not is_instance_valid(u):
		return
	var big := u.is_champion
	if u is Monster:
		big = big or bool(u.large) or bool(u.epic)
	if u is Minion:
		big = big or str(u.minion_type) in ["siege", "super"]
	if not big:
		return
	var s := _state(ch)
	var key := int(ctx.get("cast_id", 0))
	if s.refunded.has(key):
		return
	s.refunded[key] = true
	var r := clampi(int(ch.ranks.get("w", 1)), 1, 6)
	var lst = sec(ch, "w").get("refund", [0.5, 0.6, 0.7, 0.8, 0.9, 1.0])
	var f: float = float(lst[r - 1]) if lst is Array and lst.size() >= r else 0.5
	var total := float(ch.cd_total.get("w", 0.0))
	ch.cooldowns["w"] = maxf(float(ch.cooldowns.get("w", 0.0)) - f * total, 0.0)


# ------------------------------------------------------------------ Q ---

## A Q cast (or one of its Storm copies). `q` describes it for puddle reactions.
static func cast_q(e: Dictionary, ctx: Dictionary, kind: String) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var mult := float(ctx.get("izz_mult", 1.0))
	var q := {"kind": kind, "e": e, "mult": mult, "colored": kind != "shock"}
	match kind:
		"shock":
			var to: Vector2 = Vector2(ctx.pos) - ch.global_position
			var dir: Vector2 = to.normalized() if to.length() > 1.0 else Vector2(ctx.get("dir", Vector2.RIGHT))
			fire_shot(ch, ctx, q, "shock", ch.global_position + dir * 40.0, dir, Effects.num(e.get("range"), ctx, 800.0), null, Vector2.INF)
		"scour":
			var n := int(Effects.num(e.get("count"), ctx, 7.0))
			var iv := Effects.num(e.get("interval"), ctx, 0.1)
			var dest: Vector2 = ctx.pos
			var sides := [0.0, -1.0, 1.0, -2.0, 2.0, -3.0, 3.0, -1.5, 1.5]
			for i in n:
				var bend: float = sides[i % sides.size()] * 0.18
				ch.world.schedule(iv * i, func() -> void:
					if is_instance_valid(ch) and not ch.dead:
						var d2: Vector2 = (dest - ch.global_position)
						var dir2: Vector2 = d2.normalized() if d2.length() > 1.0 else Vector2.RIGHT
						var sh := fire_shot(ch, ctx, q, "scour", ch.global_position + dir2 * 30.0, dir2, d2.length() + 40.0, null, dest)
						if sh != null:
							sh.bend = bend)
		"bolt":
			var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
			bolt_line(ch, ctx, q, ch.global_position, dir, Effects.num(e.get("length"), ctx, 1300.0), null)
	_maybe_repeat(ch, e, ctx, "izz_" + kind)


static func q_damage(ch: Champion, q: Dictionary, ctx: Dictionary) -> float:
	return Effects.num(q.e.get("damage"), ctx, 50.0) * float(q.get("mult", 1.0))


## Deals a Q's own hit to one unit (+ its slow for Thought Scour).
static func q_hit(ch: Champion, q: Dictionary, ctx: Dictionary, u: Unit, at: Vector2) -> void:
	var list: Array = [{"type": "damage", "damage_type": "magic", "amount": q_damage(ch, q, Effects.sub(ctx, {"target": u})), "vfx": "none"}]
	if q.kind == "scour":
		list.append({"type": "slow", "id": "izz_scour_slow", "amount": Effects.num(q.e.get("slow"), ctx, 0.5),
			"duration": Effects.num(q.e.get("slow_time"), ctx, 1.0), "decay": true})
	Effects.run(list, Effects.sub(ctx, {"target": u, "pos": at, "origin": at, "aoe": true}))
	if bool(q.get("colored", false)):
		on_empowered_hit(ch, u, ctx)


static func fire_shot(ch: Champion, ctx: Dictionary, q: Dictionary, shot: String, from: Vector2, dir: Vector2, dist: float, guide, dest: Vector2) -> IzzShot:
	var e: Dictionary = q.e
	var color := kind_color(ch, BLUE if shot == "scour" else (RED if shot == "bolt" else NONE))
	var sh = ch.world.spawn("izz_shot", {"pos": from, "dir": dir, "team": ch.team, "color": color, "shot": shot,
		"owner": ch.net_id, "radius": 14.0 if shot == "shock" else 10.0})
	if sh == null:
		return null
	var spd := Effects.num(e.get("speed"), ctx, 900.0 if shot == "shock" else 1500.0)
	sh.init_izz(Effects.sub(ctx, {}), q, dir, dist, spd, guide, dest)
	return sh


## Lightning Bolt: an instant line. Colorless puddles on it pop and it flies on; the first blue/red puddle stops it.
static func bolt_line(ch: Champion, ctx: Dictionary, q: Dictionary, from: Vector2, dir: Vector2, length: float, skip) -> void:
	var w := Effects.num(q.e.get("width"), ctx, 145.0)
	var to := from + dir * length
	var hits := []
	for p in puddles_of(ch):
		if p == skip or p.popped:
			continue
		var cp := Geometry2D.get_closest_point_to_segment(p.global_position, from, to)
		if cp.distance_to(p.global_position) <= p.radius + w * 0.5:
			hits.append({"p": p, "d": (cp - from).length()})
	hits.sort_custom(func(a, b): return a.d < b.d)
	var stop_p = null
	for h in hits:
		var p: IzzPuddle = h.p
		if p.kind == NONE:
			pop(ch, p, q, ctx)
		else:
			stop_p = p
			to = from + dir * float(h.d)
			break
	for u in ch.world.query_line(from, to, w * 0.5, ch.team, "enemies"):
		q_hit(ch, q, ctx, u, u.global_position)
	ch.world.fx("izz", {"k": "bolt", "a": from, "b": to, "w": w, "v": ch.net_id, "m": float(q.get("mult", 1.0))})
	if stop_p != null:
		pop(ch, stop_p, q, ctx)


# ------------------------------------------------------------------ puddles ---

static func puddles_of(ch: Champion) -> Array:
	var out := []
	if ch == null or ch.world == null:
		return out
	for e in ch.world.entities.values():
		if e is IzzPuddle and e.owner_id == ch.net_id and not e.popped:
			out.append(e)
	return out


static func spawn_puddle(ch: Champion, at: Vector2, k: int, erank: int, ctx: Dictionary) -> void:
	var pc := sec(ch, "puddle")
	var r := float(pc.get("radius_none", 150)) if k == NONE else float(pc.get("radius", 225))
	var p = ch.world.spawn("izz_puddle", {"pos": at, "team": ch.team, "owner": ch.net_id, "kind": k, "radius": r,
		"duration": float(pc.get("time", 7.0)), "color": kind_color(ch, k)})
	if p != null:
		p.erank = erank
		p.ctx = Effects.sub(ctx, {"rank": erank, "pos": at, "origin": at})


## A Q (any kind) touches puddle `p`: it pops. Returns true if the Q stops there.
static func pop(ch: Champion, p: IzzPuddle, q: Dictionary, ctx: Dictionary) -> bool:
	if p.popped:
		return false
	var pc := sec(ch, "puddle")
	var pctx: Dictionary = Effects.sub(p.ctx if not p.ctx.is_empty() else ctx, {"cast_id": int(ctx.get("cast_id", 0))})
	match p.kind:
		NONE:
			p.mark_popped()
			var rr := float(pc.get("pop_none", 250))
			for u in ch.world.query(p.global_position, rr, ch.team, "enemies"):
				var dm := Effects.num(pc.get("none_damage"), Effects.sub(pctx, {"target": u}), 30.0) * float(q.get("mult", 1.0))
				Effects.run([{"type": "damage", "damage_type": "magic", "amount": dm, "vfx": "none"}],
					Effects.sub(pctx, {"target": u, "pos": p.global_position, "aoe": true}))
			ch.world.fx("izz", {"k": "pop", "c": NONE, "p": p.global_position, "r": rr})
			return false
		BLUE:
			_blue_chain(ch, p, q, ctx, pctx)
			return true
		RED:
			p.mark_popped()
			var rr := float(pc.get("pop", 350))
			for u in ch.world.query(p.global_position, rr, ch.team, "enemies"):
				q_hit(ch, q, ctx, u, p.global_position)
				var burn := Effects.num(pc.get("red_burn"), Effects.sub(pctx, {"target": u}), 15.0) * float(q.get("mult", 1.0))
				Effects.run([{"type": "dot", "damage_type": "magic", "amount": burn, "duration": float(pc.get("red_burn_time", 3.0)),
					"interval": 0.5, "stack": true, "vfx": "none"}], Effects.sub(pctx, {"target": u, "pos": p.global_position}))
			ch.world.fx("izz", {"k": "pop", "c": RED, "p": p.global_position, "r": rr})
			var at := p.global_position
			ch.world.schedule(float(pc.get("refire_delay", 0.25)), func() -> void: _refire(ch, q, ctx, at))
			return true
	return false


static func _blue_chain(ch: Champion, first: IzzPuddle, q: Dictionary, ctx: Dictionary, pctx: Dictionary) -> void:
	var pc := sec(ch, "puddle")
	var reach := float(pc.get("chain_range", 600))
	var rr := float(pc.get("pop", 350))
	var chain: Array = [first]
	first.mark_popped()
	var links := []
	var i := 0
	while i < chain.size():
		var a: IzzPuddle = chain[i]
		for b in puddles_of(ch):
			if b.kind == BLUE and not b.popped and b.global_position.distance_to(a.global_position) <= reach:
				b.mark_popped()
				chain.append(b)
				links.append([a.global_position, b.global_position])
		i += 1
	var hit_n := {}
	var units := {}
	for p in chain:
		for u in ch.world.query(p.global_position, rr, ch.team, "enemies"):
			hit_n[u.net_id] = int(hit_n.get(u.net_id, 0)) + 1
			units[u.net_id] = u
	var multi := 0
	for id in units:
		var u: Unit = units[id]
		if not is_instance_valid(u) or u.dead:
			continue
		var n := int(hit_n[id])
		q_hit(ch, q, ctx, u, u.global_position)
		var big := n >= 2
		if big and u.is_champion:
			multi += 1
		var stun := float(pc.get("multi_stun", 2.0)) if big else float(pc.get("blue_stun", 1.0))
		var sl := float(pc.get("multi_slow", 0.3)) if big else float(pc.get("blue_slow", 0.2))
		var slt := float(pc.get("multi_slow_time", 5.0)) if big else float(pc.get("blue_slow_time", 3.0))
		Effects.run([{"type": "stun", "duration": stun, "id": "izz_blue_stun"},
			{"type": "delay", "time": stun, "effects": [{"type": "slow", "id": "izz_blue_slow", "amount": sl, "duration": slt}]}],
			Effects.sub(pctx, {"target": u, "pos": u.global_position}))
	if multi > 0:
		var s := _state(ch)
		var add := float(pc.get("multi_ms_time", 3.0)) * multi
		var left := 0.0
		for st in ch.statuses:
			if str(st.get("id", "")) == "izz_chain_ms":
				left = maxf(float(st.get("time", 0.0)), 0.0)
		Effects.run([{"type": "remove", "id": "izz_chain_ms"}, {"type": "buff", "target": "self", "id": "izz_chain_ms",
			"duration": left + add, "add": {"move_speed_bonus": float(pc.get("multi_ms", 0.3))}, "quiet_fx": true}],
			{"caster": ch, "team": ch.team, "target": ch, "pos": ch.global_position, "origin": ch.global_position, "rank": 1})
		s.chain_ms = true
	var pts := []
	for p in chain:
		pts.append(p.global_position)
	ch.world.fx("izz", {"k": "chain", "pts": pts, "links": links, "r": rr})


## A red puddle sends the Q onward (after `refire_delay`).
static func _refire(ch: Champion, q: Dictionary, ctx: Dictionary, at: Vector2) -> void:
	if not is_instance_valid(ch):
		return
	var pc := sec(ch, "puddle")
	ch.world.fx("izz", {"k": "refire", "p": at, "q": str(q.kind)})
	var away: Vector2 = (at - ch.global_position).normalized() if at.distance_to(ch.global_position) > 1.0 else Vector2.RIGHT
	var q2 := q.duplicate()
	match str(q.kind):
		"shock":
			var seek := float(pc.get("shock_seek", 800))
			var t = _nearest(ch, at, seek, true)
			if t == null:
				t = _nearest(ch, at, seek, false)
			var dir: Vector2 = (t.global_position - at).normalized() if t != null else away
			fire_shot(ch, ctx, q2, "shock", at, dir, Effects.num(q.e.get("range"), ctx, 800.0), t, Vector2.INF)
		"scour":
			var n := int(pc.get("scour_count", 7))
			var cap := int(pc.get("scour_max_per_champ", 4))
			var aimed := {}       # net id -> missiles aimed at it
			var aimed_p := {}     # puddles already a target
			var targets := []
			for i in n:
				targets.append(_scour_target(ch, at, aimed, aimed_p, cap))
			for i in targets.size():
				var t = targets[i]
				var bend: float = [0.0, -0.2, 0.2, -0.35, 0.35, -0.5, 0.5][i % 7]
				ch.world.schedule(0.05 * i, func() -> void:
					if not is_instance_valid(ch):
						return
					var dest: Vector2 = at + away * 600.0
					var guide = null
					if t is IzzPuddle and is_instance_valid(t):
						dest = t.global_position
					elif t is Unit and is_instance_valid(t):
						guide = t
						dest = t.global_position
					var d2: Vector2 = dest - at
					var sh := fire_shot(ch, ctx, q2, "scour", at, d2.normalized() if d2.length() > 1.0 else away, d2.length() + 40.0, guide, dest)
					if sh != null:
						sh.bend = bend)
		"bolt":
			var n := int(pc.get("bolt_count", 2))
			var used := {}
			for i in n:
				var t = _bolt_target(ch, at, used)
				var dir: Vector2 = away
				if t != null:
					dir = (t.global_position - at).normalized()
					used[t.get_instance_id()] = true
				bolt_line(ch, ctx, q2, at, dir, Effects.num(q.e.get("length"), ctx, 1300.0), null)


static func _nearest(ch: Champion, at: Vector2, r: float, champs: bool):
	var best = null
	var bd := INF
	for u in ch.world.query(at, r, ch.team, "enemies"):
		if u.is_champion != champs:
			continue
		var d := at.distance_to(u.global_position)
		if d < bd:
			bd = d
			best = u
	return best


static func _scour_target(ch: Champion, at: Vector2, aimed: Dictionary, aimed_p: Dictionary, cap: int):
	# 1. another puddle nothing is aimed at yet
	var bp = null
	var bd := INF
	for p in puddles_of(ch):
		if aimed_p.has(p.net_id) or p.global_position.distance_to(at) < 5.0:
			continue
		var d: float = p.global_position.distance_to(at)
		if d < bd and d <= 1100.0:
			bd = d
			bp = p
	if bp != null:
		aimed_p[bp.net_id] = true
		return bp
	var near: Array = ch.world.query(at, 900.0, ch.team, "enemies")
	# 2. a champion with fewer than `cap` missiles, fewest first; 3. any other enemy, fewest first
	for champs in [true, false]:
		var best = null
		var bn := 1 << 20
		for u in near:
			if u.is_champion != champs:
				continue
			var n := int(aimed.get(u.net_id, 0))
			if champs and n >= cap:
				continue
			if n < bn or (n == bn and at.distance_to(u.global_position) < at.distance_to(best.global_position)):
				bn = n
				best = u
		if best != null:
			aimed[best.net_id] = int(aimed.get(best.net_id, 0)) + 1
			return best
	# 4. a champion that already has `cap` or more
	for u in near:
		if u.is_champion:
			aimed[u.net_id] = int(aimed.get(u.net_id, 0)) + 1
			return u
	return null


static func _bolt_target(ch: Champion, at: Vector2, used: Dictionary):
	var best = null
	var bd := INF
	for p in puddles_of(ch):
		if used.has(p.get_instance_id()) or p.global_position.distance_to(at) < 5.0:
			continue
		var d: float = p.global_position.distance_to(at)
		if d < bd and d <= 1300.0:
			bd = d
			best = p
	if best != null:
		return best
	var near: Array = ch.world.query(at, 1300.0, ch.team, "enemies")
	for pass_ in 3:
		bd = INF
		for u in near:
			if used.has(u.get_instance_id()):
				continue
			var ok := false
			match pass_:
				0: ok = u.is_champion
				1: ok = (u is Monster and (bool(u.large) or bool(u.epic))) or (u is Minion and str(u.minion_type) in ["siege", "super"])
				2: ok = not u.is_champion
			if not ok:
				continue
			var d := at.distance_to(u.global_position)
			if d < bd:
				bd = d
				best = u
		if best != null:
			return best
	return null


# ------------------------------------------------------------------ E ---

static func cast_e(e: Dictionary, ctx: Dictionary, kind: String) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var mult := float(ctx.get("izz_mult", 1.0))
	var erank := int(ctx.get("rank", 1))
	var at: Vector2 = ctx.pos
	match kind:
		"stifle":
			var r := Effects.num(e.get("radius"), ctx, 225.0)
			var dl := Effects.num(e.get("delay"), ctx, 0.6)
			ch.world.fx("izz", {"k": "stifle_warn", "p": at, "r": r, "t": dl, "team": ch.team})
			ch.world.schedule(dl, func() -> void:
				if not is_instance_valid(ch):
					return
				for u in ch.world.query(at, r, ch.team, "enemies"):
					Effects.run([{"type": "damage", "damage_type": "magic", "amount": Effects.num(e.get("damage"), Effects.sub(ctx, {"target": u}), 30.0) * mult, "vfx": "none"},
						{"type": "silence", "duration": Effects.num(e.get("silence"), ctx, 0.5)}], Effects.sub(ctx, {"target": u, "pos": at, "aoe": true}))
				ch.world.fx("izz", {"k": "stifle", "p": at, "r": r})
				spawn_puddle(ch, at, NONE, erank, ctx))
		"counter":
			var t = ctx.get("target")
			if ctx.get("izz_ground") is Vector2 or not (t is Unit) or t == ch:
				var gp: Vector2 = ctx.get("izz_ground", at)
				ch.world.fx("izz", {"k": "counter", "p": gp, "a": ch.global_position})
				spawn_puddle(ch, gp, BLUE, erank, ctx)
			else:
				var u: Unit = t
				var spot := u.global_position
				Effects.run([{"type": "damage", "damage_type": "magic", "amount": Effects.num(e.get("damage"), ctx, 60.0) * mult, "vfx": "none"},
					{"type": "stun", "duration": Effects.num(e.get("suppress"), ctx, 0.25), "suppress": true, "id": "izz_counter"},
					{"type": "delay", "time": Effects.num(e.get("suppress"), ctx, 0.25), "effects": [
						{"type": "silence", "duration": Effects.num(e.get("silence"), ctx, 0.5)}]}],
					Effects.sub(ctx, {"target": u, "pos": spot}))
				if u.has_method("_interrupted"):
					u._interrupted()
				on_empowered_hit(ch, u, ctx)
				ch.world.fx("izz", {"k": "counter", "p": spot, "a": ch.global_position, "t": u.net_id})
				spawn_puddle(ch, spot, BLUE, erank, ctx)
		"reiterate":
			var r := Effects.num(e.get("radius"), ctx, 225.0)
			var dl := Effects.num(e.get("delay"), ctx, 0.6)
			ch.world.fx("izz", {"k": "fireball", "p": at, "r": r, "t": dl, "a": ch.global_position})
			ch.world.schedule(dl, func() -> void:
				if not is_instance_valid(ch):
					return
				for u in ch.world.query(at, r, ch.team, "enemies"):
					Effects.run([{"type": "damage", "damage_type": "magic", "amount": Effects.num(e.get("damage"), Effects.sub(ctx, {"target": u}), 70.0) * mult, "vfx": "none"},
						{"type": "slow", "id": "izz_rei_slow", "amount": Effects.num(e.get("slow"), ctx, 0.15), "duration": Effects.num(e.get("slow_time"), ctx, 1.0)}],
						Effects.sub(ctx, {"target": u, "pos": at, "aoe": true}))
					on_empowered_hit(ch, u, ctx)
				ch.world.fx("izz", {"k": "fireball_hit", "p": at, "r": r})
				spawn_puddle(ch, at, RED, erank, ctx))
	_maybe_repeat(ch, e, ctx, "izz_" + kind)


# ------------------------------------------------------------------ R ---

static func storm_ready(ch: Champion) -> bool:
	return int(ch.ranks.get("r", 0)) > 0 and float(ch.cooldowns.get("r", 0.0)) <= 0.0


static func _storm_buff(ch: Champion) -> void:
	var s := _state(ch)
	var st := sec(ch, "storm")
	var r := clampi(int(ch.ranks.get("r", 1)), 1, 3)
	var n := int(s.storm_n)
	var c := {"caster": ch, "team": ch.team, "target": ch, "pos": ch.global_position, "origin": ch.global_position, "rank": r}
	Effects.run([{"type": "remove", "id": "izz_storm"}], c)
	if n > 0:
		var ms = st.get("ms", [0.01, 0.02, 0.03])
		var ah = st.get("ah", [2, 4, 6])
		Effects.run([{"type": "buff", "target": "self", "id": "izz_storm", "duration": 9999.0, "quiet_fx": true,
			"add": {"move_speed_bonus": float(ms[r - 1]) * n, "ability_haste": float(ah[r - 1]) * n}}], c)
	_setc(ch, "izz_storm", n)


static func storm_effect(_e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var s := _state(ch)
	var st := sec(ch, "storm")
	var t := float(st.get("channel", 1.0))
	_setc(ch, "izz_rch", 1)
	s.rch_until = _now() + t
	s.rch_rank = int(ctx.get("rank", 1))
	Effects.run([{"type": "slow", "id": "izz_rch_slow", "amount": float(st.get("channel_slow", 0.66)), "duration": t},
		{"type": "unstoppable", "duration": t}, {"type": "invulnerable", "duration": t}],
		Effects.sub(ctx, {"target": ch}))
	ch.world.fx("izz", {"k": "storm_channel", "v": ch.net_id, "p": ch.global_position, "t": t, "n": int(s.storm_n)})
	_sync(ch)


static func _storm_release(ch: Champion) -> void:
	var s := _state(ch)
	var st := sec(ch, "storm")
	_setc(ch, "izz_rch", 0)
	var n := int(s.storm_n)
	var r := clampi(int(s.get("rch_rank", 1)), 1, 3)
	s.storm_n = 0
	_storm_buff(ch)
	var win := float(st.get("window", 3.0))
	var ms = st.get("ms", [0.01, 0.02, 0.03])
	var c := {"caster": ch, "team": ch.team, "target": ch, "pos": ch.global_position, "origin": ch.global_position, "rank": r}
	if n > 0:
		Effects.run([{"type": "buff", "target": "self", "id": "izz_storm_run", "duration": win, "quiet_fx": true,
			"add": {"move_speed_bonus": 2.0 * float(ms[r - 1]) * n}}], c)
	_setc(ch, "izz_rep", n)
	s.rep_until = _now() + win
	s.rep_mult = float(st.get("copy_mult", 0.2))
	ch.world.fx("izz", {"k": "storm_go", "v": ch.net_id, "p": ch.global_position, "n": n, "t": win})
	_sync(ch)


## Storm: the first Q or E in the window is repeated once per spent stack, scattered around its aim.
static func _maybe_repeat(ch: Champion, e: Dictionary, ctx: Dictionary, type: String) -> void:
	if bool(ctx.get("izz_copy", false)) or ctx.has("izz_mult"):
		return
	var n := cnt(ch, "izz_rep")
	if n <= 0:
		return
	var s := _state(ch)
	_setc(ch, "izz_rep", 0)
	var scatter := float(sec(ch, "storm").get("scatter", 350))
	var aim: Vector2 = ctx.get("pos", ch.global_position)
	var others := []
	if type == "izz_counter" and ctx.get("target") is Unit:
		var tgt: Unit = ctx.target
		for u in ch.world.query(tgt.global_position, scatter, ch.team, "enemies"):
			if u != tgt:
				others.append(u)
		others.sort_custom(func(a, b): return a.global_position.distance_to(tgt.global_position) < b.global_position.distance_to(tgt.global_position))
	for i in n:
		# evenly spread: one copy per sector of the circle, at a random distance
		var ang := TAU * (float(i) + randf() * 0.8) / float(n)
		var off := Vector2.from_angle(ang) * scatter * sqrt(randf_range(0.15, 1.0))
		var c2 := Effects.sub(ctx, {"izz_copy": true, "izz_mult": float(s.rep_mult), "pos": aim + off})
		if type in ["izz_shock", "izz_bolt"]:
			var d: Vector2 = aim + off - ch.global_position
			c2.dir = d.normalized() if d.length() > 1.0 else Vector2(ctx.get("dir", Vector2.RIGHT))
		if type == "izz_counter":
			if i < others.size():
				c2.target = others[i]
				c2.pos = others[i].global_position
			else:
				c2.izz_ground = aim + off
		var delay := 0.06 * (i + 1)
		ch.world.schedule(delay, func() -> void:
			if is_instance_valid(ch) and not ch.dead:
				Kits.run_effect(type, e, c2))
	ch.world.fx("izz", {"k": "storm_copies", "v": ch.net_id, "p": aim, "n": n})
	_sync(ch)
