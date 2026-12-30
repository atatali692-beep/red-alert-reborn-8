class_name FogManager
extends Node
## Stage 9 3-state Fog of War / Shroud tracker backed by a flat PackedByteArray
## with a lazy-synced FORMAT_R8 ImageTexture for single-draw-call GPU shader rendering.

const UNEXPLORED: int = 0
const EXPLORED: int = 1
const VISIBLE: int = 2
const UPDATE_INTERVAL: float = 0.25

const R8_UNEXPLORED: int = 0
const R8_EXPLORED: int = 128
const R8_VISIBLE: int = 255

var enabled: bool = true
var cliff_los_enabled: bool = false
var width: int = 0
var height: int = 0
var texture_upload_count: int = 0
var partial_sync_count: int = 0
var full_sync_count: int = 0

var _world: WorldManager = null
var _cells: PackedByteArray = PackedByteArray()
var _r8_bytes: PackedByteArray = PackedByteArray()
var _faction_cells: Dictionary = {}
var _last_dirty_rect: Rect2i = Rect2i()
var _pending_full_sync: bool = true
var _fog_image: Image = null
var _fog_texture: ImageTexture = null
var _update_timer: float = 0.0
var _dirty: bool = true
var _tex_dirty: bool = true


func setup(map_width: int, map_height: int) -> void:
	width = maxi(1, map_width)
	height = maxi(1, map_height)
	var total: int = width * height
	_cells.resize(total)
	_cells.fill(UNEXPLORED)
	_r8_bytes.resize(total)
	_r8_bytes.fill(R8_UNEXPLORED)
	_faction_cells.clear()
	_last_dirty_rect = Rect2i(0, 0, width, height)
	_pending_full_sync = true
	_fog_image = Image.create_from_data(width, height, false, Image.FORMAT_R8, _r8_bytes)
	_fog_texture = null
	texture_upload_count = 0
	partial_sync_count = 0
	full_sync_count = 0
	_update_timer = 0.0
	_dirty = true
	_tex_dirty = true


func set_world(p_world: WorldManager) -> void:
	_world = p_world


func set_cliff_los(p_enabled: bool) -> void:
	cliff_los_enabled = p_enabled
	_dirty = true
	_tex_dirty = true


func reveal_all() -> void:
	if _cells.is_empty():
		return
	_cells.fill(VISIBLE)
	_pending_full_sync = true
	_dirty = true
	_tex_dirty = true


func toggle_enabled() -> bool:
	enabled = not enabled
	_dirty = true
	_tex_dirty = true
	return enabled


func set_enabled(value: bool) -> void:
	enabled = value
	_dirty = true
	_tex_dirty = true


func consume_dirty() -> bool:
	var was_dirty: bool = _dirty
	_dirty = false
	return was_dirty


func sync_fog_texture() -> bool:
	if _cells.is_empty() or not _tex_dirty:
		return false
	var total: int = _cells.size()
	var use_partial: bool = (
		not _pending_full_sync
		and _fog_image != null
		and _fog_image.get_width() == width
		and _fog_image.get_height() == height
		and _last_dirty_rect.has_area()
		and (_last_dirty_rect.size.x * _last_dirty_rect.size.y) < int(float(total) * 0.60)
	)
	if use_partial:
		var rx0: int = maxi(0, _last_dirty_rect.position.x)
		var ry0: int = maxi(0, _last_dirty_rect.position.y)
		var rx1: int = mini(width - 1, _last_dirty_rect.end.x - 1)
		var ry1: int = mini(height - 1, _last_dirty_rect.end.y - 1)
		for y in range(ry0, ry1 + 1):
			var row_off: int = y * width
			for x in range(rx0, rx1 + 1):
				var idx: int = row_off + x
				var st_p: int = int(_cells[idx])
				_r8_bytes[idx] = R8_VISIBLE if st_p == VISIBLE else (R8_EXPLORED if st_p == EXPLORED else R8_UNEXPLORED)
		partial_sync_count += 1
	else:
		for i in range(total):
			var st: int = int(_cells[i])
			if st == VISIBLE:
				_r8_bytes[i] = R8_VISIBLE
			elif st == EXPLORED:
				_r8_bytes[i] = R8_EXPLORED
			else:
				_r8_bytes[i] = R8_UNEXPLORED
		full_sync_count += 1
		_pending_full_sync = false
		_last_dirty_rect = Rect2i()

	if _fog_image == null or _fog_image.get_width() != width or _fog_image.get_height() == 0 or _fog_image.get_height() != height:
		_fog_image = Image.create_from_data(width, height, false, Image.FORMAT_R8, _r8_bytes)
	else:
		_fog_image.set_data(width, height, false, Image.FORMAT_R8, _r8_bytes)
	if _fog_texture == null:
		_fog_texture = ImageTexture.create_from_image(_fog_image)
	else:
		_fog_texture.update(_fog_image)
	texture_upload_count += 1
	_tex_dirty = false
	return true


func get_fog_texture() -> ImageTexture:
	if _fog_texture == null or _tex_dirty:
		sync_fog_texture()
	return _fog_texture


func get_fog_image() -> Image:
	if _fog_image == null or _tex_dirty:
		sync_fog_texture()
	return _fog_image


func get_r8_bytes() -> PackedByteArray:
	if _tex_dirty:
		sync_fog_texture()
	return _r8_bytes


func get_state(x: int, y: int) -> int:
	if not enabled:
		return VISIBLE
	if x < 0 or y < 0 or x >= width or y >= height:
		return UNEXPLORED
	return int(_cells[y * width + x])


func is_visible_cell(x: int, y: int) -> bool:
	return get_state(x, y) == VISIBLE


func is_explored_cell(x: int, y: int) -> bool:
	return get_state(x, y) >= EXPLORED


func is_visible_world(pos: Vector2) -> bool:
	if not enabled:
		return true
	return is_visible_cell(int(round(pos.x)), int(round(pos.y)))


func is_explored_world(pos: Vector2) -> bool:
	if not enabled:
		return true
	return is_explored_cell(int(round(pos.x)), int(round(pos.y)))


func step(
	dt: float,
	units: UnitManager,
	buildings: BuildingManager,
	player_faction: String
) -> void:
	if not enabled or _cells.is_empty():
		return
	_update_timer -= dt
	if _update_timer > 0.0:
		return
	_update_timer = UPDATE_INTERVAL
	update_vision(units, buildings, player_faction, true)


func update_vision(
	units: UnitManager,
	buildings: BuildingManager,
	player_faction: String,
	force: bool = false
) -> void:
	if not enabled or _cells.is_empty():
		return
	if not force and _update_timer > 0.0:
		return
	_update_timer = UPDATE_INTERVAL

	# Demote currently visible cells back to explored (shroud stays lifted)
	var prev_rect: Rect2i = _last_dirty_rect
	var total: int = _cells.size()
	for i in range(total):
		if _cells[i] == VISIBLE:
			_cells[i] = EXPLORED

	_last_dirty_rect = Rect2i()
	if buildings != null:
		for b in buildings.get_all_buildings():
			if not b["alive"] or str(b["faction"]) != player_faction:
				continue
			_stamp_circle(b["pos"], float(b.get("sight_range", 6.0)))

	if units != null:
		for u in units.get_all_units():
			if not u["alive"] or str(u["faction"]) != player_faction:
				continue
			var is_air: bool = str(u.get("domain", "ground")) == "air"
			_stamp_circle(u["pos"], float(u.get("sight_range", 6.0)), is_air)

	# Merge previous visible rect so demoted cells are updated during partial R8 sync
	if prev_rect.has_area():
		_last_dirty_rect = prev_rect.merge(_last_dirty_rect) if _last_dirty_rect.has_area() else prev_rect

	_dirty = true
	_tex_dirty = true


func get_last_dirty_rect() -> Rect2i:
	return _last_dirty_rect


func update_faction_vision(
	faction_id: String, units: UnitManager, buildings: BuildingManager
) -> void:
	if width <= 0 or height <= 0:
		return
	var total: int = width * height
	var grid: PackedByteArray = _faction_cells.get(faction_id, PackedByteArray())
	if grid.size() != total:
		grid = PackedByteArray()
		grid.resize(total)
		grid.fill(UNEXPLORED)
	for i in range(total):
		if grid[i] == VISIBLE:
			grid[i] = EXPLORED
	if buildings != null:
		for b in buildings.get_all_buildings():
			if b["alive"] and str(b["faction"]) == faction_id:
				_stamp_circle_into(grid, b["pos"], float(b.get("sight_range", 6.0)))
	if units != null:
		for u in units.get_all_units():
			if u["alive"] and str(u["faction"]) == faction_id:
				var is_air_f: bool = str(u.get("domain", "ground")) == "air"
				_stamp_circle_into(grid, u["pos"], float(u.get("sight_range", 6.0)), is_air_f)
	_faction_cells[faction_id] = grid


func is_visible_to_faction(faction_id: String, world_pos: Vector2) -> bool:
	if not enabled:
		return true
	var grid: PackedByteArray = _faction_cells.get(faction_id, PackedByteArray())
	if grid.is_empty():
		return false
	var cx: int = clampi(int(round(world_pos.x)), 0, width - 1)
	var cy: int = clampi(int(round(world_pos.y)), 0, height - 1)
	return int(grid[cy * width + cx]) == VISIBLE


func count_state(target_state: int) -> int:
	var c: int = 0
	for i in range(_cells.size()):
		if int(_cells[i]) == target_state:
			c += 1
	return c


func _stamp_circle(center: Vector2, radius: float, ignore_cliff_los: bool = false) -> void:
	var stamp_rect: Rect2i = _stamp_circle_into(_cells, center, radius, ignore_cliff_los)
	if stamp_rect.has_area():
		if not _last_dirty_rect.has_area():
			_last_dirty_rect = stamp_rect
		else:
			_last_dirty_rect = _last_dirty_rect.merge(stamp_rect)


func _stamp_circle_into(
	target: PackedByteArray,
	center: Vector2,
	radius: float,
	ignore_cliff_los: bool = false
) -> Rect2i:
	var r: float = maxf(1.0, radius)
	var r2: float = r * r
	var min_x: int = maxi(0, int(floor(center.x - r)))
	var max_x: int = mini(width - 1, int(ceil(center.x + r)))
	var min_y: int = maxi(0, int(floor(center.y - r)))
	var max_y: int = mini(height - 1, int(ceil(center.y + r)))
	for y in range(min_y, max_y + 1):
		var dy: float = float(y) - center.y
		var dy2: float = dy * dy
		var row_off: int = y * width
		for x in range(min_x, max_x + 1):
			var dx: float = float(x) - center.x
			if dx * dx + dy2 <= r2:
				if not ignore_cliff_los and cliff_los_enabled and _world != null and not _world.has_line_of_sight(center, Vector2(float(x), float(y))):
					continue
				target[row_off + x] = VISIBLE
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func export_cells_hex() -> String:
	if _cells.is_empty():
		return ""
	return _cells.hex_encode()


func import_cells_hex(hex_str: String) -> bool:
	if hex_str.is_empty() or _cells.is_empty():
		return false
	var decoded: PackedByteArray = hex_str.hex_decode()
	if decoded.size() != _cells.size():
		return false
	_cells = decoded
	_pending_full_sync = true
	_dirty = true
	_tex_dirty = true
	return true

