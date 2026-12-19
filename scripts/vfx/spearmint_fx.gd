class_name SpearmintFx
extends RefCounted
## Visuals for Spearmint (characters/spearmint): "menthol frost" (CHARS/spearmint/work/PLAN.md section 5).
##   streaks  = straight lines only (he is a spear): a white-hot core, an aqua-mint body, a navy/teal outer edge
##   frost    = small six-sided crystals that pop out of a hit, spin, and melt into mint mist
##   rime     = pale frost patches left on the ground where something hard happened (sweet spot, W ring, R path)
##   mint     = tiny mint-white motes for the passive heal/shield; never leaves, never green-yellow (that is Wynn)
## Played on every client; the gameplay never reads any of it.
##
##   SpearmintFx.play(w, d)  one-shot effects sent by SpearmintKit as World.fx("smfx", d); d.k is the effect:
##       q_stab, q_hit, w_whirl, w_hit, e_throw, e_impale, e_pull, e_land, e_snap, e_cancel, spear_end,
##       r_throw, r_sound, r_hit, r_end, poke, state (his passive shield size, sent to everyone)
##   SpearmintFx.draw_spear(p, n, lit)  the thrown spear (projectile looks "sm_spear" for E, "sm_spear_r" for R).
##
## Performance: every particle is a record in one SmLayer per world, drawn by two canvas items (ground, additive
## glow); no nodes per effect. Hard cap MAX_PARTS; above SOFT_PARTS cosmetic mist/motes are thinned.

# --- palette (PLAN.md section 2) ---
const MINT := Color(0.361, 0.941, 0.878)        # #5CF0E0 aqua-mint body
const MINT_DK := Color(0.122, 0.561, 0.525)     # #1F8F86 deep mint
const TEAL := Color(0.05, 0.36, 0.42)           # teal outer edge (reads on grass)
const NAVY := Color(0.071, 0.102, 0.180)        # #121A2E
const NAVY2 := Color(0.165, 0.227, 0.369)       # #2A3A5E
const CORE := Color(0.92, 1.0, 0.98)            # white-hot core
const FROST := Color(0.82, 0.97, 1.0)           # pale crystal face
const RIME := Color(0.78, 0.93, 0.95)           # ground frost
const SHAFT := Color(0.788, 0.725, 0.604)       # #C9B99A ash-wood shaft
const STEEL := Color(0.91, 0.95, 0.957)         # #E8F2F4 spearhead
const ROPE := Color(0.83, 0.76, 0.58)
const ROPE_DK := Color(0.42, 0.35, 0.24)
const WARN := Color(1.0, 0.22, 0.18)            # engine warning red (R path, enemies only)

const SQ := 0.62               # ground-plane squash for the camera tilt (same as the other champions)
const GRAV := 1300.0
const MAX_PARTS := 900
const SOFT_PARTS := 240
const CHAR := "spearmint"
const SPEAR_H := 62.0          # height of the spear above his feet when it is thrown (screen px)

static var _fx := {}


static func get_fx(w: World) -> SmLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _fx.get(id)
	if not is_instance_valid(f):
		f = SmLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_fx[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		f.event(d)


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	if not (id is int or id is float):
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


# ================================================================ drawing helpers ===

static func quad(n: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	# zero-area quads fail Godot's triangulation (and log an error): skip them
	if absf((c - a).cross(d - b)) < 0.05:
		return
	n.draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([ca, cb, cc, cd]))


## A band from `a` to `b`, `w0` wide at a and `w1` at b, colour c0 -> c1 along it, fading to clear on both sides.
static func streak(n: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var s := (b - a).normalized().orthogonal()
	var e0 := Color(c0, 0.0)
	var e1 := Color(c1, 0.0)
	quad(n, a, b, b + s * w1 * 0.5, a + s * w0 * 0.5, c0, c1, e1, e0)
	quad(n, a, b, b - s * w1 * 0.5, a - s * w0 * 0.5, c0, c1, e1, e0)


## A hard-edged band (no fade to the sides): the opaque body of the spear streaks.
static func band(n: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var s := (b - a).normalized().orthogonal()
	quad(n, a + s * w0 * 0.5, b + s * w1 * 0.5, b - s * w1 * 0.5, a - s * w0 * 0.5, c0, c1, c1, c0)


static func needle(n: CanvasItem, c: Vector2, v: Vector2, half: float, width: float, col: Color) -> void:
	var clear := Color(col, 0.0)
	streak(n, c, c + v * half, width, 0.0, col, clear)
	streak(n, c, c - v * half, width, 0.0, col, clear)


## A four-pointed star (the frost glint).
static func star(n: CanvasItem, c: Vector2, r: float, col: Color, rot := 0.0) -> void:
	var x := Vector2.from_angle(rot)
	needle(n, c, x, r, maxf(r * 0.22, 2.0), col)
	needle(n, c, x.orthogonal(), r * 0.8, maxf(r * 0.18, 2.0), col)


## A ground ellipse ring between radii r0 and r1 (squashed by SQ), colour col_in at r0 -> col_out at r1.
static func ring(n: CanvasItem, c: Vector2, r0: float, r1: float, col_in: Color, col_out: Color, a0 := 0.0, a1 := TAU, seg := 48) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in seg + 1:
		var a := lerpf(a0, a1, float(i) / seg)
		var v := Vector2(cos(a), sin(a) * SQ)
		pts.append(c + v * r1)
		cols.append(col_out)
	for i in range(seg, -1, -1):
		var a := lerpf(a0, a1, float(i) / seg)
		var v := Vector2(cos(a), sin(a) * SQ)
		pts.append(c + v * r0)
		cols.append(col_in)
	# split into quads: a ring polygon self-overlaps when closed
	for i in seg:
		var o := pts[i]
		var o2 := pts[i + 1]
		var j := 2 * seg + 1 - i
		quad(n, o, o2, pts[j - 1], pts[j], cols[i], cols[i + 1], cols[j - 1], cols[j])


## A six-sided crystal (elongated hexagon) at c, `len` long along angle a, `w` wide.
static func crystal(n: CanvasItem, c: Vector2, len: float, w: float, a: float, face: Color, edge: Color) -> void:
	if len < 0.6 or w < 0.3:
		return
	var x := Vector2.from_angle(a)
	var y := x.orthogonal()
	var h := len * 0.5
	var pts := PackedVector2Array([c + x * h, c + x * h * 0.45 + y * w * 0.5, c - x * h * 0.45 + y * w * 0.5, c - x * h,
		c - x * h * 0.45 - y * w * 0.5, c + x * h * 0.45 - y * w * 0.5])
	n.draw_colored_polygon(pts, face)
	if edge.a > 0.01:
		pts.append(pts[0])
		n.draw_polyline(pts, edge, 1.2, true)


## A rope from a to b that sags by `sag` px at its middle (0 = taut), drawn as a two-tone braid.
static func rope(n: CanvasItem, a: Vector2, b: Vector2, sag: float, alpha := 1.0, w := 3.0) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var t := float(i) / 12.0
		pts.append(a.lerp(b, t) + Vector2(0, sag * 4.0 * t * (1.0 - t)))
	n.draw_polyline(pts, Color(ROPE_DK, alpha), w + 1.6, true)
	n.draw_polyline(pts, Color(ROPE, alpha), w, true)
	# braid ticks
	var L := a.distance_to(b)
	var k := int(clampf(L / 14.0, 2.0, 80.0))
	for i in k:
		var t := (float(i) + 0.5) / k
		var p := a.lerp(b, t) + Vector2(0, sag * 4.0 * t * (1.0 - t))
		var dv := (b - a).normalized()
		var s := dv.orthogonal()
		n.draw_line(p - s * w * 0.5 - dv * 2.0, p + s * w * 0.5 + dv * 2.0, Color(ROPE_DK, alpha * 0.8), 1.0, true)


## The spear itself, lying along +x from `tail` (butt) to `tip`, in n's space. len ~= his 2.48 m spear at sprite scale.
static func draw_spear_body(n: CanvasItem, tail: Vector2, tip: Vector2, scale := 1.0) -> void:
	var dv := (tip - tail).normalized()
	var s := dv.orthogonal()
	var head_len := 34.0 * scale
	var neck := tip - dv * head_len
	# shaft: dark outline then wood
	n.draw_line(tail, neck, NAVY, 5.0 * scale, true)
	n.draw_line(tail, neck, SHAFT, 3.0 * scale, true)
	n.draw_line(tail + s * 0.6 * scale, neck + s * 0.6 * scale, Color(1, 0.96, 0.85, 0.6), 1.0, true)
	# grip wraps (mint)
	for f in [0.30, 0.55]:
		var g := tail.lerp(neck, f)
		n.draw_line(g - dv * 5.0 * scale, g + dv * 5.0 * scale, MINT_DK, 4.6 * scale, true)
	# ferrule ring + leaf head
	n.draw_line(neck - dv * 4.0 * scale, neck + dv * 2.0 * scale, Color(0.55, 0.62, 0.66), 5.2 * scale, true)
	var hw := 7.5 * scale
	var leaf := PackedVector2Array([neck, neck + dv * head_len * 0.35 + s * hw, tip, neck + dv * head_len * 0.35 - s * hw])
	var outline := leaf.duplicate()
	outline.append(neck)
	n.draw_colored_polygon(leaf, STEEL)
	n.draw_polyline(outline, NAVY, 1.4, true)
	# the glowing mint vein down the blade
	n.draw_line(neck + dv * 3.0 * scale, tip - dv * 3.0 * scale, MINT, 1.6 * scale, true)


## Projectile looks: E's spear (a rope trails back to him) and R's spear (a comet of frost; much bigger and brighter).
static func draw_spear(p: Projectile, n: Node2D, lit: bool, big := false) -> void:
	var k := 1.35 if big else 1.0
	var up := Vector2(0, -SPEAR_H)
	# n is rotated with the projectile: +x is the flight direction. Height offset has to be unrotated.
	var upl := up.rotated(-n.get_parent().rotation) if n.get_parent() is Node2D else up
	var tl := minf(260.0 * k, p.global_position.distance_to(p.origin))
	if not lit:
		# ground shadow of the spear, then the spear in the air
		n.draw_line(Vector2(-60 * k, 0), Vector2(30 * k, 0), Color(0, 0, 0, 0.28), 5.0 * k, true)
		if not big:
			var src := unit(p.look_state.get("src", 0))
			if src != null and not src.dead:
				var hand := src.global_position + Vector2(0, -SPEAR_H)
				var local := (hand - p.global_position).rotated(-n.get_parent().rotation)
				rope(n, upl + Vector2(-58, 0), local, 6.0, 0.95, 2.4)
		draw_spear_body(n, upl + Vector2(-62 * k, 0), upl + Vector2(32 * k, 0), k)
		return
	var g := Vfx.glow()
	var gr := (34.0 if big else 20.0)
	n.draw_texture_rect(g, Rect2(upl + Vector2(20 * k, 0) - Vector2(gr, gr * 0.7), Vector2(gr * 2.0, gr * 1.4)), false, Color(MINT, 0.55))
	if tl > 2.0:
		streak(n, upl + Vector2(-tl, 0), upl + Vector2(20 * k, 0), 0.0, (26.0 if big else 12.0), Color(TEAL, 0.0), Color(MINT, 0.7))
		streak(n, upl + Vector2(-tl * 0.6, 0), upl + Vector2(26 * k, 0), 0.0, (8.0 if big else 4.0), Color(CORE, 0.0), Color(CORE, 0.95))
	if big:
		# frost comet: a rotating crown of crystals around the head
		var t := float(Engine.get_process_frames()) * 0.12
		for i in 6:
			var a := t + TAU * i / 6.0
			var o := Vector2(cos(a) * 6.0, sin(a) * 20.0)
			crystal(n, upl + Vector2(14, 0) + o, 14.0, 5.0, a * 0.5, Color(FROST, 0.75), Color(0, 0, 0, 0))
	star(n, upl + Vector2(32 * k, 0), 12.0 * k, Color(CORE, 0.9), 0.0)


# ================================================================ layer ===

class SmLayer extends Node2D:
	var world: World
	var parts: Array = []      # particles {k, p, z, v, vz, t, life, s, col, a, av, g, drag}
	var anims: Array = []      # timed shapes {k, t, dur, ...}
	var decals: Array = []     # ground marks {k, p, t, life, ...}
	var sm := {}               # Spearmint id -> {s: shield, m: max hp, t: anim time}
	var rng := RandomNumberGenerator.new()
	var ground: DrawNode
	var glow: DrawNode
	var body: DrawNode
	var tex: Texture2D
	var clock := 0.0

	func _ready() -> void:
		z_index = 2
		process_priority = 60
		rng.randomize()
		tex = Vfx.glow()
		ground = DrawNode.new()
		ground.draw_func = _draw_ground
		if world != null and world.under_layer != null:
			world.under_layer.add_child(ground)
		else:
			add_child(ground)
		body = DrawNode.new()
		body.draw_func = _draw_body
		add_child(body)
		glow = DrawNode.new()
		glow.draw_func = _draw_glow
		glow.material = Vfx.add_material()
		glow.z_index = 1
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground) and ground.get_parent() != self:
			ground.queue_free()

	# ------------------------------------------------------------ particles ---
	## kind: "shard" (crystal: arcs, spins, falls, melts), "mist" (soft mint puff), "mote" (additive dot; with
	## "home" it flies to that unit's chest), "spark" (additive streak), "glint" (star).
	func _add(kind: String, p: Vector2, z: float, v: Vector2, vz: float, life_s: float, size: float, col: Color, extra := {}) -> void:
		if parts.size() > SOFT_PARTS and kind in ["mist", "mote", "spark"] and rng.randf() < float(parts.size() - SOFT_PARTS) / SOFT_PARTS * 1.5:
			return
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var q := {"k": kind, "p": p, "z": z, "v": v, "vz": vz, "t": 0.0, "life": life_s, "s": size, "col": col, "drag": 1.0,
			"g": GRAV if kind == "shard" else 0.0, "a": rng.randf() * TAU, "av": rng.randf_range(-10.0, 10.0)}
		q.merge(extra, true)
		parts.append(q)

	func _shards(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, up := 260.0, size := 1.0) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("shard", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.35, 1.0), up * rng.randf_range(0.4, 1.2),
				rng.randf_range(0.45, 0.85), rng.randf_range(5.0, 10.0) * size, FROST, {"drag": 1.6})

	func _mist(p: Vector2, z: float, n: int, r: float, life_s := 0.7, col := MINT) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("mist", p + Vector2.from_angle(a) * rng.randf() * r * 0.5, z + rng.randf_range(-8, 8),
				Vector2.from_angle(a) * rng.randf_range(15, 70), rng.randf_range(10, 40), life_s * rng.randf_range(0.7, 1.3),
				r * rng.randf_range(0.4, 0.8), col, {"drag": 2.4})

	func _sparks(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, life_s := 0.28, col := MINT) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("spark", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.4, 1.0), rng.randf_range(-30, 120),
				life_s * rng.randf_range(0.6, 1.2), rng.randf_range(1.2, 2.2), col, {"drag": 3.0, "g": 500.0})

	func _rime(p: Vector2, r: float, life_s: float, dir := Vector2.ZERO) -> void:
		if decals.size() > 80:
			decals.pop_front()
		var spikes := []
		for i in 7:
			var a := rng.randf() * TAU if dir == Vector2.ZERO else dir.angle() + rng.randf_range(-1.2, 1.2)
			spikes.append([a, rng.randf_range(0.5, 1.0)])
		decals.append({"k": "rime", "p": p, "r": r, "t": 0.0, "life": life_s, "sp": spikes})

	func _anim(k: String, dur: float, extra: Dictionary) -> void:
		var a := {"k": k, "t": 0.0, "dur": dur}
		a.merge(extra, true)
		anims.append(a)

	func _chest(u: Unit) -> Vector2:
		if u == null:
			return Vector2.INF
		var top := 100.0
		if u.sprite_info != null:
			top = float(u.sprite_info.get("top", 100.0)) * float(u.sprite_info.get("scale", 1.0)) * float(u.stats.get("size", 1.0))
		return u.global_position + Vector2(0, -clampf(top * 0.45, 28.0, 90.0))

	func _tip(u: Unit, dir: Vector2) -> Vector2:
		if u == null:
			return Vector2.INF
		var s := u.socket("spear_tip")
		if s != Vector2.INF:
			return s
		return u.global_position + Vector2(dir.x, dir.y * SQ) * 90.0 + Vector2(0, -SPEAR_H)

	# --------------------------------------------------------------- events ---
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var c := SpearmintFx.unit(d.get("c", 0))
		var u := SpearmintFx.unit(d.get("u", 0))
		match k:
			"state":
				var s: Dictionary = sm.get(int(d.get("c", 0)), {"s": 0.0, "m": 1.0, "t": 0.0, "shown": 0.0})
				s.s = float(d.get("s", 0.0))
				s.m = maxf(float(d.get("m", 1.0)), 1.0)
				sm[int(d.get("c", 0))] = s
			"q_stab":
				_anim("stab", 0.34 + float(d.get("dur", 0.2)), {"c": d.get("c", 0), "p": p, "dir": dir, "len": float(d.get("len", 400.0)),
					"w": float(d.get("w", 100.0)), "sw": float(d.get("sw", 100.0)), "sww": float(d.get("sww", 80.0)), "d": float(d.get("d", 300.0)), "dd": float(d.get("dur", 0.2))})
				_mist(p, 10.0, 6, 30.0, 0.5, Color(MINT, 0.6))
				# a frost scrape along the dash path
				_anim("scrape", 1.4, {"a": p, "b": p + dir * float(d.get("d", 300.0)), "dd": float(d.get("dur", 0.2))})
			"q_hit":
				var hp := _chest(u) if u != null else p + Vector2(0, -50)
				if bool(d.get("sweet", false)):
					_anim("burst", 0.42, {"p": hp, "dir": dir, "r": 46.0})
					_shards(p, 50.0, dir, 12, 360.0, 0.9, 300.0, 1.1)
					_sparks(hp, 0.0, dir, 14, 520.0, 0.5, 0.3, CORE)
					_mist(p, 40.0, 7, 40.0, 0.8)
					_rime(p, 46.0, 2.2, dir)
					_anim("stun_ice", 0.8, {"u": d.get("u", 0)})
				else:
					_sparks(hp, 0.0, dir, 7, 360.0, 0.6, 0.22)
					_shards(p, 50.0, dir, 4, 220.0, 0.8, 200.0, 0.7)
					_anim("chill", 0.8, {"u": d.get("u", 0)})
			"w_whirl":
				var r := float(d.get("r", 350.0))
				var at: Vector2 = c.global_position if c != null else p
				_anim("whirl", 0.5, {"p": at, "c": d.get("c", 0), "r": r, "dir": dir})
				_rime(at, r * 0.25, 1.8)
				for i in 14:
					var a := TAU * i / 14.0 + rng.randf() * 0.2
					var e := at + Vector2(cos(a), sin(a) * SQ) * r * rng.randf_range(0.8, 1.0)
					_add("shard", e, 10.0, Vector2(cos(a), sin(a) * SQ) * 120.0, rng.randf_range(120, 260), 0.7, rng.randf_range(6, 11), FROST, {"drag": 2.0})
				_mist(at, 20.0, 10, r * 0.35, 0.9)
				_anim("tailwind", float(d.get("dur", 5.0)), {"c": d.get("c", 0), "acc": 0.0, "last": at})
			"w_hit":
				var hp2 := _chest(u) if u != null else p + Vector2(0, -50)
				var away := ((u.global_position if u != null else p) - Vector2(d.get("from", p))).normalized()
				_sparks(hp2, 0.0, away, 8, 420.0, 0.6, 0.25)
				_shards(p, 40.0, away, 5, 260.0, 0.7, 220.0, 0.8)
			"e_throw":
				var hand := (c.global_position if c != null else p) + Vector2(0, -SPEAR_H)
				_sparks(hand, 0.0, Vector2(dir.x, dir.y * SQ), 6, 420.0, 0.25, 0.22, CORE)
				_mist(p, 30.0, 3, 24.0, 0.4)
			"e_impale":
				var hp3 := _chest(u) if u != null else p + Vector2(0, -50)
				_anim("impale", float(d.get("dur", 0.3)) + 0.5, {"c": d.get("c", 0), "u": d.get("u", 0), "p": hp3, "hold": float(d.get("dur", 0.3))})
				_shards(p, 50.0, Vector2.RIGHT, 8, 200.0, PI, 260.0, 0.9)
				_sparks(hp3, 0.0, Vector2.UP, 10, 380.0, PI, 0.3, CORE)
			"e_pull":
				_anim("pull", float(d.get("dur", 0.35)) + 0.15, {"c": d.get("c", 0), "u": d.get("u", 0), "from": p, "ok": bool(d.get("ok", true))})
			"e_land":
				var hp4 := _chest(u) if u != null else p + Vector2(0, -50)
				_anim("burst", 0.3, {"p": hp4, "dir": Vector2.UP, "r": 30.0})
				_shards(p, 30.0, Vector2.RIGHT, 6, 180.0, PI, 200.0, 0.7)
				_rime(p, 34.0, 1.4)
			"e_snap":
				var hand2 := (c.global_position if c != null else p) + Vector2(0, -SPEAR_H)
				_sparks(hand2, 0.0, Vector2.UP, 6, 200.0, PI, 0.25, ROPE)
			"e_cancel":
				_mist(p + Vector2(0, -SPEAR_H), 0.0, 6, 26.0, 0.6, Color(MINT_DK, 0.7))
				_sparks(p + Vector2(0, -SPEAR_H), 0.0, Vector2.UP, 5, 120.0, PI, 0.3, MINT_DK)
			"spear_end":
				# E missed: the spear clatters down and he reels it in
				_shards(p, 10.0, dir, 4, 120.0, 0.8, 150.0, 0.6)
				_mist(p, 10.0, 3, 20.0, 0.5, Color(MINT, 0.5))
				_anim("reel", 0.35, {"c": d.get("c", 0), "p": p})
			"r_throw":
				var at2: Vector2 = c.global_position if c != null else p
				_anim("r_flash", 0.55, {"p": at2, "dir": dir})
				_anim("r_path", 1.2, {"p": at2, "dir": dir, "len": float(d.get("len", 2000.0)), "w": float(d.get("w", 120.0)),
					"spd": float(d.get("spd", 4000.0)), "c": d.get("c", 0)})
				_sparks(at2 + Vector2(0, -SPEAR_H), 0.0, Vector2(dir.x, dir.y * SQ), 22, 900.0, 0.3, 0.35, CORE)
				_shards(at2, 40.0, dir, 10, 380.0, 0.6, 260.0, 1.0)
				_mist(at2, 20.0, 10, 50.0, 0.9)
			"r_sound":
				_sound("sounds/r_throw.ogg", true, -4.0, d)
			"r_hit":
				var hp5 := _chest(u) if u != null else p + Vector2(0, -50)
				_anim("burst", 0.55, {"p": hp5, "dir": dir, "r": 70.0, "big": true})
				_shards(p, 50.0, dir, 18, 520.0, 0.7, 360.0, 1.3)
				_sparks(hp5, 0.0, dir, 20, 800.0, 0.35, 0.35, CORE)
				_mist(p, 40.0, 10, 60.0, 1.0)
				_rime(p, 60.0, 3.0, dir)
			"r_end":
				_shards(p, 20.0, dir, 10, 240.0, 1.2, 240.0, 1.0)
				_mist(p, 20.0, 8, 50.0, 1.0)
				_rime(p, 50.0, 2.5)
			"poke":
				var mult := float(d.get("x", 1.0))
				var from: Vector2 = d.get("from", p) if d.has("from") else p
				var n := 6 if mult < 1.5 else 12
				for i in n:
					var a := rng.randf() * TAU
					_add("mote", from + Vector2(0, -50) + Vector2.from_angle(a) * rng.randf_range(4, 24), 0.0,
						Vector2.from_angle(a) * rng.randf_range(80, 200), 0.0, rng.randf_range(0.5, 0.8), rng.randf_range(2.0, 3.2) * (1.3 if mult > 1.5 else 1.0),
						CORE if i % 3 == 0 else MINT, {"home": d.get("c", 0), "drag": 1.0})
				_anim("poke_ring", 0.5, {"c": d.get("c", 0), "big": mult > 1.5})

	func _sound(file: String, global: bool, vol: float, d: Dictionary) -> void:
		if world == null or not world.has_method("_load_sound"):
			return
		var stream = world._load_sound(CHAR, file)
		if stream == null:
			return
		if global:
			var pl := AudioStreamPlayer.new()
			pl.stream = stream
			pl.volume_db = vol
			add_child(pl)
			pl.finished.connect(pl.queue_free)
			pl.play()
		else:
			var p2 := AudioStreamPlayer2D.new()
			p2.stream = stream
			p2.volume_db = vol
			p2.max_distance = 2600.0
			add_child(p2)
			p2.global_position = d.get("p", Vector2.ZERO)
			p2.finished.connect(p2.queue_free)
			p2.play()

	# --------------------------------------------------------------- update ---
	func _process(delta: float) -> void:
		clock += delta
		var i := 0
		while i < parts.size():
			var q: Dictionary = parts[i]
			q.t += delta
			if q.t >= q.life:
				parts.remove_at(i)
				continue
			var dr := exp(-float(q.drag) * delta)
			q.v *= dr
			if q.has("home"):
				var hu := SpearmintFx.unit(q.home)
				if hu != null:
					var tgt := _chest(hu)
					var to: Vector2 = tgt - q.p
					var pull := clampf(q.t / q.life, 0.0, 1.0)
					q.v = q.v.lerp(to.normalized() * maxf(to.length() * 6.0, 200.0), clampf(pull * 6.0 * delta * 3.0, 0.0, 1.0))
					if to.length() < 10.0:
						q.t = q.life
			q.p += q.v * delta
			q.vz -= float(q.g) * delta
			q.z += q.vz * delta
			if q.z < 0.0 and q.k == "shard":
				q.z = 0.0
				q.vz = -q.vz * 0.25
				q.v *= 0.5
				q.av *= 0.5
			q.a += q.av * delta
			i += 1
		i = 0
		while i < anims.size():
			var a: Dictionary = anims[i]
			a.t += delta
			if a.t >= a.dur:
				anims.remove_at(i)
				continue
			_step_anim(a, delta)
			i += 1
		i = 0
		while i < decals.size():
			var dc: Dictionary = decals[i]
			dc.t += delta
			if dc.t >= dc.life:
				decals.remove_at(i)
				continue
			i += 1
		for id in sm.keys():
			var s: Dictionary = sm[id]
			var su := SpearmintFx.unit(id)
			if su == null:
				sm.erase(id)
				continue
			s.t += delta
			s.shown = lerpf(float(s.get("shown", 0.0)), float(s.s), clampf(delta * 8.0, 0.0, 1.0))
			if su.dead:
				s.shown = 0.0
			# E charging (replicated charge_slot/charge_amount): frost gathers on the spearhead
			if su is Champion and str(su.charge_slot) == "e" and rng.randf() < delta * 30.0:
				var tip := _tip(su, Vector2.from_angle(su.face_angle))
				var amt := float(su.charge_amount)
				var a2 := rng.randf() * TAU
				_add("mote", tip + Vector2.from_angle(a2) * rng.randf_range(18, 34), 0.0, -Vector2.from_angle(a2) * rng.randf_range(60, 120),
					0.0, 0.3, 1.6 + amt * 1.6, CORE if amt > 0.95 else MINT, {"drag": 0.5})
			# R wind-up (his cast_r clip, any client): frost gathers on the spearhead, more and whiter as it builds
			if su is Champion and su.shown_clip is Dictionary and str(su.shown_clip.get("name", "")) == "cast_r" \
					and su.sprite != null:
				var pr := clampf(float(su.sprite.frame) / maxf(float(su.shown_clip.frames) - 1.0, 1.0), 0.0, 1.0)
				if rng.randf() < delta * (20.0 + 70.0 * pr):
					var tipr := _tip(su, Vector2.from_angle(su.face_angle))
					var ar := rng.randf() * TAU
					var rr := rng.randf_range(20, 40 + 30 * pr)
					_add("mote", tipr + Vector2.from_angle(ar) * rr, 0.0, -Vector2.from_angle(ar) * rr * 2.6,
						0.0, 0.38, 1.6 + pr * 2.4, CORE if pr > 0.6 and rng.randf() < 0.6 else MINT, {"drag": 0.4})
				if rng.randf() < delta * 40.0:
					# a white-hot frost core on the spearhead that swells over the 2 s
					_add("mote", _tip(su, Vector2.from_angle(su.face_angle)), 0.0, Vector2.ZERO, 0.0, 0.08, 2.0 + 4.5 * pr,
						CORE if pr > 0.5 else MINT, {"drag": 0.0})
				if pr > 0.3 and rng.randf() < delta * 10.0 * pr:
					var ar2 := rng.randf() * TAU
					_add("spark", _tip(su, Vector2.from_angle(su.face_angle)), 0.0, Vector2.from_angle(ar2) * 160.0, 0.0, 0.18, 1.4, CORE, {"drag": 3.0, "g": 0.0})
		body.queue_redraw()
		ground.queue_redraw()
		glow.queue_redraw()

	func _step_anim(a: Dictionary, delta: float) -> void:
		match str(a.k):
			"tailwind":
				var c := SpearmintFx.unit(a.c)
				if c == null or c.dead:
					a.t = a.dur
					return
				var pos := c.global_position
				var moved: float = pos.distance_to(a.last)
				a.acc += moved
				var mv: Vector2 = (pos - Vector2(a.last))
				a.last = pos
				# faster early (W speed falls over 2 s): more wisps while it is fast
				var every := 14.0 if a.t < 2.0 else 30.0
				if a.acc > every and moved > 0.5:
					a.acc = 0.0
					var back := -mv.normalized()
					var side := back.orthogonal() * rng.randf_range(-14, 14)
					_add("spark", pos + side, rng.randf_range(20, 90), back * rng.randf_range(60, 140), 0.0, 0.5, 2.8,
						MINT if rng.randf() < 0.7 else CORE, {"drag": 2.0, "g": 0.0, "wisp": true})
			"pull":
				var u := SpearmintFx.unit(a.u)
				if u != null and rng.randf() < delta * 40.0:
					_add("mist", u.global_position + Vector2(rng.randf_range(-12, 12), 0), 4.0, Vector2.ZERO, 6.0, 0.6,
						rng.randf_range(8, 14), Color(RIME, 0.55), {"drag": 2.0})

	# ----------------------------------------------------------------- draw ---
	func _draw_ground(n: DrawNode) -> void:
		# E held: his own range circle (current reach, plus the max reach faintly); gone when the hold ends or is cancelled
		var me = Game.world.local_champion if Game.world != null else null
		if me != null and is_instance_valid(me) and not me.dead and str(me.char_id) == SpearmintFx.CHAR \
				and str(me.charge_slot) == "e":
			var amt := clampf(float(me.charge_amount), 0.0, 1.0)
			var rr := 500.0 + 600.0 * amt
			var mp: Vector2 = me.global_position
			n.draw_arc(mp, 1100.0, 0.0, TAU, 96, Color(MINT, 0.18), 2.0, true)
			n.draw_arc(mp, rr, 0.0, TAU, 96, Color(CORE if amt >= 1.0 else MINT, 0.75), 3.0, true)
			n.draw_arc(mp, rr, 0.0, TAU, 96, Color(MINT, 0.15), 12.0, true)
		for dc in decals:
			var f: float = clampf(1.0 - float(dc.t) / float(dc.life), 0.0, 1.0)
			var al := f * f * 0.75
			var grow: float = minf(float(dc.t) / 0.12, 1.0)
			var r: float = float(dc.r) * (0.6 + 0.4 * grow)
			n.draw_set_transform(dc.p, 0.0, Vector2(1.0, SQ))
			n.draw_circle(Vector2.ZERO, r, Color(RIME, al * 0.35))
			n.draw_circle(Vector2.ZERO, r * 0.6, Color(FROST, al * 0.35))
			for sp in dc.sp:
				var v := Vector2.from_angle(float(sp[0]))
				SpearmintFx.band(n, v * r * 0.4, v * r * (1.0 + 0.6 * float(sp[1])), 4.0, 0.0, Color(FROST, al * 0.8), Color(FROST, al * 0.2))
			n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for a in anims:
			var t: float = a.t
			match str(a.k):
				"scrape":
					var grow2 := clampf(t / maxf(float(a.dd), 0.05), 0.0, 1.0)
					var fade := clampf(1.0 - (t - float(a.dd)) / (float(a.dur) - float(a.dd)), 0.0, 1.0)
					var aa: Vector2 = a.a
					var bb: Vector2 = Vector2(a.a).lerp(a.b, grow2)
					SpearmintFx.band(n, aa, bb, 4.0, 14.0, Color(RIME, 0.0), Color(RIME, 0.45 * fade))
				"whirl":
					var f2 := t / float(a.dur)
					var r2: float = float(a.r) * (0.35 + 0.65 * sqrt(f2))
					SpearmintFx.ring(n, a.p, r2 - 26.0, r2, Color(RIME, 0.0), Color(RIME, 0.5 * (1.0 - f2)))
				"r_path":
					# enemy-readable path of the R spear (also mint for his team), drawn on the ground; the spear outruns it
					var c := SpearmintFx.unit(a.c)
					var mine := c != null and world != null and c.team == world.local_team
					var col := MINT if mine else WARN
					var f3 := t / float(a.dur)
					var reach := minf(float(a.spd) * t, float(a.len))
					var dv: Vector2 = a.dir
					var s := Vector2(dv.x, dv.y * SQ)
					var st: Vector2 = a.p
					SpearmintFx.band(n, st, st + s * reach, float(a.w) * 0.6, float(a.w) * 0.6, Color(col, 0.18 * (1.0 - f3)), Color(col, 0.10 * (1.0 - f3)))
				"stab":
					# the real hitbox on the ground (world space, no camera squash - same as the engine's aim lines):
					# the shaft box riding with him, and the fixed stun zone where the spearhead ends the dash
					var dd := maxf(float(a.dd), 0.05)
					var cu := SpearmintFx.unit(a.c)
					var dv2: Vector2 = a.dir
					var org: Vector2 = cu.global_position if cu != null else Vector2(a.p) + dv2 * float(a.d) * clampf(t / dd, 0.0, 1.0)
					var fade2 := clampf(1.0 - (t - dd) / 0.3, 0.0, 1.0)
					var hw: float = float(a.w) * 0.5
					var nrm := dv2.orthogonal()
					var tipg: Vector2 = org + dv2 * float(a.len)
					var q0 := org + nrm * hw
					var q1 := tipg + nrm * hw
					var q2 := tipg - nrm * hw
					var q3 := org - nrm * hw
					SpearmintFx.quad(n, q0, q1, q2, q3, Color(MINT, 0.10 * fade2), Color(MINT, 0.16 * fade2), Color(MINT, 0.16 * fade2), Color(MINT, 0.10 * fade2))
					n.draw_polyline(PackedVector2Array([q0, q1, q2, q3, q0]), Color(MINT, 0.55 * fade2), 2.0, true)
					var p0: Vector2 = a.p
					var zs: Vector2 = p0 + dv2 * (float(a.d) + float(a.len) - float(a.sw))
					var ze: Vector2 = p0 + dv2 * (float(a.d) + float(a.len))
					var zw: float = float(a.get("sww", a.w)) * 0.5
					var zf := clampf(1.0 - (t - dd - 0.05) / 0.3, 0.0, 1.0)
					var hot := 1.0 if t >= dd else 0.55
					SpearmintFx.quad(n, zs + nrm * zw, ze + nrm * zw, ze - nrm * zw, zs - nrm * zw, Color(CORE, 0.22 * zf * hot), Color(CORE, 0.30 * zf * hot), Color(CORE, 0.30 * zf * hot), Color(CORE, 0.22 * zf * hot))
					n.draw_polyline(PackedVector2Array([zs + nrm * zw, ze + nrm * zw, ze - nrm * zw, zs - nrm * zw, zs + nrm * zw]), Color(CORE, 0.85 * zf * hot), 2.5, true)

	func _draw_body(n: DrawNode) -> void:
		# crystals (opaque faces with a navy edge so they read on bright ground)
		for q in parts:
			if q.k != "shard":
				continue
			var f: float = clampf(1.0 - float(q.t) / float(q.life), 0.0, 1.0)
			var sp: Vector2 = Vector2(q.p) - Vector2(0, float(q.z))
			var sz: float = float(q.s) * (0.4 + 0.6 * f)
			SpearmintFx.crystal(n, sp, sz, sz * 0.45, float(q.a), Color(FROST, 0.95 * f), Color(TEAL, 0.9 * f))
		for a in anims:
			var t: float = a.t
			match str(a.k):
				"impale", "pull", "reel":
					var c := SpearmintFx.unit(a.c)
					if c == null or c.dead:
						continue
					var hand := c.socket("hand_L")
					if hand == Vector2.INF:
						hand = c.global_position + Vector2(0, -SPEAR_H)
					var end: Vector2
					if str(a.k) == "reel":
						var f4 := t / float(a.dur)
						end = Vector2(a.p).lerp(hand, f4 * f4) + Vector2(0, -10.0 * (1.0 - f4))
					else:
						var u := SpearmintFx.unit(a.u)
						if u == null:
							continue
						end = _chest(u)
						if str(a.k) == "pull" and not bool(a.ok):
							continue
					var taut := str(a.k) == "pull"
					var sag := 0.0 if taut else 10.0 * (1.0 - clampf(t / 0.12, 0.0, 1.0)) + 2.0
					SpearmintFx.rope(n, hand, end, sag, clampf(1.0 - (t - (float(a.dur) - 0.15)) / 0.15, 0.0, 1.0), 2.4)
					if str(a.k) != "reel":
						# the spear stuck in the victim, angled back toward him
						var dv := (end - hand).normalized()
						SpearmintFx.draw_spear_body(n, end - dv * 50.0, end + dv * 30.0, 0.9)

	func _draw_glow(n: DrawNode) -> void:
		var g := tex
		for q in parts:
			var f: float = clampf(1.0 - float(q.t) / float(q.life), 0.0, 1.0)
			var sp: Vector2 = Vector2(q.p) - Vector2(0, float(q.z))
			var col: Color = q.col
			match str(q.k):
				"shard":
					var gs: float = float(q.s) * 1.2
					n.draw_texture_rect(g, Rect2(sp - Vector2(gs, gs), Vector2(gs, gs) * 2.0), false, Color(MINT, 0.25 * f))
				"mist":
					var r: float = float(q.s) * (0.7 + 0.6 * float(q.t) / float(q.life))
					n.draw_texture_rect(g, Rect2(sp - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, col.a * 0.35 * f * f))
				"mote":
					var r2: float = float(q.s) * 2.6
					n.draw_texture_rect(g, Rect2(sp - Vector2(r2, r2), Vector2(r2, r2) * 2.0), false, Color(col, 0.55 * f))
					n.draw_circle(sp, float(q.s) * 0.6, Color(CORE, 0.9 * f))
				"spark":
					var v: Vector2 = Vector2(q.v.x, q.v.y - float(q.vz))
					var L := clampf(v.length() * 0.045, 3.0, 26.0)
					if q.has("wisp"):
						L = 60.0 * f + 14.0
					SpearmintFx.streak(n, sp - v.normalized() * L, sp, 0.0, float(q.s) * 2.0, Color(col, 0.0), Color(col, 0.95 * f))
		for a in anims:
			var t: float = a.t
			var f2 := t / float(a.dur)
			match str(a.k):
				"stab":
					var dd := maxf(float(a.dd), 0.05)
					var cu := SpearmintFx.unit(a.c)
					var org: Vector2 = cu.global_position if cu != null else Vector2(a.p) + Vector2(a.dir) * float(a.d) * clampf(t / dd, 0.0, 1.0)
					var fade := clampf(1.0 - (t - dd) / 0.34, 0.0, 1.0)
					var dv: Vector2 = a.dir
					var s := dv     # world space like the hitbox (no camera squash)
					var h := Vector2(0, -SPEAR_H)
					var tip: Vector2 = org + s * float(a.len) + h
					var base: Vector2 = org + s * 30.0 + h
					var reach := clampf(t / 0.06, 0.0, 1.0)
					tip = base.lerp(tip, reach)
					SpearmintFx.streak(n, base, tip, 4.0, 44.0, Color(TEAL, 0.0), Color(MINT, 0.7 * fade))
					SpearmintFx.streak(n, base.lerp(tip, 0.3), tip, 0.0, 14.0, Color(CORE, 0.0), Color(CORE, 1.0 * fade))
					SpearmintFx.star(n, tip, 30.0 * fade + 8.0, Color(CORE, fade), dv.angle())
				"burst":
					var r: float = float(a.r) * (0.4 + 0.9 * sqrt(f2))
					var al := pow(1.0 - f2, 1.5)
					n.draw_texture_rect(g, Rect2(Vector2(a.p) - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(MINT, 0.6 * al))
					SpearmintFx.star(n, a.p, r * 1.1, Color(CORE, al), Vector2(a.dir).angle())
					if a.has("big"):
						SpearmintFx.star(n, a.p, r * 0.8, Color(MINT, al), Vector2(a.dir).angle() + PI * 0.25)
					# a six-sided frost burst: short crystals pointing out
					for i in 6:
						var an := TAU * i / 6.0 + 0.3
						var o := Vector2.from_angle(an) * r * 0.75
						SpearmintFx.crystal(n, Vector2(a.p) + o, r * 0.5 * al, r * 0.16 * al, an, Color(FROST, 0.7 * al), Color(0, 0, 0, 0))
				"whirl":
					# one full sweep of the spear: a crescent of light round him, leading edge white
					var c := SpearmintFx.unit(a.c)
					var at: Vector2 = c.global_position if c != null else Vector2(a.p)
					var sweep := clampf(f2 / 0.6, 0.0, 1.0)
					var start: float = Vector2(a.dir).angle()
					var lead := start + TAU * sweep
					var r3: float = float(a.r) * 0.92
					var al2 := clampf(1.0 - (f2 - 0.6) / 0.4, 0.0, 1.0)
					var seg := 28
					for i in seg:
						var u0 := float(i) / seg
						var u1 := float(i + 1) / seg
						var a0 := lead - 2.6 * (1.0 - u0)
						var a1 := lead - 2.6 * (1.0 - u1)
						var p0 := at + Vector2(cos(a0), sin(a0) * SQ) * r3 + Vector2(0, -30)
						var p1 := at + Vector2(cos(a1), sin(a1) * SQ) * r3 + Vector2(0, -30)
						var i0 := at + Vector2(cos(a0), sin(a0) * SQ) * r3 * 0.55 + Vector2(0, -30)
						var i1 := at + Vector2(cos(a1), sin(a1) * SQ) * r3 * 0.55 + Vector2(0, -30)
						SpearmintFx.quad(n, i0, i1, p1, p0, Color(TEAL, 0.0), Color(TEAL, 0.0), Color(MINT, 0.8 * u1 * al2), Color(MINT, 0.8 * u0 * al2))
					var lp := at + Vector2(cos(lead), sin(lead) * SQ) * r3 + Vector2(0, -30)
					SpearmintFx.star(n, lp, 18.0, Color(CORE, al2), lead)
				"impale":
					var u := SpearmintFx.unit(a.u)
					var hp: Vector2 = _chest(u) if u != null else Vector2(a.p)
					var al3 := 1.0 - f2
					n.draw_texture_rect(g, Rect2(hp - Vector2(30, 30), Vector2(60, 60)), false, Color(MINT, 0.5 * al3))
				"pull":
					var c2 := SpearmintFx.unit(a.c)
					var u2 := SpearmintFx.unit(a.u)
					if c2 != null and u2 != null and bool(a.ok):
						var hand := c2.global_position + Vector2(0, -SPEAR_H)
						SpearmintFx.streak(n, _chest(u2), hand, 8.0, 0.0, Color(MINT, 0.35 * (1.0 - f2)), Color(MINT, 0.0))
				"r_flash":
					var al4 := pow(1.0 - f2, 2.0)
					var pr: Vector2 = Vector2(a.p) + Vector2(0, -SPEAR_H)
					n.draw_texture_rect(g, Rect2(pr - Vector2(90, 70), Vector2(180, 140)), false, Color(MINT, 0.7 * al4))
					var dv3: Vector2 = a.dir
					SpearmintFx.needle(n, pr, Vector2(dv3.x, dv3.y * SQ).normalized(), 160.0 * (0.5 + f2), 10.0 * al4 + 2.0, Color(CORE, al4))
					SpearmintFx.ring(n, a.p, 40.0 + 200.0 * f2, 52.0 + 220.0 * f2, Color(MINT, 0.0), Color(MINT, 0.5 * al4))
				"poke_ring":
					var c3 := SpearmintFx.unit(a.c)
					if c3 == null:
						continue
					var rr := (34.0 if a.big else 26.0) + 30.0 * f2
					SpearmintFx.ring(n, c3.global_position, rr - 6.0, rr, Color(MINT, 0.0), Color(MINT, 0.6 * (1.0 - f2)))
				"stun_ice", "chill":
					var u3 := SpearmintFx.unit(a.u)
					if u3 == null:
						continue
					var al5 := 1.0 - f2
					var fp := u3.global_position
					if str(a.k) == "stun_ice":
						for i in 5:
							var an2 := TAU * i / 5.0 + clock * 1.5
							var o2 := Vector2(cos(an2) * 30.0, sin(an2) * 30.0 * SQ)
							SpearmintFx.crystal(n, fp + o2 + Vector2(0, -6), 12.0 * al5 + 4.0, 5.0, -PI * 0.5, Color(FROST, 0.6 * al5), Color(0, 0, 0, 0))
					else:
						SpearmintFx.ring(n, fp, 22.0, 30.0, Color(MINT, 0.0), Color(MINT, 0.35 * al5))
		# his passive frost shell: a faint ice-blue ring on the ground plus a shimmer at chest height, size from the shield
		for id in sm.keys():
			var s2: Dictionary = sm[id]
			var su := SpearmintFx.unit(id)
			if su == null or su.dead or float(s2.shown) < 1.0:
				continue
			var k := clampf(float(s2.shown) / (float(s2.m) * 0.25), 0.15, 1.0)
			var pulse := 0.8 + 0.2 * sin(clock * 4.0)
			var pc := su.global_position
			SpearmintFx.ring(n, pc, 36.0, 44.0 + 6.0 * k, Color(MINT, 0.0), Color(FROST, (0.25 + 0.35 * k) * pulse))
			var ch := _chest(su)
			for i in 3:
				var an3 := clock * 1.2 + TAU * i / 3.0
				var o3 := Vector2(cos(an3) * 34.0, sin(an3) * 12.0 - 10.0)
				SpearmintFx.crystal(n, ch + o3, 8.0 + 4.0 * k, 3.5, -PI * 0.5, Color(FROST, (0.3 + 0.4 * k) * pulse), Color(0, 0, 0, 0))
