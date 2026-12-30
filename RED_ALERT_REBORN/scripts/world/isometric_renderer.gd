class_name IsometricRenderer
extends Node2D
## Classic 2:1 dimetric 2D sprite-atlas renderer for RED ALERT REBORN Stage 1.
## Renders baked RGBA PNG atlases (terrain tiles, cliffs, animated water, golden ore,
## buildings, 8-direction tanks & harvester, 8-direction animated infantry, and
## 16-frame fiery explosion animations) with viewport frustum culling.

enum RenderLayer {
	SHADOWS = 0,
	WATER = 1,
	DECALS = 2,
	ENTITIES = 3,
	AIR = 4,
	VFX = 5,
	FOG = 6,
	TACTICAL = 7,
}

enum LodBand {
	FULL = 0,
	MID = 1,
	OVERVIEW = 2,
}

const ATLAS_DIR: String = "res://assets/sprites/"
const META_PATH: String = "res://assets/sprites/atlases_meta.json"
const FOG_SHADER_PATH: String = "res://shaders/fog_of_war.gdshader"

const WATER_SHADER_PATH: String = "res://shaders/water_animated.gdshader"

const LOD_MID_ZOOM: float = 0.55
const LOD_OVERVIEW_ZOOM: float = 0.30
const AIR_ALTITUDE_PX: float = 42.0

var world: WorldManager
var units: UnitManager
var buildings: BuildingManager
var projectiles: ProjectileManager
var effects: EffectManager
var selection: SelectionManager
var resources: ResourceManager
var fog: FogManager
var sim: SimulationManager = null

var show_grid_overlay: bool = false
var fog_shader_enabled: bool = true
var water_shader_enabled: bool = true
var chunk_cache: TerrainChunkCache = TerrainChunkCache.new()
var atlas_mgr: SpriteAtlasManager = SpriteAtlasManager.new()
var biome_mgr: BiomeManager = BiomeManager.new()
var weather_overlay: WeatherOverlay = null
var _synced_biome_map_id: String = ""

var _time: float = 0.0
var _draw_items: Array[Dictionary] = []
var _air_items: Array[Dictionary] = []
var _meta: Dictionary = {}
var _tex_terrain: Texture2D
var _tex_ore: Texture2D
var _tex_buildings: Texture2D
var _tex_buildings_s6: Texture2D
var _tex_buildings_p4: Texture2D
var _tex_buildings_p5: Texture2D
var _tex_buildings_p7: Texture2D
var _tex_buildings_p8: Texture2D
var _tex_explosion: Texture2D
var _tex_vanguard: Texture2D
var _tex_ironclad: Texture2D
var _tex_harvester: Texture2D
var _tex_infantry: Texture2D
var _tex_naval_air: Texture2D
var _tex_vehicles_p6: Texture2D
var _assets_ready: bool = false
var _last_visible_tiles: int = 0
var _last_visible_chunks: int = 0
var _last_total_chunks: int = 0
var _last_drawn_entities: int = 0
var _last_terrain_draw_calls: int = 0
var _current_lod: LodBand = LodBand.FULL
var _fog_mat: ShaderMaterial = null
var _fog_node: Polygon2D = null
var _fog_last_draw_calls: int = 0
var _fog_bounds_key: Vector3i = Vector3i.ZERO
var _water_mat: ShaderMaterial = null
var _water_mesh_node: MeshInstance2D = null
var _water_map_key: Vector2i = Vector2i.ZERO
var _water_dirty: bool = true
var _placement_node: Node2D = null
var _terrain_node: Node2D = null


func _ready() -> void:
	_load_sprite_atlases()
	_init_terrain_layer()
	_init_water_shader_overlay()
	_init_fog_shader_overlay()
	_init_placement_overlay()
	_init_weather_overlay()


func setup(
	p_world: WorldManager,
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_projectiles: ProjectileManager,
	p_effects: EffectManager,
	p_selection: SelectionManager
) -> void:
	world = p_world
	units = p_units
	buildings = p_buildings
	projectiles = p_projectiles
	effects = p_effects
	selection = p_selection
	if not _assets_ready:
		_load_sprite_atlases()


func are_assets_ready() -> bool:
	return _assets_ready


func set_resources(p_resources: ResourceManager) -> void:
	resources = p_resources


func set_fog(p_fog: FogManager) -> void:
	fog = p_fog
	queue_redraw()


func set_simulation(p_sim: SimulationManager) -> void:
	sim = p_sim


func set_grid_overlay(enabled: bool) -> void:
	show_grid_overlay = enabled
	queue_redraw()


func toggle_grid_overlay() -> bool:
	show_grid_overlay = not show_grid_overlay
	queue_redraw()
	return show_grid_overlay


func is_fog_shader_active() -> bool:
	return fog_shader_enabled and _fog_mat != null and _fog_node != null


func is_water_shader_active() -> bool:
	return water_shader_enabled and _water_mat != null and _water_mesh_node != null


func compute_lod_band(zoom_val: float) -> LodBand:
	if zoom_val < LOD_OVERVIEW_ZOOM:
		return LodBand.OVERVIEW
	if zoom_val < LOD_MID_ZOOM:
		return LodBand.MID
	return LodBand.FULL


func get_lod_band() -> LodBand:
	return _current_lod


func get_lod_label() -> String:
	if _current_lod == LodBand.OVERVIEW:
		return "OVERVIEW"
	if _current_lod == LodBand.MID:
		return "MID"
	return "FULL"


func get_render_stats() -> Dictionary:
	var c_stats: Dictionary = chunk_cache.get_stats()
	var v_stats: Dictionary = atlas_mgr.get_vram_stats()
	return {
		"assets_ready": _assets_ready,
		"visible_tiles": _last_visible_tiles,
		"visible_chunks": _last_visible_chunks,
		"total_chunks": _last_total_chunks,
		"drawn_entities": _last_drawn_entities,
		"grid_overlay": show_grid_overlay,
		"fog_shader_active": is_fog_shader_active(),
		"fog_draw_calls": _fog_last_draw_calls,
		"water_shader_active": is_water_shader_active(),
		"lod_band": get_lod_label(),
		"cached_chunks": int(c_stats["cached_chunks"]),
		"evicted_chunks": int(c_stats["evicted_chunks"]),
		"chunk_rebuilds_frame": int(c_stats["rebuilt_this_frame"]),
		"terrain_draw_calls": _last_terrain_draw_calls,
		"render_layers": 8,
		"split_turret_ready": int(v_stats["split_turret_styles"]) > 0,
		"atlas_vram_raw_mb": float(v_stats["raw_vram_mb"]),
		"atlas_vram_etc2_mb": float(v_stats["etc2_vram_mb"]),
		"active_biome": biome_mgr.active_biome,
		"packed_2048_pages_est": int(v_stats["packed_2048_pages_est"]),
		"prop_count": biome_mgr.get_prop_count(),
		"destroyed_props": biome_mgr.get_destroyed_prop_count(),
		"weather_kind": biome_mgr.get_weather_kind(),
		"weather_enabled": weather_overlay != null and weather_overlay.enabled,
	}


func toggle_weather() -> bool:
	if weather_overlay == null:
		return false
	return weather_overlay.toggle_enabled()


func _init_weather_overlay() -> void:
	if weather_overlay != null:
		return
	weather_overlay = WeatherOverlay.new()
	weather_overlay.name = "BiomeWeatherOverlay"
	weather_overlay.z_index = 3
	add_child(weather_overlay)


func _init_terrain_layer() -> void:
	if _terrain_node != null:
		return
	_terrain_node = Node2D.new()
	_terrain_node.name = "IsometricTerrainBaseLayer"
	_terrain_node.z_index = -2
	_terrain_node.draw.connect(_on_terrain_layer_draw)
	add_child(_terrain_node)


func _on_terrain_layer_draw() -> void:
	if _terrain_node == null or world == null or not _assets_ready:
		return
	var cull_rect: Rect2 = _get_world_cull_rect()
	_draw_diamond_ocean_skirt_on(_terrain_node, cull_rect)
	_draw_terrain_on(_terrain_node, cull_rect)


func _init_placement_overlay() -> void:
	if _placement_node != null:
		return
	_placement_node = Node2D.new()
	_placement_node.name = "PlacementGhostOverlay"
	_placement_node.z_index = 2
	_placement_node.draw.connect(_on_placement_overlay_draw)
	add_child(_placement_node)


func _on_placement_overlay_draw() -> void:
	if _placement_node != null:
		_draw_placement_ghost_on(_placement_node)


func _load_sprite_atlases() -> void:
	if FileAccess.file_exists(META_PATH):
		var file: FileAccess = FileAccess.open(META_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_meta = parsed

	_tex_terrain = load(ATLAS_DIR + "terrain_atlas.png") as Texture2D
	_tex_ore = load(ATLAS_DIR + "ore_atlas.png") as Texture2D
	_tex_buildings = load(ATLAS_DIR + "buildings_atlas.png") as Texture2D
	_tex_buildings_s6 = load(ATLAS_DIR + "buildings_stage6_atlas.png") as Texture2D
	if ResourceLoader.exists(ATLAS_DIR + "buildings_phase4_atlas.png"):
		_tex_buildings_p4 = load(ATLAS_DIR + "buildings_phase4_atlas.png") as Texture2D
	if ResourceLoader.exists(ATLAS_DIR + "buildings_phase5_atlas.png"):
		_tex_buildings_p5 = load(ATLAS_DIR + "buildings_phase5_atlas.png") as Texture2D
	if ResourceLoader.exists(ATLAS_DIR + "buildings_phase7_atlas.png"):
		_tex_buildings_p7 = load(ATLAS_DIR + "buildings_phase7_atlas.png") as Texture2D
	if ResourceLoader.exists(ATLAS_DIR + "buildings_phase8_atlas.png"):
		_tex_buildings_p8 = load(ATLAS_DIR + "buildings_phase8_atlas.png") as Texture2D
	_tex_explosion = load(ATLAS_DIR + "explosion_atlas.png") as Texture2D
	_tex_vanguard = load(ATLAS_DIR + "vanguard_tank_atlas.png") as Texture2D
	_tex_ironclad = load(ATLAS_DIR + "ironclad_tank_atlas.png") as Texture2D
	_tex_harvester = load(ATLAS_DIR + "harvester_atlas.png") as Texture2D
	_tex_infantry = load(ATLAS_DIR + "infantry_atlas.png") as Texture2D
	if ResourceLoader.exists(ATLAS_DIR + "naval_air_atlas.png"):
		_tex_naval_air = load(ATLAS_DIR + "naval_air_atlas.png") as Texture2D
	if ResourceLoader.exists(ATLAS_DIR + "vehicles_phase6_atlas.png"):
		_tex_vehicles_p6 = load(ATLAS_DIR + "vehicles_phase6_atlas.png") as Texture2D

	_assets_ready = (
		_tex_terrain != null
		and _tex_ore != null
		and _tex_buildings != null
		and _tex_buildings_s6 != null
		and _tex_explosion != null
		and _tex_vanguard != null
		and _tex_ironclad != null
		and _tex_harvester != null
		and _tex_infantry != null
		and not _meta.is_empty()
	)
	if not _meta.is_empty():
		atlas_mgr.configure_from_meta(_meta)
	if not _assets_ready:
		push_warning("IsometricRenderer: one or more sprite atlases failed to load.")


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if world == null or not _assets_ready:
		return

	var zoom_x: float = 1.0
	var vp: Viewport = get_viewport()
	if vp != null:
		zoom_x = maxf(0.05, vp.get_canvas_transform().get_scale().x)
	_current_lod = compute_lod_band(zoom_x)

	var cull_rect: Rect2 = _get_world_cull_rect()
	_sync_biome_state()
	_sync_water_mesh_overlay()
	if _terrain_node != null:
		_terrain_node.queue_redraw()
	else:
		_draw_diamond_ocean_skirt_on(self, cull_rect)
		_draw_terrain_on(self, cull_rect)
	if _current_lod != LodBand.OVERVIEW:
		_draw_craters(cull_rect)
		if _current_lod == LodBand.FULL:
			_draw_death_decals(cull_rect)
		_draw_environmental_props(cull_rect)
	_draw_order_rings()
	_draw_sorted_entities(cull_rect)
	_draw_tactical_orders()
	_draw_building_rally_lines()
	_draw_air_layer(cull_rect)
	if _current_lod != LodBand.OVERVIEW:
		_draw_projectiles()
		_draw_effects()
	_draw_fog_overlay(cull_rect)
	if _placement_node != null:
		_placement_node.queue_redraw()
	else:
		_draw_placement_ghost()


func _draw_diamond_ocean_skirt_on(canvas: CanvasItem, cull_rect: Rect2) -> void:
	var deep_ocean := Color(0.04, 0.14, 0.25, 1.0)
	var mid_ocean := Color(0.07, 0.22, 0.36, 1.0)
	var foam_rim := Color(0.32, 0.62, 0.78, 0.55)
	canvas.draw_rect(cull_rect.grow(96.0), deep_ocean)
	var w_max: float = float(maxi(1, world.width - 1))
	var h_max: float = float(maxi(1, world.height - 1))
	var top_p: Vector2 = world.grid_to_iso(Vector2(0.0, 0.0), 0.0) + Vector2(0.0, -WorldManager.TILE_HEIGHT * 0.5)
	var right_p: Vector2 = world.grid_to_iso(Vector2(w_max, 0.0), 0.0) + Vector2(WorldManager.TILE_WIDTH * 0.5, 0.0)
	var bottom_p: Vector2 = world.grid_to_iso(Vector2(w_max, h_max), 0.0) + Vector2(0.0, WorldManager.TILE_HEIGHT * 0.5)
	var left_p: Vector2 = world.grid_to_iso(Vector2(0.0, h_max), 0.0) + Vector2(-WorldManager.TILE_WIDTH * 0.5, 0.0)
	var rim := PackedVector2Array([top_p, right_p, bottom_p, left_p, top_p])
	canvas.draw_polyline(rim, mid_ocean, 44.0, false)
	canvas.draw_polyline(rim, foam_rim, 4.0, false)


func _draw_collapsed_bridge_marker(canvas: CanvasItem, center: Vector2, hw: float, hh: float) -> void:
	var piling_col := Color(0.28, 0.25, 0.22, 0.92)
	var rubble_col := Color(0.54, 0.50, 0.44, 0.85)
	var warn_col := Color(0.96, 0.68, 0.18, 0.72)
	var diamond := PackedVector2Array([
		Vector2(center.x, center.y - hh * 0.65),
		Vector2(center.x + hw * 0.65, center.y),
		Vector2(center.x, center.y + hh * 0.65),
		Vector2(center.x - hw * 0.65, center.y),
		Vector2(center.x, center.y - hh * 0.65),
	])
	canvas.draw_polyline(diamond, warn_col, 1.8, false)
	for ox in [-0.28, 0.26]:
		for oy in [-0.18, 0.20]:
			var px: float = center.x + hw * ox
			var py: float = center.y + hh * oy
			canvas.draw_rect(Rect2(px - 3.5, py - 5.0, 7.0, 9.0), piling_col)
			canvas.draw_rect(Rect2(px - 2.5, py - 6.0, 5.0, 3.0), rubble_col)


func _draw_bridge_repair_hut(canvas: CanvasItem, center: Vector2, _hw: float, hh: float) -> void:
	var base := center + Vector2(0.0, -hh * 0.15)
	var body := Rect2(base.x - 8.0, base.y - 11.0, 16.0, 12.0)
	canvas.draw_rect(body, Color(0.88, 0.74, 0.34, 0.96))
	canvas.draw_rect(Rect2(base.x - 9.0, base.y - 14.0, 18.0, 4.0), Color(0.24, 0.28, 0.34, 0.98))
	canvas.draw_rect(Rect2(base.x - 3.0, base.y - 6.0, 6.0, 7.0), Color(0.16, 0.18, 0.22, 0.96))
	canvas.draw_rect(Rect2(base.x - 1.5, base.y - 9.5, 3.0, 2.5), Color(0.12, 0.14, 0.18, 0.95))
	canvas.draw_arc(base + Vector2(0.0, -17.0), 3.6, 0.0, TAU, 10, Color(0.98, 0.80, 0.22, 0.95), 1.8)


func _sync_biome_state() -> void:
	if world == null or _synced_biome_map_id == world.current_map_id:
		return
	_synced_biome_map_id = world.current_map_id
	var b_id: String = biome_mgr.set_active_biome(world.map_biome)
	atlas_mgr.set_active_biome(b_id)
	biome_mgr.ensure_props_for_world(world)
	if weather_overlay != null:
		weather_overlay.apply_weather_config(biome_mgr.get_weather_kind(), biome_mgr.get_weather_config())


func _draw_environmental_props(cull_rect: Rect2) -> void:
	var props: Array[Dictionary] = biome_mgr.get_props()
	if props.is_empty():
		return
	for pr in props:
		if not bool(pr["alive"]):
			continue
		var p_iso: Vector2 = world.grid_to_iso(pr["pos"])
		if not cull_rect.has_point(p_iso):
			continue
		var rad: float = float(pr["radius"]) * float(pr["scale"])
		var col: Color = pr["color"]
		var kind: String = str(pr["kind"])
		# Grounded shadow
		draw_set_transform(p_iso + Vector2(3.0, 4.0), 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, rad * 0.85, Color(0.03, 0.04, 0.05, 0.30))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if kind.find("rock") != -1 or kind.find("boulder") != -1 or kind.find("ruin") != -1:
			draw_circle(p_iso + Vector2(0.0, -rad * 0.35), rad * 0.72, col.darkened(0.18))
			draw_circle(p_iso + Vector2(-rad * 0.16, -rad * 0.45), rad * 0.50, col.lightened(0.12))
		elif kind.find("crate") != -1:
			draw_rect(Rect2(p_iso.x - rad * 0.65, p_iso.y - rad * 0.9, rad * 1.3, rad * 0.9), col)
		else:
			draw_rect(Rect2(p_iso.x - 2.5, p_iso.y - rad * 0.9, 5.0, rad * 0.9), Color(0.32, 0.24, 0.16))
			draw_circle(p_iso + Vector2(0.0, -rad * 1.05), rad * 0.82, col.darkened(0.12))
			draw_circle(p_iso + Vector2(-rad * 0.18, -rad * 1.22), rad * 0.55, col.lightened(0.18))
		if bool(pr.get("burning", false)):
			var fp: float = 0.55 + 0.45 * sin(_time * 16.0)
			draw_circle(p_iso + Vector2(0.0, -rad * 1.15), rad * 0.55 + fp * 3.0, Color(1.0, 0.42, 0.08, 0.52))


func _get_world_cull_rect() -> Rect2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return Rect2(-4096.0, -4096.0, 8192.0, 8192.0)
	var xform: Transform2D = vp.get_canvas_transform().affine_inverse()
	var vp_size: Vector2 = vp.get_visible_rect().size
	var tl: Vector2 = xform * Vector2.ZERO
	var br: Vector2 = xform * vp_size
	var pad: float = 220.0
	return Rect2(tl - Vector2(pad, pad), (br - tl) + Vector2(pad * 2.0, pad * 2.0))


func _draw_terrain_on(canvas: CanvasItem, cull_rect: Rect2) -> void:
	var hw: float = WorldManager.TILE_WIDTH * 0.5
	var hh: float = WorldManager.TILE_HEIGHT * 0.5
	var tiles_meta: Dictionary = _meta.get("terrain", {}).get("tiles", {})
	var water_flip: bool = int(floor(_time * 1.4)) % 2 == 1
	var visible_tiles: int = 0
	var visible_chunks: int = 0
	var total_chunks: int = world.get_total_chunks()

	var r_grass_a: Rect2 = _rect_from_arr(tiles_meta.get("grass_a", [0, 0, 128, 64]))
	var r_grass_b: Rect2 = _rect_from_arr(tiles_meta.get("grass_b", [128, 0, 128, 64]))
	var r_grass_w: Rect2 = _rect_from_arr(tiles_meta.get("grass_wild", [256, 0, 128, 64]))
	var r_dirt_e: Rect2 = _rect_from_arr(tiles_meta.get("dirt_edge", [384, 0, 128, 64]))
	var r_dirt_a: Rect2 = _rect_from_arr(tiles_meta.get("dirt_patch_a", [256, 384, 128, 64]))
	var r_dirt_b: Rect2 = _rect_from_arr(tiles_meta.get("dirt_patch_b", [384, 384, 128, 64]))
	var r_road_ne: Rect2 = _rect_from_arr(tiles_meta.get("road_ne_sw", [0, 64, 128, 64]))
	var r_road_nw: Rect2 = _rect_from_arr(tiles_meta.get("road_nw_se", [128, 64, 128, 64]))
	var r_road_x: Rect2 = _rect_from_arr(tiles_meta.get("road_cross", [256, 64, 128, 64]))
	var r_rc_ne_se: Rect2 = _rect_from_arr(tiles_meta.get("road_curve_ne_se", [0, 320, 128, 64]))
	var r_rc_se_sw: Rect2 = _rect_from_arr(
		tiles_meta.get("road_curve_se_sw", [128, 320, 128, 64])
	)
	var r_rc_sw_nw: Rect2 = _rect_from_arr(
		tiles_meta.get("road_curve_sw_nw", [256, 320, 128, 64])
	)
	var r_rc_nw_ne: Rect2 = _rect_from_arr(
		tiles_meta.get("road_curve_nw_ne", [384, 320, 128, 64])
	)
	var r_ore_g: Rect2 = _rect_from_arr(tiles_meta.get("ore_ground", [384, 64, 128, 64]))
	var r_water_a: Rect2 = _rect_from_arr(tiles_meta.get("water_a", [0, 128, 128, 64]))
	var r_water_b: Rect2 = _rect_from_arr(tiles_meta.get("water_b", [128, 128, 128, 64]))
	var r_bridge_x: Rect2 = _rect_from_arr(tiles_meta.get("bridge_nw_se", [0, 384, 128, 64]))
	var r_bridge_y: Rect2 = _rect_from_arr(tiles_meta.get("bridge_ne_sw", [128, 384, 128, 64]))
	var r_cliff: Rect2 = _rect_from_arr(tiles_meta.get("cliff_rock", [384, 128, 128, 64]))
	var r_cliff_l: Rect2 = _rect_from_arr(tiles_meta.get("cliff_wall_l", [0, 192, 128, 64]))
	var r_cliff_r: Rect2 = _rect_from_arr(tiles_meta.get("cliff_wall_r", [128, 192, 128, 64]))
	var r_shore_ne: Rect2 = _rect_from_arr(tiles_meta.get("shore_ne", [0, 256, 128, 64]))
	var r_shore_se: Rect2 = _rect_from_arr(tiles_meta.get("shore_se", [128, 256, 128, 64]))
	var r_shore_sw: Rect2 = _rect_from_arr(tiles_meta.get("shore_sw", [256, 256, 128, 64]))
	var r_shore_nw: Rect2 = _rect_from_arr(tiles_meta.get("shore_nw", [384, 256, 128, 64]))
	var r_ramp_x: Rect2 = _rect_from_arr(tiles_meta.get("ramp_nw_se", [0, 448, 128, 64]))
	var r_ramp_y: Rect2 = _rect_from_arr(tiles_meta.get("ramp_ne_sw", [128, 448, 128, 64]))
	var r_grid_ok: Rect2 = _rect_from_arr(tiles_meta.get("build_grid_ok", [256, 448, 128, 64]))
	var r_grid_bad: Rect2 = _rect_from_arr(tiles_meta.get("build_grid_bad", [384, 448, 128, 64]))

	chunk_cache.configure(world.width, world.height)
	chunk_cache.begin_frame()
	var dirty_list: Array[Vector2i] = world.consume_dirty_chunks()
	if not dirty_list.is_empty():
		_water_dirty = true
	for d_ch in dirty_list:
		chunk_cache.mark_world_chunk_dirty(d_ch, WorldManager.CHUNK_SIZE)
	var cs: int = TerrainChunkCache.CHUNK_TILES
	total_chunks = chunk_cache.get_total_chunks()
	var terrain_calls: int = 0

	for ch_y in range(chunk_cache.chunks_y):
		for ch_x in range(chunk_cache.chunks_x):
			var c_key := Vector2i(ch_x, ch_y)
			var c_rect: Rect2 = chunk_cache.get_chunk_bounds(c_key, world)
			if not cull_rect.intersects(c_rect):
				continue
			visible_chunks += 1
			terrain_calls += 1
			var cached: Dictionary = chunk_cache.get_or_build_chunk(
				c_key,
				func(k: Vector2i) -> Dictionary:
					return _build_terrain_chunk(k, cs)
			)
			if cached.is_empty():
				continue
			var x0: int = int(cached["x0"])
			var y0: int = int(cached["y0"])
			var x1: int = int(cached["x1"])
			var y1: int = int(cached["y1"])

			for y in range(y0, y1):
				for x in range(x0, x1):
					var z: int = world.get_elevation(x, y)
					var center: Vector2 = world.grid_to_iso(
						Vector2(float(x), float(y)), float(z)
					)
					if not cull_rect.has_point(center):
						continue
					visible_tiles += 1
					var t: int = world.get_terrain(x, y)
					var vseed: int = world.get_variant_seed(x, y)

					# Exposed-only vertical cliff rock skirts (saves overdraw & keeps flat tops crisp)
					if z > 0:
						var cmask: int = world.get_cliff_edge_mask(x, y)
						var drop: float = float(z) * WorldManager.ELEVATION_STEP_PX
						if (cmask & WorldManager.DIR_SW) != 0:
							var left_dst := Rect2(center.x - hw, center.y, hw, hh + drop)
							canvas.draw_texture_rect_region(_tex_terrain, left_dst, r_cliff_l)
						if (cmask & WorldManager.DIR_SE) != 0:
							var right_dst := Rect2(center.x, center.y, hw, hh + drop)
							canvas.draw_texture_rect_region(_tex_terrain, right_dst, r_cliff_r)

					var src_r: Rect2 = r_grass_a
					if t == WorldManager.TerrainType.GRASS:
						var gv: int = vseed % 5
						if gv == 0:
							src_r = r_grass_w
						elif gv <= 2:
							src_r = r_grass_b
						else:
							src_r = r_grass_a
					elif t == WorldManager.TerrainType.DIRT:
						var dv: int = vseed % 3
						if dv == 0:
							src_r = r_dirt_e
						elif dv == 1:
							src_r = r_dirt_a
						else:
							src_r = r_dirt_b
					elif t == WorldManager.TerrainType.ROAD:
						src_r = _pick_road_rect(
							world.get_road_mask(x, y),
							r_road_ne,
							r_road_nw,
							r_road_x,
							r_rc_ne_se,
							r_rc_se_sw,
							r_rc_sw_nw,
							r_rc_nw_ne
						)
					elif t == WorldManager.TerrainType.WATER:
						var phase: bool = ((x + y) % 2 == 0) != water_flip
						src_r = r_water_a if phase else r_water_b
					elif t == WorldManager.TerrainType.BRIDGE:
						var bm: int = world.get_road_mask(x, y)
						var ns_axis: bool = (bm & (WorldManager.DIR_NE | WorldManager.DIR_SW)) != 0
						var ew_axis: bool = (bm & (WorldManager.DIR_NW | WorldManager.DIR_SE)) != 0
						src_r = r_bridge_y if (ns_axis and not ew_axis) else r_bridge_x
					elif t == WorldManager.TerrainType.CLIFF:
						src_r = r_cliff
					elif t == WorldManager.TerrainType.RAMP:
						var near_ns: bool = world.get_elevation(x, y - 1) != z or world.get_elevation(x, y + 1) != z
						src_r = r_ramp_y if near_ns else r_ramp_x
					else:
						src_r = r_ore_g

					var dst := Rect2(center.x - hw, center.y - hh, hw * 2.0, hh * 2.0)
					var tile_tint: Color = biome_mgr.get_terrain_tint(t, false)
					canvas.draw_texture_rect_region(_tex_terrain, dst, src_r, tile_tint)

					# Directional sandy bank & foam shorelines on water cells touching land
					if t == WorldManager.TerrainType.WATER:
						var smask: int = world.get_shore_mask(x, y)
						var shore_tint: Color = biome_mgr.get_shore_tint()
						if (smask & WorldManager.DIR_NE) != 0:
							canvas.draw_texture_rect_region(_tex_terrain, dst, r_shore_ne, shore_tint)
						if (smask & WorldManager.DIR_SE) != 0:
							canvas.draw_texture_rect_region(_tex_terrain, dst, r_shore_se, shore_tint)
						if (smask & WorldManager.DIR_SW) != 0:
							canvas.draw_texture_rect_region(_tex_terrain, dst, r_shore_sw, shore_tint)
						if (smask & WorldManager.DIR_NW) != 0:
							canvas.draw_texture_rect_region(_tex_terrain, dst, r_shore_nw, shore_tint)
						if world.is_collapsed_bridge_cell(x, y):
							_draw_collapsed_bridge_marker(canvas, center, hw, hh)
					elif (
						(t == WorldManager.TerrainType.GRASS or t == WorldManager.TerrainType.DIRT or t == WorldManager.TerrainType.ROAD or t == WorldManager.TerrainType.RAMP)
						and world.has_adjacent_collapsed_bridge(x, y)
					):
						_draw_bridge_repair_hut(canvas, center, hw, hh)
					elif t == WorldManager.TerrainType.ORE:
						var amt: int = world.get_ore_amount(x, y)
						var stage_idx: int = clampi(int(floor(float(amt) / 260.0)), 0, 3)
						var ore_src := Rect2(float(stage_idx * 128), 0.0, 128.0, 128.0)
						var ore_dst := Rect2(center.x - 48.0, center.y - 72.0, 96.0, 96.0)
						var is_gem: bool = world.get_ore_type(x, y) == WorldManager.ORE_GEMS
						var ore_tint: Color = biome_mgr.get_terrain_tint(WorldManager.TerrainType.ORE, is_gem)
						canvas.draw_texture_rect_region(_tex_ore, ore_dst, ore_src, ore_tint)
						if is_gem and _current_lod == LodBand.FULL:
							var gp_val: float = sin(_time * 4.5 + float(x * 7 + y * 13))
							if gp_val > 0.25:
								var gpos := center + Vector2(-8.0, -20.0)
								var gcol := Color(0.76, 0.96, 1.0, clampf(gp_val, 0.35, 0.95))
								canvas.draw_line(gpos + Vector2(-3.5, 0.0), gpos + Vector2(3.5, 0.0), gcol, 1.4)
								canvas.draw_line(gpos + Vector2(0.0, -3.5), gpos + Vector2(0.0, 3.5), gcol, 1.4)

					if show_grid_overlay:
						var g_rect: Rect2 = r_grid_ok if world.is_cell_buildable(x, y) else r_grid_bad
						canvas.draw_texture_rect_region(_tex_terrain, dst, g_rect)

	_last_visible_tiles = visible_tiles
	_last_visible_chunks = visible_chunks
	_last_total_chunks = total_chunks
	_last_terrain_draw_calls = terrain_calls


func _build_terrain_chunk(chunk_key: Vector2i, cs: int) -> Dictionary:
	var x0: int = chunk_key.x * cs
	var y0: int = chunk_key.y * cs
	var x1: int = mini(world.width, x0 + cs)
	var y1: int = mini(world.height, y0 + cs)
	return {
		"x0": x0,
		"y0": y0,
		"x1": x1,
		"y1": y1,
		"bounds": chunk_cache.get_chunk_bounds(chunk_key, world),
	}


func _pick_road_rect(
	rmask: int,
	r_x: Rect2,
	r_y: Rect2,
	r_cross: Rect2,
	rc_ne_se: Rect2,
	rc_se_sw: Rect2,
	rc_sw_nw: Rect2,
	rc_nw_ne: Rect2
) -> Rect2:
	var has_ne: bool = (rmask & WorldManager.DIR_NE) != 0
	var has_se: bool = (rmask & WorldManager.DIR_SE) != 0
	var has_sw: bool = (rmask & WorldManager.DIR_SW) != 0
	var has_nw: bool = (rmask & WorldManager.DIR_NW) != 0
	var count: int = int(has_ne) + int(has_se) + int(has_sw) + int(has_nw)
	var result: Rect2 = r_cross
	if count >= 3:
		result = r_cross
	elif has_ne and has_se:
		result = rc_ne_se
	elif has_se and has_sw:
		result = rc_se_sw
	elif has_sw and has_nw:
		result = rc_sw_nw
	elif has_nw and has_ne:
		result = rc_nw_ne
	elif has_ne or has_sw:
		result = r_y
	elif has_nw or has_se:
		result = r_x
	return result


func _draw_craters(cull_rect: Rect2) -> void:
	if effects == null:
		return
	var r_crater := Rect2(256.0, 192.0, 128.0, 64.0)
	for c in effects.get_craters():
		var p: Vector2 = world.grid_to_iso(c["pos"])
		if not cull_rect.has_point(p):
			continue
		var s: float = float(c["scale"])
		var cw: float = 92.0 * s
		var ch: float = 46.0 * s
		draw_texture_rect_region(
			_tex_terrain, Rect2(p.x - cw * 0.5, p.y - ch * 0.5, cw, ch), r_crater
		)


func _draw_death_decals(cull_rect: Rect2) -> void:
	if effects == null:
		return
	for d in effects.get_death_decals():
		var p: Vector2 = world.grid_to_iso(d["pos"])
		if not cull_rect.has_point(p):
			continue
		var t: float = clampf(float(d["age"]) / maxf(1.0, float(d["lifetime"])), 0.0, 1.0)
		var alpha: float = (1.0 - t * t) * 0.78
		var dir_idx: int = int(d["dir_idx"])
		var row_i: int = 0 if bool(d["is_aegis"]) else 2
		var src_i := Rect2(float(dir_idx * 128), float(row_i * 128), 128.0, 128.0)
		var is_crushed: bool = bool(d["crushed"])
		var sz_w: float = 52.0 if is_crushed else 48.0
		var sz_h: float = 22.0 if is_crushed else 42.0
		var tint := Color(0.55, 0.34, 0.32, alpha) if is_crushed else Color(0.72, 0.70, 0.68, alpha)
		draw_set_transform(p, 1.48, Vector2(1.0, 0.55 if is_crushed else 0.72))
		draw_texture_rect_region(
			_tex_infantry, Rect2(-sz_w * 0.5, -sz_h * 0.5, sz_w, sz_h), src_i, tint
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_order_rings() -> void:
	if effects == null:
		return
	for e in effects.get_effects():
		if not bool(e["active"]) or str(e["kind"]) != "order_ring":
			continue
		var t: float = clampf(float(e["age"]) / float(e["lifetime"]), 0.0, 1.0)
		var p: Vector2 = world.grid_to_iso(e["pos"])
		var col: Color = e["color"]
		col.a = 1.0 - t
		var r: float = lerpf(10.0, 42.0, t)
		draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, col, 2.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tactical_orders() -> void:
	if units == null:
		return
	var col_move := Color(0.28, 0.85, 0.96, 0.72)
	var col_amove := Color(0.98, 0.72, 0.22, 0.78)
	var col_attack := Color(0.96, 0.28, 0.26, 0.85)
	var col_queue := Color(0.55, 0.92, 1.0, 0.50)

	for u in units.get_all_units():
		if not u["alive"] or not u["selected"]:
			continue
		var origin_iso: Vector2 = world.grid_to_iso(u["pos"])
		var state: String = str(u["state"])
		var tail_iso: Vector2 = origin_iso

		if state == "attack":
			var tk: String = str(u["target_kind"])
			var tid: int = int(u["target_id"])
			var t_valid: bool = false
			var t_pos := Vector2.ZERO
			if tk == "unit":
				var tu: Dictionary = units.get_unit(tid)
				if not tu.is_empty() and tu["alive"]:
					t_pos = tu["pos"]
					t_valid = true
			elif tk == "building" and buildings != null:
				var tb: Dictionary = buildings.get_building(tid)
				if not tb.is_empty() and tb["alive"]:
					t_pos = tb["pos"]
					t_valid = true
			if t_valid:
				var tgt_iso: Vector2 = world.grid_to_iso(t_pos)
				draw_line(origin_iso, tgt_iso, col_attack, 1.8)
				draw_circle(tgt_iso, 3.5, col_attack)
				tail_iso = tgt_iso
		elif state == "move" or state == "attack_move":
			var goal_iso: Vector2 = world.grid_to_iso(u["move_goal"])
			var line_col: Color = col_amove if state == "attack_move" else col_move
			draw_line(origin_iso, goal_iso, line_col, 1.6)
			draw_circle(goal_iso, 3.0, line_col)
			tail_iso = goal_iso

		var queued: Array = u.get("queued_orders", [])
		for entry in queued:
			var q_iso: Vector2 = world.grid_to_iso(entry["dest"])
			var q_col: Color = col_amove if str(entry["kind"]) == "attack_move" else col_queue
			draw_line(tail_iso, q_iso, q_col, 1.3)
			draw_circle(q_iso, 2.5, q_col)
			tail_iso = q_iso


func _draw_sorted_entities(cull_rect: Rect2) -> void:
	_draw_items.clear()
	_air_items.clear()
	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog != null and fog.enabled
	if buildings != null:
		for b in buildings.get_all_buildings():
			if b["alive"]:
				var bp: Vector2 = b["pos"]
				var is_enemy: bool = str(b["faction"]) != player_f
				if use_fog and is_enemy and not fog.is_explored_world(bp):
					continue
				if cull_rect.has_point(world.grid_to_iso(bp)):
					_draw_items.append({"depth": bp.x + bp.y, "kind": "building", "data": b})
	if units != null:
		for u in units.get_all_units():
			if not u["alive"] or int(u.get("garrisoned_in", -1)) >= 0 or int(u.get("inside_transport", -1)) >= 0:
				continue
			if units.is_unit_stealthed_from(u, player_f):
				continue
			var up: Vector2 = u["pos"]
			if use_fog and str(u["faction"]) != player_f and not fog.is_visible_world(up):
				continue
			if str(u.get("domain", "ground")) == "air":
				var alt_pad: float = float(u.get("altitude", 0.0)) * AIR_ALTITUDE_PX
				if cull_rect.has_point(world.grid_to_iso(up) + Vector2(0.0, -alt_pad)):
					_air_items.append({"depth": up.x + up.y + float(u.get("altitude", 0.0)) * 0.5, "data": u})
			elif cull_rect.has_point(world.grid_to_iso(up)):
				_draw_items.append({"depth": up.x + up.y, "kind": "unit", "data": u})
	_draw_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))
	_last_drawn_entities = _draw_items.size() + _air_items.size()
	for item in _draw_items:
		if str(item["kind"]) == "building":
			_draw_building(item["data"])
		else:
			_draw_unit(item["data"])


func _draw_air_layer(_cull_rect: Rect2) -> void:
	if _air_items.is_empty():
		return
	_air_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))
	for item in _air_items:
		_draw_air_unit(item["data"])


func _draw_air_unit(u: Dictionary) -> void:
	var vis_pos: Vector2 = u["pos"]
	if sim != null:
		vis_pos = (u.get("prev_pos", vis_pos) as Vector2).lerp(vis_pos, sim.interpolation_alpha)
	var ground_iso: Vector2 = world.grid_to_iso(vis_pos)
	var alt: float = float(u.get("altitude", 0.0))
	var air_p: Vector2 = ground_iso + Vector2(0.0, -alt * AIR_ALTITUDE_PX)
	var team_col: Color = _get_faction_team_color(str(u["faction"]))
	if _current_lod == LodBand.OVERVIEW:
		draw_circle(air_p, 18.0, team_col)
		return
	var flash: bool = float(u["hit_flash"]) > 0.0
	var body_col: Color = Color.WHITE if flash else team_col.lightened(0.22)
	var trim_col: Color = Color(0.14, 0.17, 0.22)
	var ang: float = float(u.get("facing", u["turret_angle"]))
	var fwd := Vector2(cos(ang) - sin(ang), (cos(ang) + sin(ang)) * 0.5).normalized()
	if fwd.length_squared() < 0.01:
		fwd = Vector2(1.0, 0.0)
	var right := Vector2(-fwd.y, fwd.x)
	var mode: String = str(u.get("air_mode", "helicopter"))
	draw_set_transform(ground_iso + Vector2(4.0, 4.0), 0.0, Vector2(1.0, 0.52))
	draw_circle(Vector2.ZERO, maxf(10.0, 22.0 - alt * 2.5), Color(0.02, 0.03, 0.05, clampf(0.36 - alt * 0.06, 0.15, 0.36)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if bool(u["selected"]):
		draw_set_transform(air_p, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 28.0, 0.0, TAU, 24, Color(0.30, 0.94, 0.52, 0.92), 2.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _tex_naval_air != null:
		var u_fac_air: String = str(u.get("faction", ""))
		var gm_air: Node = Services.game_manager(self)
		var base_f_air: String = (
			str(gm_air.call("get_base_faction", u_fac_air))
			if gm_air != null and gm_air.has_method("get_base_faction")
			else u_fac_air
		)
		var is_aegis_air: bool = base_f_air == "aegis_alliance"
		var a_tint := Color(1.55, 1.55, 1.55, 1.0) if flash else (Color(0.88, 0.96, 1.08, 1.0) if is_aegis_air else Color(1.06, 0.88, 0.86, 1.0))
		var hp_air: float = clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.0, 1.0)
		if not flash and hp_air <= 0.35:
			a_tint = a_tint * Color(0.75, 0.65, 0.62, 1.0)
		var flip_air: bool = fwd.x < 0.0
		var tilt_air: float = clampf(fwd.y * 0.14 * (-1.0 if flip_air else 1.0), -0.16, 0.16)
		if mode == "jet":
			_draw_naval_air_sprite(Rect2(0.0, 256.0, 256.0, 256.0), air_p, 92.0 if is_aegis_air else 96.0, flip_air, a_tint, tilt_air)
			if alt > 0.25:
				draw_circle(air_p - fwd * 22.0, 4.5 + 1.5 * sin(_time * 28.0), Color(1.0, 0.60, 0.18, 0.86))
		elif mode == "airship":
			var dir_tint: Color = a_tint * (Color(0.85, 0.95, 1.12, 1.0) if is_aegis_air else Color.WHITE)
			_draw_naval_air_sprite(Rect2(512.0, 256.0, 256.0, 256.0), air_p, 134.0, flip_air, dir_tint, tilt_air * 0.5)
		elif mode == "transport_heli":
			_draw_naval_air_sprite(Rect2(768.0, 256.0, 256.0, 256.0), air_p, 114.0, flip_air, a_tint, tilt_air * 0.55)
			if alt > 0.15:
				var rt_ang: float = _time * 28.0
				var rt_v1 := Vector2(cos(rt_ang), sin(rt_ang) * 0.42) * 24.0
				var rt_v2 := Vector2(-sin(rt_ang), cos(rt_ang) * 0.42) * 24.0
				var h_front: Vector2 = air_p + fwd * 14.0 + Vector2(0.0, -14.0)
				var h_rear: Vector2 = air_p - fwd * 16.0 + Vector2(0.0, -20.0)
				draw_line(h_front - rt_v1, h_front + rt_v1, Color(0.88, 0.92, 0.98, 0.32), 1.8)
				draw_line(h_rear - rt_v2, h_rear + rt_v2, Color(0.88, 0.92, 0.98, 0.30), 1.8)
		else:
			_draw_naval_air_sprite(Rect2(256.0, 256.0, 256.0, 256.0), air_p, 98.0, flip_air, a_tint, tilt_air * 0.65)
			if alt > 0.15:
				var r_ang: float = _time * 28.0
				var r_vec := Vector2(cos(r_ang), sin(r_ang) * 0.45) * 30.0
				var r_vec2 := Vector2(-sin(r_ang), cos(r_ang) * 0.45) * 30.0
				var hub_p: Vector2 = air_p + Vector2(0.0, -10.0)
				draw_line(hub_p - r_vec, hub_p + r_vec, Color(0.88, 0.92, 0.98, 0.42), 2.2)
				draw_line(hub_p - r_vec2, hub_p + r_vec2, Color(0.88, 0.92, 0.98, 0.30), 1.8)
	elif mode == "jet":
		var pts := PackedVector2Array([air_p + fwd * 24.0, air_p - fwd * 8.0 + right * 20.0, air_p - fwd * 17.0 + right * 5.0, air_p - fwd * 17.0 - right * 5.0, air_p - fwd * 8.0 - right * 20.0])
		draw_colored_polygon(pts, body_col)
		draw_polyline(pts + PackedVector2Array([pts[0]]), trim_col, 1.8)
		draw_circle(air_p + fwd * 7.0, 4.2, Color(0.75, 0.94, 1.0, 0.92))
		if alt > 0.25:
			draw_circle(air_p - fwd * 19.0, 4.0 + 1.5 * sin(_time * 28.0), Color(1.0, 0.58, 0.16, 0.85))
	elif mode == "airship":
		var hull_pts := PackedVector2Array([
			air_p + fwd * 30.0,
			air_p + fwd * 12.0 + right * 14.0,
			air_p - fwd * 24.0 + right * 11.0,
			air_p - fwd * 30.0,
			air_p - fwd * 24.0 - right * 11.0,
			air_p + fwd * 12.0 - right * 14.0,
		])
		draw_colored_polygon(hull_pts, body_col.darkened(0.08))
		draw_polyline(hull_pts + PackedVector2Array([hull_pts[0]]), trim_col, 2.2)
		draw_line(air_p - fwd * 18.0, air_p + fwd * 20.0, Color(0.95, 0.82, 0.30, 0.85), 2.5)
	else:
		var heli_pts := PackedVector2Array([air_p + fwd * 19.0, air_p + right * 8.0, air_p - fwd * 21.0 + right * 3.0, air_p - fwd * 21.0 - right * 3.0, air_p - right * 8.0])
		draw_colored_polygon(heli_pts, body_col)
		draw_polyline(heli_pts + PackedVector2Array([heli_pts[0]]), trim_col, 1.8)
		if mode == "transport_heli":
			draw_circle(air_p - fwd * 2.0, 7.0, Color(0.92, 0.78, 0.32, 0.85))
		var r_ang: float = _time * (26.0 if alt > 0.15 else 2.5)
		var r_vec := Vector2(cos(r_ang), sin(r_ang) * 0.5) * 24.0
		var r_vec2 := Vector2(-sin(r_ang), cos(r_ang) * 0.5) * 24.0
		draw_line(air_p - r_vec, air_p + r_vec, Color(0.86, 0.90, 0.96, 0.72), 2.2)
		draw_line(air_p - r_vec2, air_p + r_vec2, Color(0.86, 0.90, 0.96, 0.55), 1.8)
	var hp_r: float = clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.0, 1.0)
	_draw_health_bar(air_p + Vector2(0.0, -28.0), 38.0, hp_r, bool(u["selected"]))
	draw_circle(air_p + Vector2(-23.0, -26.0), 3.4, team_col)
	var rank: int = int(u.get("veterancy", 0))
	if rank > 0:
		_draw_veterancy_badge(air_p + Vector2(23.0, -26.0), rank)
	var max_a: int = int(u.get("max_ammo", 0))
	if max_a > 0:
		var cur_a: int = int(u.get("ammo", 0))
		for ai in range(max_a):
			var pip_c := Color(0.98, 0.84, 0.24, 0.95) if ai < cur_a else Color(0.22, 0.24, 0.28, 0.75)
			draw_circle(air_p + Vector2(-float(max_a - 1) * 4.0 + float(ai) * 8.0, -33.0), 2.6, pip_c)


func _draw_building(b: Dictionary) -> void:
	var p: Vector2 = world.grid_to_iso(b["pos"])
	var fp: Vector2i = b["footprint"]
	if _current_lod == LodBand.OVERVIEW:
		var ov_col: Color = _get_faction_team_color(str(b["faction"]))
		var sz_b: float = float(maxi(fp.x, fp.y)) * 34.0
		var pts := PackedVector2Array([p + Vector2(0.0, -sz_b * 0.55), p + Vector2(sz_b, 0.0), p + Vector2(0.0, sz_b * 0.55), p + Vector2(-sz_b, 0.0)])
		draw_colored_polygon(pts, ov_col)
		return
	var style: String = str(b["visual_style"])
	var flash: bool = float(b["hit_flash"]) > 0.0

	if bool(b["selected"]):
		var ring_w: float = float(fp.x) * 116.0
		var ring_h: float = float(fp.y) * 58.0
		draw_texture_rect_region(
			_tex_terrain,
			Rect2(p.x - ring_w * 0.5, p.y - ring_h * 0.5, ring_w, ring_h),
			Rect2(384.0, 192.0, 128.0, 64.0)
		)
		var sel_pts := PackedVector2Array([
			p + Vector2(0.0, -ring_h * 0.5), p + Vector2(ring_w * 0.5, 0.0),
			p + Vector2(0.0, ring_h * 0.5), p + Vector2(-ring_w * 0.5, 0.0),
			p + Vector2(0.0, -ring_h * 0.5),
		])
		draw_polyline(sel_pts, Color(0.28, 0.94, 1.0, 0.92), 2.4, false)

	var b_map: Dictionary = _meta.get("buildings", {}).get("buildings", {})
	var s6_map: Dictionary = _meta.get("buildings_stage6", {}).get("buildings", {})
	var p4_map: Dictionary = _meta.get("buildings_phase4", {}).get("buildings", {})
	var p5_map: Dictionary = _meta.get("buildings_phase5", {}).get("buildings", {})
	var p7_map: Dictionary = _meta.get("buildings_phase7", {}).get("buildings", {})
	var p8_map: Dictionary = _meta.get("buildings_phase8", {}).get("buildings", {})
	var use_p8: bool = _tex_buildings_p8 != null and not b_map.has(style) and not s6_map.has(style) and not p4_map.has(style) and not p5_map.has(style) and not p7_map.has(style) and p8_map.has(style)
	var use_p7: bool = not use_p8 and _tex_buildings_p7 != null and not b_map.has(style) and not s6_map.has(style) and not p4_map.has(style) and not p5_map.has(style) and p7_map.has(style)
	var use_p5: bool = not use_p8 and not use_p7 and _tex_buildings_p5 != null and not b_map.has(style) and not s6_map.has(style) and not p4_map.has(style) and p5_map.has(style)
	var use_p4: bool = not use_p8 and not use_p7 and not use_p5 and _tex_buildings_p4 != null and not b_map.has(style) and not s6_map.has(style) and p4_map.has(style)
	var use_s6: bool = not use_p8 and not use_p7 and not use_p5 and not use_p4 and not b_map.has(style) and s6_map.has(style)
	var b_tex: Texture2D = _tex_buildings_p8 if use_p8 else (_tex_buildings_p7 if use_p7 else (_tex_buildings_p5 if use_p5 else (_tex_buildings_p4 if use_p4 else (_tex_buildings_s6 if use_s6 else _tex_buildings))))
	var b_entry: Dictionary = p8_map.get(style, {}) if use_p8 else (p7_map.get(style, {}) if use_p7 else (p5_map.get(style, {}) if use_p5 else (p4_map.get(style, {}) if use_p4 else (s6_map.get(style, {}) if use_s6 else b_map.get(
		style, b_map.get("hq_aegis", {})
	)))))
	var src_r: Rect2 = _rect_from_arr(b_entry.get("rect", [0, 0, 448, 416]))
	var anchor_arr: Array = b_entry.get("anchor", [0.5, 0.74])
	var ax: float = float(anchor_arr[0])
	var ay: float = float(anchor_arr[1])

	var scale: float = 0.86
	if use_p8 or use_p7:
		scale = 1.28 if fp.x >= 3 else (0.96 if fp.x >= 2 else 0.60)
	elif use_p5:
		if fp.x >= 2:
			scale = 0.88
		elif style == "sam_battery" or style == "security_gate":
			scale = 0.58
		else:
			scale = 0.54
	elif use_p4:
		if style == "shipyard_naval":
			scale = 0.84
		elif style == "airbase_ops":
			scale = 0.56
		elif fp.x >= 3 and fp.y >= 3:
			scale = 0.76
		elif fp.x >= 3:
			scale = 0.68
		else:
			scale = 0.54
	elif fp.x >= 3:
		scale = 0.88
	elif use_s6:
		scale = 0.70 if fp.x >= 2 else 0.48
	var build_prog: float = clampf(float(b.get("build_progress", 1.0)), 0.0, 1.0)
	var unfold_eased: float = 1.0 - pow(1.0 - build_prog, 3.0)
	var dw: float = src_r.size.x * scale
	var dh: float = src_r.size.y * scale * lerpf(0.22, 1.0, unfold_eased)
	var dst := Rect2(p.x - dw * ax, p.y - dh * ay, dw, dh)

	# Grounded isometric contact/drop shadow (+ RA2 airfield tarmac / shipyard water wake)
	if style == "airbase_ops":
		_draw_airbase_runway(b, p)
	elif style == "shipyard_naval":
		_draw_shipyard_water_base(b, p)
	else:
		draw_set_transform(p + Vector2(6.0, 5.0), 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, float(fp.x) * 44.0, Color(0.03, 0.04, 0.06, 0.30))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Damage state degradation tint at 50% / 25% HP
	var hp_ratio: float = clampf(float(b["hp"]) / maxf(1.0, float(b["max_hp"])), 0.0, 1.0)
	var dmg_state: String = "critical" if hp_ratio <= 0.25 else ("damaged" if hp_ratio <= 0.50 else "intact")
	var tint: Color = Color(1.6, 1.6, 1.6, 1.0) if flash else Color.WHITE
	var role_tint: String = str(b.get("role_tint", ""))
	if not flash and not role_tint.is_empty():
		tint = Color(role_tint)
	if not flash:
		if dmg_state == "critical":
			tint = tint * Color(0.68, 0.58, 0.54, 1.0)
		elif dmg_state == "damaged":
			tint = tint * Color(0.84, 0.80, 0.76, 1.0)
	draw_texture_rect_region(b_tex, dst, src_r, tint)

	# Construction unfold scaffold frame while deploying
	if build_prog < 0.999:
		var sc_col := Color(0.95, 0.82, 0.28, 0.72 * (1.0 - build_prog * 0.5))
		draw_rect(dst, sc_col, false, 2.0)

	# Active radar dish rotation (pauses on low power) and refinery ore-dump pulse
	var anim_phase: float = float(b.get("anim_phase", _time))
	var b_low_pwr: bool = buildings != null and bool(buildings.get_power_balance(str(b["faction"]))["low_power"])
	if bool(b.get("is_radar", false)) and build_prog >= 0.99:
		var spin_ang: float = 0.0 if b_low_pwr else anim_phase * 2.2
		var dish_c: Vector2 = p + Vector2(0.0, -dh * 0.56)
		var arm := Vector2(cos(spin_ang) * 18.0, sin(spin_ang) * 8.0)
		var r_col := Color(0.62, 0.62, 0.62, 0.65) if b_low_pwr else Color(0.32, 0.92, 1.0, 0.90)
		draw_line(dish_c - arm, dish_c + arm, r_col, 2.6)
		draw_circle(dish_c + arm, 3.0, r_col)
	elif bool(b.get("is_refinery", false)) and build_prog >= 0.99:
		var dump_pulse: float = 0.40 + 0.60 * absf(sin(anim_phase * 2.8))
		draw_circle(p + Vector2(float(fp.x) * 10.0, -10.0), 5.5, Color(0.98, 0.78, 0.18, dump_pulse * 0.75))
	elif bool(b.get("is_silo", false)) and build_prog >= 0.99 and resources != null:
		var cap_f: int = resources.get_storage_capacity(str(b["faction"]), buildings)
		var fill_r: float = clampf(float(resources.get_credits(str(b["faction"]))) / maxf(1.0, float(cap_f)), 0.0, 1.0) if cap_f > 0 else 0.0
		var g_col := Color(0.98, 0.34, 0.22, 0.92) if fill_r >= 0.95 else Color(0.96, 0.80, 0.22, 0.90)
		draw_rect(Rect2(p.x - 10.0, p.y - dh * 0.48, 20.0, 4.0), Color(0.08, 0.08, 0.10, 0.85))
		draw_rect(Rect2(p.x - 9.0, p.y - dh * 0.48 + 1.0, 18.0 * fill_r, 2.0), g_col)

	# Damage state visual warning overlays (cracks / fire glow)
	if dmg_state != "intact" and _current_lod == LodBand.FULL:
		var pulse_c: float = 0.55 + 0.45 * sin(_time * 12.0)
		if dmg_state == "critical":
			draw_circle(p + Vector2(-10.0, -dh * 0.34), 11.0 + pulse_c * 4.0, Color(1.0, 0.36, 0.08, 0.42))
			draw_circle(p + Vector2(12.0, -dh * 0.28), 8.0 + pulse_c * 3.0, Color(0.18, 0.14, 0.12, 0.52))
		else:
			draw_circle(p + Vector2(8.0, -dh * 0.32), 7.5, Color(0.16, 0.14, 0.12, 0.40))

	var wid: String = str(b.get("weapon_id", ""))
	if bool(b["selected"]) and not wid.is_empty():
		var w_range: float = 7.4
		var reg: Node = Services.data_registry(self)
		if reg != null:
			var wdef: Dictionary = reg.call("get_weapon", wid)
			if not wdef.is_empty():
				w_range = float(wdef.get("range", 7.4))
		var rad_px: float = w_range * 64.0
		var is_enemy_b: bool = str(b["faction"]) != Services.player_faction(self)
		var ring_col := Color(0.98, 0.44, 0.24, 0.35) if is_enemy_b else Color(0.28, 0.85, 1.0, 0.35)
		draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, rad_px, 0.0, TAU, 40, ring_col, 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if not wid.is_empty() and int(b.get("power_delta", 0)) < 0 and b_low_pwr and ThemeDB.fallback_font != null:
		draw_string(ThemeDB.fallback_font, p + Vector2(-28.0, -dh * 0.82), "LOW PWR", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.72, 0.18, 0.95))

	_draw_health_bar(
		p + Vector2(0.0, -dh * 0.68),
		float(fp.x) * 42.0,
		float(b["hp"]) / float(b["max_hp"]),
		bool(b["selected"])
	)
	var b_team_col: Color = _get_faction_team_color(str(b["faction"]))
	draw_circle(p + Vector2(-float(fp.x) * 21.0 - 7.0, -dh * 0.68 + 2.0), 4.0, b_team_col)
	if bool(b.get("repairing", false)):
		var pulse: float = 0.55 + 0.45 * sin(_time * 8.0)
		var rp: Vector2 = p + Vector2(0.0, -dh * 0.78)
		var w_col := Color(0.98, 0.84, 0.22, pulse)
		draw_line(rp + Vector2(-6.0, 0.0), rp + Vector2(6.0, 0.0), w_col, 2.8)
		draw_line(rp + Vector2(0.0, -6.0), rp + Vector2(0.0, 6.0), w_col, 2.8)
	var g_occ: Array = b.get("garrison_occupants", [])
	if not g_occ.is_empty():
		var pip_w: float = float(g_occ.size()) * 7.0
		var pip_x: float = p.x - pip_w * 0.5 + 3.5
		for gi in range(g_occ.size()):
			draw_circle(Vector2(pip_x + float(gi) * 7.0, p.y - dh * 0.78), 2.8, Color(0.98, 0.86, 0.22, 0.95))
	elif bool(b.get("is_gate", false)):
		var g_col := Color(0.22, 0.88, 0.48, 0.9) if bool(b.get("gate_open", false)) else Color(0.96, 0.52, 0.16, 0.9)
		draw_rect(Rect2(p.x - 14.0, p.y - dh * 0.42, 28.0, 4.0), g_col)


func _draw_airbase_runway(b: Dictionary, p: Vector2) -> void:
	var bp: Vector2 = b["pos"]
	var team_col: Color = _get_faction_team_color(str(b["faction"]))
	var tl: Vector2 = world.grid_to_iso(bp + Vector2(-1.75, -1.15))
	var tr: Vector2 = world.grid_to_iso(bp + Vector2(1.35, -1.15))
	var br: Vector2 = world.grid_to_iso(bp + Vector2(1.35, 1.35))
	var bl: Vector2 = world.grid_to_iso(bp + Vector2(-1.75, 1.35))
	var apron := PackedVector2Array([tl, tr, br, bl])
	draw_colored_polygon(apron, Color(0.19, 0.21, 0.24, 0.92))
	draw_polyline(apron + PackedVector2Array([tl]), Color(0.55, 0.58, 0.62, 0.80), 2.0, false)
	var rw0: Vector2 = world.grid_to_iso(bp + Vector2(-1.72, 0.08))
	var rw1: Vector2 = world.grid_to_iso(bp + Vector2(1.32, 0.08))
	draw_line(rw0, rw1, Color(0.11, 0.12, 0.14, 0.95), 26.0)
	for i in range(6):
		var t0: float = float(i) / 6.0 + 0.03
		var t1: float = t0 + 0.09
		draw_line(rw0.lerp(rw1, t0), rw0.lerp(rw1, t1), Color(0.94, 0.94, 0.92, 0.82), 2.2)
	var pad_offsets: Array[Vector2] = [
		Vector2(-1.15, -0.55), Vector2(0.05, -0.55),
		Vector2(-0.45, 0.72), Vector2(0.75, 0.72),
	]
	for idx in range(pad_offsets.size()):
		var c: Vector2 = world.grid_to_iso(bp + pad_offsets[idx])
		draw_set_transform(c, 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, 24.0, Color(0.14, 0.15, 0.18, 0.75))
		draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 20, Color(0.96, 0.78, 0.18, 0.82), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var beacon_a: float = 0.45 + 0.55 * absf(sin(_time * 4.5 + p.x * 0.02))
	for corner in [tl, tr, br, bl]:
		draw_circle(corner, 3.2, Color(team_col.r, team_col.g, team_col.b, beacon_a))


func _draw_shipyard_water_base(b: Dictionary, p: Vector2) -> void:
	var wave: float = 0.5 + 0.5 * sin(_time * 2.6 + float(b["id"]))
	var team_col: Color = _get_faction_team_color(str(b["faction"]))
	draw_set_transform(p + Vector2(0.0, 6.0), 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, 134.0, Color(0.04, 0.18, 0.28, 0.36))
	draw_arc(Vector2.ZERO, 124.0 + wave * 10.0, 0.0, TAU, 36, Color(0.62, 0.90, 1.0, 0.42), 2.4)
	draw_arc(Vector2.ZERO, 108.0 + (1.0 - wave) * 6.0, 0.0, TAU, 32, Color(team_col.r, team_col.g, team_col.b, 0.34), 1.8)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_unit(u: Dictionary) -> void:
	if int(u.get("garrisoned_in", -1)) >= 0 or int(u.get("inside_transport", -1)) >= 0:
		return
	if units != null and units.is_unit_stealthed_from(u, Services.player_faction(self)):
		return
	var vis_pos: Vector2 = u["pos"]
	if sim != null:
		var prev_p: Vector2 = u.get("prev_pos", vis_pos)
		vis_pos = prev_p.lerp(vis_pos, sim.interpolation_alpha)
	var p: Vector2 = world.grid_to_iso(vis_pos)
	var team_col: Color = _get_faction_team_color(str(u["faction"]))
	var u_cat: String = str(u.get("category", "infantry"))
	if _current_lod == LodBand.OVERVIEW:
		var rad_ov: float = 22.0 if u_cat == "naval" else (20.0 if u_cat == "vehicle" else 13.0)
		draw_circle(p, rad_ov, team_col)
		return
	var selected: bool = bool(u["selected"])
	var flash: bool = float(u["hit_flash"]) > 0.0
	var role_tint_s: String = str(u.get("role_tint", ""))
	var tint: Color = Color(1.55, 1.55, 1.55, 1.0) if flash else (Color(role_tint_s) if not role_tint_s.is_empty() else Color.WHITE)
	if bool(u.get("stealthed", false)):
		tint.a *= 0.58
	var style: String = str(u["visual_style"])
	var render_kind: String = classify_unit_render_kind(u)

	if selected:
		var rw: float = 42.0
		if render_kind == "naval_carrier" or render_kind == "naval_dreadnought":
			rw = 124.0
		elif render_kind == "naval_lander":
			rw = 96.0
		elif u_cat == "naval":
			rw = 108.0
		elif u_cat == "vehicle":
			rw = 96.0
		var rh: float = rw * 0.5
		draw_texture_rect_region(
			_tex_terrain,
			Rect2(p.x - rw * 0.5, p.y - rh * 0.5, rw, rh),
			Rect2(384.0, 192.0, 128.0, 64.0)
		)

	if u_cat == "naval":
		_draw_naval_unit(u, render_kind, p, team_col, selected, flash, tint)
	elif u_cat == "vehicle":
		var tex: Texture2D = _tex_vanguard
		var draw_sz: float = 136.0
		if style == "tank_pact":
			tex = _tex_ironclad
			draw_sz = 148.0
		elif style == "harvester_aegis":
			tex = _tex_harvester
			draw_sz = 152.0

		var hull_ang: float = float(u.get("facing", u["turret_angle"]))
		var t_ang: float = float(u["turret_angle"])
		var recoil_shift: float = float(u["recoil"]) * 4.5
		var r_off := Vector2(cos(t_ang) - sin(t_ang), (cos(t_ang) + sin(t_ang)) * 0.5)
		var shift_vec: Vector2 = -r_off.normalized() * recoil_shift

		# Contact shadow aligned beneath hull footprint
		var s_iso := Vector2(cos(hull_ang) - sin(hull_ang), (cos(hull_ang) + sin(hull_ang)) * 0.5)
		draw_set_transform(p + Vector2(3.0, 5.0), s_iso.angle(), Vector2(1.0, 0.52))
		draw_circle(Vector2.ZERO, draw_sz * 0.25, Color(0.03, 0.04, 0.06, 0.34))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Vehicle damage state tinting
		var v_hp_r: float = clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.0, 1.0)
		var v_tint: Color = tint
		if not flash:
			if v_hp_r <= 0.25:
				v_tint = tint * Color(0.68, 0.58, 0.54, 1.0)
			elif v_hp_r <= 0.50:
				v_tint = tint * Color(0.84, 0.80, 0.76, 1.0)

		var p6_region := _get_phase6_vehicle_region(str(u.get("type_id", "")))
		if _tex_vehicles_p6 != null and p6_region.size.x > 0.0:
			var v6_tid: String = str(u.get("type_id", ""))
			var v6_sz: float = 132.0
			if v6_tid == "aegis_mcv" or v6_tid == "iron_mcv":
				v6_sz = 160.0
			elif v6_tid == "iron_titan_tank":
				v6_sz = 156.0
			elif v6_tid == "aegis_prism_tank":
				v6_sz = 136.0
			elif v6_tid == "aegis_artillery" or v6_tid == "iron_artillery":
				v6_sz = 134.0
			elif v6_tid == "aegis_lynx" or v6_tid == "iron_jackal":
				v6_sz = 114.0
			else:
				v6_sz = 124.0
			var v6_fac: String = str(u.get("faction", ""))
			var gm_v6: Node = Services.game_manager(self)
			var base_f_v6: String = (
				str(gm_v6.call("get_base_faction", v6_fac))
				if gm_v6 != null and gm_v6.has_method("get_base_faction")
				else v6_fac
			)
			var is_aegis_v6: bool = base_f_v6 == "aegis_alliance"
			var v6_tint: Color = v_tint
			if not flash and v6_tid != "aegis_prism_tank" and v6_tid != "iron_titan_tank":
				v6_tint = v_tint * (Color(0.90, 0.96, 1.08, 1.0) if is_aegis_v6 else Color(1.08, 0.88, 0.84, 1.0))
			var flip_v6: bool = s_iso.x < 0.0
			var tilt_v6: float = clampf(s_iso.y * 0.08 * (-1.0 if flip_v6 else 1.0), -0.09, 0.09)
			_draw_vehicles_p6_sprite(p6_region, p + Vector2(0.0, -14.0) + shift_vec * 0.65, v6_sz, flip_v6, v6_tint, tilt_v6)
		elif atlas_mgr.has_split_turret(style):
			var h_dir: int = _angle_to_dir16(hull_ang)
			var t_dir: int = _angle_to_dir16(t_ang)
			var h_rect: Rect2 = atlas_mgr.get_hull_rect(style, h_dir)
			var t_rect: Rect2 = atlas_mgr.get_turret_rect(style, t_dir)
			var dst_h := Rect2(p.x - draw_sz * 0.5, p.y - draw_sz * 0.56, draw_sz, draw_sz)
			var dst_t := Rect2(
				p.x - draw_sz * 0.5 + shift_vec.x,
				p.y - draw_sz * 0.56 + shift_vec.y,
				draw_sz,
				draw_sz
			)
			draw_texture_rect_region(tex, dst_h, h_rect, v_tint)
			draw_texture_rect_region(tex, dst_t, t_rect, v_tint)
		else:
			# Draw hull aligned to tread facing; overlay crisp independent barrel when tracking sideways
			var has_t: bool = bool(u.get("has_turret", false))
			var ang_diff: float = absf(wrapf(t_ang - hull_ang, -PI, PI)) if has_t else 0.0
			var body_ang: float = hull_ang if (has_t and ang_diff >= 0.24) else t_ang
			var dir_idx: int = _angle_to_dir8(body_ang)
			var col: int = dir_idx % 4
			var row: int = int(floor(float(dir_idx) / 4.0))
			var src_r := Rect2(float(col * 256), float(row * 256), 256.0, 256.0)
			var body_shift: Vector2 = Vector2.ZERO if (has_t and ang_diff >= 0.24) else shift_vec
			var dst := Rect2(
				p.x - draw_sz * 0.5 + body_shift.x,
				p.y - draw_sz * 0.56 + body_shift.y,
				draw_sz,
				draw_sz
			)
			draw_texture_rect_region(tex, dst, src_r, v_tint)
			if has_t and ang_diff >= 0.24 and _current_lod == LodBand.FULL:
				var pivot: Vector2 = p + Vector2(0.0, -18.0) + shift_vec
				var tip: Vector2 = pivot + r_off.normalized() * 26.0
				draw_line(pivot, tip, Color(0.14, 0.16, 0.20, 0.92), 5.2)
				draw_line(pivot, tip, team_col.lightened(0.2), 2.4)
				draw_circle(pivot, 5.5, Color(0.20, 0.24, 0.28, 0.92))

		if v_hp_r <= 0.25 and _current_lod == LodBand.FULL:
			var fp_v: float = 0.55 + 0.45 * sin(_time * 16.0)
			draw_circle(p + Vector2(0.0, -24.0), 7.0 + fp_v * 2.5, Color(1.0, 0.40, 0.10, 0.46))

		var v_rank: int = int(u.get("veterancy", 0))
		_draw_health_bar(p + Vector2(0.0, -52.0), 42.0, v_hp_r, selected)
		var max_sh: float = float(u.get("max_shield", 0.0))
		if max_sh > 0.0:
			var sh_r: float = clampf(float(u.get("shield", 0.0)) / max_sh, 0.0, 1.0)
			_draw_shield_bar(p + Vector2(0.0, -57.0), 42.0, sh_r, selected)
			if sh_r > 0.05 and _current_lod == LodBand.FULL:
				draw_set_transform(p + Vector2(0.0, -10.0), 0.0, Vector2(1.0, 0.5))
				draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 20, Color(0.32, 0.88, 1.0, 0.28 + 0.14 * sin(_time * 5.0)), 1.8)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_circle(p + Vector2(-26.0, -50.0), 3.6, team_col)
		if bool(u.get("is_harvester", str(u["type_id"]).find("harvester") != -1)) and resources != null:
			var cargo_r: float = resources.get_harvester_ratio(int(u["id"]))
			if cargo_r > 0.01 or selected:
				_draw_cargo_bar(p + Vector2(0.0, -46.0), 42.0, cargo_r)
		if v_rank > 0:
			_draw_veterancy_badge(p + Vector2(26.0, -50.0), v_rank)
	else:
		var dir_i: int = _angle_to_dir8(float(u["turret_angle"]))
		var is_aegis: bool = style == "infantry_aegis"
		var is_firing: bool = float(u["recoil"]) > 0.35
		var is_prone: bool = float(u.get("prone_timer", 0.0)) > 0.0
		var is_moving: bool = (u.get("vel", Vector2.ZERO) as Vector2).length_squared() > 0.04
		var row_i: int = (0 if is_aegis else 2) + (1 if is_firing else 0)
		var walk_bob: float = absf(sin(float(u["walk_phase"]))) * (1.2 if is_prone else (3.4 if is_moving else 0.6))
		var src_i := Rect2(float(dir_i * 128), float(row_i * 128), 128.0, 128.0)
		var sz_i: float = 56.0
		# Grounded contact shadow beneath infantry
		draw_set_transform(p + Vector2(1.5, 2.5), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 15.0 if is_prone else 10.5, Color(0.04, 0.05, 0.06, 0.38))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if is_prone:
			var dst_p := Rect2(p.x - sz_i * 0.52, p.y - sz_i * 0.52 - walk_bob, sz_i * 1.04, sz_i * 0.62)
			draw_texture_rect_region(_tex_infantry, dst_p, src_i, tint)
		else:
			var stride_tilt: float = sin(float(u["walk_phase"])) * 0.06 if is_moving else 0.0
			draw_set_transform(p, stride_tilt, Vector2.ONE)
			var dst_i := Rect2(-sz_i * 0.5, -sz_i * 0.90 - walk_bob, sz_i, sz_i)
			draw_texture_rect_region(_tex_infantry, dst_i, src_i, tint)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var inf_rank: int = int(u.get("veterancy", 0))
		var bar_y: float = -36.0 if is_prone else -54.0
		_draw_health_bar(p + Vector2(0.0, bar_y), 22.0, float(u["hp"]) / float(u["max_hp"]), selected)
		draw_circle(p + Vector2(-15.0, bar_y + 2.0), 2.8, team_col)
		if inf_rank > 0:
			_draw_veterancy_badge(p + Vector2(16.0, bar_y + 2.0), inf_rank)

	if float(u.get("emp_timer", 0.0)) > 0.0:
		var pulse_e: float = 0.55 + 0.45 * sin(_time * 22.0)
		draw_set_transform(p + Vector2(0.0, -6.0), 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 16, Color(0.22, 0.90, 1.0, pulse_e), 2.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if float(u.get("burn_timer", 0.0)) > 0.0:
		var pulse_b: float = 0.55 + 0.45 * sin(_time * 18.0)
		draw_circle(p + Vector2(0.0, -24.0), 9.0 + pulse_b * 3.0, Color(1.0, 0.42, 0.08, 0.45))
	if float(u.get("slow_timer", 0.0)) > 0.0:
		var pulse_s: float = 0.5 + 0.4 * sin(_time * 12.0)
		draw_set_transform(p + Vector2(0.0, -4.0), 0.0, Vector2(1.0, 0.5))
		draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 16, Color(0.45, 0.88, 1.0, pulse_s), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if float(u.get("heal_timer", 0.0)) > 0.0:
		var pulse_h: float = 0.55 + 0.45 * sin(_time * 10.0)
		var hp_pos: Vector2 = p + Vector2(0.0, -34.0)
		var h_col := Color(0.22, 0.94, 0.56, pulse_h)
		draw_line(hp_pos + Vector2(-4.5, 0.0), hp_pos + Vector2(4.5, 0.0), h_col, 2.2)
		draw_line(hp_pos + Vector2(0.0, -4.5), hp_pos + Vector2(0.0, 4.5), h_col, 2.2)


static func classify_unit_render_kind(u: Dictionary) -> String:
	var cat: String = str(u.get("category", "infantry"))
	if cat == "vehicle":
		return "vehicle"
	if cat == "air":
		return "air"
	if cat == "naval":
		var dom: String = str(u.get("domain", "naval"))
		var tid: String = str(u.get("type_id", ""))
		if dom == "sub" or bool(u.get("stealthed", false)):
			return "naval_sub"
		if dom == "amphibious" or bool(u.get("is_transport", false)):
			return "naval_lander"
		if tid.find("carrier") != -1:
			return "naval_carrier"
		if float(u.get("radius", 0.5)) >= 0.70:
			return "naval_dreadnought"
		if str(u.get("role_tag", "")) == "Fleet AA":
			return "naval_aa"
		if str(u.get("secondary_weapon_id", "")) == "depth_charge_mortar":
			return "naval_destroyer"
		return "naval_corvette"
	return "infantry"


func _draw_naval_unit(
	u: Dictionary,
	render_kind: String,
	p: Vector2,
	team_col: Color,
	selected: bool,
	flash: bool,
	tint: Color
) -> void:
	var hull_ang: float = float(u.get("facing", u.get("turret_angle", 0.0)))
	var t_ang: float = float(u.get("turret_angle", hull_ang))
	var f_iso := Vector2(cos(hull_ang) - sin(hull_ang), (cos(hull_ang) + sin(hull_ang)) * 0.5)
	if f_iso.length_squared() < 0.0001:
		f_iso = Vector2.RIGHT
	f_iso = f_iso.normalized()
	var t_iso := Vector2(cos(t_ang) - sin(t_ang), (cos(t_ang) + sin(t_ang)) * 0.5)
	if t_iso.length_squared() < 0.0001:
		t_iso = f_iso
	t_iso = t_iso.normalized()
	var r_iso := Vector2(-f_iso.y, f_iso.x)
	var is_moving: bool = (u.get("vel", Vector2.ZERO) as Vector2).length_squared() > 0.04
	var hp_r: float = clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.0, 1.0)
	var alpha_m: float = clampf(tint.a, 0.25, 1.0)
	var base_hull := Color(0.24, 0.29, 0.35, alpha_m)
	if render_kind == "naval_sub":
		base_hull = Color(0.11, 0.16, 0.22, alpha_m)
	else:
		var u_fac: String = str(u.get("faction", ""))
		var gm_hull: Node = Services.game_manager(self)
		var base_f: String = (
			str(gm_hull.call("get_base_faction", u_fac))
			if gm_hull != null and gm_hull.has_method("get_base_faction")
			else u_fac
		)
		if base_f != "aegis_alliance":
			base_hull = Color(0.28, 0.23, 0.22, alpha_m)
	if flash:
		base_hull = Color(0.96, 0.96, 0.98, alpha_m)
	elif hp_r <= 0.25:
		base_hull = base_hull * Color(0.68, 0.58, 0.56, 1.0)
	elif hp_r <= 0.50:
		base_hull = base_hull * Color(0.84, 0.80, 0.78, 1.0)
	var dark_trim := Color(0.06, 0.09, 0.13, 0.88 * alpha_m)
	var deck_col: Color = base_hull.lightened(0.18)
	var team_a := Color(team_col.r, team_col.g, team_col.b, alpha_m)
	var bar_y: float = -44.0

	# Animated water wake / submerged ripple
	var wake_r: float = 28.0
	if render_kind == "naval_carrier" or render_kind == "naval_dreadnought":
		wake_r = 44.0
	elif render_kind == "naval_corvette":
		wake_r = 24.0
	var ripple_phase: float = sin(_time * (5.5 if is_moving else 2.4) + float(int(u["id"])) * 0.7)
	draw_set_transform(p + Vector2(0.0, 2.0), f_iso.angle(), Vector2(1.0, 0.5))
	var wake_alpha: float = (0.34 if is_moving else 0.18) * alpha_m
	draw_arc(Vector2(-wake_r * 0.18, 0.0), wake_r + ripple_phase * 2.5, 0.0, TAU, 20, Color(0.68, 0.90, 1.0, wake_alpha), 1.8)
	if is_moving and _current_lod == LodBand.FULL:
		draw_line(Vector2(-wake_r * 0.65, 0.0), Vector2(-wake_r * 1.15, -wake_r * 0.36), Color(0.76, 0.94, 1.0, 0.40 * alpha_m), 2.0)
		draw_line(Vector2(-wake_r * 0.65, 0.0), Vector2(-wake_r * 1.15, wake_r * 0.36), Color(0.76, 0.94, 1.0, 0.40 * alpha_m), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Soft hull shadow on water surface
	var hull_len: float = 26.0
	var hull_w: float = 11.0
	if render_kind == "naval_carrier":
		hull_len = 46.0
		hull_w = 18.0
		bar_y = -58.0
	elif render_kind == "naval_dreadnought":
		hull_len = 44.0
		hull_w = 17.0
		bar_y = -56.0
	elif render_kind == "naval_lander":
		hull_len = 28.0
		hull_w = 16.0
		bar_y = -46.0
	elif render_kind == "naval_destroyer" or render_kind == "naval_aa":
		hull_len = 34.0
		hull_w = 13.0
		bar_y = -48.0
	elif render_kind == "naval_sub":
		hull_len = 30.0
		hull_w = 9.0
		bar_y = -38.0
	else:
		hull_len = 24.0
		hull_w = 10.0
		bar_y = -40.0

	var body_p: Vector2 = p + Vector2(0.0, -5.0 if render_kind != "naval_sub" else -2.0)

	# Real isometric sprite rendering via naval_air_atlas.png (keeps wake, selection, HP, veterancy)
	if _tex_naval_air != null:
		var u_fac_n: String = str(u.get("faction", ""))
		var gm_n: Node = Services.game_manager(self)
		var base_f_n: String = (
			str(gm_n.call("get_base_faction", u_fac_n))
			if gm_n != null and gm_n.has_method("get_base_faction")
			else u_fac_n
		)
		var is_aegis_n: bool = base_f_n == "aegis_alliance"
		var n_region := Rect2(0.0, 0.0, 256.0, 256.0) if is_aegis_n else Rect2(256.0, 0.0, 256.0, 256.0)
		var n_sz: float = 114.0
		if render_kind == "naval_sub":
			n_region = Rect2(512.0, 0.0, 256.0, 256.0)
			n_sz = 96.0
		elif render_kind == "naval_carrier":
			n_region = Rect2(0.0, 0.0, 256.0, 256.0)
			n_sz = 158.0
		elif render_kind == "naval_dreadnought":
			n_region = Rect2(256.0, 0.0, 256.0, 256.0)
			n_sz = 156.0
		elif render_kind == "naval_destroyer" or render_kind == "naval_aa":
			n_sz = 118.0
		elif render_kind == "naval_lander":
			n_region = Rect2(768.0, 0.0, 256.0, 256.0)
			n_sz = 112.0
		else:
			n_sz = 90.0
		var n_tint: Color = Color(1.55, 1.55, 1.55, alpha_m) if flash else Color(1.0, 1.0, 1.0, alpha_m)
		if not flash:
			if render_kind == "naval_lander":
				n_tint = Color(0.90, 0.96, 1.06, alpha_m) if is_aegis_n else Color(1.06, 0.90, 0.86, alpha_m)
			elif hp_r <= 0.25:
				n_tint = n_tint * Color(0.68, 0.58, 0.56, 1.0)
			elif hp_r <= 0.50:
				n_tint = n_tint * Color(0.84, 0.80, 0.78, 1.0)
		var flip_n: bool = f_iso.x < 0.0
		var tilt_n: float = clampf(f_iso.y * 0.10 * (-1.0 if flip_n else 1.0), -0.10, 0.10)
		_draw_naval_air_sprite(n_region, body_p + Vector2(0.0, -8.0), n_sz, flip_n, n_tint, tilt_n)
		if render_kind == "naval_sub" and bool(u.get("stealthed", false)):
			draw_set_transform(p + Vector2(0.0, 1.0), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 16, Color(0.32, 0.90, 1.0, 0.35 + 0.15 * sin(_time * 4.5)), 1.4)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if render_kind == "naval_lander":
			var pass_list_s: Array = u.get("passengers", [])
			for pi in range(pass_list_s.size()):
				var p_off_s: Vector2 = f_iso * (8.0 - float(pi) * 4.5) + Vector2(0.0, -10.0)
				draw_circle(body_p + p_off_s, 3.0, Color(0.98, 0.88, 0.28, 0.95))
		if hp_r <= 0.25 and _current_lod == LodBand.FULL:
			var fp_ns: float = 0.55 + 0.45 * sin(_time * 16.0)
			draw_circle(body_p + Vector2(0.0, -16.0), 6.5 + fp_ns * 2.5, Color(1.0, 0.40, 0.10, 0.46))
		var n_rank_s: int = int(u.get("veterancy", 0))
		var bar_w_s: float = 52.0 if (render_kind == "naval_carrier" or render_kind == "naval_dreadnought") else 40.0
		_draw_health_bar(p + Vector2(0.0, bar_y), bar_w_s, hp_r, selected)
		draw_circle(p + Vector2(-bar_w_s * 0.5 - 6.0, bar_y + 2.0), 3.6, team_col)
		if n_rank_s > 0:
			_draw_veterancy_badge(p + Vector2(bar_w_s * 0.5 + 6.0, bar_y + 2.0), n_rank_s)
		return

	var hull_pts := PackedVector2Array([
		body_p + f_iso * hull_len,
		body_p + f_iso * (hull_len * 0.42) + r_iso * hull_w,
		body_p - f_iso * (hull_len * 0.78) + r_iso * (hull_w * 0.85),
		body_p - f_iso * hull_len,
		body_p - f_iso * (hull_len * 0.78) - r_iso * (hull_w * 0.85),
		body_p + f_iso * (hull_len * 0.42) - r_iso * hull_w,
	])
	if render_kind == "naval_lander":
		hull_pts = PackedVector2Array([
			body_p + f_iso * hull_len + r_iso * (hull_w * 0.82),
			body_p + f_iso * hull_len - r_iso * (hull_w * 0.82),
			body_p - f_iso * (hull_len * 0.90) - r_iso * hull_w,
			body_p - f_iso * (hull_len * 0.90) + r_iso * hull_w,
		])
	elif render_kind == "naval_carrier":
		hull_pts = PackedVector2Array([
			body_p + f_iso * hull_len + r_iso * (hull_w * 0.72),
			body_p + f_iso * (hull_len * 0.25) + r_iso * hull_w,
			body_p - f_iso * (hull_len * 0.92) + r_iso * (hull_w * 0.92),
			body_p - f_iso * (hull_len * 0.92) - r_iso * (hull_w * 0.92),
			body_p + f_iso * (hull_len * 0.25) - r_iso * hull_w,
			body_p + f_iso * hull_len - r_iso * (hull_w * 0.72),
		])

	draw_colored_polygon(hull_pts, base_hull)
	var hull_outline := PackedVector2Array(hull_pts)
	hull_outline.append(hull_pts[0])
	draw_polyline(hull_outline, dark_trim, 1.8)

	# Archetype-specific upper decks, turrets, and visual callouts
	if render_kind == "naval_sub":
		var tower_p: Vector2 = body_p + f_iso * 3.0 + Vector2(0.0, -5.0)
		draw_line(body_p - f_iso * 16.0, body_p + f_iso * 16.0, team_a, 2.2)
		draw_circle(tower_p, 6.2, deck_col)
		draw_arc(tower_p, 6.2, 0.0, TAU, 16, dark_trim, 1.4)
		draw_line(tower_p + Vector2(0.0, -2.0), tower_p + Vector2(0.0, -11.0), Color(0.75, 0.92, 1.0, 0.85 * alpha_m), 1.8)
		if bool(u.get("stealthed", false)):
			draw_set_transform(p + Vector2(0.0, 1.0), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 16, Color(0.32, 0.90, 1.0, 0.35 + 0.15 * sin(_time * 4.5)), 1.4)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif render_kind == "naval_lander":
		var bay_pts := PackedVector2Array([
			body_p + f_iso * 16.0 + r_iso * 9.0,
			body_p + f_iso * 16.0 - r_iso * 9.0,
			body_p - f_iso * 14.0 - r_iso * 9.0,
			body_p - f_iso * 14.0 + r_iso * 9.0,
		])
		draw_colored_polygon(bay_pts, Color(0.14, 0.18, 0.22, alpha_m))
		# Bow ramp highlight + twin rear fan shrouds
		draw_line(body_p + f_iso * 26.0 - r_iso * 10.0, body_p + f_iso * 26.0 + r_iso * 10.0, team_a, 3.2)
		draw_circle(body_p - f_iso * 21.0 + r_iso * 8.0, 5.2, dark_trim)
		draw_circle(body_p - f_iso * 21.0 - r_iso * 8.0, 5.2, dark_trim)
		var pass_list: Array = u.get("passengers", [])
		for pi in range(pass_list.size()):
			var p_off: Vector2 = f_iso * (8.0 - float(pi) * 4.5) + Vector2(0.0, -4.0)
			draw_circle(body_p + p_off, 2.5, Color(0.98, 0.88, 0.28, 0.95))
	elif render_kind == "naval_carrier":
		# Angled flight deck stripe + starboard island bridge
		draw_line(body_p - f_iso * 34.0 - r_iso * 2.0, body_p + f_iso * 36.0 + r_iso * 3.0, Color(0.90, 0.94, 0.98, 0.72 * alpha_m), 2.0)
		var island_p: Vector2 = body_p + f_iso * 6.0 + r_iso * 11.0 + Vector2(0.0, -9.0)
		draw_rect(Rect2(island_p.x - 8.0, island_p.y - 6.0, 16.0, 12.0), deck_col)
		draw_rect(Rect2(island_p.x - 8.0, island_p.y - 6.0, 16.0, 12.0), dark_trim, false, 1.4)
		draw_rect(Rect2(island_p.x - 5.0, island_p.y - 3.0, 10.0, 3.0), team_a)
		for di in range(2):
			var dp: Vector2 = body_p + f_iso * (-18.0 + float(di) * 14.0) - r_iso * 5.0 + Vector2(0.0, -2.0)
			draw_circle(dp, 3.2, team_a)
	elif render_kind == "naval_dreadnought":
		var cit_p: Vector2 = body_p - f_iso * 2.0 + Vector2(0.0, -9.0)
		draw_rect(Rect2(cit_p.x - 10.0, cit_p.y - 7.0, 20.0, 14.0), deck_col)
		draw_rect(Rect2(cit_p.x - 10.0, cit_p.y - 7.0, 20.0, 14.0), dark_trim, false, 1.5)
		draw_rect(Rect2(cit_p.x - 6.0, cit_p.y - 4.0, 12.0, 3.2), team_a)
		for ti in [-1.0, 1.0]:
			var bat_p: Vector2 = body_p + f_iso * (20.0 * ti) + Vector2(0.0, -3.0)
			draw_circle(bat_p, 6.2, deck_col)
			draw_line(bat_p, bat_p + t_iso * 16.0, dark_trim, 3.8)
			draw_line(bat_p, bat_p + t_iso * 16.0, team_a, 1.6)
	elif render_kind == "naval_aa":
		var bridge_p: Vector2 = body_p - f_iso * 6.0 + Vector2(0.0, -8.0)
		draw_rect(Rect2(bridge_p.x - 7.0, bridge_p.y - 5.0, 14.0, 10.0), deck_col)
		draw_rect(Rect2(bridge_p.x - 7.0, bridge_p.y - 5.0, 14.0, 10.0), team_a, false, 1.5)
		var aa_p: Vector2 = body_p + f_iso * 12.0 + Vector2(0.0, -4.0)
		draw_circle(aa_p, 5.6, deck_col)
		draw_line(aa_p - r_iso * 2.5, aa_p - r_iso * 2.5 + t_iso * 13.0, Color(0.95, 0.90, 0.35, alpha_m), 2.4)
		draw_line(aa_p + r_iso * 2.5, aa_p + r_iso * 2.5 + t_iso * 13.0, Color(0.95, 0.90, 0.35, alpha_m), 2.4)
	elif render_kind == "naval_destroyer":
		var br_d: Vector2 = body_p - f_iso * 2.0 + Vector2(0.0, -8.0)
		draw_rect(Rect2(br_d.x - 7.0, br_d.y - 5.0, 14.0, 10.0), deck_col)
		draw_rect(Rect2(br_d.x - 7.0, br_d.y - 5.0, 14.0, 10.0), dark_trim, false, 1.3)
		var gun_p: Vector2 = body_p + f_iso * 16.0 + Vector2(0.0, -4.0)
		draw_circle(gun_p, 5.0, team_a)
		draw_line(gun_p, gun_p + t_iso * 15.0, dark_trim, 3.2)
		draw_line(gun_p, gun_p + t_iso * 15.0, Color(0.88, 0.94, 0.98, alpha_m), 1.4)
		# Stern depth-charge rack
		var dc_p: Vector2 = body_p - f_iso * 22.0 + Vector2(0.0, -3.0)
		draw_line(dc_p - r_iso * 5.0, dc_p + r_iso * 5.0, Color(0.22, 0.90, 1.0, 0.9 * alpha_m), 2.6)
	else:
		# Corvette / Patrol boat
		var cab_p: Vector2 = body_p - f_iso * 3.0 + Vector2(0.0, -6.0)
		draw_circle(cab_p, 5.5, deck_col)
		draw_circle(cab_p, 3.0, team_a)
		var mg_p: Vector2 = body_p + f_iso * 10.0 + Vector2(0.0, -3.0)
		draw_line(mg_p, mg_p + t_iso * 12.0, dark_trim, 2.8)
		draw_line(mg_p, mg_p + t_iso * 12.0, team_a, 1.3)

	if hp_r <= 0.25 and _current_lod == LodBand.FULL:
		var fp_n: float = 0.55 + 0.45 * sin(_time * 16.0)
		draw_circle(body_p + Vector2(0.0, -14.0), 6.5 + fp_n * 2.5, Color(1.0, 0.40, 0.10, 0.46))

	var n_rank: int = int(u.get("veterancy", 0))
	var bar_w: float = 52.0 if (render_kind == "naval_carrier" or render_kind == "naval_dreadnought") else 40.0
	_draw_health_bar(p + Vector2(0.0, bar_y), bar_w, hp_r, selected)
	draw_circle(p + Vector2(-bar_w * 0.5 - 6.0, bar_y + 2.0), 3.6, team_col)
	if n_rank > 0:
		_draw_veterancy_badge(p + Vector2(bar_w * 0.5 + 6.0, bar_y + 2.0), n_rank)


func _draw_naval_air_sprite(
	region: Rect2,
	center: Vector2,
	size_px: float,
	flip_x: bool,
	tint: Color,
	tilt_rad: float = 0.0
) -> void:
	if _tex_naval_air == null:
		return
	draw_set_transform(center, tilt_rad, Vector2(-1.0 if flip_x else 1.0, 1.0))
	draw_texture_rect_region(
		_tex_naval_air,
		Rect2(-size_px * 0.5, -size_px * 0.5, size_px, size_px),
		region,
		tint
	)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _get_phase6_vehicle_region(type_id: String) -> Rect2:
	match type_id:
		"aegis_mcv", "iron_mcv":
			return Rect2(0.0, 0.0, 256.0, 256.0)
		"aegis_artillery", "iron_artillery":
			return Rect2(256.0, 0.0, 256.0, 256.0)
		"aegis_prism_tank":
			return Rect2(512.0, 0.0, 256.0, 256.0)
		"iron_titan_tank":
			return Rect2(0.0, 256.0, 256.0, 256.0)
		"aegis_mobile_aa", "iron_mobile_aa", "iron_flak_track", "aegis_ifv":
			return Rect2(256.0, 256.0, 256.0, 256.0)
		"aegis_apc", "iron_btr", "aegis_lynx", "iron_jackal":
			return Rect2(512.0, 256.0, 256.0, 256.0)
	return Rect2()


func _draw_vehicles_p6_sprite(
	region: Rect2,
	center: Vector2,
	size_px: float,
	flip_x: bool,
	tint: Color,
	tilt_rad: float = 0.0
) -> void:
	if _tex_vehicles_p6 == null:
		return
	draw_set_transform(center, tilt_rad, Vector2(-1.0 if flip_x else 1.0, 1.0))
	draw_texture_rect_region(
		_tex_vehicles_p6,
		Rect2(-size_px * 0.5, -size_px * 0.5, size_px, size_px),
		region,
		tint
	)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _get_faction_team_color(faction_id: String) -> Color:
	var gm: Node = Services.game_manager(self)
	if gm != null and gm.has_method("get_team_color_for_faction"):
		return gm.call("get_team_color_for_faction", faction_id)
	return Color("#38BDF8") if faction_id == "aegis_alliance" else Color("#EF4444")


func _angle_to_dir8(world_angle: float) -> int:
	# Exact match to DIR8_ORDER = (SE, S, SW, W, NW, N, NE, E) stepping 45 deg from +X
	var wrapped: float = fposmod(world_angle, TAU)
	return int(round(wrapped / (TAU / 8.0))) % 8


func _angle_to_dir16(world_angle: float) -> int:
	# 16-direction index (22.5 deg step) for split hull/turret atlases
	var wrapped: float = fposmod(world_angle, TAU)
	return int(round(wrapped / (TAU / 16.0))) % 16


func _rect_from_arr(arr: Array) -> Rect2:
	return Rect2(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))


func _draw_health_bar(pos: Vector2, width_px: float, ratio: float, always_show: bool) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if not always_show and clamped >= 0.999:
		return
	var r_bg := Rect2(pos.x - width_px * 0.5, pos.y, width_px, 4.5)
	draw_rect(r_bg, Color(0.08, 0.08, 0.09, 0.85))
	var bar_col := Color(0.92, 0.24, 0.22)
	if clamped > 0.55:
		bar_col = Color(0.22, 0.82, 0.45)
	elif clamped > 0.28:
		bar_col = Color(0.96, 0.72, 0.16)
	var fill_rect := Rect2(r_bg.position.x + 1.0, r_bg.position.y + 1.0, (width_px - 2.0) * clamped, 2.5)
	draw_rect(fill_rect, bar_col)


func _draw_shield_bar(pos: Vector2, width_px: float, ratio: float, always_show: bool) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	if not always_show and clamped >= 0.999:
		return
	var r_bg := Rect2(pos.x - width_px * 0.5, pos.y, width_px, 4.0)
	draw_rect(r_bg, Color(0.05, 0.09, 0.14, 0.85))
	draw_rect(Rect2(r_bg.position.x + 1.0, r_bg.position.y + 1.0, (width_px - 2.0) * clamped, 2.0), Color(0.32, 0.88, 1.0))


func _draw_cargo_bar(pos: Vector2, width_px: float, ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	var r_bg := Rect2(pos.x - width_px * 0.5, pos.y, width_px, 4.0)
	draw_rect(r_bg, Color(0.08, 0.07, 0.04, 0.85))
	draw_rect(Rect2(r_bg.position.x + 1.0, r_bg.position.y + 1.0, (width_px - 2.0) * clamped, 2.0), Color(0.96, 0.78, 0.22))


func _draw_building_rally_lines() -> void:
	if buildings == null:
		return
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty() or str(sel_b["produces"]).is_empty() or str(sel_b["faction"]) != Services.player_faction(self):
		return
	var b_iso: Vector2 = world.grid_to_iso(sel_b["pos"])
	var r_iso: Vector2 = world.grid_to_iso(sel_b["rally_point"])
	var col := Color(0.24, 0.95, 1.0, 0.92)
	var dist_px: float = b_iso.distance_to(r_iso)
	var steps: int = maxi(1, int(dist_px / 18.0))
	for i in range(0, steps, 2):
		var p0: Vector2 = b_iso.lerp(r_iso, float(i) / float(steps))
		var p1: Vector2 = b_iso.lerp(r_iso, minf(1.0, float(i + 1) / float(steps)))
		draw_line(p0, p1, col, 2.4)
	var pulse: float = 8.0 + 3.0 * sin(_time * 5.0)
	draw_set_transform(r_iso, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, pulse, 0.0, TAU, 16, col, 2.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(r_iso, r_iso + Vector2(0.0, -26.0), Color(0.95, 0.98, 1.0, 0.96), 2.5)
	var flag := PackedVector2Array([
		r_iso + Vector2(0.0, -26.0),
		r_iso + Vector2(16.0, -20.0 + sin(_time * 6.0) * 1.5),
		r_iso + Vector2(0.0, -14.0),
	])
	draw_colored_polygon(flag, Color(0.18, 0.88, 0.98, 0.96))


func _draw_placement_ghost() -> void:
	_draw_placement_ghost_on(self)


func _draw_placement_ghost_on(target: CanvasItem) -> void:
	if target == null or selection == null or not selection.placement_active or world == null or _tex_terrain == null:
		return
	var hw: float = WorldManager.TILE_WIDTH * 0.5
	var hh: float = WorldManager.TILE_HEIGHT * 0.5
	var tiles_meta: Dictionary = _meta.get("terrain", {}).get("tiles", {})
	var r_ok: Rect2 = _rect_from_arr(tiles_meta.get("build_grid_ok", [256, 448, 128, 64]))
	var r_bad: Rect2 = _rect_from_arr(tiles_meta.get("build_grid_bad", [384, 448, 128, 64]))
	var orig: Vector2i = selection.placement_cell
	var fp: Vector2i = selection.placement_footprint
	var all_ok: bool = selection.placement_valid

	# Highlight base build radius around friendly buildings
	var player_f: String = Services.player_faction(self)
	if buildings != null:
		for b in buildings.get_all_buildings():
			if not b["alive"] or str(b["faction"]) != player_f:
				continue
			var bp: Vector2 = world.grid_to_iso(b["pos"])
			var rad_px: float = float(b["build_radius"]) * 64.0
			target.draw_set_transform(bp, 0.0, Vector2(1.0, 0.5))
			target.draw_arc(Vector2.ZERO, rad_px, 0.0, TAU, 36, Color(0.35, 0.85, 1.0, 0.28), 2.0)
			target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var p_reg: Node = Services.data_registry(self)
	var p_def: Dictionary = p_reg.call("get_building", selection.placement_type_id) if p_reg != null else {}
	var is_water_b: bool = str(p_def.get("placement_domain", "land")) == "water"
	var min_w_depth: int = int(p_def.get("min_water_depth", 2))
	for dy in range(fp.y):
		for dx in range(fp.x):
			var tx: int = orig.x + dx
			var ty: int = orig.y + dy
			var z: float = float(world.get_elevation(tx, ty))
			var center: Vector2 = world.grid_to_iso(Vector2(float(tx), float(ty)), z)
			var dst := Rect2(center.x - hw, center.y - hh, hw * 2.0, hh * 2.0)
			var cell_ok: bool = (
				world.is_water_placement_valid(Vector2i(tx, ty), Vector2i.ONE, min_w_depth)
				if is_water_b
				else world.is_cell_buildable(tx, ty)
			)
			var tile_ok: bool = all_ok and cell_ok
			target.draw_texture_rect_region(_tex_terrain, dst, r_ok if tile_ok else r_bad)


func _draw_veterancy_badge(pos: Vector2, rank: int) -> void:
	if rank >= 2:
		var gold := Color(1.0, 0.84, 0.18)
		var dark := Color(0.18, 0.11, 0.02, 0.9)
		draw_circle(pos, 5.2, dark)
		var pts := PackedVector2Array([
			pos + Vector2(0.0, -4.4),
			pos + Vector2(3.6, 0.0),
			pos + Vector2(0.0, 4.4),
			pos + Vector2(-3.6, 0.0),
		])
		draw_colored_polygon(pts, gold)
	else:
		var amber := Color(0.98, 0.72, 0.22)
		var dark_a := Color(0.14, 0.09, 0.02, 0.9)
		draw_line(pos + Vector2(-4.0, 2.0), pos + Vector2(0.0, -2.5), dark_a, 3.6)
		draw_line(pos + Vector2(0.0, -2.5), pos + Vector2(4.0, 2.0), dark_a, 3.6)
		draw_line(pos + Vector2(-3.6, 1.8), pos + Vector2(0.0, -2.2), amber, 2.0)
		draw_line(pos + Vector2(0.0, -2.2), pos + Vector2(3.6, 1.8), amber, 2.0)


func _draw_projectiles() -> void:
	if projectiles == null:
		return
	for p in projectiles.get_pool():
		if not bool(p["active"]):
			continue
		var z_h: float = float(p.get("z_height", 0.0))
		var ground_iso: Vector2 = world.grid_to_iso(p["pos"])
		var iso_p: Vector2 = ground_iso + Vector2(0.0, -18.0 - z_h * 34.0)
		var iso_start: Vector2 = world.grid_to_iso(p["start_pos"]) + Vector2(0.0, -18.0)
		var dir: Vector2 = (iso_p - iso_start).normalized()
		var col: Color = p["color"]
		var ptype: String = str(p["projectile_type"])
		if z_h > 0.05:
			draw_circle(ground_iso + Vector2(0.0, -4.0), 4.0, Color(0.04, 0.04, 0.06, 0.35))
		if ptype == "arc_lance" or ptype == "chain_beam":
			var glow_col := Color(col.r, col.g, col.b, 0.52)
			draw_line(iso_start, iso_p, glow_col, 6.4 if ptype == "chain_beam" else 6.0)
			draw_line(iso_start, iso_p, Color(0.88, 0.98, 1.0, 0.96), 2.6 if ptype == "chain_beam" else 2.4)
			var mid: Vector2 = (iso_start + iso_p) * 0.5
			var perp := Vector2(-dir.y, dir.x) * (sin(_time * 48.0) * 6.0)
			draw_line(iso_start, mid + perp, col, 1.8)
			draw_line(mid + perp, iso_p, col, 1.8)
			draw_circle(iso_p, 4.8, Color.WHITE)
		elif ptype == "heal_beam":
			draw_line(iso_start, iso_p, Color(col.r, col.g, col.b, 0.48), 5.0)
			draw_line(iso_start, iso_p, Color(0.82, 1.0, 0.90, 0.92), 2.0)
			draw_circle(iso_p, 3.6, col)
		elif ptype == "rail_bolt":
			draw_line(iso_p - dir * 20.0, iso_p + dir * 4.0, col, 3.2)
			draw_circle(iso_p, 3.0, Color.WHITE)
		elif ptype == "missile":
			draw_line(iso_p - dir * 16.0, iso_p, Color(0.92, 0.92, 0.95, 0.55), 3.0)
			draw_circle(iso_p - dir * 3.0, 3.2, Color(1.0, 0.62, 0.16))
			draw_circle(iso_p, 2.4, col)
		elif ptype == "torpedo":
			draw_line(iso_p - dir * 14.0, iso_p, Color(0.32, 0.92, 1.0, 0.85), 3.0)
			draw_circle(iso_p, 2.6, Color.WHITE)
		elif ptype == "tracer":
			draw_line(iso_p - dir * 11.0, iso_p, col, 2.2)
		else:
			var rad: float = 5.2 if z_h > 0.25 else 4.2
			draw_circle(iso_p, rad, Color(0.18, 0.14, 0.12))
			draw_circle(iso_p - dir * 4.0, rad * 0.72, col)


func _draw_effects() -> void:
	if effects == null:
		return
	for e in effects.get_effects():
		if not bool(e["active"]):
			continue
		var kind: String = str(e["kind"])
		if kind == "order_ring":
			continue
		var t: float = clampf(float(e["age"]) / float(e["lifetime"]), 0.0, 1.0)
		var s: float = float(e["scale"])
		var p: Vector2 = world.grid_to_iso(e["pos"]) + Vector2(0.0, -14.0)
		var col: Color = e["color"]
		if kind == "muzzle":
			col.a = 1.0 - t
			draw_circle(p, lerpf(11.0, 2.0, t) * s, col)
		elif kind == "spark":
			col.a = 1.0 - t
			draw_circle(p, lerpf(8.0, 1.0, t) * s, col)
		elif kind == "explosion":
			var frame_idx: int = clampi(int(floor(t * 15.0)), 0, 15)
			var fcol: int = frame_idx % 4
			var frow: int = int(floor(float(frame_idx) / 4.0))
			var sz: float = 138.0 * s
			var src_e := Rect2(float(fcol * 128), float(frow * 128), 128.0, 128.0)
			var dst_e := Rect2(p.x - sz * 0.5, p.y - sz * 0.60, sz, sz)
			draw_texture_rect_region(_tex_explosion, dst_e, src_e)
		elif kind == "shockwave":
			col.a = maxf(0.0, 1.0 - t)
			draw_set_transform(p + Vector2(0.0, 14.0), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, lerpf(10.0, 56.0, t) * s, 0.0, TAU, 28, col, 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif kind == "smoke":
			var sframe: int = clampi(9 + int(floor(t * 6.0)), 9, 15)
			var scol: int = sframe % 4
			var srow: int = int(floor(float(sframe) / 4.0))
			var ssz: float = 112.0 * s
			var rise: float = t * 40.0 * s
			var src_s := Rect2(float(scol * 128), float(srow * 128), 128.0, 128.0)
			var dst_s := Rect2(p.x - ssz * 0.5, p.y - ssz * 0.65 - rise, ssz, ssz)
			var st := Color(1.0, 1.0, 1.0, (1.0 - t) * 0.78)
			draw_texture_rect_region(_tex_explosion, dst_s, src_s, st)
		elif kind == "fire":
			var fidx: int = clampi(2 + int(floor(t * 6.0)), 2, 8)
			var f_col: int = fidx % 4
			var f_row: int = int(floor(float(fidx) / 4.0))
			var fsz: float = 86.0 * s
			var frise: float = t * 22.0 * s
			var src_f := Rect2(float(f_col * 128), float(f_row * 128), 128.0, 128.0)
			var dst_f := Rect2(p.x - fsz * 0.5, p.y - fsz * 0.68 - frise, fsz, fsz)
			var ft := Color(1.0, 0.92, 0.78, (1.0 - t * 0.85) * 0.88)
			draw_texture_rect_region(_tex_explosion, dst_f, src_f, ft)
		elif kind == "crush_puff":
			col.a = (1.0 - t) * 0.75
			draw_set_transform(p + Vector2(0.0, 12.0), 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, lerpf(8.0, 26.0, t) * s, col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif kind == "beam":
			var a_iso: Vector2 = world.grid_to_iso(e.get("from_pos", e["pos"])) + Vector2(0.0, -18.0)
			var b_iso: Vector2 = world.grid_to_iso(e.get("to_pos", e["pos"])) + Vector2(0.0, -18.0)
			var fade: float = maxf(0.0, 1.0 - t)
			var bw: float = float(e.get("width", 2.8))
			var g_col := Color(col.r, col.g, col.b, fade * 0.55)
			var c_col := Color(0.94, 0.99, 1.0, fade * 0.95)
			var b_dir: Vector2 = (b_iso - a_iso).normalized()
			var b_mid: Vector2 = (a_iso + b_iso) * 0.5 + Vector2(-b_dir.y, b_dir.x) * (sin(_time * 60.0 + t * 14.0) * 5.0)
			draw_line(a_iso, b_mid, g_col, bw * 2.2)
			draw_line(b_mid, b_iso, g_col, bw * 2.2)
			draw_line(a_iso, b_mid, c_col, maxf(1.2, bw * 0.75))
			draw_line(b_mid, b_iso, c_col, maxf(1.2, bw * 0.75))
		elif kind == "missile_trail":
			col.a = (1.0 - t) * 0.48
			draw_circle(p, lerpf(4.0, 11.0, t) * s, col)
		elif kind == "water_wake":
			col.a = (1.0 - t) * 0.55
			draw_set_transform(p + Vector2(0.0, 12.0), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, lerpf(6.0, 22.0, t) * s, 0.0, TAU, 18, col, 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif kind == "heal_pulse":
			col.a = maxf(0.0, 1.0 - t) * 0.85
			draw_set_transform(p + Vector2(0.0, 10.0), 0.0, Vector2(1.0, 0.5))
			draw_arc(Vector2.ZERO, lerpf(8.0, 26.0, t) * s, 0.0, TAU, 20, col, 2.2)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif kind == "air_crash":
			var start_alt: float = float(e.get("altitude", 1.5)) * AIR_ALTITUDE_PX
			var fall_y: float = lerpf(start_alt, 0.0, t * t)
			var spin_x: float = sin(t * 14.0) * 14.0 * (1.0 - t * 0.35)
			var crash_p: Vector2 = world.grid_to_iso(e["pos"]) + Vector2(spin_x, -fall_y)
			draw_circle(crash_p, 8.0 * s, Color(0.18, 0.16, 0.16, 0.92))
			draw_circle(crash_p + Vector2(-spin_x * 0.25, -5.0), 5.5 * s, Color(1.0, 0.45, 0.12, 0.88))


func _init_water_shader_overlay() -> void:
	if _water_mesh_node != null or not ResourceLoader.exists(WATER_SHADER_PATH):
		return
	var w_shader: Shader = load(WATER_SHADER_PATH) as Shader
	if w_shader == null:
		return
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = w_shader
	_water_mesh_node = MeshInstance2D.new()
	_water_mesh_node.name = "AnimatedWaterShaderMesh"
	_water_mesh_node.material = _water_mat
	_water_mesh_node.z_index = -1
	_water_mesh_node.modulate = Color(1.0, 1.0, 1.0, 0.68)
	_water_mesh_node.visible = false
	add_child(_water_mesh_node)


func _sync_water_mesh_overlay() -> void:
	if not is_water_shader_active() or world == null:
		if _water_mesh_node != null:
			_water_mesh_node.visible = false
		return
	var w_key := Vector2i(world.width, world.height)
	if w_key == _water_map_key and not _water_dirty and _water_mesh_node.mesh != null:
		_water_mesh_node.visible = true
		return
	_water_map_key = w_key
	_water_dirty = false
	var verts := PackedVector2Array()
	var hw: float = WorldManager.TILE_WIDTH * 0.5
	var hh: float = WorldManager.TILE_HEIGHT * 0.5
	for y in range(world.height):
		for x in range(world.width):
			if world.get_terrain(x, y) != WorldManager.TerrainType.WATER:
				continue
			var c: Vector2 = world.grid_to_iso(Vector2(float(x), float(y)), 0.0)
			var n := c + Vector2(0.0, -hh)
			var e := c + Vector2(hw, 0.0)
			var s := c + Vector2(0.0, hh)
			var w := c + Vector2(-hw, 0.0)
			verts.append(n)
			verts.append(e)
			verts.append(s)
			verts.append(n)
			verts.append(s)
			verts.append(w)
	if verts.is_empty():
		_water_mesh_node.visible = false
		return
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_water_mesh_node.mesh = mesh
	_water_mesh_node.visible = true


func _init_fog_shader_overlay() -> void:
	if _fog_node != null or not ResourceLoader.exists(FOG_SHADER_PATH):
		return
	var shader: Shader = load(FOG_SHADER_PATH) as Shader
	if shader == null:
		return
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = shader
	_fog_mat.set_shader_parameter(
		"tile_size", Vector2(WorldManager.TILE_WIDTH, WorldManager.TILE_HEIGHT)
	)
	_fog_mat.set_shader_parameter("origin_offset", Vector2.ZERO)
	_fog_node = Polygon2D.new()
	_fog_node.name = "FogOfWarShaderQuad"
	_fog_node.material = _fog_mat
	_fog_node.z_index = 1
	_fog_node.visible = false
	add_child(_fog_node)


func _draw_fog_overlay(cull_rect: Rect2) -> void:
	if fog == null or not fog.enabled or world == null:
		_fog_last_draw_calls = 0
		if _fog_node != null:
			_fog_node.visible = false
		return

	# Preferred Stage 9 path: 1 GPU shader draw call sampling R8 FogManager texture
	if is_fog_shader_active():
		var ftex: ImageTexture = fog.get_fog_texture()
		if ftex != null:
			var map_key := Vector3i(world.width, world.height, world.max_elevation)
			if map_key != _fog_bounds_key:
				var wb: Rect2 = world.get_world_iso_bounds().grow(140.0)
				_fog_node.polygon = PackedVector2Array([wb.position, Vector2(wb.end.x, wb.position.y), wb.end, Vector2(wb.position.x, wb.end.y)])
				_fog_mat.set_shader_parameter("map_size", Vector2(float(world.width), float(world.height)))
				_fog_bounds_key = map_key
			_fog_mat.set_shader_parameter("fog_tex", ftex)
			_fog_mat.set_shader_parameter("fog_enabled", 1.0)
			_fog_node.visible = true
			_fog_last_draw_calls = 1
			return

	# Fallback path (e.g. headless or shader disabled): per-tile polygons
	if _fog_node != null:
		_fog_node.visible = false
	var hw: float = WorldManager.TILE_WIDTH * 0.5 + 1.0
	var hh: float = WorldManager.TILE_HEIGHT * 0.5 + 1.0
	var col_unexp := Color(0.02, 0.03, 0.05, 0.90)
	var col_exp := Color(0.03, 0.05, 0.08, 0.44)
	var poly_count: int = 0
	for y in range(world.height):
		for x in range(world.width):
			var st: int = fog.get_state(x, y)
			if st == FogManager.VISIBLE:
				continue
			var z: float = float(world.get_elevation(x, y))
			var c: Vector2 = world.grid_to_iso(Vector2(float(x), float(y)), z)
			if not cull_rect.has_point(c):
				continue
			var pts := PackedVector2Array([
				Vector2(c.x, c.y - hh),
				Vector2(c.x + hw, c.y),
				Vector2(c.x, c.y + hh),
				Vector2(c.x - hw, c.y),
			])
			draw_colored_polygon(pts, col_unexp if st == FogManager.UNEXPLORED else col_exp)
			poly_count += 1
	_fog_last_draw_calls = poly_count
