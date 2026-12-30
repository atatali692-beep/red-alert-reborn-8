class_name BiomeManager
extends RefCounted
## Stage 17 multi-biome terrain tinting, Wang/corner auto-tiling masks,
## weather presets, and destructible/crushable environmental prop registry.

const BIOMES_JSON_PATH: String = "res://data/biomes/biomes.json"
const MAX_PROPS_PER_MAP: int = 160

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
	var hex_str: String = str(tints.get(key, "#FFFFFF"))
	return Color(hex_str)


func get_shore_tint() -> Color:
	var tints: Dictionary = get_active_def().get("tints", {})
	return Color(str(tints.get("shore", "#FFFFFF")))


func get_weather_kind() -> String:
	return str(get_active_def().get("weather", "none"))


func get_weather_config() -> Dictionary:
	return get_active_def().get("weather_cfg", {})


func compute_corner_mask(world: WorldManager, cx: int, cy: int, match_terrain: int) -> int:
	# 4-bit Wang/corner auto-tile mask (N-E=1, S-E=2, S-W=4, N-W=8)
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
	_next_prop_id = 1
	_destroyed_props = 0
	if world == null:
		return 0
	_prop_map_id = world.current_map_id
	set_active_biome(world.map_biome)
	var pool: Array = get_active_def().get("props", [])
	if pool.is_empty():
		return 0

	var rng := RandomNumberGenerator.new()
	rng.seed = abs(seed_val) + 17
	var target_count: int = mini(MAX_PROPS_PER_MAP, maxi(18, int((world.width * world.height) / 56)))
	var attempts: int = target_count * 6
	var used_cells: Dictionary = {}

	for _i in range(attempts):
		if _props.size() >= target_count:
			break
		var cx: int = rng.randi_range(2, world.width - 3)
		var cy: int = rng.randi_range(2, world.height - 3)
		var key := Vector2i(cx, cy)
		if used_cells.has(key):
			continue
		if world.get_terrain(cx, cy) != WorldManager.TerrainType.GRASS:
			continue
		if not world.is_walkable_cell(cx, cy):
			continue
		# Leave edges of roads and shores breathing room
		if world.get_road_mask(cx, cy) != 0 or world.get_shore_mask(cx, cy) != 0:
			continue
		used_cells[key] = true
		var tmpl: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var pid: int = _next_prop_id
		_next_prop_id += 1
		_props.append({
			"id": pid,
			"kind": str(tmpl.get("id", "oak_tree")),
			"pos": Vector2(float(cx), float(cy)),
			"hp": float(tmpl.get("hp", 60.0)),
			"max_hp": float(tmpl.get("hp", 60.0)),
			"crushable": bool(tmpl.get("crushable", true)),
			"flammable": bool(tmpl.get("flammable", true)),
			"color": Color(str(tmpl.get("color", "#2E6F3A"))),
			"radius": float(tmpl.get("radius", 16.0)),
			"scale": rng.randf_range(0.84, 1.18),
			"alive": true,
			"burning": false,
		})
	return _props.size()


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
			"tints": {
				"grass": "#FFFFFF",
				"dirt": "#FFFFFF",
				"road": "#FFFFFF",
				"water": "#FFFFFF",
				"bridge": "#FFFFFF",
				"cliff": "#FFFFFF",
				"ramp": "#FFFFFF",
				"ore": "#FFFFFF",
				"gems": "#61FFEE",
				"shore": "#FFFFFF",
			},
			"weather_cfg": {"color": "#9DD6F5", "alpha": 0.28, "count": 72, "vel": [-65.0, 320.0], "size": 10.0},
			"props": [{"id": "oak_tree", "hp": 60, "crushable": true, "flammable": true, "color": "#2E6F3A", "radius": 18.0}],
		}
	}
