class_name ScubaKit
extends RefCounted
## Character kit (see Kits) for Scuba (characters/scuba), a support tank: a heavy diver with a harpoon gun.
## Gameplay only; everything drawn lives in scripts/vfx/scuba_fx.gd (ScubaFx).
##
## Effect types it adds (usable in any character.json; numbers may be expressions):
##   as_ability {slot, effects}: runs `effects` as the caster's ability in `slot` (its rank and damage source). For the
##       triggers of a buff an ability put on its caster ("my next attack ..."), which otherwise run at rank = level.
##   stacking_dot {id, amount, add, max, damage_type, interval}: a damage over time effect (`amount` per second) whose
##       time grows by `add` seconds with every application, up to `max` left (Scuba's E). One per caster and target.
##   harpoon {range, speed, width, wall_width, end_radius, reel_speed, drag, gap, effects}: a harpoon that stops at the
##       first enemy (`width` wide) or at terrain (`wall_width` wide; at full range a circle of `end_radius` also looks
##       for terrain). Terrain: the caster flies there at `reel_speed`, up to the wall, never over it. An enemy: takes
##       `effects`, is stunned and dragged `drag` units toward the caster while he flies to it, both in the same time;
##       then both are pushed until `gap` units are between them and the stun ends. What can't be moved isn't: he
##       flies the whole way.
##   undertow {distance, speed, width, pull_time, stun, effects}: an unstoppable dash that stops at terrain. Every enemy
##       in the `width` wide lane takes `effects`, is pulled sideways onto the centre line of the dash (at the point
##       where it was hit) in `pull_time` s and is then stunned for `stun` s.
##   scuba_vfx {fx, at, ...}: one of ScubaFx's drawn effects.
##
## "rules" keys (any character can use them):
##   "flat_block": [10, 55]      every instance of damage taken loses this much after armor/MR (level 1 .. 21, evenly;
##                               true damage and every tick of damage over time too; down to 0)
##   "attack_lunge": {"buff": "scuba_q", "melee": 125, "speed": 1800}   while `buff` is up, a basic attack on a target
##                               further away than `melee` dashes the caster to that distance and lands there
##   "bubble": "scuba_e"         the shield status ScubaFx draws as a water bubble
## Counters: sc_block (the current reduction), sc_blocked (damage blocked so far).

const FX := "scfx"
const W := "sc_w"          # meta: the harpoon in flight
const R := "sc_r"          # meta: the running undertow dash


static func register() -> void:
	Kits.add_effect("as_ability", func(e: Dictionary, ctx: Dictionary) -> void: _as_ability(e, ctx))
	Kits.add_effect("stacking_dot", func(e: Dictionary, ctx: Dictionary) -> void: _stacking_dot(e, ctx))
	Kits.add_effect("harpoon", func(e: Dictionary, ctx: Dictionary) -> void: _harpoon(e, ctx))
	Kits.add_effect("undertow", func(e: Dictionary, ctx: Dictionary) -> void: _undertow(e, ctx))
	Kits.add_effect("scuba_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx(FX, func(w: World, d: Dictionary) -> void: ScubaFx.play(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary):
		return
	if r.get("flat_block") is Array:
		ch.hooks["mitigated"] = func(c: Champion, src, amount: float, _dt: String, _hit: Dictionary) -> float: return _block(c, src, amount)
	if r.get("attack_lunge") is Dictionary:
		ch.hooks["attack_delivery"] = func(c: Champion, t: Unit, dmg: float, crit: bool, a: Dictionary, pierce: bool) -> bool: return _lunge(c, t, dmg, crit, a, pierce)
	if ch.char_id == "scuba" or r.get("flat_block") is Array or r.has("bubble"):
		ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func _log(ch: Unit, msg: String) -> void:
	if Game.debug_log:
		print("[scuba] t=%.2f %s %s" % [ch.world.time, ch.display_name, msg])


# --------------------------------------------------------------- passive: Diving Equipment ---

static func block_amount(ch: Champion) -> float:
	var b: Array = ch.def.rules.flat_block
	return lerpf(float(b[0]), float(b[1]), clampf((float(ch.get_level()) - 1.0) / 20.0, 0.0, 1.0))


static func _block(ch: Champion, src, amount: float) -> float:
	var cut := minf(block_amount(ch), amount)
	ch.counters["sc_blocked"] = float(ch.counters.get("sc_blocked", 0.0)) + cut
	# Drawn at most ~8 times per second: damage over time and minion waves come in many small instances.
	var acc := float(ch.get_meta("sc_acc", 0.0)) + cut
	var now: float = ch.world.time
	if now - float(ch.get_meta("sc_acc_t", -9.0)) >= 0.12:
		ch.set_meta("sc_acc_t", now)
		var d := {"k": "block", "c": ch.net_id, "p": ch.global_position, "a": acc, "full": cut >= amount - 0.01}
		if src is Unit and is_instance_valid(src):
			d.from = src.global_position
		ch.world.fx(FX, d)
		acc = 0.0
	ch.set_meta("sc_acc", acc)
	return amount - cut


# ------------------------------------------------------------------ generic effects ---

static func _as_ability(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (c is Champion):
		return
	var slot := str(e.get("slot", "q"))
	var ab = c.base_ability(slot)
	Effects.run(e.get("effects"), Effects.sub(ctx, {"rank": maxi(int(c.ranks.get(slot, 1)), 1), "src_slot": slot, "proc": false,
		"ability": ab.name if ab is Dictionary else slot}))


static func _stacking_dot(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if not (c is Unit and t is Unit) or t.dead or t.is_structure or t.is_ward:
		return
	var id := str(e.get("id", "stacking_dot"))
	var add := Effects.num(e.get("add"), ctx, 2.0)
	var most := Effects.num(e.get("max"), ctx, 12.0)
	var dps := Effects.dmg_num(e.get("amount"), ctx, 10.0)
	var s: Dictionary = t.find_status(id, c)
	if s.is_empty():
		Effects.run([{"type": "dot", "id": id, "amount": dps, "duration": add, "interval": Effects.num(e.get("interval"), ctx, 0.5),
			"damage_type": str(e.get("damage_type", "magic")), "color": e.get("color", "#7fd8ff")}], ctx)
		s = t.find_status(id, c)
		if s.is_empty():
			return
		s["quiet_fx"] = true        # ScubaFx draws the bleed: no burning icon and tint on the target
	else:
		s.time = minf(float(s.time) + add, most)
		s.amount = dps
	_log(c, "bleed on %s: %.1f per second for %.1fs" % [t.display_name, float(s.amount), float(s.time)])
	t.world.fx(FX, {"k": "bleed", "c": c.net_id, "u": t.net_id, "p": t.global_position, "time": float(s.time), "max": most})


# ------------------------------------------------------------------ Q: the lunging attack ---

static func _lunge(ch: Champion, t: Unit, dmg: float, crit: bool, a: Dictionary, pierce: bool) -> bool:
	var al: Dictionary = ch.def.rules.attack_lunge
	if ch.find_status(str(al.get("buff", ""))).is_empty():
		return false
	var to: Vector2 = t.global_position - ch.global_position
	var length: float = to.length() - ch.radius - t.radius - float(al.get("melee", 125.0))
	ch.world.fx(FX, {"k": "q_jab", "c": ch.net_id, "u": t.net_id, "p": ch.global_position, "len": maxf(length, 0.0)})
	if length <= 5.0 or ch.has_status("root") or ch.has_status("pin"):
		return false      # in reach already, or held in place: the attack lands from here
	ch.start_dash(to.normalized(), length, float(al.get("speed", 1800.0)),
		{"phase_terrain": true, "leap_attack": [t, dmg, crit, a, pierce], "buffer_casts": true}, ch.attack_ctx(t, a))
	ch.trigger("dash", ch, ch.global_position + to.normalized() * length)
	_log(ch, "lunges %.0f to %s" % [length, t.display_name])
	return true


# ------------------------------------------------------------------ tick ---

static func _tick(ch: Champion, delta: float) -> void:
	if ch.world == null:
		return
	var r: Dictionary = ch.def.rules
	if r.get("flat_block") is Array:
		ch.counters["sc_block"] = block_amount(ch)
	if ch.has_meta(W):
		_fly(ch, delta)
	if ch.has_meta(R):
		_sweep(ch)
	_send_state(ch)


## The bubble (E shield) and the loaded Q, for every client: on change and every 2 s.
static func _send_state(ch: Champion) -> void:
	var id := str(ch.def.rules.get("bubble", ""))
	var sh := 0.0
	var left := 0.0
	var q := 0
	if not ch.dead:
		for s in ch.statuses:
			if s.type == "shield" and str(s.get("id", "")) == id:
				sh = roundf(float(s.amount))
			elif s.type == "buff" and str(s.get("id", "")) == id + "_buff":
				left = float(s.time)
			elif s.type == "buff" and str(s.get("id", "")) == "scuba_q":
				q = 1
	var now: float = ch.world.time
	var last: Dictionary = ch.get_meta("sc_state", {})
	var same: bool = float(last.get("s", -1.0)) == sh and int(last.get("q", -1)) == q and (float(last.get("e", 0.0)) > 0.0) == (left > 0.0)
	# (E recast while it is up: `e` jumps back to 7)
	if same and absf(float(last.get("e", 0.0)) - (now - float(last.get("t", now))) - left) > 0.2 and left > 0.0:
		same = false
	if same and now - float(last.get("t", -9.0)) < 2.0:
		return
	if not same and int(last.get("q", -1)) == q and sh > 0.0 and now - float(last.get("t", -9.0)) < 0.1:
		return
	ch.set_meta("sc_state", {"s": sh, "q": q, "e": left, "t": now})
	ch.world.fx(FX, {"k": "state", "c": ch.net_id, "s": sh, "e": left, "q": q, "always": true})


# ------------------------------------------------------------------ W: harpoon ---

static func _harpoon(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (c is Champion) or c.dead:
		return
	var dir: Vector2 = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	var rng := Effects.num(e.get("range"), ctx, 650.0)
	var speed := maxf(Effects.num(e.get("speed"), ctx, 1800.0), 100.0)
	c.set_meta(W, {"p": c.global_position, "dir": dir, "gone": 0.0, "range": rng, "speed": speed, "e": e, "ctx": ctx})
	Effects.run([{"type": "busy", "target": "self", "id": "sc_w_busy", "hidden": true, "duration": rng / speed + 0.1, "buffer_casts": true}],
		Effects.sub(ctx, {"target": c}))
	c.world.fx(FX, {"k": "w_fire", "c": c.net_id, "p": c.global_position, "dir": dir, "len": rng, "spd": speed})


static func _fly(ch: Champion, delta: float) -> void:
	var h: Dictionary = ch.get_meta(W)
	if ch.dead:
		ch.remove_meta(W)
		ch.world.fx(FX, {"k": "w_miss", "c": ch.net_id, "p": h.p})
		return
	var w: World = ch.world
	var e: Dictionary = h.e
	var ctx: Dictionary = h.ctx
	var step := minf(float(h.speed) * delta, float(h.range) - float(h.gone))
	var a: Vector2 = h.p
	var dir: Vector2 = h.dir
	var b := a + dir * step
	# The first enemy the tip touches in this step...
	var best: Unit = null
	var best_d := INF
	for u in w.query_line(a, b, Effects.num(e.get("width"), ctx, 100.0) * 0.5, ch.team, "enemies"):
		var along: float = maxf((u.global_position - a).dot(dir) - u.radius, 0.0)
		if along < best_d:
			best_d = along
			best = u
	# ...or the first terrain, whichever comes first.
	var side := dir.orthogonal() * Effects.num(e.get("wall_width"), ctx, 40.0) * 0.5
	var wall_d := INF
	var s := 0.0
	while s <= step + 0.001:
		var q := a + dir * s
		if w.map.blocked_at(q) or w.map.blocked_at(q + side) or w.map.blocked_at(q - side):
			wall_d = s
			break
		s += 6.0
	if best != null and best_d <= wall_d:
		ch.remove_meta(W)
		_hooked(ch, best, e, ctx)
		return
	if wall_d < INF:
		ch.remove_meta(W)
		_reel_to_wall(ch, a + dir * wall_d, e, ctx)
		return
	h.p = b
	h.gone = float(h.gone) + step
	if float(h.gone) < float(h.range) - 0.01:
		return
	ch.remove_meta(W)
	# The end of its flight: the nearest terrain in a wide circle still counts.
	var at := _wall_near(w, b, Effects.num(e.get("end_radius"), ctx, 150.0))
	if at.is_finite():
		_reel_to_wall(ch, at, e, ctx)
	else:
		ch.remove_status_id("sc_w_busy")
		w.fx(FX, {"k": "w_miss", "c": ch.net_id, "p": b})
		_log(ch, "harpoon misses")


static func _wall_near(w: World, p: Vector2, r: float) -> Vector2:
	var d := 0.0
	while d <= r:
		var n := maxi(int(TAU * d / 14.0), 1)
		for i in n:
			var q := p + Vector2.from_angle(TAU * i / n) * d
			if w.map.blocked_at(q):
				return q
		d += 10.0
	return Vector2.INF


## A body of radius `r` fits at `p`.
static func _fits(w: World, p: Vector2, r: float) -> bool:
	if w.map.blocked_at(p, r):
		return false
	for i in 12:
		if w.map.blocked_at(p + Vector2.from_angle(TAU * i / 12.0) * r):
			return false
	return true


static func _reel_to_wall(ch: Champion, at: Vector2, e: Dictionary, ctx: Dictionary) -> void:
	var w: World = ch.world
	var from: Vector2 = ch.global_position
	var dir := (at - from).normalized()
	var reach := from.distance_to(at)
	# Up to the wall, on this side of it: the furthest spot along the cable where his body fits.
	var r := ch.pathing_radius() + 2.0
	while reach > 0.0 and not _fits(w, from + dir * reach, r):
		reach -= 5.0
	reach = maxf(reach, 0.0)
	var speed := maxf(Effects.num(e.get("reel_speed"), ctx, 1500.0), 100.0)
	ch.remove_status_id("sc_w_busy")
	var pinned: bool = ch.has_status("pin")
	w.fx(FX, {"k": "w_wall", "c": ch.net_id, "p": at, "to": from + dir * reach, "dur": 0.0 if pinned else reach / speed})
	_log(ch, "harpoon hits terrain, flies %.0f" % reach)
	if pinned or reach < 5.0:
		return
	ch.play_clip("w_reel", 0.0, true)
	ch.start_dash(dir, reach, speed, {"phase_terrain": true, "buffer_casts": true,
		"on_end": [{"type": "scuba_vfx", "fx": "w_land", "at": "self"}]}, Effects.sub(ctx, {"target": ch}))
	ch.trigger("dash", ch, from + dir * reach)


static func _hooked(ch: Champion, u: Unit, e: Dictionary, ctx: Dictionary) -> void:
	var w: World = ch.world
	ch.remove_status_id("sc_w_busy")
	var c2: Dictionary = Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": ch.global_position})
	if Effects._blocked(u, c2):
		w.fx(FX, {"k": "w_miss", "c": ch.net_id, "p": u.global_position})
		return
	var spot: Vector2 = u.global_position
	Effects.run(e.get("effects"), c2)
	var alive: bool = is_instance_valid(u) and not u.dead
	var reach: float = ch.radius + (u.radius if is_instance_valid(u) else 0.0)
	var to: Vector2 = spot - ch.global_position
	var dir := to.normalized() if to.length() > 1.0 else Vector2.from_angle(ch.face_angle)
	var space := maxf(to.length() - reach - 8.0, 0.0)       # what the two of them close together
	var speed := maxf(Effects.num(e.get("reel_speed"), ctx, 1500.0), 100.0)
	var drag := minf(Effects.num(e.get("drag"), ctx, 240.0), space)
	var movable: bool = alive and not (u is Monster and u.epic) and not u.has_status("pin")
	var time := maxf(maxf(space - drag, drag) / speed, 0.2)
	if movable:
		var before = u.forced
		u.knockback(-dir * maxf(drag, 1.0), time, false, ch, "w")
		movable = u.forced != null and not is_same(u.forced, before)
		if movable:
			u.forced["phase"] = true
			Effects._cc_event("pull", u, c2)
	if not movable:
		drag = 0.0
		time = maxf(space / speed, 0.05)
	if alive:
		Effects.run([{"type": "stun", "id": "sc_w_stun", "duration": time + 0.12}], c2)
	var mine := space - drag
	var pinned: bool = ch.has_status("pin")
	w.fx(FX, {"k": "w_hit", "c": ch.net_id, "u": u.net_id if alive else 0, "p": spot, "dur": time, "dir": dir})
	_log(ch, "harpoons %s: drag %.0f, he flies %.0f in %.2fs" % [u.display_name if is_instance_valid(u) else "?", drag, mine, time])
	ch.play_clip("w_reel", 0.0, true)
	ch.face(spot)
	Effects.run([{"type": "busy", "target": "self", "id": "sc_w_busy", "hidden": true, "duration": time + 0.1, "buffer_casts": true}], Effects.sub(ctx, {"target": ch}))
	if mine > 1.0 and not pinned:
		ch.start_dash(dir, mine, mine / time, {"phase_terrain": true, "buffer_casts": true}, Effects.sub(ctx, {"target": ch}))
		ch.trigger("dash", ch, ch.global_position + dir * mine)
	var gap := Effects.num(e.get("gap"), ctx, 40.0)
	w.schedule(time + 0.01, func() -> void:
		if not is_instance_valid(ch) or ch.dead or not is_instance_valid(u) or u.dead:
			return
		# They bounce off each other until `gap` units are between them; then the stun ends.
		var away: Vector2 = u.global_position - ch.global_position
		var d := away.normalized() if away.length() > 1.0 else dir
		var push := gap - (away.length() - ch.radius - u.radius)
		w.fx(FX, {"k": "w_meet", "c": ch.net_id, "u": u.net_id, "p": (u.global_position + ch.global_position) * 0.5, "dir": d})
		if push > 0.0 and movable:
			u.knockback(d * push * 0.5, 0.1, false, ch, "w")
			if not pinned:
				ch.start_dash(-d, push * 0.5, push * 5.0, {"phase_terrain": false, "precise_distance": true, "buffer_casts": true}, Effects.sub(ctx, {"target": ch}))
		ch.face(u.global_position)
		w.schedule(0.1, func() -> void:
			if is_instance_valid(u):
				u.remove_status_id("sc_w_stun")
				if not u.dead and w.map.blocked_at(u.global_position, u.pathing_radius()):
					u.global_position = w.map.nearest_open(u.global_position)))


# ------------------------------------------------------------------ R: undertow ---

static func _undertow(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (c is Champion) or c.dead or c.has_status("pin"):
		return
	var w: World = c.world
	var dir: Vector2 = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	var speed := maxf(Effects.num(e.get("speed"), ctx, 1600.0), 100.0)
	var most := Effects.num(e.get("distance"), ctx, 1000.0)
	var from: Vector2 = c.global_position
	var r: float = c.pathing_radius()
	# He stops where terrain begins.
	var length := 0.0
	while length < most and _fits(w, from + dir * minf(length + 8.0, most), r):
		length = minf(length + 8.0, most)
	var dur := length / speed
	c.remove_status_id("scuba_r_disarm")
	Effects.run([{"type": "unstoppable", "target": "self", "id": "sc_r_un", "hidden": true, "duration": dur + 0.03}], Effects.sub(ctx, {"target": c}))
	var width := Effects.num(e.get("width"), ctx, 250.0)
	w.fx(FX, {"k": "r_dash", "c": c.net_id, "p": from, "dir": dir, "len": length, "w": width, "spd": speed, "walled": length < most - 1.0, "always": true})
	c.play_clip("r_dash", 0.0, true)
	c.start_dash(dir, length, speed, {"phase_terrain": true, "buffer_casts": true}, Effects.sub(ctx, {"target": c}))
	c.set_meta(R, {"from": from, "dir": dir, "prev": from, "half": width * 0.5, "hit": {}, "e": e, "ctx": ctx, "f": c.forced, "len": length})
	c.trigger("dash", c, from + dir * length)
	_log(c, "R dashes %.0f" % length)
	_sweep(c)


static func _sweep(ch: Champion) -> void:
	var st: Dictionary = ch.get_meta(R)
	var w: World = ch.world
	var dir: Vector2 = st.dir
	var from: Vector2 = st.from
	var e: Dictionary = st.e
	var now: Vector2 = ch.global_position
	if not ch.dead:
		for u in w.query_line(st.prev, now, float(st.half), ch.team, "enemies"):
			if st.hit.has(u.net_id):
				continue
			st.hit[u.net_id] = true
			_swept(ch, u, st, e, from, dir)
	st.prev = now
	if ch.dead or ch.forced == null or not is_same(ch.forced, st.f):
		ch.remove_meta(R)
		w.fx(FX, {"k": "r_end", "c": ch.net_id, "p": now, "dir": dir, "always": true})


static func _swept(ch: Champion, u: Unit, st: Dictionary, e: Dictionary, from: Vector2, dir: Vector2) -> void:
	var ctx: Dictionary = Effects.sub(st.ctx, {"target": u, "pos": u.global_position, "origin": ch.global_position})
	if Effects._blocked(u, ctx):
		return
	var at: Vector2 = u.global_position
	Effects.run(e.get("effects"), ctx)
	if not is_instance_valid(u) or u.dead:
		return
	# Sideways only: onto the centre line of the dash, level with where he is.
	var along := clampf((at - from).dot(dir), 0.0, float(st.len))
	var line := from + dir * along
	var vec := (line - at).slide(dir)
	var time := maxf(Effects.num(e.get("pull_time"), ctx, 0.15), 0.03)
	var before = u.forced
	if vec.length() > 1.0 and not (u is Monster and u.epic):
		u.knockback(vec, time, false, ch, "r")
	var pulled: bool = u.forced != null and not is_same(u.forced, before)
	if pulled:
		u.forced["phase"] = true
		Effects._cc_event("pull", u, ctx)
	else:
		time = 0.0
	Effects.run([{"type": "stun", "id": "sc_r_stun", "duration": Effects.num(e.get("stun"), ctx, 1.0) + time}], ctx)
	ch.world.fx(FX, {"k": "r_hit", "c": ch.net_id, "u": u.net_id, "p": at, "to": at + vec if pulled else at, "dur": time, "dir": dir, "always": true})
	_log(ch, "R hits %s, pulled %.0f sideways" % [u.display_name, vec.length() if pulled else 0.0])


# --------------------------------------------------------------------- vfx ---

static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	if w == null:
		return
	var c = ctx.get("caster")
	var d := {"k": str(e.get("fx", "")), "p": Effects._pos(str(e.get("at", "self")), ctx), "dir": ctx.get("dir", Vector2.RIGHT)}
	if is_instance_valid(c) and c is Unit:
		d.c = c.net_id
		d.from = c.global_position
	var t = ctx.get("target")
	if is_instance_valid(t) and t is Unit:
		d.u = t.net_id
	for k in ["r", "dur", "len", "w"]:
		if e.has(k):
			d[k] = Effects.num(e[k], ctx, 0.0)
	if bool(e.get("always", false)):
		d.always = true
	w.fx(FX, d)
