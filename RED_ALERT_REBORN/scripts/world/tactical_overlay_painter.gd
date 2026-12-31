class_name TacticalOverlayPainter
extends RefCounted
## Dedicated procedural isometric painter for connected auto-tiled walls,
## rotatable sliding security gates, drag-to-build wall line previews, and
## MCV 3x3 deploy + build-radius indicators.


static func draw_connected_wall(
	target: CanvasItem,
	world: WorldManager,
	b: Dictionary,
	buildings: BuildingManager,
	team_col: Color,
	tint: Color
) -> void:
	var p: Vector2 = world.grid_to_iso(b["pos"])
	var bid: int = int(b["id"])
	var mask: int = buildings.get_wall_autotile_mask(bid) if buildings != null else 0
	var base_h: float = 22.0
	var is_aegis: bool = str(b.get("faction", "")).find("aegis") >= 0
	var wall_top: Color = (Color(0.68, 0.72, 0.78) if is_aegis else Color(0.52, 0.50, 0.48)) * tint
	var wall_l: Color = (Color(0.46, 0.50, 0.56) if is_aegis else Color(0.36, 0.34, 0.33)) * tint
	var wall_r: Color = (Color(0.34, 0.38, 0.44) if is_aegis else Color(0.26, 0.24, 0.24)) * tint
	var stripe: Color = team_col * tint
	var edge := Color(0.10, 0.12, 0.16, 0.85)

	# Ground contact shadow
	target.draw_set_transform(p + Vector2(4.0, 4.0), 0.0, Vector2(1.0, 0.5))
	target.draw_circle(Vector2.ZERO, 28.0, Color(0.02, 0.03, 0.05, 0.34))
	target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Core bastion pillar at tile center
	_draw_iso_prism(target, p, 18.0, 9.0, base_h, wall_top, wall_l, wall_r, edge)
	target.draw_line(
		p + Vector2(-10.0, -base_h * 0.58),
		p + Vector2(10.0, -base_h * 0.58),
		stripe,
		2.5
	)

	# Directional wall connector arms (N=1, E=2, S=4, W=8)
	var dirs: Array[Array] = [
		[1, Vector2(0.0, -0.52)],
		[2, Vector2(0.52, 0.0)],
		[4, Vector2(0.0, 0.52)],
		[8, Vector2(-0.52, 0.0)],
	]
	for d in dirs:
		var bit: int = int(d[0])
		if (mask & bit) == 0:
			continue
		var off: Vector2 = d[1]
		var end_p: Vector2 = world.grid_to_iso(Vector2(b["pos"]) + off)
		_draw_wall_span(target, p, end_p, base_h - 3.0, 9.0, wall_top, wall_l, stripe, edge)

	# Corner cap rivets for crisp AAA silhouette
	target.draw_circle(p + Vector2(0.0, -base_h), 2.2, stripe)


static func draw_security_gate(
	target: CanvasItem,
	world: WorldManager,
	b: Dictionary,
	team_col: Color,
	tint: Color,
	time_s: float
) -> void:
	var p: Vector2 = world.grid_to_iso(b["pos"])
	var axis: String = str(b.get("gate_axis", "x"))
	var is_open: bool = bool(b.get("gate_open", false))
	var dir_g := Vector2(0.46, 0.0) if axis == "x" else Vector2(0.0, 0.46)
	var p_a: Vector2 = world.grid_to_iso(Vector2(b["pos"]) - dir_g)
	var p_b: Vector2 = world.grid_to_iso(Vector2(b["pos"]) + dir_g)
	var pylon_h: float = 30.0
	var top_c: Color = Color(0.62, 0.66, 0.72) * tint
	var left_c: Color = Color(0.38, 0.42, 0.48) * tint
	var right_c: Color = Color(0.28, 0.30, 0.36) * tint
	var edge := Color(0.08, 0.10, 0.14, 0.90)

	# Threshold track strip on ground
	target.draw_line(p_a, p_b, Color(0.16, 0.18, 0.22, 0.92), 14.0)
	target.draw_line(p_a, p_b, Color(0.95, 0.76, 0.20, 0.65), 2.2)

	# Sliding blast door halves
	var slide: float = 0.74 if is_open else 0.06
	var mid_a: Vector2 = p_a.lerp(p, 1.0 - slide)
	var mid_b: Vector2 = p_b.lerp(p, 1.0 - slide)
	var door_c: Color = (Color(0.22, 0.36, 0.44) if is_open else Color(0.46, 0.44, 0.42)) * tint
	_draw_wall_span(target, p_a, mid_a, 20.0, 6.0, top_c, door_c, team_col, edge)
	_draw_wall_span(target, p_b, mid_b, 20.0, 6.0, top_c, door_c, team_col, edge)

	# Heavy twin pylons + animated status beacons
	_draw_iso_prism(target, p_a, 11.0, 5.5, pylon_h, top_c, left_c, right_c, edge)
	_draw_iso_prism(target, p_b, 11.0, 5.5, pylon_h, top_c, left_c, right_c, edge)
	var pulse: float = 0.55 + 0.45 * sin(time_s * 5.0)
	var lamp_c: Color = (
		Color(0.20, 0.94, 0.54, pulse) if is_open else Color(0.98, 0.48, 0.16, pulse)
	)
	target.draw_circle(p_a + Vector2(0.0, -pylon_h - 1.0), 3.4, lamp_c)
	target.draw_circle(p_b + Vector2(0.0, -pylon_h - 1.0), 3.4, lamp_c)


static func draw_wall_drag_preview(
	target: CanvasItem,
	world: WorldManager,
	cells: Array[Vector2i],
	buildings: BuildingManager,
	def: Dictionary,
	faction_id: String,
	tex_terrain: Texture2D,
	r_ok: Rect2,
	r_bad: Rect2,
	time_s: float
) -> void:
	var hw: float = WorldManager.TILE_WIDTH * 0.5
	var hh: float = WorldManager.TILE_HEIGHT * 0.5
	var valid_cnt: int = 0
	for c in cells:
		var z: float = float(world.get_elevation(c.x, c.y))
		var center: Vector2 = world.grid_to_iso(Vector2(float(c.x), float(c.y)), z)
		var dst := Rect2(center.x - hw, center.y - hh, hw * 2.0, hh * 2.0)
		var ok: bool = buildings.can_place_structure_def(c, def, faction_id, world)
		if ok:
			valid_cnt += 1
		if tex_terrain != null:
			target.draw_texture_rect_region(tex_terrain, dst, r_ok if ok else r_bad)
		var p_col := Color(0.24, 0.96, 0.56, 0.72) if ok else Color(1.0, 0.30, 0.26, 0.72)
		var pulse: float = 0.85 + 0.15 * sin(time_s * 6.0)
		target.draw_line(center, center + Vector2(0.0, -18.0 * pulse), p_col, 3.0)
	if not cells.is_empty() and ThemeDB.fallback_font != null:
		var last_c: Vector2i = cells[cells.size() - 1]
		var lbl_p: Vector2 = world.grid_to_iso(Vector2(float(last_c.x), float(last_c.y))) + Vector2(-28.0, -34.0)
		var seg_cost: int = int(def.get("cost", 100))
		var total_cost: int = maxi(0, valid_cnt - 1) * seg_cost
		var txt: String = "%d WALLS  (+$%d)" % [valid_cnt, total_cost]
		target.draw_string(ThemeDB.fallback_font, lbl_p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.90, 0.32))


static func draw_mcv_deploy_preview(
	target: CanvasItem,
	world: WorldManager,
	u: Dictionary,
	buildings: BuildingManager,
	time_s: float
) -> void:
	if not bool(u.get("selected", false)) or not bool(u.get("is_mcv", false)):
		return
	var gp: Vector2 = u["pos"]
	var orig := Vector2i(int(round(gp.x)) - 1, int(round(gp.y)) - 1)
	var can_dep: bool = buildings != null and buildings.can_place_building(orig, Vector2i(3, 3), world)
	var pulse: float = 0.55 + 0.30 * sin(time_s * 4.2)
	var col := Color(0.20, 0.94, 0.56, pulse) if can_dep else Color(0.98, 0.32, 0.24, pulse)
	var c_iso: Vector2 = world.grid_to_iso(Vector2(float(orig.x) + 1.0, float(orig.y) + 1.0))

	# 3x3 Construction Yard footprint preview
	var top: Vector2 = world.grid_to_iso(Vector2(float(orig.x) - 0.5, float(orig.y) - 0.5))
	var right: Vector2 = world.grid_to_iso(Vector2(float(orig.x) + 2.5, float(orig.y) - 0.5))
	var bot: Vector2 = world.grid_to_iso(Vector2(float(orig.x) + 2.5, float(orig.y) + 2.5))
	var left: Vector2 = world.grid_to_iso(Vector2(float(orig.x) - 0.5, float(orig.y) + 2.5))
	var poly := PackedVector2Array([top, right, bot, left])
	target.draw_colored_polygon(poly, Color(col.r, col.g, col.b, 0.14))
	target.draw_polyline(poly + PackedVector2Array([top]), col, 2.2, false)

	# Future HQ build radius ring (7 tiles)
	target.draw_set_transform(c_iso, 0.0, Vector2(1.0, 0.5))
	target.draw_arc(Vector2.ZERO, 7.0 * 64.0, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.26), 1.8)
	target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if ThemeDB.fallback_font != null:
		var msg: String = "2× TAP TO DEPLOY HQ" if can_dep else "BLOCKED (3×3)"
		target.draw_string(
			ThemeDB.fallback_font,
			c_iso + Vector2(-62.0, -56.0),
			msg,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			12,
			Color(col.r, col.g, col.b, 0.95)
		)


static func _draw_iso_prism(
	target: CanvasItem,
	base: Vector2,
	rx: float,
	ry: float,
	h: float,
	top_c: Color,
	left_c: Color,
	right_c: Color,
	edge_c: Color
) -> void:
	var n := base + Vector2(0.0, -ry)
	var e := base + Vector2(rx, 0.0)
	var s := base + Vector2(0.0, ry)
	var w := base + Vector2(-rx, 0.0)
	var up := Vector2(0.0, -h)
	var l_face := PackedVector2Array([w, s, s + up, w + up])
	var r_face := PackedVector2Array([s, e, e + up, s + up])
	var t_face := PackedVector2Array([n + up, e + up, s + up, w + up])
	target.draw_colored_polygon(l_face, left_c)
	target.draw_colored_polygon(r_face, right_c)
	target.draw_colored_polygon(t_face, top_c)
	target.draw_polyline(t_face + PackedVector2Array([n + up]), edge_c, 1.2, false)


static func _draw_wall_span(
	target: CanvasItem,
	a: Vector2,
	b: Vector2,
	h: float,
	thick: float,
	top_c: Color,
	side_c: Color,
	stripe_c: Color,
	edge_c: Color
) -> void:
	var d: Vector2 = b - a
	if d.length_squared() < 1.0:
		return
	var n: Vector2 = Vector2(-d.y, d.x).normalized() * (thick * 0.5)
	var up := Vector2(0.0, -h)
	var side := PackedVector2Array([a + n, b + n, b + n + up, a + n + up])
	var top := PackedVector2Array([a - n + up, b - n + up, b + n + up, a + n + up])
	target.draw_colored_polygon(side, side_c)
	target.draw_colored_polygon(top, top_c)
	target.draw_line(a + n + up * 0.55, b + n + up * 0.55, stripe_c, 2.0)
	target.draw_polyline(top + PackedVector2Array([a - n + up]), edge_c, 1.0, false)
