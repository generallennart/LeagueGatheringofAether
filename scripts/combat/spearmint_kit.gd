class_name SpearmintKit
extends RefCounted
## Character kit (see Kits) for Spearmint (characters/spearmint), a supportive spear fighter who pokes from the edge
## of melee range, pulls with his rope and throws his spear across the map. His look lives in
## scripts/vfx/spearmint_fx.gd (SpearmintFx); this file is gameplay only.
##
## Effect types it adds (usable in any character.json; numbers may be expressions):
##   spear_stab {distance, speed, length, width, sweet, end_lag, sweet_effects, effects}: a stab-dash. The caster
##       dashes `distance` along the aim at `speed`; a box `length` long (from the caster's centre) and `width` wide
##       moves with it for the whole dash. Each enemy is hit once, by the part that touches it first: the last
##       `sweet` units of the box run `sweet_effects`, the rest runs `effects`. Afterwards the caster is `busy` for
##       `end_lag` seconds (Spearmint's Q).
##   flat_speed {amount, fall, to, hold, id}: flat move speed (not percent) that starts at `amount`, falls evenly to
##       `to` over `fall` seconds and stays at `to` for `hold` more seconds (Spearmint's W). Through the
##       "item_stats" hook, so it is soft-capped like League's.
##   spear_throw {speed, width, range, effects, end_effects, hold, end_lag, look, cursor}: a spear thrown along the
##       aim (or, with "cursor": true, toward the player's cursor at this moment, see rules.track_cursor). The caster
##       is `busy` while it flies (unless "hold": false) and for `end_lag` after; `effects` on the units it hits
##       (`pierce`: true passes through everything), `end_effects` where it stops.
##   rope_pull {distance, duration, stun, delay}: after `delay` seconds the target is yanked `distance` units along
##       the line toward the caster, through him if it was closer than that (it flips to his other side), then
##       stunned `stun` seconds when it arrives (Spearmint's E).
##   spearmint_vfx {fx, at, ...}: one of SpearmintFx's drawn effects.
##
## install() adds hooks when "rules" has "poking" (his passive; any character can use it):
##   "poking": {
##     "base":   [at level 1, at level 21]   flat heal + shield per ability hit on an enemy champion
##     "ratios": {"bonus_hp": 0.015, "bonus_ad": 0.03, "ap": 0.10}
##     "shield_time": 5       the whole shield lasts until this long after the last gain; it stacks without a cap
##     "death_range": 1500    an enemy champion dying this close (or anywhere after his kill/assist) gives double
##     "self_only": true
##   }
##   and "charge_timeout": {"slot": "e", "time": 4, "refund": 0.5}: a charged slot held longer than `time` is
##   cancelled and refunds `refund` of its mana and cooldown.
## Counters: sm_poke (the current amount), sm_shield (current passive shield), sm_procs (passive procs).

const CHAR := "spearmint"
const FX := "smfx"
const SHIELD_ID := "spearmint_poking"


static func register() -> void:
	Kits.add_effect("spear_stab", func(e: Dictionary, ctx: Dictionary) -> void: _stab(e, ctx))
	Kits.add_effect("flat_speed", func(e: Dictionary, ctx: Dictionary) -> void: _flat_speed(e, ctx))
	Kits.add_effect("spear_throw", func(e: Dictionary, ctx: Dictionary) -> void: _throw(e, ctx))
	Kits.add_effect("rope_pull", func(e: Dictionary, ctx: Dictionary) -> void: _pull(e, ctx))
	Kits.add_effect("spearmint_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx(FX, func(w: World, d: Dictionary) -> void: SpearmintFx.play(w, d))
	Kits.add_look("sm_spear", func(p, n: Node2D, lit: bool) -> void: SpearmintFx.draw_spear(p, n, lit))
	Kits.add_look("sm_spear_r", func(p, n: Node2D, lit: bool) -> void: SpearmintFx.draw_spear(p, n, lit, true))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary):
		return
	if r.get("poking") is Dictionary:
		ch.hooks["dealt"] = func(c: Champion, victim, dealt: float, _dt, hit: Dictionary) -> void: _dealt(c, victim, dealt, hit)
		ch.hooks["unit_died"] = func(c: Champion, u, killer) -> void: _unit_died(c, u, killer)
	if r.get("poking") is Dictionary or r.get("charge_timeout") is Dictionary:
		ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)
		ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, _m: Dictionary, _r: Dictionary) -> void: _stats(c, st)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ passive: Poking ---

## The heal/shield of one proc right now: base by level (1..21, linear) + ratios.
static func poke_amount(ch: Champion) -> float:
	var r: Dictionary = ch.def.rules.get("poking", {})
	var b = r.get("base", [10.0, 40.0])
	var amt := 0.0
	if b is Array and b.size() >= 2:
		amt = lerpf(float(b[0]), float(b[1]), clampf((float(ch.get_level()) - 1.0) / 20.0, 0.0, 1.0))
	else:
		amt = float(b)
	var rt: Dictionary = r.get("ratios", {})
	var ctx := {"caster": ch, "target": ch}
	amt += float(rt.get("bonus_hp", 0.0)) * Effects.num("bonus_hp", ctx, 0.0)
	amt += float(rt.get("bonus_ad", 0.0)) * Effects.num("bonus_ad", ctx, 0.0)
	amt += float(rt.get("ap", 0.0)) * Effects.num("ap", ctx, 0.0)
	return amt


static func _dealt(ch: Champion, victim, _dealt: float, hit: Dictionary) -> void:
	if ch.dead or not (victim is Champion) or victim.team == ch.team:
		return
	var slot := str(hit.get("ability", ""))
	if not slot in ["q", "w", "e", "r"]:
		return
	# One proc per ability hit per champion: an ability that deals two instances (R's true + physical) counts once.
	var key := "%s:%s:%d" % [slot, str(hit.get("cast", -1)), victim.net_id]
	var seen: Dictionary = ch.get_meta("sm_seen", {})
	var now: float = ch.world.time
	if seen.has(key) and now - float(seen[key]) < 3.0:
		return
	for k in seen.keys():
		if now - float(seen[k]) > 3.0:
			seen.erase(k)
	seen[key] = now
	ch.set_meta("sm_seen", seen)
	proc(ch, 1.0, victim)


## Heals him for `mult` x the amount and adds the same to his stacking passive shield (refreshing its 5s).
static func proc(ch: Champion, mult: float, from = null) -> void:
	if ch.dead or ch.world == null:
		return
	var r: Dictionary = ch.def.rules.get("poking", {})
	var amt := poke_amount(ch) * mult
	ch.counters["sm_poke"] = poke_amount(ch)
	var ctx := {"caster": ch, "target": ch, "team": ch.team, "char": CHAR}
	var healed := ch.heal(amt * (1.0 + float(ch.stats.get("heal_power", 0.0))), ch, true)
	var cur := ch.find_status(SHIELD_ID)
	var have := float(cur.get("amount", 0.0)) if not cur.is_empty() else 0.0
	# Re-applied under one key: the new shield holds what was left plus the new amount, for a fresh `shield_time`.
	Effects.run([{"type": "shield", "target": "self", "id": SHIELD_ID, "amount": have + amt * (1.0 + float(ch.stats.get("heal_power", 0.0))),
		"duration": float(r.get("shield_time", 5.0)), "quiet": true}], ctx)
	# The shield effect applies heal_power itself; undo it for the part that was already there.
	var s := ch.find_status(SHIELD_ID)
	if not s.is_empty():
		s.amount = have + amt * (1.0 + float(ch.stats.get("heal_power", 0.0))) * (1.0 + float(ch.stats.get("heal_received", 0.0)))
		ch.counters["sm_shield"] = s.amount
	ch.counters["sm_procs"] = int(ch.counters.get("sm_procs", 0)) + 1
	var d := {"k": "poke", "c": ch.net_id, "p": ch.global_position, "a": amt, "x": mult, "h": healed}
	if from is Unit:
		d.u = from.net_id
		d.from = from.global_position
	ch.world.fx(FX, d)


static func _unit_died(ch: Champion, u, killer) -> void:
	if ch.dead or not (u is Champion) or u.team == ch.team or not is_instance_valid(u):
		return
	var r: Dictionary = ch.def.rules.get("poking", {})
	var w = ch.world
	var credit = killer
	if is_instance_valid(credit) and credit is Summon and is_instance_valid(credit.owner_unit):
		credit = credit.owner_unit
	var helped: bool = u.damagers.has(ch.net_id) and w.time - float(u.damagers[ch.net_id]) < 10.0
	var mine: bool = credit == ch or helped
	var near: bool = ch.global_position.distance_to(u.global_position) <= float(r.get("death_range", 1500.0))
	if mine or near:
		proc(ch, 2.0, u)


# ------------------------------------------------------------------ tick + stats ---

static func _tick(ch: Champion, _delta: float) -> void:
	var r: Dictionary = ch.def.rules
	# Over-held charge (his E): cancelled with half the mana and cooldown back.
	var ct = r.get("charge_timeout")
	if ct is Dictionary and ch.charging != null and str(ch.charging.slot) == str(ct.get("slot", "e")) \
			and float(ch.charging.t) >= float(ct.get("time", 4.0)):
		var slot := str(ch.charging.slot)
		var refund := clampf(float(ct.get("refund", 0.5)), 0.0, 1.0)
		var ab: Dictionary = ch.charging.ab
		var cost := Effects.num(ab.get("cost", 0.0), ch.charging.ctx, 0.0)
		ch.mana = minf(ch.mana + cost * refund, float(ch.stats.get("max_mana", ch.mana)))
		var full := float(ch.cd_total.get(slot, 0.0))
		ch.cancel_charge(full * (1.0 - refund))
		ch.world.fx(FX, {"k": "e_cancel", "c": ch.net_id, "p": ch.global_position})
	# Holding E: the slow ramps from the charge block's base (20%) up by "charge_slow_extra" (15%) as it charges.
	var cx = r.get("charge_slow_extra")
	if cx is Dictionary and ch.charging != null and str(ch.charging.slot) == str(cx.get("slot", "e")):
		var cs := ch.find_status("_charging")
		if not cs.is_empty():
			var base := clampf(Effects.num(ch.charging.ab.charge.get("slow"), ch.charging.ctx, 0.0), 0.0, 0.95)
			var m := 1.0 - clampf(base + float(cx.get("amount", 0.15)) * clampf(float(ch.charge_amount), 0.0, 1.0), 0.0, 0.95)
			if absf(float(cs.get("mult", {}).get("move_speed", 1.0)) - m) > 0.002:
				cs["mult"] = {"move_speed": m}
				ch.stats_dirty = true
	# The flat W speed falls every frame: recompute stats while it lasts.
	var fs: Dictionary = ch.get_meta("sm_fs", {})
	if not fs.is_empty():
		ch.stats_dirty = true
		if ch.world.time > float(fs.get("end", 0.0)):
			ch.remove_meta("sm_fs")
	# R wind-up: the spear goes where the cursor is at release, so the 2 s arrow (and his facing) follow the cursor
	if ch.casting is Dictionary and str(ch.casting.ctx.get("src_slot", "")) == "r" and not ch.is_bot \
			and ch.cursor_pos.is_finite() and ch.windup_dir != Vector2.ZERO:
		var to: Vector2 = ch.cursor_pos - ch.global_position
		if to.length() > 5.0:
			var rng := ch.windup_marker.length()
			ch.windup_dir = to.normalized()
			ch.windup_marker = ch.windup_dir * rng
			ch.face(ch.global_position + ch.windup_dir * 10.0)
	var s := ch.find_status(SHIELD_ID)
	ch.counters["sm_shield"] = float(s.get("amount", 0.0)) if not s.is_empty() else 0.0
	_send_state(ch)


## Current flat bonus of a flat_speed effect (meta sm_fs: {t0, amount, fall, to, hold, end}).
static func flat_speed_now(ch: Unit) -> float:
	var fs: Dictionary = ch.get_meta("sm_fs", {}) if ch.has_meta("sm_fs") else {}
	if fs.is_empty() or ch.world == null:
		return 0.0
	var t: float = ch.world.time - float(fs.t0)
	if t < 0.0 or t > float(fs.fall) + float(fs.hold):
		return 0.0
	if t < float(fs.fall):
		return lerpf(float(fs.amount), float(fs.to), t / maxf(float(fs.fall), 0.01))
	return float(fs.to)


static func _stats(ch: Champion, st: Dictionary) -> void:
	var v := flat_speed_now(ch)
	ch.counters["sm_speed"] = v
	if v > 0.0:
		st.move_speed = float(st.get("move_speed", 0.0)) + v


## Tells every client how big his passive shield is (on change, and every 2s) so the frost shell can show it.
static func _send_state(ch: Champion) -> void:
	var s := ch.find_status(SHIELD_ID)
	var amt := 0.0 if s.is_empty() or ch.dead else float(s.get("amount", 0.0))
	var now: float = ch.world.time
	var last: Dictionary = ch.get_meta("sm_state", {})
	var lt := float(last.get("t", -9.0))
	if absf(float(last.get("s", -1.0)) - amt) < 0.5 and now - lt < 2.0:
		return
	if absf(float(last.get("s", -1.0)) - amt) >= 0.5 and now - lt < 0.1 and amt > 0.0:
		return     # at most 10 updates per second while the shield drains
	ch.set_meta("sm_state", {"s": amt, "t": now})
	ch.world.fx("smfx", {"k": "state", "c": ch.net_id, "s": roundf(amt), "m": roundf(ch.stats.max_hp), "always": true})


# ------------------------------------------------------------------ Q: spear_stab ---

static func _stab(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (c is Unit) or c.dead or c.world == null:
		return
	var w = c.world
	var dir: Vector2 = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	var dist := Effects.num(e.get("distance"), ctx, 300.0)
	var speed := maxf(Effects.num(e.get("speed"), ctx, 1500.0), 50.0)
	var length := Effects.num(e.get("length"), ctx, 400.0)
	var width := Effects.num(e.get("width"), ctx, 100.0)
	var sweet := Effects.num(e.get("sweet"), ctx, 100.0)
	var lag := Effects.num(e.get("end_lag"), ctx, 0.1)
	var dur := dist / speed
	var hit := {}
	var st := {"t": 0.0}
	if not c.has_status("pin"):
		c.start_dash(dir, dist, speed, {"phase_terrain": false, "precise_distance": true}, ctx)
	w.fx(FX, {"k": "q_stab", "c": c.net_id, "p": c.global_position, "dir": dir, "len": length, "w": width, "sw": sweet, "sww": Effects.num(e.get("sweet_width"), ctx, width * 0.8),
		"d": dist, "dur": dur})
	# The shaft box rides with him for the whole dash. The spearhead (stun) counts only where it ends up: the last
	# `sweet` units of the spear at the end of the dash, `sweet_width` wide - small, reachable thanks to the dash.
	# Whoever the moving box touches in that far zone waits for the end of the dash to learn which part hit it.
	var start: Vector2 = c.global_position
	var far := dist + length - sweet
	var sw_w := Effects.num(e.get("sweet_width"), ctx, width * 0.8)
	var team := int(ctx.get("team", c.team))
	var pend := {}
	var shaft := func(u: Unit, a: Vector2) -> void:
		hit[u.net_id] = true
		Effects.run(e.get("effects"), Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": a}))
		w.fx(FX, {"k": "q_hit", "c": c.net_id, "u": u.net_id, "p": u.global_position, "dir": dir, "sweet": false})
	var check := func() -> void:
		if not is_instance_valid(c) or c.dead:
			return
		var a: Vector2 = c.global_position
		for u in w.query_line(a, a + dir * length, width * 0.5, team, "enemies"):
			if hit.has(u.net_id) or pend.has(u.net_id) or not u.targetable():
				continue
			if (u.global_position - start).dot(dir) >= far - u.radius:
				pend[u.net_id] = u
			else:
				shaft.call(u, a)
	var finish := func() -> void:
		if not is_instance_valid(c) or c.dead:
			return
		check.call()
		var a: Vector2 = c.global_position
		var tip := a + dir * length
		var base := a + dir * maxf(length - sweet, 0.0)
		var sweet_ids := {}
		for u in w.query_line(base, tip, sw_w * 0.5, team, "enemies"):
			if hit.has(u.net_id) or not u.targetable():
				continue
			hit[u.net_id] = true
			sweet_ids[u.net_id] = true
			Effects.run(e.get("sweet_effects"), Effects.sub(ctx, {"target": u, "pos": u.global_position, "origin": a}))
			w.fx(FX, {"k": "q_hit", "c": c.net_id, "u": u.net_id, "p": u.global_position, "dir": dir, "sweet": true})
		for id in pend:
			var u = pend[id]
			if sweet_ids.has(id) or hit.has(id) or not is_instance_valid(u) or u.dead or not u.targetable():
				continue
			shaft.call(u, a)
	var steps := maxi(int(ceil(dur / 0.016)), 1)
	check.call()
	for k in range(1, steps):
		w.schedule(minf(0.016 * k, dur), check)
	w.schedule(dur + 0.02, finish)
	w.schedule(dur, func() -> void:
		if is_instance_valid(c) and not c.dead and lag > 0.0:
			Effects.run([{"type": "busy", "target": "self", "duration": lag, "buffer_casts": true, "keep_orders": true}],
				Effects.sub(ctx, {"target": c})))


# ------------------------------------------------------------------ W: flat_speed ---

static func _flat_speed(e: Dictionary, ctx: Dictionary) -> void:
	var u = ctx.get("caster") if str(e.get("target", "self")) == "self" else ctx.get("target")
	if not (u is Unit) or u.dead:
		return
	var fall := Effects.num(e.get("fall"), ctx, 2.0)
	var hold := Effects.num(e.get("hold"), ctx, 3.0)
	u.set_meta("sm_fs", {"t0": u.world.time, "amount": Effects.num(e.get("amount"), ctx, 300.0),
		"to": Effects.num(e.get("to"), ctx, 100.0), "fall": fall, "hold": hold, "end": u.world.time + fall + hold + 0.05})
	u.stats_dirty = true


# ------------------------------------------------------------------ E / R: spear_throw ---

static func _throw(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	if not (c is Unit) or c.dead or c.world == null:
		return
	var w = c.world
	var dir: Vector2 = Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	if bool(e.get("cursor", false)) and c is Champion and not c.is_bot and c.cursor_pos.is_finite():
		var to: Vector2 = c.cursor_pos - c.global_position
		if to.length() > 5.0:
			dir = to.normalized()
	# bots: lead the target they picked when they started the cast (CharBot sets meta sm_r_target)
	if bool(e.get("cursor", false)) and c is Champion and c.is_bot and c.has_meta("sm_r_target"):
		var bt = w.entities.get(int(c.get_meta("sm_r_target")))
		c.remove_meta("sm_r_target")
		if bt is Unit and not bt.dead:
			var spd0 := maxf(Effects.num(e.get("speed"), ctx, 2200.0), 100.0)
			var lead: Vector2 = bt.global_position + bt.velocity * (c.global_position.distance_to(bt.global_position) / spd0)
			if lead.distance_to(c.global_position) > 5.0:
				dir = (lead - c.global_position).normalized()
	if w.test_aim is Vector2 and w.test_aim.is_finite() and bool(e.get("cursor", false)):
		var to2: Vector2 = w.test_aim - c.global_position
		if to2.length() > 5.0:
			dir = to2.normalized()
	c.face(c.global_position + dir * 10.0)
	var speed := maxf(Effects.num(e.get("speed"), ctx, 2200.0), 100.0)
	var rng := Effects.num(e.get("range"), ctx, 1100.0)
	var width := Effects.num(e.get("width"), ctx, 70.0)
	var lag := Effects.num(e.get("end_lag"), ctx, 0.0)
	var hold := bool(e.get("hold", true))
	var cid := int(c.net_id)
	var pid := randi()
	var c2 := Effects.sub(ctx, {"dir": dir, "range": rng})
	var proj := {"type": "projectile", "speed": speed, "range": rng, "radius": width * 0.5, "look": str(e.get("look", "sm_spear")),
		"through_walls": true, "plain": true, "pierce": e.get("pierce", false), "affects": "enemies",
		"on_hit": e.get("effects", []),
		"on_end": [{"type": "spearmint_vfx", "fx": str(e.get("end_fx", "spear_end")), "at": "pos", "pid": pid}] + Array(e.get("end_effects", []))}
	if hold:
		Effects.run([{"type": "busy", "target": "self", "id": "sm_throw", "duration": rng / speed + 0.1, "keep_orders": false}],
			Effects.sub(c2, {"target": c}))
		thrown_pose(c, rng / speed + 0.5)
	Effects.run([proj], c2)
	w.fx(FX, {"k": str(e.get("fx", "throw")), "c": cid, "p": c.global_position, "dir": dir, "len": rng, "w": width,
		"spd": speed, "pid": pid, "always": bool(e.get("always", false))})
	if bool(e.get("global_sound", false)):
		w.fx(FX, {"k": "r_sound", "c": cid, "always": true})
	if lag > 0.0 and not hold:
		Effects.run([{"type": "busy", "target": "self", "duration": lag}], Effects.sub(c2, {"target": c}))


## Ends the caster's in-flight hold (the spear hit or stopped): busy only for `end_lag` more.
static func end_hold(c: Unit, lag: float) -> void:
	if not is_instance_valid(c) or c.dead:
		return
	c.remove_status_id("sm_throw")
	if lag > 0.0:
		Effects.run([{"type": "busy", "target": "self", "id": "sm_throw", "duration": lag, "buffer_casts": true}],
			{"caster": c, "target": c, "team": c.team, "char": CHAR})
	thrown_pose(c, 0.35)     # the reel-in (spearmint_fx "reel")


## Empty-handed sprite set ("idle@thrown") while his spear is out on its rope: a hidden buff for `time` seconds.
static func thrown_pose(c: Unit, time: float) -> void:
	c.remove_status_id("sm_thrown")
	c.add_status({"type": "buff", "id": "sm_thrown", "time": time, "add": {}, "mult": {}, "hidden": true,
		"anim_set": "thrown"}, c, "sm_thrown")


# ------------------------------------------------------------------ E: rope_pull ---

static func _pull(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if not (c is Unit and t is Unit) or c.dead or t.dead or t.is_structure:
		return
	var w = c.world
	var delay := Effects.num(e.get("delay"), ctx, 0.3)
	var dist := Effects.num(e.get("distance"), ctx, 500.0)
	var dur := maxf(Effects.num(e.get("duration"), ctx, 0.35), 0.05)
	var stun := Effects.num(e.get("stun"), ctx, 0.2)
	var lag := Effects.num(e.get("end_lag"), ctx, 0.1)
	# The caster stays rooted while the target is impaled, then can move a moment after the yank starts.
	c.remove_status_id("sm_throw")
	Effects.run([{"type": "busy", "target": "self", "id": "sm_throw", "duration": delay + lag, "buffer_casts": true}],
		Effects.sub(ctx, {"target": c}))
	# empty-handed until the impale/pull ropes have faded (spearmint_fx "impale" lasts delay + 0.5, "pull" dur + 0.15)
	thrown_pose(c, delay + dur + 0.2)
	# the spear's own end (on_end after this hit) must not start a reel-in rope or cut that pose short
	c.set_meta("sm_impaled_until", w.time + 0.2)
	w.fx(FX, {"k": "e_impale", "c": c.net_id, "u": t.net_id, "p": t.global_position, "dur": delay})
	w.schedule(delay, func() -> void:
		if not is_instance_valid(c) or not is_instance_valid(t) or t.dead:
			if is_instance_valid(c):
				w.fx(FX, {"k": "e_snap", "c": c.net_id, "p": c.global_position})
			return
		var to: Vector2 = c.global_position - t.global_position
		var d := to.normalized() if to.length() > 1.0 else Vector2.from_angle(c.face_angle + PI)
		var before = t.forced
		t.knockback(d * dist, dur, false, c, str(ctx.get("src_slot", "e")))
		var pulled: bool = t.forced != null and not is_same(t.forced, before)
		if pulled and bool(e.get("over_walls", true)):
			# the rope yanks him over terrain too (the spear flies over walls); whoever lands in a wall is set on open ground
			t.forced["phase"] = true
			w.schedule(dur + 0.05, func() -> void:
				if is_instance_valid(t) and not t.dead and w.map.blocked_at(t.global_position, t.pathing_radius()):
					t.global_position = w.map.nearest_open(t.global_position))
		w.fx(FX, {"k": "e_pull", "c": c.net_id, "u": t.net_id, "p": t.global_position, "to": t.global_position + d * dist,
			"dur": dur, "ok": pulled})
		if pulled:
			Effects._cc_event("pull", t, ctx)
		w.schedule(dur, func() -> void:
			if is_instance_valid(t) and not t.dead and stun > 0.0:
				Effects.run([{"type": "stun", "duration": stun}], Effects.sub(ctx, {"target": t, "pos": t.global_position}))
				w.fx(FX, {"k": "e_land", "c": c.net_id if is_instance_valid(c) else 0, "u": t.net_id, "p": t.global_position})))


# --------------------------------------------------------------------- vfx ---

## {"type": "spearmint_vfx", "fx": "w_whirl", "at": "self", ...}: sends one SpearmintFx effect to every client.
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	if w == null:
		return
	var c = ctx.get("caster")
	if str(e.get("fx", "")) == "spear_end" and is_instance_valid(c) and c is Unit \
			and float(c.get_meta("sm_impaled_until", -1.0)) >= w.time:
		return
	var at := str(e.get("at", "self"))
	var p := Effects._pos(at, ctx)
	var d := {"k": str(e.get("fx", "")), "p": p, "dir": ctx.get("dir", Vector2.RIGHT)}
	if is_instance_valid(c) and c is Unit:
		d.c = c.net_id
		d.from = c.global_position
	var t = ctx.get("target")
	if is_instance_valid(t) and t is Unit:
		d.u = t.net_id
	for k in ["r", "dur", "len", "w", "n", "pid", "lag"]:
		if e.has(k):
			d[k] = Effects.num(e[k], ctx, 0.0)
	if bool(e.get("always", false)):
		d.always = true
	# A thrown spear stopped: the caster may act again after its end lag (only "spear_end" carries that).
	if str(e.get("fx", "")) in ["spear_end", "r_end"] and is_instance_valid(c) and c is Unit:
		if not (is_instance_valid(t) and t is Unit and str(e.get("fx", "")) == "spear_end"):
			end_hold(c, Effects.num(e.get("lag", 0.0), ctx, 0.0))
	w.fx(FX, d)
