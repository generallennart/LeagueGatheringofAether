class_name ItemLooks
extends RefCounted
## Item visuals on champions, read from an item's "looks" list in its JSON (no code needed for new items):
##   "looks": [{"kind": "orbs", "color": "#bff6ff", "when": "always", ...}, ...]
## Drawn on every client from what clients already know about a champion (its items with their cooldowns
## and stacks, and its status flags), so they show for everyone, allies and enemies alike.
##
## kind (where it's drawn):
##   tint     recolors the champion (strength 0..1; "pulse" makes it shimmer) - e.g. gold while in stasis
##   orbs     balls circling the body: count, radius (x body radius), speed (turns/s), size
##   bubble   a shield bubble around the body: radius; "crown": true adds a little crown on top
##   halo     a ring above the head;  heart  a beating heart above the head
##   sparks   electric crackles around the body
##   ring     a pulsing ring on the ground: radius (x body radius) or "range" (world units)
##   flames / frost / spikes   fire tongues, ice shards or thorns around the feet: radius, count
##   mist     a soft glow around the body;  trail  streaks behind the champion while it moves
## when (default "always"):
##   always | ready (the item's cooldown is up) | cooldown | used:S (its active was used in the last S
##   seconds) | stacks:N (its counter/stacks >= N) | stasis | spellshield | energized | moving | hurt
## Optional "scale_stacks": N grows the look with the item's stacks up to N.

const FLAG_WHEN := {"stasis": Unit.F_STASIS, "spellshield": Unit.F_SPELLSHIELD, "energized": Unit.F_ENERGIZED}

static var _add_mat: CanvasItemMaterial


static func add_mat() -> CanvasItemMaterial:
	if _add_mat == null:
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_mat


## [look, strength 0..1] for every look of `ch`'s items that is on right now.
static func active(ch: Champion) -> Array:
	var out: Array = []
	if ch == null or ch.dead or ch.stealth_look == 2:
		return out
	for i in Champion.ITEM_SLOTS:
		var inst = ch.items[i]
		if inst == null:
			continue
		var it = Game.items.get(inst.id)
		if it == null:
			continue
		var looks = it.get("looks")
		if not (looks is Array) or looks.is_empty():
			continue
		var view: Array = ch.item_view(i)
		for lk in looks:
			if lk is Dictionary:
				var s := _strength(ch, lk, view)
				if s > 0.0:
					out.append([lk, s, view])
	return out


static func _strength(ch: Champion, lk: Dictionary, view: Array) -> float:
	var w := str(lk.get("when", "always"))
	var cd := float(view[1])
	var tot := maxf(float(view[2]), 0.01)
	if w == "always":
		return 1.0
	if w == "ready":
		return 1.0 if cd <= 0.0 else 0.0
	if w == "cooldown":
		return 1.0 if cd > 0.0 else 0.0
	if w.begins_with("used:"):
		var dur := float(w.substr(5))
		var since := tot - cd
		if cd <= 0.0 or since > dur or since < 0.0:
			return 0.0
		return clampf((dur - since) / minf(dur, 0.4), 0.0, 1.0)   # fades out at the end
	if w.begins_with("stacks:"):
		return 1.0 if float(view[0]) >= float(w.substr(7)) else 0.0
	if FLAG_WHEN.has(w):
		return 1.0 if ch.flags & FLAG_WHEN[w] else 0.0
	if w == "moving":
		return clampf((_speed(ch) - 120.0) / 200.0, 0.0, 1.0)
	if w == "hurt":
		return 1.0 if ch.hp < ch.stats.max_hp * 0.999 else 0.0
	return 0.0


static func _col(lk: Dictionary, def := Color.WHITE) -> Color:
	return Content.parse_color(lk.get("color"), def)


static func _scale(lk: Dictionary, view: Array) -> float:
	var n := float(lk.get("scale_stacks", 0.0))
	return 1.0 if n <= 0.0 else 0.85 + 0.5 * clampf(float(view[0]) / n, 0.0, 1.0)


## How fast the champion moves (tracked from its position, so it works for puppets on clients too).
static func _speed(ch: Champion) -> float:
	return float(ch.get_meta("look_speed", 0.0))


## The sprite color from tint looks (null: none). The strongest tint wins.
static func tint(ch: Champion):
	var best = null
	var bs := 0.0
	for a in ch.get_meta("looks_now", []):
		var lk: Dictionary = a[0]
		if str(lk.get("kind", "")) != "tint":
			continue
		var s: float = float(a[1]) * float(lk.get("strength", 0.8))
		if lk.get("pulse", false):
			s *= 0.75 + 0.25 * sin(ch.life * 6.0)
		if s > bs:
			bs = s
			var c := _col(lk)
			# Colors above 1 so the tint also brightens (a gold statue, not a dark yellow one).
			best = Color.WHITE.lerp(Color(c.r * 1.6, c.g * 1.6, c.b * 1.6), s)
	return best


## Called every frame for a visible champion: works out its looks and redraws them.
static func tick(ch: Champion, delta: float) -> void:
	var last: Vector2 = ch.get_meta("look_pos", Vector2.INF)
	if last.is_finite() and delta > 0.0:
		var v: float = (ch.global_position - last).length() / delta
		ch.set_meta("look_speed", lerpf(float(ch.get_meta("look_speed", 0.0)), v, minf(delta * 8.0, 1.0)))
	ch.set_meta("look_pos", ch.global_position)
	var now := active(ch)
	ch.set_meta("looks_now", now)
	var front: Node2D = ch.get_meta("look_front") if ch.has_meta("look_front") else null
	if now.is_empty():
		if front != null:
			front.visible = false
		return
	if front == null:
		front = DrawNode.new()
		front.material = add_mat()
		front.z_index = 1
		front.draw_func = func(n: CanvasItem) -> void: draw_front(n, ch)
		ch.add_child(front)
		ch.set_meta("look_front", front)
	front.visible = true
	front.queue_redraw()


## Looks on the ground, under the champion (from Unit._draw_ground).
static func draw_ground(n: CanvasItem, ch: Champion) -> void:
	var t := ch.life
	for a in ch.get_meta("looks_now", []):
		var lk: Dictionary = a[0]
		var s: float = a[1]
		var col := _col(lk)
		var sc := _scale(lk, a[2])
		var r: float = float(lk.get("range", 0.0)) if lk.has("range") else ch.radius * float(lk.get("radius", 1.4)) * sc
		match str(lk.get("kind", "")):
			"ring":
				var p := 0.5 + 0.5 * sin(t * 3.0)
				_ellipse_arc(n, Vector2(0, ch.radius * 0.75), r, Color(col, (0.12 + 0.1 * p) * s), 2.0)
				_ellipse_fill(n, Vector2(0, ch.radius * 0.75), r, Color(col, 0.03 * s))
			"flames":
				var cnt := int(lk.get("count", 10))
				for i in cnt:
					var an := i * TAU / cnt + t * 0.8
					var base := Vector2(0, ch.radius * 0.75) + Vector2(cos(an) * r, sin(an) * r * 0.45)
					var h := (22.0 + 10.0 * sin(t * 9.0 + i * 1.7)) * sc
					var wdt := 8.0 * sc
					n.draw_colored_polygon(PackedVector2Array([base + Vector2(-wdt, 0), base + Vector2(sin(t * 7.0 + i) * 3.0, -h),
						base + Vector2(wdt, 0)]), Color(col, 0.7 * s))
					n.draw_colored_polygon(PackedVector2Array([base + Vector2(-wdt * 0.45, 0), base + Vector2(0, -h * 0.6),
						base + Vector2(wdt * 0.45, 0)]), Color(col.lightened(0.5), 0.8 * s))
			"frost":
				var cnt2 := int(lk.get("count", 8))
				for i in cnt2:
					var an2 := i * TAU / cnt2 - t * 0.4
					var b2 := Vector2(0, ch.radius * 0.75) + Vector2(cos(an2) * r, sin(an2) * r * 0.45)
					var h2 := (12.0 + 4.0 * sin(i * 2.3)) * sc
					n.draw_colored_polygon(PackedVector2Array([b2 + Vector2(-4, 0), b2 + Vector2(0, -h2), b2 + Vector2(4, 0), b2 + Vector2(0, 3)]),
						Color(col, 0.75 * s))
				_ellipse_arc(n, Vector2(0, ch.radius * 0.75), r, Color(col, 0.35 * s), 2.0)
			"spikes":
				var cnt3 := int(lk.get("count", 12))
				for i in cnt3:
					var an3 := i * TAU / cnt3
					var d3 := Vector2(cos(an3), sin(an3) * 0.45)
					var b3 := Vector2(0, ch.radius * 0.75) + d3 * r
					var tip := b3 + d3 * (16.0 * sc) + Vector2(0, -5)
					var side := d3.orthogonal() * 5.0
					n.draw_colored_polygon(PackedVector2Array([b3 + side, tip, b3 - side]), Color(col, 0.95 * s))
					n.draw_line(b3, tip, Color(col.lightened(0.5), s), 1.5, true)
			"trail":
				var hist: Array = ch.get_meta("look_trail", [])
				for i in range(1, hist.size()):
					var k := float(i) / hist.size()
					n.draw_line(hist[i - 1] - ch.global_position + Vector2(0, -ch.radius * 0.6),
						hist[i] - ch.global_position + Vector2(0, -ch.radius * 0.6), Color(col, 0.45 * k * s), 3.0 + 6.0 * k, true)


## Looks in front of the champion (additive glow node above the sprite).
static func draw_front(n: CanvasItem, ch: Champion) -> void:
	if not is_instance_valid(ch):
		return
	var t := ch.life
	var mid := Vector2(0, ch.bar_top() * 0.45)
	var head := Vector2(0, ch.bar_top() * 0.74)   # just above the head, under the health bar
	# Trails keep their history here (they are drawn on the ground pass).
	var hist: Array = ch.get_meta("look_trail", [])
	var wants_trail := false
	for a in ch.get_meta("looks_now", []):
		var lk: Dictionary = a[0]
		var s: float = a[1]
		var col := _col(lk)
		var sc := _scale(lk, a[2])
		match str(lk.get("kind", "")):
			"orbs":
				var cnt := int(lk.get("count", 2))
				var rad: float = ch.radius * float(lk.get("radius", 1.6)) * sc
				var spd: float = float(lk.get("speed", 0.6)) * TAU
				var sz: float = float(lk.get("size", 5.0)) * sc
				for i in cnt:
					for k in 6:
						var an := t * spd + i * TAU / cnt - k * 0.12
						var p := mid + Vector2(cos(an) * rad, sin(an) * rad * 0.4)
						var behind := sin(an) < 0.0
						var a2: float = (1.0 - k / 6.0) * s * (0.45 if behind else 1.0)
						n.draw_circle(p, sz * (1.0 - k * 0.12), Color(col, 0.35 * a2))
					var an0 := t * spd + i * TAU / cnt
					var p0 := mid + Vector2(cos(an0) * rad, sin(an0) * rad * 0.4)
					n.draw_circle(p0, sz * 1.8, Color(col, 0.18 * s))
					n.draw_circle(p0, sz * 0.6, Color(1, 1, 1, 0.9 * s))
			"bubble":
				var rb: float = maxf(ch.radius * float(lk.get("radius", 1.5)), absf(ch.bar_top()) * 0.6) * sc
				var c0 := mid + Vector2(0, 4)
				var shimmer := 0.5 + 0.5 * sin(t * 2.5)
				n.draw_circle(c0, rb, Color(col, 0.07 * s))
				n.draw_arc(c0, rb, 0.0, TAU, 48, Color(col, (0.45 + 0.2 * shimmer) * s), 2.5, true)
				n.draw_arc(c0, rb * 0.82, -2.5 + sin(t) * 0.3, -1.7 + sin(t) * 0.3, 12, Color(1, 1, 1, 0.5 * s), 3.0, true)
				for i in 5:
					var an3 := t * 0.7 + i * TAU / 5.0
					n.draw_circle(c0 + Vector2.from_angle(an3) * rb, 2.0, Color(col.lightened(0.5), 0.6 * s))
				if lk.get("crown", false):
					var top := c0 + Vector2(0, -rb - 6.0)
					var pts := PackedVector2Array([top + Vector2(-11, 6), top + Vector2(-11, -4), top + Vector2(-5, 1), top + Vector2(0, -8),
						top + Vector2(5, 1), top + Vector2(11, -4), top + Vector2(11, 6)])
					n.draw_colored_polygon(pts, Color(col, 0.8 * s))
					n.draw_circle(top + Vector2(0, -8), 2.0, Color(1, 1, 1, s))
			"halo":
				var hp := head + Vector2(0, -6 + sin(t * 2.0) * 2.0)
				var rh := 13.0 * sc
				for k in 3:
					_ellipse_arc(n, hp, rh + k * 1.5, Color(col, (0.7 - k * 0.2) * s), 2.5 - k * 0.6, 0.35)
			"heart":
				var beat := pow(maxf(sin(t * 5.0), 0.0), 4.0)
				var hp2 := mid + Vector2(0, -6)   # in the chest
				var size := (9.0 + 4.0 * beat) * sc
				n.draw_circle(hp2 + Vector2(-size * 0.5, 0), size * 0.6, Color(col, (0.5 + 0.5 * beat) * s))
				n.draw_circle(hp2 + Vector2(size * 0.5, 0), size * 0.6, Color(col, (0.5 + 0.5 * beat) * s))
				n.draw_colored_polygon(PackedVector2Array([hp2 + Vector2(-size * 1.05, size * 0.15), hp2 + Vector2(size * 1.05, size * 0.15),
					hp2 + Vector2(0, size * 1.3)]), Color(col, (0.5 + 0.5 * beat) * s))
				n.draw_circle(hp2, size * 2.2, Color(col, 0.08 * s * (0.5 + beat)))
			"sparks":
				var rng := RandomNumberGenerator.new()
				rng.seed = int(t * 14.0) * 7919 + ch.net_id
				var cnt4 := int(lk.get("count", 3))
				for i in cnt4:
					if rng.randf() > 0.7:
						continue
					var a0 := rng.randf() * TAU
					var p1 := mid + Vector2(cos(a0), sin(a0) * 0.7) * ch.radius * rng.randf_range(0.7, 1.4)
					var pts2 := PackedVector2Array([p1])
					for k in 3:
						pts2.append(pts2[-1] + Vector2(rng.randf_range(-9, 9), rng.randf_range(-9, 9)))
					n.draw_polyline(pts2, Color(col, 0.9 * s), 2.0, true)
					n.draw_circle(p1, 4.0, Color(col, 0.3 * s))
			"mist":
				var pm := 0.6 + 0.4 * sin(t * 2.0)
				for k in 5:
					n.draw_circle(mid, ch.radius * (1.6 - k * 0.22) * sc, Color(col, 0.05 * s * pm))
			"trail":
				wants_trail = true
	if wants_trail:
		hist.append(ch.global_position)
		while hist.size() > 10:
			hist.pop_front()
	elif not hist.is_empty():
		hist.pop_front()
	ch.set_meta("look_trail", hist)


static func _ellipse_arc(n: CanvasItem, c: Vector2, r: float, col: Color, w: float, flat := 0.45) -> void:
	n.draw_set_transform(c, 0.0, Vector2(1.0, flat))
	n.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, col, w / flat * 0.6, true)
	n.draw_set_transform(Vector2.ZERO)


static func _ellipse_fill(n: CanvasItem, c: Vector2, r: float, col: Color, flat := 0.45) -> void:
	n.draw_set_transform(c, 0.0, Vector2(1.0, flat))
	n.draw_circle(Vector2.ZERO, r, col)
	n.draw_set_transform(Vector2.ZERO)
