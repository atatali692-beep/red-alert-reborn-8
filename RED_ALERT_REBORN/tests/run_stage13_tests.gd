extends SceneTree
## Headless Stage 13 test suite validating 16x16 TerrainChunkCache (dirty rebuild cap
## and LRU eviction), GLES3 animated water shader resource, 8-layer RenderLayer enum,
## 3 strategic zoom LOD bands, CameraManager zoom bounds (MIN_ZOOM..1.80), explosion shake,
## safe-area insets, and extended IsometricRenderer stats.

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")

var _failed: int = 0
var _passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _run_all() -> void:
	var reg: Node = DataRegistryScript.new()
	reg.name = "DataRegistry"
	root.add_child(reg)
	_check(bool(reg.call("load_all")), "DataRegistry loads JSON catalogs")

	var world := WorldManager.new()
	root.add_child(world)
	world.build_stage1_map(64, 64)

	# 1. TerrainChunkCache 16x16 math, dirty rebuild cap (<= 2/frame), LRU eviction
	var cache := TerrainChunkCache.new()
	cache.configure(64, 64, 4)
	_check(cache.chunks_x == 4 and cache.chunks_y == 4, "TerrainChunkCache uses 16x16 grid on 64x64")
	_check(cache.get_total_chunks() == 16, "TerrainChunkCache reports 16 total chunks")

	cache.begin_frame()
	var build_cb := func(k: Vector2i) -> Dictionary:
		return {"key": k, "bounds": cache.get_chunk_bounds(k, world)}
	var r0: Dictionary = cache.get_or_build_chunk(Vector2i(0, 0), build_cb, 2)
	var r1: Dictionary = cache.get_or_build_chunk(Vector2i(1, 0), build_cb, 2)
	var r2: Dictionary = cache.get_or_build_chunk(Vector2i(2, 0), build_cb, 2)
	_check(not r0.is_empty() and not r1.is_empty(), "Cache builds up to 2 chunks in a frame")
	_check(r2.is_empty(), "Cache defers 3rd uncached chunk beyond frame budget")

	cache.begin_frame()
	cache.get_or_build_chunk(Vector2i(2, 0), build_cb, 2)
	cache.get_or_build_chunk(Vector2i(3, 0), build_cb, 2)
	cache.begin_frame()
	cache.get_or_build_chunk(Vector2i(0, 1), build_cb, 2)
	var cstats: Dictionary = cache.get_stats()
	_check(int(cstats["cached_chunks"]) == 4, "LRU cache respects max_cached_chunks = 4")
	_check(int(cstats["evicted_chunks"]) >= 1, "LRU cache evicts oldest chunk when full")
	_check(not cache.has_cached_chunk(Vector2i(0, 0)), "Oldest chunk (0,0) evicted first")

	cache.mark_cell_dirty(18, 2)
	_check(cache.is_chunk_dirty(Vector2i(1, 0)), "mark_cell_dirty marks correct 16x16 chunk dirty")

	# 2. Animated water shader resource
	_check(ResourceLoader.exists("res://shaders/water_animated.gdshader"), "water_animated.gdshader exists")

	# 3. CameraManager strategic zoom (effective min >= MIN_ZOOM..1.80), shake, and safe area
	var cam := CameraManager.new()
	root.add_child(cam)
	var eff_min_z: float = cam.get_effective_min_zoom()
	cam.set_zoom_level(0.05, true)
	_check(
		is_equal_approx(cam.zoom.x, eff_min_z) and cam.zoom.x >= CameraManager.MIN_ZOOM - 0.001,
		"CameraManager clamps min zoom to effective floor (%.3f >= %.2f)" % [cam.zoom.x, CameraManager.MIN_ZOOM]
	)
	cam.set_zoom_level(3.5, true)
	_check(is_equal_approx(cam.zoom.x, CameraManager.MAX_ZOOM), "CameraManager clamps max zoom to 1.80")
	cam.add_shake(12.0, 0.4)
	_check(cam.get_shake_intensity() > 10.0, "CameraManager activates explosion shake")
	cam.step_shake(0.2)
	_check(cam.get_shake_intensity() > 0.0 and cam.get_shake_intensity() < 12.0, "CameraManager decays shake")
	cam.step_shake(0.5)
	_check(is_equal_approx(cam.get_shake_intensity(), 0.0) and cam.offset == Vector2.ZERO, "CameraManager resets offset after shake")
	var insets: Dictionary = cam.get_safe_area_insets()
	_check(insets.has("left") and insets.has("top") and insets.has("right") and insets.has("bottom"), "CameraManager reports safe-area insets")

	# 4. IsometricRenderer 8-layer Z stack, 3 LOD bands & extended stats
	var renderer := IsometricRenderer.new()
	root.add_child(renderer)
	_check(renderer.compute_lod_band(1.0) == IsometricRenderer.LodBand.FULL, "LOD FULL at zoom 1.0")
	_check(renderer.compute_lod_band(0.42) == IsometricRenderer.LodBand.MID, "LOD MID at zoom 0.42")
	_check(renderer.compute_lod_band(0.22) == IsometricRenderer.LodBand.OVERVIEW, "LOD OVERVIEW at zoom 0.22")
	_check(IsometricRenderer.RenderLayer.TACTICAL == 7, "RenderLayer enum defines 8 layers (0..7)")
	var rstats: Dictionary = renderer.get_render_stats()
	_check(int(rstats.get("render_layers", 0)) == 8, "Render stats report 8 render layers")
	_check(rstats.has("lod_band") and rstats.has("cached_chunks") and rstats.has("terrain_draw_calls") and rstats.has("water_shader_active"), "Render stats include Stage 13 metrics")

	print("=== Stage 13 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
