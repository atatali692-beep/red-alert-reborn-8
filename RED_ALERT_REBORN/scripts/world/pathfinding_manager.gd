class_name PathfindingManager
extends Node
## Stage 15 multi-domain navigation engine with 6 locomotion domains,
## terrain speed/cost weights, 16x16 abstract HPA* chunk dirty tracking,
## and strict per-tick path request budget queueing for massive maps.

enum Domain {
	INFANTRY,
	VEHICLE,
	NAVAL,
	SUBMERGED,
	AMPHIBIOUS,
	AIR,
}

const NAV_CHUNK_SIZE: int = 16
const DEFAULT_TICK_BUDGET: int = 8
const MAX_TICK_MS: float = 2.0
const MAX_FLOW_CACHE: int = 12

var _world: WorldManager = null
var _chunks_x: int = 0
var _chunks_y: int = 0
var _dirty_nav_chunks: Dictionary = {}
var _chunk_passable: Dictionary = {}
var _land_graph: Dictionary = {}
var _naval_graph: Dictionary = {}
var _flow_cache: Dictionary = {}
var _flow_lru: Array[String] = []
var _pending_requests: Array[Dictionary] = []
var _last_tick_processed: int = 0
var _last_tick_ms: float = 0.0
var _total_invalidations: int = 0
var _flow_cache_hits: int = 0

var _naval_astar: AStarGrid2D = AStarGrid2D.new()
var _amphib_astar: AStarGrid2D = AStarGrid2D.new()


func setup(p_world: WorldManager) -> void:
	_world = p_world
	_pending_requests.clear()
	_dirty_nav_chunks.clear()
	_chunk_passable.clear()
	_land_graph.clear()
	_naval_graph.clear()
	_flow_cache.clear()
	_flow_lru.clear()
	_total_invalidations = 0
	_flow_cache_hits = 0
	if _world == null:
		return
	_chunks_x = int(ceil(float(_world.width) / float(NAV_CHUNK_SIZE)))
	_chunks_y = int(ceil(float(_world.height) / float(NAV_CHUNK_SIZE)))
	_rebuild_domain_grids()
	_recompute_all_chunk_summaries()
	_rebuild_abstract_graph()


func invalidate_cell(cell: Vector2i) -> void:
	if _world == null or not _world.in_bounds_v(cell):
		return
	var chx: int = int(floor(float(cell.x) / float(NAV_CHUNK_SIZE)))
	var chy: int = int(floor(float(cell.y) / float(NAV_CHUNK_SIZE)))
	invalidate_chunk(chx, chy)
	_naval_astar.set_point_solid(cell, not _world.is_naval_cell(cell.x, cell.y))
	_amphib_astar.set_point_solid(cell, not _world.is_amphibious_cell(cell.x, cell.y))


func on_bridge_state_changed(cell: Vector2i, _intact: bool) -> void:
	if _world == null:
		return
	invalidate_cell(cell)
	_recompute_all_chunk_summaries()
	_rebuild_abstract_graph()


func invalidate_chunk(chx: int, chy: int) -> void:
	if chx < 0 or chy < 0 or chx >= _chunks_x or chy >= _chunks_y:
		return
	var key := Vector2i(chx, chy)
	_dirty_nav_chunks[key] = true
	_flow_cache.clear()
	_flow_lru.clear()
	_total_invalidations += 1


func get_dirty_chunk_count() -> int:
	return _dirty_nav_chunks.size()


func get_total_invalidations() -> int:
	return _total_invalidations


func get_pending_request_count() -> int:
	return _pending_requests.size()


func get_last_tick_processed() -> int:
	return _last_tick_processed


func get_chunk_summary(chx: int, chy: int) -> Dictionary:
	return _chunk_passable.get(Vector2i(chx, chy), {})


func get_domain_cost(cx: int, cy: int, domain: Domain) -> float:
	if _world == null or not _world.in_bounds(cx, cy):
		return 999.0
	var t: int = _world.get_terrain(cx, cy)
	if domain == Domain.AIR:
		return 1.0
	if domain == Domain.NAVAL or domain == Domain.SUBMERGED:
		if not _world.is_naval_cell(cx, cy):
			return 999.0
		var depth: int = _world.get_water_depth(cx, cy)
		if domain == Domain.SUBMERGED:
			return 0.9 if depth >= 2 else 1.8
		return 1.0 if depth >= 2 else 1.45
	if domain == Domain.AMPHIBIOUS:
		if t == WorldManager.TerrainType.CLIFF:
			return 999.0
		if t == WorldManager.TerrainType.WATER:
			return 1.2
	elif not _world.is_walkable_cell(cx, cy):
		return 999.0
	if t == WorldManager.TerrainType.ROAD:
		return 0.75
	if t == WorldManager.TerrainType.BRIDGE:
		return 0.85
	if t == WorldManager.TerrainType.RAMP:
		return 1.05
	if t == WorldManager.TerrainType.ORE:
		return 1.15
	if t == WorldManager.TerrainType.DIRT:
		return 1.05
	return 1.0


func find_path(from_world: Vector2, to_world: Vector2, domain: Domain = Domain.VEHICLE) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _world == null:
		return out
	if domain == Domain.AIR:
		out.append(from_world)
		out.append(to_world)
		return out
	if domain == Domain.NAVAL or domain == Domain.SUBMERGED:
		return _find_grid_path(_naval_astar, from_world, to_world, true)
	if domain == Domain.AMPHIBIOUS:
		return _find_grid_path(_amphib_astar, from_world, to_world, false)
	return _world.find_path(from_world, to_world)


func enqueue_path_request(
	unit_id: int,
	from_world: Vector2,
	to_world: Vector2,
	domain: Domain = Domain.VEHICLE,
	callback: Callable = Callable()
) -> void:
	_pending_requests.append({
		"unit_id": unit_id,
		"from": from_world,
		"to": to_world,
		"domain": domain,
		"callback": callback,
	})


func find_abstract_chunk_path(
	from_world: Vector2, to_world: Vector2, domain: Domain = Domain.VEHICLE
) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _world == null:
		return out
	var start_c := Vector2i(
		clampi(int(floor(from_world.x / float(NAV_CHUNK_SIZE))), 0, _chunks_x - 1),
		clampi(int(floor(from_world.y / float(NAV_CHUNK_SIZE))), 0, _chunks_y - 1)
	)
	var goal_c := Vector2i(
		clampi(int(floor(to_world.x / float(NAV_CHUNK_SIZE))), 0, _chunks_x - 1),
		clampi(int(floor(to_world.y / float(NAV_CHUNK_SIZE))), 0, _chunks_y - 1)
	)
	if start_c == goal_c:
		out.append(start_c)
		return out
	var graph: Dictionary = _naval_graph if (domain == Domain.NAVAL or domain == Domain.SUBMERGED) else _land_graph
	var queue: Array[Vector2i] = [start_c]
	var came_from: Dictionary = {start_c: start_c}
	var found: bool = false
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == goal_c:
			found = true
			break
		var nbrs: Array = graph.get(cur, [])
		for n_raw in nbrs:
			var n: Vector2i = n_raw
			if not came_from.has(n):
				came_from[n] = cur
				queue.append(n)
	if not found:
		return out
	var step_c: Vector2i = goal_c
	while step_c != start_c:
		out.push_front(step_c)
		step_c = came_from[step_c]
	out.push_front(start_c)
	return out


func compute_flow_field(
	goal_cell: Vector2i, domain: Domain = Domain.VEHICLE, max_radius: int = 24
) -> Dictionary:
	if _world == null or not _world.in_bounds_v(goal_cell):
		return {}
	var cache_key: String = "%d:%d:%d:%d" % [goal_cell.x, goal_cell.y, int(domain), max_radius]
	if _flow_cache.has(cache_key):
		_flow_cache_hits += 1
		return _flow_cache[cache_key]

	var dist: Dictionary = {goal_cell: 0}
	var queue: Array[Vector2i] = [goal_cell]
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		var cur_d: int = int(dist[cur])
		if cur_d >= max_radius:
			continue
		for d in dirs:
			var nxt: Vector2i = cur + d
			if dist.has(nxt) or not _world.in_bounds_v(nxt):
				continue
			if get_domain_cost(nxt.x, nxt.y, domain) >= 900.0:
				continue
			dist[nxt] = cur_d + 1
			queue.append(nxt)

	var field := {"goal": goal_cell, "domain": int(domain), "dist": dist}
	_flow_cache[cache_key] = field
	_flow_lru.append(cache_key)
	while _flow_lru.size() > MAX_FLOW_CACHE:
		var evict_k: String = _flow_lru.pop_front()
		_flow_cache.erase(evict_k)
	return field


func sample_flow_direction(flow_field: Dictionary, world_pos: Vector2) -> Vector2:
	if flow_field.is_empty():
		return Vector2.ZERO
	var dist_map: Dictionary = flow_field.get("dist", {})
	var cell := Vector2i(int(round(world_pos.x)), int(round(world_pos.y)))
	if not dist_map.has(cell):
		return Vector2.ZERO
	var best_cell: Vector2i = cell
	var best_d: int = int(dist_map[cell])
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var n := Vector2i(cell.x + dx, cell.y + dy)
			if dist_map.has(n) and int(dist_map[n]) < best_d:
				best_d = int(dist_map[n])
				best_cell = n
	if best_cell == cell:
		return Vector2.ZERO
	return (Vector2(float(best_cell.x), float(best_cell.y)) - Vector2(float(cell.x), float(cell.y))).normalized()


func flush_budget(max_requests: int = DEFAULT_TICK_BUDGET) -> int:
	var start_usec: int = Time.get_ticks_usec()
	# Recompute up to 2 dirty abstract HPA* nav chunks per tick
	var rebuilt_chunks: int = 0
	for k in _dirty_nav_chunks.keys():
		if rebuilt_chunks >= 2:
			break
		var ck: Vector2i = k
		_compute_chunk_summary(ck.x, ck.y)
		_dirty_nav_chunks.erase(ck)
		rebuilt_chunks += 1
	if rebuilt_chunks > 0:
		_rebuild_abstract_graph()

	var processed: int = 0
	while not _pending_requests.is_empty() and processed < max_requests:
		var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
		if processed > 0 and elapsed_ms >= MAX_TICK_MS:
			break
		var req: Dictionary = _pending_requests.pop_front()
		var path: PackedVector2Array = find_path(req["from"], req["to"], req["domain"])
		var cb: Callable = req["callback"]
		if cb.is_valid():
			cb.call(int(req["unit_id"]), path)
		processed += 1
	_last_tick_processed = processed
	_last_tick_ms = float(Time.get_ticks_usec() - start_usec) / 1000.0
	return processed


func get_stats() -> Dictionary:
	return {
		"chunks_x": _chunks_x,
		"chunks_y": _chunks_y,
		"dirty_chunks": _dirty_nav_chunks.size(),
		"pending_requests": _pending_requests.size(),
		"last_tick_processed": _last_tick_processed,
		"last_tick_ms": _last_tick_ms,
		"total_invalidations": _total_invalidations,
		"flow_cache_size": _flow_cache.size(),
		"flow_cache_hits": _flow_cache_hits,
		"land_graph_nodes": _land_graph.size(),
		"naval_graph_nodes": _naval_graph.size(),
	}


func _find_grid_path(
	grid: AStarGrid2D, from_world: Vector2, to_world: Vector2, naval_only: bool
) -> PackedVector2Array:
	var start := Vector2i(
		clampi(int(round(from_world.x)), 0, _world.width - 1),
		clampi(int(round(from_world.y)), 0, _world.height - 1)
	)
	var goal := Vector2i(
		clampi(int(round(to_world.x)), 0, _world.width - 1),
		clampi(int(round(to_world.y)), 0, _world.height - 1)
	)
	if naval_only:
		if not _world.is_naval_cell(start.x, start.y):
			return PackedVector2Array()
		if not _world.is_naval_cell(goal.x, goal.y):
			return PackedVector2Array()
	var ids: Array[Vector2i] = grid.get_id_path(start, goal)
	var out := PackedVector2Array()
	for c in ids:
		out.append(Vector2(float(c.x), float(c.y)))
	return out


func _rebuild_domain_grids() -> void:
	for grid in [_naval_astar, _amphib_astar]:
		grid.region = Rect2i(0, 0, _world.width, _world.height)
		grid.cell_size = Vector2(WorldManager.TILE_WIDTH, WorldManager.TILE_HEIGHT)
		grid.offset = Vector2.ZERO
		grid.cell_shape = AStarGrid2D.CELL_SHAPE_ISOMETRIC_DOWN
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.update()

	for y in range(_world.height):
		for x in range(_world.width):
			var c := Vector2i(x, y)
			var nav_ok: bool = _world.is_naval_cell(x, y)
			_naval_astar.set_point_solid(c, not nav_ok)
			if nav_ok:
				_naval_astar.set_point_weight_scale(c, get_domain_cost(x, y, Domain.NAVAL))
			var amp_ok: bool = _world.is_amphibious_cell(x, y)
			_amphib_astar.set_point_solid(c, not amp_ok)
			if amp_ok:
				_amphib_astar.set_point_weight_scale(c, get_domain_cost(x, y, Domain.AMPHIBIOUS))


func _recompute_all_chunk_summaries() -> void:
	_chunk_passable.clear()
	for cy in range(_chunks_y):
		for cx in range(_chunks_x):
			_compute_chunk_summary(cx, cy)


func _compute_chunk_summary(chx: int, chy: int) -> void:
	var x0: int = chx * NAV_CHUNK_SIZE
	var y0: int = chy * NAV_CHUNK_SIZE
	var x1: int = mini(_world.width, x0 + NAV_CHUNK_SIZE)
	var y1: int = mini(_world.height, y0 + NAV_CHUNK_SIZE)
	var land_cnt: int = 0
	var naval_cnt: int = 0
	var road_cnt: int = 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			if _world.is_walkable_cell(x, y):
				land_cnt += 1
				var tt: int = _world.get_terrain(x, y)
				if tt == WorldManager.TerrainType.ROAD or tt == WorldManager.TerrainType.BRIDGE:
					road_cnt += 1
			if _world.is_naval_cell(x, y):
				naval_cnt += 1
	_chunk_passable[Vector2i(chx, chy)] = {
		"land": land_cnt,
		"naval": naval_cnt,
		"road": road_cnt,
	}


func _rebuild_abstract_graph() -> void:
	_land_graph.clear()
	_naval_graph.clear()
	if _world == null:
		return
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cy in range(_chunks_y):
		for cx in range(_chunks_x):
			var c := Vector2i(cx, cy)
			var land_nbrs: Array[Vector2i] = []
			var nav_nbrs: Array[Vector2i] = []
			for d in dirs:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or ny < 0 or nx >= _chunks_x or ny >= _chunks_y:
					continue
				if _chunks_have_border_link(c, Vector2i(nx, ny), false):
					land_nbrs.append(Vector2i(nx, ny))
				if _chunks_have_border_link(c, Vector2i(nx, ny), true):
					nav_nbrs.append(Vector2i(nx, ny))
			_land_graph[c] = land_nbrs
			_naval_graph[c] = nav_nbrs


func _chunks_have_border_link(a: Vector2i, b: Vector2i, naval: bool) -> bool:
	var dx: int = b.x - a.x
	var dy: int = b.y - a.y
	if dx != 0:
		var border_ax: int = (a.x + 1) * NAV_CHUNK_SIZE - 1 if dx > 0 else a.x * NAV_CHUNK_SIZE
		var border_bx: int = border_ax + dx
		if border_ax < 0 or border_ax >= _world.width or border_bx < 0 or border_bx >= _world.width:
			return false
		var y0: int = a.y * NAV_CHUNK_SIZE
		var y1: int = mini(_world.height, y0 + NAV_CHUNK_SIZE)
		for y in range(y0, y1):
			var ok_a: bool = _world.is_naval_cell(border_ax, y) if naval else _world.is_walkable_cell(border_ax, y)
			var ok_b: bool = _world.is_naval_cell(border_bx, y) if naval else _world.is_walkable_cell(border_bx, y)
			if ok_a and ok_b:
				return true
	elif dy != 0:
		var border_ay: int = (a.y + 1) * NAV_CHUNK_SIZE - 1 if dy > 0 else a.y * NAV_CHUNK_SIZE
		var border_by: int = border_ay + dy
		if border_ay < 0 or border_ay >= _world.height or border_by < 0 or border_by >= _world.height:
			return false
		var x0: int = a.x * NAV_CHUNK_SIZE
		var x1: int = mini(_world.width, x0 + NAV_CHUNK_SIZE)
		for x in range(x0, x1):
			var ok_ay: bool = _world.is_naval_cell(x, border_ay) if naval else _world.is_walkable_cell(x, border_ay)
			var ok_by: bool = _world.is_naval_cell(x, border_by) if naval else _world.is_walkable_cell(x, border_by)
			if ok_ay and ok_by:
				return true
	return false
