class_name IzzPuddle
extends Node2D
## A puddle Izzetine's E leaves (IzzetineKit): colorless (0), red (1) or blue (2). Both teams see it. Any of her Qs
## that touches it makes it pop (IzzetineKit.pop). Blue puddles slow enemies standing in them, red ones burn them.
## Host: lifetime and standing effects. Every peer: drawn by IzzetineFx.draw_puddle.

var world: World
var net_id := 0
var puppet := false
var team := 0
var owner_id := 0
var kind := 0
var radius := 225.0
var duration := 7.0
var life := 0.0
var color := Color.WHITE
var popped := false
var erank := 1
var ctx := {}
var _tick := 0.0
var _fade := -1.0           # every peer: seconds since it popped / expired (draw fades out), -1 while alive


func setup(d: Dictionary) -> void:
	global_position = d.pos
	team = int(d.get("team", 0))
	owner_id = int(d.get("owner", 0))
	kind = int(d.get("kind", 0))
	radius = float(d.get("radius", 225.0))
	duration = float(d.get("duration", 7.0))
	color = d.get("color", color)
	z_index = -1


func _ready() -> void:
	z_as_relative = false
	z_index = -5


## Host: it popped. The entity leaves a moment later (the fade is drawn on every peer by the fx event).
func mark_popped() -> void:
	if popped:
		return
	popped = true
	if world != null:
		world.fx("izz", {"k": "puddle_gone", "id": net_id})
		world.despawn_later(self, 0.05)


func _physics_process(delta: float) -> void:
	life += delta
	queue_redraw()
	if puppet or world == null or world.ended or popped:
		return
	if life >= duration:
		popped = true
		world.fx("izz", {"k": "puddle_gone", "id": net_id, "expired": true})
		world.despawn(self)
		return
	if kind == 0:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var ch = world.entities.get(owner_id)
	if not (ch is Champion) or ctx.is_empty():
		return
	var pc := IzzetineKit.sec(ch, "puddle")
	for u in world.query(global_position, radius, team, "enemies"):
		var c := Effects.sub(ctx, {"target": u, "pos": global_position})
		if kind == IzzetineKit.BLUE:
			Effects.run([{"type": "slow", "id": "izz_pud_slow", "amount": float(pc.get("blue_stand_slow", 0.2)), "duration": 0.6}], c)
		else:
			var dps := Effects.num(pc.get("red_stand_burn"), c, 15.0)
			Effects.run([{"type": "damage", "damage_type": "magic", "amount": dps * 0.5, "dot": true, "vfx": "none"}], c)


func _draw() -> void:
	IzzetineFx.draw_puddle(self)
