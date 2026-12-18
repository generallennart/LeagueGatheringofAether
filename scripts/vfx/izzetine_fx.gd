class_name IzzetineFx
extends Node2D
## Visuals for Izzerator Izzetine the Unstable (characters/izzetine). Visual language (CHARS/izzetine/work/PLAN.md):
##   red  = fire and lightning: vermilion body #FF5A14, white-yellow lightning core #FFF6C8, deep ember #A81E04
##   blue = arcane and frost:   cyan body #2FB8FF, ice-white core #E8FAFF, deep #0E4AB0
##   colorless = quicksilver:   silver #D8DDE6, shade #8E9AB0 (never violet)
## Her puddles are glossy liquid pools with a bright rim and slow ripples; chain reactions are drawn as hard arcs
## between puddles so the order of the chain reads. Played on every client; gameplay never reads it.
##
##   IzzetineFx.play(w, d)        one World.fx("izz", d) event (d.k is the effect, see the match in IzLayer.add)
##   IzzetineFx.register_looks()  projectile look "izz_shot" (Shock and Thought Scour missiles)
##   IzzetineFx.draw_state(c, n)  her colour aura, R stacks and the W choice hint (champion "draw" hook)
##   IzzetineFx.draw_puddle(p)    an IzzPuddle draws itself with this
## Performance: one IzLayer per world (all Izzetines share it): records + particles, two canvas items (normal and
## additive), hard cap MAX_PARTS particles. No node per effect.

const RED := Color(1.0, 0.353, 0.078)          # #FF5A14
const RED_HOT := Color(1.0, 0.965, 0.784)      # #FFF6C8 lightning core
const RED_DEEP := Color(0.659, 0.118, 0.016)   # #A81E04
const BLUE := Color(0.184, 0.722, 1.0)         # #2FB8FF
const BLUE_HOT := Color(0.91, 0.98, 1.0)       # #E8FAFF
const BLUE_DEEP := Color(0.055, 0.29, 0.69)    # #0E4AB0
const SILVER := Color(0.847, 0.867, 0.902)     # #D8DDE6
const SILVER_SH := Color(0.557, 0.604, 0.69)   # #8E9AB0
const INK := Color(0.04, 0.05, 0.08)
const MAX_PARTS := 900

static var _layers := {}


static func base(kind: int) -> Color:
	return [SILVER, RED, BLUE][clampi(kind, 0, 2)]


static func hot(kind: int) -> Color:
	return [Color.WHITE, RED_HOT, BLUE_HOT][clampi(kind, 0, 2)]


static func deep(kind: int) -> Color:
	return [SILVER_SH, RED_DEEP, BLUE_DEEP][clampi(kind, 0, 2)]


static func layer(w: World) -> IzLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = IzLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_layers[id] = f
	return f


static func play(w: World, d: Dictionary) -> void:
	var l := layer(w)
	if l != null:
		l.add(d)


static func register_looks() -> void:
	Kits.add_look("izz_shot", func(p: Projectile, n: Node2D, lit: bool) -> void: draw_shot(p, n, lit))
	Kits.add_look("izz_bolt", func(p: Projectile, n: Node2D, lit: bool) -> void: draw_bolt(p, n, lit))


## Basic attack: colorless = a silver spark dart; red = a fire bolt with a white-yellow crackle; blue = an ice shard.
## The colour is read from the caster once (her synced counter) and kept for the flight.
static func draw_bolt(p: Projectile, n: Node2D, lit: bool) -> void:
	if not p.look_state.has("kind"):
		var src = p.world.entities.get(int(p.look_state.get("src", 0))) if p.world != null else null
		p.look_state["kind"] = int(src.counters.get("izz_color", 0.0)) if src is Champion else 0
	var kind := int(p.look_state.kind)
	var tl := minf(70.0, p.global_position.distance_to(p.origin))
	if not lit:
		if tl > 2.0:
			n.draw_line(Vector2(-tl, 0), Vector2.ZERO, Color(INK, 0.35), 7.0, true)
		return
	var col := base(kind)
	soft(n, Vector2.ZERO, 20.0, Color(col, 0.55))
	if tl > 2.0:
		n.draw_line(Vector2(-tl, 0), Vector2.ZERO, Color(col, 0.45), 6.0, true)
		n.draw_line(Vector2(-tl * 0.6, 0), Vector2.ZERO, Color(hot(kind), 0.9), 2.0, true)
	match kind:
		1:
			bolt_line(n, Vector2(-tl * 0.8, 0), Vector2(4, 0), 5.0, p.net_id, Color(RED_HOT, 0.95), 1.4)
			n.draw_circle(Vector2.ZERO, 5.0, RED)
			n.draw_circle(Vector2(1, 0), 2.6, RED_HOT)
		2:
			var pts := PackedVector2Array([Vector2(9, 0), Vector2(0, -4), Vector2(-7, 0), Vector2(0, 4)])
			n.draw_colored_polygon(pts, BLUE)
			n.draw_colored_polygon(PackedVector2Array([Vector2(7, 0), Vector2(0, -2), Vector2(-3, 0), Vector2(0, 2)]), BLUE_HOT)
		_:
			n.draw_circle(Vector2.ZERO, 4.0, SILVER)
			n.draw_circle(Vector2(1, -1), 2.0, Color.WHITE)


# ------------------------------------------------------------------ helpers ---

static func soft(n: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r <= 0.5 or col.a <= 0.005:
		return
	n.draw_texture_rect(Vfx.glow(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


static func ring(n: CanvasItem, c: Vector2, r: float, col: Color, width := 2.0, squash := 1.0) -> void:
	if r <= 0.5 or col.a <= 0.005:
		return
	var pts := PackedVector2Array()
	var seg := clampi(int(r * 0.35), 18, 72)
	for i in seg + 1:
		var a := TAU * i / seg
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * squash))
	n.draw_polyline(pts, col, width, true)


## A jagged lightning line a -> b (new shape every other frame), `amp` px sideways.
static func bolt_line(n: CanvasItem, a: Vector2, b: Vector2, amp: float, seed: int, col: Color, width: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed * 7919 + int(Engine.get_process_frames() / 2)
	var dist := a.distance_to(b)
	var segs := clampi(int(dist / 26.0), 3, 24)
	var perp := (b - a).orthogonal().normalized()
	var pts := PackedVector2Array([a])
	for i in range(1, segs):
		var t := float(i) / segs
		pts.append(a.lerp(b, t) + perp * r.randf_range(-amp, amp) * sin(PI * t))
	pts.append(b)
	n.draw_polyline(pts, col, width, true)


static func burst_star(n: CanvasItem, c: Vector2, r: float, rays: int, col: Color, width: float, rot := 0.0) -> void:
	for i in rays:
		var a := rot + TAU * i / rays
		var len := r * (0.7 + 0.3 * float((i * 37) % 7) / 6.0)
		n.draw_line(c + Vector2.from_angle(a) * r * 0.25, c + Vector2.from_angle(a) * len, col, width, true)


static func unit_of(w: World, id) -> Unit:
	if w == null:
		return null
	var u = w.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit else null


# ------------------------------------------------------------------ missiles ---

## Shock: a quicksilver ball of static (white core, silver shell, little arcs). Thought Scour: a cyan arcane comet.
static func draw_shot(p: Projectile, n: Node2D, lit: bool) -> void:
	var shot := str(p.look_state.get("shot", "shock"))
	var tl := minf(90.0 if shot == "shock" else 120.0, p.global_position.distance_to(p.origin))
	if not lit:
		n.draw_circle(Vector2(0, 0), 9.0, Color(INK, 0.35))
		return
	if shot == "scour":
		soft(n, Vector2.ZERO, 26.0, Color(BLUE, 0.55))
		if tl > 2.0:
			var pts := PackedVector2Array([Vector2.ZERO, Vector2(-tl * 0.5, 0), Vector2(-tl, 0)])
			n.draw_polyline(pts, Color(BLUE, 0.35), 9.0, true)
			n.draw_line(Vector2(-tl * 0.7, 0), Vector2.ZERO, Color(BLUE, 0.8), 4.0, true)
			n.draw_line(Vector2(-tl * 0.35, 0), Vector2.ZERO, Color(BLUE_HOT, 0.95), 1.6, true)
		var spin := Time.get_ticks_msec() * 0.012
		for i in 3:
			var a := spin + TAU * i / 3.0
			n.draw_circle(Vector2.from_angle(a) * 7.0, 1.8, Color(BLUE_HOT, 0.9))
		n.draw_circle(Vector2.ZERO, 4.5, BLUE_HOT)
		return
	soft(n, Vector2.ZERO, 34.0, Color(SILVER, 0.45))
	if tl > 2.0:
		n.draw_line(Vector2(-tl, 0), Vector2.ZERO, Color(SILVER_SH, 0.35), 12.0, true)
		n.draw_line(Vector2(-tl * 0.6, 0), Vector2.ZERO, Color(SILVER, 0.7), 5.0, true)
	for i in 3:
		var a := TAU * i / 3.0 + Engine.get_process_frames() * 0.7
		bolt_line(n, Vector2.ZERO, Vector2.from_angle(a) * 18.0, 3.0, p.net_id * 3 + i, Color(1, 1, 1, 0.85), 1.2)
	n.draw_circle(Vector2.ZERO, 8.0, Color(SILVER, 0.95))
	n.draw_circle(Vector2(-2, -2), 4.0, Color.WHITE)


# ------------------------------------------------------------------ her state ---

## Champion overlay (local coordinates, feet at 0,0): red = embers rising off her right side and a warm ground ring,
## blue = a frost ring with three ice motes, R stacks = small orbs over her bar, W choice = three letters in a fan.
static func draw_state(c: Champion, n: Node2D) -> void:
	if c == null or c.dead:
		return
	var kind := int(c.counters.get("izz_color", 0.0))
	var t := Time.get_ticks_msec() * 0.001
	var rad := 46.0
	if kind == 1:
		ring(n, Vector2.ZERO, rad, Color(RED, 0.55), 2.0, 0.5)
		for i in 5:
			var ph := fmod(t * 0.9 + i * 0.21, 1.0)
			var x := 22.0 + 10.0 * sin(i * 2.3 + t * 3.0)
			n.draw_circle(Vector2(x, -30.0 - ph * 70.0), 2.2 * (1.0 - ph) + 0.6, Color(RED_HOT if i % 2 == 0 else RED, 1.0 - ph))
	elif kind == 2:
		ring(n, Vector2.ZERO, rad, Color(BLUE, 0.6), 2.0, 0.5)
		for i in 3:
			var a := t * 1.6 + TAU * i / 3.0
			var p := Vector2(cos(a) * rad, sin(a) * rad * 0.5)
			n.draw_circle(p, 2.6, Color(BLUE_HOT, 0.95))
			n.draw_circle(p, 5.0, Color(BLUE, 0.3))
	var stacks := int(c.counters.get("izz_storm", 0.0))
	if stacks > 0:
		var top := c.bar_top() - 10.0
		var shown := mini(stacks, 10)
		for i in shown:
			var x := (i - (shown - 1) * 0.5) * 9.0
			var k := 1 if i % 2 == 0 else 2
			n.draw_circle(Vector2(x, top), 3.4, Color(INK, 0.8))
			n.draw_circle(Vector2(x, top), 2.6, base(k))
		if stacks > 10:
			n.draw_string(ThemeDB.fallback_font, Vector2(shown * 4.5 + 4.0, top + 4.0), "+%d" % (stacks - 10),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.9))
	if c.counters.get("izz_pick", 0.0) > 0.0:
		var top2 := c.bar_top() - 34.0
		var font := ThemeDB.fallback_font
		var opts := [["Q", RED], ["W", SILVER], ["E", BLUE]]
		for i in 3:
			var at := Vector2((i - 1) * 26.0, top2 - (8.0 if i == 1 else 0.0))
			n.draw_circle(at, 10.0, Color(INK, 0.85))
			ring(n, at, 10.0, opts[i][1], 2.0)
			n.draw_string_outline(font, at + Vector2(-4.5, 5), opts[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, INK)
			n.draw_string(font, at + Vector2(-4.5, 5), opts[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, opts[i][1])
	if c.counters.get("izz_chan", 0.0) > 0.0:
		var f := fmod(t, 1.0)
		ring(n, Vector2.ZERO, 30.0 + 30.0 * f, Color(SILVER, 0.7 * (1.0 - f)), 2.0, 0.5)


# ------------------------------------------------------------------ puddles ---

## True world radius (the gameplay circle): a dark under-pool, the liquid body, a bright rim, glossy highlights and
## slow ripples. Fades in over 0.25 s and out over the last second.
static func draw_puddle(p: Node2D) -> void:
	var kind := int(p.get("kind"))
	var r := float(p.get("radius"))
	var life := float(p.get("life"))
	var dur := float(p.get("duration"))
	var a := clampf(life / 0.25, 0.0, 1.0) * clampf(dur - life, 0.0, 1.0)
	if bool(p.get("popped")):
		a *= 0.4
	if a <= 0.0:
		return
	var col := base(kind)
	var seed := int(p.get("net_id"))
	var pts := PackedVector2Array()
	var seg := 48
	for i in seg:
		var ang := TAU * i / seg
		var wob := 1.0 + 0.035 * sin(ang * 3.0 + seed) + 0.025 * sin(ang * 5.0 + seed * 1.7 + life * 0.8)
		pts.append(Vector2(cos(ang), sin(ang)) * r * wob)
	p.draw_colored_polygon(pts, Color(INK, 0.38 * a))
	var inner := PackedVector2Array()
	for q in pts:
		inner.append(q * 0.94)
	p.draw_colored_polygon(inner, Color(deep(kind), 0.42 * a))
	var core := PackedVector2Array()
	for q in pts:
		core.append(q * 0.72 + Vector2(-r * 0.06, -r * 0.06))
	p.draw_colored_polygon(core, Color(col, 0.30 * a))
	var closed := pts.duplicate()
	closed.append(pts[0])
	p.draw_polyline(closed, Color(INK, 0.7 * a), 5.0, true)
	p.draw_polyline(closed, Color(col, 0.95 * a), 2.5, true)
	# slow ripples
	for k in 2:
		var f := fmod(life * 0.45 + k * 0.5, 1.0)
		ring(p, Vector2.ZERO, r * (0.2 + 0.7 * f), Color(hot(kind), 0.35 * (1.0 - f) * a), 1.5)
	# gloss highlights
	p.draw_circle(Vector2(-r * 0.32, -r * 0.30), r * 0.09, Color(hot(kind), 0.55 * a))
	p.draw_circle(Vector2(-r * 0.18, -r * 0.40), r * 0.04, Color(1, 1, 1, 0.6 * a))
	# per-colour surface detail
	if kind == 1:
		for i in 4:
			var ph := fmod(life * 0.7 + i * 0.27, 1.0)
			var at := Vector2(cos(i * 2.1 + seed), sin(i * 1.7 + seed)) * r * 0.55
			p.draw_circle(at + Vector2(0, -ph * 18.0), 3.0 * (1.0 - ph) + 0.5, Color(RED_HOT, (1.0 - ph) * a))
	elif kind == 2:
		for i in 5:
			var at := Vector2(cos(i * 1.3 + seed), sin(i * 2.3 + seed)) * r * 0.6
			var s := 5.0 + 2.0 * sin(life * 2.0 + i)
			p.draw_line(at - Vector2(s, 0), at + Vector2(s, 0), Color(BLUE_HOT, 0.6 * a), 1.2, true)
			p.draw_line(at - Vector2(0, s), at + Vector2(0, s), Color(BLUE_HOT, 0.6 * a), 1.2, true)


# ------------------------------------------------------------------ the layer ---

class IzLayer extends Node2D:
	var world: World
	var recs: Array = []      # {k, t, dur, ...event data}
	var parts: Array = []     # {p, v, life, age, col, s, add, drag, g}
	var glow: Node2D
	var rng := RandomNumberGenerator.new()

	func _ready() -> void:
		z_index = 5
		glow = Node2D.new()
		glow.material = Vfx.add_material()
		glow.draw.connect(_draw_add)
		add_child(glow)
		rng.randomize()

	const DURS := {"w_dash": 0.45, "tapout": 0.7, "drawgo": 0.7, "endturn_done": 0.6, "endturn_cancel": 0.5,
		"bolt": 0.35, "pop": 0.6, "chain": 0.6, "refire": 0.35, "shock_hit": 0.35, "scour_hit": 0.4,
		"stifle": 0.6, "counter": 0.45, "fireball_hit": 0.7, "pud_fade": 0.45, "storm_copies": 0.5,
		"storm_end": 0.9}

	func add(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var r := d.duplicate()
		r.t = 0.0
		r.dur = float(DURS.get(k, 0.5))
		match k:
			"endturn", "storm_channel", "stifle_warn", "fireball":
				r.dur = maxf(float(d.get("t", 1.0)), 0.1)
			"storm_go":
				r.dur = maxf(float(d.get("t", 3.0)), 0.1)
			"endturn_done", "endturn_cancel":
				_end(int(d.get("v", 0)), "endturn")
			"puddle_gone":
				var pu = world.entities.get(int(d.get("id", 0))) if world != null else null
				if pu == null or not is_instance_valid(pu):
					return
				r.k = "pud_fade"
				r.dur = DURS.pud_fade
				r.p = pu.global_position
				r.c = int(pu.get("kind"))
				r.r = float(pu.get("radius"))
				r.expired = bool(d.get("expired", false))
				pu.visible = false
		if k == "storm_go":
			_end(int(d.get("v", 0)), "storm_channel")
		if k == "storm_end":
			_end(int(d.get("v", 0)), "storm_go")
		recs.append(r)
		_spawn(r)
		# her body clips for the W choices (played on every peer; gameplay never waits for them)
		var clip := {"tapout": "w_red", "drawgo": "w_blue", "endturn": "w_channel"}.get(k, "") as String
		if clip != "":
			var u := IzzetineFx.unit_of(world, r.get("v", 0))
			if u != null and not u.dead:
				u.play_clip(clip)
				r.next_clip = 1.5

	func _end(v: int, kind: String) -> void:
		for r in recs:
			if r.k == kind and int(r.get("v", 0)) == v:
				r.t = r.dur

	func pos_of(r: Dictionary) -> Vector2:
		if r.has("v"):
			var u := IzzetineFx.unit_of(world, r.v)
			if u != null and not u.dead:
				return u.global_position
		return r.get("p", Vector2.ZERO)

	# ---- particles ----
	func part(p: Vector2, v: Vector2, life: float, col: Color, s: float, add := true, drag := 2.0, g := 0.0) -> void:
		if parts.size() >= MAX_PARTS:
			return
		parts.append({"p": p, "v": v, "life": life, "age": 0.0, "col": col, "s": s, "add": add, "drag": drag, "g": g})

	func spray(p: Vector2, n: int, col: Color, lo: float, hi: float, life: float, s: float, add := true, g := 0.0) -> void:
		for i in n:
			var a := rng.randf() * TAU
			part(p, Vector2.from_angle(a) * rng.randf_range(lo, hi) * Vector2(1.0, 0.7), life * rng.randf_range(0.7, 1.2),
				col, s * rng.randf_range(0.7, 1.3), add, 3.0, g)

	func _spawn(r: Dictionary) -> void:
		var p: Vector2 = pos_of(r)
		match str(r.k):
			"w_dash":
				var dir := Vector2.from_angle(float(r.get("d", 0.0)))
				for i in 14:
					var at := p + dir * rng.randf_range(0.0, 250.0)
					var c := IzzetineFx.RED if i % 2 == 0 else IzzetineFx.BLUE
					part(at, -dir * rng.randf_range(40, 140) + Vector2(0, -rng.randf_range(10, 60)), 0.45, c, 3.0)
				spray(p, 8, IzzetineFx.SILVER, 60, 160, 0.4, 2.5, false, 300.0)
			"tapout":
				spray(p + Vector2(0, -50), 22, IzzetineFx.RED, 80, 260, 0.55, 3.0, true, -120.0)
				spray(p + Vector2(0, -50), 8, IzzetineFx.RED_HOT, 120, 300, 0.35, 2.0)
			"drawgo":
				spray(p + Vector2(0, -40), 18, IzzetineFx.BLUE, 60, 200, 0.6, 3.0)
				spray(p + Vector2(0, -40), 8, IzzetineFx.BLUE_HOT, 40, 120, 0.7, 2.0, true, 40.0)
			"endturn_done":
				spray(p + Vector2(0, -40), 24, IzzetineFx.SILVER, 60, 220, 0.6, 2.6)
			"endturn_cancel":
				spray(p + Vector2(0, -40), 10, IzzetineFx.SILVER_SH, 80, 200, 0.4, 2.4, false, 400.0)
			"bolt":
				var a: Vector2 = r.get("a", p)
				var b: Vector2 = r.get("b", p)
				for i in 16:
					var at := a.lerp(b, rng.randf())
					part(at, Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(30, 160), 0.4,
						IzzetineFx.RED_HOT if i % 3 == 0 else IzzetineFx.RED, 2.4)
			"pop":
				var c := int(r.get("c", 0))
				var rr := float(r.get("r", 200.0))
				spray(p, 26, IzzetineFx.base(c), rr * 0.6, rr * 1.6, 0.5, 3.2, true, 0.0)
				spray(p, 10, IzzetineFx.hot(c), rr * 0.3, rr * 0.9, 0.4, 2.2)
				if c == 0:
					spray(p, 14, IzzetineFx.SILVER_SH, 80, 220, 0.6, 3.0, false, 380.0)
				elif c == 1:
					spray(p, 16, IzzetineFx.RED_DEEP, 30, 120, 0.9, 3.5, true, -160.0)
			"chain":
				for q in r.get("pts", []):
					spray(q, 12, IzzetineFx.BLUE, 60, 220, 0.5, 2.8)
			"refire":
				spray(p, 10, IzzetineFx.SILVER, 40, 160, 0.35, 2.4)
			"shock_hit":
				spray(p, 12, IzzetineFx.SILVER, 60, 220, 0.35, 2.4)
			"scour_hit":
				spray(p, 14, IzzetineFx.BLUE, 60, 200, 0.4, 2.6)
			"stifle":
				spray(p, 30, IzzetineFx.SILVER, float(r.get("r", 200.0)) * 0.5, float(r.get("r", 200.0)) * 1.3, 0.5, 3.0)
			"counter":
				spray(p, 18, IzzetineFx.BLUE_HOT, 60, 260, 0.45, 2.6)
			"fireball_hit":
				var rr2 := float(r.get("r", 200.0))
				spray(p, 34, IzzetineFx.RED, rr2 * 0.5, rr2 * 1.5, 0.6, 3.6)
				spray(p, 14, IzzetineFx.RED_HOT, rr2 * 0.2, rr2 * 0.8, 0.4, 2.4)
				spray(p, 14, IzzetineFx.RED_DEEP, 20, 90, 1.0, 4.0, true, -140.0)
			"pud_fade":
				var c2 := int(r.get("c", 0))
				if not bool(r.get("expired", false)):
					spray(p, 10, IzzetineFx.base(c2), 40, 160, 0.4, 2.6, false, 380.0)
			"storm_go":
				spray(p + Vector2(0, -50), 20, IzzetineFx.RED, 120, 320, 0.5, 3.0)
				spray(p + Vector2(0, -50), 20, IzzetineFx.BLUE, 120, 320, 0.5, 3.0)
			"storm_copies":
				spray(p, 16, IzzetineFx.SILVER, 60, 240, 0.4, 2.4)
			"storm_end":
				spray(p + Vector2(0, -50), 16, IzzetineFx.SILVER_SH, 40, 160, 0.8, 2.6, false, 200.0)

	func _process(delta: float) -> void:
		for r in recs:
			r.t += delta
			# continuous emitters
			match str(r.k):
				"storm_channel", "storm_go":
					if rng.randf() < 0.7:
						var p := pos_of(r) + Vector2(0, -60)
						var a := rng.randf() * TAU
						var c := IzzetineFx.RED if rng.randf() < 0.5 else IzzetineFx.BLUE
						part(p + Vector2.from_angle(a) * 70.0, Vector2.from_angle(a + PI * 0.6) * 160.0, 0.45, c, 2.6, true, 1.0)
				"endturn":
					if r.t >= float(r.get("next_clip", 99.0)) and r.t < r.dur - 0.3:   # keep the channel pose looping
						r.next_clip = float(r.next_clip) + 1.5
						var cu := IzzetineFx.unit_of(world, r.get("v", 0))
						if cu != null and not cu.dead:
							cu.play_clip("w_channel")
					if rng.randf() < 0.4:
						var p2 := pos_of(r)
						part(p2 + Vector2(rng.randf_range(-36, 36), rng.randf_range(-8, 8)), Vector2(0, -70), 0.7,
							IzzetineFx.SILVER, 2.0, true, 0.5)
				"fireball":
					if rng.randf() < 0.8:
						var f := clampf(r.t / r.dur, 0.0, 1.0)
						var fp := _fireball_at(r, f)
						part(fp, Vector2(rng.randf_range(-30, 30), rng.randf_range(-40, 10)), 0.35, IzzetineFx.RED, 3.0)
		recs = recs.filter(func(r) -> bool: return r.t < r.dur)
		for q in parts:
			q.age += delta
			q.v = q.v * maxf(0.0, 1.0 - q.drag * delta) + Vector2(0, q.g * delta)
			q.p += q.v * delta
		parts = parts.filter(func(q) -> bool: return q.age < q.life)
		queue_redraw()
		glow.queue_redraw()

	func _fireball_at(r: Dictionary, f: float) -> Vector2:
		var a: Vector2 = r.get("a", r.p)
		var b: Vector2 = r.p
		return a.lerp(b, f) + Vector2(0, -sin(PI * f) * clampf(a.distance_to(b) * 0.35, 60.0, 220.0))

	# ---- drawing: normal (ground shapes, dark under-strokes, debris) ----
	func _draw() -> void:
		for q in parts:
			if not q.add:
				var f: float = q.age / q.life
				draw_circle(q.p, q.s * (1.0 - f * 0.5), Color(q.col, 1.0 - f))
		for r in recs:
			var f := clampf(r.t / r.dur, 0.0, 1.0)
			var p := pos_of(r)
			match str(r.k):
				"stifle_warn":
					var rr := float(r.get("r", 200.0))
					draw_circle(r.p, rr, Color(IzzetineFx.SILVER_SH, 0.12))
					IzzetineFx.ring(self, r.p, rr, Color(IzzetineFx.INK, 0.7), 4.0)
					IzzetineFx.ring(self, r.p, rr, Color(IzzetineFx.SILVER, 0.9), 2.0)
					IzzetineFx.ring(self, r.p, rr * f, Color(IzzetineFx.SILVER, 0.6), 2.0)
				"fireball":
					var rr2 := float(r.get("r", 200.0))
					draw_circle(r.p, rr2, Color(IzzetineFx.RED_DEEP, 0.14))
					IzzetineFx.ring(self, r.p, rr2, Color(IzzetineFx.INK, 0.7), 4.0)
					IzzetineFx.ring(self, r.p, rr2, Color(IzzetineFx.RED, 0.9), 2.0)
					draw_circle(r.p, rr2 * f, Color(IzzetineFx.RED, 0.16))
					var fp := _fireball_at(r, f)
					draw_circle(Vector2(fp.x, lerpf(r.get("a", r.p).y, r.p.y, f)), 12.0, Color(IzzetineFx.INK, 0.3))
				"bolt":
					var w := float(r.get("w", 80.0))
					IzzetineFx.bolt_line(self, r.a, r.b, w * 0.35, 7, Color(IzzetineFx.INK, 0.5 * (1.0 - f)), 7.0)
				"endturn":
					IzzetineFx.ring(self, p, 44.0, Color(IzzetineFx.INK, 0.6), 4.0, 0.5)
					var arc := PackedVector2Array()
					for i in 41:
						var a := -PI * 0.5 + TAU * f * i / 40.0
						arc.append(p + Vector2(cos(a) * 44.0, sin(a) * 22.0))
					draw_polyline(arc, IzzetineFx.SILVER, 3.0, true)
				"pud_fade":
					var c := int(r.get("c", 0))
					IzzetineFx.ring(self, r.p, float(r.r) * (1.0 + 0.15 * f), Color(IzzetineFx.base(c), 0.8 * (1.0 - f)), 2.5)
				"storm_end":
					for i in 3:
						var a2: float = r.t * 4.0 + TAU * i / 3.0
						draw_circle(p + Vector2(cos(a2) * 22.0, -110.0 + sin(a2) * 8.0), 3.0, Color(IzzetineFx.SILVER, 1.0 - f))

	# ---- drawing: additive (light) ----
	func _draw_add() -> void:
		var n := glow
		for q in parts:
			if q.add:
				var f: float = q.age / q.life
				IzzetineFx.soft(n, q.p, q.s * 3.0, Color(q.col, 0.5 * (1.0 - f)))
				n.draw_circle(q.p, q.s * (1.0 - f * 0.6), Color(q.col, 1.0 - f))
		for r in recs:
			var f := clampf(r.t / r.dur, 0.0, 1.0)
			var e := 1.0 - f
			var p := pos_of(r)
			match str(r.k):
				"w_dash":
					var dir := Vector2.from_angle(float(r.get("d", 0.0)))
					var s: Vector2 = r.p
					n.draw_line(s, s + dir * 250.0, Color(IzzetineFx.RED, 0.5 * e), 10.0 * e + 1.0, true)
					n.draw_line(s + dir.orthogonal() * 5.0, s + dir * 250.0 + dir.orthogonal() * 5.0, Color(IzzetineFx.BLUE, 0.5 * e), 6.0 * e + 1.0, true)
				"tapout":
					IzzetineFx.soft(n, p + Vector2(0, -50), 90.0 * (0.6 + f), Color(IzzetineFx.RED, 0.6 * e))
					IzzetineFx.ring(n, p, 30.0 + 70.0 * f, Color(IzzetineFx.RED_HOT, e), 3.0, 0.5)
				"drawgo":
					IzzetineFx.soft(n, p + Vector2(0, -40), 80.0 * (0.6 + f), Color(IzzetineFx.BLUE, 0.6 * e))
					IzzetineFx.ring(n, p, 30.0 + 70.0 * f, Color(IzzetineFx.BLUE_HOT, e), 3.0, 0.5)
				"endturn":
					IzzetineFx.soft(n, p + Vector2(0, -40), 60.0, Color(IzzetineFx.SILVER, 0.25 + 0.15 * sin(r.t * 8.0)))
				"endturn_done":
					IzzetineFx.soft(n, p + Vector2(0, -40), 110.0 * (0.5 + f), Color(IzzetineFx.SILVER, 0.7 * e))
					IzzetineFx.ring(n, p, 40.0 + 80.0 * f, Color(1, 1, 1, e), 3.0, 0.5)
				"bolt":
					var w := float(r.get("w", 80.0))
					var a: Vector2 = r.a
					var b: Vector2 = r.b
					n.draw_line(a, b, Color(IzzetineFx.RED, 0.35 * e), w * 0.9 * e + 2.0, true)
					IzzetineFx.bolt_line(n, a, b, w * 0.35, 7, Color(IzzetineFx.RED, e), 6.0)
					IzzetineFx.bolt_line(n, a, b, w * 0.35, 7, Color(IzzetineFx.RED_HOT, e), 2.4)
					IzzetineFx.bolt_line(n, a, b, w * 0.5, 11, Color(IzzetineFx.RED_HOT, 0.6 * e), 1.2)
					IzzetineFx.soft(n, a, 50.0, Color(IzzetineFx.RED_HOT, 0.8 * e))
				"pop":
					var c := int(r.get("c", 0))
					var rr := float(r.get("r", 200.0))
					IzzetineFx.soft(n, r.p, rr * (0.8 + 0.5 * f), Color(IzzetineFx.base(c), 0.55 * e))
					IzzetineFx.ring(n, r.p, rr * (0.3 + 0.75 * f), Color(IzzetineFx.hot(c), e), 4.0 * e + 1.0)
					IzzetineFx.ring(n, r.p, rr, Color(IzzetineFx.base(c), 0.8 * e), 2.0)
					if c == 1:
						IzzetineFx.burst_star(n, r.p, rr * (0.6 + 0.6 * f), 9, Color(IzzetineFx.RED_HOT, e), 2.5)
					elif c == 2:
						IzzetineFx.burst_star(n, r.p, rr * (0.5 + 0.5 * f), 6, Color(IzzetineFx.BLUE_HOT, e), 3.0, 0.3)
				"chain":
					var i := 0
					for l in r.get("links", []):
						IzzetineFx.bolt_line(n, l[0], l[1], 18.0, 31 + i, Color(IzzetineFx.BLUE, e), 5.0)
						IzzetineFx.bolt_line(n, l[0], l[1], 18.0, 31 + i, Color(IzzetineFx.BLUE_HOT, e), 2.0)
						i += 1
					for q in r.get("pts", []):
						IzzetineFx.soft(n, q, 120.0, Color(IzzetineFx.BLUE, 0.5 * e))
				"refire":
					IzzetineFx.soft(n, r.p, 60.0, Color(IzzetineFx.SILVER, 0.7 * e))
					IzzetineFx.ring(n, r.p, 20.0 + 40.0 * f, Color(1, 1, 1, e), 2.0)
				"shock_hit":
					IzzetineFx.soft(n, r.p, 70.0, Color(IzzetineFx.SILVER, 0.8 * e))
					for k in 4:
						IzzetineFx.bolt_line(n, r.p, r.p + Vector2.from_angle(k * 1.7 + 0.4) * 50.0, 6.0, k + 3, Color(1, 1, 1, e), 1.5)
				"scour_hit":
					var rr3 := float(r.get("r", 100.0))
					IzzetineFx.soft(n, r.p, rr3 * 1.1, Color(IzzetineFx.BLUE, 0.6 * e))
					IzzetineFx.ring(n, r.p, rr3 * (0.4 + 0.6 * f), Color(IzzetineFx.BLUE_HOT, e), 3.0)
				"stifle_warn":
					IzzetineFx.soft(n, r.p, 30.0, Color(IzzetineFx.SILVER, 0.4 + 0.3 * f))
				"stifle":
					var rr4 := float(r.get("r", 200.0))
					IzzetineFx.soft(n, r.p, rr4 * 1.1, Color(IzzetineFx.SILVER, 0.55 * e))
					IzzetineFx.ring(n, r.p, rr4 * (0.5 + 0.5 * f), Color(1, 1, 1, e), 4.0)
					# a "mute" glyph: a ring with a slash
					IzzetineFx.ring(n, r.p + Vector2(0, -40), 18.0, Color(1, 1, 1, e), 3.0)
					n.draw_line(r.p + Vector2(-13, -53), r.p + Vector2(13, -27), Color(1, 1, 1, e), 3.0, true)
				"counter":
					var a2: Vector2 = r.get("a", r.p)
					IzzetineFx.bolt_line(n, a2 + Vector2(0, -60), r.p + Vector2(0, -40), 10.0, 5, Color(IzzetineFx.BLUE, e), 5.0)
					IzzetineFx.bolt_line(n, a2 + Vector2(0, -60), r.p + Vector2(0, -40), 10.0, 5, Color(IzzetineFx.BLUE_HOT, e), 2.0)
					IzzetineFx.soft(n, r.p + Vector2(0, -40), 90.0, Color(IzzetineFx.BLUE, 0.7 * e))
					IzzetineFx.burst_star(n, r.p + Vector2(0, -40), 50.0 * (0.6 + f), 6, Color(IzzetineFx.BLUE_HOT, e), 3.0, 0.5)
				"fireball":
					var fp := _fireball_at(r, f)
					IzzetineFx.soft(n, fp, 40.0, Color(IzzetineFx.RED, 0.8))
					n.draw_circle(fp, 10.0, IzzetineFx.RED)
					n.draw_circle(fp, 5.0, IzzetineFx.RED_HOT)
				"fireball_hit":
					var rr5 := float(r.get("r", 200.0))
					IzzetineFx.soft(n, r.p, rr5 * (0.9 + 0.5 * f), Color(IzzetineFx.RED, 0.7 * e))
					IzzetineFx.ring(n, r.p, rr5 * (0.3 + 0.8 * f), Color(IzzetineFx.RED_HOT, e), 5.0 * e + 1.0)
					IzzetineFx.burst_star(n, r.p, rr5 * (0.5 + 0.7 * f), 11, Color(IzzetineFx.RED_HOT, e), 3.0)
				"pud_fade":
					var c3 := int(r.get("c", 0))
					IzzetineFx.soft(n, r.p, float(r.r) * 0.9, Color(IzzetineFx.base(c3), 0.3 * e))
				"storm_channel":
					var c0 := p + Vector2(0, -60)
					IzzetineFx.soft(n, c0, 90.0 + 30.0 * f, Color(IzzetineFx.RED, 0.35))
					IzzetineFx.soft(n, c0, 70.0 + 30.0 * f, Color(IzzetineFx.BLUE, 0.35))
					for k in 2:
						var arc := PackedVector2Array()
						for i in 25:
							var a3: float = r.t * 6.0 + PI * k + i * 0.16
							var rad := 80.0 * (1.0 - i / 30.0)
							arc.append(c0 + Vector2(cos(a3) * rad, sin(a3) * rad * 0.55))
						n.draw_polyline(arc, IzzetineFx.RED if k == 0 else IzzetineFx.BLUE, 3.0, true)
				"storm_go":
					var c1 := p + Vector2(0, -60)
					var cnt := clampi(int(r.get("n", 0)), 0, 12)
					for i in cnt:
						var a4: float = r.t * 3.0 + TAU * i / maxf(cnt, 1)
						var q2 := c1 + Vector2(cos(a4) * 56.0, sin(a4) * 26.0)
						var col := IzzetineFx.RED if i % 2 == 0 else IzzetineFx.BLUE
						IzzetineFx.soft(n, q2, 16.0, Color(col, 0.7))
						n.draw_circle(q2, 3.5, IzzetineFx.hot(1 if i % 2 == 0 else 2))
					if r.t < 0.4:
						var g: float = 1.0 - r.t / 0.4
						IzzetineFx.soft(n, c1, 200.0, Color(1, 1, 1, 0.6 * g))
						IzzetineFx.ring(n, p, 60.0 + 260.0 * (1.0 - g), Color(IzzetineFx.RED_HOT, g), 4.0, 0.5)
						IzzetineFx.ring(n, p, 40.0 + 220.0 * (1.0 - g), Color(IzzetineFx.BLUE_HOT, g), 4.0, 0.5)
				"storm_copies":
					IzzetineFx.soft(n, r.p, 80.0, Color(IzzetineFx.SILVER, 0.6 * e))
				"storm_end":
					IzzetineFx.soft(n, p + Vector2(0, -50), 70.0, Color(IzzetineFx.SILVER_SH, 0.4 * e))
