class_name SpriteAtlasManager
extends RefCounted
## Stage 16 atlas packing, 2048x2048 ETC2/ASTC page planner, per-biome VRAM
## eviction manager, and optional 16-direction split hull/turret resolver.

const MAX_PAGE_SIZE: int = 2048
const DEFAULT_VRAM_BUDGET_MB: float = 28.0
const ETC2_4BPP_DIVISOR: float = 8.0

var active_biome: String = "temperate"
var vram_budget_mb: float = DEFAULT_VRAM_BUDGET_MB

var _registered_atlases: Dictionary = {}
var _split_vehicles: Dictionary = {}
var _loaded_biomes: Dictionary = {}
var _evicted_count: int = 0
var _raw_vram_bytes: int = 0


func configure_from_meta(meta: Dictionary) -> void:
	_registered_atlases.clear()
	_split_vehicles.clear()
	_raw_vram_bytes = 0

	var terrain_info: Dictionary = meta.get("terrain", {})
	if not terrain_info.is_empty():
		register_atlas("terrain_temperate", "temperate", terrain_info.get("size", [512, 512]), true)
	var ore_info: Dictionary = meta.get("ore", {})
	if not ore_info.is_empty():
		register_atlas("ore_atlas", "shared", ore_info.get("size", [512, 128]), true)
	var bld_info: Dictionary = meta.get("buildings", {})
	if not bld_info.is_empty():
		register_atlas("buildings_atlas", "shared", bld_info.get("size", [1024, 1024]), true)
	var bld6_info: Dictionary = meta.get("buildings_stage6", {})
	if not bld6_info.is_empty():
		register_atlas("buildings_stage6_atlas", "shared", bld6_info.get("size", [1024, 512]), true)
	var exp_info: Dictionary = meta.get("explosion", {})
	if not exp_info.is_empty():
		register_atlas("explosion_atlas", "shared", exp_info.get("size", [512, 512]), true)
	var vehicles_info: Dictionary = meta.get("vehicles", {})
	for style_key in vehicles_info.keys():
		var vdef: Dictionary = vehicles_info[style_key]
		register_atlas("vehicle_" + str(style_key), "shared", vdef.get("size", [1024, 512]), true)
		if bool(vdef.get("split_hull_turret", false)):
			register_split_vehicle(
				str(style_key),
				int(vdef.get("directions", 16)),
				vdef.get("hull_frame_size", [128, 128]),
				vdef.get("turret_frame_size", [128, 128]),
				int(vdef.get("cols", 4))
			)
	var inf_info: Dictionary = meta.get("infantry", {})
	if not inf_info.is_empty():
		register_atlas("infantry_atlas", "shared", inf_info.get("size", [1024, 512]), true)
	var bld4_info: Dictionary = meta.get("buildings_phase4", {})
	if not bld4_info.is_empty():
		register_atlas("buildings_phase4_atlas", "shared", bld4_info.get("size", [1024, 1024]), true)
	var bld5_info: Dictionary = meta.get("buildings_phase5", {})
	if not bld5_info.is_empty():
		register_atlas("buildings_phase5_atlas", "shared", bld5_info.get("size", [768, 512]), true)
	var na_info: Dictionary = meta.get("naval_air", {})
	if not na_info.is_empty():
		register_atlas("naval_air_atlas", "shared", na_info.get("size", [1024, 512]), true)
	var v6_info: Dictionary = meta.get("vehicles_phase6", {})
	if not v6_info.is_empty():
		register_atlas("vehicles_phase6_atlas", "shared", v6_info.get("size", [768, 512]), true)
	var bld7_info: Dictionary = meta.get("buildings_phase7", {})
	if not bld7_info.is_empty():
		register_atlas("buildings_phase7_atlas", "shared", bld7_info.get("size", [768, 512]), true)
	var bld8_info: Dictionary = meta.get("buildings_phase8", {})
	if not bld8_info.is_empty():
		register_atlas("buildings_phase8_atlas", "shared", bld8_info.get("size", [768, 512]), true)


func register_atlas(
	atlas_id: String, biome: String, size_arr: Array, resident: bool = true
) -> void:
	var w: int = maxi(1, int(size_arr[0])) if size_arr.size() >= 1 else 512
	var h: int = maxi(1, int(size_arr[1])) if size_arr.size() >= 2 else 512
	var raw_bytes: int = w * h * 4
	if _registered_atlases.has(atlas_id):
		var old_entry: Dictionary = _registered_atlases[atlas_id]
		if bool(old_entry.get("resident", false)):
			_raw_vram_bytes -= int(old_entry.get("raw_bytes", 0))
	_registered_atlases[atlas_id] = {
		"id": atlas_id,
		"biome": biome,
		"width": w,
		"height": h,
		"raw_bytes": raw_bytes,
		"etc2_bytes": int(ceil(float(raw_bytes) / ETC2_4BPP_DIVISOR)),
		"resident": resident,
		"packed_page_fit": w <= MAX_PAGE_SIZE and h <= MAX_PAGE_SIZE,
	}
	if resident:
		_raw_vram_bytes += raw_bytes
	if biome != "shared":
		_loaded_biomes[biome] = true


func register_split_vehicle(
	style: String,
	directions: int,
	hull_frame_size: Array,
	turret_frame_size: Array,
	cols: int = 4
) -> void:
	var hw: int = maxi(16, int(hull_frame_size[0]))
	var hh: int = maxi(16, int(hull_frame_size[1]))
	var tw: int = maxi(16, int(turret_frame_size[0]))
	var th: int = maxi(16, int(turret_frame_size[1]))
	_split_vehicles[style] = {
		"directions": maxi(8, directions),
		"hull_w": hw,
		"hull_h": hh,
		"turret_w": tw,
		"turret_h": th,
		"cols": maxi(1, cols),
	}


func has_split_turret(style: String) -> bool:
	return _split_vehicles.has(style)


func get_hull_rect(style: String, dir_idx: int) -> Rect2:
	var spec: Dictionary = _split_vehicles.get(style, {})
	if spec.is_empty():
		return Rect2()
	var d_count: int = int(spec["directions"])
	var idx: int = posmod(dir_idx, d_count)
	var cols: int = int(spec["cols"])
	var col: int = idx % cols
	var row: int = int(floor(float(idx) / float(cols)))
	var hw: float = float(spec["hull_w"])
	var hh: float = float(spec["hull_h"])
	return Rect2(float(col) * hw, float(row) * hh, hw, hh)


func get_turret_rect(style: String, dir_idx: int) -> Rect2:
	var spec: Dictionary = _split_vehicles.get(style, {})
	if spec.is_empty():
		return Rect2()
	var d_count: int = int(spec["directions"])
	var idx: int = posmod(dir_idx, d_count)
	var cols: int = int(spec["cols"])
	var col: int = idx % cols
	var row: int = int(floor(float(idx) / float(cols)))
	var tw: float = float(spec["turret_w"])
	var th: float = float(spec["turret_h"])
	return Rect2(float(col) * tw, float(row) * th, tw, th)


func set_active_biome(biome: String) -> int:
	active_biome = biome if not biome.is_empty() else "temperate"
	var evicted: int = evict_unused_biomes()
	for k in _registered_atlases.keys():
		var entry: Dictionary = _registered_atlases[k]
		if str(entry["biome"]) == active_biome and not bool(entry["resident"]):
			entry["resident"] = true
			_raw_vram_bytes += int(entry["raw_bytes"])
	return evicted


func evict_unused_biomes() -> int:
	var count: int = 0
	for k in _registered_atlases.keys():
		var entry: Dictionary = _registered_atlases[k]
		var b: String = str(entry["biome"])
		if b != "shared" and b != active_biome and bool(entry["resident"]):
			entry["resident"] = false
			_raw_vram_bytes -= int(entry["raw_bytes"])
			_evicted_count += 1
			count += 1
	return count


func get_estimated_raw_vram_mb() -> float:
	return float(maxi(0, _raw_vram_bytes)) / (1024.0 * 1024.0)


func get_estimated_etc2_vram_mb() -> float:
	return get_estimated_raw_vram_mb() / ETC2_4BPP_DIVISOR


func is_within_budget() -> bool:
	return get_estimated_raw_vram_mb() <= vram_budget_mb


func get_vram_stats() -> Dictionary:
	var resident_cnt: int = 0
	var total_pages_2048: int = 0
	var total_area: int = 0
	for k in _registered_atlases.keys():
		var entry: Dictionary = _registered_atlases[k]
		if bool(entry["resident"]):
			resident_cnt += 1
			total_area += int(entry["width"]) * int(entry["height"])
	var page_area: int = MAX_PAGE_SIZE * MAX_PAGE_SIZE
	total_pages_2048 = maxi(1, int(ceil(float(total_area) / float(page_area)))) if total_area > 0 else 0
	return {
		"active_biome": active_biome,
		"registered_atlases": _registered_atlases.size(),
		"resident_atlases": resident_cnt,
		"evicted_atlases": _evicted_count,
		"split_turret_styles": _split_vehicles.size(),
		"raw_vram_mb": get_estimated_raw_vram_mb(),
		"etc2_vram_mb": get_estimated_etc2_vram_mb(),
		"budget_mb": vram_budget_mb,
		"within_budget": is_within_budget(),
		"packed_2048_pages_est": total_pages_2048,
	}
