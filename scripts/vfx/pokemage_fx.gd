class_name PokeMageFx
extends RefCounted
## Visuals for Poke-Mage (characters/pokemage): a small, smug, semi-evil mage whose very long staff ends in a white
## cartoon glove with a pointing finger. Every ability is a poke. Visual language (CHARS/pokemage/work/PLAN.md):
##   pink magic   = hot pink body #FF5FB0, white-pink core #FFE0F0, deep magenta edge #A0175A
##   emoji hand   = the yellow pointing-emoji hand 👆👉👇✋ (G's direction): staff tip, Q, W giant hand, E shove, mark icon
##   comic pops   = short bold words ("POKE!", "YOU!") that pop and fade: the funny part
## Played on every client; gameplay never reads any of it.
##
##   PokeMageFx.play(w, d)                       one World.fx("pmfx", d) event (see PokeMageKit header)
##   PokeMageFx.draw_hand_projectile(p, n, lit)  the Q projectile look "pm_hand" (a flying pointing glove)
##
## Events: mark {c,u,src,d}, unmark {c,u}, boom {c,u,p,dmg}, hit {s,c,u,p,a,big} (GKit rules.fx_events),
## q_cast {c}, q_end {p}, w_cast {c,p,r,taps}, w_tap {p,r,n}, e_cast {c,t}, push {u,from,to,d},
## beam_on {c,t}, beam_off {c}, beam_hit {c,u,p}.
## Performance: one PLayer per world draws everything analytically on three canvases (ground under the units,
## body, additive glow); particles are records capped at MAX_PARTS. No nodes per effect.

const PINK := Color(1.0, 0.373, 0.69)        # #FF5FB0
const CORE := Color(1.0, 0.878, 0.941)       # #FFE0F0
const EDGE := Color(0.627, 0.09, 0.353)      # #A0175A
const INK := Color(0.16, 0.07, 0.17)         # glove outline
const GOLD := Color(0.94, 0.77, 0.33)
const HAND := Color(1.0, 0.859, 0.302)       # #FFDB4D emoji yellow
const HAND_SH := Color(0.898, 0.604, 0.184)  # #E59A2F amber shade
const HAND_NAIL := Color(1.0, 0.945, 0.722)  # #FFF1B8
const HAND_INK := Color(0.55, 0.30, 0.06)    # warm brown outline

const CHAR := "pokemage"
const SQ := 0.62                # ground-plane squash for the 50 deg camera
const MAX_PARTS := 700
const W_TAPS := [0.8, 1.2, 1.6] # seconds after the W cast (character.json delays)

## Fallback sockets (screen px from his feet, facing right) until characters/pokemage/fx/sockets.json exists.
const FALLBACK := {
	"": {"staff_tip": Vector2(34, -150), "hand_R": Vector2(20, -52), "hand_L": Vector2(-14, -50),
		"chest": Vector2(0, -62), "head": Vector2(0, -100), "feet": Vector2.ZERO},
	"beam": {"staff_tip": Vector2(190, -70), "hand_R": Vector2(20, -60), "hand_L": Vector2(40, -62),
		"chest": Vector2(6, -60), "head": Vector2(4, -96), "feet": Vector2.ZERO},
}
const CLIP_ALIAS := {"idle@beam": "r_loop", "fidget@beam": "r_loop", "hurt@beam": "r_loop"}

static var _layers := {}
static var _sockets = null
static var _glow: Texture2D = null
## Capture harness hook: called with every event. Unused in the game.
static var trace := Callable()


# =================================================================== entry ===

static func play(w: World, d: Dictionary) -> void:
	if trace.is_valid():
		trace.call(d)
	var f := layer(w)
	if f != null:
		f.event(d)


static func layer(w: World) -> PLayer:
	if w == null or w.fx_layer == null:
		return null
	var id := w.get_instance_id()
	var f = _layers.get(id)
	if not is_instance_valid(f):
		f = PLayer.new()
		f.world = w
		w.fx_layer.add_child(f)
		_layers[id] = f
	return f


static func unit(id) -> Unit:
	if Game.world == null or id == null:
		return null
	var u = Game.world.entities.get(int(id))
	return u if is_instance_valid(u) and u is Unit and not u.dead else null


static func glow_tex() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_glow = t
	return _glow


# ================================================================= sockets ===

static func _lift(u) -> float:
	var v = u.get("lift") if u != null else null
	return float(v) if v != null else 0.0


static func feet(u: Unit) -> Vector2:
	if u == null or u.sprite_info == null:
		return Vector2.ZERO
	return Vector2(u.sprite_info.offset) * float(u.stats.get("size", 1.0))


## A point on Poke-Mage relative to his unit position (sockets.json: clip -> row -> [frame -> {name: [x, y, depth]}]).
static func socket(u: Unit, name: String) -> Vector2:
	if u == null:
		return Vector2.ZERO
	if _sockets == null:
		_sockets = {}
		var path := "res://characters/%s/fx/sockets.json" % CHAR
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				_sockets = parsed
	var lift := Vector2(0, -_lift(u))
	var spr: AnimatedSprite2D = u.sprite
	if spr != null and not (_sockets as Dictionary).is_empty():
		var anim := str(spr.animation)
		var clip := anim.get_slice("/", 0).get_slice(":", 0)
		var row := anim.get_slice("/", 1) if anim.contains("/") else "0"
		var by_clip = _sockets.get(clip)
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(str(CLIP_ALIAS.get(clip, "")))
		if not (by_clip is Dictionary) and clip.contains("#"):
			by_clip = _sockets.get(clip.get_slice("#", 0) + str(int(clip.get_slice("#", 1)) + 1))
		if not (by_clip is Dictionary):
			by_clip = _sockets.get(clip.get_slice("@", 0).get_slice("#", 0), _sockets.get("idle"))
		if by_clip is Dictionary and by_clip.has(row):
			var frames = by_clip[row]
			if frames is Array and frames.size() > 0:
				var fr = frames[clampi(spr.frame, 0, frames.size() - 1)]
				if fr is Dictionary and fr.get(name) is Array:
					var xy: Array = fr[name]
					return feet(u) + Vector2(float(xy[0]), float(xy[1])) * absf(spr.scale.y) + lift
	var tab: Dictionary = FALLBACK.get(str(u.anim_set), FALLBACK[""])
	var v: Vector2 = tab.get(name, FALLBACK[""].get(name, Vector2(0, -60)))
	var sx := 1.0 if cos(u.face_angle) >= 0.0 else -1.0
	return feet(u) + Vector2(v.x * sx, v.y) * float(u.stats.get("size", 1.0)) + lift


## World point of a socket (his own) or the chest of any other unit.
static func at(u: Unit, name: String) -> Vector2:
	if u == null:
		return Vector2.ZERO
	if str(u.char_id) == CHAR:
		return u.global_position + socket(u, name)
	return hitpos(u)


static func hitpos(t: Unit) -> Vector2:
	if t.sprite == null:
		return t.global_position - Vector2(0, _lift(t))
	if t.sprite_info != null and t.has_method("bar_top"):
		var fy := float(t.sprite_info.offset.y) * float(t.stats.get("size", 1.0))
		var ty: float = t.bar_top() + 12.0
		return t.global_position + Vector2(0, lerpf(fy, ty, 0.55) - _lift(t))
	return t.global_position + Vector2(0, -minf(t.radius * 0.9 + 20.0, 80.0) - _lift(t))


## Just above a unit's health bar (where marks float).
static func overhead(t: Unit) -> Vector2:
	if t.has_method("bar_top"):
		return t.global_position + Vector2(0, t.bar_top() - 16.0 - _lift(t))
	return t.global_position + Vector2(0, -t.radius - 60.0 - _lift(t))


# ============================================================ shape helpers ===

## The telescoping staff (basic attack): dark plum rod with gold collars, nested segments thinning out.
static func rod(n: CanvasItem, a: Vector2, b: Vector2) -> void:
	var L := a.distance_to(b)
	if L < 4.0:
		return
	var d := (b - a) / L
	var ink := Color(0.12, 0.05, 0.10)
	var segs := 3
	for i in segs:
		var f0 := float(i) / segs
		var f1 := float(i + 1) / segs
		var w := 5.0 - i * 1.2
		n.draw_line(a + d * L * f0, a + d * L * f1, ink, w + 2.4)
		n.draw_line(a + d * L * f0, a + d * L * f1, Color(0.45, 0.18, 0.32), w)
		n.draw_line(a + d * L * f0 + d.orthogonal() * (w * 0.25), a + d * L * f1 + d.orthogonal() * (w * 0.25),
			Color(0.75, 0.40, 0.58), 1.2)
		n.draw_circle(a + d * L * f0, w * 0.5 + 1.6, GOLD)


static func capsule(n: CanvasItem, a: Vector2, b: Vector2, r: float, c: Color) -> void:
	n.draw_line(a, b, c, r * 2.0)
	n.draw_circle(a, r, c)
	n.draw_circle(b, r, c)


## The pointing-emoji hand (G 2026-12-18: every hand looks like 👆 👉 👇), finger along +x, drawn at `pos`, rotated
## `ang`, `s` = scale (1 = ~44 px long). `fold` 0..1 curls the index finger in (a fist); `open` 0..1 spreads all
## fingers into an open palm (✋, the E shove). Emoji yellow with an amber shade, a short wrist, a nail on the index.
static func glove(n: CanvasItem, pos: Vector2, ang: float, s: float, a: float = 1.0, fold: float = 0.0,
		open: float = 0.0) -> void:
	var flip := -1.0 if cos(ang) < 0.0 else 1.0
	n.draw_set_transform(pos, ang, Vector2(s, s * flip))
	var ink := Color(HAND_INK, a)
	var w := Color(HAND, a)
	var sh := Color(HAND_SH, a)
	var fl := lerpf(21.0, 6.0, fold)
	var o := 1.7
	# outline pass
	capsule(n, Vector2(-19, 0), Vector2(-12, 0), 6.5 + o, ink)
	n.draw_circle(Vector2(-3, 1), 12.0 + o, ink)
	capsule(n, Vector2(2, -6), Vector2(fl, -6 - open * 4.0), 4.4 + o, ink)
	for i in 3:
		var fy := -1.0 + i * 5.0
		capsule(n, Vector2(2, fy), Vector2(lerpf(7.0, 17.0, open), fy + open * (i + 1) * 3.0), 3.4 + o, ink)
	capsule(n, Vector2(-5, -10), Vector2(3, -14 - open * 3.0), 3.7 + o, ink)
	# fill: wrist, palm (shaded underside), curled fingers, index, thumb
	capsule(n, Vector2(-19, 0), Vector2(-12, 0), 6.5, w)
	n.draw_circle(Vector2(-3, 1), 12.0, w)
	n.draw_circle(Vector2(-4, 6), 8.0, sh)
	n.draw_circle(Vector2(-3, -1), 8.5, w)
	for i in 3:
		var fy := -1.0 + i * 5.0
		capsule(n, Vector2(2, fy), Vector2(lerpf(7.0, 17.0, open), fy + open * (i + 1) * 3.0), 3.4, w if i < 2 else sh)
		if open < 0.5:
			n.draw_line(Vector2(3, fy + 2.6), Vector2(7, fy + 2.6), Color(HAND_INK, a * 0.45), 1.0)
	capsule(n, Vector2(2, -6), Vector2(fl, -6 - open * 4.0), 4.4, w)
	capsule(n, Vector2(-5, -10), Vector2(3, -14 - open * 3.0), 3.7, w)
	# the index fingernail (emoji detail) and a small highlight
	if fold < 0.5:
		var tip := Vector2(fl, -6 - open * 4.0)
		n.draw_circle(tip + Vector2(-2.2, -1.2), 2.4, Color(HAND_NAIL, a))
	n.draw_circle(Vector2(-6, -5), 3.0, Color(1, 1, 1, a * 0.35))
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A fingerprint whorl (the passive mark): concentric broken arcs.
static func whorl(n: CanvasItem, c: Vector2, r: float, col: Color, spin: float) -> void:
	for i in 4:
		var rr := r * (0.28 + i * 0.24)
		var a0 := spin * (1.0 if i % 2 == 0 else -0.7) + i * 1.3
		n.draw_arc(c, rr, a0, a0 + TAU * 0.78, 18, col, maxf(1.4, r * 0.11), true)


static func ground_ring(n: CanvasItem, c: Vector2, r: float, col: Color, width: float, segs: int = 48) -> void:
	var pts := PackedVector2Array()
	for i in segs + 1:
		var a := TAU * i / segs
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * SQ))
	n.draw_polyline(pts, col, width, true)


static func ground_disc(n: CanvasItem, c: Vector2, r: float, col: Color, segs: int = 40) -> void:
	var pts := PackedVector2Array()
	for i in segs:
		var a := TAU * i / segs
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * SQ))
	n.draw_colored_polygon(pts, col)


static func glow(n: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	n.draw_texture_rect(glow_tex(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


static func pop_text(n: CanvasItem, c: Vector2, text: String, size: int, a: float, tilt: float) -> void:
	var font := ThemeDB.fallback_font
	n.draw_set_transform(c, tilt, Vector2.ONE)
	var wv := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(-wv * 0.5, size * 0.35)
	n.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color(INK, a))
	n.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 0.93, 0.97, a))
	n.draw_string(font, p + Vector2(0, -1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(PINK, a * 0.45))
	n.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ======================================================== Q projectile look ===

## "pm_hand": the Q hand flies finger-first with a wobble; the lit pass adds a pink comet tail and glow.
static func draw_hand_projectile(p: Node2D, n: Node2D, lit: bool) -> void:
	var dir: Vector2 = p.get("dir") if p.get("dir") is Vector2 else Vector2.RIGHT
	var ang := dir.angle()
	var t := Time.get_ticks_msec() * 0.001
	var lift := Vector2(0, -24)   # G: the hand must point exactly along its path (no wobble, close to the line)
	if lit:
		for i in 8:
			var k := float(i) / 8.0
			glow(n, lift - dir * (10.0 + i * 13.0), 30.0 * (1.0 - k * 0.7), Color(PINK, 0.42 * (1.0 - k)))
		glow(n, lift + dir * 16.0, 22.0, Color(CORE, 0.6))
		# speed lines
		var nrm := dir.orthogonal()
		for j in 3:
			var o := nrm * (j - 1) * 11.0
			n.draw_line(lift - dir * 26.0 + o, lift - dir * (58.0 + j * 9.0) + o, Color(CORE, 0.5), 2.0)
	else:
		ground_disc(n, Vector2(0, 4), 16.0, Color(0, 0, 0, 0.22), 16)
		glove(n, lift, ang, 1.25)


# ==================================================================== layer ===

class PCanvas extends Node2D:
	var lay
	var which := 0

	func _draw() -> void:
		if is_instance_valid(lay):
			lay.draw_on(self, which)


class PLayer extends Node2D:
	var world: World
	var ground: PCanvas
	var body: PCanvas
	var lit: PCanvas
	var t := 0.0
	var parts: Array = []     # {p, v, g, life, t, s, c, w (0 ground, 1 body, 2 lit), kind}
	var fx: Array = []        # timed shapes {k, t0, dur, ...}
	var marks := {}           # unit id -> {t0, d, src}
	var ws: Array = []        # W giant hands {p, r, taps, t0}
	var beams := {}           # caster id -> {u, t0, off, hit, end, vic, rc}
	var pushes: Array = []    # {u, from, to, t0, d}
	var mages := {}           # Poke-Mage unit ids seen (finger-tip glow)
	var _scan := 0.0

	func _ready() -> void:
		z_index = 2
		ground = PCanvas.new()
		ground.lay = self
		ground.which = 0
		ground.z_index = -1
		(world.under_layer if world.under_layer != null else world.fx_layer).add_child(ground)
		body = PCanvas.new()
		body.lay = self
		body.which = 1
		body.z_index = 3
		add_child(body)
		lit = PCanvas.new()
		lit.lay = self
		lit.which = 2
		lit.z_index = 4
		lit.material = Vfx.add_material()
		add_child(lit)

	func _exit_tree() -> void:
		if is_instance_valid(ground):
			ground.queue_free()

	# --------------------------------------------------------- particles --
	func spawn(d: Dictionary) -> void:
		if parts.size() >= MAX_PARTS:
			parts.pop_front()
		d["t"] = 0.0
		parts.append(d)

	func sparks(p: Vector2, n: int, speed: float, col: Color, size: float = 3.0, life: float = 0.35) -> void:
		for i in n:
			var a := randf() * TAU
			var v := Vector2(cos(a), sin(a) * SQ) * speed * randf_range(0.45, 1.0)
			spawn({"p": p, "v": v + Vector2(0, -speed * 0.25), "g": speed * 0.9, "life": life * randf_range(0.7, 1.2),
				"s": size * randf_range(0.7, 1.3), "c": col, "w": 2, "kind": "spark"})

	func add(d: Dictionary) -> void:
		d["t0"] = t
		fx.append(d)

	# ------------------------------------------------------------ events --
	func event(d: Dictionary) -> void:
		var k := str(d.get("k", ""))
		var c := PokeMageFx.unit(d.get("c"))
		if c != null:
			mages[c.net_id] = true
		match k:
			"mark":
				marks[int(d.get("u", 0))] = {"t0": t, "d": float(d.get("d", 4.0)), "src": str(d.get("src", ""))}
				var u := PokeMageFx.unit(d.get("u"))
				if u != null:
					sparks(PokeMageFx.overhead(u), 6, 90.0, PINK, 2.5, 0.3)
			"unmark":
				marks.erase(int(d.get("u", 0)))
			"boom":
				marks.erase(int(d.get("u", 0)))
				var u := PokeMageFx.unit(d.get("u"))
				var p: Vector2 = d.get("p", Vector2.ZERO)
				var hp := PokeMageFx.hitpos(u) if u != null else p + Vector2(0, -50)
				add({"k": "boom", "p": p, "hp": hp, "dur": 0.9})
				sparks(hp, 34, 420.0, PINK, 4.5, 0.6)
				sparks(hp, 10, 220.0, CORE, 3.0, 0.4)
				Vfx.play(lit, "star", hp, 0.0, 2.2, PINK, true)
			"hit":
				_hit(d, c)
			"q_cast":
				if c != null:
					var tip := PokeMageFx.at(c, "staff_tip")
					add({"k": "puff", "p": tip, "dur": 0.35, "r": 26.0})
					sparks(tip, 10, 200.0, PINK, 3.0, 0.3)
			"q_end":
				var p: Vector2 = d.get("p", Vector2.ZERO)
				add({"k": "poof", "p": p + Vector2(0, -38), "dur": 0.45})
			"w_cast":
				ws.append({"p": d.get("p", Vector2.ZERO), "r": float(d.get("r", 225.0)), "taps": int(d.get("taps", 2)),
					"t0": t, "c": int(d.get("c", 0))})
				if c != null:
					var tip := PokeMageFx.at(c, "staff_tip")
					add({"k": "puff", "p": tip, "dur": 0.4, "r": 34.0})
			"w_tap":
				var p: Vector2 = d.get("p", Vector2.ZERO)
				var r := float(d.get("r", 225.0))
				add({"k": "shock", "p": p, "r": r, "dur": 0.5})
				for i in 14:
					var a := randf() * TAU
					var q := p + Vector2(cos(a), sin(a) * SQ) * r * randf_range(0.5, 1.0)
					spawn({"p": q, "v": Vector2(cos(a), sin(a) * SQ) * 60.0 + Vector2(0, -40), "g": 0.0, "life": 0.6,
						"s": randf_range(14.0, 24.0), "c": Color(0.86, 0.8, 0.86, 0.5), "w": 1, "kind": "dust"})
				sparks(p + Vector2(0, -10), 16, 380.0, PINK, 4.0, 0.45)
				if world.local_champion != null and world.local_champion.global_position.distance_to(p) < 900.0:
					world.punch(Vector2.DOWN, 3.0)
			"e_cast":
				var u := PokeMageFx.unit(d.get("t"))
				if c != null and u != null:
					add({"k": "shove", "c": c.net_id, "u": u.net_id, "dur": 0.42,
						"from": PokeMageFx.at(c, "staff_tip"), "to": PokeMageFx.hitpos(u)})
					add({"k": "word", "p": PokeMageFx.at(c, "head") + Vector2(0, -34), "text": "YOU!", "dur": 0.8,
						"size": 30, "tilt": -0.12})
			"push":
				pushes.append({"u": int(d.get("u", 0)), "from": d.get("from", Vector2.ZERO), "to": d.get("to", Vector2.ZERO),
					"t0": t, "d": float(d.get("d", 0.4))})
			"beam_on":
				beams[int(d.get("c", 0))] = {"u": int(d.get("t", 0)), "t0": t, "off": -1.0, "hit": -9.0,
					"end": Vector2.ZERO, "rc": -1.0}
			"beam_off":
				var b = beams.get(int(d.get("c", 0)))
				if b is Dictionary and float(b.off) < 0.0:
					b.off = t
			"beam_hit":
				var b = beams.get(int(d.get("c", 0)))
				if b is Dictionary:
					b.hit = t
				var p: Vector2 = d.get("p", Vector2.ZERO)
				var u := PokeMageFx.unit(d.get("u"))
				var hp := PokeMageFx.hitpos(u) if u != null else p + Vector2(0, -40)
				sparks(hp, 12, 260.0, PINK, 3.5, 0.35)
				add({"k": "ring_up", "p": hp, "dur": 0.3, "r": 40.0})

	func _hit(d: Dictionary, c: Unit) -> void:
		var s := str(d.get("s", ""))
		var u := PokeMageFx.unit(d.get("u"))
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var hp := PokeMageFx.hitpos(u) if u != null else p + Vector2(0, -40)
		match s:
			"aa":
				if c != null:
					# G: he taps the target with the stick: a telescoping rod shoots out of the staff tip and the hand taps
					add({"k": "rod", "c": c.net_id, "u": int(d.get("u", 0)), "from": PokeMageFx.at(c, "staff_tip"), "to": hp,
						"dur": 0.26})
				add({"k": "tap", "p": hp, "dur": 0.25, "big": bool(d.get("big", false))})
				sparks(hp, 7, 200.0, PINK, 3.0, 0.25)
			"q":
				add({"k": "tap", "p": hp, "dur": 0.32, "big": true})
				sparks(hp, 12, 280.0, PINK, 3.5, 0.35)
				sparks(hp, 5, 160.0, CORE, 2.5, 0.3)
			"e":
				add({"k": "tap", "p": hp, "dur": 0.4, "big": true})
				Vfx.play(lit, "star", hp, 0.0, 1.8, PINK, true)
			"w":
				sparks(hp, 6, 160.0, CORE, 3.0, 0.3)

	# ------------------------------------------------------------ update --
	func _process(dt: float) -> void:
		t += dt
		var keep: Array = []
		for q in parts:
			q.t += dt
			if q.t < q.life:
				q.v = Vector2(q.v) + Vector2(0, float(q.g)) * dt
				q.v = Vector2(q.v) * (1.0 - minf(dt * 2.5, 0.5))
				q.p = Vector2(q.p) + Vector2(q.v) * dt
				keep.append(q)
		parts = keep
		fx = fx.filter(func(e): return t - float(e.t0) < float(e.dur))
		ws = ws.filter(func(e): return t - float(e.t0) < float(W_TAPS[mini(int(e.taps), 3) - 1]) + 0.5)
		pushes = pushes.filter(func(e): return t - float(e.t0) < float(e.d) + 0.25)
		for id in marks.keys():
			var m: Dictionary = marks[id]
			if t - float(m.t0) > float(m.d) or PokeMageFx.unit(id) == null:
				marks.erase(id)
		for id in beams.keys():
			var b: Dictionary = beams[id]
			if float(b.off) >= 0.0 and t - float(b.off) > 0.2:
				beams.erase(id)
			elif t - float(b.t0) > 30.0:
				beams.erase(id)
		# push streaks: speed lines behind the flying unit
		for e in pushes:
			var u := PokeMageFx.unit(e.u)
			if u != null and t - float(e.t0) < float(e.d) and randf() < 0.8:
				var back: Vector2 = (Vector2(e.from) - Vector2(e.to)).normalized()
				spawn({"p": PokeMageFx.hitpos(u) + back * 20.0 + Vector2(randf_range(-14, 14), randf_range(-24, 24)),
					"v": back * 260.0, "g": 0.0, "life": 0.22, "s": 18.0, "c": CORE, "w": 2, "kind": "streak", "dir": back})
		_scan -= dt
		if _scan <= 0.0:
			_scan = 1.0
			for ch in world.champions.values():
				if is_instance_valid(ch) and str(ch.char_id) == CHAR:
					mages[ch.net_id] = true
		ground.queue_redraw()
		body.queue_redraw()
		lit.queue_redraw()

	# -------------------------------------------------------------- draw --
	func draw_on(n: CanvasItem, which: int) -> void:
		match which:
			0: _draw_ground(n)
			1: _draw_body(n)
			2: _draw_lit(n)
		for q in parts:
			if int(q.w) != which:
				continue
			var k: float = float(q.t) / float(q.life)
			var col: Color = q.c
			match str(q.kind):
				"spark":
					n.draw_circle(q.p, float(q.s) * (1.0 - k * 0.6), Color(col, col.a * (1.0 - k)))
				"dust":
					n.draw_circle(q.p, float(q.s) * (0.6 + k * 0.8), Color(col, col.a * (1.0 - k)))
				"streak":
					var dv: Vector2 = q.dir
					n.draw_line(q.p, Vector2(q.p) + dv * float(q.s) * 2.0, Color(col, 0.7 * (1.0 - k)), 2.0)

	func _draw_ground(n: CanvasItem) -> void:
		for e in ws:
			var age := t - float(e.t0)
			var p: Vector2 = e.p
			var r := float(e.r)
			var last := float(W_TAPS[mini(int(e.taps), 3) - 1])
			var a := clampf(age / 0.2, 0.0, 1.0) * clampf((last + 0.5 - age) / 0.3, 0.0, 1.0)
			PokeMageFx.ground_disc(n, p, r, Color(EDGE, 0.10 * a))
			PokeMageFx.ground_ring(n, p, r, Color(PINK, 0.75 * a), 3.0, 64)
			# fill sweep until the next tap
			var nxt := _next_tap(age, int(e.taps))
			if nxt > 0.0:
				var prev := 0.0 if nxt == W_TAPS[0] else nxt - 0.4
				var f := clampf((age - prev) / (nxt - prev), 0.0, 1.0)
				PokeMageFx.ground_ring(n, p, r * f, Color(CORE, 0.45 * a), 2.0, 48)
			# the giant hand's shadow
			var h := _hand_h(age, int(e.taps))
			var sh := clampf(1.0 - h / 300.0, 0.15, 1.0)
			PokeMageFx.ground_disc(n, p, r * 0.55 * sh, Color(0, 0, 0, 0.25 * a * sh))
		for e in fx:
			var k := (t - float(e.t0)) / float(e.dur)
			match str(e.k):
				"shock":
					var p: Vector2 = e.p
					PokeMageFx.ground_ring(n, p, float(e.r) * (0.3 + k * 0.9), Color(PINK, 0.9 * (1.0 - k)), 6.0 * (1.0 - k) + 1.0)
					PokeMageFx.ground_ring(n, p, float(e.r) * (0.15 + k * 0.6), Color(CORE, 0.6 * (1.0 - k)), 3.0)
				"boom":
					PokeMageFx.ground_ring(n, e.p, 30.0 + k * 200.0, Color(PINK, 0.85 * (1.0 - k)), 6.0)
					PokeMageFx.ground_ring(n, e.p, 20.0 + k * 120.0, Color(CORE, 0.7 * (1.0 - k)), 3.0)
					PokeMageFx.ground_disc(n, e.p, 40.0 + k * 90.0, Color(PINK, 0.25 * (1.0 - k)))
		for id in marks:
			var u := PokeMageFx.unit(id)
			if u != null:
				var age := t - float(marks[id].t0)
				PokeMageFx.ground_ring(n, u.global_position, u.radius + 14.0, Color(PINK, 0.35 + 0.15 * sin(age * 8.0)), 2.0, 32)

	func _draw_body(n: CanvasItem) -> void:
		for id in marks:
			var u := PokeMageFx.unit(id)
			if u == null:
				continue
			var m: Dictionary = marks[id]
			var age := t - float(m.t0)
			var c := PokeMageFx.overhead(u)
			var pop := minf(1.0, age / 0.12)
			var s := (0.6 + 0.5 * pop) * (1.0 + 0.06 * sin(age * 9.0))
			var left := float(m.d) - age
			var a := 1.0 if left > 1.0 or fmod(age * 6.0, 1.0) < 0.6 else 0.35
			n.draw_circle(c, 15.0 * s, Color(INK, 0.75 * a))
			n.draw_circle(c, 13.0 * s, Color(CORE, 0.95 * a))
			PokeMageFx.whorl(n, c, 11.0 * s, Color(PINK, a), age * 2.0)
			# a tiny pointing glove jabbing at the whorl
			var bob := 3.0 * sin(age * 10.0)
			PokeMageFx.glove(n, c + Vector2(-24 - bob, -12) * s, 0.45, 0.42 * s, a)
		for e in ws:
			var age := t - float(e.t0)
			var last := float(W_TAPS[mini(int(e.taps), 3) - 1])
			var a := clampf((age - 0.15) / 0.2, 0.0, 1.0) * clampf((last + 0.5 - age) / 0.3, 0.0, 1.0)
			if a <= 0.0:
				continue
			var h := _hand_h(age, int(e.taps))
			var p: Vector2 = e.p
			var s := float(e.r) / 225.0 * 3.2
			# finger points straight down onto the spot; the hand hangs above it
			var tip := p + Vector2(0, -h - 6.0)
			# review R1: a little see-through near the ground so the target's health bar stays readable
			PokeMageFx.glove(n, tip + Vector2(0, -20.0 * s), PI * 0.5, s, a * lerpf(0.7, 1.0, clampf(h / 120.0, 0.0, 1.0)))
		for e in fx:
			var k := (t - float(e.t0)) / float(e.dur)
			match str(e.k):
				"rod":
					# out in the first 25 %, tap held, back by the end; follows caster and target while it lasts
					var rcu := PokeMageFx.unit(e.c)
					var rfr: Vector2 = PokeMageFx.at(rcu, "staff_tip") if rcu != null else Vector2(e.from)
					var rtu := PokeMageFx.unit(e.u)
					var rto: Vector2 = PokeMageFx.hitpos(rtu) if rtu != null else Vector2(e.to)
					var rext := minf(1.0, k / 0.12) if k < 0.6 else 1.0 - clampf((k - 0.6) / 0.4, 0.0, 1.0)
					var rdir := (rto - rfr).normalized()
					var rtip := rfr.lerp(rto - rdir * 14.0, rext)
					var rdip := sin(clampf((k - 0.08) / 0.3, 0.0, 1.0) * PI) * 6.0
					PokeMageFx.rod(n, rfr, rtip + rdir * rdip)
					PokeMageFx.glove(n, rtip + rdir * rdip, (rto - rfr).angle(), 1.35)
				"shove":
					var u := PokeMageFx.unit(e.u)
					var to: Vector2 = PokeMageFx.hitpos(u) if u != null else Vector2(e.to)
					var fr: Vector2 = e.from
					var ang := (to - fr).angle()
					var go := minf(1.0, k / 0.35)
					var p := fr.lerp(to - (to - fr).normalized() * 18.0, go * go)
					var a := 1.0 - clampf((k - 0.7) / 0.3, 0.0, 1.0)
					PokeMageFx.glove(n, p, ang, 2.6 + 0.6 * (1.0 - go), a, 0.0, clampf(go * 1.4 - 0.4, 0.0, 1.0))
				"word":
					var a := 1.0 - clampf((k - 0.65) / 0.35, 0.0, 1.0)
					var sc := 0.6 + 0.6 * minf(1.0, k / 0.12) - 0.1 * clampf((k - 0.12) / 0.2, 0.0, 1.0)
					PokeMageFx.pop_text(n, Vector2(e.p) + Vector2(0, -22.0 * k), str(e.text), int(float(e.size) * sc), a, float(e.tilt))
				"boom":
					# G: the passive pop must be obvious: ba big fingerprint bursts, ba bhand jabs in, big POKE!
					var ba := 1.0 - clampf((k - 0.6) / 0.4, 0.0, 1.0)
					var bhp: Vector2 = e.hp
					PokeMageFx.whorl(n, bhp, 26.0 + 120.0 * sqrt(k), Color(PINK, 0.95 * (1.0 - k)), k * 5.0)
					PokeMageFx.whorl(n, bhp, 18.0 + 70.0 * sqrt(k), Color(CORE, 0.9 * (1.0 - k)), -k * 4.0)
					var bjab := minf(1.0, k / 0.12)
					var bback := clampf((k - 0.35) / 0.3, 0.0, 1.0)
					var bfrom := bhp + Vector2(-150.0, -60.0)
					var bhand := bfrom.lerp(bhp + Vector2(-26.0, -8.0), bjab).lerp(bfrom, bback * bback)
					PokeMageFx.glove(n, bhand, (bhp - bfrom).angle(), 2.2, 1.0 - bback)
					var bsc := 0.5 + 0.9 * minf(1.0, k / 0.1)
					PokeMageFx.pop_text(n, bhp + Vector2(0, -60.0 - 30.0 * k), "POKE!", int(40.0 * bsc), ba, -0.15)
				"poof":
					for i in 5:
						var aa := i * TAU / 5.0 + 0.4
						var q := Vector2(e.p) + Vector2(cos(aa), sin(aa) * 0.8) * (8.0 + 26.0 * k)
						n.draw_circle(q, (12.0 - 4.0 * k) * (1.0 - k * 0.5), Color(1, 1, 1, 0.85 * (1.0 - k)))

	func _draw_lit(n: CanvasItem) -> void:
		# finger-tip glow on every Poke-Mage (identity; brighter while beaming)
		for id in mages.keys():
			var c := PokeMageFx.unit(id)
			if c == null:
				continue
			var tip := PokeMageFx.at(c, "staff_tip")
			var pul := 0.5 + 0.5 * sin(t * 4.0 + id)
			PokeMageFx.glow(n, tip, 16.0 + 4.0 * pul, Color(PINK, 0.35 + 0.15 * pul))
		for id in beams:
			_draw_beam(n, int(id), beams[id])
		for e in fx:
			var k := (t - float(e.t0)) / float(e.dur)
			match str(e.k):
				"jab":
					var fr: Vector2 = e.from
					var to: Vector2 = e.to
					var p := fr.lerp(to, minf(1.0, k * 2.2))
					n.draw_line(fr.lerp(to, maxf(0.0, k * 2.2 - 0.5)), p, Color(PINK, 0.9 * (1.0 - k)), 6.0 * (1.0 - k) + 2.0)
					n.draw_line(fr.lerp(to, maxf(0.0, k * 2.2 - 0.3)), p, Color(CORE, 0.9 * (1.0 - k)), 2.0)
				"tap":
					var p: Vector2 = e.p
					var r := (22.0 if bool(e.big) else 15.0) * (0.6 + k * 1.2)
					PokeMageFx.glow(n, p, r * 2.0, Color(PINK, 0.6 * (1.0 - k)))
					for i in 6:
						var a := i * TAU / 6.0 + 0.3
						n.draw_line(p + Vector2.from_angle(a) * r * 0.5, p + Vector2.from_angle(a) * r * 1.3,
							Color(CORE, 0.9 * (1.0 - k)), 2.5)
				"puff":
					var p: Vector2 = e.p
					PokeMageFx.glow(n, p, float(e.r) * (1.0 + k), Color(PINK, 0.8 * (1.0 - k)))
					n.draw_arc(p, float(e.r) * (0.4 + k), 0.0, TAU, 24, Color(CORE, 0.8 * (1.0 - k)), 2.0, true)
				"ring_up":
					var p: Vector2 = e.p
					n.draw_arc(p, float(e.r) * (0.3 + k), 0.0, TAU, 20, Color(PINK, 0.9 * (1.0 - k)), 3.0, true)
				"boom":
					var hp: Vector2 = e.hp
					PokeMageFx.glow(n, hp, 50.0 + 70.0 * k, Color(PINK, 0.9 * (1.0 - k)))
					PokeMageFx.glow(n, hp, 30.0 * (1.0 - k) + 6.0, Color(CORE, 1.0 - k))
				"shock":
					PokeMageFx.glow(n, Vector2(e.p) + Vector2(0, -12), float(e.r) * 0.7, Color(PINK, 0.5 * (1.0 - k)))
		# W: glow at the giant fingertip right before and at each tap
		for e in ws:
			var age := t - float(e.t0)
			var h := _hand_h(age, int(e.taps))
			var hot := clampf(1.0 - h / 90.0, 0.0, 1.0)
			if hot > 0.0:
				PokeMageFx.glow(n, Vector2(e.p) + Vector2(0, -h - 6.0), 40.0 + 40.0 * hot, Color(PINK, 0.6 * hot))

	func _draw_beam(n: CanvasItem, cid: int, b: Dictionary) -> void:
		var c := PokeMageFx.unit(cid)
		var u := PokeMageFx.unit(b.u)
		if c == null or u == null:
			return
		var a := clampf((t - float(b.t0)) / 0.12, 0.0, 1.0)
		if float(b.off) >= 0.0:
			a *= 1.0 - clampf((t - float(b.off)) / 0.18, 0.0, 1.0)
		if a <= 0.0:
			return
		# recompute where the beam is cut (terrain / fallen bases / the first enemy on the line) at ~20 Hz
		if t - float(b.rc) > 0.05:
			b.rc = t
			var endg := PokeMageKit.beam_end(c.global_position, u.global_position)
			var v := PokeMageKit.beam_victim(c, endg, 15.0)
			b.end = PokeMageFx.hitpos(v) if v != null else endg + Vector2(0, -40)
		var fr := PokeMageFx.at(c, "staff_tip")
		var to: Vector2 = b.end
		var L := fr.distance_to(to)
		if L < 2.0:
			return
		var dir := (to - fr) / L
		var nrm := dir.orthogonal()
		var flash := clampf(1.0 - (t - float(b.hit)) / 0.25, 0.0, 1.0)
		var wid := (14.0 + 8.0 * flash + 2.0 * sin(t * 30.0)) * a
		# body: a wobbling ribbon
		var pts := PackedVector2Array()
		var segs := clampi(int(L / 24.0), 4, 80)
		for i in segs + 1:
			var f := float(i) / segs
			var wob := sin(f * 18.0 - t * 26.0) * 4.0 * sin(PI * f)
			pts.append(fr + dir * L * f + nrm * wob)
		n.draw_polyline(pts, Color(EDGE, 0.55 * a), wid * 1.6, true)
		n.draw_polyline(pts, Color(PINK, 0.85 * a), wid, true)
		n.draw_polyline(pts, Color(CORE, a), maxf(2.0, wid * 0.32), true)
		# filaments
		for j in 2:
			var fp := PackedVector2Array()
			for i in segs + 1:
				var f := float(i) / segs
				var o := sin(f * 31.0 + t * (21.0 + j * 7.0) + j * 2.0) * wid * 0.8 * sin(PI * f)
				fp.append(fr + dir * L * f + nrm * o)
			n.draw_polyline(fp, Color(CORE, 0.45 * a), 1.5, true)
		# pulses running to the target, a big one on each damage tick
		for i in 3:
			var f := fmod(t * 2.2 + i / 3.0, 1.0)
			PokeMageFx.glow(n, fr + dir * L * f, 12.0, Color(CORE, 0.6 * a))
		if flash > 0.0:
			var f := clampf((t - float(b.hit)) / 0.12, 0.0, 1.0)
			PokeMageFx.glow(n, fr.lerp(to, f), 30.0, Color(CORE, flash * a))
		PokeMageFx.glow(n, fr, 26.0 + 8.0 * flash, Color(PINK, a))
		PokeMageFx.glow(n, to, 34.0 + 30.0 * flash, Color(PINK, 0.9 * a))
		PokeMageFx.glow(n, to, 14.0 + 8.0 * flash, Color(CORE, a))
		if randf() < 0.5:
			spawn({"p": to, "v": Vector2.from_angle(randf() * TAU) * 140.0, "g": 0.0, "life": 0.25, "s": 2.5,
				"c": PINK, "w": 2, "kind": "spark"})

	# W giant hand height above its spot (px) at `age` seconds after the cast: hovers in, slams at each tap.
	func _hand_h(age: float, taps: int) -> float:
		var n := mini(taps, 3)
		if age < W_TAPS[0]:
			var f := clampf((age - 0.1) / (W_TAPS[0] - 0.1), 0.0, 1.0)
			if f < 0.7:
				return lerpf(300.0, 140.0, f / 0.7)
			return 140.0 * (1.0 - pow((f - 0.7) / 0.3, 2.0))
		for i in range(1, n):
			var a: float = W_TAPS[i - 1]
			var b: float = W_TAPS[i]
			if age < b:
				var f := (age - a) / (b - a)
				if f < 0.5:
					return 120.0 * sin(f * PI)
				return 120.0 * (1.0 - pow((f - 0.5) / 0.5, 2.0))
		var last: float = W_TAPS[n - 1]
		return minf(300.0, (age - last) * 700.0)

	func _next_tap(age: float, taps: int) -> float:
		for i in mini(taps, 3):
			if age < W_TAPS[i]:
				return W_TAPS[i]
		return -1.0
