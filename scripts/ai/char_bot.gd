class_name CharBot
extends RefCounted
## Per-character bot play for abilities the general bot AI (BotBrain) can't read from their effects:
## summons, channels, charges, blocks, stealth, jumps, beams, marks and recasts made by character kits.
## Registered like a kit (last in Kits._kits): for characters listed in ROUTINES it wraps the champion's
## "tick" hook and, while the champion is a bot, casts those abilities at sensible moments. It never
## moves the bot or changes its decisions - BotBrain still does all of that; this only reads its mode and
## focus. Brick bots are left alone (they play randomly on purpose).

const THINK := 0.2
const ROUTINES := ["ava", "darkrai", "leg", "lilly", "null", "shadowsniper", "wynn", "scion", "sniff", "hackan", "pokemage", "spearmint", "scuba"]

static var _state := {}   # champion net_id -> {t, hp: [[time, hp]...], ...}


static func register() -> void:
	pass


static func install(ch: Champion) -> void:
	if not ch.char_id in ROUTINES:
		return
	var prev = ch.hooks.get("tick")
	ch.hooks["tick"] = func(c: Champion, delta: float) -> void:
		if prev is Callable:
			prev.call(c, delta)
		if c.is_bot:
			tick(c, delta)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


static func tick(ch: Champion, delta: float) -> void:
	if ch.dead or ch.world == null or not ch.world.started or ch.bot_difficulty == "brick":
		return
	var s: Dictionary = _state.get(ch.net_id, {})
	if s.is_empty():
		s = {"t": randf() * THINK, "hp": []}
		_state[ch.net_id] = s
	# Recent health (to notice burst damage).
	var now: float = ch.world.time
	var hist: Array = s.hp
	hist.append([now, ch.hp + ch.shield])
	while hist.size() > 1 and float(hist[0][0]) < now - 1.5:
		hist.pop_front()
	s.t = float(s.t) - delta
	if ch.char_id == "spearmint" and ch.charging != null:
		_spearmint_release(ch, s)   # his E is held: let go as soon as the range reaches the target
	if s.t > 0.0 or ch.casting != null or ch.forced != null:
		return
	s.t = THINK
	match ch.char_id:
		"ava": _ava(ch, s)
		"darkrai": _darkrai(ch, s)
		"leg": _leg(ch, s)
		"lilly": _lilly(ch, s)
		"null": _null(ch, s)
		"shadowsniper": _shadowsniper(ch, s)
		"wynn": _wynn(ch, s)
		"hackan": _hackan(ch, s)
		"spearmint": _spearmint(ch, s)
		"scuba": _scuba(ch, s)
		"scion": _sion(ch, s)
		"sniff": _sniff(ch, s)
		"pokemage": _pokemage(ch, s)


# ---------------------------------------------------------------- helpers ---

static func mode(ch: Champion) -> String:
	return ch.brain.mode if ch.brain != null else "lane"


static func focus(ch: Champion) -> Champion:
	var f = ch.brain.focus if ch.brain != null else null
	if f == null or not is_instance_valid(f):
		return null
	return f if f is Champion and not f.dead and ch.valid_target(f) else null


static func fighting(ch: Champion) -> bool:
	return mode(ch) in ["fight", "trade"]


## Visible, targetable enemy champions within `r`, closest first.
static func foes(ch: Champion, r: float) -> Array:
	var out: Array = []
	for c in ch.world.champions.values():
		if c.team != ch.team and not c.dead and ch.valid_target(c) and c.global_position.distance_to(ch.global_position) <= r:
			out.append(c)
	out.sort_custom(func(a, b): return a.global_position.distance_to(ch.global_position) < b.global_position.distance_to(ch.global_position))
	return out


static func allies(ch: Champion, r: float, with_self := false) -> Array:
	var out: Array = []
	for c in ch.world.champions.values():
		if c.team == ch.team and not c.dead and (with_self or c != ch) and c.global_position.distance_to(ch.global_position) <= r:
			out.append(c)
	return out


static func minions_near(ch: Champion, p: Vector2, r: float) -> int:
	var n := 0
	for u in ch.world.units:
		if u is Minion and u.team != ch.team and not u.dead and u.global_position.distance_to(p) <= r:
			n += 1
	return n


## Health (with shield) lost in the last `window` seconds.
static func lost(s: Dictionary, window: float, now: float) -> float:
	var hist: Array = s.hp
	if hist.is_empty():
		return 0.0
	var best := 0.0
	var cur: float = hist[-1][1]
	for h in hist:
		if float(h[0]) >= now - window:
			best = maxf(best, float(h[1]) - cur)
	return best


static func ready(ch: Champion, slot: String) -> bool:
	return int(ch.ranks.get(slot, 0)) > 0 and float(ch.cooldowns.get(slot, 0.0)) <= 0.0


static func recast_up(ch: Champion, slot: String) -> bool:
	return float(ch.recast_left.get(slot, 0.0)) > 0.0


## Where `t` will be in `dt` seconds (straight-line guess).
static func lead(t: Unit, dt: float) -> Vector2:
	return t.global_position + t.velocity * dt


## Casts a slot a kit's "bot_gate" keeps away from the generic bot logic (the routine knows better).
static func cast_gated(ch: Champion, slot: String, aim: Vector2, tid: int, aim2 := Vector2.INF) -> bool:
	var was: bool = ch.disabled_slots.has(slot)
	ch.disabled_slots.erase(slot)
	var ok: bool = ch.cast(slot, aim, tid, false, aim2)
	if was:
		ch.disabled_slots[slot] = true
	return ok


static func low(c: Unit, frac: float) -> bool:
	return c.hp + c.shield < c.stats.max_hp * frac


# ------------------------------------------------------------- characters ---

## Ava: Jürgen (Q) on the fight or the wave, greatshield (W) against burst and its empowered recast,
## scarabs (R) when she commits.
static func _ava(ch: Champion, s: Dictionary) -> void:
	var now: float = ch.world.time
	var f := focus(ch)
	var near := foes(ch, 700.0)
	# W: block burst; recast once the block has done its job and someone is in reach for the empowered hit.
	if recast_up(ch, "w"):
		var since: float = now - float(s.get("w_at", now))
		var t = near[0] if not near.is_empty() else null
		if since >= 1.0 and (since >= 2.6 or (t != null and t.global_position.distance_to(ch.global_position) <= ch.attack_reach(t) + 40.0 and lost(s, 0.6, now) < ch.stats.max_hp * 0.04)):
			ch.cast("w", t.global_position if t != null else ch.global_position, t.net_id if t != null else 0)
		return
	if ready(ch, "w") and not near.is_empty() and (lost(s, 1.0, now) > ch.stats.max_hp * 0.12 or (fighting(ch) and low(ch, 0.6))):
		if ch.cast("w", ch.global_position, 0):
			s.w_at = now
			return
	# R: scarabs when committing to a fight, or when two enemies are on her.
	if ready(ch, "r") and ((fighting(ch) and f != null and f.global_position.distance_to(ch.global_position) < 550.0) or foes(ch, 600.0).size() >= 2):
		if ch.cast("r", ch.global_position, 0):
			return
	# Q: Jürgen onto the champion she fights, otherwise onto a big wave; recast moves him onto the target.
	var q_spot := Vector2.INF
	if f != null and f.global_position.distance_to(ch.global_position) < 600.0:
		q_spot = lead(f, 0.6)
	elif mode(ch) == "lane" and foes(ch, 1200.0).is_empty():
		var best := 0
		for u in ch.world.units:
			if u is Minion and u.team != ch.team and not u.dead and u.global_position.distance_to(ch.global_position) < 540.0:
				var n := minions_near(ch, u.global_position, 250.0)
				if n > best:
					best = n
					q_spot = u.global_position
		if best < 4:
			q_spot = Vector2.INF
	if q_spot.is_finite():
		if recast_up(ch, "q"):
			var j = s.get("jurgen_at", Vector2.INF)
			if j is Vector2 and j.is_finite() and j.distance_to(q_spot) > 350.0:
				if ch.cast("q", q_spot, 0):
					s.jurgen_at = q_spot
		elif ready(ch, "q") and ch.cast("q", q_spot, 0):
			s.jurgen_at = q_spot


## Darkrai: Dark Void (E) on the target, Dream Eater (R) onto drowsy/sleeping champions from afar,
## Shadow Travel (W) to escape.
static func _darkrai(ch: Champion, s: Dictionary) -> void:
	var f := focus(ch)
	# R: any drowsy or sleeping enemy champion in range.
	if ready(ch, "r") and not low(ch, 0.45):
		for e in foes(ch, 2400.0):
			if not (e.has_status("sleep") or e.has_status("drowsy")):
				continue
			# Don't land alone in their team: only if the target is low or barely guarded.
			var guards := 0
			for g in ch.world.champions.values():
				if g.team == e.team and g != e and not g.dead and g.global_position.distance_to(e.global_position) < 800.0:
					guards += 1
			var mates := 0
			for a2 in allies(ch, 99999.0):
				if a2.global_position.distance_to(e.global_position) < 900.0:
					mates += 1
			if low(e, 0.45) or guards <= mates:
				if ch.cast("r", e.global_position, e.net_id):
					return
	# E: on the champion he fights (or the closest one diving him).
	if ready(ch, "e"):
		var t = f if f != null else null
		var near := foes(ch, 750.0)
		if t == null and not near.is_empty() and (fighting(ch) or mode(ch) == "retreat"):
			t = near[0]
		if t != null and t.global_position.distance_to(ch.global_position) < 750.0:
			if ch.cast("e", lead(t, 0.9), 0):
				return
	# W: glide away when running for his life.
	var now: float = ch.world.time
	if ready(ch, "w") and not foes(ch, 700.0).is_empty() and (mode(ch) == "retreat" and low(ch, 0.5) or lost(s, 1.0, now) > ch.stats.max_hp * 0.25):
		ch.cast("w", ch.global_position, 0)


## The leg: Walk (Q) into the target or away from danger, Jump (W) onto a low enemy far away, White
## Beam (R) once the aura is high.
static func _leg(ch: Champion, s: Dictionary) -> void:
	var f := focus(ch)
	var aura := float(ch.counters.get("leg_aura", 0.0))
	if ready(ch, "r") and aura > 80.0 and f != null:
		var length := 0.075 * float(ch.counters.get("leg_stat_sum", 0.0))
		if f.global_position.distance_to(ch.global_position) < length * 0.7:
			if ch.cast("r", f.global_position, 0):
				return
	var q_range := 400.0 + 4.0 * aura
	if ready(ch, "q"):
		if f != null and fighting(ch) and f.global_position.distance_to(ch.global_position) < q_range - 60.0:
			if ch.cast("q", lead(f, 0.2), 0):
				return
		if mode(ch) == "retreat" and not foes(ch, 500.0).is_empty():
			var home: Vector2 = ch.world.map.spawn_point(ch.team)
			if ch.cast("q", ch.global_position + ch.global_position.direction_to(home) * q_range, 0):
				return
	# W: jump on a low-health enemy champion that is far away (the kit lands it on the nearest enemy).
	if ready(ch, "w") and not low(ch, 0.6) and foes(ch, 1200.0).is_empty():
		for e in foes(ch, 6000.0):
			if low(e, 0.4) and e.global_position.distance_to(ch.global_position) > 1500.0:
				ch.cast("w", ch.global_position, 0)
				return


## Lilly (her cards are already played by LillyKit): Reanimate (R) on an enemy champion she can finish,
## or on an ally about to die.
static func _lilly(ch: Champion, s: Dictionary) -> void:
	if not ready(ch, "r") or recast_up(ch, "r"):
		return
	for a in allies(ch, 650.0):
		if low(a, 0.22) and not foes(ch, 900.0).is_empty():
			if ch.cast("r", a.global_position, a.net_id):
				return
	var f := focus(ch)
	if f != null and fighting(ch) and low(f, 0.55) and f.global_position.distance_to(ch.global_position) < 650.0:
		ch.cast("r", f.global_position, f.net_id)


## Null: Select (E) on the champion he trades with, or on a big monster.
static func _null(ch: Champion, s: Dictionary) -> void:
	if not ready(ch, "e"):
		return
	var t = ch.attack_target
	if t == null or not is_instance_valid(t) or not (t is Unit) or t.dead or t.team == ch.team:
		return
	var worth: bool = (t is Champion and fighting(ch)) or (t is Monster and (t.large or t.epic) and t.hp > 800.0)
	if worth and t.global_position.distance_to(ch.global_position) < 600.0:
		ch.cast("e", t.global_position, t.net_id)


## XxTheRealShadowSniperKing2(FirstWasTaken)xX: crescent (W) on the target and its recast, the hunt (E)
## out of combat, stealth (R) to finish or to escape.
static func _shadowsniper(ch: Champion, s: Dictionary) -> void:
	var f := focus(ch)
	# Q: dash through the champion he fights (or after a fleeing low-health one).
	if ready(ch, "q") and f != null and f.global_position.distance_to(ch.global_position) < 425.0 \
			and (fighting(ch) or low(f, 0.35)):
		if ch.cast("q", f.global_position, f.net_id):
			return
	if recast_up(ch, "w") and f != null and f.global_position.distance_to(ch.global_position) < 880.0:
		if ch.cast("w", lead(f, 0.6), 0):
			return
	if ready(ch, "w") and f != null and fighting(ch):
		var d := f.global_position.distance_to(ch.global_position)
		if d < 520.0:
			if ch.cast("w", lead(f, 0.35), 0):
				return
	if ready(ch, "r"):
		if f != null and fighting(ch) and low(f, 0.6) and f.global_position.distance_to(ch.global_position) < 700.0:
			if ch.cast("r", ch.global_position, 0):
				return
		if mode(ch) == "retreat" and low(ch, 0.35) and not foes(ch, 700.0).is_empty():
			if ch.cast("r", ch.global_position, 0):
				return
	# E: the hunt only when it would mark someone (an enemy champion in range below the rank's threshold).
	if ready(ch, "e") and not ch.in_combat() and not low(ch, 0.5):
		var rank := clampi(int(ch.ranks.get("e", 1)), 1, 5)
		var rng: float = [4000.0, 5750.0, 7500.0, 9250.0, 11000.0][rank - 1]
		var cut: float = [0.3, 0.425, 0.55, 0.675, 0.8][rank - 1]
		for c in ch.world.champions.values():
			if c.team != ch.team and not c.dead and c.global_position.distance_to(ch.global_position) <= rng and c.hp < c.stats.max_hp * cut:
				ch.cast("e", ch.global_position, 0)
				return


## Wynn: Calm (W) while she or allies around her are hurt in a fight, stopped once it's over; Pacify (R)
## on the champion she fights or on one diving an ally.
static func _wynn(ch: Champion, s: Dictionary) -> void:
	var near := foes(ch, 650.0)
	var hurt := allies(ch, 500.0, true).filter(func(a): return low(a, 0.75))
	if recast_up(ch, "w"):
		# Stop Calm when nobody needs it any more or mana runs low.
		if (near.is_empty() and hurt.is_empty()) or ch.mana < ch.stats.max_mana * 0.15:
			ch.cast("w", ch.global_position, 0)
		return
	if ready(ch, "r"):
		var f := focus(ch)
		var t = f if f != null and f.global_position.distance_to(ch.global_position) < 550.0 and fighting(ch) else null
		if t == null:
			for e in foes(ch, 550.0):
				for a in allies(ch, 900.0, true):
					if low(a, 0.45) and e.global_position.distance_to(a.global_position) < 450.0:
						t = e
		if t != null and ch.cast("r", t.global_position, t.net_id):
			return
	# W: start only where the channel's bot_stop won't end it on the next tick (same radii): an enemy champion
	# within 500, or an ally within 500 with an enemy within 700 or a hurt ally.
	var w_ok: bool = not foes(ch, 500.0).is_empty() or (not allies(ch, 500.0, false).is_empty() and (not foes(ch, 700.0).is_empty() or not allies(ch, 500.0, false).filter(func(a): return low(a, 0.7)).is_empty()))
	if ready(ch, "w") and w_ok and (not hurt.is_empty() or fighting(ch)) and ch.mana > ch.stats.max_mana * 0.3:
		if cast_gated(ch, "w", ch.global_position, 0):
			return
	# Q (two points, 0.5 s delay): only at champions. Predict where the target will be when the river arrives and put
	# the first point ~140 in front of that spot on her side, the second beyond it, so the river sweeps through it.
	if ready(ch, "q"):
		var f := focus(ch)
		var t: Champion = f if f != null and f.global_position.distance_to(ch.global_position) < 1000.0 else null
		if t == null:
			var fs := foes(ch, 950.0)
			t = fs[0] if not fs.is_empty() else null
		if t != null and not t.dead:
			var p := lead(t, 0.57)
			var dir: Vector2 = (p - ch.global_position).normalized()
			if dir == Vector2.ZERO:
				dir = Vector2.RIGHT
			var first: Vector2 = p - dir * 140.0
			if first.distance_to(ch.global_position) <= 880.0:
				cast_gated(ch, "q", first, 0, p + dir * 300.0)


## Sion: Decimating Smash (Q) at an enemy champion in front of him (bots release it after 1.25s of charge, a
## knock-up; reach then 719). Not right after E: a Q inside E's lockout would fire at once (12.8 bug).
static func _sion(ch: Champion, s: Dictionary) -> void:
	if ch.sion == null or ch.sion.form in [SionKit.ZOMBIE, SionKit.RISING] or ch.sion.action != SionKit.IDLE \
			or ch.sion.q_lock > 0.0 or ch.sion.e_lock > 0.0 or not ready(ch, "q"):
		return
	var f := focus(ch)
	var reach := float(SionKit.q_zone(1.25).reach)
	if f != null and fighting(ch) and f.global_position.distance_to(ch.global_position) < reach - 150.0:
		ch.cast("q", lead(f, 1.25 + ch.sion.q_startup()), 0)
	elif mode(ch) == "lane" and foes(ch, 1200.0).is_empty():
		for u in ch.world.units:
			if u is Minion and u.team != ch.team and not u.dead and u.global_position.distance_to(ch.global_position) < 450.0 \
					and minions_near(ch, u.global_position, 250.0) >= 4:
				ch.cast("q", u.global_position, 0)
				return


## Sion's R while it runs (called by SionKit.rush every frame for bots): steer at the nearest enemy champion
## ahead; recast (leap) once 0.5 s have passed if that champion is within the leap's reach or got behind him,
## or after 3 s with nobody ahead, so a bot never runs the whole 8 s into nothing.
static func sion_rush(ch: Champion) -> void:
	var k := ch.sion
	var t := ch.world.nearest_enemy(ch.global_position, ch.team, 1800.0, true)
	var ahead := t != null and k.dir.dot(ch.global_position.direction_to(t.global_position)) > 0.3
	if ahead:
		k.steer_to(t.global_position)
	if k.elapsed < SionKit.R_RECAST:
		return
	if t != null and not ahead and ch.global_position.distance_to(t.global_position) < 700.0:
		k.recast_r()   # it slipped past: slam where it is
	elif ahead and ch.global_position.distance_to(t.global_position) < SionKit.R_LEAP + ch.radius + t.radius \
			and absf(k.dir.angle_to(ch.global_position.direction_to(t.global_position))) > 0.35:
		k.recast_r()   # close but off the line: the leap's slam still catches it
	elif t == null and k.elapsed > 3.0:
		k.recast_r()


## Sniff: Complaints (R) when enemy champions are around him in a fight.
static func _sniff(ch: Champion, s: Dictionary) -> void:
	if not ready(ch, "r"):
		return
	var near := foes(ch, 420.0)
	if near.size() >= 2 or (near.size() == 1 and (fighting(ch) or low(near[0], 0.4))):
		ch.cast("r", ch.global_position, 0)


## Hackan: the generic logic spammed E (it costs him health) and rarely used Q, whose extra attacks only land in the
## outer half (280-560). Q and E are kept away from it (disabled_slots while he is a bot) and cast here: Q when a
## champion he is fighting is in (or walking into) the outer band, E only at a champion in reach while he can afford
## the health (or R makes it free, or the target is low).
static func _hackan(ch: Champion, s: Dictionary) -> void:
	ch.disabled_slots["q"] = true
	ch.disabled_slots["e"] = true
	var f := focus(ch)
	if f == null or not fighting(ch):
		return
	var d: float = f.global_position.distance_to(ch.global_position)
	var free: bool = ch.find_status("hackan_r").size() > 0
	if ready(ch, "q") and d >= 240.0 and d <= 560.0:
		if cast_gated(ch, "q", f.global_position, f.net_id):
			return
	if ready(ch, "e") and d <= 640.0 and (free or ch.hp > ch.stats.max_hp * 0.4 or low(f, 0.3)):
		cast_gated(ch, "e", f.global_position, f.net_id)


## Poke-Mage: R (a held beam) is a kit channel. Start it on the focused champion while fighting; stop it when the
## target is gone or far, mana runs low or he is hurt (the channel's bot_stop also checks mana/health).
static func _pokemage(ch: Champion, s: Dictionary) -> void:
	if recast_up(ch, "r"):
		var f := focus(ch)
		if f == null or f.dead or f.global_position.distance_to(ch.global_position) > 1700.0 or low(ch, 0.3):
			ch.cast("r", ch.global_position, 0)
		return
	if ready(ch, "r") and fighting(ch) and ch.mana > ch.stats.max_mana * 0.35 and not low(ch, 0.4):
		var f := focus(ch)
		if f != null and not f.dead and f.global_position.distance_to(ch.global_position) < 1300.0 and foes(ch, 450.0).is_empty():
			ch.cast("r", f.global_position, f.net_id)


## Scuba: harpoon to start a fight, Q as gap closer / stun between attacks, E once he is in melee, R on a group or a
## target worth it.
static func _scuba(ch: Champion, s: Dictionary) -> void:
	for sl in ["q", "w", "e", "r"]:
		ch.disabled_slots[sl] = true
	var f := focus(ch)
	if f == null or not fighting(ch):
		# E also softens a gank or a tower dive on the way out.
		if ready(ch, "e") and ch.mana >= 50.0 and lost(s, 1.0, ch.world.time) > ch.stats.max_hp * 0.12:
			cast_gated(ch, "e", ch.global_position, 0)
		return
	var d: float = f.global_position.distance_to(ch.global_position)
	if ready(ch, "r") and ch.mana >= 100.0 and d >= 150.0 and d <= 800.0:
		var at := lead(f, 0.5 + d / 1600.0)
		var dir: Vector2 = (at - ch.global_position).normalized()
		var n := 0
		for u in ch.world.query_line(ch.global_position, ch.global_position + dir * 1000.0, 125.0, ch.team, "enemies"):
			if u.is_champion:
				n += 1
		if n >= 2 or low(f, 0.65) or low(ch, 0.5):
			if cast_gated(ch, "r", at, f.net_id):
				return
	if ready(ch, "w") and ch.mana >= 80.0 and d >= 260.0 and d <= 690.0:
		var to := lead(f, 0.25 + d / 1800.0)
		var clear := to.distance_to(ch.global_position) <= 700.0 and ch.world.map.wall_distance(ch.global_position,
			(to - ch.global_position).normalized(), to.distance_to(ch.global_position)) == INF
		for u in ch.world.query_line(ch.global_position, to, 50.0, ch.team, "enemies"):
			if u != f and u.global_position.distance_to(ch.global_position) < d - 20.0:
				clear = false
				break
		if clear and cast_gated(ch, "w", to, f.net_id):
			return
	# (his melee reach is 125 + both radii = 255; Q's is 430). Q after an attack: it resets the timer.
	if ready(ch, "q") and ch.mana >= 30.0 and d <= 430.0 and (d > 265.0 or ch.attack_cd > 0.25):
		if cast_gated(ch, "q", ch.global_position, 0):
			return
	if ready(ch, "e") and ch.mana >= 50.0 and d <= 330.0 and (ch.attack_cd > 0.25 or lost(s, 1.0, ch.world.time) > 60.0):
		cast_gated(ch, "e", ch.global_position, 0)


## Spearmint: E is a charged throw (hold, release) and R a 2 s standing charge, neither of which the generic logic can
## read. E: at a champion he is fighting in 500-1050 (nothing between them), released once the range covers the
## distance. R: at a low champion within its range, or any champion he is fighting within 1200 who can't dodge it.
static func _spearmint(ch: Champion, s: Dictionary) -> void:
	ch.disabled_slots["e"] = true
	ch.disabled_slots["r"] = true
	var f := focus(ch)
	if f == null:
		return
	var d: float = f.global_position.distance_to(ch.global_position)
	# Q: the spearhead (the last 100 of the 400 box, plus the 300 dash) is the prize: stab from 330-700 away.
	if fighting(ch) and ready(ch, "q") and d >= 250.0 and d <= 700.0 and ch.mana >= 50.0:
		ch.disabled_slots["q"] = true
		if cast_gated(ch, "q", f.global_position, f.net_id):
			return
	if fighting(ch) and ready(ch, "e") and d >= 250.0 and d <= 1050.0 and ch.mana >= 70.0:
		var blocked := false
		for u in ch.world.query_line(ch.global_position, f.global_position, 35.0, ch.team, "enemies"):
			if u != f and u.global_position.distance_to(ch.global_position) < d - 20.0:
				blocked = true
				break
		if not blocked and cast_gated(ch, "e", f.global_position, f.net_id):
			s["e_to"] = f.net_id
			return
	var rng: float = [2000.0, 3000.0, 30000.0][clampi(int(ch.ranks.get("r", 1)), 1, 3) - 1]
	# 2 s wind-up: only worth it on a low target or one that is close and committed to the fight; the throw
	# leads the target (SpearmintKit._throw reads sm_r_target)
	if ready(ch, "r") and ch.mana >= 100.0 and d <= minf(rng, 3000.0) and (low(f, 0.25) or (fighting(ch) and d <= 700.0
			and low(f, 0.5))):
		ch.set_meta("sm_r_target", f.net_id)
		cast_gated(ch, "r", f.global_position, f.net_id)


static func _spearmint_release(ch: Champion, s: Dictionary) -> void:
	if str(ch.charging.slot) != "e":
		return
	var t = ch.world.entities.get(int(s.get("e_to", 0)))
	if not (t is Unit) or t.dead:
		ch.release_charge(ch.aim_point)
		return
	var need: float = t.global_position.distance_to(ch.global_position) + 40.0
	var reach := 500.0 + 600.0 * float(ch.charge_amount)
	if reach >= need or float(ch.charge_amount) >= 1.0:
		ch.release_charge(t.global_position)
