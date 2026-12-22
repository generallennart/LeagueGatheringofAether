class_name PokeMageKit
extends RefCounted
## Character kit (see Kits) for Poke-Mage (characters/pokemage): a small poke mage whose staff ends in a pointing
## fist. Everything he does is a poke. Spec: CHARS/pokemage/spec.txt (designer sheet, 2026-12-18).
##
## Generic pieces (any character can use them):
##   effect "poke_touch" {"src": "q", "detonate": true}: the passive "Pokey Stick" (rules "poke_marks"). Marks the
##          target for the caster with source `src`; with `detonate` an existing mark of ANOTHER source explodes
##          instead (and no new mark is placed). Structures and wards are never marked.
##   effect "poke_push" {"distance": 500, "duration": 0.4}: a knockback straight away from the caster that is
##          carried over terrain; if it would end inside a wall the target lands on the first open spot further along
##          the push line (up to `beyond` 900 more), else on the last open spot before the wall.
##   effect "poke_beam" {"break_range": 2000, "every": 10, "damage": expr, "tower_mult": 0.5, "width": 30,
##          "link": status id}: one tick of a held beam (put it in a `channel`'s effects). Each tick: the
##          channel's target (ctx target) is revealed; if it is dead or further than `break_range` the `link`
##          status is removed from it (the channel's `hold` then ends the channel). Every `every`-th tick the
##          beam deals `damage` to the enemy unit on the line caster -> target closest to the caster (champions,
##          minions, monsters, wards, living towers x `tower_mult`); terrain and fallen structures cut the line.
##          The hit unit (not structures/wards) gets `on_hit` effects (Poke-Mage: poke_touch without detonate).
##   effect "pm_vfx" {"k": ..., ...}: a PokeMageFx event on every client (like kit_fx, fx kind "pmfx").
##
## rules "poke_marks": {"duration": 4, "pct": [0.04, 0.10], "ap_pct": 0.02, "cap": 400, "cd": [40, 10],
##                      "levels": 21, "detonators": ["q", "e"]}
##   pct and cd go evenly from level 1 to `levels`. The explosion is magic damage of pct x target max HP
##   (+ ap_pct per 100 AP), capped at `cap` against non-champions; then that target can't be marked again by this
##   caster for cd seconds. Counters for tests: pm_marks (marked units now), pm_booms (explosions so far).
##
## Fx events (kind "pmfx", drawn by PokeMageFx): mark {c, u, src, d}, unmark {c, u}, boom {c, u, p, dmg},
## beam_on {c, t}, beam_off {c}, beam_hit {c, u, p} (a damage tick), push {c, u, from, to, d}.

const FX := "pmfx"


static func register() -> void:
	Kits.add_effect("poke_touch", func(e: Dictionary, ctx: Dictionary) -> void: _touch(e, ctx))
	Kits.add_effect("poke_push", func(e: Dictionary, ctx: Dictionary) -> void: _push(e, ctx))
	Kits.add_effect("poke_beam", func(e: Dictionary, ctx: Dictionary) -> void: _beam(e, ctx))
	Kits.add_effect("pm_vfx", func(e: Dictionary, ctx: Dictionary) -> void: _vfx(e, ctx))
	Kits.add_fx(FX, func(w: World, d: Dictionary) -> void: PokeMageFx.play(w, d))
	Kits.add_look("pm_hand", func(p: Node2D, n: Node2D, lit: bool) -> void: PokeMageFx.draw_hand_projectile(p, n, lit))


static func install(ch: Champion) -> void:
	var r = ch.def.get("rules")
	if not (r is Dictionary) or not (r.get("poke_marks") is Dictionary):
		return
	var prev = ch.hooks.get("unit_died")
	ch.hooks["unit_died"] = func(c: Champion, u, killer) -> void:
		if prev is Callable and prev.is_valid():
			prev.call(c, u, killer)
		_forget(c, u)


static func scoreboard_rows(_ch: Champion) -> Array:
	return []


# ------------------------------------------------------------------ passive ---

static func _rules(c) -> Dictionary:
	if c is Champion:
		var r = c.def.get("rules")
		if r is Dictionary and r.get("poke_marks") is Dictionary:
			return r.poke_marks
	return {}


## A [level 1, level max] pair at the caster's level, or a plain number.
static func by_level(c, v, def: float, levels := 21) -> float:
	if v is Array and v.size() >= 2:
		var lv := float(c.get_level()) if c is Unit else 1.0
		var f := clampf((lv - 1.0) / maxf(float(levels) - 1.0, 1.0), 0.0, 1.0)
		return lerpf(float(v[0]), float(v[1]), f)
	if v is float or v is int:
		return float(v)
	return def


## {net_id: {src, until}} and {net_id: until} (re-mark cooldown), kept on the caster (host only).
static func _marks(c: Unit) -> Dictionary:
	if not c.has_meta("pm_marks"):
		c.set_meta("pm_marks", {})
	return c.get_meta("pm_marks")


static func _cds(c: Unit) -> Dictionary:
	if not c.has_meta("pm_cds"):
		c.set_meta("pm_cds", {})
	return c.get_meta("pm_cds")


static func _now() -> float:
	return Game.world.time if Game.world != null else 0.0


## The mark `c` has on `u` right now ("" = none).
static func mark_of(c: Unit, u: Unit) -> String:
	if c == null or u == null:
		return ""
	var m = _marks(c).get(u.net_id)
	if m == null or float(m.until) <= _now():
		return ""
	return str(m.src)


static func explosion_damage(c: Champion, u: Unit) -> float:
	var r := _rules(c)
	var lv := int(r.get("levels", 21))
	var pct := by_level(c, r.get("pct", [0.04, 0.10]), 0.04, lv) + float(r.get("ap_pct", 0.02)) * float(c.stats.get("ability_power", 0.0)) / 100.0
	var dmg := pct * float(u.stats.get("max_hp", 0.0))
	if not u.is_champion:
		dmg = minf(dmg, float(r.get("cap", 400.0)))
	return dmg


static func _touch(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var u = ctx.get("target")
	if not (is_instance_valid(c) and c is Champion) or not (is_instance_valid(u) and u is Unit):
		return
	if u.dead or u.is_structure or u.is_ward or u.team == c.team or u == c:
		return
	var r := _rules(c)
	if r.is_empty():
		return
	var w = Game.world
	var src := str(e.get("src", ctx.get("src_slot", "a")))
	var now := _now()
	var marks := _marks(c)
	var had := mark_of(c, u)
	var dets: Array = r.get("detonators", ["q", "e"])
	if bool(e.get("detonate", false)) and src in dets and had != "" and had != src:
		var dmg := explosion_damage(c, u)
		marks.erase(u.net_id)
		var lv := int(r.get("levels", 21))
		_cds(c)[u.net_id] = now + by_level(c, r.get("cd", [40, 10]), 40.0, lv)
		c.counters["pm_booms"] = float(c.counters.get("pm_booms", 0.0)) + 1.0
		c.counters["pm_marks"] = float(_count(c))
		w.fx(FX, {"k": "boom", "c": c.net_id, "u": u.net_id, "p": u.global_position, "dmg": dmg, "src": src, "always": true})
		Effects.run([{"type": "damage", "damage_type": "magic", "amount": dmg, "vfx": "none", "color": "#ff5fb0"}],
			Effects.sub(ctx, {"target": u, "pos": u.global_position, "proc": true}))
		return
	if float(_cds(c).get(u.net_id, 0.0)) > now:
		return
	marks[u.net_id] = {"src": src, "until": now + float(r.get("duration", 4.0))}
	c.counters["pm_marks"] = float(_count(c))
	w.fx(FX, {"k": "mark", "c": c.net_id, "u": u.net_id, "src": src, "d": float(r.get("duration", 4.0)), "always": true})


static func _count(c: Unit) -> int:
	var n := 0
	var now := _now()
	for k in _marks(c).keys():
		if float(_marks(c)[k].until) > now:
			n += 1
	return n


static func _forget(c: Champion, u) -> void:
	if not is_instance_valid(u) or not (u is Unit):
		return
	if _marks(c).has(u.net_id):
		_marks(c).erase(u.net_id)
		Game.world.fx(FX, {"k": "unmark", "c": c.net_id, "u": u.net_id, "always": true})
	if u == c:
		# His own death: marks he placed stay (League keeps passives on enemies); nothing else to do.
		pass


# ---------------------------------------------------------------------- E ---

static func _push(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var u = ctx.get("target")
	if not (is_instance_valid(c) and c is Unit) or not (is_instance_valid(u) and u is Unit) or u.dead:
		return
	var w = Game.world
	var dist := Effects.num(e.get("distance"), ctx, 500.0)
	var dur := Effects.num(e.get("duration"), ctx, 0.4)
	var dir: Vector2 = (u.global_position - c.global_position)
	dir = dir.normalized() if dir.length() > 1.0 else Vector2(ctx.get("dir", Vector2.RIGHT)).normalized()
	var from: Vector2 = u.global_position
	var land := landing(from, dir, dist, u.pathing_radius(), Effects.num(e.get("beyond"), ctx, 900.0))
	var d := from.distance_to(land)
	Effects.run([{"type": "knockback", "from": "self", "distance": d, "duration": dur, "over_walls": true}],
		Effects.sub(ctx, {"target": u, "dir": dir}))
	w.fx(FX, {"k": "push", "c": c.net_id, "u": u.net_id, "from": from, "to": land, "d": dur, "always": true})


## Where a push of `dist` along `dir` from `from` lands: the end point if it is open; else the first open spot
## further along the line (up to `beyond` more); else the last open spot before the wall.
static func landing(from: Vector2, dir: Vector2, dist: float, pad: float, beyond := 900.0) -> Vector2:
	var map = Game.world.map
	var goal := from + dir * dist
	if not map.blocked_at(goal, pad) and not map.blocked_at(goal):
		return map.clamp_inside(goal)
	var step := 10.0
	var s := step
	while s <= beyond:
		var p := goal + dir * s
		if not map.blocked_at(p, pad) and not map.blocked_at(p):
			return map.clamp_inside(p)
		s += step
	s = dist - step
	while s > 0.0:
		var p := from + dir * s
		if not map.blocked_at(p, pad) and not map.blocked_at(p):
			return p
		s -= step
	return from


# ---------------------------------------------------------------------- R ---

## Where terrain or a fallen structure's base first cuts the line a -> b (b if nothing does). Host and clients.
static func beam_end(a: Vector2, b: Vector2) -> Vector2:
	var w = Game.world
	if w == null or w.map == null:
		return b
	var map = w.map
	var L := a.distance_to(b)
	if L < 1.0:
		return b
	var dir := (b - a) / L
	var end := b
	var s := 12.0
	while s < L:
		var p := a + dir * s
		if map.is_wall(p):
			end = a + dir * maxf(s - 8.0, 0.0)
			break
		s += 12.0
	# Fallen structures leave their stone base (Map.footprints): it blocks the beam. Standing ones are hit as units.
	for fp in map.footprints:
		var cen: Vector2 = fp[0]
		var rad: float = float(fp[1])
		if _structure_standing(cen):
			continue
		var t := _ray_circle(a, dir, cen, rad)
		if t >= 0.0 and t < a.distance_to(end):
			end = a + dir * t
	return end


static func _structure_standing(cen: Vector2) -> bool:
	for u in Game.world.units:
		if u.is_structure and not u.dead and u.global_position.distance_to(cen) < 40.0:
			return true
	return false


## Distance along the ray to where it enters the circle (-1 = misses; 0 if it starts inside).
static func _ray_circle(a: Vector2, dir: Vector2, c: Vector2, r: float) -> float:
	var m := a - c
	var b := m.dot(dir)
	var cc := m.dot(m) - r * r
	if cc <= 0.0:
		return 0.0
	var disc := b * b - cc
	if disc < 0.0 or b > 0.0:
		return -1.0
	return -b - sqrt(disc)


## The enemy unit the beam hits: the one on the line closest to the caster (null = none).
static func beam_victim(c: Unit, end: Vector2, half_w: float) -> Unit:
	var a: Vector2 = c.global_position
	var best: Unit = null
	var bd := INF
	for u in Game.world.query_line(a, end, half_w, c.team, "enemies", true, true):
		var d: float = a.distance_to(u.global_position) - u.radius
		if d < bd:
			bd = d
			best = u
	return best


static func _beam(e: Dictionary, ctx: Dictionary) -> void:
	var c = ctx.get("caster")
	var t = ctx.get("target")
	if not (is_instance_valid(c) and c is Champion) or c.dead:
		return
	var w = Game.world
	var link := str(e.get("link", "pm_r_link"))
	var brk := Effects.num(e.get("break_range"), ctx, 2000.0)
	if not (is_instance_valid(t) and t is Unit) or t.dead or c.global_position.distance_to(t.global_position) > brk:
		if is_instance_valid(t) and t is Unit:
			t.remove_status_id(link, c)
		c.remove_status_id(str(e.get("channel", "pm_r")), c)
		return
	# keep the staff (the r_loop sprite) aimed at the tethered target while it moves around him
	c.face(t.global_position)
	Effects.run([{"type": "reveal", "duration": 0.35}], Effects.sub(ctx, {"target": t}))
	var i := int(ctx.get("i", 0))
	var every := maxi(int(Effects.num(e.get("every"), ctx, 10.0)), 1)
	if i == 0 or i % every != 0:
		return
	var end := beam_end(c.global_position, t.global_position)
	var v := beam_victim(c, end, Effects.num(e.get("width"), ctx, 30.0) * 0.5)
	if v == null:
		w.fx(FX, {"k": "beam_hit", "c": c.net_id, "u": 0, "p": end, "always": true})
		return
	var dmg := Effects.num(e.get("damage"), ctx, 40.0)
	if v.is_structure:
		dmg *= Effects.num(e.get("tower_mult"), ctx, 0.5)
	var hctx := Effects.sub(ctx, {"target": v, "pos": v.global_position, "origin": c.global_position})
	w.fx(FX, {"k": "beam_hit", "c": c.net_id, "u": v.net_id, "p": v.global_position, "always": true})
	Effects.run([{"type": "damage", "damage_type": "magic", "amount": dmg, "vfx": "none", "color": "#ff5fb0", "wards": true}], hctx)
	if not v.is_structure and not v.is_ward and e.get("on_hit") is Array:
		Effects.run(e.on_hit, hctx)


# --------------------------------------------------------------------- fx ---

static func _vfx(e: Dictionary, ctx: Dictionary) -> void:
	var e2 := e.duplicate()
	e2["fx"] = FX
	GKit.kit_fx_effect(e2, ctx)
