class_name IzzShot
extends Projectile
## Izzetine's Q missiles (IzzetineKit): Shock (slow, straight, first enemy) and Thought Scour (fast, curved toward a
## point, bursts in a small area). On their way they touch her puddles: a colorless puddle pops and the shot flies
## on, a blue or red puddle stops it and reacts (IzzetineKit.pop). Host-simulated; clients interpolate.

var shot := "shock"
var owner_id := 0
var q := {}
var dest := Vector2.INF
var bend := 0.0              # Thought Scour: sideways bulge of the curve (share of the distance, signed)
var _start := Vector2.ZERO
var _len := 1.0
var _touched := {}


func setup(d: Dictionary) -> void:
	super.setup(d)
	shot = str(d.get("shot", "shock"))
	owner_id = int(d.get("owner", 0))
	look = "izz_shot"
	look_state["shot"] = shot
	look_draw = Kits.look("izz_shot")
	look_data = d


func init_izz(c: Dictionary, qq: Dictionary, d: Vector2, distance: float, spd: float, g, dst: Vector2) -> void:
	mode = "ability"
	ctx = c
	q = qq
	team = int(c.get("team", 0))
	dir = d.normalized()
	rotation = dir.angle()
	max_dist = distance
	speed = spd
	guide = g
	dest = dst
	reflectable = false
	_start = global_position
	_len = maxf(_start.distance_to(dest), 1.0) if dest.is_finite() else distance
	sweep_radius = Effects.num(q.e.get("width"), c, 80.0) * 0.5 if shot == "shock" else 28.0
	swept_hit = func(_u) -> bool: return true


func _owner() -> Champion:
	var ch = world.entities.get(owner_id) if world != null else null
	return ch if ch is Champion else null


func _next_pos(step: float) -> Vector2:
	if guide != null and is_instance_valid(guide) and not guide.dead:
		dest = guide.global_position
	if shot == "scour" and dest.is_finite():
		var t := clampf((traveled + step) / (_len * 1.08), 0.0, 1.0)
		var mid := (_start + dest) * 0.5
		var perp := (dest - _start).orthogonal().normalized()
		var ctrl := mid + perp * bend * _len
		var p := _start.lerp(ctrl, t).lerp(ctrl.lerp(dest, t), t)
		return p
	if guide != null and is_instance_valid(guide) and not guide.dead:
		var to: Vector2 = guide.global_position - global_position
		if to.length() > 1.0:
			dir = dir.slerp(to.normalized(), 0.25)
	return global_position + dir * step


func _swept_step(delta: float) -> void:
	var ch := _owner()
	if ch == null:
		_finish()
		return
	var step := minf(speed * delta, max_dist - traveled)
	var from := global_position
	var to := _next_pos(step)
	var seg := to - from
	if seg.length() > 0.01:
		dir = seg.normalized()
		rotation = dir.angle()
	# first contact on the segment: an enemy, or one of her puddles
	var best := INF
	var hit_u = null
	var hit_p = null
	for u: Unit in world.query_line(from, to, sweep_radius, team, "enemies"):
		if hit_ids.has(u.net_id) or not u.targetable():
			continue
		var cp := Geometry2D.get_closest_point_to_segment(u.global_position, from, to)
		var d := (cp - from).length()
		if d < best:
			best = d
			hit_u = u
	for p in IzzetineKit.puddles_of(ch):
		if _touched.has(p.net_id):
			continue
		var rr: float = p.radius + sweep_radius * 0.5
		var cp := Geometry2D.get_closest_point_to_segment(p.global_position, from, to)
		if cp.distance_to(p.global_position) <= rr:
			# where the segment enters the circle (0 when it starts inside: a Q cast from inside a puddle pops it)
			var d := 0.0
			if from.distance_to(p.global_position) > rr:
				var half := sqrt(maxf(rr * rr - cp.distance_squared_to(p.global_position), 0.0))
				d = maxf((cp - from).length() - half, 0.0)
			if d < best:
				best = d
				hit_u = null
				hit_p = p
	if hit_p != null:
		_touched[hit_p.net_id] = true
		global_position = from + seg.normalized() * best if seg.length() > 0.01 else from
		if IzzetineKit.pop(ch, hit_p, q, ctx):
			done = true
			world.despawn(self)
			return
	elif hit_u != null:
		hit_ids[hit_u.net_id] = true
		global_position = from + seg.normalized() * best if seg.length() > 0.01 else from
		if shot == "scour":
			_burst(ch, global_position)
		else:
			IzzetineKit.q_hit(ch, q, ctx, hit_u, global_position)
			world.fx("izz", {"k": "shock_hit", "p": global_position})
		done = true
		world.despawn(self)
		return
	global_position = to
	traveled += step
	if traveled >= max_dist or (shot == "scour" and dest.is_finite() and to.distance_to(dest) < 6.0):
		if shot == "scour":
			_burst(ch, global_position)
		done = true
		world.despawn(self)


func _burst(ch: Champion, at: Vector2) -> void:
	var r := Effects.num(q.e.get("radius"), ctx, 100.0)
	for u in world.query(at, r, team, "enemies"):
		IzzetineKit.q_hit(ch, q, ctx, u, at)
	world.fx("izz", {"k": "scour_hit", "p": at, "r": r})
