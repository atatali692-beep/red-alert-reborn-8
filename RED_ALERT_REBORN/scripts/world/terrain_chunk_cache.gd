class_name TerrainChunkCache
extends RefCounted
## Stage 13 16x16 terrain chunk cache with strict per-frame dirty rebuild budget
## and LRU eviction for low-RAM Android devices (128x128 - 256x256 maps).

const CHUNK_TILES: int = 16
const MAX_REBUILDS_PER_FRAME: int = 2
const DEFAULT_MAX_CACHED_CHUNKS: int = 96

var max_cached_chunks: int = DEFAULT_MAX_CACHED_CHUNKS
var chunks_x: int = 0
var chunks_y: int = 0

var _entries: Dictionary = {}
var _dirty: Dictionary = {}
var _lru_order: Array[Vector2i] = []
var _frame_tick: int = 0
var _rebuilt_this_frame: int = 0
var _total_rebuilds: int = 0
var _evicted_count: int = 0
var _map_key: Vector3i = Vector3i.ZERO


func configure(map_width: int, map_height: int, p_max_cached: int = DEFAULT_MAX_CACHED_CHUNKS) -> void:
	max_cached_chunks = maxi(4, p_max_cached)
	var new_key := Vector3i(map_width, map_height, max_cached_chunks)
	if new_key != _map_key:
		clear()
		_map_key = new_key
	chunks_x = int(ceil(float(maxi(1, map_width)) / float(CHUNK_TILES)))
	chunks_y = int(ceil(float(maxi(1, map_height)) / float(CHUNK_TILES)))


func clear() -> void:
	_entries.clear()
	_dirty.clear()
	_lru_order.clear()
	_rebuilt_this_frame = 0
	_evicted_count = 0


func begin_frame() -> void:
	_frame_tick += 1
	_rebuilt_this_frame = 0


func mark_cell_dirty(cx: int, cy: int) -> void:
	var key := Vector2i(
		int(floor(float(cx) / float(CHUNK_TILES))),
		int(floor(float(cy) / float(CHUNK_TILES)))
	)
	mark_chunk_dirty(key)


func mark_world_chunk_dirty(world_chunk: Vector2i, world_chunk_size: int = 8) -> void:
	var cx: int = world_chunk.x * world_chunk_size
	var cy: int = world_chunk.y * world_chunk_size
	mark_cell_dirty(cx, cy)


func mark_chunk_dirty(key: Vector2i) -> void:
	if key.x < 0 or key.y < 0 or key.x >= chunks_x or key.y >= chunks_y:
		return
	_dirty[key] = true


func get_chunk_bounds(chunk_key: Vector2i, world: WorldManager) -> Rect2:
	var cached: Dictionary = _entries.get(chunk_key, {})
	if not cached.is_empty() and cached.has("bounds"):
		return cached["bounds"]
	var x0: int = chunk_key.x * CHUNK_TILES
	var y0: int = chunk_key.y * CHUNK_TILES
	var x1: int = mini(world.width - 1, x0 + CHUNK_TILES - 1)
	var y1: int = mini(world.height - 1, y0 + CHUNK_TILES - 1)
	var hw: float = WorldManager.TILE_WIDTH * 0.5
	var hh: float = WorldManager.TILE_HEIGHT * 0.5
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_y: float = 1e9
	var max_y: float = -1e9
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			var p: Vector2 = world.grid_to_iso(Vector2(float(tx), float(ty)))
			min_x = minf(min_x, p.x - hw)
			max_x = maxf(max_x, p.x + hw)
			min_y = minf(min_y, p.y - hh - 96.0)
			max_y = maxf(max_y, p.y + hh + float(world.max_elevation) * WorldManager.ELEVATION_STEP_PX)
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


func get_or_build_chunk(
	chunk_key: Vector2i, build_cb: Callable, max_rebuilds: int = MAX_REBUILDS_PER_FRAME
) -> Dictionary:
	var exists: bool = _entries.has(chunk_key)
	var is_dirty: bool = _dirty.has(chunk_key)
	if exists and not is_dirty:
		_touch_lru(chunk_key)
		return _entries[chunk_key]

	if _rebuilt_this_frame < max_rebuilds or not exists:
		if _rebuilt_this_frame < max_rebuilds:
			var built: Dictionary = build_cb.call(chunk_key) if build_cb.is_valid() else {}
			built["last_used"] = _frame_tick
			_entries[chunk_key] = built
			_dirty.erase(chunk_key)
			_touch_lru(chunk_key)
			_rebuilt_this_frame += 1
			_total_rebuilds += 1
			_evict_if_needed()
			return built

	if exists:
		_touch_lru(chunk_key)
		return _entries[chunk_key]
	return {}


func has_cached_chunk(chunk_key: Vector2i) -> bool:
	return _entries.has(chunk_key)


func is_chunk_dirty(chunk_key: Vector2i) -> bool:
	return _dirty.has(chunk_key)


func get_total_chunks() -> int:
	return chunks_x * chunks_y


func get_stats() -> Dictionary:
	return {
		"chunk_tiles": CHUNK_TILES,
		"chunks_x": chunks_x,
		"chunks_y": chunks_y,
		"total_chunks": get_total_chunks(),
		"cached_chunks": _entries.size(),
		"dirty_chunks": _dirty.size(),
		"rebuilt_this_frame": _rebuilt_this_frame,
		"total_rebuilds": _total_rebuilds,
		"evicted_chunks": _evicted_count,
		"max_cached_chunks": max_cached_chunks,
	}


func _touch_lru(key: Vector2i) -> void:
	var idx: int = _lru_order.find(key)
	if idx >= 0:
		_lru_order.remove_at(idx)
	_lru_order.append(key)


func _evict_if_needed() -> void:
	while _entries.size() > max_cached_chunks and not _lru_order.is_empty():
		var oldest: Vector2i = _lru_order.pop_front()
		if _entries.has(oldest):
			_entries.erase(oldest)
			_evicted_count += 1
