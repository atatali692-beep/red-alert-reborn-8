class_name MinimapView
extends Control
## High-performance bitmap-backed tactical minimap with Radar Dome gating,
## offline CRT static/scanlines, cached ImageTexture terrain + 10 Hz RGBA fog/ore
## buffer (O(1) draw calls even on 192x192 / 256x256 maps), team-color entity
## blips, radar sweep indicator, cooldown-gated combat pings, and tap-to-jump.

const MAX_PINGS: int = 4
const PING_LIFETIME: float = 1.8
const PING_COOLDOWN: float = 3.0
const STATIC_CELLS: int = 18
const BITMAP_REFRESH_INTERVAL: float = 0.10
const MAX_BAKED_DIM: int = 80

var world: WorldManager
var units: UnitManager
var buildings: BuildingManager
var camera: CameraManager
var fog: FogManager
var selection: SelectionManager = null
var command_bus: CommandBus = null
var radar_override: bool = false

var _static_time: float = 0.0
var _pings: Array[Dictionary] = []
var _last_ping_time: float = -10.0
var _last_bld_hp: Dictionary = {}

var _map_image: Image = null
var _map_texture: ImageTexture = null
var _map_bytes: PackedByteArray = PackedByteArray()
var _base_rgb: PackedByteArray = PackedByteArray()
var _baked_map_id: String = ""
var _baked_w: int = 0
var _baked_h: int = 0
var _bitmap_timer: float = 1.0
var _last_rebuild_ms: float = 0.0


func set_fog(p_fog: FogManager) -> void:
	fog = p_fog
	_bitmap_timer = 1.0


func set_command_context(p_selection: SelectionManager, p_bus: CommandBus) -> void:
	selection = p_selection
	command_bus = p_bus


func is_radar_online(player_f: String) -> bool:
	if radar_override:
		return true
	if buildings == null:
		return true
	return buildings.has_active_radar(player_f)


func get_radar_state_label(player_f: String) -> String:
	if is_radar_online(player_f):
		return "ONLINE"
	var has_dome: bool = buildings != null and buildings.has_radar_building(player_f)
	return "LOW PWR" if has_dome else "NO RADAR"


func trigger_radar_ping(world_pos: Vector2, kind: String = "combat") -> bool:
	if _static_time - _last_ping_time < PING_COOLDOWN:
		return false
	if _pings.size() >= MAX_PINGS:
		_pings.remove_at(0)
	var col := Color(1.0, 0.30, 0.28, 0.95)
	if kind == "capture":
		col = Color(1.0, 0.86, 0.20, 0.95)
	elif kind == "harvester":
		col = Color(1.0, 0.62, 0.18, 0.95)
	elif kind == "ready":
		col = Color(0.28, 0.95, 0.48, 0.95)
	elif kind != "combat":
		col = Color(1.0, 0.78, 0.24, 0.95)
	_pings.append({
		"pos": world_pos,
		"age": 0.0,
		"lifetime": PING_LIFETIME,
		"color": col,
		"kind": kind,
	})
	_last_ping_time = _static_time
	return true


func get_active_ping_count() -> int:
	return _pings.size()


func get_minimap_stats() -> Dictionary:
	return {
		"last_rebuild_ms": _last_rebuild_ms,
		"refresh_hz": int(round(1.0 / BITMAP_REFRESH_INTERVAL)),
		"active_pings": _pings.size(),
		"baked_w": _baked_w,
		"baked_h": _baked_h,
	}


func setup(
	p_world: WorldManager,
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_camera: CameraManager
) -> void:
	world = p_world
	units = p_units
	buildings = p_buildings
	camera = p_camera
	_last_bld_hp.clear()
	_pings.clear()
	_last_ping_time = -10.0
	_baked_map_id = ""
	_bitmap_timer = 1.0


func step_alerts(delta: float, player_f: String) -> void:
	_static_time += delta
	for i in range(_pings.size() - 1, -1, -1):
		_pings[i]["age"] = float(_pings[i]["age"]) + delta
		if float(_pings[i]["age"]) >= float(_pings[i]["lifetime"]):
			_pings.remove_at(i)

	if buildings == null:
		return
	for b in buildings.get_all_buildings():
		var bid: int = int(b["id"])
		if not b["alive"] or str(b["faction"]) != player_f:
			_last_bld_hp.erase(bid)
			continue
		var cur_hp: float = float(b["hp"])
		if _last_bld_hp.has(bid):
			var prev_hp: float = float(_last_bld_hp[bid])
			if cur_hp < prev_hp - 1.0:
				trigger_radar_ping(b["pos"], "combat")
		_last_bld_hp[bid] = cur_hp


func _process(delta: float) -> void:
	var player_f: String = Services.player_faction(self)
	step_alerts(delta, player_f)
	_bitmap_timer += delta
	if _bitmap_timer >= BITMAP_REFRESH_INTERVAL and is_radar_online(player_f):
		_bitmap_timer = 0.0
		_rebuild_dynamic_bitmap(player_f)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if world == null or camera == null:
		return
	var jump_pos := Vector2.ZERO
	var should_jump: bool = false
	var should_order: bool = false
	if event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		jump_pos = event.position
		if event.button_index == MOUSE_BUTTON_RIGHT:
			should_order = true
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if selection != null and selection.attack_move_armed:
				should_order = true
			else:
				should_jump = true
	elif event is InputEventScreenTouch and event.pressed:
		jump_pos = event.position
		if selection != null and selection.attack_move_armed:
			should_order = true
		else:
			should_jump = true
	elif event is InputEventScreenDrag:
		jump_pos = event.position
		should_jump = true
	if should_order:
		var ox: float = clampf(jump_pos.x / maxf(1.0, size.x) * float(world.width), 0.0, float(world.width - 1))
		var oy: float = clampf(jump_pos.y / maxf(1.0, size.y) * float(world.height), 0.0, float(world.height - 1))
		var order_pos := Vector2(ox, oy)
		var sel_ids: Array[int] = units.get_selected_ids() if units != null else []
		if selection != null and not sel_ids.is_empty():
			var is_amove: bool = selection.attack_move_armed
			var p_faction: String = Services.player_faction(self)
			if command_bus != null:
				command_bus.enqueue(
					"attack_move" if is_amove else "move",
					p_faction,
					{"unit_ids": sel_ids, "dest": order_pos}
				)
			elif units != null:
				units.issue_group_move(sel_ids, order_pos, world, is_amove, false)
			selection.attack_move_armed = false
			trigger_radar_ping(order_pos, "ready")
		accept_event()
		return
	if should_jump:
		var rx: float = jump_pos.x / maxf(1.0, size.x) * float(world.width)
		var ry: float = jump_pos.y / maxf(1.0, size.y) * float(world.height)
		var gx: float = clampf(rx, 0.0, float(world.width - 1))
		var gy: float = clampf(ry, 0.0, float(world.height - 1))
		camera.focus_world_iso(world.grid_to_iso(Vector2(gx, gy)))
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.1, 0.12, 0.92))
	if world == null:
		return
	var player_f: String = Services.player_faction(self)
	if not is_radar_online(player_f):
		_draw_radar_offline(player_f)
		_draw_alert_pings(size.x / float(world.width), size.y / float(world.height), 0.72)
		return
	var target_w: int = mini(world.width, MAX_BAKED_DIM)
	var target_h: int = mini(world.height, MAX_BAKED_DIM)
	if _map_texture == null or _baked_w != target_w or _baked_h != target_h or _baked_map_id != world.current_map_id:
		_rebuild_dynamic_bitmap(player_f)
	if _map_texture != null:
		draw_texture_rect(_map_texture, Rect2(Vector2.ZERO, size), false)
	var cw: float = size.x / float(world.width)
	var ch: float = size.y / float(world.height)
	_draw_radar_sweep()
	_draw_alert_pings(cw, ch, 1.0)
	_draw_camera_box(cw, ch)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.48, 0.56), false, 1.5)


func _bake_base_terrain() -> void:
	if world == null:
		return
	_baked_w = mini(world.width, MAX_BAKED_DIM)
	_baked_h = mini(world.height, MAX_BAKED_DIM)
	_baked_map_id = world.current_map_id
	var total: int = _baked_w * _baked_h
	_base_rgb.resize(total * 3)
	_map_bytes.resize(total * 4)
	var inv_sx: float = float(world.width) / float(maxi(1, _baked_w))
	var inv_sy: float = float(world.height) / float(maxi(1, _baked_h))

	var biome_id: String = world.map_biome.to_lower()
	var grass_c := Color(0.24, 0.34, 0.20)
	var dirt_c := Color(0.44, 0.36, 0.24)
	var water_c := Color(0.12, 0.38, 0.58)
	if biome_id == "desert":
		grass_c = Color(0.72, 0.60, 0.38)
		dirt_c = Color(0.62, 0.48, 0.28)
		water_c = Color(0.10, 0.44, 0.60)
	elif biome_id == "snow":
		grass_c = Color(0.74, 0.80, 0.86)
		dirt_c = Color(0.54, 0.60, 0.66)
		water_c = Color(0.11, 0.29, 0.46)
	elif biome_id == "urban":
		grass_c = Color(0.44, 0.46, 0.49)
		dirt_c = Color(0.36, 0.38, 0.40)
		water_c = Color(0.10, 0.30, 0.46)
	elif biome_id == "archipelago" or biome_id == "tropical":
		grass_c = Color(0.20, 0.42, 0.24)
		water_c = Color(0.08, 0.44, 0.66)
	var g_r: float = grass_c.r
	var g_g: float = grass_c.g
	var g_b: float = grass_c.b
	var d_r: float = dirt_c.r
	var d_g: float = dirt_c.g
	var d_b: float = dirt_c.b
	var w_r: float = water_c.r
	var w_g: float = water_c.g
	var w_b: float = water_c.b

	for y in range(_baked_h):
		var wy: int = mini(world.height - 1, int(floor(float(y) * inv_sy)))
		for x in range(_baked_w):
			var wx: int = mini(world.width - 1, int(floor(float(x) * inv_sx)))
			var idx: int = y * _baked_w + x
			var t: int = world.get_terrain(wx, wy)
			var z: int = world.get_elevation(wx, wy)
			var r: float = g_r
			var g: float = g_g
			var b: float = g_b
			if t == WorldManager.TerrainType.WATER:
				r = w_r
				g = w_g
				b = w_b
			elif t == WorldManager.TerrainType.CLIFF:
				r = 0.42
				g = 0.38
				b = 0.34
			elif t == WorldManager.TerrainType.ROAD:
				r = 0.44
				g = 0.44
				b = 0.44
			elif t == WorldManager.TerrainType.BRIDGE:
				r = 0.64
				g = 0.62
				b = 0.56
			elif t == WorldManager.TerrainType.DIRT:
				r = d_r
				g = d_g
				b = d_b
			elif t == WorldManager.TerrainType.RAMP:
				r = 0.60
				g = 0.52
				b = 0.38
			elif t == WorldManager.TerrainType.ORE:
				if world.get_ore_type(wx, wy) == WorldManager.ORE_GEMS:
					r = 0.22
					g = 0.97
					b = 0.85
				else:
					r = 0.88
					g = 0.68
					b = 0.18
			if z > 0 and t != WorldManager.TerrainType.CLIFF:
				var boost: float = float(z) * 0.10
				r = clampf(r + boost, 0.0, 1.0)
				g = clampf(g + boost, 0.0, 1.0)
				b = clampf(b + boost, 0.0, 1.0)
			var o: int = idx * 3
			_base_rgb[o] = int(r * 255.0)
			_base_rgb[o + 1] = int(g * 255.0)
			_base_rgb[o + 2] = int(b * 255.0)


func _rebuild_dynamic_bitmap(player_f: String) -> void:
	if world == null:
		return
	var start_usec: int = Time.get_ticks_usec()
	var target_w: int = mini(world.width, MAX_BAKED_DIM)
	var target_h: int = mini(world.height, MAX_BAKED_DIM)
	if _baked_w != target_w or _baked_h != target_h or _baked_map_id != world.current_map_id:
		_bake_base_terrain()

	var total: int = _baked_w * _baked_h
	var use_fog: bool = fog != null and fog.enabled
	var inv_sx: float = float(world.width) / float(maxi(1, _baked_w))
	var inv_sy: float = float(world.height) / float(maxi(1, _baked_h))
	var sx: float = float(_baked_w) / float(maxi(1, world.width))
	var sy: float = float(_baked_h) / float(maxi(1, world.height))

	for i in range(total):
		var bo: int = i * 3
		var po: int = i * 4
		var rr: int = int(_base_rgb[bo])
		var gg: int = int(_base_rgb[bo + 1])
		var bb: int = int(_base_rgb[bo + 2])
		if use_fog:
			var bx: int = i % _baked_w
			var by: int = int(i / _baked_w)
			var wx: int = mini(world.width - 1, int(floor(float(bx) * inv_sx)))
			var wy: int = mini(world.height - 1, int(floor(float(by) * inv_sy)))
			var fst: int = fog.get_state(wx, wy)
			if fst == FogManager.UNEXPLORED:
				rr = 8
				gg = 11
				bb = 16
			elif fst == FogManager.EXPLORED:
				rr = int(rr * 0.52)
				gg = int(gg * 0.52)
				bb = int(bb * 0.52)
		_map_bytes[po] = rr
		_map_bytes[po + 1] = gg
		_map_bytes[po + 2] = bb
		_map_bytes[po + 3] = 255

	# Stamp team-colored buildings & units directly into the cached RGBA bitmap (supports 2..4 FFA)
	var gm: Node = Services.game_manager(self)
	var color_cache: Dictionary = {}
	var get_col_rgb := func(fid: String) -> Color:
		if color_cache.has(fid):
			return color_cache[fid]
		var c := Color("#38BDF8") if fid == player_f else Color("#EF4444")
		if fid == "neutral":
			c = Color("#EAB308")
		elif gm != null and gm.has_method("get_team_color_for_faction"):
			c = gm.call("get_team_color_for_faction", fid)
		color_cache[fid] = c
		return c
	var b_pad: int = 1

	if buildings != null:
		for bld in buildings.get_all_buildings():
			if not bld["alive"]:
				continue
			var bp: Vector2 = bld["pos"]
			var bf: String = str(bld["faction"])
			var is_enemy_b: bool = bf != player_f and bf != "neutral"
			if use_fog and is_enemy_b and not fog.is_explored_world(bp):
				continue
			var bc: Color = get_col_rgb.call(bf)
			_stamp_dot(
				int(round(bp.x * sx)), int(round(bp.y * sy)), b_pad,
				int(bc.r * 255.0), int(bc.g * 255.0), int(bc.b * 255.0)
			)

	if units != null:
		for u in units.get_all_units():
			if not u["alive"]:
				continue
			if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
				continue
			var pu: Vector2 = u["pos"]
			var uf: String = str(u["faction"])
			var is_enemy_u: bool = uf != player_f
			if is_enemy_u and units.is_unit_stealthed_from(u, player_f):
				continue
			if use_fog and is_enemy_u and not fog.is_visible_world(pu):
				continue
			var uc: Color = get_col_rgb.call(uf)
			_stamp_dot(
				int(round(pu.x * sx)), int(round(pu.y * sy)), 0,
				int(uc.r * 255.0), int(uc.g * 255.0), int(uc.b * 255.0)
			)

	if _map_image == null or _map_image.get_width() != _baked_w or _map_image.get_height() != _baked_h:
		_map_image = Image.create_from_data(_baked_w, _baked_h, false, Image.FORMAT_RGBA8, _map_bytes)
		_map_texture = ImageTexture.create_from_image(_map_image)
	else:
		_map_image.set_data(_baked_w, _baked_h, false, Image.FORMAT_RGBA8, _map_bytes)
		_map_texture.update(_map_image)
	_last_rebuild_ms = float(Time.get_ticks_usec() - start_usec) / 1000.0


func _stamp_dot(cx: int, cy: int, rad: int, r: int, g: int, b: int) -> void:
	for dy in range(-rad, rad + 1):
		var y: int = cy + dy
		if y < 0 or y >= _baked_h:
			continue
		for dx in range(-rad, rad + 1):
			var x: int = cx + dx
			if x < 0 or x >= _baked_w:
				continue
			var po: int = (y * _baked_w + x) * 4
			_map_bytes[po] = r
			_map_bytes[po + 1] = g
			_map_bytes[po + 2] = b
			_map_bytes[po + 3] = 255


func _draw_radar_sweep() -> void:
	var sx: float = fposmod(_static_time * 38.0, maxf(1.0, size.x))
	draw_rect(Rect2(maxf(0.0, sx - 10.0), 0.0, 10.0, size.y), Color(0.22, 0.82, 0.96, 0.06))
	draw_line(Vector2(sx, 0.0), Vector2(sx, size.y), Color(0.38, 0.92, 1.0, 0.22), 1.2)


func _draw_alert_pings(cw: float, ch: float, alpha_mult: float) -> void:
	for ping in _pings:
		var t: float = clampf(float(ping["age"]) / float(ping["lifetime"]), 0.0, 1.0)
		var p: Vector2 = ping["pos"]
		var center := Vector2(p.x * cw, p.y * ch)
		var col: Color = ping["color"]
		var kind: String = str(ping.get("kind", "combat"))
		col.a = (1.0 - t) * alpha_mult
		var rad: float = lerpf(4.0, 22.0, t)
		if kind == "capture":
			var d_pts := PackedVector2Array([
				center + Vector2(0.0, -rad * 0.72),
				center + Vector2(rad * 0.72, 0.0),
				center + Vector2(0.0, rad * 0.72),
				center + Vector2(-rad * 0.72, 0.0),
				center + Vector2(0.0, -rad * 0.72),
			])
			draw_polyline(d_pts, col, 1.8)
		elif kind == "harvester":
			var hs: float = rad * 0.55
			draw_rect(Rect2(center.x - hs, center.y - hs, hs * 2.0, hs * 2.0), col, false, 1.8)
		else:
			draw_arc(center, rad, 0.0, TAU, 24, col, 1.8)
			var inner_col: Color = col
			inner_col.a *= 0.65
			draw_arc(center, lerpf(2.0, 11.0, t), 0.0, TAU, 16, inner_col, 1.2)


func _draw_camera_box(cw: float, ch: float) -> void:
	if camera == null:
		return
	var vis: Rect2 = camera.get_visible_iso_rect()
	var c0: Vector2 = world.iso_to_grid(vis.position)
	var c1: Vector2 = world.iso_to_grid(Vector2(vis.end.x, vis.position.y))
	var c2: Vector2 = world.iso_to_grid(vis.end)
	var c3: Vector2 = world.iso_to_grid(Vector2(vis.position.x, vis.end.y))
	var w_max: float = float(world.width)
	var h_max: float = float(world.height)
	var pts := PackedVector2Array([
		Vector2(clampf(c0.x, 0.0, w_max) * cw, clampf(c0.y, 0.0, h_max) * ch),
		Vector2(clampf(c1.x, 0.0, w_max) * cw, clampf(c1.y, 0.0, h_max) * ch),
		Vector2(clampf(c2.x, 0.0, w_max) * cw, clampf(c2.y, 0.0, h_max) * ch),
		Vector2(clampf(c3.x, 0.0, w_max) * cw, clampf(c3.y, 0.0, h_max) * ch),
		Vector2(clampf(c0.x, 0.0, w_max) * cw, clampf(c0.y, 0.0, h_max) * ch),
	])
	draw_polyline(pts, Color(0.95, 0.98, 1.0, 0.88), 1.4)


func _draw_radar_offline(player_f: String) -> void:
	var cw: float = size.x / float(world.width)
	var ch: float = size.y / float(world.height)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.08, 0.96))

	var frame_seed: float = floor(_static_time * 12.0)
	var gw: float = size.x / float(STATIC_CELLS)
	var gh: float = size.y / float(STATIC_CELLS)
	for i in range(STATIC_CELLS):
		var gx_i: int = int(fposmod(float(i) * 7.0 + frame_seed * 3.0, float(STATIC_CELLS)))
		var gy_i: int = int(fposmod(float(i) * 5.0 + frame_seed * 2.0, float(STATIC_CELLS)))
		var ga: float = 0.05 + 0.08 * absf(sin(frame_seed * 1.9 + float(i) * 2.3))
		draw_rect(
			Rect2(float(gx_i) * gw, float(gy_i) * gh, gw, gh),
			Color(0.36, 0.56, 0.64, ga)
		)

	var step_y: float = 6.0
	var lines: int = int(floor(size.y / step_y))
	for i in range(lines):
		var sy: float = float(i) * step_y
		var n: float = absf(sin(_static_time * 9.0 + float(i) * 1.73))
		var alpha: float = 0.06 + n * 0.14
		draw_line(
			Vector2(0.0, sy),
			Vector2(size.x, sy),
			Color(0.28, 0.46, 0.52, alpha),
			2.0
		)
	var band_y: float = fposmod(_static_time * 52.0, maxf(1.0, size.y))
	draw_rect(Rect2(0.0, band_y, size.x, 8.0), Color(0.32, 0.62, 0.72, 0.14))

	if buildings != null:
		for b in buildings.get_all_buildings():
			if b["alive"] and str(b["faction"]) == player_f:
				var bp: Vector2 = b["pos"]
				draw_rect(
					Rect2(bp.x * cw - 2.0, bp.y * ch - 2.0, 4.0, 4.0),
					Color(0.24, 0.52, 0.85, 0.42)
				)

	var label: String = get_radar_state_label(player_f)
	var is_low: bool = label == "LOW PWR"
	var l_col := Color(1.0, 0.72, 0.22, 0.96) if is_low else Color(0.62, 0.86, 0.96, 0.94)
	var badge := Rect2(size.x * 0.5 - 46.0, size.y * 0.5 - 12.0, 92.0, 24.0)
	draw_rect(badge, Color(0.03, 0.05, 0.07, 0.84))
	draw_rect(badge, l_col, false, 1.0)
	if ThemeDB.fallback_font != null:
		draw_string(
			ThemeDB.fallback_font,
			Vector2(size.x * 0.5 - 38.0, size.y * 0.5 + 5.0),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			14,
			l_col
		)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.44, 0.54), false, 1.5)
