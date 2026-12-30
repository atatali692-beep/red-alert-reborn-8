extends SceneTree
## Headless Stage 17 test suite validating BiomeManager (5 biomes: temperate,
## desert, snow, urban, archipelago), legacy alias normalization, Wang/corner
## auto-tile mask math, destructible/crushable environmental props capped to
## draw budget, toggleable WeatherOverlay particle pooling, and renderer metrics.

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
	_check(bool(reg.call("load_all")), "DataRegistry loads JSON catalogs including biomes")
	_check(not (reg.call("get_biome", "desert") as Dictionary).is_empty(), "DataRegistry exposes desert biome")
	_check(not (reg.call("get_biome", "snow") as Dictionary).is_empty(), "DataRegistry exposes snow biome")
	_check(not (reg.call("get_biome", "urban") as Dictionary).is_empty(), "DataRegistry exposes urban biome")
	_check(not (reg.call("get_biome", "archipelago") as Dictionary).is_empty(), "DataRegistry exposes archipelago biome")

	# 1. BiomeManager: all 5 biomes & alias resolution
	var bm := BiomeManager.new()
	var ids: Array[String] = bm.get_biome_ids()
	_check(ids.size() == 5, "BiomeManager loads all 5 core biomes")
	_check(bm.normalize_biome_id("Highland") == "temperate", "Highland alias resolves to temperate")
	_check(bm.normalize_biome_id("Wetlands") == "archipelago", "Wetlands alias resolves to archipelago")
	_check(bm.normalize_biome_id("Desert Dunes") == "desert", "Desert alias resolves to desert")
	_check(bm.normalize_biome_id("Frostline Tundra") == "snow", "Tundra alias resolves to snow")
	_check(bm.normalize_biome_id("Metro City") == "urban", "City alias resolves to urban")

	bm.set_active_biome("desert")
	var desert_grass: Color = bm.get_terrain_tint(WorldManager.TerrainType.GRASS)
	_check(desert_grass != Color.WHITE, "Desert biome applies distinct warm grass tint")
	_check(bm.get_weather_kind() == "sandstorm", "Desert biome selects sandstorm weather preset")

	bm.set_active_biome("snow")
	_check(bm.get_weather_kind() == "snow", "Snow biome selects snow weather preset")

	# 2. Wang/corner auto-tile mask & destructible/crushable props
	var world := WorldManager.new()
	root.add_child(world)
	world.build_stage1_map(32, 32)
	world.set_terrain(10, 10, WorldManager.TerrainType.WATER)
	world.set_terrain(11, 10, WorldManager.TerrainType.WATER)
	var cmask: int = bm.compute_corner_mask(world, 10, 10, WorldManager.TerrainType.WATER)
	_check(cmask != 0, "compute_corner_mask detects neighboring water corner mask")

	var spawned: int = bm.generate_props_for_world(world, 99)
	_check(spawned > 0 and spawned <= BiomeManager.MAX_PROPS_PER_MAP, "Props generated within mobile draw budget cap")
	var first_crushable_id: int = -1
	var first_crushable_pos := Vector2.ZERO
	var first_solid_id: int = -1
	var first_solid_pos := Vector2.ZERO
	for pr in bm.get_props():
		if bool(pr["crushable"]) and first_crushable_id == -1:
			first_crushable_id = int(pr["id"])
			first_crushable_pos = pr["pos"]
		elif not bool(pr["crushable"]) and first_solid_id == -1:
			first_solid_id = int(pr["id"])
			first_solid_pos = pr["pos"]
	if first_crushable_id != -1:
		var crushed: int = bm.crush_props_near(first_crushable_pos, 0.5)
		_check(crushed >= 1 and bm.get_destroyed_prop_count() >= 1, "Crushable tree prop clears under tank crush")
	if first_solid_id != -1:
		var solid_crushed: int = bm.crush_props_near(first_solid_pos, 0.3)
		_check(solid_crushed == 0, "Solid boulder prop resists tank crushing")
		var dead_by_fire: bool = bm.damage_prop(first_solid_id, 9999.0, false)
		_check(dead_by_fire, "Heavy damage destroys solid prop cleanly")

	# 3. WeatherOverlay pooled particles & toggle
	var wo := WeatherOverlay.new()
	root.add_child(wo)
	wo.apply_weather_config("snow", bm.get_weather_config())
	_check(wo.active_count > 0 and wo.active_count <= WeatherOverlay.MAX_PARTICLES, "WeatherOverlay caps particle pool cleanly")
	wo.step_particles(0.1)
	_check(wo.toggle_enabled() == false and not wo.visible, "WeatherOverlay toggles off cleanly")
	_check(wo.toggle_enabled() == true and wo.visible, "WeatherOverlay toggles back on cleanly")

	# 4. IsometricRenderer Stage 17 metrics
	var renderer := IsometricRenderer.new()
	root.add_child(renderer)
	var rstats: Dictionary = renderer.get_render_stats()
	_check(
		rstats.has("prop_count")
		and rstats.has("destroyed_props")
		and rstats.has("weather_kind")
		and rstats.has("weather_enabled")
		and rstats.has("active_biome"),
		"Render stats include Stage 17 biome, prop, and weather metrics"
	)

	print("=== Stage 17 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
