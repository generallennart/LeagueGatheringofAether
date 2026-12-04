class_name WynnFx
extends RefCounted
## Wynn the Wise's VFX layer (PLACEHOLDER: plain shapes so the kit runs; the VFX pass replaces this file).
## Entry points (keep them):
##   WynnFx.play(w, d)          one World.fx("wfx", d) event from Wynn's JSON/kit (payloads: work/lead/FX_EVENTS.md)
##   WynnFx.register_looks()    projectile looks "wynn_mote" (basic attack) and "wynn_flow" (Q)


static func register_looks() -> void:
	Kits.add_look("wynn_mote", func(p: Projectile) -> void: _dot(p, Color("#b8f5e0"), 7.0))
	Kits.add_look("wynn_flow", func(p: Projectile) -> void: _dot(p, Color("#8fe3c8"), 80.0))


static func _dot(p: Projectile, col: Color, r: float) -> void:
	var n := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(Vector2.from_angle(TAU * i / 16.0) * r)
	n.polygon = pts
	n.color = Color(col, 0.7)
	p.add_child(n)


static func play(w: World, d: Dictionary) -> void:
	if w == null:
		return
	var k := str(d.get("k", ""))
	var p: Vector2 = d.get("p", Vector2.ZERO)
	match k:
		"w_tick":
			w.fx("ring", {"pos": p, "radius": float(d.get("r", 500.0)), "color": Color("#9fe8c8")})
		"e_out", "e_in":
			w.fx("ring", {"pos": p, "radius": 90.0, "color": Color("#9fe8c8")})
