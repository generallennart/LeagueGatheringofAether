class_name HackanFx
extends RefCounted
## Visuals for Hackan the Slasher (characters/hackan): blood, steel and crimson light. Everything here is drawn in
## code with particles and played on every client; the gameplay never reads any of it, so it can be restyled freely
## (colors below, or the sprite sheets made by tools/hackan_sprites/).
##   HackanFx.play(w, d)   one-shot effects sent by HackanKit as World.fx("hkfx", d); d.k is the effect:
##       leech (lifesteal on every basic attack), regen (passive heal), q_charge, q_sweep, x_hit (Q's extra
##       attacks), w, w_pulse (an attack cut W's cooldown), e_charge, e_slash, e_hit, r
##   HackanFx.state(w, d)  "hk_state" from the host: whether his W / R auras are up.
## One HkLayer per world holds all particles in three layers: Ground (blood splats, cracks, the Q wind-up, the R pool,
## under the units), Body (droplets, mist and dark slash edges, above them) and Glow (additive light: slash
## cores, sparks, lifesteal motes, embers).
##
## Particles live in the world: droplets fly with a height (z) under gravity and leave a splat where they land.

const BLOOD := Color(0.55, 0.02, 0.05)
const BLOOD_DK := Color(0.28, 0.0, 0.02)
const CRIMSON := Color(0.95, 0.08, 0.16)
const HOT := Color(1.0, 0.55, 0.5)
const CORE := Color(1.0, 0.93, 0.9)
const EMBER := Color(1.0, 0.3, 0.08)
const MAX_PARTS := 1600
const MAX_DECALS := 260
const GRAV := 1500.0

static var _fx := {}


static func get_fx(w: World) -> HkLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _fx.get(id)
	if not is_instance_valid(f):
		f = HkLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_fx[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		f.event(d)


static func state(w: World, d: Dictionary) -> void:
	var f := get_fx(w)
	if f != null:
		f.states[int(d.get("c", 0))] = d


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


## A tapered band along an arc (a sword slash seen from above): from angle a0 to a1, between radii r0 and r1,
## thickest in the middle. `col_out` on the outer edge fading to `col_in` on the inner one.
static func crescent(n: CanvasItem, c: Vector2, r0: float, r1: float, a0: float, a1: float, col_out: Color, col_in: Color,
		seg := 28, taper_head := true) -> void:
	if absf(a1 - a0) < 0.01 or r1 <= r0:
		return
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var inner := PackedVector2Array()
	var icols := PackedColorArray()
	for i in seg + 1:
		var u := float(i) / seg
		var a := lerpf(a0, a1, u)
		var th: float = sin(PI * u) if taper_head else sin(PI * 0.5 * u + 0.0) * (1.0 - 0.15 * u)
		th = pow(maxf(th, 0.0), 0.6)
		var ro := r1
		var ri := r1 - (r1 - r0) * th
		pts.append(c + Vector2.from_angle(a) * ro)
		cols.append(Color(col_out, col_out.a * (0.35 + 0.65 * th)))
		inner.append(c + Vector2.from_angle(a) * ri)
		icols.append(col_in)
	for i in range(seg, -1, -1):
		pts.append(inner[i])
		cols.append(icols[i])
	n.draw_polygon(pts, cols)


## A thin lens shape from a to b (a blade streak), `w` wide in the middle.
static func lens(n: CanvasItem, a: Vector2, b: Vector2, w: float, col_mid: Color, col_edge: Color, seg := 14) -> void:
	var d := b - a
	if d.length() < 1.0:
		return
	var nrm := d.normalized().orthogonal()
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in seg + 1:
		var u := float(i) / seg
		pts.append(a + d * u + nrm * w * 0.5 * sin(PI * u))
		cols.append(col_edge.lerp(col_mid, sin(PI * u)))
	for i in range(seg, -1, -1):
		var u := float(i) / seg
		pts.append(a + d * u - nrm * w * 0.5 * sin(PI * u))
		cols.append(col_edge.lerp(col_mid, sin(PI * u)))
	n.draw_polygon(pts, cols)


## Everything Hackan draws, one per world.
class HkLayer extends Node2D:
	var world: World
	var states := {}          # Hackan net_id -> last "hk_state"
	var parts: Array = []     # particles (see _add)
	var decals: Array = []    # ground marks: {p, r, rot, t, life, col, kind, seed, ...}
	var anims: Array = []     # timed shapes: {k, t, dur, ...}
	var rng := RandomNumberGenerator.new()
	var life := 0.0
	var _aura_t := {}         # net_id -> emission accumulators
	var ground: DrawNode
	var glow: DrawNode
	var tex: Texture2D

	func _ready() -> void:
		z_index = 2
		process_priority = 60
		rng.randomize()
		tex = Vfx.glow()
		ground = DrawNode.new()
		ground.draw_func = _draw_ground
		ground.z_index = 0
		if world != null and world.under_layer != null:
			world.under_layer.add_child(ground)
		else:
			add_child(ground)
		glow = DrawNode.new()
		glow.draw_func = _draw_glow
		glow.material = Vfx.add_material()
		glow.z_index = 1
		add_child(glow)

	func _exit_tree() -> void:
		if is_instance_valid(ground) and ground.get_parent() != self:
			ground.queue_free()

	# ------------------------------------------------------------ particles ---
	## kind: "drop" (blood, falls and splats), "mist" (soft cloud), "spark" (additive streak), "mote" (additive,
	## homes onto unit `home`), "ember" (additive, rises), "glint" (additive dot that only fades).
	func _add(kind: String, p: Vector2, z: float, v: Vector2, vz: float, life_s: float, size: float, col: Color, extra := {}) -> void:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		var q := {"k": kind, "p": p, "z": z, "v": v, "vz": vz, "t": 0.0, "life": life_s, "s": size, "col": col, "drag": 0.0}
		q.merge(extra, true)
		parts.append(q)

	func _blood(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, up: float, size := 1.0) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			var sp := speed * rng.randf_range(0.35, 1.0)
			var dark := rng.randf() < 0.35
			_add("drop", p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4)), z, Vector2.from_angle(a) * sp,
				up * rng.randf_range(0.4, 1.1), 2.0, rng.randf_range(2.2, 4.6) * size, BLOOD_DK if dark else BLOOD.lightened(rng.randf() * 0.15),
				{"drag": 1.2})

	func _mist(p: Vector2, z: float, n: int, r: float, col := BLOOD, life_s := 0.7) -> void:
		for i in n:
			var a := rng.randf() * TAU
			_add("mist", p + Vector2.from_angle(a) * rng.randf() * r * 0.4, z + rng.randf_range(-10, 10), Vector2.from_angle(a) * rng.randf_range(20, 90),
				rng.randf_range(-10, 30), life_s * rng.randf_range(0.7, 1.2), r * rng.randf_range(0.35, 0.7), col, {"drag": 2.5})

	func _sparks(p: Vector2, z: float, dir: Vector2, n: int, speed: float, spread: float, col := HOT) -> void:
		for i in n:
			var a := dir.angle() + rng.randf_range(-spread, spread)
			_add("spark", p, z, Vector2.from_angle(a) * speed * rng.randf_range(0.4, 1.0), rng.randf_range(-60, 160), rng.randf_range(0.18, 0.4),
				rng.randf_range(1.4, 2.6), col, {"drag": 3.0})

	func _splat(p: Vector2, r: float, col := BLOOD, life_s := 4.5) -> void:
		if decals.size() >= MAX_DECALS:
			decals.pop_front()
		decals.append({"kind": "splat", "p": p, "r": r, "rot": rng.randf() * TAU, "t": 0.0, "life": life_s, "col": col,
			"seed": rng.randi() % 1000})

	# --------------------------------------------------------------- events ---
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var dir: Vector2 = Vector2(d.get("dir", Vector2.RIGHT)).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		match k:
			"leech":
				# A basic attack: blood sprays out of the target away from Hackan, and red motes fly back into him.
				var from: Vector2 = d.get("from", p - dir * 100.0)
				var away := (p - from).normalized()
				if away == Vector2.ZERO:
					away = Vector2.RIGHT
				var n := clampi(int(float(d.get("n", 6))), 3, 30)
				_blood(p, 48.0, away, 7 + n / 2, 340.0, 0.7, 260.0)
				_mist(p + away * 10.0, 50.0, 3, 40.0, BLOOD, 0.5)
				_sparks(p, 50.0, away, 5, 520.0, 0.5, HOT)
				var home := int(d.get("c", 0))
				for i in n:
					var a := away.angle() + rng.randf_range(-1.9, 1.9)
					_add("mote", p + Vector2(rng.randf_range(-10, 10), 0), 50.0 + rng.randf_range(-12, 12), Vector2.from_angle(a) * rng.randf_range(140, 300),
						rng.randf_range(60, 240), 1.6, rng.randf_range(2.6, 4.4), CRIMSON.lightened(rng.randf() * 0.3),
						{"home": home, "delay": 0.12 + 0.03 * i, "trail": []})
				anims.append({"k": "hitflash", "p": p, "t": 0.0, "dur": 0.18, "dir": away})
			"regen":
				var u := HackanFx.unit(d.get("u"))
				var c: Vector2 = u.global_position if u != null else p
				var n := clampi(int(float(d.get("n", 3))), 1, 14)
				for i in n:
					_add("ember", c + Vector2(rng.randf_range(-28, 28), rng.randf_range(-8, 8)), rng.randf_range(10, 70), Vector2(rng.randf_range(-10, 10), 0),
						rng.randf_range(40, 90), rng.randf_range(0.6, 1.0), rng.randf_range(2.0, 3.6), CRIMSON.lightened(0.25), {"home": int(d.get("u", 0)), "follow": true})
			"q_charge":
				anims.append({"k": "q_charge", "u": int(d.get("u", 0)), "t": 0.0, "dur": float(d.get("dur", 1.0)), "r": float(d.get("r", 280.0)),
					"inner": float(d.get("inner", 140.0)), "p": p, "acc": 0.0})
			"q_sweep":
				anims.append({"k": "q_sweep", "p": p, "dir": dir, "t": 0.0, "dur": 0.6, "r": float(d.get("r", 280.0)),
					"inner": float(d.get("inner", 140.0)), "acc": 0.0, "u": int(d.get("c", 0))})
				_splat(p + dir * 40.0, 18.0, BLOOD_DK, 3.0)
			"x_hit":
				var i := int(d.get("i", 0))
				var from: Vector2 = d.get("from", p)
				var away := (p - from).normalized()
				if away == Vector2.ZERO:
					away = Vector2.RIGHT
				anims.append({"k": "x", "p": p, "t": 0.0, "dur": 0.32, "rot": 0.35 + i * 0.55 + rng.randf_range(-0.2, 0.2), "crit": bool(d.get("crit", false))})
				_blood(p, 46.0, away, 10, 380.0, 1.1, 300.0, 1.1)
				_mist(p, 46.0, 4, 50.0)
				_sparks(p, 50.0, away.rotated(0.8), 6, 560.0, 0.4, CORE)
				_sparks(p, 50.0, away.rotated(-0.8), 6, 560.0, 0.4, CORE)
			"w":
				anims.append({"k": "w", "u": int(d.get("u", 0)), "p": p, "t": 0.0, "dur": 0.9})
				_blood(p, 70.0, Vector2.UP, 26, 260.0, PI, 520.0, 0.9)
				_mist(p, 40.0, 10, 70.0, BLOOD, 0.9)
				for i in 24:
					var a := TAU * i / 24.0
					_add("ember", p + Vector2.from_angle(a) * 30.0, 10.0, Vector2.from_angle(a) * rng.randf_range(80, 220), rng.randf_range(80, 260),
						rng.randf_range(0.5, 0.9), rng.randf_range(2.5, 4.0), EMBER if i % 3 == 0 else CRIMSON, {"drag": 1.5})
			"w_pulse":
				var u := HackanFx.unit(d.get("u"))
				var c: Vector2 = u.global_position if u != null else p
				anims.append({"k": "w_pulse", "u": int(d.get("u", 0)), "p": c, "t": 0.0, "dur": 0.35})
				for i in 8:
					var a := TAU * i / 8.0 + rng.randf() * 0.4
					_add("ember", c + Vector2.from_angle(a) * 30.0, rng.randf_range(30, 80), Vector2.from_angle(a) * 160.0, 60.0, 0.35,
						rng.randf_range(1.8, 2.8), CRIMSON.lightened(0.2), {"drag": 3.0})
			"e_charge":
				anims.append({"k": "e_charge", "u": int(d.get("u", 0)), "t": 0.0, "dur": float(d.get("dur", 0.4)), "acc": 0.0})
			"e_slash":
				var ln := float(d.get("len", 700.0))
				var wd := float(d.get("w", 100.0))
				anims.append({"k": "e_slash", "p": p, "dir": dir, "t": 0.0, "dur": 0.75, "len": ln, "w": wd, "acc": 0.0, "done": 0.0})
				# A glowing crack in the ground along the cut (a decal: jagged points fixed now).
				var pts := PackedVector2Array()
				var nrm := dir.orthogonal()
				var steps := 22
				for i in steps + 1:
					var u := float(i) / steps
					pts.append(p + dir * (40.0 + (ln - 40.0) * u) + nrm * rng.randf_range(-wd * 0.16, wd * 0.16) * sin(PI * u))
				if decals.size() >= MAX_DECALS:
					decals.pop_front()
				decals.append({"kind": "crack", "pts": pts, "t": 0.0, "life": 3.0, "acc": 0.0, "w": wd, "p": p, "r": 0.0, "rot": 0.0, "col": BLOOD, "seed": 0})
			"e_hit":
				_blood(p, 40.0, Vector2.UP, 16, 220.0, PI, 560.0, 1.1)
				_mist(p, 40.0, 5, 55.0)
				anims.append({"k": "hitflash", "p": p, "t": 0.0, "dur": 0.22, "dir": dir})
			"r":
				anims.append({"k": "r", "u": int(d.get("u", 0)), "p": p, "t": 0.0, "dur": 1.3})
				_blood(p, 90.0, Vector2.UP, 70, 520.0, PI, 900.0, 1.2)
				_mist(p, 60.0, 18, 110.0, BLOOD, 1.2)
				_mist(p, 20.0, 10, 140.0, BLOOD_DK, 1.6)
				for i in 40:
					var a := rng.randf() * TAU
					_add("spark", p, rng.randf_range(10, 120), Vector2.from_angle(a) * rng.randf_range(300, 900), rng.randf_range(100, 600),
						rng.randf_range(0.3, 0.6), rng.randf_range(2.0, 3.4), CRIMSON.lightened(0.3) if i % 2 else EMBER, {"drag": 2.0})
				for i in 6:
					_splat(p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(20, 120), rng.randf_range(16, 30), BLOOD_DK, 6.0)

	# -------------------------------------------------------------- process ---
	func _process(delta: float) -> void:
		life += delta
		delta = minf(delta, 0.05)
		_update_anims(delta)
		_update_auras(delta)
		_update_parts(delta)
		for dc in decals:
			dc.t = float(dc.t) + delta
			if dc.kind == "crack":
				# Red mist seeps out of the crack, thinning out as the slow fades.
				var left := 1.0 - float(dc.t) / float(dc.life)
				dc.acc = float(dc.acc) + delta * 30.0 * left
				var pts: PackedVector2Array = dc.pts
				while float(dc.acc) >= 1.0:
					dc.acc = float(dc.acc) - 1.0
					var at := pts[rng.randi_range(0, pts.size() - 1)]
					_add("mist", at + Vector2(rng.randf_range(-10, 10), rng.randf_range(-6, 6)), rng.randf_range(0, 10), Vector2(rng.randf_range(-12, 12), 0),
						rng.randf_range(25, 55), rng.randf_range(0.8, 1.3), rng.randf_range(16, 30), BLOOD if rng.randf() < 0.7 else CRIMSON, {"drag": 1.0})
		decals = decals.filter(func(dc): return float(dc.t) < float(dc.life))
		queue_redraw()
		glow.queue_redraw()
		if is_instance_valid(ground):
			ground.queue_redraw()

	func _update_parts(delta: float) -> void:
		var keep: Array = []
		for q in parts:
			q.t = float(q.t) + delta
			if float(q.t) >= float(q.life):
				continue
			var k: String = q.k
			if k == "mote":
				var u := HackanFx.unit(q.get("home"))
				if float(q.t) > float(q.delay) and u != null and not u.dead:
					# Homing: steer toward his chest, faster and faster; absorbed on arrival.
					var target: Vector2 = u.global_position
					var tz := 55.0 - float(q.z)
					if q.has("blade"):
						target = _blade(u)
						tz = 50.0 - float(q.z)
					elif q.has("over"):
						tz = 150.0 - float(q.z)
					var to: Vector2 = target - q.p
					var pull := 2600.0 * (float(q.t) - float(q.delay) + 0.2)
					q.v = Vector2(q.v).lerp(to.normalized() * minf(pull, 1400.0), minf(delta * 7.0, 1.0))
					q.vz = lerpf(float(q.vz), tz * 6.0, minf(delta * 6.0, 1.0))
					if to.length() < 22.0:
						if not q.has("blade") and not q.has("over"):
							anims.append({"k": "absorb", "u": int(q.home), "t": 0.0, "dur": 0.25})
						continue
				else:
					q.v = Vector2(q.v) * maxf(1.0 - 3.0 * delta, 0.0)
					q.vz = float(q.vz) - 500.0 * delta
				var tr: Array = q.trail
				tr.append(Vector2(q.p) + Vector2(0, -float(q.z)))
				if tr.size() > 6:
					tr.pop_front()
			elif k == "drop":
				q.vz = float(q.vz) - GRAV * delta
			elif k == "ember":
				if bool(q.get("follow", false)):
					var u2 := HackanFx.unit(q.get("home"))
					if u2 != null:
						q.p = Vector2(q.p) + (u2.global_position - Vector2(q.get("last", u2.global_position)))
						q.last = u2.global_position
				q.vz = float(q.vz) + 40.0 * delta
			elif k == "spark":
				q.vz = float(q.vz) - 700.0 * delta
			var dr := float(q.drag)
			if dr > 0.0:
				q.v = Vector2(q.v) * maxf(1.0 - dr * delta, 0.0)
			q.p = Vector2(q.p) + Vector2(q.v) * delta
			q.z = float(q.z) + float(q.vz) * delta
			if float(q.z) <= 0.0:
				if k == "drop":
					if rng.randf() < 0.55:
						_splat(q.p, float(q.s) * rng.randf_range(1.6, 3.0), q.col)
					continue
				q.z = 0.0
				q.vz = 0.0
			keep.append(q)
		parts = keep

	func _update_anims(delta: float) -> void:
		var keep: Array = []
		for a in anims:
			a.t = float(a.t) + delta
			if float(a.t) >= float(a.dur):
				if a.k == "q_charge":
					var u0 := HackanFx.unit(a.get("u"))
					if u0 != null:
						anims_flash(u0.global_position)
				continue
			match str(a.k):
				"q_charge":
					# Crimson energy spirals into the blade; more and more of it.
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					a.acc = float(a.acc) + delta * (40.0 + 120.0 * float(a.t) / float(a.dur))
					var hand := _blade(u)
					while float(a.acc) >= 1.0:
						a.acc = float(a.acc) - 1.0
						var ang := rng.randf() * TAU
						var rr := rng.randf_range(60, 150)
						_add("mote", hand + Vector2.from_angle(ang) * rr, rng.randf_range(20, 110), Vector2.from_angle(ang + PI * 0.5) * 260.0, 0.0,
							0.5, rng.randf_range(1.8, 3.2), CRIMSON.lightened(rng.randf() * 0.4), {"home": int(a.u), "delay": 0.0, "trail": [], "blade": true})
				"q_sweep":
					# Droplets and sparks fly off the head of the sweep as it passes.
					var f := _sweep_head(float(a.t))
					var prev := float(a.get("prev", 0.0))
					a.prev = f
					var d0: Vector2 = a.dir
					var steps := int((f - prev) * 26.0) + (1 if f > prev else 0)
					for s in steps:
						var hf := lerpf(prev, f, float(s + 1) / maxf(steps, 1))
						var ang := d0.angle() - PI * 0.5 + PI * hf
						var r := float(a.r)
						var tip := Vector2(a.p) + Vector2.from_angle(ang) * r * rng.randf_range(0.6, 1.0)
						var tang := Vector2.from_angle(ang + PI * 0.5)
						_blood(tip, 50.0, (tang * 0.7 + Vector2.from_angle(ang) * 0.6).normalized(), 3, 520.0, 0.35, 220.0, 0.9)
						_sparks(tip, 52.0, tang, 2, 700.0, 0.25, CORE if s % 2 == 0 else HOT)
						if s % 3 == 0:
							_mist(tip, 40.0, 1, 50.0, BLOOD, 0.6)
				"e_charge":
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					a.acc = float(a.acc) + delta * 140.0
					var top: Vector2 = u.global_position
					while float(a.acc) >= 1.0:
						a.acc = float(a.acc) - 1.0
						var ang := rng.randf() * TAU
						_add("mote", top + Vector2.from_angle(ang) * rng.randf_range(50, 110), rng.randf_range(60, 200), Vector2.ZERO, 0.0,
							0.4, rng.randf_range(1.8, 3.0), HOT if rng.randf() < 0.3 else CRIMSON, {"home": int(a.u), "delay": 0.0, "trail": [], "over": true})
				"e_slash":
					# Geysers of blood burst along the cut, a moment after the blade passes.
					var ln := float(a.len)
					var head := clampf(float(a.t) / 0.13, 0.0, 1.0) * ln
					var done := float(a.done)
					var p0: Vector2 = a.p
					var d1: Vector2 = a.dir
					while done + 70.0 <= head:
						done += 70.0
						var at := p0 + d1 * done
						_blood(at, 10.0, Vector2.UP, 5, 180.0, PI, 640.0, 0.9)
						_mist(at, 10.0, 2, 46.0, BLOOD, 0.7)
						_sparks(at, 20.0, d1.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0), 3, 420.0, 0.5, HOT)
					a.done = done
			keep.append(a)
		anims = keep

	func anims_flash(at: Vector2) -> void:
		anims.append({"k": "ready", "p": at, "t": 0.0, "dur": 0.2})

	## Where his sword is (roughly): in front of him, at hip height.
	func _blade(u: Unit) -> Vector2:
		return u.global_position + Vector2.from_angle(u.face_angle) * 40.0

	func _sweep_head(t: float) -> float:
		var f := clampf(t / 0.16, 0.0, 1.0)
		return 1.0 - pow(1.0 - f, 3.0)

	func _update_auras(delta: float) -> void:
		for id in states.keys():
			var st: Dictionary = states[id]
			var u := HackanFx.unit(id)
			if u == null:
				states.erase(id)
				continue
			if u.dead or not u.visible:
				continue
			var acc: Dictionary = _aura_t.get(id, {"w": 0.0, "r": 0.0, "drip": 0.0, "ghost": 0.0})
			_aura_t[id] = acc
			var c := u.global_position
			# Moving: from his position over the last frames (clients don't know other units' velocity).
			var last: Vector2 = acc.get("pos", c)
			var vel: Vector2 = (c - last) / maxf(delta, 0.001)
			acc.pos = c
			acc.vel = Vector2(acc.get("vel", Vector2.ZERO)).lerp(vel, 0.3)
			var moving := Vector2(acc.vel).length() > 40.0
			# Always: his blade drips blood, faster the more health he is missing.
			var miss := 1.0 - clampf(u.hp / maxf(float(u.stats.max_hp), 1.0), 0.0, 1.0)
			acc.drip = float(acc.drip) + delta * (0.6 + 6.0 * miss)
			while float(acc.drip) >= 1.0:
				acc.drip = float(acc.drip) - 1.0
				var tip := c + Vector2(u.facing * 62.0, 0) + Vector2(rng.randf_range(-6, 6), 0)
				_add("drop", tip, rng.randf_range(20, 40), Vector2(rng.randf_range(-15, 15), 0), -40.0, 1.0, rng.randf_range(1.6, 2.6), BLOOD)
			# Low on health: faint red vapor breathes out of his helm.
			if miss > 0.65:
				acc.breath = float(acc.get("breath", 0.0)) + delta * (4.0 + 12.0 * (miss - 0.65) / 0.35)
				while float(acc.breath) >= 1.0:
					acc.breath = float(acc.breath) - 1.0
					_add("mist", c + Vector2(u.facing * rng.randf_range(6, 16), rng.randf_range(-4, 4)), rng.randf_range(100, 115),
						Vector2(u.facing * rng.randf_range(10, 40), 0), rng.randf_range(25, 50), rng.randf_range(0.7, 1.1), rng.randf_range(8, 14),
						CRIMSON.darkened(0.2), {"drag": 1.5})
			if bool(st.get("w", false)):
				acc.w = float(acc.w) + delta * 26.0
				while float(acc.w) >= 1.0:
					acc.w = float(acc.w) - 1.0
					var a := rng.randf() * TAU
					_add("ember", c + Vector2.from_angle(a) * rng.randf_range(20, 45), rng.randf_range(0, 60), Vector2.ZERO, rng.randf_range(110, 220),
						rng.randf_range(0.4, 0.7), rng.randf_range(2.0, 3.4), CRIMSON if rng.randf() < 0.7 else EMBER, {"home": int(id), "follow": true})
				if moving:
					var back := -Vector2(acc.vel).normalized()
					_add("spark", c + back * 30.0 + Vector2(rng.randf_range(-24, 24), rng.randf_range(-10, 10)), rng.randf_range(20, 90), back * 500.0, 0.0,
						0.18, 1.6, Color(CRIMSON, 0.8), {"drag": 4.0})
			if bool(st.get("r", false)):
				acc.r = float(acc.r) + delta * 70.0
				while float(acc.r) >= 1.0:
					acc.r = float(acc.r) - 1.0
					var a := rng.randf() * TAU
					var rr := rng.randf_range(10, 55)
					_add("ember", c + Vector2.from_angle(a) * rr, rng.randf_range(0, 20), Vector2.from_angle(a) * 10.0, rng.randf_range(160, 380),
						rng.randf_range(0.35, 0.75), rng.randf_range(2.6, 5.0), EMBER if rng.randf() < 0.35 else CRIMSON, {"home": int(id), "follow": true, "flame": true})
				if moving:
					# A trail of blood vapor behind him.
					acc.trail = float(acc.get("trail", 0.0)) + delta * 30.0
					var back2 := -Vector2(acc.vel).normalized()
					while float(acc.trail) >= 1.0:
						acc.trail = float(acc.trail) - 1.0
						_add("mist", c + back2 * rng.randf_range(10, 40) + Vector2(rng.randf_range(-20, 20), rng.randf_range(-8, 8)), rng.randf_range(20, 100),
							back2 * rng.randf_range(20, 60), rng.randf_range(5, 30), rng.randf_range(0.5, 0.8), rng.randf_range(16, 28),
							BLOOD if rng.randf() < 0.6 else CRIMSON.darkened(0.1), {"drag": 1.2})
				if moving and u.sprite != null:
					acc.ghost = float(acc.ghost) - delta
					if float(acc.ghost) <= 0.0:
						acc.ghost = 0.07
						u._ghost(c + u.sprite.position, Color(1.0, 0.08, 0.12, 0.5), 0.32)

	# ----------------------------------------------------------------- draw ---
	## Ground layer: splats, cracks, the Q wind-up area, the R pool and W ring.
	func _draw_ground(n: Node2D) -> void:
		for dc in decals:
			var fa := 1.0 - clampf((float(dc.t) - float(dc.life) * 0.6) / (float(dc.life) * 0.4), 0.0, 1.0)
			if dc.kind == "splat":
				var p: Vector2 = dc.p
				var r := float(dc.r) * (0.6 + 0.4 * clampf(float(dc.t) / 0.12, 0.0, 1.0))
				var col: Color = dc.col
				n.draw_circle(p, r, Color(col.darkened(0.25), 0.8 * fa))
				var sd := int(dc.seed)
				for i in 5:
					var a := float(dc.rot) + i * 1.7 + sd * 0.01
					var off := Vector2.from_angle(a) * r * (0.7 + 0.25 * sin(sd + i * 3.0))
					n.draw_circle(p + off, r * (0.28 + 0.12 * cos(sd * 0.3 + i)), Color(col.darkened(0.3), 0.75 * fa))
				n.draw_circle(p + Vector2(-r * 0.25, -r * 0.25), r * 0.3, Color(col.lightened(0.25), 0.35 * fa))
			elif dc.kind == "crack":
				var pts: PackedVector2Array = dc.pts
				var a2 := clampf(1.0 - float(dc.t) / float(dc.life), 0.0, 1.0)
				n.draw_polyline(pts, Color(0.06, 0.0, 0.0, 0.85 * a2), 9.0, true)
				n.draw_polyline(pts, Color(BLOOD, 0.9 * a2), 4.0, true)
		for id in states.keys():
			var st: Dictionary = states[id]
			var u := HackanFx.unit(id)
			if u == null or u.dead or not u.visible:
				continue
			var c := u.global_position
			if bool(st.get("r", false)):
				var pulse := 0.5 + 0.5 * sin(life * 7.0)
				n.draw_circle(c, u.radius * 1.55, Color(BLOOD_DK, 0.55))
				n.draw_arc(c, u.radius * (1.55 + 0.08 * pulse), 0, TAU, 48, Color(CRIMSON, 0.7), 3.0, true)
				for i in 8:
					var a := life * 1.4 + i * TAU / 8.0
					n.draw_arc(c, u.radius * 1.9, a, a + 0.45, 8, Color(CRIMSON, 0.55), 4.0, true)
			if bool(st.get("w", false)):
				n.draw_arc(c, u.radius * (1.2 + 0.06 * sin(life * 10.0)), 0, TAU, 40, Color(CRIMSON, 0.5), 2.5, true)
		for a in anims:
			match str(a.k):
				"q_charge":
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					var c := u.global_position
					var dir := Vector2.from_angle(u.face_angle)
					var f := clampf(float(a.t) / float(a.dur), 0.0, 1.0)
					var r := float(a.r)
					var ri := float(a.inner)
					var a0 := dir.angle() - PI * 0.5
					var a1 := dir.angle() + PI * 0.5
					# The half circle both teams see: faint, the outer half (where the extra attacks land) brighter,
					# and a fill sweeping outward as the wind-up runs out.
					_half(n, c, 0.0, r, a0, a1, Color(BLOOD_DK, 0.18))
					_half(n, c, ri, r, a0, a1, Color(CRIMSON, 0.14 + 0.1 * f))
					_half(n, c, 0.0, r * f, a0, a1, Color(CRIMSON, 0.16))
					n.draw_arc(c, r, a0, a1, 40, Color(CRIMSON, 0.85), 3.0, true)
					n.draw_arc(c, ri, a0, a1, 32, Color(HOT, 0.45), 2.0, true)
					n.draw_line(c + Vector2.from_angle(a0) * 20.0, c + Vector2.from_angle(a0) * r, Color(CRIMSON, 0.6), 2.0, true)
					n.draw_line(c + Vector2.from_angle(a1) * 20.0, c + Vector2.from_angle(a1) * r, Color(CRIMSON, 0.6), 2.0, true)
				"q_sweep":
					var fa := 1.0 - clampf((float(a.t) - 0.16) / 0.44, 0.0, 1.0)
					var d0: Vector2 = a.dir
					_half(n, a.p, 0.0, float(a.r), d0.angle() - PI * 0.5, d0.angle() + PI * 0.5, Color(BLOOD, 0.16 * fa))
				"w":
					var f := float(a.t) / float(a.dur)
					var u := HackanFx.unit(a.get("u"))
					var c: Vector2 = u.global_position if u != null else Vector2(a.p)
					n.draw_arc(c, 40.0 + 190.0 * (1.0 - pow(1.0 - f, 3.0)), 0, TAU, 56, Color(CRIMSON, 0.8 * (1.0 - f)), 10.0 * (1.0 - f) + 2.0, true)
				"r":
					var f := float(a.t) / float(a.dur)
					var c: Vector2 = a.p
					for i in 3:
						var g := clampf(f * 1.6 - i * 0.18, 0.0, 1.0)
						if g <= 0.0 or g >= 1.0:
							continue
						n.draw_arc(c, 50.0 + 380.0 * (1.0 - pow(1.0 - g, 2.5)), 0, TAU, 72, Color(CRIMSON if i == 0 else BLOOD, 0.85 * (1.0 - g)), 16.0 * (1.0 - g) + 2.0, true)
					n.draw_circle(c, 140.0 * minf(f * 4.0, 1.0), Color(BLOOD_DK, 0.45 * (1.0 - f)))

	func _half(n: CanvasItem, c: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color) -> void:
		if r1 <= r0 + 0.5:
			return
		var pts := PackedVector2Array()
		var seg := 32
		for i in seg + 1:
			pts.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / seg)) * r1)
		if r0 <= 0.5:
			pts.append(c)
		else:
			for i in range(seg, -1, -1):
				pts.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / seg)) * r0)
		n.draw_colored_polygon(pts, col)

	## Body layer (normal blend, above the units): droplets, mist, the dark edges of slashes.
	func _draw() -> void:
		for q in parts:
			var k: String = q.k
			var f := float(q.t) / float(q.life)
			var p: Vector2 = Vector2(q.p) + Vector2(0, -float(q.z))
			if k == "drop":
				var v: Vector2 = Vector2(q.v) + Vector2(0, -float(q.vz))
				var s := float(q.s)
				var col: Color = q.col
				var tail := v * 0.018
				if tail.length() > s * 3.5:
					tail = tail.normalized() * s * 3.5
				draw_line(p - tail, p, Color(col, 0.9), s * 1.1, true)
				draw_circle(p, s * 0.75, col)
				draw_circle(p - Vector2(s * 0.25, s * 0.25), s * 0.28, Color(1, 0.6, 0.6, 0.5))
			elif k == "mist":
				var s2 := float(q.s) * (0.6 + 0.8 * f)
				var col2: Color = q.col
				var a := 0.38 * (1.0 - f)
				draw_circle(p, s2, Color(col2, a * 0.45))
				draw_circle(p, s2 * 0.6, Color(col2, a * 0.6))
		for a in anims:
			match str(a.k):
				"q_sweep":
					var t := float(a.t)
					var head := _sweep_head(t)
					var fa := 1.0 - clampf((t - 0.16) / 0.44, 0.0, 1.0)
					var d0: Vector2 = a.dir
					var a0 := d0.angle() - PI * 0.5
					var aw := a0 + PI * head
					var r := float(a.r) * (1.0 + 0.06 * clampf((t - 0.16) / 0.4, 0.0, 1.0))
					var tail := maxf(a0, aw - PI * (0.55 + 0.45 * clampf(t / 0.2, 0.0, 1.0)))
					HackanFx.crescent(self, Vector2(a.p) + Vector2(0, -40), r * 0.5, r * 0.9, tail, aw, Color(BLOOD_DK, 0.55 * fa), Color(BLOOD_DK, 0.0), 30, false)
				"x":
					var f2 := float(a.t) / float(a.dur)
					var p2: Vector2 = Vector2(a.p) + Vector2(0, -46)
					var L := 70.0 * (1.0 + (0.35 if bool(a.crit) else 0.0))
					for s in [-1.0, 1.0]:
						var dv := Vector2.from_angle(float(a.rot) + s * 0.75) * L
						var g := clampf(f2 * 4.0, 0.0, 1.0)
						HackanFx.lens(self, p2 - dv, p2 - dv + dv * 2.0 * g, 12.0, Color(BLOOD_DK, 0.9 * (1.0 - f2)), Color(BLOOD_DK, 0.0))
				"e_slash":
					var t3 := float(a.t)
					var ln := float(a.len)
					var head3 := clampf(t3 / 0.13, 0.0, 1.0)
					var fa3 := 1.0 - clampf((t3 - 0.13) / 0.6, 0.0, 1.0)
					var p3: Vector2 = a.p
					var d3: Vector2 = a.dir
					HackanFx.lens(self, p3 + d3 * 30.0 + Vector2(0, -30), p3 + d3 * (30.0 + (ln - 30.0) * head3) + Vector2(0, -10), float(a.w) * 0.95,
						Color(BLOOD_DK, 0.8 * fa3), Color(BLOOD_DK, 0.0), 20)

	## Glow layer (additive): slash cores, sparks, motes, embers, flashes.
	func _draw_glow(n: Node2D) -> void:
		for q in parts:
			var k: String = q.k
			var f := float(q.t) / float(q.life)
			var p: Vector2 = Vector2(q.p) + Vector2(0, -float(q.z))
			var col: Color = q.col
			match k:
				"spark":
					var v: Vector2 = Vector2(q.v) + Vector2(0, -float(q.vz))
					var tail := v * 0.035
					n.draw_line(p - tail, p, Color(col, 1.0 - f), float(q.s), true)
				"mote":
					var tr: Array = q.trail
					var s := float(q.s)
					for i in tr.size():
						var tp: Vector2 = tr[i]
						n.draw_circle(tp, s * (0.35 + 0.5 * float(i) / maxf(tr.size(), 1)), Color(col, 0.25 + 0.4 * float(i) / maxf(tr.size(), 1)))
					n.draw_texture_rect(tex, Rect2(p - Vector2(s, s) * 3.0, Vector2(s, s) * 6.0), false, Color(col, 0.7))
					n.draw_circle(p, s * 0.6, Color(CORE, 0.8))
				"ember":
					var s2 := float(q.s) * (1.0 - f * 0.7)
					var c2 := col.lerp(EMBER, f) if bool(q.get("flame", false)) else col
					n.draw_texture_rect(tex, Rect2(p - Vector2(s2, s2 * 1.4) * 2.4, Vector2(s2 * 4.8, s2 * 6.7)), false, Color(c2, 0.75 * (1.0 - f)))
				"glint":
					n.draw_texture_rect(tex, Rect2(p - Vector2.ONE * float(q.s), Vector2.ONE * float(q.s) * 2.0), false, Color(col, 1.0 - f))
		for id in states.keys():
			var st: Dictionary = states[id]
			var u := HackanFx.unit(id)
			if u == null or u.dead or not u.visible:
				continue
			var c := u.global_position
			if bool(st.get("r", false)):
				var pulse := 0.6 + 0.4 * sin(life * 9.0)
				n.draw_texture_rect(tex, Rect2(c + Vector2(-90, -150), Vector2(180, 190)), false, Color(CRIMSON, 0.35 * pulse))
				# Blood orbiting his chest.
				for i in 5:
					var a := life * 3.2 + i * TAU / 5.0
					var op := c + Vector2(cos(a) * 62.0, -60.0 + sin(a) * 20.0)
					n.draw_texture_rect(tex, Rect2(op - Vector2(9, 9), Vector2(18, 18)), false, Color(CRIMSON, 0.9))
					n.draw_circle(op, 2.5, Color(HOT, 0.9))
			if bool(st.get("w", false)):
				n.draw_texture_rect(tex, Rect2(c + Vector2(-70, -120), Vector2(140, 150)), false, Color(CRIMSON, 0.16 + 0.06 * sin(life * 12.0)))
				# The shield: a translucent red shell around him, a bright rim and a slow highlight running over it.
				var sc := c + Vector2(0, -52)
				var sr := maxf(u.radius, 40.0) * 1.35 + 3.0 * sin(life * 5.0)
				n.draw_circle(sc, sr, Color(CRIMSON, 0.06))
				n.draw_arc(sc, sr, 0, TAU, 48, Color(CRIMSON, 0.42), 3.0, true)
				n.draw_arc(sc, sr * 0.93, 0, TAU, 48, Color(CRIMSON, 0.14), 6.0, true)
				var ha := life * 1.6
				n.draw_arc(sc, sr * 0.97, ha, ha + 0.9, 12, Color(HOT, 0.5), 2.5, true)
				n.draw_arc(sc, sr * 0.97, ha + PI, ha + PI + 0.5, 8, Color(HOT, 0.3), 2.0, true)
		for dc in decals:
			if dc.kind == "crack":
				# The crack keeps glowing, fading out with the slow.
				var gl := clampf(1.0 - float(dc.t) / float(dc.life), 0.0, 1.0)
				var flick := 0.8 + 0.2 * sin(life * 13.0 + float(dc.t) * 3.0)
				n.draw_polyline(dc.pts, Color(CRIMSON, 0.55 * gl * flick), 7.0, true)
				n.draw_polyline(dc.pts, Color(EMBER, 0.7 * gl * gl), 2.0, true)
		for a in anims:
			var t := float(a.t)
			var f := t / float(a.dur)
			match str(a.k):
				"w_pulse":
					var u := HackanFx.unit(a.get("u"))
					var c5: Vector2 = (u.global_position if u != null else Vector2(a.p)) + Vector2(0, -52)
					n.draw_arc(c5, 50.0 + 45.0 * f, 0, TAU, 40, Color(CRIMSON, 0.8 * (1.0 - f)), 5.0 * (1.0 - f) + 1.0, true)
					n.draw_texture_rect(tex, Rect2(c5 - Vector2(55, 55), Vector2(110, 110)), false, Color(CRIMSON, 0.35 * (1.0 - f)))
				"hitflash":
					var p: Vector2 = Vector2(a.p) + Vector2(0, -46)
					n.draw_texture_rect(tex, Rect2(p - Vector2(46, 46), Vector2(92, 92)), false, Color(CRIMSON, 0.9 * (1.0 - f)))
					n.draw_circle(p, 10.0 * (1.0 - f), Color(CORE, 1.0 - f))
				"absorb":
					var u := HackanFx.unit(a.get("u"))
					if u != null:
						var p2 := u.global_position + Vector2(0, -55)
						n.draw_texture_rect(tex, Rect2(p2 - Vector2(30, 30) * (1.0 + f), Vector2(60, 60) * (1.0 + f)), false, Color(CRIMSON, 0.5 * (1.0 - f)))
				"ready":
					var p3: Vector2 = Vector2(a.p) + Vector2(0, -50)
					n.draw_texture_rect(tex, Rect2(p3 - Vector2(70, 70), Vector2(140, 140)), false, Color(HOT, 0.8 * (1.0 - f)))
				"q_charge":
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					var b := _blade(u) + Vector2(0, -50)
					var s := 16.0 + 40.0 * f + 6.0 * sin(life * 30.0)
					n.draw_texture_rect(tex, Rect2(b - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(CRIMSON, 0.9))
					n.draw_texture_rect(tex, Rect2(b - Vector2(s, s) * 0.4, Vector2(s, s) * 0.8), false, Color(CORE, 0.8))
				"q_sweep":
					var head := _sweep_head(t)
					var fa := 1.0 - clampf((t - 0.16) / 0.44, 0.0, 1.0)
					var d0: Vector2 = a.dir
					var a0 := d0.angle() - PI * 0.5
					var aw := a0 + PI * head
					var r := float(a.r) * (1.0 + 0.06 * clampf((t - 0.16) / 0.4, 0.0, 1.0))
					var c := Vector2(a.p) + Vector2(0, -40)
					var tail := maxf(a0, aw - PI * (0.55 + 0.45 * clampf(t / 0.2, 0.0, 1.0)))
					HackanFx.crescent(n, c, r * 0.62, r * 1.0, tail, aw, Color(CRIMSON, 0.8 * fa), Color(CRIMSON, 0.0), 30, false)
					HackanFx.crescent(n, c, r * 0.86, r * 0.98, maxf(tail, aw - PI * 0.45), aw, Color(CORE, 0.9 * fa), Color(HOT, 0.0), 24, false)
					if head < 1.0:
						var tip := c + Vector2.from_angle(aw) * r * 0.9
						n.draw_texture_rect(tex, Rect2(tip - Vector2(60, 60), Vector2(120, 120)), false, Color(HOT, 0.9))
					# The outer half lights up where the extra attacks land.
					var ri := float(a.inner)
					n.draw_arc(c + Vector2(0, 40), (ri + r) * 0.5, a0, a0 + PI * head, 32, Color(CRIMSON, 0.12 * fa), r - ri, false)
				"x":
					var p4: Vector2 = Vector2(a.p) + Vector2(0, -46)
					var L := 70.0 * (1.0 + (0.35 if bool(a.crit) else 0.0))
					var g := clampf(f * 4.0, 0.0, 1.0)
					for s2 in [-1.0, 1.0]:
						var dv := Vector2.from_angle(float(a.rot) + s2 * 0.75) * L
						HackanFx.lens(n, p4 - dv, p4 - dv + dv * 2.0 * g, 8.0, Color(CORE, 1.0 - f), Color(CRIMSON, 0.0))
					n.draw_texture_rect(tex, Rect2(p4 - Vector2(50, 50), Vector2(100, 100)), false, Color(CRIMSON, 0.8 * (1.0 - f)))
				"w":
					var u := HackanFx.unit(a.get("u"))
					var c2: Vector2 = u.global_position if u != null else Vector2(a.p)
					# Three red ribbons spiral up around him.
					for i in 3:
						var pts := PackedVector2Array()
						for j in 14:
							var h := float(j) / 13.0
							var ang := life * 0.0 + f * 9.0 + i * TAU / 3.0 + h * 3.5
							pts.append(c2 + Vector2(cos(ang) * (55.0 - 15.0 * h), -10.0 - 150.0 * h * minf(f * 2.5, 1.0) + sin(ang) * 16.0))
						n.draw_polyline(pts, Color(CRIMSON, 0.85 * (1.0 - f)), 6.0 * (1.0 - f) + 1.5, true)
					n.draw_texture_rect(tex, Rect2(c2 + Vector2(-110, -170), Vector2(220, 220)), false, Color(CRIMSON, 0.6 * (1.0 - f)))
				"e_charge":
					var u := HackanFx.unit(a.get("u"))
					if u == null or u.dead:
						continue
					var top := u.global_position + Vector2(0, -150)
					var s3 := 20.0 + 50.0 * f
					n.draw_texture_rect(tex, Rect2(top - Vector2(s3, s3), Vector2(s3, s3) * 2.0), false, Color(CRIMSON, 0.95))
					n.draw_line(top + Vector2(0, -s3 * 1.4), top + Vector2(0, s3 * 1.4), Color(CORE, 0.9), 3.0, true)
					n.draw_line(top + Vector2(-s3, 0), top + Vector2(s3, 0), Color(CORE, 0.6), 2.0, true)
				"e_slash":
					var ln := float(a.len)
					var head3 := clampf(t / 0.13, 0.0, 1.0)
					var fa3 := 1.0 - clampf((t - 0.13) / 0.6, 0.0, 1.0)
					var p3: Vector2 = a.p
					var d3: Vector2 = a.dir
					var a3 := p3 + d3 * 30.0 + Vector2(0, -30)
					var b3 := p3 + d3 * (30.0 + (ln - 30.0) * head3) + Vector2(0, -10)
					HackanFx.lens(n, a3, b3, float(a.w) * 0.7, Color(CRIMSON, 0.95 * fa3), Color(CRIMSON, 0.0), 20)
					HackanFx.lens(n, a3, b3, float(a.w) * 0.22, Color(CORE, fa3), Color(HOT, 0.0), 20)
					if head3 < 1.0:
						n.draw_texture_rect(tex, Rect2(b3 - Vector2(70, 70), Vector2(140, 140)), false, Color(HOT, 0.95))
					# The glowing crack.
					for dc in decals:
						if dc.kind == "crack" and Vector2(dc.p) == p3:
							var pts: PackedVector2Array = dc.pts
							var cut := int(pts.size() * head3)
							if cut >= 2:
								n.draw_polyline(pts.slice(0, cut), Color(EMBER, 0.9 * fa3), 3.0, true)
				"r":
					var c4: Vector2 = a.p
					# A pillar of blood-light and a bright flash.
					var g := minf(f * 5.0, 1.0)
					var fade := 1.0 - f
					n.draw_texture_rect(tex, Rect2(c4 + Vector2(-60, -420 * g), Vector2(120, 420 * g + 30)), false, Color(CRIMSON, 0.85 * fade))
					n.draw_texture_rect(tex, Rect2(c4 + Vector2(-22, -380 * g), Vector2(44, 380 * g + 20)), false, Color(CORE, 0.7 * fade))
					n.draw_texture_rect(tex, Rect2(c4 - Vector2(220, 260), Vector2(440, 440)), false, Color(CRIMSON, 0.7 * fade * fade))
