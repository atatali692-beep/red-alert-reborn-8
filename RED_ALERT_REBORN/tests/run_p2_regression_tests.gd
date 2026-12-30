extends SceneTree
## Automated headless P2 regression suite covering:
## 1) SaveManager v1 round-trip of gate_open, garrisoned infantry, embarked passengers,
##    air altitude/air_state, and malformed origin/pos bounds safety.
## 2) AIManager skips harvesters, garrisoned, embarked, and naval units in ground squads;
##    skips hidden/embarked units in assess_threat() and choose_counter_unit();
##    uses dynamic building footprints (e.g., aegis_war_factory 3x2).
## 3) Mobile HUD wiring for scrollable top bar and idle-harvester touch button.
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_p2_regression_tests.gd

var _passes: int = 0
var _failures: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — P2 Regression Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	var registry: Node = root.get_node_or_null("DataRegistry")
	if registry == null:
		registry = load("res://scripts/core/data_registry.gd").new()
		registry.name = "DataRegistry"
		root.add_child(registry)
	var gm: Node = root.get_node_or_null("GameManager")
	if gm == null:
		gm = load("res://scripts/core/game_manager.gd").new()
		gm.name = "GameManager"
		root.add_child(gm)

	_assert_true(bool(registry.call("load_all")), "DataRegistry loads catalogs for P2 tests")
	var fc_data: Dictionary = registry.call("load_map", "frontier_crossing")

	var world := WorldManager.new()
	var units := UnitManager.new()
	var buildings := BuildingManager.new()
	var resources := ResourceManager.new()
	var production := ProductionManager.new()
	var fog := FogManager.new()
	var stats := StatsTracker.new()
	var ai := AIManager.new()

	for n in [world, units, buildings, resources, production, fog, stats, ai]:
		root.add_child(n)

	var pf: String = "aegis_alliance"
	var ef: String = "iron_pact"
	gm.set("player_faction", pf)
	gm.set("enemy_faction", ef)
	units.set_dependencies(registry, gm)
	buildings.set_dependencies(registry)
	resources.set_dependencies(gm)
	production.set_dependencies(registry)

	world.load_map_data(fc_data)
	resources.reset(world, 3000, pf, ef)
	production.reset()
	fog.setup(world.width, world.height)
	stats.reset(pf, ef)

	_test_save_roundtrip_state(gm, world, units, buildings, resources, production, fog, stats, pf, ef)
	_test_save_malformed_arrays(gm, world, units, buildings, resources, production, fog, stats, pf, ef)
	_test_ai_filters_and_footprints(ai, world, units, buildings, resources, production, pf, ef, fc_data)
	_test_hud_mobile_controls()

	print("P2 Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_save_roundtrip_state(
	gm: Node,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	fog: FogManager,
	stats: StatsTracker,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	resources.reset(world, 2500, pf, ef)

	var gate_id: int = buildings.spawn_building("aegis_gate", Vector2i(10, 10), world, pf)
	buildings.set_gate_open(gate_id, true)

	var bunker_id: int = buildings.spawn_building("civ_bunker_house", Vector2i(14, 14), world, "neutral")
	var inf_id: int = units.spawn_unit("aegis_striker", Vector2i(14, 13), pf)
	var garr_ok: bool = buildings.garrison_unit(bunker_id, inf_id, units)
	_assert_true(garr_ok, "Setup garrisoned striker inside civ_bunker_house")

	var tr_id: int = units.spawn_unit("aegis_apc", Vector2i(8, 20), pf)
	var pass_id: int = units.spawn_unit("aegis_striker", Vector2i(9, 20), pf)
	var load_ok: bool = units.load_transport(tr_id, pass_id, world)
	_assert_true(load_ok, "Setup embarked striker inside aegis_apc")

	var air_id: int = units.spawn_unit("iron_mig_striker", Vector2i(18, 12), ef)
	var air_u: Dictionary = units.get_unit(air_id)
	air_u["altitude"] = 0.75
	air_u["air_state"] = "returning"

	var snap: Dictionary = SaveManager.build_snapshot(
		"frontier_crossing", gm, null, world, units, buildings, resources, fog, stats
	)
	_assert_true(int(snap.get("version", 0)) == 1, "SaveManager keeps backwards-compatible SAVE_VERSION == 1")

	var applied: bool = SaveManager.apply_snapshot(
		snap, gm, null, world, units, buildings, resources, production, fog, stats
	)
	_assert_true(applied, "SaveManager applies enriched P2 snapshot cleanly")

	var found_open_gate: bool = false
	var found_garrisoned_b: bool = false
	for b in buildings.get_all_buildings():
		if str(b["type_id"]) == "aegis_gate" and bool(b.get("gate_open", false)):
			found_open_gate = true
		if str(b["type_id"]) == "civ_bunker_house":
			var occ: Array = b.get("garrison_occupants", [])
			if occ.size() == 1 and str(b.get("garrison_faction", "")) == pf:
				found_garrisoned_b = true
	_assert_true(found_open_gate, "SaveManager restores gate_open state on aegis_gate")
	_assert_true(found_garrisoned_b, "SaveManager restores garrison_occupants & garrison_faction")

	var found_garr_u: bool = false
	var found_tr_with_pass: bool = false
	var found_embarked_u: bool = false
	var found_air: bool = false
	for u in units.get_all_units():
		if int(u.get("garrisoned_in", -1)) >= 0:
			found_garr_u = true
		if str(u["type_id"]) == "aegis_apc" and (u.get("passengers", []) as Array).size() == 1:
			found_tr_with_pass = true
		if int(u.get("inside_transport", -1)) >= 0:
			found_embarked_u = true
		if (
			str(u["type_id"]) == "iron_mig_striker"
			and absf(float(u.get("altitude", 0.0)) - 0.75) < 0.01
			and str(u.get("air_state", "")) == "returning"
		):
			found_air = true
	_assert_true(found_garr_u, "SaveManager restores unit.garrisoned_in link")
	_assert_true(found_tr_with_pass and found_embarked_u, "SaveManager restores transport passengers & inside_transport")
	_assert_true(found_air, "SaveManager restores air unit altitude & air_state")


func _test_save_malformed_arrays(
	gm: Node,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	fog: FogManager,
	stats: StatsTracker,
	pf: String,
	ef: String
) -> void:
	var bad_snap: Dictionary = {
		"version": SaveManager.SAVE_VERSION,
		"map_id": "frontier_crossing",
		"player_faction": pf,
		"enemy_faction": ef,
		"credits_player": 1000,
		"credits_enemy": 1000,
		"buildings": [
			{"type_id": "iron_depot", "faction": ef, "origin": [5]},
			{"type_id": "iron_outpost_hq", "faction": ef, "origin": [20, 8], "hp": 1000.0},
		],
		"units": [
			{"type_id": "iron_conscript", "faction": ef, "pos": [2.0]},
			{"type_id": "iron_conscript", "faction": ef, "pos": [18.0, 12.0], "hp": 100.0},
		],
	}
	var ok: bool = SaveManager.apply_snapshot(
		bad_snap, gm, null, world, units, buildings, resources, production, fog, stats
	)
	_assert_true(
		ok and buildings.count_alive(ef) == 1 and units.count_alive(ef) == 1,
		"SaveManager skips malformed origin/pos arrays safely without crashing"
	)


func _test_ai_filters_and_footprints(
	ai: AIManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager,
	pf: String,
	ef: String,
	fc_data: Dictionary
) -> void:
	units.clear()
	buildings.clear()
	world.load_map_data(fc_data)
	resources.reset(world, 3000, pf, ef)
	ai.setup(world, units, buildings, resources, production, "normal")

	buildings.spawn_building("iron_outpost_hq", Vector2i(23, 6), world, ef)
	var bunker_id: int = buildings.spawn_building("civ_bunker_house", Vector2i(20, 8), world, "neutral")

	var harv_id: int = units.spawn_unit("iron_harvester", Vector2i(22, 10), ef)
	var nav_id: int = units.spawn_unit("iron_patrol_boat", Vector2i(22, 11), ef)
	var inf_ef: int = units.spawn_unit("iron_conscript", Vector2i(21, 10), ef)
	var squad_buf: Array[int] = []
	ai.call("_collect_alive_units", ef, squad_buf)
	_assert_true(
		squad_buf.has(inf_ef) and not squad_buf.has(harv_id) and not squad_buf.has(nav_id),
		"AI ground squad excludes harvester and naval patrol boat"
	)

	var hidden_inf: int = units.spawn_unit("aegis_striker", Vector2i(20, 7), pf)
	buildings.garrison_unit(bunker_id, hidden_inf, units)
	var threat_garr: Dictionary = ai.assess_threat(ef, pf)
	_assert_true(
		float(threat_garr["score"]) == 0.0,
		"AI assess_threat ignores garrisoned player infantry"
	)

	units.clear()
	var tr_p: int = units.spawn_unit("aegis_apc", Vector2i(10, 20), pf)
	var pass_p: int = units.spawn_unit("aegis_striker", Vector2i(11, 20), pf)
	units.load_transport(tr_p, pass_p, world)
	var threat_emb: Dictionary = ai.assess_threat(ef, pf)
	_assert_true(
		float(threat_emb["score"]) == 0.0,
		"AI assess_threat ignores embarked passenger outside threat radius"
	)

	var fp_wf: Vector2i = ai.call("_get_building_footprint", "aegis_war_factory", Vector2i(2, 2))
	_assert_true(
		fp_wf == Vector2i(3, 2),
		"AI reads actual 3x2 footprint for aegis_war_factory"
	)

	resources.add_credits(ef, 2000)
	var counter_id: String = ai.choose_counter_unit(ef, pf)
	_assert_true(
		counter_id == "iron_brawler",
		"AI counter-unit counts active vehicle without counting embarked infantry"
	)


func _test_hud_mobile_controls() -> void:
	var hud_file: FileAccess = FileAccess.open("res://scripts/interface/hud_controller.gd", FileAccess.READ)
	if hud_file == null:
		_assert_true(false, "HUD script readable for mobile UX check")
		return
	var hud_text: String = hud_file.get_as_text()
	hud_file.close()
	_assert_true(
		hud_text.find("ScrollContainer.new()") >= 0
		and hud_text.find("SCROLL_MODE_DISABLED") >= 0
		and hud_text.find("select_idle_harvester") >= 0,
		"HUD exposes horizontal scrollable top bar and idle-harvester touch button"
	)


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
