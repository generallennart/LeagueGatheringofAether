class_name ScubaFx
extends RefCounted
## Visuals for Scuba (characters/scuba): "heavy water".
##   water   = deep ocean blue bodies with white foam edges, always round and heavy (never Spearmint's mint or frost)
##   bubbles = outlined, wobbling, rising: the passive, the E bubble, the harpoon's trail
##   steel   = harpoon, cable, sparks on terrain
##   lamp    = one warm yellow accent (loaded Q, impacts)
##   blood   = the E bleed, growing drops and a pool under the victim
## Played on every client; the gameplay never reads any of it.
##
##   ScubaFx.play(w, d)   effects sent by ScubaKit as World.fx("scfx", d); d.k is the effect:
##       block {a, full, from}, bleed {u, time, max}, q_load, q_jab {u, len}, q_hit, aa_hit, state {s, e, q},
##       w_fire {dir, len, spd}, w_miss, w_wall {p, to, dur}, w_land, w_hit {u, dur, dir}, w_meet {u, dir}, e_on,
##       r_charge {dur, len, w, dir}, r_dash {dir, len, w, spd, walled}, r_hit {u, to, dur, dir}, r_end
##
## Hitbox truth: the R lane and the harpoon are drawn at their real width in world units (no squash).
## Performance: one layer per world with three canvas items (ground, body, additive glow) and plain records; hard caps
## MAX_PARTS / MAX_DECALS, cosmetic particles thin out above SOFT_PARTS.

const DEEP := Color(0.03, 0.17, 0.36)
const SEA := Color(0.09, 0.42, 0.74)
const SKY := Color(0.45, 0.80, 1.0)
const FOAM := Color(0.93, 0.98, 1.0)
const INK := Color(0.015, 0.05, 0.11)
const STEEL := Color(0.80, 0.86, 0.91)
const STEEL_DK := Color(0.20, 0.25, 0.31)
const LAMP := Color(1.0, 0.78, 0.30)
const YELLOW := Color(1.0, 0.74, 0.10)
const BLOOD := Color(0.78, 0.10, 0.17)
const BLOOD_DK := Color(0.36, 0.02, 0.07)
const DUST := Color(0.55, 0.50, 0.42)
const ROCK := Color(0.36, 0.35, 0.36)

const SQ := 0.62
const GRAV := 1300.0
const MAX_PARTS := 900
const SOFT_PARTS := 300
const MAX_DECALS := 90
const CHAR := "scuba"
const TIP_Z := 52.0        # how high the harpoon flies above the ground

static var _fx := {}


static func get_fx(w: World) -> ScLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _fx.get(id)
	if not is_instance_valid(f):
		f = ScLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_fx[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		f.event(d)


static func unit(id) -> Unit:
	if Game.world == null or not (id is int or id is float):
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


# ================================================================ drawing helpers ===

static func quad(n: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	if absf((c - a).cross(d - b)) < 0.05:
		return
	# (a primitive, not a polygon: thin or folded quads must not fail to triangulate)
	n.draw_primitive(PackedVector2Array([a, b, c, d]), PackedColorArray([ca, cb, cc, cd]), PackedVector2Array())


## A band from a to b fading to clear at both sides.
static func streak(n: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var s := (b - a).normalized().orthogonal()
	quad(n, a, b, b + s * w1 * 0.5, a + s * w0 * 0.5, c0, c1, Color(c1, 0.0), Color(c0, 0.0))
	quad(n, a, b, b - s * w1 * 0.5, a - s * w0 * 0.5, c0, c1, Color(c1, 0.0), Color(c0, 0.0))


## A hard-edged band.
static func band(n: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, c0: Color, c1: Color) -> void:
	if a.distance_squared_to(b) < 0.01:
		return
	var s := (b - a).normalized().orthogonal()
	quad(n, a + s * w0 * 0.5, b + s * w1 * 0.5, b - s * w1 * 0.5, a - s * w0 * 0.5, c0, c1, c1, c0)


## A ring between radii r0 and r1, squashed by sq (SQ on the ground, 1 facing the camera).
static func ring(n: CanvasItem, c: Vector2, r0: float, r1: float, col_in: Color, col_out: Color, sq := SQ, a0 := 0.0, a1 := TAU, seg := 40) -> void:
	for i in seg:
		var t0 := lerpf(a0, a1, float(i) / seg)
		var t1 := lerpf(a0, a1, float(i + 1) / seg)
		var v0 := Vector2(cos(t0), sin(t0) * sq)
		var v1 := Vector2(cos(t1), sin(t1) * sq)
		quad(n, c + v0 * r0, c + v1 * r0, c + v1 * r1, c + v0 * r1, col_in, col_in, col_out, col_out)


## A foam edge: overlapping round scallops along a polyline.
static func foam(n: CanvasItem, pts: PackedVector2Array, r: float, phase: float, alpha: float) -> void:
	for i in pts.size():
		var k := 0.65 + 0.35 * sin(float(i) * 2.4 + phase)
		n.draw_circle(pts[i], r * k, Color(FOAM, alpha))


## One bubble: a soft body, a bright rim and a highlight.
static func bubble(n: CanvasItem, p: Vector2, r: float, alpha: float) -> void:
	if r < 0.8:
		return
	n.draw_circle(p, r, Color(SKY, 0.20 * alpha))
	n.draw_arc(p, r, 0.0, TAU, 8 + int(r * 0.8), Color(FOAM, 0.85 * alpha), clampf(r * 0.20, 1.0, 2.4), true)
	if r > 2.4:
		n.draw_circle(p + Vector2(-r * 0.36, -r * 0.40), r * 0.24, Color(1, 1, 1, 0.95 * alpha))


## A teardrop with its tip up, height h.
static func drop(n: CanvasItem, c: Vector2, h: float, fill: Color, edge: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -h * 0.62)])
	var r := h * 0.36
	for i in 11:
		var a := lerpf(-0.18 * PI, 1.18 * PI, float(i) / 10.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r + Vector2(0, h * 0.06))
	n.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	n.draw_polyline(pts, edge, 1.4, true)


## The flying harpoon: shaft, yellow collar and a barbed steel head with its tip at p.
static func harpoon(n: CanvasItem, p: Vector2, dir: Vector2, alpha := 1.0) -> void:
	var s := dir.orthogonal()
	var tail := p - dir * 72.0
	band(n, tail, p - dir * 12.0, 7.0, 7.0, Color(INK, alpha), Color(INK, alpha))
	band(n, tail, p - dir * 12.0, 3.6, 3.6, Color(STEEL, alpha), Color(STEEL, alpha))
	band(n, p - dir * 44.0, p - dir * 37.0, 9.0, 9.0, Color(YELLOW, alpha), Color(YELLOW, alpha))
	var head := PackedVector2Array([p, p - dir * 20.0 + s * 6.0, p - dir * 34.0 + s * 13.0, p - dir * 25.0 + s * 3.5,
		p - dir * 25.0 - s * 3.5, p - dir * 34.0 - s * 13.0, p - dir * 20.0 - s * 6.0])
	var o := PackedVector2Array(head)
	o.append(head[0])
	n.draw_colored_polygon(head, Color(STEEL, alpha))
	n.draw_polyline(o, Color(INK, alpha), 2.0, true)
	band(n, p - dir * 24.0, p - dir * 4.0, 2.5, 1.0, Color(1, 1, 1, alpha), Color(1, 1, 1, alpha))


## The Big One: a whale shark seen from above, nose at +dir. len = its whole length, wid = body width.
static func whale(n: CanvasItem, c: Vector2, dir: Vector2, len: float, wid: float, swim: float, alpha: float) -> void:
	var s := dir.orthogonal()
	var at := func(x: float, y: float) -> Vector2:
		var bend := sin(swim - x * 3.6) * 0.075 * clampf(0.45 - x, 0.0, 1.0)
		return c + dir * x * len + s * (y * wid + bend * len)
	var prof := [[0.500, 0.00], [0.492, 0.20], [0.470, 0.33], [0.420, 0.43], [0.320, 0.50], [0.180, 0.50], [0.030, 0.41], [-0.110, 0.28],
		[-0.230, 0.16], [-0.330, 0.085], [-0.400, 0.060]]
	for layer in 2:
		var k := 1.0 if layer == 1 else 1.09
		var col := Color(INK, 0.55 * alpha) if layer == 0 else Color(DEEP, 0.88 * alpha)
		for side: float in [1.0, -1.0]:
			# pectoral fin, second fin, tail fluke
			n.draw_colored_polygon(PackedVector2Array([at.call(0.24, 0.40 * side), at.call(0.10, 0.98 * side * k), at.call(0.045, 0.97 * side * k), at.call(0.09, 0.40 * side)]), col)
			n.draw_colored_polygon(PackedVector2Array([at.call(-0.16, 0.16 * side), at.call(-0.25, 0.40 * side * k), at.call(-0.27, 0.12 * side)]), col)
			n.draw_colored_polygon(PackedVector2Array([at.call(-0.37, 0.02 * side), at.call(-0.52 * k, 0.60 * side * k), at.call(-0.485, 0.20 * side), at.call(-0.44, 0.0)]), col)
		for i in prof.size() - 1:
			var p0: Array = prof[i]
			var p1: Array = prof[i + 1]
			quad(n, at.call(p0[0], p0[1] * k), at.call(p1[0], p1[1] * k), at.call(p1[0], -p1[1] * k), at.call(p0[0], -p0[1] * k), col, col, col, col)
	# lit back, pale spots in rows, the wide mouth line
	for i in range(2, prof.size() - 1):
		var q0: Array = prof[i]
		var q1: Array = prof[i + 1]
		var cc := Color(SEA, 0.55 * alpha)
		quad(n, at.call(q0[0], q0[1] * 0.55), at.call(q1[0], q1[1] * 0.55), at.call(q1[0], -q1[1] * 0.55), at.call(q0[0], -q0[1] * 0.55), cc, cc, cc, cc)
	for i in 11:
		var x := 0.36 - 0.066 * i
		var hw := 0.40 * (1.0 - pow(clampf((0.18 - x) / 0.60, 0.0, 1.0), 1.3))
		for j in 5:
			var y := (float(j) - 2.0 + (0.5 if i % 2 == 0 else 0.0)) * 0.42 * hw
			if absf(y) < hw:
				n.draw_circle(at.call(x, y), (3.6 - 0.16 * i) * wid / 200.0, Color(SKY.lerp(FOAM, 0.5), 0.85 * alpha))
	n.draw_polyline(PackedVector2Array([at.call(0.462, 0.30), at.call(0.480, 0.15), at.call(0.484, 0.0), at.call(0.480, -0.15), at.call(0.462, -0.30)]), Color(FOAM, 0.75 * alpha), 3.0, true)
	for side2: float in [1.0, -1.0]:
		n.draw_circle(at.call(0.415, 0.40 * side2), 4.5 * wid / 200.0, Color(LAMP, alpha))


# ================================================================ the layer ===

class ScLayer extends Node2D:
	var world: World
	var parts: Array = []      # particles {k, p, z, v, vz, t, life, s, col, drag, g, ph}
	var anims: Array = []      # timed shapes {k, t, dur, ...}
	var decals: Array = []     # ground marks
	var sc := {}               # Scuba id -> {d, at, e_shown, q_shown, ...}
	var cable := {}            # Scuba id -> the harpoon in flight / hooked
	var bleeds := {}           # victim id -> {until, max, shown, pop}
	var rng := RandomNumberGenerator.new()
	var ground: DrawNode
	var body: DrawNode
	var glow: DrawNode
	var tex: Texture2D
	var clock := 0.0
	var last_block := -1.0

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
	## kind: "bubble" (outlined, wobbles upward, pops), "drop" (water or blood: arcs and lands), "foam" (soft white puff),
	## "spark" (additive streak), "rock" (terrain chip), "dust" (ground puff).
	func _add(kind: String, p: Vector2, z: float, v: Vector2, vz: float, life_s: float, size: float, col: Color, extra := {}) -> void:
		if parts.size() > SOFT_PARTS and rng.randf() < float(parts.size() - SOFT_PARTS) / SOFT_PARTS * 1.2:
			return
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var q := {"k": kind, "p": p, "z": z, "v": v, "vz": vz, "t": 0.0, "life": life_s, "s": size, "col": col, "drag": 1.0,
			"g": GRAV if kind in ["drop", "rock"] else 0.0, "ph": rng.randf() * TAU}
		q.merge(extra, true)
		parts.append(q)

	func _bubbles(p: Vector2, z: float, n: int, r: float, size := 5.0, rise := 70.0, burst := 40.0) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("bubble", p + Vector2(cos(a), sin(a) * SQ) * rng.randf() * r, z + rng.randf_range(-r, r) * 0.4,
				Vector2(cos(a), sin(a) * SQ) * burst * rng.randf_range(0.3, 1.2), rise * rng.randf_range(0.6, 1.4), rng.randf_range(0.45, 0.95),
				size * rng.randf_range(0.45, 1.25), FOAM, {"drag": 2.2})

	func _spray(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, up := 260.0, size := 1.0, col := SKY) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("drop", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.3, 1.0), up * rng.randf_range(0.4, 1.2), rng.randf_range(0.4, 0.8),
				rng.randf_range(2.0, 4.2) * size, col if rng.randf() < 0.55 else (FOAM if col != BLOOD else BLOOD), {"drag": 1.0})

	func _foam(p: Vector2, z: float, n: int, r: float, life_s := 0.5, alpha := 0.8, push := 60.0) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("foam", p + Vector2(cos(a), sin(a) * SQ) * rng.randf() * r * 0.5, z, Vector2(cos(a), sin(a) * SQ) * push * rng.randf_range(0.3, 1.0),
				rng.randf_range(5, 35), life_s * rng.randf_range(0.7, 1.3), r * rng.randf_range(0.30, 0.55), Color(FOAM, alpha), {"drag": 2.6})

	func _sparks(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, col := LAMP) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("spark", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.4, 1.0), rng.randf_range(0, 160), rng.randf_range(0.15, 0.32),
				rng.randf_range(1.4, 2.4), col, {"drag": 3.0, "g": 600.0})

	func _dust(p: Vector2, n: int, r: float, dir := Vector2.ZERO, speed := 90.0) -> void:
		for i in n:
			var a := rng.randf() * TAU if dir == Vector2.ZERO else dir.angle() + rng.randf_range(-0.9, 0.9)
			_add("dust", p + Vector2(cos(a), sin(a) * SQ) * rng.randf() * r * 0.4, rng.randf_range(0, 10), Vector2(cos(a), sin(a) * SQ) * rng.randf_range(0.4, 1.0) * speed,
				rng.randf_range(10, 40), rng.randf_range(0.5, 0.9), rng.randf_range(10, 20) * r / 40.0, Color(DUST, 0.5), {"drag": 2.6})

	func _puddle(p: Vector2, r: float, life_s: float) -> void:
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		var blobs := []
		for i in 5:
			var a := rng.randf() * TAU
			blobs.append([Vector2(cos(a), sin(a) * SQ) * r * rng.randf_range(0.5, 1.1), r * rng.randf_range(0.2, 0.5)])
		decals.append({"k": "puddle", "p": p, "r": r, "t": 0.0, "life": life_s, "b": blobs})

	func _anim(k: String, dur: float, extra: Dictionary) -> void:
		var a := {"k": k, "t": 0.0, "dur": dur}
		a.merge(extra, true)
		anims.append(a)

	# ------------------------------------------------------------- anchors ---
	func _socket(u: Unit, nm: String, fallback: Vector2) -> Vector2:
		if u == null:
			return Vector2.INF
		var s := u.socket(nm)
		return s if s != Vector2.INF else u.global_position + fallback

	func _chest(u: Unit) -> Vector2:
		if u == null:
			return Vector2.INF
		var s := u.socket("chest")
		if s != Vector2.INF:
			return s
		var top := 100.0
		if u.sprite_info != null:
			top = float(u.sprite_info.get("top", 100.0)) * float(u.sprite_info.get("scale", 1.0)) * float(u.stats.get("size", 1.0))
		return u.global_position + Vector2(0, -clampf(top * 0.45, 28.0, 90.0))

	## The middle of his whole body, tanks and fins included (what the pressure bubble encloses).
	func _body(u: Unit) -> Vector2:
		var ch := _chest(u)
		return Vector2(lerpf(u.global_position.x, ch.x, 0.3), minf(u.global_position.y - 58.0, lerpf(ch.y, u.global_position.y - 58.0, 0.6)))

	func _muzzle(u: Unit) -> Vector2:
		return _socket(u, "muzzle", Vector2.from_angle(u.face_angle) * 50.0 + Vector2(0, -60)) if u != null else Vector2.INF

	func _shown(u: Unit) -> bool:
		return u != null and not u.dead and u.is_visible_in_tree()

	# --------------------------------------------------------------- events ---
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var cid := int(d.get("c", 0))
		var c := ScubaFx.unit(cid)
		var u := ScubaFx.unit(d.get("u", 0))
		var dir: Vector2 = Vector2(d.get("dir", Vector2.ZERO)).normalized()
		if dir == Vector2.ZERO and c != null:
			dir = (p - c.global_position).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.from_angle(c.face_angle) if c != null else Vector2.RIGHT
		var hp := _chest(u) if u != null else p + Vector2(0, -50)
		match k:
			"block":
				if not _shown(c):
					return
				var a := float(d.get("a", 10.0))
				var from: Vector2 = d.get("from", c.global_position + Vector2(rng.randf_range(-1, 1), 1))
				var away := (from - c.global_position).normalized()
				var ang := Vector2(away.x, away.y * SQ).angle()
				var full: bool = bool(d.get("full", false))
				_anim("glint", 0.26 if not full else 0.36, {"c": cid, "ang": ang, "full": full, "k2": clampf(a / 45.0, 0.45, 1.3)})
				var at := _chest(c) + Vector2(away.x, away.y * SQ) * 42.0
				_bubbles(at, 0.0, clampi(int(1 + a / 12.0), 2, 6) + (3 if full else 0), 14.0, 4.5 + a * 0.05, 80.0, 60.0)
				if clock - last_block > 0.35:
					last_block = clock
					_sound("block", -17.0, c.global_position)
			"bleed":
				if u == null:
					return
				var b: Dictionary = bleeds.get(int(d.u), {"shown": 0.0, "drip": 0.0})
				b.until = clock + float(d.get("time", 2.0))
				b.max = float(d.get("max", 12.0))
				b.pop = 1.0
				bleeds[int(d.u)] = b
				_spray(p, 55.0, dir, 5 + int(float(d.get("time", 2.0))), 170.0, 1.0, 200.0, 0.9, BLOOD)
			"q_load":
				if c != null:
					_sound("q_load", -9.0, c.global_position)
					_bubbles(_socket(c, "gun_back", Vector2(-10, -60)), 0.0, 5, 10.0, 4.0, 50.0, 90.0)
			"q_jab":
				_anim("jab", 0.22, {"c": cid, "u": int(d.get("u", 0))})
				if float(d.get("len", 0.0)) > 5.0:
					_foam(p, 6.0, 6, 34.0, 0.45, 0.6)
					_dust(p, 4, 34.0, -dir, 130.0)
			"q_hit":
				_anim("burst", 0.42, {"p": hp, "g": p, "dir": Vector2(dir.x, dir.y * SQ).normalized()})
				_spray(p, 55.0, dir, 14, 330.0, 0.8, 260.0, 1.15)
				_bubbles(hp, 0.0, 12, 26.0, 7.0, 95.0, 150.0)
				_foam(hp, 0.0, 5, 34.0, 0.35, 0.7, 120.0)
				_sparks(hp, 0.0, dir, 6, 420.0, 0.5)
				_puddle(p, 30.0, 1.8)
				_sound("q_hit", -4.0, p)
			"aa_hit":
				_anim("chip", 0.20, {"p": hp + Vector2(rng.randf_range(-6, 6), rng.randf_range(-8, 8)), "ang": Vector2(dir.x, dir.y * SQ).angle()})
				_spray(p, 52.0, dir, 5, 220.0, 0.7, 150.0, 0.8)
				_bubbles(hp, 0.0, 2, 10.0, 3.6, 70.0, 60.0)
				_sound("aa_hit", -11.0, p)
			"state":
				var s: Dictionary = sc.get(cid, {"e_shown": 0.0, "q_shown": 0.0, "wob": 0.0, "hit": 0.0})
				var before := float(s.get("d", {}).get("s", 0.0))
				var now := float(d.get("s", 0.0))
				if now > before + 1.0:
					s.top = now
				elif now < before - 0.5:
					s.hit = 1.0
				if before > 0.0 and now <= 0.0 and _shown(c):
					var ch := _chest(c)
					_anim("pop", 0.34, {"c": cid})
					for i in 18:
						var an := TAU * i / 18.0 + rng.randf() * 0.2
						_add("drop", ch + Vector2(cos(an) * 66.0, sin(an) * 72.0), 0.0, Vector2(cos(an), sin(an)) * rng.randf_range(60, 190), 0.0,
							rng.randf_range(0.25, 0.45), rng.randf_range(2, 4), SKY if i % 2 == 0 else FOAM, {"g": 0.0, "drag": 2.5})
					_bubbles(ch, 0.0, 8, 60.0, 5.0)
					_sound("e_pop", -9.0, c.global_position)
				s.d = d
				s.at = clock
				sc[cid] = s
			"w_fire":
				var len := float(d.get("len", 650.0))
				cable[cid] = {"phase": "fly", "p0": p, "dir": dir, "len": len, "spd": maxf(float(d.get("spd", 1800.0)), 100.0), "t": 0.0, "tip": p, "trail": 0.0, "age": 0.0}
				var mz := _muzzle(c)
				if mz != Vector2.INF:
					var sd := Vector2(dir.x, dir.y).normalized()
					_anim("muzzle", 0.16, {"p": mz, "dir": sd})
					_foam(mz, 0.0, 5, 18.0, 0.3, 0.8, 90.0)
					_bubbles(mz, 0.0, 7, 10.0, 5.0, 60.0, 130.0)
				_sound("w_fire", -5.0, p)
			"w_miss":
				if cable.has(cid):
					var cb: Dictionary = cable[cid]
					cb.phase = "back"
					cb.t = 0.0
					cb.from = cb.tip
			"w_wall":
				var cb2: Dictionary = cable.get(cid, {"trail": 0.0, "dir": dir, "age": 0.0})
				cb2.phase = "wall"
				cb2.t = 0.0
				cb2.tip = p
				cb2.hold = float(d.get("dur", 0.3))
				cable[cid] = cb2
				var back: Vector2 = -Vector2(cb2.dir)
				_anim("crack", 0.9, {"p": p + Vector2(0, -TIP_Z * 0.7), "a0": rng.randf() * TAU})
				for i in 10:
					var an2 := back.angle() + rng.randf_range(-1.1, 1.1)
					_add("rock", p, TIP_Z, Vector2.from_angle(an2) * rng.randf_range(60, 240), rng.randf_range(60, 260), rng.randf_range(0.5, 0.9), rng.randf_range(3, 7), ROCK)
				_sparks(p + Vector2(0, -TIP_Z), 0.0, back, 12, 460.0, 0.9)
				_dust(p, 8, 46.0, back, 130.0)
				_sound("w_wall", -5.0, p)
			"w_land":
				if c != null:
					_foam(c.global_position, 4.0, 7, 44.0, 0.45, 0.6, 130.0)
					_dust(c.global_position, 8, 50.0, Vector2.ZERO, 150.0)
					_spray(c.global_position, 6.0, dir, 7, 200.0, PI, 190.0)
					_sound("land", -9.0, c.global_position)
			"w_hit":
				var cb3: Dictionary = cable.get(cid, {"trail": 0.0, "age": 0.0})
				cb3.phase = "hook"
				cb3.dir = dir
				cb3.t = 0.0
				cb3.u = int(d.get("u", 0))
				cb3.tip = p
				cb3.hold = float(d.get("dur", 0.2)) + 0.05
				cable[cid] = cb3
				_anim("burst", 0.34, {"p": hp, "g": p, "dir": Vector2(dir.x, dir.y * SQ).normalized(), "small": true})
				_spray(p, 55.0, dir, 10, 300.0, 0.7, 220.0)
				_spray(p, 55.0, dir, 5, 200.0, 0.8, 180.0, 0.9, BLOOD)
				_bubbles(hp, 0.0, 8, 22.0, 6.0, 80.0, 110.0)
				_sound("w_hit", -4.0, p)
			"w_meet":
				cable.erase(cid)
				var mid := p + Vector2(0, -48)
				_anim("clash", 0.4, {"p": mid, "g": p, "dir": Vector2(dir.x, dir.y * SQ).normalized()})
				_foam(p, 10.0, 9, 46.0, 0.5, 0.75, 190.0)
				_bubbles(mid, 0.0, 9, 30.0, 6.5, 80.0, 170.0)
				_dust(p, 6, 50.0, Vector2.ZERO, 170.0)
				_sound("clash", -5.0, p)
			"e_on":
				if c != null:
					_anim("e_on", 0.45, {"c": cid})
					_bubbles(_chest(c), 0.0, 14, 50.0, 6.5, 90.0, 60.0)
					_sound("e_on", -6.0, c.global_position)
			"r_charge":
				_anim("charge", float(d.get("dur", 0.5)) + 0.06, {"c": cid, "len": float(d.get("len", 1000.0)), "w": float(d.get("w", 250.0)), "dir": dir})
				_sound("r_charge", -5.0, p)
			"r_dash":
				for a2 in anims:
					if a2.k == "charge" and int(a2.c) == cid:
						a2.t = a2.dur
				var ln := float(d.get("len", 1000.0))
				var spd := maxf(float(d.get("spd", 1600.0)), 100.0)
				_anim("wave", ln / spd + 1.0, {"p": p, "dir": dir, "len": ln, "w": float(d.get("w", 250.0)), "spd": spd, "c": cid, "walled": bool(d.get("walled", false)), "acc": 0.0})
				_foam(p, 8.0, 12, 80.0, 0.6, 0.8, 200.0)
				_spray(p, 10.0, -dir, 14, 300.0, 0.9, 300.0, 1.2)
				_sound("r_dash", -2.0, p)
			"r_hit":
				var to: Vector2 = d.get("to", p)
				_anim("sweep", 0.45, {"a": p, "b": to, "dir": dir})
				_anim("column", 0.5, {"p": to, "u": int(d.get("u", 0))})
				_spray(to, 10.0, dir, 14, 260.0, PI, 380.0, 1.2)
				_bubbles(to, 40.0, 10, 34.0, 6.5, 110.0, 90.0)
				_sound("r_hit", -4.0, to)
			"r_end":
				_anim("crash", 0.55, {"p": p, "dir": dir})
				_foam(p + dir * 40.0, 8.0, 14, 90.0, 0.7, 0.8, 240.0)
				_spray(p + dir * 40.0, 8.0, dir, 22, 380.0, 1.3, 360.0, 1.3)
				_bubbles(p, 20.0, 12, 70.0, 7.0, 90.0, 140.0)
				_puddle(p + dir * 30.0, 70.0, 2.4)
				_sound("land", -5.0, p)

	func _sound(file: String, vol: float, at: Vector2) -> void:
		if world == null or not world.has_method("_load_sound"):
			return
		var stream = world._load_sound(CHAR, "sounds/%s.ogg" % file)
		if stream == null:
			return
		var pl := AudioStreamPlayer2D.new()
		pl.stream = stream
		pl.volume_db = vol
		pl.pitch_scale = rng.randf_range(0.95, 1.06)
		pl.max_distance = 2600.0
		add_child(pl)
		pl.global_position = at
		pl.finished.connect(pl.queue_free)
		pl.play()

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
			q.v *= exp(-float(q.drag) * delta)
			q.p += q.v * delta
			q.vz -= float(q.g) * delta
			q.z += q.vz * delta
			if float(q.g) > 0.0 and q.z < 0.0:
				if q.k == "drop":
					if decals.size() < MAX_DECALS and rng.randf() < 0.35:
						decals.append({"k": "spot", "p": q.p, "r": float(q.s) * rng.randf_range(1.2, 2.0), "t": 0.0, "life": rng.randf_range(0.8, 1.6),
							"col": BLOOD_DK if Color(q.col).r > Color(q.col).b else DEEP})
					parts.remove_at(i)
					continue
				q.z = 0.0
				q.vz = -q.vz * 0.3
				q.v *= 0.5
			i += 1
		_age(anims, delta, "dur")
		_age(decals, delta, "life")
		_step_cables(delta)
		_step_waves(delta)
		_step_states(delta)
		_step_bleeds(delta)
		body.queue_redraw()
		ground.queue_redraw()
		glow.queue_redraw()

	func _age(list: Array, delta: float, key: String) -> void:
		var i := 0
		while i < list.size():
			list[i].t += delta
			if float(list[i].t) >= float(list[i][key]):
				list.remove_at(i)
			else:
				i += 1

	func _step_cables(delta: float) -> void:
		for id in cable.keys():
			var h: Dictionary = cable[id]
			var c := ScubaFx.unit(id)
			h.t += delta
			h.age = float(h.age) + delta
			if c == null or c.dead or float(h.age) > 4.0:
				cable.erase(id)
				continue
			match str(h.phase):
				"fly":
					h.tip = Vector2(h.p0) + Vector2(h.dir) * minf(float(h.spd) * float(h.t), float(h.len))
					h.trail = float(h.trail) + delta
					while float(h.trail) > 0.014:
						h.trail = float(h.trail) - 0.014
						_add("bubble", Vector2(h.tip) - Vector2(h.dir) * rng.randf_range(20, 70) + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5)), TIP_Z,
							Vector2(h.dir) * 40.0, rng.randf_range(20, 60), rng.randf_range(0.35, 0.7), rng.randf_range(2.4, 5.5), FOAM, {"drag": 2.0})
				"wall":
					if float(h.t) > float(h.hold) + 0.12:
						cable.erase(id)
				"hook":
					var u := ScubaFx.unit(h.get("u", 0))
					if u != null:
						h.tip = u.global_position
					if float(h.t) > float(h.hold) + 0.1:
						cable.erase(id)
				"back":
					var k := clampf(float(h.t) / 0.22, 0.0, 1.0)
					h.tip = Vector2(h.from).lerp(c.global_position + Vector2(h.dir) * 60.0, k * k)
					if k >= 1.0:
						cable.erase(id)
			# reeled in: he throws up a wake
			if str(h.phase) in ["wall", "hook"] and _shown(c) and rng.randf() < delta * 60.0:
				_add("bubble", _chest(c) + Vector2(rng.randf_range(-24, 24), rng.randf_range(-10, 30)), 0.0, -Vector2(h.dir) * 60.0, rng.randf_range(10, 50), 0.5, rng.randf_range(2.5, 6), FOAM, {"drag": 2.0})
				_foam(c.global_position, 4.0, 1, 34.0, 0.4, 0.5, 40.0)

	func _step_waves(delta: float) -> void:
		for a in anims:
			if a.k != "wave":
				continue
			var run: float = float(a.len) / float(a.spd)
			if float(a.t) > run:
				continue
			var dir: Vector2 = a.dir
			var s := dir.orthogonal()
			var at: Vector2 = Vector2(a.p) + dir * float(a.spd) * float(a.t)
			a.acc = float(a.acc) + delta
			while float(a.acc) > 0.012:
				a.acc = float(a.acc) - 0.012
				var side := 1.0 if rng.randf() < 0.5 else -1.0
				var hw := float(a.w) * 0.5
				# spray thrown up along both edges and drawn INWARD: the water pulls to the middle
				var q: Vector2 = at + dir * rng.randf_range(-60, 90) + s * side * hw * rng.randf_range(0.75, 1.0)
				_add("drop", q, rng.randf_range(0, 20), -s * side * rng.randf_range(60, 260) + dir * 260.0, rng.randf_range(120, 330), 0.6, rng.randf_range(2.5, 5), SKY if rng.randf() < 0.5 else FOAM)
				if rng.randf() < 0.5:
					_add("foam", q, 4.0, -s * side * rng.randf_range(120, 260), 10.0, 0.5, rng.randf_range(12, 24), Color(FOAM, 0.6), {"drag": 2.0})
				if rng.randf() < 0.4:
					_add("bubble", at + s * rng.randf_range(-hw, hw), rng.randf_range(0, 40), dir * 120.0, 60.0, 0.6, rng.randf_range(3, 8), FOAM, {"drag": 2.0})

	func _step_states(delta: float) -> void:
		for id in sc.keys():
			var s: Dictionary = sc[id]
			var c := ScubaFx.unit(id)
			if c == null:
				sc.erase(id)
				continue
			var d: Dictionary = s.d
			var alive: bool = not c.dead and clock - float(s.at) < 9.0
			s.e_shown = move_toward(float(s.e_shown), 1.0 if alive and float(d.get("s", 0.0)) > 0.0 else 0.0, delta * (5.0 if float(d.get("s", 0.0)) > 0.0 else 12.0))
			s.q_shown = move_toward(float(s.q_shown), 1.0 if alive and int(d.get("q", 0)) == 1 else 0.0, delta * 7.0)
			s.hit = move_toward(float(s.hit), 0.0, delta * 4.0)
			if not _shown(c):
				continue
			if rng.randf() < delta * 3.2 * (1.0 if fmod(clock, 3.4) < 0.7 else 0.0) * 3.0:
				# he breathes out: a little string of bubbles from the regulator
				_add("bubble", _socket(c, "mouth", Vector2(0, -92)), 0.0, Vector2(rng.randf_range(-10, 10), 0), rng.randf_range(45, 75), 0.9, rng.randf_range(1.8, 4.0), FOAM, {"drag": 1.0})
			if float(d.get("e", 0.0)) - (clock - float(s.at)) > 0.0 and alive and rng.randf() < delta * 9.0:
				_add("bubble", _socket(c, "valve", Vector2(0, -80)) + Vector2(rng.randf_range(-14, 14), 0), 0.0, Vector2(rng.randf_range(-14, 14), 0), rng.randf_range(50, 90), 0.7, rng.randf_range(2.2, 5.0), FOAM, {"drag": 1.0})

	func _step_bleeds(delta: float) -> void:
		for id in bleeds.keys():
			var b: Dictionary = bleeds[id]
			var u := ScubaFx.unit(id)
			var left := float(b.until) - clock
			if u == null or u.dead or left <= -0.25:
				bleeds.erase(id)
				continue
			b.pop = move_toward(float(b.pop), 0.0, delta * 4.0)
			var k := clampf(left / float(b.max), 0.0, 1.0)
			b.shown = move_toward(float(b.shown), k, delta * 1.8)
			if not u.is_visible_in_tree():
				continue
			# drips: more and bigger the longer it will last
			b.drip = float(b.drip) + delta * (3.0 + 20.0 * k)
			while float(b.drip) >= 1.0:
				b.drip = float(b.drip) - 1.0
				_add("drop", u.global_position + Vector2(rng.randf_range(-18, 18), rng.randf_range(-6, 6)), rng.randf_range(35, 65), Vector2(rng.randf_range(-25, 25), 0), rng.randf_range(-20, 60),
					0.6, 2.2 + 2.4 * k, BLOOD)

	# ----------------------------------------------------------------- draw ---
	func _draw_ground(n: DrawNode) -> void:
		for dc in decals:
			var f: float = clampf(1.0 - float(dc.t) / float(dc.life), 0.0, 1.0)
			var al := minf(f * 2.0, 1.0)
			if str(dc.k) == "spot":
				n.draw_set_transform(dc.p, 0.0, Vector2(1.0, SQ))
				n.draw_circle(Vector2.ZERO, float(dc.r), Color(dc.col, al * 0.55))
				n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				var g := minf(float(dc.t) / 0.12, 1.0)
				var blobs := [[Vector2.ZERO, float(dc.r)]]
				blobs.append_array(dc.b)
				for b in blobs:
					n.draw_set_transform(Vector2(dc.p) + Vector2(b[0]) * g, 0.0, Vector2(1.0, SQ))
					n.draw_circle(Vector2.ZERO, float(b[1]) * g, Color(DEEP, al * 0.38))
				n.draw_set_transform(Vector2(dc.p) + Vector2(-4, -3), 0.0, Vector2(1.0, SQ))
				n.draw_arc(Vector2.ZERO, float(dc.r) * 0.6 * g, PI * 1.05, PI * 1.6, 12, Color(FOAM, al * 0.45), 2.0, true)
				n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for id in bleeds.keys():
			_draw_bleed(n, ScubaFx.unit(id), bleeds[id])
		for a in anims:
			var f2 := float(a.t) / float(a.dur)
			match str(a.k):
				"charge":
					_draw_charge(n, a, f2)
				"wave":
					_draw_wave(n, a)
				"burst":
					var r := (34.0 if a.has("small") else 78.0)
					var g2 := 1.0 - pow(1.0 - f2, 3.0)
					ScubaFx.ring(n, a.g, r * g2 * 0.72, r * g2, Color(SEA, 0.0), Color(FOAM, 0.75 * (1.0 - f2)))
				"clash", "crash":
					var r2 := 95.0 if a.k == "clash" else 170.0
					var g3 := 1.0 - pow(1.0 - f2, 3.0)
					ScubaFx.ring(n, a.p if a.k == "crash" else a.g, r2 * g3 * 0.68, r2 * g3, Color(SEA, 0.0), Color(FOAM, 0.8 * (1.0 - f2)))
					ScubaFx.ring(n, a.p if a.k == "crash" else a.g, r2 * g3, r2 * g3 + 5.0, Color(DEEP, 0.7 * (1.0 - f2)), Color(DEEP, 0.0))
				"sweep":
					# the current that drags a victim onto the line
					var aa: Vector2 = a.a
					var bb: Vector2 = a.b
					var fade := 1.0 - f2
					if aa.distance_to(bb) > 8.0:
						var dv := (bb - aa).normalized()
						var s := dv.orthogonal()
						for j in 5:
							var o := s * (float(j) - 2.0) * 15.0
							ScubaFx.streak(n, aa - dv * 30.0 + o, bb + o * 0.3, 3.0, 12.0, Color(FOAM, 0.0), Color(FOAM, 0.85 * fade))
				"e_on":
					var c := ScubaFx.unit(a.c)
					if c != null:
						var g4 := 1.0 - pow(1.0 - f2, 3.0)
						ScubaFx.ring(n, c.global_position, 105.0 * g4 * 0.75, 105.0 * g4, Color(SKY, 0.0), Color(FOAM, 0.7 * (1.0 - f2)))

	## The bleed: a pool that widens with the remaining time and six drops, one for every 2 seconds left.
	func _draw_bleed(n: DrawNode, u: Unit, b: Dictionary) -> void:
		if not _shown(u):
			return
		var k := float(b.shown)
		var p := u.global_position
		var r := u.radius * (0.55 + 0.75 * k)
		n.draw_set_transform(p, 0.0, Vector2(1.0, SQ))
		n.draw_circle(Vector2.ZERO, r, Color(BLOOD_DK, 0.30 + 0.35 * k))
		n.draw_circle(Vector2(-r * 0.1, -r * 0.06), r * 0.72, Color(BLOOD, 0.22 + 0.25 * k))
		var wv := fposmod(clock * 1.3, 1.0)
		n.draw_arc(Vector2.ZERO, r * (0.3 + 0.7 * wv), 0.0, TAU, 32, Color(1.0, 0.55, 0.6, 0.45 * (1.0 - wv)), 2.0, true)
		n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var left := maxf(float(b.until) - clock, 0.0)
		var cnt := int(roundf(float(b.max) / 2.0))
		for i in cnt:
			var fill := clampf(left / 2.0 - float(i), 0.0, 1.0)
			var an := lerpf(PI * 0.86, PI * 0.14, (float(i) + 0.5) / cnt)
			var q := p + Vector2(cos(an) * (u.radius + 26.0), sin(an) * (u.radius + 26.0) * SQ)
			var h := 20.0 + (7.0 * float(b.pop) if fill > 0.0 else 0.0)
			ScubaFx.drop(n, q, h, Color(INK, 0.55) if fill <= 0.0 else Color(BLOOD.lerp(Color(1, 0.35, 0.4), float(b.pop)), 0.45 + 0.55 * fill), Color(1.0, 0.6, 0.65, 0.45) if fill <= 0.0 else Color(INK, 0.95))

	func _lane(p: Vector2, dir: Vector2, x: float, y: float) -> Vector2:
		return p + dir * x + dir.orthogonal() * y

	func _draw_charge(n: DrawNode, a: Dictionary, f: float) -> void:
		var c := ScubaFx.unit(a.c)
		if c == null:
			return
		var p := c.global_position
		var dir: Vector2 = a.dir
		var hw := float(a.w) * 0.5
		var ln := float(a.len)
		var fill := ln * (1.0 - pow(1.0 - f, 2.0))
		# the lane floods from him outward; its foam edges are the real width
		var al := minf(f * 6.0, 1.0)
		ScubaFx.quad(n, _lane(p, dir, 0, -hw), _lane(p, dir, ln, -hw), _lane(p, dir, ln, hw), _lane(p, dir, 0, hw), Color(SEA, 0.16 * al), Color(SEA, 0.08 * al), Color(SEA, 0.08 * al), Color(SEA, 0.16 * al))
		ScubaFx.quad(n, _lane(p, dir, 0, -hw), _lane(p, dir, fill, -hw), _lane(p, dir, fill, hw), _lane(p, dir, 0, hw), Color(SEA, 0.34 * al), Color(SEA, 0.34 * al), Color(SEA, 0.34 * al), Color(SEA, 0.34 * al))
		ScubaFx.quad(n, _lane(p, dir, maxf(fill - 130.0, 0.0), -hw), _lane(p, dir, fill, -hw), _lane(p, dir, fill, hw), _lane(p, dir, maxf(fill - 130.0, 0.0), hw), Color(FOAM, 0.0), Color(FOAM, 0.32 * al * (1.0 - f)), Color(FOAM, 0.32 * al * (1.0 - f)), Color(FOAM, 0.0))
		for side: float in [1.0, -1.0]:
			ScubaFx.band(n, _lane(p, dir, 0, hw * side), _lane(p, dir, ln, hw * side), 7.0, 7.0, Color(INK, 0.30 * al), Color(INK, 0.30 * al))
			ScubaFx.band(n, _lane(p, dir, 0, hw * side), _lane(p, dir, ln, hw * side), 3.5, 3.5, Color(FOAM, 0.75 * al), Color(FOAM, 0.75 * al))
			# currents running from the edges to the middle line: what the wave will do
			for i in 9:
				var x := ln * (float(i) + 0.5) / 9.0
				if x > fill:
					break
				var k := fposmod(f * 2.2 + float(i) * 0.13, 1.0)
				var y0 := hw * side * (1.0 - k * 0.85)
				ScubaFx.streak(n, _lane(p, dir, x, y0 + 26.0 * side), _lane(p, dir, x + 14.0, y0), 2.0, 11.0, Color(FOAM, 0.0), Color(FOAM, 0.7 * al * (1.0 - k * 0.6)))
		ScubaFx.band(n, _lane(p, dir, ln, -hw), _lane(p, dir, ln, hw), 4.0, 4.0, Color(FOAM, 0.55 * al), Color(FOAM, 0.55 * al))
		# the Big One rises under him
		ScubaFx.whale(n, p - dir * 40.0, dir, 330.0 * (0.6 + 0.4 * f), 150.0 * (0.6 + 0.4 * f), clock * 9.0, 0.55 * f)

	func _draw_wave(n: DrawNode, a: Dictionary) -> void:
		var p: Vector2 = a.p
		var dir: Vector2 = a.dir
		var hw := float(a.w) * 0.5
		var ln := float(a.len)
		var run: float = ln / float(a.spd)
		var t := float(a.t)
		var x1 := minf(float(a.spd) * t, ln)
		var after := maxf(t - run, 0.0)
		var fade := clampf(1.0 - after / 1.0, 0.0, 1.0)
		# the flooded lane: narrows toward the middle line while it drains
		var w1 := hw * (0.25 + 0.75 * fade)
		var seg := maxi(int(x1 / 60.0), 1)
		for i in seg:
			var xa := x1 * i / seg
			var xb := x1 * (i + 1) / seg
			var ya := w1 + 6.0 * sin(xa * 0.03 + clock * 6.0)
			var yb := w1 + 6.0 * sin(xb * 0.03 + clock * 6.0)
			var k := (0.30 + 0.45 * float(i + 1) / seg) * fade
			for side: float in [1.0, -1.0]:
				ScubaFx.quad(n, _lane(p, dir, xa, 0), _lane(p, dir, xb, 0), _lane(p, dir, xb, yb * side), _lane(p, dir, xa, ya * side), Color(SEA, k * 0.8), Color(SEA, k * 0.8), Color(DEEP, k), Color(DEEP, k))
				ScubaFx.band(n, _lane(p, dir, xa, ya * side), _lane(p, dir, xb, yb * side), 9.0, 9.0, Color(FOAM, 0.85 * fade), Color(FOAM, 0.85 * fade))
		for i in int(x1 / 70.0):
			var k2 := fposmod(clock * 2.4 + float(i) * 0.37, 1.0)
			for side2: float in [1.0, -1.0]:
				var y := w1 * side2 * (1.0 - 0.9 * k2)
				ScubaFx.streak(n, _lane(p, dir, i * 70.0 + 10.0, y + 30.0 * side2 * fade), _lane(p, dir, i * 70.0 + 34.0, y), 2.0, 10.0, Color(FOAM, 0.0), Color(FOAM, 0.75 * fade * (1.0 - k2 * 0.5)))
		# the Big One itself, just under the surface, with a foaming bow wave
		var rise := clampf(t / 0.10, 0.0, 1.0)
		var dive := clampf(1.0 - after / 0.35, 0.0, 1.0)
		if dive > 0.0:
			var at := _lane(p, dir, x1 + 20.0 + 60.0 * (1.0 - dive), 0)
			var big := (0.7 + 0.3 * rise) * (0.75 + 0.25 * dive)
			ScubaFx.whale(n, at, dir, 430.0 * big, hw * 1.5 * big, clock * 22.0, rise * dive)
			if after <= 0.0:
				for layer in 3:
					var pts := PackedVector2Array()
					for i in 17:
						var y2 := (float(i) / 8.0 - 1.0)
						pts.append(_lane(at, dir, 238.0 - 170.0 * y2 * y2 - 13.0 * layer, y2 * hw) - Vector2(0, 9.0 * (2 - layer) * (1.0 - y2 * y2)))
					n.draw_polyline(pts, [Color(DEEP, 0.9), Color(SEA, 0.9), Color(FOAM, 0.95)][layer], [26.0, 18.0, 8.0][layer], true)
					if layer == 2:
						ScubaFx.foam(n, pts, 10.0, clock * 30.0, 0.95)

	func _draw_body(n: DrawNode) -> void:
		for id in cable.keys():
			_draw_cable(n, ScubaFx.unit(id), cable[id])
		for q in parts:
			var f: float = clampf(1.0 - float(q.t) / float(q.life), 0.0, 1.0)
			var sp: Vector2 = Vector2(q.p) - Vector2(0, float(q.z))
			match str(q.k):
				"bubble":
					var r := float(q.s) * (0.55 + 0.45 * minf((1.0 - f) * 5.0, 1.0))
					var at := sp + Vector2(sin(clock * 7.0 + float(q.ph)) * 3.0, 0)
					if f < 0.10:
						n.draw_arc(at, r * 1.5, 0.0, TAU, 12, Color(FOAM, f * 7.0), 1.2, true)    # pop
					else:
						ScubaFx.bubble(n, at, r, 1.0)
				"drop":
					var v := Vector2(q.v.x, q.v.y - float(q.vz))
					var L := clampf(v.length() * 0.026, 0.0, 12.0)
					var col: Color = q.col
					ScubaFx.band(n, sp - v.normalized() * L, sp, 0.0, float(q.s) * 1.7, Color(col, 0.0), Color(col, 0.95))
					n.draw_circle(sp, float(q.s), Color(col, 0.95 * minf(f * 4.0, 1.0)))
				"rock":
					var x := Vector2.from_angle(float(q.ph) + float(q.t) * 9.0) * float(q.s)
					var y := x.orthogonal() * 0.7
					n.draw_colored_polygon(PackedVector2Array([sp + x, sp + y, sp - x * 0.8, sp - y]), Color(q.col, minf(f * 3.0, 1.0)))
				"foam", "dust":
					var r2 := float(q.s) * (0.8 + 1.0 * (1.0 - f))
					var col2: Color = q.col
					n.draw_texture_rect(tex, Rect2(sp - Vector2(r2, r2 * 0.8) * 1.5, Vector2(r2, r2 * 0.8) * 3.0), false, Color(col2, col2.a * 0.62 * minf(f * 1.3, 1.0)))
		for a in anims:
			_draw_shape(n, a, float(a.t) / float(a.dur))
		for id in sc.keys():
			_draw_state(n, ScubaFx.unit(id), sc[id])

	func _draw_cable(n: DrawNode, c: Unit, h: Dictionary) -> void:
		if c == null or not c.is_visible_in_tree():
			return
		var a := _muzzle(c)
		var tip: Vector2 = Vector2(h.tip) - Vector2(0, TIP_Z)
		var u := ScubaFx.unit(h.get("u", 0))
		if str(h.phase) == "hook" and u != null:
			tip = _chest(u)
		var d := tip - a
		if d.length() < 6.0 or (str(h.phase) in ["wall", "hook"] and d.dot(Vector2(h.dir)) < 24.0):
			return      # reeled in: the harpoon is back in the gun
		var dir := d.normalized()
		var s := dir.orthogonal()
		var end := tip - dir * minf(66.0, d.length())
		# loose and rippling while it flies, humming tight once it holds
		var phase := str(h.phase)
		var amp := 7.0 if phase == "fly" else (16.0 if phase == "back" else 9.0 * exp(-float(h.t) * 14.0))
		var pts := PackedVector2Array()
		var seg := 22
		for i in seg + 1:
			var k := float(i) / seg
			var wob := sin(k * (13.0 if phase != "back" else 9.0) - clock * 55.0) * amp * sin(k * PI)
			pts.append(a.lerp(end, k) + s * wob)
		n.draw_polyline(pts, Color(INK, 0.9), 6.0, true)
		n.draw_polyline(pts, STEEL_DK.lerp(STEEL, 0.65), 3.0, true)
		for i in range(1, seg, 2):
			n.draw_line(pts[i], pts[i].lerp(pts[i + 1], 0.55), Color(1, 1, 1, 0.8), 1.4, true)      # the twist of the steel cable
		ScubaFx.harpoon(n, tip + dir * (8.0 if phase == "hook" else 0.0), dir)

	func _draw_shape(n: DrawNode, a: Dictionary, f: float) -> void:
		var out := 1.0 - pow(1.0 - f, 3.0)
		match str(a.k):
			"glint":
				# a slice of the bubble armour lights up where the hit was stopped
				var c := ScubaFx.unit(a.c)
				if not _shown(c):
					return
				var p := _body(c)
				var k := float(a.k2)
				var wide := 0.55 + 0.25 * k + (0.5 if a.full else 0.0)
				var ang := float(a.ang)
				var r := 72.0 + 8.0 * out
				ScubaFx.ring(n, p, r - 14.0 * k, r, Color(SKY, 0.0), Color(FOAM, 0.95 * (1.0 - f)), 1.0, ang - wide, ang + wide, 14)
				ScubaFx.ring(n, p, r, r + 3.0, Color(SEA, 0.8 * (1.0 - f)), Color(SEA, 0.0), 1.0, ang - wide, ang + wide, 14)
			"chip":
				var x := Vector2.from_angle(float(a.ang))
				var y := x.orthogonal()
				var p2: Vector2 = a.p
				for i in 3:
					var dv := (x + y * (float(i) - 1.0) * 0.8).normalized()
					ScubaFx.band(n, p2 + dv * 34.0 * out, p2 + dv * (12.0 + 34.0 * out) * (1.0 if i == 1 else 0.85), 7.0 * (1.0 - f), 0.0, Color(FOAM, 1.0 - f), Color(SKY, 1.0 - f))
			"burst":
				# the pressure burst: a round shock with a hole and spikes thrown forward
				var p3: Vector2 = a.p
				var R := 30.0 if a.has("small") else 58.0
				var r3 := R * (0.35 + 0.65 * out)
				ScubaFx.ring(n, p3, r3 * lerpf(0.2, 0.86, f), r3, Color(SEA, 0.25 * (1.0 - f)), Color(FOAM, 1.0 - f), 1.0)
				ScubaFx.ring(n, p3, r3, r3 + 5.0, Color(INK, 0.6 * (1.0 - f)), Color(INK, 0.0), 1.0)
				var ba: float = Vector2(a.dir).angle()
				for i in 9:
					var an := ba + (float(i) - 4.0) * 0.32
					var v := Vector2.from_angle(an)
					var l := R * (1.25 if i % 2 == 0 else 0.8)
					ScubaFx.band(n, p3 + v * r3 * 0.9, p3 + v * (r3 * 0.9 + l * (1.0 - f)), 9.0 * (1.0 - f), 0.0, Color(FOAM, 1.0 - f), Color(SKY, 0.8 * (1.0 - f)))
			"clash":
				var p4: Vector2 = a.p
				var r4 := 64.0 * (0.4 + 0.6 * out)
				ScubaFx.ring(n, p4, r4 * lerpf(0.3, 0.9, f), r4, Color(SEA, 0.2 * (1.0 - f)), Color(FOAM, 1.0 - f), 1.0)
				var s4 := Vector2(a.dir).orthogonal()
				for sg: float in [1.0, -1.0]:
					ScubaFx.streak(n, p4, p4 + s4 * sg * 110.0 * out, 26.0 * (1.0 - f), 2.0, Color(FOAM, 1.0 - f), Color(SKY, 0.0))
			"muzzle":
				var p5: Vector2 = a.p
				var dv5: Vector2 = a.dir
				ScubaFx.streak(n, p5, p5 + dv5 * 62.0 * (1.0 - f * 0.4), 30.0 * (1.0 - f), 4.0, Color(FOAM, 1.0 - f), Color(SKY, 0.0))
				ScubaFx.ring(n, p5, 16.0 * out, 16.0 * out + 5.0, Color(FOAM, 1.0 - f), Color(FOAM, 0.0), 1.0, 0.0, TAU, 20)
			"jab":
				var cj := ScubaFx.unit(a.c)
				var uj := ScubaFx.unit(a.u)
				if _shown(cj) and uj != null:
					var tip := _socket(cj, "bolt_tip", Vector2.from_angle(cj.face_angle) * 80.0 + Vector2(0, -50))
					var bk := (tip - _socket(cj, "gun_back", Vector2(0, -50))).normalized()
					for i in 3:
						var o := bk.orthogonal() * (float(i) - 1.0) * 11.0
						ScubaFx.streak(n, tip - bk * (120.0 - 26.0 * absf(float(i) - 1.0)) + o, tip + o * 0.3, 1.0, 9.0, Color(SKY, 0.0), Color(FOAM, 0.85 * (1.0 - f)))
			"crack":
				var p6: Vector2 = a.p
				var al := clampf((1.0 - f) * 2.0, 0.0, 1.0)
				n.draw_circle(p6, 4.5, Color(INK, 0.7 * al))
				for i in 5:
					# short cracks with a lit edge, so they read as broken stone
					var v6 := Vector2.from_angle(float(a.a0) + TAU * i / 5.0 + 0.4 * sin(float(i) * 5.0))
					var tip6 := p6 + v6 * (13.0 + 5.0 * (i % 3)) + v6.orthogonal() * (3.0 if i % 2 == 0 else -3.0)
					ScubaFx.band(n, p6 + Vector2(1, 1.5), tip6 + Vector2(1, 1.5), 4.5, 0.0, Color(0.85, 0.88, 0.92, 0.6 * al), Color(0.85, 0.88, 0.92, 0.6 * al))
					ScubaFx.band(n, p6, tip6, 4.5, 0.0, Color(INK, 0.75 * al), Color(INK, 0.75 * al))
			"column":
				# a spout of water under the victim, then a slow whirl while the stun holds
				var u := ScubaFx.unit(a.u)
				var g: Vector2 = u.global_position if u != null else Vector2(a.p)
				var hgt := 130.0 * sin(minf(f * 1.35, 1.0) * PI)
				for i in 5:
					var x7 := (float(i) - 2.0) * 13.0
					var hh := hgt * (1.0 - 0.16 * absf(float(i) - 2.0))
					ScubaFx.band(n, g + Vector2(x7, 6), g + Vector2(x7 * 1.7, -hh), 17.0, 5.0, Color(SEA, 0.55 * (1.0 - f)), Color(FOAM, 0.9 * (1.0 - f)))
					n.draw_circle(g + Vector2(x7 * 1.7, -hh), 7.0 * (1.0 - f * 0.5), Color(FOAM, 0.9 * (1.0 - f)))
			"pop":
				var cp := ScubaFx.unit(a.c)
				if _shown(cp):
					var c8 := _body(cp)
					for i in 10:
						var an8 := TAU * i / 10.0 + 0.2
						var v8 := Vector2(cos(an8) * 88.0, sin(an8) * 93.0) * (1.0 + 0.45 * out)
						n.draw_arc(c8 + v8 * 0.12, v8.length(), an8 - 0.16 * (1.0 - f), an8 + 0.16 * (1.0 - f), 5, Color(FOAM, 1.0 - f), 3.0, true)

	func _draw_state(n: DrawNode, c: Unit, s: Dictionary) -> void:
		if not _shown(c):
			return
		var e := float(s.e_shown)
		if e > 0.01:
			# the pressure bubble: thicker while more shield is left, dents when it is hit
			var top := maxf(float(s.get("top", 1.0)), 1.0)
			var left := clampf(float(s.d.get("s", 0.0)) / top, 0.12, 1.0)
			var p := _body(c)
			var back := 1.0 + 0.18 * sin(minf(e, 1.0) * PI)
			var r := 88.0 * e * back
			var wob := 0.028 * sin(clock * 4.2) + 0.10 * float(s.hit) * sin(clock * 40.0)
			var sc2 := Vector2(1.0 + wob, 1.06 - wob)
			n.draw_set_transform(p, 0.0, sc2)
			n.draw_circle(Vector2.ZERO, r, Color(SEA, (0.09 + 0.08 * left) * e))
			ScubaFx.ring(n, Vector2.ZERO, r * lerpf(0.86, 0.66, left), r, Color(SKY, 0.0), Color(SKY, (0.34 + 0.30 * left) * e), 1.0)
			n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, Color(INK, 0.55 * e), 4.5, true)
			n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, Color(FOAM, 0.95 * e), 2.0 + 1.2 * left, true)
			# light on the glass: a big window highlight, a small one, and slow currents
			n.draw_arc(Vector2.ZERO, r * 0.80, PI * 1.08, PI * 1.42, 14, Color(1, 1, 1, 0.9 * e), 6.0, true)
			n.draw_arc(Vector2.ZERO, r * 0.80, PI * 1.47, PI * 1.53, 5, Color(1, 1, 1, 0.9 * e), 6.0, true)
			n.draw_arc(Vector2.ZERO, r * 0.86, PI * 0.10, PI * 0.36, 12, Color(FOAM, 0.5 * e), 3.0, true)
			for i in 3:
				var y := fposmod(clock * 0.22 + float(i) / 3.0, 1.0) * 1.6 - 0.8
				var hw := sqrt(1.0 - y * y) * r * 0.92
				var pts := PackedVector2Array()
				for j in 13:
					var x := (float(j) / 6.0 - 1.0)
					pts.append(Vector2(x * hw, -y * r + sin(x * 5.0 + clock * 2.0 + i) * 4.0 + (1.0 - x * x) * 8.0))
				n.draw_polyline(pts, Color(SKY, 0.32 * e * (1.0 - absf(y))), 2.0, true)
			n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var q := float(s.q_shown)
		if q > 0.01:
			# the loaded harpoon: water spins round its head
			var tip := _socket(c, "bolt_tip", Vector2.from_angle(c.face_angle) * 70.0 + Vector2(0, -50))
			for i in 3:
				var an := clock * 11.0 + TAU * i / 3.0
				n.draw_arc(tip, 13.0 + 3.0 * sin(clock * 9.0 + i), an, an + 1.3, 8, Color(FOAM, 0.95 * q), 3.0, true)

	func _draw_glow(n: DrawNode) -> void:
		for q in parts:
			if str(q.k) == "spark":
				var f: float = clampf(1.0 - float(q.t) / float(q.life), 0.0, 1.0)
				var sp: Vector2 = Vector2(q.p) - Vector2(0, float(q.z))
				var v := Vector2(q.v.x, q.v.y - float(q.vz))
				ScubaFx.band(n, sp - v.normalized() * clampf(v.length() * 0.05, 4.0, 22.0), sp, 0.0, float(q.s) * 1.8, Color(q.col, 0.0), Color(q.col, f))
		for a in anims:
			var f2 := float(a.t) / float(a.dur)
			match str(a.k):
				"burst", "clash":
					_flare(n, a.p, (60.0 if a.has("small") else 105.0) * (1.0 - f2 * 0.5), Color(LAMP.lerp(FOAM, 0.4), 0.75 * pow(1.0 - f2, 2.0)))
				"muzzle":
					_flare(n, a.p, 46.0, Color(LAMP, 0.8 * (1.0 - f2)))
				"wave":
					var run: float = float(a.len) / float(a.spd)
					if float(a.t) < run:
						_flare(n, _lane(a.p, a.dir, float(a.spd) * float(a.t), 0) + Vector2(0, -30), 190.0, Color(SEA, 0.45))
		for id in sc.keys():
			var c := ScubaFx.unit(id)
			var s: Dictionary = sc[id]
			if not _shown(c):
				continue
			var lens := c.socket("lens")
			if lens != Vector2.INF:
				_flare(n, lens, 26.0, Color(LAMP, 0.16 + 0.03 * sin(clock * 3.0)))
			if float(s.q_shown) > 0.01:
				_flare(n, _socket(c, "bolt_tip", Vector2.from_angle(c.face_angle) * 70.0 + Vector2(0, -50)), 40.0 + 6.0 * sin(clock * 12.0), Color(LAMP, 0.75 * float(s.q_shown)))

	func _flare(n: DrawNode, p: Vector2, r: float, col: Color) -> void:
		n.draw_texture_rect(tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)
