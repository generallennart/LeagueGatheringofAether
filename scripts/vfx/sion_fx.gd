class_name SionFx
extends RefCounted
## Visuals for Sion (characters/sion). PLACEHOLDER (lead, sion-polish): stock shapes only, so the branch plays while
## the VFX worker builds the real layer. Keep the two entry points; events: characters/sion/FX_EVENTS.md.
##
##   SionFx.play(w, d)          one World.fx("sfx", d) event
##   SionFx.register_looks()    projectile looks "sion_roar" (E shockwave) and "sion_hurl" (E-launched unit trail)

const EMBER := Color("#eb7653")


static func register_looks() -> void:
	Kits.add_look("sion_roar", func(_p: Node2D) -> void: pass)
	Kits.add_look("sion_hurl", func(_p: Node2D) -> void: pass)


static func play(w: World, d: Dictionary) -> void:
	var p: Vector2 = d.get("p", Vector2.ZERO)
	match str(d.get("k", "")):
		"q_smash":
			var dir: Vector2 = d.get("dir", Vector2.RIGHT)
			w._play_fx("beam", {"from": p, "to": p + dir * float(d.get("range", 750.0)), "width": 350.0, "color": EMBER})
		"w_boom":
			w._play_fx("ring", {"pos": p, "radius": float(d.get("r", 400.0)), "color": EMBER})
		"r_impact":
			w._play_fx("ring", {"pos": p, "radius": float(d.get("r", 500.0)), "color": EMBER})
		"z_rise":
			w._play_fx("spawn", {"p": p, "c": EMBER, "r": 160.0})
		"z_surge":
			w._play_fx("ring", {"pos": p, "radius": 130.0, "color": EMBER})
