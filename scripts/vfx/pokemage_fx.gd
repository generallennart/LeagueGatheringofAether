class_name PokeMageFx
extends RefCounted
## Stub, replaced by the full VFX layer.

static func play(_w: World, _d: Dictionary) -> void:
	pass


static func draw_hand_projectile(_p: Node2D, n: Node2D, lit: bool) -> void:
	if not lit:
		n.draw_circle(Vector2.ZERO, 20.0, Color("#f4efe6"))
