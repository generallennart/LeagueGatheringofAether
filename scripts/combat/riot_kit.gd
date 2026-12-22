class_name RiotKit
extends RefCounted
## Character kit (see Kits) for The Riot Warrior (characters/riotwarrior), a melee wolf hunter who tracks wounded
## enemies, runs them down and heals off them. Everything is driven by the "riot" block of his "rules":
##
##   "riot": {
##     "q": {slot, tap_time, max_hold, speed, through, effects_key}   Q - Chomp (tap = bite from range, hold = lunge)
##     "w": {slot, below, exp, cap, ms [..5], as [..5], angle, pause, ramp, as_time, active_time, active_range,
##           miss_cd, music_below}                                     W - Awoo (blood trail, speed toward/against marks)
##     "e": {slot, status, auto, radius, fear, slow}                  E - Rawr! (fear + slow when it ends)
##     "r": {slot, hits, interval, suppress}                          R - I know where you live (blink + 5 hits)
##   }
##
## Effect types it adds:
##   riot_e_start / riot_e_pop   E starts (status + timer) / ends (fear + slow around him)
##   riot_howl                   W active: marks the closest enemy champion within range (or shortens the cooldown)
##   riot_pounce {hit_effects}   R: blink behind the target, suppress it, `hit_effects` run `hits` times
##   riot_vfx {fx, at, ...}      one RiotFx effect (scripts/vfx/riot_fx.gd)
##
## Hooks (only when "rules" has "riot"): tick, item_stats (W speeds), cast_slot + command (Q press / release),
## dealt (W attack speed), incoming_status (the Q lunge can't be knocked off its path).
## Counters for tooltips and tests: rw_ms (W move speed bonus), rw_as (W attack speed bonus), rw_q (Q phase 0-4),
## rw_marks (marked enemy champions), rw_e (1 while E is up).

const STATE := "rw_q_state"      # meta: the Q hold (Dictionary) while it runs
const WS := "rw_w_state"         # meta: W bookkeeping
const SENT := "rw_sent"          # meta: last state sent to clients
const Q_PHASES := ["", "hold", "lunge", "latch", "through"]


static func register() -> void:
	Kits.add_effect("riot_e_start", func(e: Dictionary, ctx: Dictionary) -> void: _e_start(e, ctx))
	Kits.add_effect("riot_e_pop", func(e: Dictionary, ctx: Dictionary) -> void: _e_pop_effect(e, ctx))
	Kits.add_effect("riot_howl", func(e: Dictionary, ctx: Dictionary) -> void: _howl(e, ctx))
	Kits.add_effect("riot_pounce", func(e: Dictionary, ctx: Dictionary) -> void: _pounce(e, ctx))
	Kits.add_effect("riot_vfx", func(e: Dictionary, ctx: Dictionary) -> void: vfx(e, ctx))
	Kits.add_fx("rwfx", func(w: World, d: Dictionary) -> void: RiotFx.play(w, d))
	Kits.add_fx("rw_state", func(w: World, d: Dictionary) -> void: RiotFx.state(w, d))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary) or not (r.get("riot") is Dictionary):
		return
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void: _tick(c, delta)
	ch.hooks["item_stats"] = func(c: Champion, st: Dictionary, _mult: Dictionary, _res: Dictionary) -> void: _stats(c, st)
	ch.hooks["cast_slot"] = func(c: Champion, slot: String, aim: Vector2, tid: int) -> int: return _cast_slot(c, slot, aim, tid)
	ch.hooks["command"] = func(c: Champion, cmd: String, args: Array) -> bool: return _command(c, cmd, args)
	ch.hooks["dealt"] = func(c: Champion, victim: Unit, dealt: float, dtype: String, hit: Dictionary) -> void: _dealt(c, victim, dealt, dtype, hit)
	ch.hooks["incoming_status"] = func(c: Champion, s: Dictionary, src) -> bool: return _incoming(c, s, src)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func rules(ch: Unit) -> Dictionary:
	var r = ch.def.get("rules", {})
	if r is Dictionary and r.get("riot") is Dictionary:
		return r.riot
	return {}


static func _part(ch: Unit, key: String) -> Dictionary:
	var p = rules(ch).get(key)
	return p if p is Dictionary else {}


static func _rank(ch: Champion, slot: String) -> int:
	return int(ch.ranks.get(slot, 0))


## A per-rank list (or a number) at `rank` (1-based).
static func _at(v, rank: int, def: float) -> float:
	if v is Array and not v.is_empty():
		return float(v[clampi(rank - 1, 0, v.size() - 1)])
	if v is float or v is int:
		return float(v)
	return def


static func _log(ch: Champion, msg: String) -> void:
	if Game.debug_log:
		print("[riot] t=%.2f %s %s" % [ch.world.time, ch.display_name, msg])


# ------------------------------------------------------------------- tick ---

static func _tick(ch: Champion, delta: float) -> void:
	if ch.world == null:
		return
	if ch.dead:
		if ch.has_meta(STATE):
			_q_end(ch, "death")
		_e_clear(ch)
	else:
		_tick_q(ch, delta)
		_tick_e(ch)
	_tick_w(ch, delta)
	_send_state(ch)


# ---------------------------------------------------------------------- Q ---
# Phases: hold (key down, he crouches; a release before tap_time bites from range), lunge (homing dash to the
# target, following its dashes), latch (key still held after the bite: he rides along with the target), through
# (released or max hold: a short dash to the target's far side).

static func _cast_slot(ch: Champion, slot: String, aim: Vector2, tid: int) -> int:
	var qr := _part(ch, "q")
	if ch.has_meta(STATE):
		return 0   # nothing else while Chomp runs (the release is a command)
	if slot != str(qr.get("slot", "q")):
		return -1
	var ab = ch.base_ability(slot)
	if ab == null or ch.dead or _rank(ch, slot) <= 0 or ch.disabled_slots.has(slot):
		return 0
	if float(ch.cooldowns.get(slot, 0.0)) > 0.0 or ch.charging != null or ch.casting != null:
		return 0
	# Castable while rooted (a root isn't checked by can_cast), never while stunned, silenced, suppressed...
	if not ch.can_cast(true):
		return 0
	var t = ch._cast_target(ab, aim, tid)
	if not (t is Unit) or t.dead or t.team == ch.team:
		return 0
	var ctx: Dictionary = ch._make_ctx(ab, aim, tid)
	if ctx.is_empty():
		return -1   # out of range: the engine walks him into range and asks again
	var cost := ch.ability_cost(ab, ctx)
	if ch.mana < cost:
		return 0
	ch.mana -= cost
	ctx.cost_paid = cost
	var cd := ch.ability_cooldown(ab, ctx)
	ch.cooldowns[slot] = cd
	ch.cd_total[slot] = maxf(cd, 0.01)
	ch._cancel_recall()
	ch.cancel_attack_windup(true)
	ch.recovery_lock = 0.0
	ch.face(t.global_position)
	ch.world.note_cast(ch, slot, false, "", ctx, 0.0)
	ch.world.combat_reveal(ch, t)
	# A bot (or a cast that had to walk into range first, after the key was let go) decides its release itself.
	var released := bool(ch.get_meta("rw_q_released", false))
	ch.remove_meta("rw_q_released")
	var s := {"phase": "hold", "t0": ch.world.time, "target": t, "ctx": ctx, "ab": ab, "released": released,
		"bitten": false, "extra": 0.0, "lunge_t": 0.0}
	if ch.is_bot:
		s.bot_release = ch.world.time + (float(qr.get("max_hold", 0.8)) if t.is_champion and t.hp < t.stats.max_hp * 0.35 else 0.3)
	ch.set_meta(STATE, s)
	ch.set_meta("rw_q_down", true)
	ch.counters["rw_q"] = 1.0
	Effects.run([{"type": "busy", "target": "self", "id": "rw_q_busy", "duration": float(qr.get("max_hold", 0.8)) + 1.5, "keep_orders": false}], ctx)
	ch.play_clip("q_hold", 0.0, true)
	ch.world.fx("rwfx", {"k": "q_hold", "c": ch.net_id, "u": t.net_id, "p": ch.global_position})
	ch.trigger("cast", ch, t.global_position, {"cast_slot": slot, "amount": cost})
	_log(ch, "Q pressed on %s (%.0f away)" % [t.display_name, ch.global_position.distance_to(t.global_position)])
	return 1


static func _command(ch: Champion, cmd: String, args: Array) -> bool:
	if cmd == "slot_release" and args.size() >= 1 and str(args[0]) == str(_part(ch, "q").get("slot", "q")):
		if ch.has_meta(STATE):
			var s: Dictionary = ch.get_meta(STATE)
			if not bool(s.released):
				s.released = true
				s.release_t = ch.world.time
				_log(ch, "Q released after %.2fs (%s)" % [ch.world.time - float(s.t0), str(s.phase)])
		else:
			# Released while still walking into range: the cast becomes a tap when it starts.
			ch.set_meta("rw_q_released", true)
		return true
	return false


static func _tick_q(ch: Champion, delta: float) -> void:
	if not ch.has_meta(STATE):
		return
	var s: Dictionary = ch.get_meta(STATE)
	var qr := _part(ch, "q")
	var now: float = ch.world.time
	var t = s.target
	if not (is_instance_valid(t) and t is Unit) or t.dead or not t.targetable():
		_q_end(ch, "target lost")
		return
	if s.has("bot_release") and now >= float(s.bot_release) and not bool(s.released):
		s.released = true
		s.release_t = now
	var held := now - float(s.t0)
	var tap := float(qr.get("tap_time", 0.18))
	# The target dashing extends the hold so he can follow it.
	if t.forced != null and t.forced.get("dash", false):
		s.extra = float(s.extra) + delta
	var max_hold := float(qr.get("max_hold", 0.8)) + float(s.extra)
	match str(s.phase):
		"hold":
			if bool(s.released) and held < tap + 0.0001:
				_bite(ch, s, "tap")
				_q_end(ch, "tap")
				return
			if held >= tap:
				# A hold only moves him when he can: not while rooted, stunned or otherwise stopped.
				if _can_lunge(ch):
					_start_lunge(ch, s)
				elif bool(s.released) or held >= max_hold:
					# Never got to lunge (rooted / stunned the whole hold): it bites from where he stands.
					if ch.global_position.distance_to(t.global_position) <= float(s.ctx.range) + 60.0 and not ch.has_status("stun"):
						_bite(ch, s, "tap")
					_q_end(ch, "held in place")
					return
		"lunge":
			s.lunge_t = float(s.lunge_t) + delta
			var to: Vector2 = t.global_position - ch.global_position
			var reach: float = ch.radius + t.radius + 8.0
			var spd := float(qr.get("speed", 1700.0))
			if t.forced != null:
				spd = maxf(spd, Vector2(t.forced.vel).length() * 1.15)
			if to.length() <= reach + spd * delta:
				ch.global_position = t.global_position - to.normalized() * reach
				_bite(ch, s, "lunge")
				if bool(s.released):
					_q_end(ch, "bite")
					return
				s.phase = "latch"
				s.offset = -to.normalized() * reach
				ch.counters["rw_q"] = 3.0
				_force(ch, Vector2.ZERO, 0.2)
				return
			if float(s.lunge_t) > 2.5:
				_q_end(ch, "lunge timeout")
				return
			_force(ch, to.normalized() * spd, 0.2)
			ch.face(t.global_position)
		"latch":
			# Rides along with the target while the key stays down.
			ch.global_position = t.global_position + Vector2(s.offset)
			_force(ch, Vector2.ZERO, 0.2)
			if bool(s.released) or held >= max_hold:
				_start_through(ch, s)
		"through":
			if ch.forced == null:
				_q_end(ch, "landed")


static func _can_lunge(ch: Champion) -> bool:
	return not ch.has_status("root") and not ch.has_status("stun") and not ch.has_status("pin") and not ch.has_status("stasis") \
		and not ch.has_status("sleep") and not ch.has_status("knockup") and ch.forced == null


## A kit-driven dash: `forced` with a velocity the tick updates every frame (flies over walls, lands on open ground).
static func _force(ch: Champion, vel: Vector2, time: float) -> void:
	ch.forced = {"vel": vel, "time": time, "dash": true, "e": {"phase_terrain": true}, "ctx": {"src_slot": "q", "caster": ch}, "hit": {}}
	ch.path = PackedVector2Array()


static func _start_lunge(ch: Champion, s: Dictionary) -> void:
	s.phase = "lunge"
	ch.counters["rw_q"] = 2.0
	ch.cancel_attack_windup(true)
	ch.play_clip("q_lunge", 0.0, true)
	var t: Unit = s.target
	ch.world.fx("rwfx", {"k": "q_lunge", "c": ch.net_id, "u": t.net_id, "p": ch.global_position, "to": t.global_position})
	ch.trigger("dash", ch, t.global_position)
	_log(ch, "Q lunges")


static func _start_through(ch: Champion, s: Dictionary) -> void:
	var qr := _part(ch, "q")
	var t: Unit = s.target
	var dir: Vector2 = (t.global_position - ch.global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.from_angle(ch.face_angle)
	var land: Vector2 = t.global_position + dir * (t.radius + ch.radius + float(qr.get("through", 40.0)))
	var dist := ch.global_position.distance_to(land)
	var spd := float(qr.get("speed", 1700.0))
	s.phase = "through"
	ch.counters["rw_q"] = 4.0
	ch.forced = {"vel": dir * spd, "time": dist / spd, "dash": true, "e": {"phase_terrain": true}, "ctx": {"src_slot": "q", "caster": ch}, "hit": {}}
	ch.play_clip("q_through", 0.0, true)
	ch.world.fx("rwfx", {"k": "q_through", "c": ch.net_id, "u": t.net_id, "p": ch.global_position, "to": land})
	_log(ch, "Q goes through to the far side")


## The bite: runs Q's effects on the target (damage, heal, on-hit).
static func _bite(ch: Champion, s: Dictionary, how: String) -> void:
	if bool(s.bitten):
		return
	s.bitten = true
	var t: Unit = s.target
	var ctx: Dictionary = Effects.sub(s.ctx, {"target": t, "pos": t.global_position, "origin": ch.global_position,
		"dir": (t.global_position - ch.global_position).normalized()})
	ch.face(t.global_position)
	ch.play_clip("cast_q", 0.0, true)
	ch.world.fx("rwfx", {"k": "q_bite", "c": ch.net_id, "u": t.net_id, "p": t.global_position, "from": ch.global_position, "how": how})
	if how == "tap":
		var lean: Vector2 = (t.global_position - ch.global_position).normalized() * minf(ch.global_position.distance_to(t.global_position) * 0.35, 70.0)
		ch.world.fx("lunge", {"v": ch.net_id, "x": lean.x, "y": lean.y * 0.5, "at": 0.06, "r": 0.06, "h": 0.06, "b": 0.16, "q": ch.anim_seq})
	Effects.run(s.ab.get("effects", []), ctx)
	_log(ch, "Q bites (%s)" % how)


static func _q_end(ch: Champion, why: String) -> void:
	if not ch.has_meta(STATE):
		return
	var s: Dictionary = ch.get_meta(STATE)
	ch.remove_meta(STATE)
	ch.remove_meta("rw_q_down")
	ch.counters["rw_q"] = 0.0
	ch.remove_status_id("rw_q_busy")
	if ch.forced != null and str(s.phase) in ["lunge", "latch"]:
		ch.forced = null
		ch.velocity = Vector2.ZERO
		ch._settle_on_open_ground()
	ch.recovery_lock = maxf(ch.recovery_lock, 0.12)
	_log(ch, "Q ends (%s)" % why)


## While Chomp moves him, nothing knocks him off its path (stuns and other statuses still land).
static func _incoming(ch: Champion, s: Dictionary, _src) -> bool:
	if str(s.get("type", "")) == "knockback" and ch.has_meta(STATE):
		var ph := str(Dictionary(ch.get_meta(STATE)).phase)
		return not (ph in ["lunge", "latch", "through"])
	return true


# ---------------------------------------------------------------------- W ---

static func _ws(ch: Champion) -> Dictionary:
	if not ch.has_meta(WS):
		ch.set_meta(WS, {"active": {}, "as_target": null, "as_until": -1.0, "marked": {}})
	return ch.get_meta(WS)


## (2 x missing HP fraction)^exp, capped. 0 if the champion isn't marked. An active mark counts as 1 while above
## the threshold.
static func factor(ch: Champion, u: Unit) -> float:
	var wr := _part(ch, "w")
	if not (u is Champion) or u.dead or u.team == ch.team:
		return 0.0
	var below := float(wr.get("below", 0.5))
	var frac: float = clampf(1.0 - u.hp / maxf(u.stats.max_hp, 1.0), 0.0, 1.0)
	var active := float(_ws(ch).active.get(u.net_id, -1.0)) > ch.world.time
	if 1.0 - frac >= below and not active:
		return 0.0
	var f := pow(2.0 * frac, float(wr.get("exp", 1.71)))
	if active:
		f = maxf(f, 1.0)
	return minf(f, float(wr.get("cap", 2.5)))


static func _tick_w(ch: Champion, _delta: float) -> void:
	var wr := _part(ch, "w")
	if wr.is_empty():
		return
	var ws := _ws(ch)
	var now: float = ch.world.time
	var rank := _rank(ch, str(wr.get("slot", "w")))
	var marked := {}
	var ms := 0.0
	if rank > 0:
		for u in ch.world.units:
			if not (u is Champion) or u.dead or u.team == ch.team:
				continue
			var f := factor(ch, u)
			if f <= 0.0:
				continue
			var low: bool = u.hp < u.stats.max_hp * float(wr.get("music_below", 0.25))
			var act := float(ws.active.get(u.net_id, -1.0)) > now
			marked[u.net_id] = {"a": act, "m": act or low}
			# Move speed: he moves within `angle` degrees of the direction to the marked champion.
			if not ch.dead and ch.velocity.length_squared() > 100.0:
				var to: Vector2 = u.global_position - ch.global_position
				if to.length() > 1.0 and ch.velocity.normalized().dot(to.normalized()) >= cos(deg_to_rad(float(wr.get("angle", 45.0)))):
					ms = maxf(ms, _at(wr.get("ms"), rank, 0.35) * f)
	# Entering champion combat removes it for `pause` s, then it builds back up over `ramp` s.
	if ms > 0.0 and ch.in_combat():
		var since: float = now - ch.combat_start
		var ramp := float(wr.get("ramp", 3.5))
		var pause := float(wr.get("pause", 0.5))
		if since < pause + ramp:
			ms *= clampf((since - pause) / ramp, 0.0, 1.0)
	ws.marked = marked
	ch.counters["rw_marks"] = float(marked.size())
	# Attack speed: lasts as_time after the last hit on a marked champion.
	var asb := 0.0
	var at = ws.as_target
	if rank > 0 and now < float(ws.as_until) and is_instance_valid(at) and at is Unit:
		asb = _at(wr.get("as"), rank, 0.7) * factor(ch, at)
	if absf(ms - float(ch.counters.get("rw_ms", 0.0))) > 0.002 or absf(asb - float(ch.counters.get("rw_as", 0.0))) > 0.002:
		ch.counters["rw_ms"] = ms
		ch.counters["rw_as"] = asb
		ch.stats_dirty = true


static func _stats(ch: Champion, st: Dictionary) -> void:
	st.move_speed_bonus = float(st.get("move_speed_bonus", 0.0)) + float(ch.counters.get("rw_ms", 0.0))
	st.bonus_attack_speed = float(st.get("bonus_attack_speed", 0.0)) + float(ch.counters.get("rw_as", 0.0))


## Basic attacks: hitting a marked champion (re)starts the attack speed; hitting anything else ends it (that hit
## still had it).
static func _dealt(ch: Champion, victim: Unit, _dealt_amt: float, _dtype: String, hit: Dictionary) -> void:
	if not bool(hit.get("attack", false)):
		return
	var wr := _part(ch, "w")
	var ws := _ws(ch)
	if factor(ch, victim) > 0.0 and _rank(ch, str(wr.get("slot", "w"))) > 0:
		ws.as_target = victim
		ws.as_until = ch.world.time + float(wr.get("as_time", 1.25))
	else:
		ws.as_target = null
		ws.as_until = -1.0
	_tick_w(ch, 0.0)


static func _howl(e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var wr := _part(ch, "w")
	var rng := Effects.num(e.get("range", wr.get("active_range", 3500.0)), ctx, 3500.0)
	var best: Unit = null
	var bd := INF
	for u in ch.world.units:
		if not (u is Champion) or u.dead or u.team == ch.team or not u.targetable():
			continue
		var d: float = ch.global_position.distance_to(u.global_position)
		if d <= rng and d < bd:
			bd = d
			best = u
	ch.world.fx("rwfx", {"k": "w_howl", "c": ch.net_id, "p": ch.global_position, "u": best.net_id if best != null else 0, "always": true})
	if best == null:
		var slot := str(wr.get("slot", "w"))
		var cut := float(wr.get("miss_cd", 0.3))
		ch.cooldowns[slot] = float(ch.cooldowns.get(slot, 0.0)) * (1.0 - cut)
		ch.cd_total[slot] = maxf(float(ch.cooldowns[slot]), 0.01)
		_log(ch, "W finds nobody: cooldown %.1f" % float(ch.cooldowns[slot]))
		return
	_ws(ch).active[best.net_id] = ch.world.time + Effects.num(e.get("duration", wr.get("active_time", 8.0)), ctx, 8.0)
	_log(ch, "W marks %s (%.0f away)" % [best.display_name, bd])
	_tick_w(ch, 0.0)


# ---------------------------------------------------------------------- E ---

static func _e_start(_e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	if not (ch is Champion):
		return
	var er := _part(ch, "e")
	ch.set_meta("rw_e_t", ch.world.time)
	ch.counters["rw_e"] = 1.0
	ch.world.fx("rwfx", {"k": "e_start", "c": ch.net_id, "p": ch.global_position})


static func _e_pop_effect(_e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	if ch is Champion:
		e_pop(ch, null)


static func _tick_e(ch: Champion) -> void:
	if not ch.has_meta("rw_e_t"):
		return
	var er := _part(ch, "e")
	if ch.world.time - float(ch.get_meta("rw_e_t")) >= float(er.get("auto", 2.75)) - 0.0001:
		e_pop(ch, null)


## E ends: enemies within `radius` are feared and slowed (`skip`: the R target is left out).
static func e_pop(ch: Champion, skip) -> void:
	if not ch.has_meta("rw_e_t"):
		return
	var er := _part(ch, "e")
	ch.remove_meta("rw_e_t")
	ch.counters["rw_e"] = 0.0
	var ab = ch.base_ability(str(er.get("slot", "e")))
	var ctx := {"caster": ch, "team": ch.team, "origin": ch.global_position, "pos": ch.global_position, "target": ch,
		"rank": maxi(_rank(ch, str(er.get("slot", "e"))), 1), "src_slot": str(er.get("slot", "e")), "char": ch.char_id,
		"color": ch.color, "ability": ab.name if ab is Dictionary else "Rawr!", "dir": Vector2.from_angle(ch.face_angle)}
	var r := float(er.get("radius", 375.0))
	var fear := float(er.get("fear", 1.0))
	var slow := float(er.get("slow", 0.7))
	var n := 0
	for u in ch.world.query(ch.global_position, r, ch.team, "enemies", false):
		if u == skip or u == ch:
			continue
		Effects.run([{"type": "fear", "duration": fear}, {"type": "slow", "amount": slow, "duration": fear}],
			Effects.sub(ctx, {"target": u, "pos": u.global_position}))
		n += 1
	ch.play_clip("cast_e_pop", 0.0, false)
	ch.world.fx("rwfx", {"k": "e_pop", "c": ch.net_id, "p": ch.global_position, "r": r, "always": true})
	# The recast lives while the "riot_e" status does: removing it closes the recast and starts the cooldown.
	ch.remove_status_id(str(er.get("status", "riot_e")))
	_log(ch, "E fears %d enemies" % n)


static func _e_clear(ch: Champion) -> void:
	if ch.has_meta("rw_e_t"):
		ch.remove_meta("rw_e_t")
		ch.counters["rw_e"] = 0.0


# ---------------------------------------------------------------------- R ---

static func _pounce(e: Dictionary, ctx: Dictionary) -> void:
	var ch = ctx.get("caster")
	var t = ctx.get("target")
	if not (ch is Champion) or not (t is Unit) or t.dead:
		return
	var rr := _part(ch, "r")
	var from: Vector2 = ch.global_position
	var dir: Vector2 = (t.global_position - from).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.from_angle(ch.face_angle)
	var land: Vector2 = t.global_position + dir * (t.radius + ch.radius * 0.6 + 6.0)
	if ch.world.map != null and ch.world.map.blocked_at(land, ch.pathing_radius()):
		land = ch.world.map.nearest_open(land)
	ch.teleport(land)
	ch.face(t.global_position)
	ch.trigger("dash", ch, land)
	ch.world.fx("rwfx", {"k": "r_blink", "c": ch.net_id, "u": t.net_id, "p": land, "from": from, "always": true})
	# The blink is drawn as a < 0.1 s pounce: the sprite trails in from where he was.
	var back: Vector2 = from - land
	if back.length() > 1.0:
		back = back.normalized() * minf(back.length(), 120.0)
		ch.world.fx("lunge", {"v": ch.net_id, "x": back.x, "y": back.y * 0.5, "at": 0.0, "r": 0.0, "h": 0.0, "b": 0.09, "q": ch.anim_seq})
	var sup := float(rr.get("suppress", 1.5))
	Effects.run([{"type": "stun", "suppress": true, "duration": sup, "id": "riot_r_sup"}], ctx)
	Effects.run([{"type": "busy", "target": "self", "duration": sup, "id": "riot_r_busy"}], ctx)
	ch.play_clip("cast_r", 0.0, true)
	# E up: it fires the moment he lands, on everyone near but the R target.
	if ch.has_meta("rw_e_t"):
		e_pop(ch, t)
	var hits := int(rr.get("hits", 5))
	var iv := float(rr.get("interval", 0.3))
	var he = e.get("hit_effects", [])
	for i in hits:
		var k := i
		ch.world.schedule(iv * 0.5 + iv * i, func() -> void: _r_hit(ch, t, he, ctx, k))


static func _r_hit(ch: Champion, t: Unit, he, ctx: Dictionary, i: int) -> void:
	if not is_instance_valid(ch) or not is_instance_valid(t) or ch.dead or t.dead or not (he is Array):
		return
	ch.face(t.global_position)
	ch.world.fx("rwfx", {"k": "r_hit", "c": ch.net_id, "u": t.net_id, "p": t.global_position, "from": ch.global_position, "i": i, "always": true})
	Effects.run(he, Effects.sub(ctx, {"target": t, "pos": t.global_position, "i": i}))


# -------------------------------------------------------------------- vfx ---

## {"type": "riot_vfx", "fx": "p_hit", "at": "target"}: one RiotFx effect on every client.
static func vfx(e: Dictionary, ctx: Dictionary) -> void:
	var w = Game.world
	if w == null:
		return
	var c = ctx.get("caster")
	var at := str(e.get("at", "self"))
	var d := {"k": str(e.get("fx", "")), "p": Effects._pos(at, ctx), "dir": ctx.get("dir", Vector2.RIGHT)}
	if is_instance_valid(c) and c is Unit:
		d.c = c.net_id
		d.from = c.global_position
	var t = ctx.get("target")
	if is_instance_valid(t) and t is Unit:
		d.u = t.net_id
	for k in ["r", "n", "heal"]:
		if e.has(k):
			d[k] = Effects.num(e[k], ctx, 0.0)
	w.fx("rwfx", d)


## Tells every client what to draw: marked champions (and which ones hear the hunt), E up, the Q phase.
static func _send_state(ch: Champion) -> void:
	var ws := _ws(ch)
	var marks := []
	for id in ws.marked:
		var m: Dictionary = ws.marked[id]
		marks.append([int(id), 1 if bool(m.a) else 0, 1 if bool(m.m) else 0])
	marks.sort()
	var st := {"c": ch.net_id, "t": ch.team, "m": marks, "e": 1 if ch.has_meta("rw_e_t") else 0,
		"q": int(ch.counters.get("rw_q", 0.0)), "ms": snappedf(float(ch.counters.get("rw_ms", 0.0)), 0.05)}
	var last = ch.get_meta(SENT) if ch.has_meta(SENT) else {}
	var now: float = ch.world.time
	if last is Dictionary and last.get("m") == st.m and last.get("e") == st.e and last.get("q") == st.q \
			and last.get("ms") == st.ms and now - float(last.get("at", -9.0)) < 2.0:
		return
	var sent := st.duplicate()
	sent.at = now
	ch.set_meta(SENT, sent)
	st.always = true
	ch.world.fx("rw_state", st)
