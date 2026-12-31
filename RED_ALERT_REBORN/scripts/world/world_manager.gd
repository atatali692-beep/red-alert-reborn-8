# gdlint: disable=max-public-methods
class_name WorldManager
extends Node
## Manages the 2D isometric battlefield grid, JSON map loading, terrain types,
## elevation tiers, ramps, weighted ore fields, precomputed auto-tile bitmasks
## (shorelines, roads, exposed cliff faces), buildability mask, chunk dirty state,
## coordinate transforms, and AStarGrid2D pathfinding.

signal map_loaded(map_id: String, map_width: int, map_height: int)
signal terrain_chunk_dirty(chunk_x: int, chunk_y: int)
signal bridge_state_changed(cell: Vector2i, intact: bool)

enum TerrainType {
	GRASS,
	ROAD,
	WATER,
	CLIFF,
	BRIDGE,
	ORE,
	DIRT,
	RAMP,
}

const TILE_WIDTH: float = 128.0
const TILE_HEIGHT: float = 64.0
const ELEVATION_STEP_PX: float = 20.0
const CHUNK_SIZE: int = 8

# 4-bit cardinal neighbor masks aligned with WorldManager.grid_to_iso():
#   NE (y - 1) = bit 1 | SE (x + 1) = bit 2 | SW (y + 1) = bit 4 | NW (x - 1) = bit 8
const DIR_NE: int = 1
const DIR_SE: int = 2
const DIR_SW: int = 4
const DIR_NW: int = 8

const ORE_NONE: int = 0
const ORE_GOLD: int = 1
const ORE_GEMS: int = 2

const FLAG_DESTRUCTIBLE_BRIDGE: int = 1
const FLAG_NAVAL_CLEAR: int = 2
const BRIDGE_MAX_HP: float = 450.0

const TERRAIN_NAME_MAP: Dictionary = {
	"grass": TerrainType.GRASS,
	"road": TerrainType.ROAD,
	"water": TerrainType.WATER,
	"cliff": TerrainType.CLIFF,
	"bridge": TerrainType.BRIDGE,
	"ore": TerrainType.ORE,
	"dirt": TerrainType.DIRT,
	"ramp": TerrainType.RAMP,
}

var width: int = 32
var height: int = 32
var chunks_x: int = 4
var chunks_y: int = 4
var current_map_id: String = "frontier_crossing"
var current_map_title: String = "Frontier Crossing"
var map_biome: String = "temperate"
var camera_focus_cell: Vector2 = Vector2(11.0, 20.0)
var max_elevation: int = 0

var terrain: PackedInt32Array = PackedInt32Array()
var elevation: PackedInt32Array = PackedInt32Array()
var ore_amount: PackedInt32Array = PackedInt32Array()
var ore_type: PackedByteArray = PackedByteArray()
var water_depth: PackedByteArray = PackedByteArray()
var cell_flags: PackedByteArray = PackedByteArray()
var blocked_buildings: PackedByteArray = PackedByteArray()
var shore_mask: PackedByteArray = PackedByteArray()
var road_mask: PackedByteArray = PackedByteArray()
var cliff_edge_mask: PackedByteArray = PackedByteArray()
var variant_seed: PackedByteArray = PackedByteArray()
var buildable_mask: PackedByteArray = PackedByteArray()
var chunk_bounds: Array[Rect2] = []
var dirty_chunks: Dictionary = {}
var ore_cells: Array[Vector2i] = []
var gem_cells: Array[Vector2i] = []
var spawn_points: Array[Vector2i] = []
var neutral_cells: Array[Vector2i] = []
var astar: AStarGrid2D = AStarGrid2D.new()
var _ore_cell_set: Dictionary = {}
var _gem_cell_set: Dictionary = {}
var _bridge_hp: Dictionary = {}


func build_stage1_map(p_width: int = 32, p_height: int = 32) -> void:
	var fallback := {
		"map_id": "frontier_crossing",
		"title": "Frontier Crossing",
		"biome": "temperate",
		"width": p_width,
		"height": p_height,
		"camera_focus": [11.0, 20.0],
		"features": [
			{"op": "dirt_scatter", "seed": 11, "count": 20, "radius": 1},
			{"op": "diag_band", "axis": "x+y", "min": 29, "max": 31, "terrain": "water", "elevation": 0},
			{
				"op": "rect", "x": 12, "y": 15, "w": 3, "h": 5,
				"terrain": "bridge", "elevation": 0, "only_on": ["water"]
			},
			{
				"op": "rect", "x": 17, "y": 10, "w": 3, "h": 5,
				"terrain": "bridge", "elevation": 0, "only_on": ["water"]
			},
			{
				"op": "line",
				"points": [[6, 23], [13, 23], [13, 12], [23, 12], [23, 7]],
				"width": 1, "terrain": "road", "keep_bridge": true
			},
			{"op": "rect", "x": 4, "y": 2, "w": 5, "h": 5, "terrain": "cliff", "elevation": 2},
			{"op": "rect", "x": 22, "y": 24, "w": 6, "h": 5, "terrain": "cliff", "elevation": 2},
			{"op": "ore_field", "cx": 5, "cy": 15, "radius": 3, "richness": 850},
			{"op": "ore_field", "cx": 25, "cy": 17, "radius": 3, "richness": 900},
			{"op": "ore_field", "cx": 14, "cy": 25, "radius": 3, "richness": 950},
		],
	}
	load_map_data(fallback)


func load_map_data(map_data: Dictionary) -> bool:
	if map_data.is_empty():
		return false
	width = maxi(8, int(map_data.get("width", map_data.get("map_width", 32))))
	height = maxi(8, int(map_data.get("height", map_data.get("map_height", 32))))
	current_map_id = str(map_data.get("map_id", "custom_map"))
	current_map_title = str(map_data.get("title", current_map_id))
	map_biome = str(map_data.get("biome", "temperate"))

	var focus_arr: Array = map_data.get("camera_focus", [width * 0.35, height * 0.62])
	if focus_arr.size() >= 2:
		camera_focus_cell = Vector2(float(focus_arr[0]), float(focus_arr[1]))
	else:
		camera_focus_cell = Vector2(width * 0.5, height * 0.5)

	spawn_points.clear()
	neutral_cells.clear()
	for sp_raw in map_data.get("spawn_points", []):
		if typeof(sp_raw) == TYPE_ARRAY and sp_raw.size() >= 2:
			spawn_points.append(Vector2i(int(sp_raw[0]), int(sp_raw[1])))
		elif typeof(sp_raw) == TYPE_DICTIONARY and sp_raw.has("cell"):
			var sc: Array = sp_raw["cell"]
			if sc.size() >= 2:
				spawn_points.append(Vector2i(int(sc[0]), int(sc[1])))
	for ok_k in ["player_base_origin", "enemy_base_origin"]:
		var orig_a: Variant = map_data.get(ok_k, null)
		if typeof(orig_a) == TYPE_ARRAY and orig_a.size() >= 2:
			spawn_points.append(Vector2i(int(orig_a[0]), int(orig_a[1])))
	for nb_raw in map_data.get("neutral_buildings", []):
		if typeof(nb_raw) == TYPE_DICTIONARY and nb_raw.has("cell"):
			var nc: Array = nb_raw["cell"]
			if nc.size() >= 2:
				neutral_cells.append(Vector2i(int(nc[0]), int(nc[1])))
	_allocate_layers()
	var features: Array = map_data.get("features", [])
	for feat in features:
		if typeof(feat) == TYPE_DICTIONARY:
			_apply_feature(feat)

	_recompute_world_derived_layers()
	_rebuild_astar()
	map_loaded.emit(current_map_id, width, height)
	return true


func in_bounds(cx: int, cy: int) -> bool:
	return cx >= 0 and cy >= 0 and cx < width and cy < height


func in_bounds_v(cell: Vector2i) -> bool:
	return in_bounds(cell.x, cell.y)


func get_terrain(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return TerrainType.CLIFF
	return terrain[cy * width + cx]


func set_terrain(cx: int, cy: int, t: int) -> void:
	if in_bounds(cx, cy):
		terrain[cy * width + cx] = t
		_mark_chunk_dirty_for_cell(cx, cy)


func get_elevation(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return elevation[cy * width + cx]


func set_elevation(cx: int, cy: int, z: int) -> void:
	if in_bounds(cx, cy):
		elevation[cy * width + cx] = z
		_mark_chunk_dirty_for_cell(cx, cy)


func get_ore_amount(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return ore_amount[cy * width + cx]


func set_ore_amount(cx: int, cy: int, amount: int) -> void:
	if not in_bounds(cx, cy):
		return
	var clamped: int = maxi(0, amount)
	var idx: int = cy * width + cx
	ore_amount[idx] = clamped
	if clamped == 0 and terrain[idx] == TerrainType.ORE:
		terrain[idx] = TerrainType.DIRT
		ore_type[idx] = ORE_NONE
		var key_rm := Vector2i(cx, cy)
		if _ore_cell_set.has(key_rm):
			_ore_cell_set.erase(key_rm)
			ore_cells.erase(key_rm)
		if _gem_cell_set.has(key_rm):
			_gem_cell_set.erase(key_rm)
			gem_cells.erase(key_rm)
	elif clamped > 0 and terrain[idx] != TerrainType.WATER and terrain[idx] != TerrainType.CLIFF:
		terrain[idx] = TerrainType.ORE
		if ore_type[idx] == ORE_NONE:
			ore_type[idx] = ORE_GOLD
		var key_add := Vector2i(cx, cy)
		if not _ore_cell_set.has(key_add):
			_ore_cell_set[key_add] = true
			ore_cells.append(key_add)
		if ore_type[idx] == ORE_GEMS and not _gem_cell_set.has(key_add):
			_gem_cell_set[key_add] = true
			gem_cells.append(key_add)
	_mark_chunk_dirty_for_cell(cx, cy)


func get_ore_type(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return ORE_NONE
	return int(ore_type[cy * width + cx])


func get_ore_value_mult(cx: int, cy: int) -> float:
	return 2.0 if get_ore_type(cx, cy) == ORE_GEMS else 1.0


func get_water_depth(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return int(water_depth[cy * width + cx])


func get_cell_flags(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return int(cell_flags[cy * width + cx])


func is_naval_cell(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var idx: int = cy * width + cx
	if blocked_buildings[idx] > 0:
		return false
	return terrain[idx] == TerrainType.WATER


func is_amphibious_cell(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var idx: int = cy * width + cx
	if blocked_buildings[idx] > 0:
		return false
	return terrain[idx] != TerrainType.CLIFF


func get_bridge_hp(cx: int, cy: int) -> float:
	if not in_bounds(cx, cy):
		return 0.0
	if get_terrain(cx, cy) != TerrainType.BRIDGE:
		return 0.0
	return float(_bridge_hp.get(Vector2i(cx, cy), BRIDGE_MAX_HP))


func damage_bridge_cell(cx: int, cy: int, amount: float) -> bool:
	if not in_bounds(cx, cy) or amount <= 0.0:
		return false
	if get_terrain(cx, cy) != TerrainType.BRIDGE:
		return false
	var key := Vector2i(cx, cy)
	var hp_left: float = float(_bridge_hp.get(key, BRIDGE_MAX_HP)) - amount
	if hp_left <= 0.0:
		_bridge_hp[key] = 0.0
		return destroy_bridge_cell(cx, cy)
	_bridge_hp[key] = hp_left
	return false


func destroy_bridge_cell(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var idx: int = cy * width + cx
	if terrain[idx] != TerrainType.BRIDGE:
		return false
	terrain[idx] = TerrainType.WATER
	_bridge_hp[Vector2i(cx, cy)] = 0.0
	cell_flags[idx] |= FLAG_DESTRUCTIBLE_BRIDGE
	water_depth[idx] = maxi(int(water_depth[idx]), 1)
	_update_cell_buildability(cx, cy)
	astar.set_point_solid(Vector2i(cx, cy), true)
	_mark_chunk_dirty_for_cell(cx, cy)
	bridge_state_changed.emit(Vector2i(cx, cy), false)
	return true


func repair_bridge_cell(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var idx: int = cy * width + cx
	if terrain[idx] != TerrainType.WATER:
		return false
	if (int(cell_flags[idx]) & FLAG_DESTRUCTIBLE_BRIDGE) == 0:
		return false
	terrain[idx] = TerrainType.BRIDGE
	_bridge_hp[Vector2i(cx, cy)] = BRIDGE_MAX_HP
	_update_cell_buildability(cx, cy)
	astar.set_point_solid(Vector2i(cx, cy), blocked_buildings[idx] > 0)
	_mark_chunk_dirty_for_cell(cx, cy)
	bridge_state_changed.emit(Vector2i(cx, cy), true)
	return true


func is_collapsed_bridge_cell(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var idx: int = cy * width + cx
	return terrain[idx] == TerrainType.WATER and (int(cell_flags[idx]) & FLAG_DESTRUCTIBLE_BRIDGE) != 0


func has_adjacent_collapsed_bridge(cx: int, cy: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			if is_collapsed_bridge_cell(cx + dx, cy + dy):
				return true
	return false


func repair_bridge_span(cx: int, cy: int, max_cells: int = 32) -> int:
	if not is_collapsed_bridge_cell(cx, cy):
		return 0
	var repaired: int = 0
	var queue: Array[Vector2i] = [Vector2i(cx, cy)]
	var visited: Dictionary = {Vector2i(cx, cy): true}
	var head: int = 0
	while head < queue.size() and repaired < max_cells:
		var cur: Vector2i = queue[head]
		head += 1
		if not repair_bridge_cell(cur.x, cur.y):
			continue
		repaired += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + d
			if visited.has(nxt):
				continue
			if is_collapsed_bridge_cell(nxt.x, nxt.y):
				visited[nxt] = true
				queue.append(nxt)
	return repaired


func export_v2_blob() -> PackedByteArray:
	return WorldMapV2.pack_layers(
		width, height, terrain, elevation, ore_amount, ore_type, water_depth, cell_flags
	)


func load_v2_blob(blob: PackedByteArray) -> bool:
	var data: Dictionary = WorldMapV2.unpack_layers(blob)
	if data.is_empty():
		return false
	width = int(data["width"])
	height = int(data["height"])
	_allocate_layers()
	terrain = data["terrain"]
	elevation = data["elevation"]
	ore_amount = data["ore_amount"]
	ore_type = data["ore_type"]
	water_depth = data["water_depth"]
	cell_flags = data["cell_flags"]
	_recompute_world_derived_layers()
	_rebuild_astar()
	map_loaded.emit(current_map_id, width, height)
	return true


func get_world_map_v2_summary() -> Dictionary:
	return WorldMapV2.compute_summary(width, height, map_biome, terrain, ore_type, water_depth)


func get_shore_mask(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return shore_mask[cy * width + cx]


func get_road_mask(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return road_mask[cy * width + cx]


func get_cliff_edge_mask(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return cliff_edge_mask[cy * width + cx]


func get_variant_seed(cx: int, cy: int) -> int:
	if not in_bounds(cx, cy):
		return 0
	return variant_seed[cy * width + cx]


func is_cell_buildable(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	return buildable_mask[cy * width + cx] == 1


func can_place_building(origin: Vector2i, size: Vector2i) -> bool:
	if size.x <= 0 or size.y <= 0:
		return false
	var ref_elev: int = get_elevation(origin.x, origin.y)
	for dy in range(size.y):
		for dx in range(size.x):
			var tx: int = origin.x + dx
			var ty: int = origin.y + dy
			if not is_cell_buildable(tx, ty):
				return false
			if get_elevation(tx, ty) != ref_elev:
				return false
	return true


func is_water_placement_valid(origin: Vector2i, size: Vector2i, min_depth: int = 2) -> bool:
	if size.x <= 0 or size.y <= 0:
		return false
	for dy in range(size.y):
		for dx in range(size.x):
			var tx: int = origin.x + dx
			var ty: int = origin.y + dy
			if not in_bounds(tx, ty):
				return false
			var idx: int = ty * width + tx
			if blocked_buildings[idx] > 0:
				return false
			if terrain[idx] != TerrainType.WATER:
				return false
			if int(water_depth[idx]) < min_depth:
				return false
	return true


func get_chunk_bounds(chunk_x: int, chunk_y: int) -> Rect2:
	var idx: int = chunk_y * chunks_x + chunk_x
	if idx < 0 or idx >= chunk_bounds.size():
		return Rect2()
	return chunk_bounds[idx]


func get_total_chunks() -> int:
	return chunks_x * chunks_y


func consume_dirty_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key in dirty_chunks.keys():
		out.append(key as Vector2i)
	dirty_chunks.clear()
	return out


func get_elevation_at_world(world_pos: Vector2) -> float:
	var cx: int = clampi(int(round(world_pos.x)), 0, width - 1)
	var cy: int = clampi(int(round(world_pos.y)), 0, height - 1)
	return float(get_elevation(cx, cy))


func can_step_elevation(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not in_bounds_v(from_cell) or not in_bounds_v(to_cell):
		return false
	var z1: int = get_elevation(from_cell.x, from_cell.y)
	var z2: int = get_elevation(to_cell.x, to_cell.y)
	if absi(z1 - z2) <= 1:
		return true
	var t1: int = get_terrain(from_cell.x, from_cell.y)
	var t2: int = get_terrain(to_cell.x, to_cell.y)
	return t1 == TerrainType.RAMP or t2 == TerrainType.RAMP


func has_line_of_sight(from_world: Vector2, to_world: Vector2) -> bool:
	var x0: int = clampi(int(round(from_world.x)), 0, width - 1)
	var y0: int = clampi(int(round(from_world.y)), 0, height - 1)
	var x1: int = clampi(int(round(to_world.x)), 0, width - 1)
	var y1: int = clampi(int(round(to_world.y)), 0, height - 1)
	var max_end_z: int = maxi(get_elevation(x0, y0), get_elevation(x1, y1))
	var dx: int = absi(x1 - x0)
	var dy: int = absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	var cx: int = x0
	var cy: int = y0
	while cx != x1 or cy != y1:
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
		if cx == x1 and cy == y1:
			break
		if get_terrain(cx, cy) == TerrainType.CLIFF and get_elevation(cx, cy) > max_end_z:
			return false
	return true


func is_walkable_cell(cx: int, cy: int) -> bool:
	if not in_bounds(cx, cy):
		return false
	var idx: int = cy * width + cx
	if blocked_buildings[idx] > 0:
		return false
	var t: int = terrain[idx]
	return t != TerrainType.WATER and t != TerrainType.CLIFF


func set_building_footprint(origin: Vector2i, size: Vector2i, blocked: bool) -> void:
	for dy in range(size.y):
		for dx in range(size.x):
			var tx: int = origin.x + dx
			var ty: int = origin.y + dy
			if not in_bounds(tx, ty):
				continue
			var idx: int = ty * width + tx
			if blocked:
				blocked_buildings[idx] += 1
			elif blocked_buildings[idx] > 0:
				blocked_buildings[idx] -= 1
			_update_cell_buildability(tx, ty)
			astar.set_point_solid(Vector2i(tx, ty), not is_walkable_cell(tx, ty))
			_mark_chunk_dirty_for_cell(tx, ty)


func grid_to_iso(world_pos: Vector2, elev_override: float = -1.0) -> Vector2:
	var z: float = elev_override if elev_override >= 0.0 else get_elevation_at_world(world_pos)
	var sx: float = (world_pos.x - world_pos.y) * (TILE_WIDTH * 0.5)
	var sy: float = (world_pos.x + world_pos.y) * (TILE_HEIGHT * 0.5) - z * ELEVATION_STEP_PX
	return Vector2(sx, sy)


func iso_to_grid(iso_pos: Vector2) -> Vector2:
	var half_w: float = TILE_WIDTH * 0.5
	var half_h: float = TILE_HEIGHT * 0.5
	var wx: float = (iso_pos.x / half_w + iso_pos.y / half_h) * 0.5
	var wy: float = (iso_pos.y / half_h - iso_pos.x / half_w) * 0.5
	return Vector2(wx, wy)


func iso_to_grid_accurate(iso_pos: Vector2) -> Vector2:
	# Iteratively refine against local elevation tiers for accurate plateau picking
	for z in range(max_elevation, -1, -1):
		var adjusted := Vector2(iso_pos.x, iso_pos.y + float(z) * ELEVATION_STEP_PX)
		var g: Vector2 = iso_to_grid(adjusted)
		var cx: int = int(round(g.x))
		var cy: int = int(round(g.y))
		if in_bounds(cx, cy) and get_elevation(cx, cy) == z:
			return g
	return iso_to_grid(iso_pos)


func get_world_iso_bounds() -> Rect2:
	var top_p: Vector2 = grid_to_iso(Vector2(0.0, 0.0), float(max_elevation))
	var right_p: Vector2 = grid_to_iso(Vector2(float(width - 1), 0.0), 0.0)
	var bottom_p: Vector2 = grid_to_iso(Vector2(float(width - 1), float(height - 1)), 0.0)
	var left_p: Vector2 = grid_to_iso(Vector2(0.0, float(height - 1)), 0.0)
	var min_x: float = left_p.x - TILE_WIDTH * 0.5
	var max_x: float = right_p.x + TILE_WIDTH * 0.5
	var min_y: float = top_p.y - TILE_HEIGHT * 0.5
	var max_y: float = bottom_p.y + TILE_HEIGHT * 0.5
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


func find_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	var start_cell := Vector2i(
		clampi(int(round(from_world.x)), 0, width - 1),
		clampi(int(round(from_world.y)), 0, height - 1)
	)
	var raw_goal := Vector2i(
		clampi(int(round(to_world.x)), 0, width - 1),
		clampi(int(round(to_world.y)), 0, height - 1)
	)
	var goal_cell: Vector2i = find_nearest_walkable(raw_goal)
	if not is_walkable_cell(start_cell.x, start_cell.y):
		start_cell = find_nearest_walkable(start_cell)
	var id_path: Array[Vector2i] = astar.get_id_path(start_cell, goal_cell)
	var out := PackedVector2Array()
	if id_path.is_empty():
		return out
	out.append(Vector2(float(id_path[0].x), float(id_path[0].y)))
	for i in range(1, id_path.size()):
		var prev_c: Vector2i = id_path[i - 1]
		var next_c: Vector2i = id_path[i]
		# Respect elevation cliffs when walking non-ramp tiles
		if not can_step_elevation(prev_c, next_c):
			break
		out.append(Vector2(float(next_c.x), float(next_c.y)))
	return out


func find_nearest_walkable(origin: Vector2i, max_radius: int = 8) -> Vector2i:
	if is_walkable_cell(origin.x, origin.y):
		return origin
	for r in range(1, max_radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var cx: int = origin.x + dx
				var cy: int = origin.y + dy
				if is_walkable_cell(cx, cy):
					return Vector2i(cx, cy)
	return origin


func _allocate_layers() -> void:
	var total: int = width * height
	terrain.resize(total)
	elevation.resize(total)
	ore_amount.resize(total)
	ore_type.resize(total)
	water_depth.resize(total)
	cell_flags.resize(total)
	blocked_buildings.resize(total)
	shore_mask.resize(total)
	road_mask.resize(total)
	cliff_edge_mask.resize(total)
	variant_seed.resize(total)
	buildable_mask.resize(total)

	terrain.fill(TerrainType.GRASS)
	elevation.fill(0)
	ore_amount.fill(0)
	ore_type.fill(ORE_NONE)
	water_depth.fill(0)
	cell_flags.fill(0)
	blocked_buildings.fill(0)
	shore_mask.fill(0)
	road_mask.fill(0)
	cliff_edge_mask.fill(0)
	buildable_mask.fill(1)
	dirty_chunks.clear()
	ore_cells.clear()
	_ore_cell_set.clear()
	gem_cells.clear()
	_gem_cell_set.clear()
	_bridge_hp.clear()

	chunks_x = int(ceil(float(width) / float(CHUNK_SIZE)))
	chunks_y = int(ceil(float(height) / float(CHUNK_SIZE)))
	for y in range(height):
		for x in range(width):
			var h: int = abs((x * 73 + y * 137 + x * y * 13) % 251)
			variant_seed[y * width + x] = h


func _apply_feature(feat: Dictionary) -> void:
	var op: String = str(feat.get("op", ""))
	var t_name: String = str(feat.get("terrain", "grass"))
	var t_val: int = int(TERRAIN_NAME_MAP.get(t_name, TerrainType.GRASS))
	var elev_val: int = int(feat.get("elevation", -1))
	var only_on: Array = feat.get("only_on", [])

	if op == "rect":
		var rx: int = int(feat.get("x", 0))
		var ry: int = int(feat.get("y", 0))
		var rw: int = int(feat.get("w", 1))
		var rh: int = int(feat.get("h", 1))
		for y in range(ry, ry + rh):
			for x in range(rx, rx + rw):
				_paint_cell(x, y, t_val, elev_val, only_on)
	elif op == "diag_band":
		var dmin: int = int(feat.get("min", 0))
		var dmax: int = int(feat.get("max", 0))
		var axis: String = str(feat.get("axis", "x+y"))
		for y in range(height):
			for x in range(width):
				var v: int = (x - y) if axis == "x-y" else (x + y)
				if v >= dmin and v <= dmax:
					_paint_cell(x, y, t_val, elev_val, only_on)
	elif op == "ellipse":
		var cx: float = float(feat.get("cx", 0))
		var cy: float = float(feat.get("cy", 0))
		var rx_f: float = maxf(0.5, float(feat.get("rx", 2)))
		var ry_f: float = maxf(0.5, float(feat.get("ry", 2)))
		for y in range(height):
			for x in range(width):
				var nx: float = (float(x) - cx) / rx_f
				var ny: float = (float(y) - cy) / ry_f
				if nx * nx + ny * ny <= 1.0:
					_paint_cell(x, y, t_val, elev_val, only_on)
	elif op == "line":
		var pts: Array = feat.get("points", [])
		var keep_bridge: bool = bool(feat.get("keep_bridge", true))
		for i in range(pts.size() - 1):
			var a: Array = pts[i]
			var b: Array = pts[i + 1]
			_paint_manhattan_line(
				Vector2i(int(a[0]), int(a[1])),
				Vector2i(int(b[0]), int(b[1])),
				t_val,
				elev_val,
				keep_bridge
			)
	elif op == "ore_field":
		var ocx: int = int(feat.get("cx", 0))
		var ocy: int = int(feat.get("cy", 0))
		var rad: int = int(feat.get("radius", 3))
		var rich: int = int(feat.get("richness", 900))
		var otype_str: String = str(feat.get("ore_type", "gold")).to_lower()
		var otype_val: int = ORE_GEMS if otype_str == "gems" else ORE_GOLD
		for oy in range(-rad, rad + 1):
			for ox in range(-rad, rad + 1):
				var dist: int = abs(ox) + abs(oy)
				if dist > rad + 1:
					continue
				var tx: int = ocx + ox
				var ty: int = ocy + oy
				if not in_bounds(tx, ty):
					continue
				var cur_t: int = get_terrain(tx, ty)
				if cur_t == TerrainType.GRASS or cur_t == TerrainType.DIRT:
					var falloff: float = clampf(1.0 - float(dist) / float(rad + 2), 0.25, 1.0)
					set_terrain(tx, ty, TerrainType.ORE)
					var o_idx: int = ty * width + tx
					ore_amount[o_idx] = int(round(float(rich) * falloff))
					ore_type[o_idx] = otype_val
	elif op == "dirt_scatter":
		var rng := RandomNumberGenerator.new()
		rng.seed = int(feat.get("seed", 17))
		var count: int = int(feat.get("count", 24))
		var r: int = int(feat.get("radius", 1))
		for _i in range(count):
			var sx: int = rng.randi_range(1, width - 2)
			var sy: int = rng.randi_range(1, height - 2)
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if abs(dx) + abs(dy) <= r and get_terrain(sx + dx, sy + dy) == TerrainType.GRASS:
						terrain[(sy + dy) * width + (sx + dx)] = TerrainType.DIRT
	elif op == "organic_river":
		var pts_r: Array = feat.get("points", [])
		var half_w: float = maxf(1.0, float(feat.get("half_width", 3.0)))
		var freq: float = float(feat.get("wobble_freq", 0.08))
		var amp: float = float(feat.get("wobble_amp", 2.5))
		var r_seed: float = float(feat.get("seed", 42))
		for i in range(pts_r.size() - 1):
			var p0 := Vector2(float(pts_r[i][0]), float(pts_r[i][1]))
			var p1 := Vector2(float(pts_r[i + 1][0]), float(pts_r[i + 1][1]))
			var seg_len: float = maxf(1.0, p0.distance_to(p1))
			var dir_v: Vector2 = (p1 - p0) / seg_len
			var norm_v := Vector2(-dir_v.y, dir_v.x)
			var steps: int = int(ceil(seg_len * 1.5))
			for s_i in range(steps + 1):
				var frac: float = float(s_i) / float(maxi(1, steps))
				var wob: float = sin((frac * seg_len + r_seed) * freq) * amp
				var ctr: Vector2 = p0.lerp(p1, frac) + norm_v * wob
				var ri: int = int(ceil(half_w)) + 1
				for oy in range(-ri, ri + 1):
					for ox in range(-ri, ri + 1):
						if Vector2(float(ox), float(oy)).length() <= half_w:
							_paint_cell(
								int(round(ctr.x)) + ox,
								int(round(ctr.y)) + oy,
								TerrainType.WATER,
								0,
								only_on
							)
	elif op == "cells":
		var items: Array = feat.get("items", [])
		for item in items:
			var arr: Array = item
			if arr.size() >= 3:
				var cx: int = int(arr[0])
				var cy: int = int(arr[1])
				var ct: int = int(TERRAIN_NAME_MAP.get(str(arr[2]), TerrainType.GRASS))
				var cz: int = int(arr[3]) if arr.size() >= 4 else -1
				_paint_cell(cx, cy, ct, cz, [])


func _paint_manhattan_line(
	a: Vector2i, b: Vector2i, t_val: int, elev_val: int, keep_bridge: bool
) -> void:
	var x: int = a.x
	var y: int = a.y
	while x != b.x:
		_paint_road_cell(x, y, t_val, elev_val, keep_bridge)
		x += 1 if b.x > x else -1
	while y != b.y:
		_paint_road_cell(x, y, t_val, elev_val, keep_bridge)
		y += 1 if b.y > y else -1
	_paint_road_cell(b.x, b.y, t_val, elev_val, keep_bridge)


func _paint_road_cell(x: int, y: int, t_val: int, elev_val: int, keep_bridge: bool) -> void:
	if not in_bounds(x, y):
		return
	var cur: int = get_terrain(x, y)
	if cur == TerrainType.WATER or cur == TerrainType.CLIFF:
		return
	if keep_bridge and cur == TerrainType.BRIDGE:
		return
	if cur == TerrainType.RAMP:
		return
	terrain[y * width + x] = t_val
	if elev_val >= 0:
		elevation[y * width + x] = elev_val


func _paint_cell(x: int, y: int, t_val: int, elev_val: int, only_on: Array) -> void:
	if not in_bounds(x, y):
		return
	if not only_on.is_empty():
		var cur_t: int = get_terrain(x, y)
		var matched: bool = false
		for name_filter in only_on:
			if int(TERRAIN_NAME_MAP.get(str(name_filter), -1)) == cur_t:
				matched = true
				break
		if not matched:
			return
	terrain[y * width + x] = t_val
	if elev_val >= 0:
		elevation[y * width + x] = elev_val


func _recompute_world_derived_layers() -> void:
	max_elevation = 0
	for y in range(height):
		for x in range(width):
			var idx: int = y * width + x
			var z: int = elevation[idx]
			if z > max_elevation:
				max_elevation = z
			var t: int = terrain[idx]

			var sm: int = 0
			if t == TerrainType.WATER:
				if _is_land_cell(x, y - 1):
					sm |= DIR_NE
				if _is_land_cell(x + 1, y):
					sm |= DIR_SE
				if _is_land_cell(x, y + 1):
					sm |= DIR_SW
				if _is_land_cell(x - 1, y):
					sm |= DIR_NW
			shore_mask[idx] = sm

			var rm: int = 0
			if t == TerrainType.ROAD or t == TerrainType.BRIDGE:
				if _is_road_like(x, y - 1):
					rm |= DIR_NE
				if _is_road_like(x + 1, y):
					rm |= DIR_SE
				if _is_road_like(x, y + 1):
					rm |= DIR_SW
				if _is_road_like(x - 1, y):
					rm |= DIR_NW
			road_mask[idx] = rm

			var cm: int = 0
			if z > 0:
				if get_elevation(x + 1, y) < z:
					cm |= DIR_SE
				if get_elevation(x, y + 1) < z:
					cm |= DIR_SW
			cliff_edge_mask[idx] = cm

			_update_cell_buildability(x, y)
			if t == TerrainType.BRIDGE:
				cell_flags[idx] |= FLAG_DESTRUCTIBLE_BRIDGE
				_bridge_hp[Vector2i(x, y)] = BRIDGE_MAX_HP
			if t == TerrainType.WATER:
				if sm != 0:
					water_depth[idx] = 1
				else:
					water_depth[idx] = 2
			else:
				water_depth[idx] = 0
			if t == TerrainType.ORE and ore_amount[idx] > 0:
				if ore_type[idx] == ORE_NONE:
					ore_type[idx] = ORE_GOLD
				var ok := Vector2i(x, y)
				if not _ore_cell_set.has(ok):
					_ore_cell_set[ok] = true
					ore_cells.append(ok)
				if ore_type[idx] == ORE_GEMS and not _gem_cell_set.has(ok):
					_gem_cell_set[ok] = true
					gem_cells.append(ok)

	# Promote interior water cells completely surrounded by depth >= 2 to deep water (3)
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var idx_w: int = y * width + x
			if terrain[idx_w] != TerrainType.WATER:
				continue
			if (
				int(water_depth[idx_w]) >= 2
				and int(water_depth[idx_w - 1]) >= 2
				and int(water_depth[idx_w + 1]) >= 2
				and int(water_depth[idx_w - width]) >= 2
				and int(water_depth[idx_w + width]) >= 2
			):
				water_depth[idx_w] = 3
			if int(water_depth[idx_w]) >= 2:
				cell_flags[idx_w] |= FLAG_NAVAL_CLEAR

	_rebuild_chunk_bounds()


func _update_cell_buildability(x: int, y: int) -> void:
	var idx: int = y * width + x
	var t: int = terrain[idx]
	var flat_ok: bool = (t == TerrainType.GRASS or t == TerrainType.DIRT)
	buildable_mask[idx] = 1 if (flat_ok and blocked_buildings[idx] == 0) else 0


func _is_land_cell(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var t: int = terrain[y * width + x]
	return t != TerrainType.WATER


func _is_road_like(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var t: int = terrain[y * width + x]
	return t == TerrainType.ROAD or t == TerrainType.BRIDGE or t == TerrainType.RAMP


func _rebuild_chunk_bounds() -> void:
	chunk_bounds.clear()
	var hw: float = TILE_WIDTH * 0.5
	var hh: float = TILE_HEIGHT * 0.5
	for cy in range(chunks_y):
		for cx in range(chunks_x):
			var x0: int = cx * CHUNK_SIZE
			var y0: int = cy * CHUNK_SIZE
			var x1: int = mini(width - 1, x0 + CHUNK_SIZE - 1)
			var y1: int = mini(height - 1, y0 + CHUNK_SIZE - 1)
			var min_x: float = 1e9
			var max_x: float = -1e9
			var min_y: float = 1e9
			var max_y: float = -1e9
			for ty in range(y0, y1 + 1):
				for tx in range(x0, x1 + 1):
					var p: Vector2 = grid_to_iso(Vector2(float(tx), float(ty)))
					min_x = minf(min_x, p.x - hw)
					max_x = maxf(max_x, p.x + hw)
					min_y = minf(min_y, p.y - hh - 96.0)
					max_y = maxf(max_y, p.y + hh + float(max_elevation) * ELEVATION_STEP_PX)
			chunk_bounds.append(Rect2(min_x, min_y, max_x - min_x, max_y - min_y))


func _mark_chunk_dirty_for_cell(cx: int, cy: int) -> void:
	var chx: int = int(floor(float(cx) / float(CHUNK_SIZE)))
	var chy: int = int(floor(float(cy) / float(CHUNK_SIZE)))
	var key := Vector2i(chx, chy)
	if not dirty_chunks.has(key):
		dirty_chunks[key] = true
		terrain_chunk_dirty.emit(chx, chy)


func _rebuild_astar() -> void:
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2(TILE_WIDTH, TILE_HEIGHT)
	astar.offset = Vector2.ZERO
	astar.cell_shape = AStarGrid2D.CELL_SHAPE_ISOMETRIC_DOWN
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in range(height):
		for x in range(width):
			var cell := Vector2i(x, y)
			var walk: bool = is_walkable_cell(x, y)
			astar.set_point_solid(cell, not walk)
			if walk:
				var tt: int = get_terrain(x, y)
				if tt == TerrainType.ROAD or tt == TerrainType.BRIDGE:
					astar.set_point_weight_scale(cell, 0.85)
				elif tt == TerrainType.RAMP:
					astar.set_point_weight_scale(cell, 1.05)
				else:
					astar.set_point_weight_scale(cell, 1.0)
