extends SceneTree
## Automated headless Stage 9 Fog of War R8 texture shader & Radar minimap suite:
## R8 format & 0/128/255 encoding, lazy dirty uploads, GLES3 shader presence,
## Radar Dome state transitions (NO RADAR / ONLINE / LOW PWR), alert pings, & 30 Hz bench.
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage9_tests.gd

var _failures: int = 0
var _passes: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — Stage 9 Automated Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	var registry: Node = root.get_node_or_null("DataRegistry")
	if registry == null:
		registry = load("res://scripts/core/data_registry.gd").new()
		registry.name = "DataRegistry"
		root.add_child(registry)
	var game_mgr: Node = root.get_node_or_null("GameManager")
	if game_mgr == null:
		game_mgr = load("res://scripts/core/game_manager.gd").new()
		game_mgr.name = "GameManager"
		root.add_child(game_mgr)

	_assert_true(bool(registry.call("load_all")), "DataRegistry loads Stage 9 catalogs")
	var fc_data: Dictionary = registry.call("load_map", "frontier_crossing")

	var world := WorldManager.new()
	var units := UnitManager.new()
	var buildings := BuildingManager.new()
	var projectiles := ProjectileManager.new()
	var effects := EffectManager.new()
	var combat := CombatManager.new()
	var ai := AIManager.new()
	var sim := SimulationManager.new()
	var resources := ResourceManager.new()
	var production := ProductionManager.new()
	var fog := FogManager.new()
	var minimap := MinimapView.new()

	for node_ref in [
		world, units, buildings, projectiles, effects, combat, ai, sim,
		resources, production, fog, minimap
	]:
		root.add_child(node_ref)

	var pf: String = "aegis_alliance"
	var ef: String = "iron_pact"
	units.set_dependencies(registry, game_mgr)
	buildings.set_dependencies(registry)
	resources.set_dependencies(game_mgr)
	production.set_dependencies(registry)
	world.load_map_data(fc_data)
	resources.reset(world, 3000, pf, ef)
	production.reset()
	fog.setup(world.width, world.height)
	sim.setup(world, units, buildings, projectiles, effects, combat, ai, resources, production, fog)
	minimap.setup(world, units, buildings, null)
	minimap.set_fog(fog)

	_test_r8_texture_and_lazy_upload(fog, units, buildings, pf)
	_test_fog_shader_and_iso_roundtrip(world)
	_test_radar_gating_and_pings(minimap, world, buildings, pf)
	_test_stage9_bench(sim)

	print("Stage 9 Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_r8_texture_and_lazy_upload(
	fog: FogManager,
	units: UnitManager,
	buildings: BuildingManager,
	pf: String
) -> void:
	var scout_id: int = units.spawn_unit("aegis_vanguard", Vector2i(20, 12), pf)
	fog.update_vision(units, buildings, pf, true)
	var img: Image = fog.get_fog_image()
	var bytes: PackedByteArray = fog.get_r8_bytes()
	var expected_size: int = fog.width * fog.height
	var idx_vis: int = 12 * fog.width + 20
	var idx_unexp: int = 0

	_assert_true(
		img != null and img.get_format() == Image.FORMAT_R8 and bytes.size() == expected_size,
		"Fog R8 image matches FORMAT_R8 and map size (%d bytes)" % bytes.size()
	)
	_assert_true(
		int(bytes[idx_vis]) == FogManager.R8_VISIBLE
		and int(bytes[idx_unexp]) == FogManager.R8_UNEXPLORED,
		"R8 encodes VISIBLE=255 (%d) and UNEXPLORED=0 (%d)"
		% [int(bytes[idx_vis]), int(bytes[idx_unexp])]
	)

	var uploads_before: int = fog.texture_upload_count
	var redundant: bool = fog.sync_fog_texture()
	_assert_true(
		not redundant and fog.texture_upload_count == uploads_before,
		"Lazy R8 upload skips redundant GPU uploads when fog is unchanged"
	)

	units.apply_damage(scout_id, 9999.0)
	fog.update_vision(units, buildings, pf, true)
	bytes = fog.get_r8_bytes()
	_assert_true(
		int(bytes[idx_vis]) == FogManager.R8_EXPLORED
		and fog.texture_upload_count == uploads_before + 1,
		"Lost scout cell encodes EXPLORED=128 (%d) with exactly 1 upload" % int(bytes[idx_vis])
	)


func _test_fog_shader_and_iso_roundtrip(world: WorldManager) -> void:
	var shader_path: String = "res://shaders/fog_of_war.gdshader"
	_assert_true(FileAccess.file_exists(shader_path), "fog_of_war.gdshader exists")
	var f: FileAccess = FileAccess.open(shader_path, FileAccess.READ)
	var src: String = f.get_as_text()
	f.close()
	_assert_true(
		src.find("shader_type canvas_item;") >= 0
		and src.find("uniform sampler2D fog_tex") >= 0
		and src.find("smoothstep") >= 0,
		"fog_of_war.gdshader defines GLES3 canvas_item fog sampler & feathering"
	)

	var sample_cell := Vector2(14.0, 21.0)
	var iso_p: Vector2 = world.grid_to_iso(sample_cell, 0.0)
	var roundtrip: Vector2 = world.iso_to_grid(iso_p)
	_assert_true(
		roundtrip.distance_to(sample_cell) < 0.01,
		"2:1 dimetric inverse mapping round-trips cleanly (err=%.4f)"
		% roundtrip.distance_to(sample_cell)
	)


func _test_radar_gating_and_pings(
	minimap: MinimapView,
	world: WorldManager,
	buildings: BuildingManager,
	pf: String
) -> void:
	buildings.clear()
	minimap.setup(world, null, buildings, null)
	_assert_true(
		minimap.get_radar_state_label(pf) == "NO RADAR",
		"Minimap reports NO RADAR without Radar Dome"
	)

	var hq_id: int = buildings.spawn_building("aegis_command_hub", Vector2i(5, 22), world, pf)
	var dome_id: int = buildings.spawn_building("aegis_radar_dome", Vector2i(9, 20), world, pf)
	_assert_true(
		minimap.get_radar_state_label(pf) == "ONLINE",
		"Powered Radar Dome switches minimap to ONLINE"
	)

	buildings.apply_damage(hq_id, 9999.0)
	_assert_true(
		minimap.get_radar_state_label(pf) == "LOW PWR",
		"Unpowered Radar Dome switches minimap to LOW PWR"
	)

	# Baseline HP tracking then damage alert ping + cooldown gate + expiry
	minimap.step_alerts(0.1, pf)
	buildings.apply_damage(dome_id, 80.0)
	minimap.step_alerts(0.1, pf)
	var first_count: int = minimap.get_active_ping_count()
	var cooldown_blocked: bool = not minimap.trigger_radar_ping(Vector2(10, 10), "combat")
	minimap.step_alerts(MinimapView.PING_LIFETIME + 0.2, pf)
	var after_expire: int = minimap.get_active_ping_count()
	_assert_true(
		first_count == 1 and cooldown_blocked and after_expire == 0,
		"Radar alert ping fires on base damage, enforces cooldown, & expires cleanly"
	)


func _test_stage9_bench(sim: SimulationManager) -> void:
	var t0: int = Time.get_ticks_usec()
	for _tk in range(30):
		sim.run_single_tick(1.0 / 30.0)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 30000.0
	print("Stage 9 Bench 30 Hz | avg tick: %.3f ms" % avg_ms)
	_assert_true(avg_ms < 25.0, "Stage 9 integrated 30 Hz tick under budget (%.3f ms)" % avg_ms)


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
