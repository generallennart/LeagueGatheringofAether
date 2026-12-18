class_name RiotFx
extends RefCounted
## The Riot Warrior's drawn effects (stub; the full particle layer replaces it).

static var states: Dictionary = {}


static func play(_w: World, _d: Dictionary) -> void:
	pass


static func state(_w: World, d: Dictionary) -> void:
	states[int(d.get("c", 0))] = d
