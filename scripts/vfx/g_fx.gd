class_name GFx
extends RefCounted
## Visuals for G. (characters/g). PLACEHOLDER by the lead: plain shapes so the kit compiles and every event is
## visible. The VFX thread replaces this file entirely (keep the entry points play() and register_looks()).
## Played on every client; gameplay never reads any of it.
##   GFx.play(w, d)          one-shot events, World.fx("gfx", d); d.k is the event. Payloads:
##                           CHARS/g/work/lead/FX_EVENTS.md
##   GFx.register_looks()    the thrown axe "g_axe" (Kits.add_look)

const RED := Color(0.784, 0.137, 0.118)       # #C8231E signal red
const GOLD := Color(1.0, 0.827, 0.416)        # #FFD36A XP gold
const ROPE := Color(0.788, 0.635, 0.416)      # #C9A26A hemp
const SPARK := Color(1.0, 0.416, 0.165)       # #FF6A2A

static var _axe_tex: Texture2D = null


static func unit(w: World, id) -> Unit:
	var u = w.entities.get(int(id)) if w != null else null
	return u if u is Unit and is_instance_valid(u) else null


static func play(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var p: Vector2 = d.get("p", Vector2.ZERO)
	var emp := bool(d.get("emp", false))
	var col := GOLD if emp else RED
	match str(d.get("k", "")):
		"hit":
			var big := bool(d.get("big", false))
			w.fx("particles", {"pos": p, "radius": 40.0 if big else 24.0, "style": "sparks", "color": SPARK})
		"knockup":
			w.fx("ring", {"pos": p, "radius": 60.0, "color": col})
		"stack":
			var c := unit(w, d.get("c", 0))
			if c != null:
				w.fx("text", {"pos": c.global_position + Vector2(0, -80), "text": "+%d" % int(d.get("n", 1)), "color": GOLD, "size": 14})
		"levelup":
			w.fx("ring", {"pos": p, "radius": 140.0, "color": GOLD})
			w.fx("text", {"pos": p + Vector2(0, -100), "text": "%s learned!" % str(d.get("slot", "")).to_upper(), "color": GOLD, "size": 22})
		"reset":
			w.fx("ring", {"pos": p, "radius": 120.0, "color": GOLD})
		"w_cast":
			w.fx("particles", {"pos": p, "radius": 120.0, "style": "debris", "color": ROPE})
		"e_miss":
			w.fx("particles", {"pos": p, "radius": 50.0, "style": "debris", "color": ROPE})
		"r_channel":
			w.fx("ring", {"pos": p, "radius": 400.0, "color": col})
		"r_pull":
			w.fx("ring", {"pos": p, "radius": 400.0, "color": GOLD})
		"r_tick":
			w.fx("ring", {"pos": p, "radius": 400.0, "color": col})
		_:
			pass


static func register_looks() -> void:
	Kits.add_look("g_axe", func(p: Projectile) -> void: dress_axe(p))


## Placeholder thrown axe: the old axe.png spinning, plus a straight rope back to G.
static func dress_axe(p: Projectile) -> void:
	if _axe_tex == null:
		_axe_tex = Content.char_texture("g", "axe.png")
	p.draw.connect(func() -> void:
		var src := unit(p.world, p.look_state.get("src", 0))
		if src != null:
			var to_src: Vector2 = (src.global_position + Vector2(0, -40)).rotated(0.0) - p.global_position
			p.draw_line(Vector2.ZERO, to_src.rotated(-p.rotation), ROPE, 4.0)
		if _axe_tex != null:
			var a := float(p.look_state.get("a", 0.0))
			p.draw_set_transform(Vector2.ZERO, a, Vector2.ONE)
			p.draw_texture_rect(_axe_tex, Rect2(-75, -75, 150, 150), false)
			p.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	var tw := p.create_tween().set_loops()
	tw.tween_method(func(v: float) -> void:
		p.look_state["a"] = v
		p.queue_redraw(), 0.0, TAU, 0.33)
