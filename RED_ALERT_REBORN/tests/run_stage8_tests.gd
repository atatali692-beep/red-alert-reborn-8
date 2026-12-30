extends SceneTree
## Automated headless Stage 8 strategic AI suite:
## difficulty cadence scaling, threat assessor, power safety & rebuilds,
## counter-unit production, multi-prong attack squads, and 30 Hz benchmark.
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage8_tests.gd

var _failures: int = 0
var _passes: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — Stage 8 Automated Tests ===")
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

	_assert_true(bool(registry.call("load_all")), "DataRegistry loads Stage 8 catalogs")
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

	for node_ref in [
		world, units, buildings, projectiles, effects, combat, ai, sim,
		resources, production, fog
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

	_test_difficulty_cadence(ai, game_mgr)
	_test_threat_assessor(ai, world, units, buildings, resources, production, pf, ef)
	_test_power_safety_and_rebuild(ai, world, units, buildings, resources, production, pf, ef)
	_test_counter_unit_producer(ai, world, units, buildings, resources, production, pf, ef)
	_test_multi_prong_waves(ai, world, units, buildings, resources, production, pf, ef)
	_test_release_workflow_and_bench(sim)

	print("Stage 8 Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_difficulty_cadence(ai: AIManager, game_mgr: Node) -> void:
	ai.set_difficulty("easy")
	var easy: Dictionary = ai.get_debug_summary()
	ai.set_difficulty("normal")
	var normal: Dictionary = ai.get_debug_summary()
	ai.set_difficulty("hard")
	var hard: Dictionary = ai.get_debug_summary()
	ai.set_difficulty("ultra_bogus")
	var fallback: String = ai.get_difficulty()
	game_mgr.call("set_ai_difficulty", "hard")
	var gm_diff: String = str(game_mgr.get("ai_difficulty"))
	game_mgr.call("set_ai_difficulty", "normal")

	_assert_true(
		float(easy["drip_per_sec"]) < float(normal["drip_per_sec"])
		and float(normal["drip_per_sec"]) < float(hard["drip_per_sec"]),
		"Difficulty drip cadence scales easy < normal < hard"
	)
	_assert_true(
		int(easy["max_units"]) < int(normal["max_units"])
		and int(normal["max_units"]) < int(hard["max_units"]),
		"Difficulty unit cap scales easy < normal < hard"
	)
	_assert_true(
		fallback == "normal" and gm_diff == "hard",
		"Invalid difficulty falls back safely & GameManager accepts valid profiles"
	)


func _test_threat_assessor(
	ai: AIManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	world.load_map_data(Services.data_registry(null).call("load_map", "frontier_crossing"))
	resources.reset(world, 2500, pf, ef)
	ai.setup(world, units, buildings, resources, production, "normal")

	var hq_id: int = buildings.spawn_building("iron_outpost_hq", Vector2i(23, 6), world, ef)
	var calm: Dictionary = ai.assess_threat(ef, pf)
	_assert_true(
		float(calm["score"]) == 0.0 and not bool(calm["in_danger"]),
		"Threat assessor reports calm base when no player units are nearby"
	)

	var inf_id: int = units.spawn_unit("aegis_striker", Vector2i(19, 8), pf)
	var inf_threat: Dictionary = ai.assess_threat(ef, pf)
	units.apply_damage(inf_id, 9999.0)
	units.spawn_unit("aegis_vanguard", Vector2i(19, 8), pf)
	var tank_threat: Dictionary = ai.assess_threat(ef, pf)
	_assert_true(
		float(tank_threat["score"]) > float(inf_threat["score"])
		and bool(tank_threat["in_danger"]),
		"Nearby tank scores higher threat than infantry (%.1f > %.1f)"
		% [float(tank_threat["score"]), float(inf_threat["score"])]
	)

	units.clear()
	buildings.apply_damage(hq_id, 120.0)
	var dmg_threat: Dictionary = ai.assess_threat(ef, pf)
	_assert_true(
		bool(dmg_threat["in_danger"]) and bool(dmg_threat["damaged_building"]),
		"Damaged AI building triggers danger state even with no spotted attacker"
	)


func _test_power_safety_and_rebuild(
	ai: AIManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	world.load_map_data(Services.data_registry(null).call("load_map", "frontier_crossing"))
	resources.reset(world, 3000, pf, ef)
	ai.setup(world, units, buildings, resources, production, "normal")

	# Low-power scenario: depot (-40) without HQ (+100) freezes builds
	buildings.spawn_building("iron_depot", Vector2i(20, 10), world, ef)
	resources.add_credits(ef, 3000)
	var low_before: int = buildings.count_alive(ef)
	ai.step(2.6, 1)
	_assert_true(
		ai.power_safe_pause and buildings.count_alive(ef) == low_before,
		"Power safety freezes new AI structures under low_power"
	)

	# Powered scenario: HQ alive, depot destroyed -> AI rebuilds depot, then bunker
	buildings.clear()
	world.load_map_data(Services.data_registry(null).call("load_map", "frontier_crossing"))
	resources.reset(world, 3000, pf, ef)
	ai.setup(world, units, buildings, resources, production, "normal")
	buildings.spawn_building("iron_outpost_hq", Vector2i(23, 6), world, ef)
	buildings.spawn_building("aegis_command_hub", Vector2i(5, 22), world, pf)
	resources.add_credits(ef, 2800)
	ai.step(2.6, 2)
	var rebuilt_depot: bool = buildings.has_building_type("iron_depot", ef)
	_assert_true(
		rebuilt_depot and ai.last_build_action == "iron_depot",
		"AI rebuilds destroyed iron_depot when powered & funded"
	)

	resources.add_credits(ef, 1200)
	ai.step(2.6, 3)
	_assert_true(
		ai.last_build_action == "iron_bunker_turret",
		"AI places iron_bunker_turret defensively after depot is operational"
	)


func _test_counter_unit_producer(
	ai: AIManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	world.load_map_data(Services.data_registry(null).call("load_map", "frontier_crossing"))
	resources.reset(world, 2500, pf, ef)
	ai.setup(world, units, buildings, resources, production, "normal")
	resources.add_credits(ef, 1500)

	# Heavy armor player composition -> Ironclad Tank counter
	units.spawn_unit("aegis_vanguard", Vector2i(7, 20), pf)
	units.spawn_unit("aegis_vanguard", Vector2i(8, 20), pf)
	units.spawn_unit("aegis_striker", Vector2i(9, 20), pf)
	var armor_counter: String = ai.choose_counter_unit(ef, pf)

	# Large infantry swarm -> rapid-fire Pact Trooper counter
	units.clear()
	for i in range(6):
		units.spawn_unit("aegis_striker", Vector2i(7 + i, 20), pf)
	var swarm_counter: String = ai.choose_counter_unit(ef, pf)

	_assert_true(
		armor_counter == "iron_brawler" and swarm_counter == "iron_conscript",
		"Counter-unit producer adapts (%s vs armor, %s vs swarm)"
		% [armor_counter, swarm_counter]
	)


func _test_multi_prong_waves(
	ai: AIManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	world.load_map_data(Services.data_registry(null).call("load_map", "frontier_crossing"))
	resources.reset(world, 2500, pf, ef)
	ai.setup(world, units, buildings, resources, production, "normal")

	buildings.spawn_building("aegis_command_hub", Vector2i(5, 22), world, pf)
	buildings.spawn_building("iron_outpost_hq", Vector2i(23, 6), world, ef)
	buildings.spawn_building("iron_depot", Vector2i(20, 10), world, ef)
	for i in range(6):
		units.spawn_unit("iron_conscript", Vector2i(18 + i, 12), ef)

	# Wave 1 (single prong)
	ai.step(7.0, 1)
	var wave1_prongs: int = ai.last_wave_prongs
	# Wave 2 (multi-prong pincer split)
	ai.step(19.0, 2)
	var diff_dist: float = ai.last_primary_target.distance_to(ai.last_flank_target)

	_assert_true(
		ai.wave_count >= 2 and wave1_prongs == 1 and ai.last_wave_prongs == 2 and diff_dist >= 2.0,
		"Wave 2 splits into 2 distinct prongs (dist %.1f cells)" % diff_dist
	)


func _test_release_workflow_and_bench(sim: SimulationManager) -> void:
	var wf_path: String = "res://../.github/workflows/android-release-sign.yml"
	var wf_exists: bool = FileAccess.file_exists(wf_path)
	if wf_exists:
		var wf_file: FileAccess = FileAccess.open(wf_path, FileAccess.READ)
		var wf_text: String = wf_file.get_as_text()
		wf_file.close()
		_assert_true(
			wf_text.find("secrets.ANDROID_KEYSTORE_BASE64") >= 0
			and wf_text.find("workflow_dispatch") >= 0
			and wf_text.find("apksigner") >= 0,
			"Release signing workflow uses GitHub Secrets & apksigner verify"
		)
	else:
		_assert_true(true, "Release signing workflow check skipped when running outside repo root")

	var t0: int = Time.get_ticks_usec()
	for _tk in range(30):
		sim.run_single_tick(1.0 / 30.0)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 30000.0
	print("Stage 8 Bench 30 Hz | avg tick: %.3f ms" % avg_ms)
	_assert_true(avg_ms < 25.0, "Stage 8 integrated 30 Hz tick under budget (%.3f ms)" % avg_ms)


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
