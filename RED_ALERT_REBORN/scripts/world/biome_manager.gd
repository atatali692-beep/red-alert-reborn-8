class_name BiomeManager
extends RefCounted
## Multi-biome terrain tinting, Wang/corner auto-tiling masks, weather presets,
## and dense organic cluster-generated destructible/crushable environmental props.

const BIOMES_JSON_PATH: String = "res://data/biomes/biomes.json"
const MAX_PROPS_PER_MAP: int = 1400
const PROP_CHUNK_SIZE: int = 16

const SUPPORTED_BIOMES: Array[String] = [
	"temperate",
	"desert",
	"snow",
	"urban",
	"archipelago",
]

var active_biome: String = "temperate"
var _biomes: Dictionary = {}
var _props: Array[Dictionary] = []
var _prop_chunks: Dictionary = {}
var _prop_map_id: String = ""
var _next_prop_id: int = 1
var _destroyed_props: int = 0


func _init() -> void:
	_load_defaults()
	load_biomes_json(BIOMES_JSON_PATH)


func load_biomes_json(path: String = BIOMES_JSON_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var bdict: Dictionary = parsed.get("biomes", {})
	if bdict.is_empty():
		return false
	_biomes = bdict
	return true


func normalize_biome_id(raw_biome: String) -> String:
	var key: String = raw_biome.strip_edges().to_lower()
	if _biomes.has(key):
		return key
	if key.find("desert") != -1 or key.find("dune") != -1 or key.find("arid") != -1 or key.find("sand") != -1:
		return "desert"
	if key.find("snow") != -1 or key.find("frost") != -1 or key.find("tundra") != -1 or key.find("ice") != -1:
		return "snow"
	if key.find("urban") != -1 or key.find("city") != -1 or key.find("metro") != -1:
		return "urban"
	if (
		key.find("archipelago") != -1
		or key.find("island") != -1
		or key.find("wetland") != -1
		or key.find("delta") != -1
		or key.find("coastal") != -1
		or key.find("epic") != -1
		or key.find("tropical") != -1
		or key.find("strait") != -1
	):
		return "archipelago"
	return "temperate"


func set_active_biome(raw_biome: String) -> String:
	active_biome = normalize_biome_id(raw_biome)
	return active_biome


func get_biome_ids() -> Array[String]:
	var out: Array[String] = []
	for k in _biomes.keys():
		out.append(str(k))
	return out


func get_active_def() -> Dictionary:
	return _biomes.get(active_biome, _biomes.get("temperate", {}))


func get_terrain_tint(terrain_type: int, is_gems: bool = false) -> Color:
	var tints: Dictionary = get_active_def().get("tints", {})
	var key: String = "grass"
	if terrain_type == WorldManager.TerrainType.DIRT:
		key = "dirt"
	elif terrain_type == WorldManager.TerrainType.ROAD:
		key = "road"
	elif terrain_type == WorldManager.TerrainType.WATER:
		key = "water"
	elif terrain_type == WorldManager.TerrainType.BRIDGE:
		key = "bridge"
	elif terrain_type == WorldManager.TerrainType.CLIFF:
		key = "cliff"
	elif terrain_type == WorldManager.TerrainType.RAMP:
		key = "ramp"
	elif terrain_type == WorldManager.TerrainType.ORE:
		key = "gems" if is_gems else "ore"
	return Color(str(tints.get(key, "#FFFFFF")))


func get_shore_tint() -> Color:
	var tints: Dictionary = get_active_def().get("tints", {})
	return Color(str(tints.get("shore", "#FFFFFF")))


func get_weather_kind() -> String:
	return str(get_active_def().get("weather", "none"))


func get_weather_config() -> Dictionary:
	return get_active_def().get("weather_cfg", {})


func compute_corner_mask(world: WorldManager, cx: int, cy: int, match_terrain: int) -> int:
	if world == null:
		return 0
	var mask: int = 0
	var n_ok: bool = world.get_terrain(cx, cy - 1) == match_terrain
	var e_ok: bool = world.get_terrain(cx + 1, cy) == match_terrain
	var s_ok: bool = world.get_terrain(cx, cy + 1) == match_terrain
	var w_ok: bool = world.get_terrain(cx - 1, cy) == match_terrain
	if n_ok or e_ok or world.get_terrain(cx + 1, cy - 1) == match_terrain:
		mask |= 1
	if s_ok or e_ok or world.get_terrain(cx + 1, cy + 1) == match_terrain:
		mask |= 2
	if s_ok or w_ok or world.get_terrain(cx - 1, cy + 1) == match_terrain:
		mask |= 4
	if n_ok or w_ok or world.get_terrain(cx - 1, cy - 1) == match_terrain:
		mask |= 8
	return mask


func ensure_props_for_world(world: WorldManager) -> void:
	if world == null:
		return
	if _prop_map_id == world.current_map_id and not _props.is_empty():
		return
	generate_props_for_world(world, world.current_map_id.hash())


func generate_props_for_world(world: WorldManager, seed_val: int = 17) -> int:
	_props.clear()
	_prop_chunks.clear()
	_next_prop_id = 1
	_destroyed_props = 0
	if world == null:
		return 0
	_prop_map_id = world.current_map_id
	set_active_biome(world.map_biome)
	var pool: Array = get_active_def().get("props", [])
	if pool.is_empty():
		return 0

	var weighted_pool: Array[Dictionary] = []
	for item in pool:
		var w_cnt: int = maxi(1, int(item.get("weight", 1)))
		for _wi in range(w_cnt):
			weighted_pool.append(item)

	var rng := RandomNumberGenerator.new()
	rng.seed = abs(seed_val) + 17
	var area: int = world.width * world.height
	var target_count: int = mini(MAX_PROPS_PER_MAP, maxi(26, int(area / 32)))
	var used_cells: Dictionary = {}
	var is_big_map: bool = world.width >= 96

	# Phase 1: Natural forest groves / urban prop clusters / coastal palm belts
	var cluster_count: int = mini(58, maxi(3, int(target_count / 18)))
	for _ci in range(cluster_count):
		if _props.size() >= int(target_count * 0.72):
			break
		var gx: int = rng.randi_range(4, world.width - 5)
		var gy: int = rng.randi_range(4, world.height - 5)
		if not _is_prop_cell_valid(world, gx, gy, used_cells, is_big_map):
			continue
		var members: int = rng.randi_range(8, 22)
		var radius_g: int = rng.randi_range(4, 9)
		var dominant: Dictionary = weighted_pool[rng.randi_range(0, weighted_pool.size() - 1)]
		for _mi in range(members):
			if _props.size() >= target_count:
				break
			var ox: int = rng.randi_range(-radius_g, radius_g)
			var oy: int = rng.randi_range(-radius_g, radius_g)
			if ox * ox + oy * oy > radius_g * radius_g + 2:
				continue
			var cx: int = gx + ox
			var cy: int = gy + oy
			if not _is_prop_cell_valid(world, cx, cy, used_cells, is_big_map):
				continue
			var tmpl: Dictionary = dominant if rng.randf() < 0.62 else weighted_pool[rng.randi_range(0, weighted_pool.size() - 1)]
			_spawn_prop_entry(cx, cy, tmpl, rng, used_cells)

	# Phase 2: Scatter grass tufts, lone trees, rocks & urban props across open terrain
	var attempts: int = (target_count - _props.size()) * 6
	for _i in range(attempts):
		if _props.size() >= target_count:
			break
		var cx: int = rng.randi_range(2, world.width - 3)
		var cy: int = rng.randi_range(2, world.height - 3)
		if not _is_prop_cell_valid(world, cx, cy, used_cells, is_big_map):
			continue
		var tmpl: Dictionary = weighted_pool[rng.randi_range(0, weighted_pool.size() - 1)]
		_spawn_prop_entry(cx, cy, tmpl, rng, used_cells)
	return _props.size()


func _is_prop_cell_valid(
	world: WorldManager, cx: int, cy: int, used_cells: Dictionary, protect_focus: bool
) -> bool:
	if cx < 2 or cy < 2 or cx >= world.width - 2 or cy >= world.height - 2:
		return false
	var key := Vector2i(cx, cy)
	if used_cells.has(key):
		return false
	var ter: int = world.get_terrain(cx, cy)
	var allow_dirt: bool = (active_biome == "desert" or active_biome == "urban")
	if ter != WorldManager.TerrainType.GRASS and not (allow_dirt and ter == WorldManager.TerrainType.DIRT):
		return false
	if not world.is_walkable_cell(cx, cy):
		return false
	if world.get_road_mask(cx, cy) != 0 or world.get_shore_mask(cx, cy) != 0:
		return false
	if world.get_ore_amount(cx, cy) > 0:
		return false
	if protect_focus:
		var fc: Vector2 = world.camera_focus_cell
		var dx: float = float(cx) - fc.x
		var dy: float = float(cy) - fc.y
		if dx * dx + dy * dy < 81.0:
			return false
	for sp_c in world.spawn_points:
		var sdx: int = cx - sp_c.x
		var sdy: int = cy - sp_c.y
		if sdx * sdx + sdy * sdy < 100:
			return false
	for nc in world.neutral_cells:
		var ndx: int = cx - nc.x
		var ndy: int = cy - nc.y
		if ndx * ndx + ndy * ndy < 16:
			return false
	return true


func _spawn_prop_entry(
	cx: int, cy: int, tmpl: Dictionary, rng: RandomNumberGenerator, used_cells: Dictionary
) -> void:
	used_cells[Vector2i(cx, cy)] = true
	var pid: int = _next_prop_id
	_next_prop_id += 1
	var jx: float = rng.randf_range(-0.24, 0.24)
	var jy: float = rng.randf_range(-0.24, 0.24)
	var entry := {
		"id": pid,
		"kind": str(tmpl.get("id", "oak_tree")),
		"sprite": str(tmpl.get("sprite", tmpl.get("id", "oak_tree"))),
		"tint": str(tmpl.get("tint", "#FFFFFF")),
		"ground_flora": bool(tmpl.get("ground_flora", false)),
		"pos": Vector2(float(cx) + jx, float(cy) + jy),
		"hp": float(tmpl.get("hp", 60.0)),
		"max_hp": float(tmpl.get("hp", 60.0)),
		"crushable": bool(tmpl.get("crushable", true)),
		"flammable": bool(tmpl.get("flammable", true)),
		"color": Color(str(tmpl.get("color", "#2E6F3A"))),
		"radius": float(tmpl.get("radius", 18.0)),
		"scale": rng.randf_range(0.82, 1.24),
		"flip_h": rng.randf() < 0.5,
		"sway_phase": rng.randf_range(0.0, TAU),
		"alive": true,
		"burning": false,
	}
	_props.append(entry)
	var ck := Vector2i(int(cx / PROP_CHUNK_SIZE), int(cy / PROP_CHUNK_SIZE))
	if not _prop_chunks.has(ck):
		_prop_chunks[ck] = []
	(_prop_chunks[ck] as Array).append(entry)


func query_props_in_bounds(min_cx: int, min_cy: int, max_cx: int, max_cy: int) -> Array:
	if _prop_chunks.is_empty():
		return _props
	var out: Array = []
	var x0: int = int(floor(float(min_cx) / float(PROP_CHUNK_SIZE)))
	var y0: int = int(floor(float(min_cy) / float(PROP_CHUNK_SIZE)))
	var x1: int = int(floor(float(max_cx) / float(PROP_CHUNK_SIZE)))
	var y1: int = int(floor(float(max_cy) / float(PROP_CHUNK_SIZE)))
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var bucket: Variant = _prop_chunks.get(Vector2i(cx, cy), null)
			if bucket != null:
				out.append_array(bucket as Array)
	return out


func get_props() -> Array[Dictionary]:
	return _props


func get_prop_count() -> int:
	var c: int = 0
	for p in _props:
		if bool(p["alive"]):
			c += 1
	return c


func get_destroyed_prop_count() -> int:
	return _destroyed_props


func damage_prop(prop_id: int, amount: float, is_fire: bool = false) -> bool:
	for p in _props:
		if int(p["id"]) != prop_id or not bool(p["alive"]):
			continue
		var mult: float = 1.6 if (is_fire and bool(p["flammable"])) else 1.0
		if is_fire and bool(p["flammable"]):
			p["burning"] = true
		p["hp"] = float(p["hp"]) - amount * mult
		if float(p["hp"]) <= 0.0:
			p["hp"] = 0.0
			p["alive"] = false
			p["burning"] = false
			_destroyed_props += 1
			return true
		return false
	return false


func crush_props_near(world_pos: Vector2, radius: float = 0.75) -> int:
	var crushed: int = 0
	var r2: float = radius * radius
	for p in _props:
		if not bool(p["alive"]) or not bool(p["crushable"]):
			continue
		if world_pos.distance_squared_to(p["pos"]) <= r2:
			p["hp"] = 0.0
			p["alive"] = false
			p["burning"] = false
			_destroyed_props += 1
			crushed += 1
	return crushed


func _load_defaults() -> void:
	_biomes = {
		"temperate": {
			"title": "Temperate Valley",
			"weather": "rain",
			"tints": {"grass": "#F4FAEC", "shore": "#FFFFFF"},
			"weather_cfg": {"color": "#9DD6F5", "alpha": 0.24, "count": 72, "vel": [-65.0, 320.0], "size": 10.0},
			"props": [
				{"id": "oak_tree", "hp": 60, "crushable": true, "flammable": true, "color": "#2E6F3A", "radius": 22.0, "sprite": "oak_tree", "weight": 3},
				{"id": "pine_tree", "hp": 70, "crushable": true, "flammable": true, "color": "#1E5631", "radius": 20.0, "sprite": "pine_tree", "weight": 3},
				{"id": "grass_bush", "hp": 20, "crushable": true, "flammable": true, "color": "#4C8C3A", "radius": 18.0, "sprite": "grass_bush", "ground_flora": true, "weight": 4},
				{"id": "boulder", "hp": 400, "crushable": false, "flammable": false, "color": "#747B80", "radius": 22.0, "sprite": "moss_boulder", "weight": 2},
			],
		}
	}
