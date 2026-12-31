class_name ProjectileVfxLayer
extends RefCounted
## Renders physical 2027 AAA ordnance silhouettes and battlefield atmosphere:
## finned missiles with smoke plumes & afterburners, ballistic shells with
## ground shadows, bubbling torpedoes, plasma/rail/arc beams, naval wakes,
## stealth sonar rings, and moving vehicle dust plumes.


static func draw_projectiles(
	target: CanvasItem,
	world: WorldManager,
	projectiles: ProjectileManager,
	time_s: float
) -> void:
	if projectiles == null or world == null:
		return
	for p in projectiles.get_pool():
		if not bool(p["active"]):
			continue
		var z_h: float = float(p.get("z_height", 0.0))
		var ground_iso: Vector2 = world.grid_to_iso(p["pos"])
		var iso_p: Vector2 = ground_iso + Vector2(0.0, -18.0 - z_h * 34.0)
		var iso_start: Vector2 = world.grid_to_iso(p["start_pos"]) + Vector2(0.0, -18.0)
		var diff: Vector2 = iso_p - iso_start
		var dir: Vector2 = diff.normalized() if diff.length_squared() > 0.01 else Vector2.RIGHT
		var perp := Vector2(-dir.y, dir.x)
		var col: Color = p["color"]
		var ptype: String = str(p["projectile_type"])

		if z_h > 0.05:
			var sh_r: float = clampf(4.8 - z_h * 1.2, 2.2, 5.2)
			target.draw_set_transform(ground_iso + Vector2(0.0, -3.0), 0.0, Vector2(1.0, 0.5))
			target.draw_circle(Vector2.ZERO, sh_r, Color(0.03, 0.04, 0.06, 0.36))
			target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		if ptype == "arc_lance" or ptype == "chain_beam":
			_draw_electric_beam(target, iso_start, iso_p, dir, perp, col, ptype == "chain_beam", time_s)
		elif ptype == "heal_beam":
			target.draw_line(iso_start, iso_p, Color(col.r, col.g, col.b, 0.44), 5.6)
			target.draw_line(iso_start, iso_p, Color(0.84, 1.0, 0.92, 0.94), 2.2)
			target.draw_circle(iso_p, 4.2, col)
		elif ptype == "rail_bolt":
			target.draw_line(iso_p - dir * 28.0, iso_p + dir * 4.0, Color(col.r, col.g, col.b, 0.42), 6.2)
			target.draw_line(iso_p - dir * 22.0, iso_p + dir * 6.0, Color(0.92, 0.98, 1.0, 0.96), 2.6)
			target.draw_circle(iso_p + dir * 5.0, 3.6, Color.WHITE)
		elif ptype == "missile":
			_draw_real_missile(target, iso_start, iso_p, dir, perp, col, time_s)
		elif ptype == "torpedo":
			_draw_real_torpedo(target, iso_start, iso_p, dir, perp, time_s)
		elif ptype == "tracer":
			target.draw_line(iso_p - dir * 16.0, iso_p + dir * 2.0, Color(col.r, col.g, col.b, 0.45), 3.6)
			target.draw_line(iso_p - dir * 12.0, iso_p + dir * 3.0, Color(1.0, 0.96, 0.78, 0.96), 1.8)
		else:
			_draw_artillery_shell(target, iso_p, dir, perp, col, z_h)


static func draw_unit_ambient_fx(
	target: CanvasItem,
	u: Dictionary,
	p: Vector2,
	team_col: Color,
	time_s: float
) -> void:
	var vel: Vector2 = u.get("vel", Vector2.ZERO)
	var speed: float = vel.length()
	var u_cat: String = str(u.get("category", "infantry"))
	var domain: String = str(u.get("domain", "ground"))
	var uid: int = int(u.get("id", 0))
	var phase: float = time_s + float(uid) * 0.57

	# Naval vessels: crisp V-shaped bow wakes + bobbing foam rings (true 2:1 dimetric heading)
	if u_cat == "naval" or domain == "water":
		var hull_ang: float = float(u.get("facing", 0.0))
		var fwd := Vector2(cos(hull_ang) - sin(hull_ang), (cos(hull_ang) + sin(hull_ang)) * 0.5)
		if fwd.length_squared() < 0.001:
			fwd = Vector2.RIGHT
		fwd = fwd.normalized()
		var side := Vector2(-fwd.y, fwd.x)
		var ring_t: float = fposmod(phase * 0.65, 1.0)
		target.draw_set_transform(p + Vector2(0.0, 6.0), 0.0, Vector2(1.0, 0.5))
		target.draw_arc(
			Vector2.ZERO,
			lerpf(20.0, 44.0, ring_t),
			0.0,
			TAU,
			22,
			Color(0.84, 0.96, 1.0, (1.0 - ring_t) * 0.28),
			1.6
		)
		target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if speed > 0.25:
			var wake_len: float = clampf(speed * 14.0, 18.0, 42.0)
			var stern: Vector2 = p - fwd * 14.0
			var wl: Vector2 = stern - fwd * wake_len + side * 14.0
			var wr: Vector2 = stern - fwd * wake_len - side * 14.0
			var w_col := Color(0.88, 0.97, 1.0, 0.50)
			target.draw_line(stern, wl, w_col, 2.2)
			target.draw_line(stern, wr, w_col, 2.2)
			target.draw_circle(stern - fwd * 10.0, 6.0, Color(0.82, 0.95, 1.0, 0.30))
		# Subtle sonar ring for friendly stealth submarines
		if bool(u.get("stealthed", false)):
			var sn_t: float = fposmod(phase * 0.45, 1.0)
			target.draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
			target.draw_arc(
				Vector2.ZERO,
				lerpf(12.0, 52.0, sn_t),
				0.0,
				TAU,
				24,
				Color(team_col.r, team_col.g, team_col.b, (1.0 - sn_t) * 0.42),
				1.4
			)
			target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	# Moving ground vehicles: subtle kicking tread dust clouds (true 2:1 dimetric heading)
	if u_cat == "vehicle" and domain == "ground" and speed > 0.55:
		var v_ang: float = float(u.get("facing", 0.0))
		var fwd_v := Vector2(cos(v_ang) - sin(v_ang), (cos(v_ang) + sin(v_ang)) * 0.5)
		var back: Vector2 = -fwd_v.normalized() if fwd_v.length_squared() > 0.001 else Vector2.LEFT
		for di in range(2):
			var dt: float = fposmod(phase * 2.4 + float(di) * 0.5, 1.0)
			var dp: Vector2 = p + back * (12.0 + dt * 16.0) + Vector2(0.0, 4.0 - dt * 6.0)
			target.draw_circle(dp, lerpf(3.2, 8.2, dt), Color(0.68, 0.62, 0.50, (1.0 - dt) * 0.28))


static func _draw_real_missile(
	target: CanvasItem,
	iso_start: Vector2,
	iso_p: Vector2,
	dir: Vector2,
	perp: Vector2,
	col: Color,
	time_s: float
) -> void:
	# Multi-puff expanding smoke trail back toward launcher
	var seg_len: float = minf(iso_start.distance_to(iso_p), 64.0)
	for i in range(5):
		var frac: float = float(i + 1) / 5.0
		var sp: Vector2 = iso_p - dir * (seg_len * frac * 0.92 + 5.0)
		var jitter: float = sin(time_s * 18.0 + float(i) * 1.9) * 1.8 * frac
		sp += perp * jitter
		var sr: float = lerpf(2.8, 7.6, frac)
		target.draw_circle(sp, sr, Color(0.86, 0.88, 0.92, (1.0 - frac * 0.72) * 0.48))

	# Hot flickering afterburner plume
	var flick: float = 0.75 + 0.25 * sin(time_s * 42.0)
	var tail: Vector2 = iso_p - dir * 7.5
	var plume := PackedVector2Array([
		tail + perp * 2.2,
		tail - dir * (10.0 * flick),
		tail - perp * 2.2,
	])
	target.draw_colored_polygon(plume, Color(1.0, 0.56, 0.14, 0.92))
	target.draw_circle(tail, 2.8 * flick, Color(1.0, 0.94, 0.72, 0.96))

	# Sleek metallic missile fuselage + tail fins + crimson warhead nose
	var body := PackedVector2Array([
		iso_p + dir * 3.0 + perp * 2.2,
		tail + perp * 2.4,
		tail - perp * 2.4,
		iso_p + dir * 3.0 - perp * 2.2,
	])
	target.draw_colored_polygon(body, Color(0.92, 0.94, 0.98, 1.0))
	var fin_l := PackedVector2Array([
		tail + dir * 3.0 + perp * 2.0,
		tail - dir * 1.5 + perp * 5.2,
		tail - perp * 0.5,
	])
	var fin_r := PackedVector2Array([
		tail + dir * 3.0 - perp * 2.0,
		tail - dir * 1.5 - perp * 5.2,
		tail + perp * 0.5,
	])
	target.draw_colored_polygon(fin_l, Color(0.32, 0.36, 0.42, 0.95))
	target.draw_colored_polygon(fin_r, Color(0.32, 0.36, 0.42, 0.95))
	var nose := PackedVector2Array([
		iso_p + dir * 9.0,
		iso_p + dir * 2.5 + perp * 2.3,
		iso_p + dir * 2.5 - perp * 2.3,
	])
	target.draw_colored_polygon(nose, col if col.a > 0.1 else Color(0.95, 0.24, 0.20))


static func _draw_real_torpedo(
	target: CanvasItem,
	iso_start: Vector2,
	iso_p: Vector2,
	dir: Vector2,
	perp: Vector2,
	time_s: float
) -> void:
	var seg_len: float = minf(iso_start.distance_to(iso_p), 52.0)
	for i in range(4):
		var frac: float = float(i + 1) / 4.0
		var bp: Vector2 = iso_p - dir * (seg_len * frac)
		var j: float = sin(time_s * 14.0 + float(i) * 2.4) * 2.0
		target.draw_circle(bp + perp * j, lerpf(2.6, 6.2, frac), Color(0.76, 0.95, 1.0, (1.0 - frac * 0.65) * 0.56))
	target.draw_line(iso_p - dir * 12.0, iso_p + dir * 4.0, Color(0.18, 0.28, 0.36, 0.95), 4.0)
	target.draw_circle(iso_p + dir * 4.0, 2.8, Color(0.90, 0.98, 1.0, 0.96))


static func _draw_artillery_shell(
	target: CanvasItem,
	iso_p: Vector2,
	dir: Vector2,
	perp: Vector2,
	col: Color,
	z_h: float
) -> void:
	var scale_s: float = 1.30 if z_h > 0.22 else 1.0
	target.draw_line(iso_p - dir * 14.0 * scale_s, iso_p, Color(col.r, col.g, col.b, 0.42), 4.4 * scale_s)
	var hull := PackedVector2Array([
		iso_p + dir * 5.6 * scale_s,
		iso_p + dir * 1.0 * scale_s + perp * 2.6 * scale_s,
		iso_p - dir * 4.5 * scale_s + perp * 2.0 * scale_s,
		iso_p - dir * 4.5 * scale_s - perp * 2.0 * scale_s,
		iso_p + dir * 1.0 * scale_s - perp * 2.6 * scale_s,
	])
	target.draw_colored_polygon(hull, Color(0.26, 0.24, 0.22, 1.0))
	target.draw_circle(iso_p + dir * 2.0 * scale_s, 3.0 * scale_s, col)
	target.draw_circle(iso_p - dir * 3.8 * scale_s, 2.6 * scale_s, Color(1.0, 0.92, 0.64, 0.92))


static func _draw_electric_beam(
	target: CanvasItem,
	iso_start: Vector2,
	iso_p: Vector2,
	dir: Vector2,
	perp: Vector2,
	col: Color,
	is_chain: bool,
	time_s: float
) -> void:
	var glow_w: float = 7.4 if is_chain else 6.6
	target.draw_line(iso_start, iso_p, Color(col.r, col.g, col.b, 0.46), glow_w)
	target.draw_line(iso_start, iso_p, Color(0.90, 0.98, 1.0, 0.96), 2.5)
	var pts := PackedVector2Array([iso_start])
	for i in range(1, 4):
		var t: float = float(i) / 4.0
		var jit: float = sin(time_s * 54.0 + float(i) * 3.1) * 7.5
		pts.append(iso_start.lerp(iso_p, t) + perp * jit)
	pts.append(iso_p)
	target.draw_polyline(pts, col, 2.0, false)
	target.draw_circle(iso_p + dir * 1.0, 5.8, Color(col.r, col.g, col.b, 0.60))
	target.draw_circle(iso_p, 3.4, Color.WHITE)
