class_name RiotFx
extends RefCounted
## Visuals for The Riot Warrior (characters/riotwarrior): "blood and gold".
##   claws   = three parallel rakes (never Hackan's single crescent): a dark ink edge, an arterial red body and an
##             amber-gold cutting line
##   bite    = two rows of fangs snapping shut (Q); a ghost jaw when he bites from range (Q tap)
##   blood   = heavy droplets that arc, splat and stay as ink-dark spots; blood trails behind marked enemies (W)
##   gold    = his saintly side: every heal flies to him as amber-gold motes; his eyes leave gold streaks
##   roar    = jagged sound fronts on the ground (W howl, E roar)
## Hackan owns pink-white hot cores and crescent slashes; the Riot Warrior's hot colour is amber gold, his blood is
## a darker, browner arterial red and his marks are always three claws.
## Played on every client; the gameplay never reads any of it.
##
##   RiotFx.play(w, d)   one-shot effects sent by RiotKit as World.fx("rwfx", d); d.k is the effect:
##       p_hit (passive on-hit + heal), q_hold, q_lunge, q_through, q_bite {how: tap|lunge}, w_howl, e_start, e_pop,
##       r_blink, r_hit {i}
##   RiotFx.state(w, d)  "rw_state" {c, t, m: [[id, active, music]], e, q, ms}: blood trails and symbols on marked
##                       champions, the hunting music for a marked local player, E's bristling aura, Q lunge streaks.
##
## Performance: every particle/decal is a record in one RwLayer per world, drawn by three canvas items (ground,
## body, additive glow); no nodes per effect. Hard caps MAX_PARTS / MAX_DECALS; cosmetic debris thins above SOFT_PARTS.

# --- palette ---
const BLOOD := Color(0.62, 0.04, 0.06)          # #9E0A0F arterial red (body of claws and drops)
const BLOOD_LT := Color(0.86, 0.12, 0.10)       # #DB1F1A fresh blood highlight
const BLOOD_DK := Color(0.29, 0.02, 0.03)       # #4A0508
const INK := Color(0.07, 0.015, 0.02)           # near-black edge
const GOLD := Color(1.0, 0.66, 0.16)            # #FFA829 warm amber (heal motes, eyes)
const GOLD_HOT := Color(1.0, 0.93, 0.70)        # #FFEDB3 hot core
const EMBER := Color(1.0, 0.45, 0.10)           # amber-orange (eyes)
const FUR := Color(0.16, 0.12, 0.13)            # dark fur flakes
const DUST := Color(0.42, 0.36, 0.30)           # ground dust
const WARN := Color(1.0, 0.22, 0.18)            # engine warning red

const SQ := 0.62
const GRAV := 1300.0
const MAX_PARTS := 1000
const SOFT_PARTS := 280
const MAX_DECALS := 220
const CHAR := "riotwarrior"

static var _fx := {}
static var states: Dictionary = {}


static func get_fx(w: World) -> RwLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _fx.get(id)
	if not is_instance_valid(f):
		f = RwLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_fx[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		f.event(d)


static func state(w: World, d: Dictionary) -> void:
	states[int(d.get("c", 0))] = d
	var f := get_fx(w)
	if f != null:
		f.set_state(d)


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	if not (id is int or id is float):
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


# ================================================================ drawing helpers ===

static func quad(n: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	if absf((c - a).cross(d - b)) < 0.05:
		return
	n.draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([ca, cb, cc, cd]))


## A band from a to b, w0 wide at a and w1 at b, colour c0 -> c1, fading to clear at both sides.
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


## A tapered, slightly curved claw stroke from a to b (thick in the middle, pointed at both ends).
static func claw(n: CanvasItem, a: Vector2, b: Vector2, w: float, bend: float, col: Color) -> void:
	var dv := b - a
	var L := dv.length()
	if L < 4.0 or w < 0.8:
		return
	# a short stroke must not bend more than it is long (the outline would cross itself)
	bend *= minf(1.0, L / 40.0)
	var s := dv.normalized().orthogonal()
	var seg := 8
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in seg + 1:
		var t := float(i) / seg
		var c := a + dv * t + s * bend * 4.0 * t * (1.0 - t)
		var hw := w * 0.5 * pow(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.7)
		left.append(c + s * hw)
		right.append(c - s * hw)
	right.reverse()
	left.append_array(right)
	n.draw_colored_polygon(left, col)


## Three parallel claw rakes centred on c along direction a, `len` long, spread `gap` apart.
## Layers: ink edge (wide), arterial body, gold cutting line. `grow` 0..1 draws them on.
static func rake(n: CanvasItem, c: Vector2, ang: float, len: float, gap: float, grow: float, alpha: float, gold := true) -> void:
	var x := Vector2.from_angle(ang)
	var y := x.orthogonal()
	for i in 3:
		var o := float(i - 1)
		var l := len * (1.0 - 0.14 * absf(o))
		var st := c - x * l * 0.5 + y * o * gap - x * 6.0 * o
		var en := st + x * l * clampf(grow, 0.0, 1.0)
		claw(n, st, en, 13.0, 6.0, Color(INK, 0.9 * alpha))
		claw(n, st, en, 8.5, 6.0, Color(BLOOD_DK if not gold else BLOOD.darkened(0.15), alpha))
		claw(n, st, en, 3.0, 6.0, Color(BLOOD_LT.darkened(0.15), 0.9 * alpha))


## A ground ellipse ring between radii r0 and r1.
static func ring(n: CanvasItem, c: Vector2, r0: float, r1: float, col_in: Color, col_out: Color, a0 := 0.0, a1 := TAU, seg := 48) -> void:
	for i in seg:
		var t0 := lerpf(a0, a1, float(i) / seg)
		var t1 := lerpf(a0, a1, float(i + 1) / seg)
		var v0 := Vector2(cos(t0), sin(t0) * SQ)
		var v1 := Vector2(cos(t1), sin(t1) * SQ)
		quad(n, c + v0 * r0, c + v1 * r0, c + v1 * r1, c + v0 * r1, col_in, col_in, col_out, col_out)


## A jagged sound front (a ring whose radius wobbles): roars and howls.
static func jag(n: CanvasItem, c: Vector2, r: float, w: float, col: Color, seed_a: float, a0 := 0.0, a1 := TAU, seg := 40) -> void:
	var pts := PackedVector2Array()
	for i in seg + 1:
		var t := lerpf(a0, a1, float(i) / seg)
		var k := 1.0 + 0.07 * sin(t * 9.0 + seed_a) + (0.05 if i % 2 == 0 else -0.05)
		pts.append(c + Vector2(cos(t), sin(t) * SQ) * r * k)
	n.draw_polyline(pts, col, w, true)


## One row of fangs: n triangles along an arc centred at c, opening toward `up` (unit), width wid.
static func fangs(n: CanvasItem, c: Vector2, wid: float, up: Vector2, depth: float, col: Color, edge: Color, count := 5) -> void:
	var s := up.orthogonal()
	for i in count:
		var t := (float(i) + 0.5) / count * 2.0 - 1.0
		var base := c + s * t * wid * 0.5 - up * (1.0 - t * t) * wid * 0.12
		var hw := wid / count * 0.42
		var l := depth * (1.25 if absf(t) > 0.55 else 0.8)
		var tri := PackedVector2Array([base - s * hw, base + s * hw, base + up * l])
		n.draw_colored_polygon(tri, col)
		tri.append(tri[0])
		n.draw_polyline(tri, edge, 1.2, true)


## A blood-drop symbol (teardrop) with its tip up, height h. `active` adds three claw slits through it.
static func drop_symbol(n: CanvasItem, c: Vector2, h: float, alpha: float, active: bool) -> void:
	var pts := PackedVector2Array()
	var r := h * 0.36
	var tip := c + Vector2(0, -h * 0.62)
	pts.append(tip)
	for i in 17:
		var a := lerpf(-0.18 * PI, 1.18 * PI, float(i) / 16.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r + Vector2(0, h * 0.06))
	var outline := pts.duplicate()
	outline.append(tip)
	n.draw_colored_polygon(pts, Color(BLOOD_LT if active else BLOOD, alpha))
	n.draw_polyline(outline, Color(INK, alpha), 2.0, true)
	n.draw_circle(c + Vector2(-r * 0.35, -r * 0.1), r * 0.2, Color(1, 0.8, 0.7, 0.55 * alpha))
	if active:
		for i in 3:
			var o := float(i - 1) * r * 0.42
			n.draw_line(c + Vector2(o - r * 0.25, -r * 0.55), c + Vector2(o + r * 0.25, r * 0.75), Color(GOLD, alpha), 2.0, true)


# ================================================================ the layer ===

class RwLayer extends Node2D:
	var world: World
	var parts: Array = []      # particles {k, p, z, v, vz, t, life, s, col, a, av, g, drag}
	var anims: Array = []      # timed shapes {k, t, dur, ...}
	var decals: Array = []     # ground marks {k, p, t, life, ...}
	var rw := {}               # Riot Warrior id -> last state + client bookkeeping
	var trail := {}            # marked champion id -> {last: Vector2, acc: float, step: int}
	var rng := RandomNumberGenerator.new()
	var ground: DrawNode
	var body: DrawNode
	var glow: DrawNode
	var tex: Texture2D
	var clock := 0.0
	var music: AudioStreamPlayer
	var music_on := false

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
	## kind: "drop" (blood droplet: arcs, falls, splats into a decal), "mist" (soft puff, normal blend),
	## "mote" (additive dot; with "home" it flies to that unit's chest), "spark" (additive streak), "fur" (dark flake),
	## "dust" (ground puff).
	func _add(kind: String, p: Vector2, z: float, v: Vector2, vz: float, life_s: float, size: float, col: Color, extra := {}) -> void:
		if parts.size() > SOFT_PARTS and kind in ["mist", "spark", "fur", "dust"] and rng.randf() < float(parts.size() - SOFT_PARTS) / SOFT_PARTS * 1.5:
			return
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var q := {"k": kind, "p": p, "z": z, "v": v, "vz": vz, "t": 0.0, "life": life_s, "s": size, "col": col, "drag": 1.0,
			"g": GRAV if kind in ["drop", "fur"] else 0.0, "a": rng.randf() * TAU, "av": rng.randf_range(-8.0, 8.0)}
		q.merge(extra, true)
		parts.append(q)

	func _blood(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, up := 260.0, size := 1.0) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("drop", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.3, 1.0), up * rng.randf_range(0.3, 1.2),
				rng.randf_range(0.5, 0.9), rng.randf_range(2.2, 4.5) * size, BLOOD_LT if rng.randf() < 0.3 else BLOOD, {"drag": 1.2})

	func _mist(p: Vector2, z: float, n: int, r: float, life_s := 0.6, col := BLOOD) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("mist", p + Vector2.from_angle(a) * rng.randf() * r * 0.5, z + rng.randf_range(-8, 8),
				Vector2.from_angle(a) * rng.randf_range(15, 60), rng.randf_range(10, 40), life_s * rng.randf_range(0.7, 1.3),
				r * rng.randf_range(0.4, 0.8), col, {"drag": 2.4})

	func _sparks(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, life_s := 0.25, col := GOLD) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("spark", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.4, 1.0), rng.randf_range(-30, 120),
				life_s * rng.randf_range(0.6, 1.2), rng.randf_range(1.2, 2.2), col, {"drag": 3.0, "g": 500.0})

	func _dust(p: Vector2, n: int, r: float, dir := Vector2.ZERO, speed := 90.0) -> void:
		for i in n:
			var a := rng.randf() * TAU if dir == Vector2.ZERO else dir.angle() + rng.randf_range(-0.9, 0.9)
			_add("dust", p + Vector2(cos(a), sin(a) * SQ) * rng.randf() * r * 0.4, rng.randf_range(0, 10),
				Vector2(cos(a), sin(a) * SQ) * rng.randf_range(0.4, 1.0) * speed, rng.randf_range(10, 40), rng.randf_range(0.5, 0.9),
				rng.randf_range(10, 20) * r / 40.0, Color(DUST, 0.5), {"drag": 2.6})

	func _fur(p: Vector2, z: float, n: int) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("fur", p, z, Vector2.from_angle(a) * rng.randf_range(40, 150), rng.randf_range(60, 200), rng.randf_range(0.6, 1.0),
				rng.randf_range(3.0, 5.5), FUR, {"drag": 3.0, "g": 260.0})

	func _gold(from: Vector2, home, n: int, big := false) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("mote", from + Vector2.from_angle(a) * rng.randf_range(4, 22), 0.0, Vector2.from_angle(a) * rng.randf_range(80, 220),
				0.0, rng.randf_range(0.5, 0.8), rng.randf_range(2.0, 3.0) * (1.35 if big else 1.0), GOLD_HOT if i % 3 == 0 else GOLD,
				{"home": home, "drag": 1.0})

	func _splat(p: Vector2, r: float, life_s := 4.0, dir := Vector2.ZERO) -> void:
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		var blobs := []
		for i in 5:
			var a := rng.randf() * TAU if dir == Vector2.ZERO else dir.angle() + rng.randf_range(-0.7, 0.7)
			var dd := rng.randf_range(0.2, 1.3) if dir == Vector2.ZERO else rng.randf_range(0.6, 2.2)
			blobs.append([Vector2(cos(a), sin(a) * SQ) * r * dd, r * rng.randf_range(0.18, 0.45)])
		decals.append({"k": "splat", "p": p, "r": r, "t": 0.0, "life": life_s, "b": blobs})

	func _anim(k: String, dur: float, extra: Dictionary) -> void:
		var a := {"k": k, "t": 0.0, "dur": dur}
		a.merge(extra, true)
		anims.append(a)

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

	func _head(u: Unit) -> Vector2:
		if u == null:
			return Vector2.INF
		var s := u.socket("head")
		if s != Vector2.INF:
			return s
		return _chest(u) + Vector2(0, -30)

	func _mouth(u: Unit, dir: Vector2) -> Vector2:
		if u == null:
			return Vector2.INF
		var s := u.socket("mouth")
		if s != Vector2.INF:
			return s
		return _head(u) + Vector2(dir.x, dir.y * SQ) * 30.0

	func _shown(u: Unit) -> bool:
		return u != null and not u.dead and u.is_visible_in_tree()

	# --------------------------------------------------------------- events ---
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var c := RiotFx.unit(d.get("c", 0))
		var u := RiotFx.unit(d.get("u", 0))
		var from: Vector2 = d.get("from", c.global_position if c != null else p)
		var dir: Vector2 = (p - from).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var hp := _chest(u) if u != null else p + Vector2(0, -50)
		match k:
			"p_hit":
				# a small three-claw rake on the victim; gold motes fly home, more the lower he is
				var heal := float(d.get("heal", 0.0))
				var ang := Vector2(dir.x, dir.y * SQ).angle() + rng.randf_range(-0.9, 0.9) + (PI * 0.5 if rng.randf() < 0.5 else 0.0)
				_anim("rake", 0.32, {"p": hp + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8)), "ang": ang, "len": 50.0, "gap": 11.0, "u": d.get("u", 0)})
				_blood(p, 45.0, dir, 3 + int(heal * 2.0), 180.0, 0.8, 160.0, 0.8)
				if heal > 0.02:
					_gold(hp, d.get("c", 0), clampi(int(2 + heal * 5.0), 2, 16), heal > 1.0)
			"q_hold":
				_anim("lock", 0.9, {"c": d.get("c", 0), "u": d.get("u", 0)})
				if c != null:
					_dust(c.global_position, 5, 40.0)
			"q_lunge":
				var to: Vector2 = d.get("to", p)
				_dust(p, 7, 40.0, -(to - p).normalized(), 140.0)
				if c != null:
					_anim("eyes", 0.5, {"c": d.get("c", 0)})
			"q_through":
				var land: Vector2 = d.get("to", p)
				_anim("skid", 1.6, {"a": p, "b": land})
				_dust(land, 9, 50.0, (land - p).normalized(), 160.0)
			"q_bite":
				var how := str(d.get("how", "lunge"))
				var up := Vector2(dir.x, dir.y * SQ).normalized()
				_anim("bite", 0.42, {"p": hp, "dir": up, "tap": how == "tap", "u": d.get("u", 0)})
				_blood(p, 50.0, dir, 14, 320.0, 0.9, 280.0, 1.2)
				_mist(hp, 0.0, 5, 30.0, 0.5, Color(BLOOD_LT, 0.7))
				_splat(p + dir * 30.0, 22.0, 5.0, dir)
				if how == "tap" and c != null:
					_anim("snap_line", 0.3, {"a": _mouth(c, dir), "b": hp})
				_gold(hp, d.get("c", 0), 8, true)
			"w_howl":
				var at: Vector2 = c.global_position if c != null else p
				_anim("howl", 1.2, {"c": d.get("c", 0), "p": at})
				_sound("sounds/howl.ogg", -6.0, at)
				if u != null:
					_anim("scent", 1.4, {"c": d.get("c", 0), "u": d.get("u", 0)})
				_dust(at, 8, 60.0)
			"e_start":
				if c != null:
					_fur(_chest(c), 0.0, 6)
					_anim("bristle_in", 0.35, {"c": d.get("c", 0)})
			"e_pop":
				var at2: Vector2 = c.global_position if c != null else p
				var r := float(d.get("r", 375.0))
				_anim("roar", 0.7, {"p": at2, "r": r, "c": d.get("c", 0)})
				_sound("sounds/roar.ogg", -5.0, at2)
				_dust(at2, 16, r * 0.4, Vector2.ZERO, r * 0.8)
				_fur(at2 + Vector2(0, -60), 0.0, 10)
				_splat(at2, 26.0, 3.0)
			"r_blink":
				_anim("blink", 0.45, {"a": from, "b": p, "c": d.get("c", 0)})
				_anim("eye_flash", 0.6, {"u": d.get("u", 0), "c": d.get("c", 0)})
				_dust(p, 12, 60.0, Vector2.ZERO, 180.0)
				_fur(p + Vector2(0, -50), 0.0, 8)
			"r_hit":
				var i := int(d.get("i", 0))
				var last := i >= 4
				var base_ang := (PI * 0.25 if i % 2 == 0 else -PI * 0.25) + rng.randf_range(-0.2, 0.2) + PI * 0.5
				_anim("rake", 0.5 if last else 0.38, {"p": hp, "ang": base_ang, "len": 92.0 if last else 70.0, "gap": 15.0, "big": last, "u": d.get("u", 0)})
				_blood(p, 50.0, Vector2.from_angle(base_ang - PI * 0.5), 10 if not last else 22, 300.0, 1.2, 300.0, 1.2 if last else 1.0)
				_gold(hp, d.get("c", 0), 5 if not last else 10, last)
				if last:
					_splat(p, 40.0, 6.0)
					_mist(hp, 0.0, 8, 50.0, 0.8, Color(BLOOD_LT, 0.7))

	func _sound(file: String, vol: float, at: Vector2) -> void:
		if world == null or not world.has_method("_load_sound"):
			return
		var stream = world._load_sound(CHAR, file)
		if stream == null:
			return
		var pl := AudioStreamPlayer2D.new()
		pl.stream = stream
		pl.volume_db = vol
		pl.max_distance = 2600.0
		add_child(pl)
		pl.global_position = at
		pl.finished.connect(pl.queue_free)
		pl.play()

	# ---------------------------------------------------------------- state ---
	func set_state(d: Dictionary) -> void:
		var id := int(d.get("c", 0))
		var s: Dictionary = rw.get(id, {"e_shown": 0.0, "q_last": 0})
		s.d = d
		rw[id] = s

	## The hunting music: on while the local player's champion is marked by an active W or below 25% HP while marked.
	func _music(delta: float) -> void:
		if world == null:
			return
		var me = world.local_champion
		var want := false
		if is_instance_valid(me):
			for id in rw.keys():
				var d: Dictionary = rw[id].get("d", {})
				if int(d.get("t", -1)) == me.team:
					continue
				for m in d.get("m", []):
					if int(m[0]) == me.net_id and int(m[2]) == 1 and not me.dead:
						want = true
		if want and music == null:
			var stream = world._load_sound(CHAR, "sounds/hunt.ogg") if world.has_method("_load_sound") else null
			if stream != null:
				if stream is AudioStreamOggVorbis:
					stream.loop = true
				music = AudioStreamPlayer.new()
				music.stream = stream
				music.volume_db = -40.0
				add_child(music)
				music.play()
		if music != null:
			var target := -7.0 if want else -45.0
			music.volume_db = move_toward(music.volume_db, target, delta * (30.0 if want else 18.0))
			if not want and music.volume_db <= -44.0:
				music.queue_free()
				music = null
		music_on = want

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
			if q.has("home"):
				var hu := RiotFx.unit(q.home)
				if hu != null:
					var to: Vector2 = _chest(hu) - Vector2(q.p)
					var pull := clampf(q.t / q.life, 0.0, 1.0)
					q.v = Vector2(q.v).lerp(to.normalized() * maxf(to.length() * 6.0, 220.0), clampf(pull * 18.0 * delta, 0.0, 1.0))
					if to.length() < 10.0:
						q.t = q.life
			q.p += q.v * delta
			q.vz -= float(q.g) * delta
			q.z += q.vz * delta
			if q.z < 0.0:
				if q.k == "drop":
					# a droplet lands: a small spot that stays for a while
					if decals.size() < MAX_DECALS and rng.randf() < 0.7:
						decals.append({"k": "spot", "p": q.p, "r": float(q.s) * rng.randf_range(1.0, 1.8), "t": 0.0, "life": rng.randf_range(2.5, 4.5)})
					parts.remove_at(i)
					continue
				q.z = 0.0
				q.vz = -q.vz * 0.2
				q.v *= 0.5
			q.a += q.av * delta
			i += 1
		i = 0
		while i < anims.size():
			var a: Dictionary = anims[i]
			a.t += delta
			if a.t >= a.dur:
				anims.remove_at(i)
				continue
			i += 1
		i = 0
		while i < decals.size():
			var dc: Dictionary = decals[i]
			dc.t += delta
			if dc.t >= dc.life:
				decals.remove_at(i)
				continue
			i += 1
		_step_states(delta)
		_music(delta)
		body.queue_redraw()
		ground.queue_redraw()
		glow.queue_redraw()

	func _step_states(delta: float) -> void:
		var seen := {}
		for id in rw.keys():
			var s: Dictionary = rw[id]
			var c := RiotFx.unit(id)
			if c == null:
				rw.erase(id)
				continue
			var d: Dictionary = s.get("d", {})
			var e_on := int(d.get("e", 0)) == 1 and not c.dead
			s.e_shown = move_toward(float(s.e_shown), 1.0 if e_on else 0.0, delta * 5.0)
			# E: fur bristles and hot breath steams off him
			if e_on and _shown(c) and rng.randf() < delta * 16.0:
				var ch := _chest(c)
				_add("mist", ch + Vector2(rng.randf_range(-24, 24), rng.randf_range(-20, 10)), 0.0, Vector2(rng.randf_range(-20, 20), -40),
					rng.randf_range(20, 50), 0.6, rng.randf_range(8, 14), Color(BLOOD_DK, 0.55), {"drag": 1.6})
				if rng.randf() < 0.4:
					_add("spark", ch + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 20)), 0.0, Vector2(rng.randf_range(-30, 30), -90),
						rng.randf_range(40, 100), 0.45, 1.4, EMBER, {"drag": 1.5, "g": 0.0})
			# Q lunge / through: a red-black speed smear and gold eye streaks behind him
			var qp := int(d.get("q", 0))
			if qp >= 2 and _shown(c):
				var lp: Vector2 = s.get("lp", c.global_position)
				var mv := c.global_position - lp
				if mv.length() > 2.0:
					_add("spark", _head(c), 0.0, -mv.normalized() * 60.0, 0.0, 0.3, 2.2, GOLD, {"drag": 2.0, "g": 0.0, "wisp": true})
					_add("smear", c.global_position + Vector2(0, -50), 0.0, -mv.normalized() * 30.0, 0.0, 0.3, 30.0,
						INK, {"drag": 2.0, "g": 0.0, "dirv": mv.normalized()})
			s.lp = c.global_position
			# marked champions: blood trail (everyone sees the drops) and the symbol (the marked player + his team)
			for m in d.get("m", []):
				var mid := int(m[0])
				seen[mid] = true
				var mu := RiotFx.unit(mid)
				if mu == null or mu.dead or not mu.is_visible_in_tree():
					continue
				var tr: Dictionary = trail.get(mid, {"last": mu.global_position, "acc": 0.0, "step": 0})
				var moved: float = mu.global_position.distance_to(tr.last)
				if moved > 300.0:
					tr.last = mu.global_position
					moved = 0.0
				tr.acc = float(tr.acc) + moved
				var heavy: bool = int(m[1]) == 1 or mu.hp < mu.stats.max_hp * 0.25
				var every := 34.0 if heavy else 52.0
				if float(tr.acc) > every:
					tr.acc = 0.0
					tr.step = int(tr.step) + 1
					var mv2: Vector2 = (mu.global_position - Vector2(tr.last)).normalized()
					var side := mv2.orthogonal() * (9.0 if int(tr.step) % 2 == 0 else -9.0)
					if decals.size() >= MAX_DECALS:
						decals.pop_front()
					decals.append({"k": "trail", "p": mu.global_position + side + Vector2(rng.randf_range(-3, 3), rng.randf_range(-2, 2)),
						"r": rng.randf_range(3.5, 6.0) * (1.25 if heavy else 1.0), "t": 0.0, "life": 6.0, "dir": mv2})
				elif moved < 0.1 and rng.randf() < delta * (3.0 if heavy else 1.2):
					# standing still: it drips
					_add("drop", _chest(mu) + Vector2(rng.randf_range(-14, 14), 10), 0.0, Vector2.ZERO, 0.0, 0.6, 2.4, BLOOD, {"drag": 1.0})
				tr.last = mu.global_position
				trail[mid] = tr
		for mid in trail.keys():
			if not seen.has(mid):
				trail.erase(mid)

	# ----------------------------------------------------------------- draw ---
	func _draw_ground(n: DrawNode) -> void:
		for dc in decals:
			var f: float = clampf(1.0 - float(dc.t) / float(dc.life), 0.0, 1.0)
			var al := minf(f * 3.0, 1.0) * 0.85
			match str(dc.k):
				"splat":
					var grow: float = minf(float(dc.t) / 0.1, 1.0)
					var r: float = float(dc.r) * (0.5 + 0.5 * grow)
					n.draw_set_transform(dc.p, 0.0, Vector2(1.0, SQ))
					n.draw_circle(Vector2.ZERO, r, Color(BLOOD_DK, al * 0.8))
					n.draw_circle(Vector2(-r * 0.15, -r * 0.1), r * 0.6, Color(BLOOD, al * 0.6))
					n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					for b in dc.b:
						var bp: Vector2 = Vector2(dc.p) + Vector2(b[0]) * grow
						n.draw_set_transform(bp, 0.0, Vector2(1.0, SQ))
						n.draw_circle(Vector2.ZERO, float(b[1]), Color(BLOOD_DK, al * 0.8))
						n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				"spot":
					n.draw_set_transform(dc.p, 0.0, Vector2(1.0, SQ))
					n.draw_circle(Vector2.ZERO, float(dc.r), Color(BLOOD_DK, al * 0.75))
					n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				"trail":
					# a blood drop on the ground, smeared a little in the direction they ran
					var dv: Vector2 = dc.dir
					var r2: float = float(dc.r)
					var pp: Vector2 = dc.p
					n.draw_set_transform(pp, 0.0, Vector2(1.0, SQ))
					n.draw_circle(Vector2.ZERO, r2, Color(BLOOD_DK, al * 0.9))
					n.draw_circle(Vector2(-r2 * 0.2, -r2 * 0.2), r2 * 0.55, Color(BLOOD, al * 0.8))
					n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
					RiotFx.streak(n, pp, pp - Vector2(dv.x, dv.y * SQ) * r2 * 2.6, r2 * 1.2, 0.0, Color(BLOOD_DK, al * 0.6), Color(BLOOD_DK, 0.0))
		for a in anims:
			var t: float = a.t
			var f2 := t / float(a.dur)
			match str(a.k):
				"skid":
					# four claw furrows from where he lunged through to where he landed
					var aa: Vector2 = a.a
					var bb: Vector2 = a.b
					var dv2 := (bb - aa).normalized()
					var s := Vector2(dv2.x, dv2.y * SQ).orthogonal()
					var fade := pow(1.0 - f2, 1.5)
					var st := bb - dv2 * minf(aa.distance_to(bb), 120.0)
					for j in 4:
						var o := s * (float(j) - 1.5) * 9.0
						RiotFx.band(n, st + o, bb + o, 0.0, 4.0, Color(INK, 0.0), Color(INK, 0.55 * fade))
				"howl":
					var at: Vector2 = a.p
					for j in 3:
						var ff := clampf((t - j * 0.14) / 0.8, 0.0, 1.0)
						if ff <= 0.0 or ff >= 1.0:
							continue
						RiotFx.jag(n, at, 60.0 + 520.0 * ff, 6.0, Color(GOLD, 0.45 * (1.0 - ff)), float(j) * 2.1)
				"roar":
					var r: float = float(a.r)
					var ff2 := clampf(f2 / 0.5, 0.0, 1.0)
					var al2 := 1.0 - f2
					RiotFx.ring(n, a.p, r * ff2 * 0.85, r * ff2, Color(BLOOD, 0.0), Color(BLOOD, 0.45 * al2))
					RiotFx.jag(n, a.p, r * ff2, 5.0, Color(INK, 0.55 * al2), 0.0)
					RiotFx.jag(n, a.p, r * ff2 * 0.8, 3.0, Color(GOLD, 0.5 * al2), 1.3)
		# E: while it is up, everyone sees where the fear will land: a pulsing ring at 375 and claw ticks round it
		for id in rw.keys():
			var s2: Dictionary = rw[id]
			var es := float(s2.get("e_shown", 0.0))
			if es <= 0.01:
				continue
			var c := RiotFx.unit(id)
			if not _shown(c):
				continue
			var d: Dictionary = s2.get("d", {})
			var mine := world != null and int(d.get("t", -1)) == world.local_team
			var col := BLOOD_LT if mine else WARN
			var pulse := 0.75 + 0.25 * sin(clock * 9.0)
			var R := 375.0
			RiotFx.ring(n, c.global_position, R - 12.0, R, Color(col, 0.0), Color(col, 0.5 * es * pulse))
			RiotFx.ring(n, c.global_position, R, R + 5.0, Color(INK, 0.75 * es), Color(INK, 0.0))
			RiotFx.ring(n, c.global_position, 0.0, R - 10.0, Color(col, 0.0), Color(col, 0.07 * es))
			for j in 12:
				var an := TAU * j / 12.0 + clock * 0.4
				var v := Vector2(cos(an), sin(an) * SQ)
				RiotFx.band(n, c.global_position + v * (R - 30.0), c.global_position + v * (R + 2.0), 0.0, 8.0, Color(INK, 0.0), Color(INK, 0.8 * es))

	func _draw_body(n: DrawNode) -> void:
		for q in parts:
			var f: float = clampf(1.0 - float(q.t) / float(q.life), 0.0, 1.0)
			var sp: Vector2 = Vector2(q.p) - Vector2(0, float(q.z))
			match str(q.k):
				"drop":
					var v: Vector2 = Vector2(q.v.x, q.v.y - float(q.vz))
					var L := clampf(v.length() * 0.02, 0.0, 9.0)
					var col: Color = q.col
					RiotFx.band(n, sp - v.normalized() * L, sp, 0.0, float(q.s) * 1.6, Color(col, 0.0), Color(col, 0.95))
					n.draw_circle(sp, float(q.s), Color(col, 0.95))
				"smear":
					var dv: Vector2 = q.dirv
					var s2 := float(q.s)
					RiotFx.streak(n, sp - dv * s2 * 2.2, sp + dv * s2 * 0.4, 0.0, s2 * 1.4, Color(INK, 0.0), Color(INK, 0.45 * f))
					RiotFx.streak(n, sp - dv * s2 * 1.6, sp + dv * s2 * 0.2, 0.0, s2 * 0.7, Color(BLOOD_DK, 0.0), Color(BLOOD, 0.5 * f))
				"fur":
					var x := Vector2.from_angle(float(q.a))
					RiotFx.claw(n, sp - x * float(q.s), sp + x * float(q.s), 2.6, 1.5, Color(q.col, 0.9 * f))
				"mist":
					var r: float = float(q.s) * (0.7 + 0.6 * float(q.t) / float(q.life))
					var col2: Color = q.col
					n.draw_texture_rect(tex, Rect2(sp - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col2, col2.a * 0.6 * f * f))
				"dust":
					var r3: float = float(q.s) * (0.6 + 0.8 * float(q.t) / float(q.life))
					var col3: Color = q.col
					n.draw_texture_rect(tex, Rect2(sp - Vector2(r3, r3 * 0.7), Vector2(r3, r3 * 0.7) * 2.0), false, Color(col3, col3.a * f))
		for a in anims:
			var t: float = a.t
			var f2 := t / float(a.dur)
			match str(a.k):
				"rake":
					var grow := clampf(t / 0.07, 0.0, 1.0)
					var al := clampf(1.0 - (f2 - 0.35) / 0.65, 0.0, 1.0)
					var at: Vector2 = a.p
					var u := RiotFx.unit(a.get("u", 0))
					if u != null:
						at = _chest(u) + (Vector2(a.p) - _chest(u)).limit_length(20.0)
					RiotFx.rake(n, at, float(a.ang), float(a.len), float(a.gap), grow, al)
				"bite":
					# two rows of fangs close on the victim, then hold a beat and fade
					var u2 := RiotFx.unit(a.get("u", 0))
					var at2: Vector2 = _chest(u2) if u2 != null else Vector2(a.p)
					var close := clampf(t / 0.1, 0.0, 1.0)
					close = 1.0 - pow(1.0 - close, 3.0)
					var al2 := clampf(1.0 - (f2 - 0.45) / 0.55, 0.0, 1.0)
					var tap := bool(a.tap)
					var w := 92.0 if not tap else 80.0
					var open := 40.0 * (1.0 - close) + 5.0
					var up := Vector2(0, -1)
					var fill := Color(0.96, 0.92, 0.82, (0.75 if tap else 1.0) * al2)
					var edge := Color(INK, 0.95 * al2)
					# dark gums behind each row so the teeth read on any ground
					RiotFx.band(n, at2 + up * (open + 6.0) - Vector2(w * 0.5, 0), at2 + up * (open + 6.0) + Vector2(w * 0.5, 0), 9.0, 9.0, Color(BLOOD_DK, 0.9 * al2), Color(BLOOD_DK, 0.9 * al2))
					RiotFx.band(n, at2 - up * (open + 5.0) - Vector2(w * 0.43, 0), at2 - up * (open + 5.0) + Vector2(w * 0.43, 0), 8.0, 8.0, Color(BLOOD_DK, 0.9 * al2), Color(BLOOD_DK, 0.9 * al2))
					RiotFx.fangs(n, at2 + up * open, w, -up, 21.0, fill, edge, 5)
					RiotFx.fangs(n, at2 - up * open, w * 0.86, up, 17.0, fill, edge, 4)

	func _draw_glow(n: DrawNode) -> void:
		var g := tex
		for q in parts:
			var f: float = clampf(1.0 - float(q.t) / float(q.life), 0.0, 1.0)
			var sp: Vector2 = Vector2(q.p) - Vector2(0, float(q.z))
			var col: Color = q.col
			match str(q.k):
				"mote":
					var r2: float = float(q.s) * 2.8
					n.draw_texture_rect(g, Rect2(sp - Vector2(r2, r2), Vector2(r2, r2) * 2.0), false, Color(col, 0.6 * f))
					n.draw_circle(sp, float(q.s) * 0.6, Color(GOLD_HOT, 0.9 * f))
				"spark":
					var v: Vector2 = Vector2(q.v.x, q.v.y - float(q.vz))
					var L := clampf(v.length() * 0.045, 3.0, 26.0)
					if q.has("wisp"):
						L = 20.0
					RiotFx.streak(n, sp - v.normalized() * L, sp, 0.0, float(q.s) * 2.0, Color(col, 0.0), Color(col, 0.95 * f))
		for a in anims:
			var t: float = a.t
			var f2 := t / float(a.dur)
			match str(a.k):
				"bite":
					var u2 := RiotFx.unit(a.get("u", 0))
					var at2: Vector2 = _chest(u2) if u2 != null else Vector2(a.p)
					var snap := clampf((t - 0.08) / 0.2, 0.0, 1.0)
					if t > 0.08:
						var al2 := pow(1.0 - snap, 2.0)
						RiotFx.streak(n, at2 - Vector2(40, 0), at2 + Vector2(40, 0), 4.0, 4.0, Color(1, 0.95, 0.9, 0.5 * al2), Color(1, 0.95, 0.9, 0.5 * al2))
				"snap_line":
					# Q tap: a gold flick from his jaws to the victim (he bites from range without moving)
					var al3 := 1.0 - f2
					RiotFx.streak(n, a.a, a.b, 3.0, 10.0, Color(GOLD, 0.0), Color(GOLD, 0.7 * al3))
				"lock":
					var c := RiotFx.unit(a.c)
					var u3 := RiotFx.unit(a.u)
					if u3 == null or c == null:
						continue
					var d: Dictionary = RiotFx.states.get(int(a.c), {})
					if int(d.get("q", 0)) == 0 and t > 0.15:
						a.t = a.dur
						continue
					var hold := clampf(t / 0.8, 0.0, 1.0)
					var fp := u3.global_position
					var rr := 70.0 - 30.0 * hold
					RiotFx.ring(n, fp, rr - 5.0, rr, Color(GOLD, 0.0), Color(GOLD, 0.55 + 0.3 * hold))
					# his eyes burn while he winds up
					var e := _head(c)
					n.draw_texture_rect(g, Rect2(e - Vector2(16, 10), Vector2(32, 20)), false, Color(EMBER, 0.5 + 0.4 * hold))
				"eyes":
					var c2 := RiotFx.unit(a.c)
					if c2 == null:
						continue
					var e2 := _head(c2)
					var al4 := 1.0 - f2
					n.draw_texture_rect(g, Rect2(e2 - Vector2(20, 12), Vector2(40, 24)), false, Color(GOLD, 0.8 * al4))
				"howl":
					var c3 := RiotFx.unit(a.c)
					var hd := _head(c3) if c3 != null else Vector2(a.p) + Vector2(0, -120)
					for j in 4:
						var ff := clampf((t - j * 0.12) / 0.6, 0.0, 1.0)
						if ff <= 0.0 or ff >= 1.0:
							continue
						var rr2 := 16.0 + 90.0 * ff
						var pts := PackedVector2Array()
						for k2 in 13:
							var an := lerpf(-PI * 0.85, -PI * 0.15, float(k2) / 12.0)
							pts.append(hd + Vector2(cos(an), sin(an) * 0.8) * rr2)
						n.draw_polyline(pts, Color(GOLD, 0.8 * (1.0 - ff)), 3.0, true)
					n.draw_texture_rect(g, Rect2(hd - Vector2(40, 40), Vector2(80, 80)), false, Color(GOLD, 0.5 * (1.0 - f2)))
				"scent":
					# W active: a thin blood thread from him toward the champion he marked, gone in a second
					var c4 := RiotFx.unit(a.c)
					var u4 := RiotFx.unit(a.u)
					if c4 == null or u4 == null:
						continue
					var from := c4.global_position + Vector2(0, -20)
					var dv := (u4.global_position - c4.global_position).normalized()
					var reach := minf(c4.global_position.distance_to(u4.global_position), 160.0 + 1400.0 * f2)
					var al5 := 1.0 - f2
					RiotFx.streak(n, from, from + Vector2(dv.x, dv.y * SQ) * reach, 2.0, 8.0, Color(BLOOD_LT, 0.0), Color(BLOOD_LT, 0.8 * al5))
				"roar":
					var c5 := RiotFx.unit(a.c)
					var hd2 := _head(c5) if c5 != null else Vector2(a.p) + Vector2(0, -110)
					var al6 := pow(1.0 - f2, 1.5)
					n.draw_texture_rect(g, Rect2(hd2 - Vector2(70, 50), Vector2(140, 100)), false, Color(EMBER, 0.6 * al6))
				"bristle_in":
					var c6 := RiotFx.unit(a.c)
					if c6 == null:
						continue
					var ch := _chest(c6)
					n.draw_texture_rect(g, Rect2(ch - Vector2(60, 60), Vector2(120, 120)), false, Color(BLOOD_LT, 0.5 * (1.0 - f2)))
				"blink":
					# R: an ink-and-gold smear from where he stood to behind the victim (a blink, it crosses walls)
					var aa: Vector2 = Vector2(a.a) + Vector2(0, -50)
					var bb: Vector2 = Vector2(a.b) + Vector2(0, -50)
					var al7 := pow(1.0 - f2, 1.6)
					RiotFx.streak(n, aa, bb, 4.0, 40.0, Color(BLOOD, 0.0), Color(BLOOD_LT, 0.7 * al7))
					RiotFx.streak(n, aa.lerp(bb, 0.3), bb, 0.0, 10.0, Color(GOLD, 0.0), Color(GOLD_HOT, 0.9 * al7))
					n.draw_texture_rect(g, Rect2(bb - Vector2(60, 60), Vector2(120, 120)), false, Color(GOLD, 0.6 * al7))
				"eye_flash":
					# "I know where you live": two gold eyes open above the victim for a moment
					var u5 := RiotFx.unit(a.u)
					if u5 == null:
						continue
					var hd3 := _head(u5) + Vector2(0, -46)
					var op := clampf(t / 0.08, 0.0, 1.0) * pow(1.0 - f2, 1.2)
					for sx in [-1.0, 1.0]:
						var ep := hd3 + Vector2(sx * 16.0, 0)
						RiotFx.claw(n, ep - Vector2(11, sx * 3.0), ep + Vector2(11, -sx * 3.0), 8.0 * op, 1.0, Color(GOLD_HOT, op))
						n.draw_texture_rect(g, Rect2(ep - Vector2(20, 14), Vector2(40, 28)), false, Color(EMBER, 0.7 * op))
		# E bristle aura on him (additive): a red heat round his body
		for id in rw.keys():
			var s2: Dictionary = rw[id]
			var es := float(s2.get("e_shown", 0.0))
			var c7 := RiotFx.unit(id)
			if es > 0.01 and _shown(c7):
				var ch2 := _chest(c7)
				var pulse := 0.8 + 0.2 * sin(clock * 10.0)
				n.draw_texture_rect(g, Rect2(ch2 - Vector2(64, 80), Vector2(128, 160)), false, Color(BLOOD_LT, 0.45 * es * pulse))
				var hd4 := _head(c7)
				n.draw_texture_rect(g, Rect2(hd4 - Vector2(22, 14), Vector2(44, 28)), false, Color(EMBER, 0.7 * es))
		_draw_symbols(n)

	## Blood symbols over marked champions (shown to that champion's player and to his team), and, for the Riot
	## Warrior himself, claw arrows at his feet pointing to every marked champion (the hunt works across the map).
	func _draw_symbols(n: DrawNode) -> void:
		if world == null:
			return
		var me = world.local_champion
		for id in rw.keys():
			var c := RiotFx.unit(id)
			if c == null:
				continue
			var d: Dictionary = rw[id].get("d", {})
			var team := int(d.get("t", -1))
			for m in d.get("m", []):
				var mu := RiotFx.unit(int(m[0]))
				if mu == null or mu.dead:
					continue
				var active := int(m[1]) == 1
				var see: bool = world.local_team == team or (is_instance_valid(me) and me.net_id == mu.net_id)
				if see and mu.is_visible_in_tree():
					var bob := sin(clock * 3.0 + float(mu.net_id)) * 3.0
					RiotFx.drop_symbol(n, _head(mu) + Vector2(0, -58 + bob), 26.0 if active else 20.0, 0.9, active)
				if is_instance_valid(me) and me == c and not c.dead and _shown(c):
					var to := mu.global_position - c.global_position
					if to.length() < 260.0:
						continue
					var dv := to.normalized()
					var g := Vector2(dv.x, dv.y * SQ)
					var base := c.global_position + g * 78.0
					var al := 0.55 + 0.25 * sin(clock * 5.0)
					RiotFx.rake(n, base, g.angle(), 34.0 if active else 26.0, 7.0, 1.0, al, active)
