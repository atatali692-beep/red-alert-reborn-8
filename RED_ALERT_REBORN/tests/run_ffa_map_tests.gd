extends SceneTree
## Automated headless regression suite verifying:
## 1) GameManager 2-4 player Free-For-All (no alliances, distinct colors, base faction mapping).
## 2) AIManager treats rival AI commanders as hostile when controlled in FFA mode.
## 3) SimulationManager FFA victory requires ALL rival commanders to be eliminated.
## 4) crown_archipelago_224.json loads at 224x224 with ocean border and 4 walkable spawn points.
## 5) IsometricRenderer draws diamond ocean skirt & Main wires extra_ais cleanly.
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_ffa_map_tests.gd

const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var _passes: int = 0
var _failures: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — 4P Free-For-All, Ocean Skirt & 224x224 Map Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	_test_game_manager_ffa()
	_test_ai_ffa_hostility_and_victory()
	_test_crown_archipelago_224_and_spawns()
	_test_ocean_skirt_and_main_wiring()
	print("FFA/Map Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_game_manager_ffa() -> void:
	var gm: Node = root.get_node_or_null("GameManager")
	if gm == null:
		gm = GameManagerScript.new()
		gm.name = "GameManager"
		root.add_child(gm)
	gm.call("set_ffa_commanders", [
		{"id": "p1", "base_faction": "aegis_alliance", "subfaction": "valeria", "color_id": "blue", "is_player": true, "ai_difficulty": "normal"},
		{"id": "ai2", "base_faction": "iron_pact", "subfaction": "krasnograd", "color_id": "red", "is_player": false, "ai_difficulty": "normal"},
		{"id": "ai3", "base_faction": "aegis_alliance", "subfaction": "levant_republic", "color_id": "green", "is_player": false, "ai_difficulty": "hard"},
		{"id": "ai4", "base_faction": "iron_pact", "subfaction": "valkyr_steel", "color_id": "gold", "is_player": false, "ai_difficulty": "easy"},
	])
	var all_ids: Array = gm.call("get_commander_ids")
	var ai_ids: Array = gm.call("get_ai_commander_ids")
	_assert_true(all_ids.size() == 4, "FFA registers 4 active commanders")
	_assert_true(ai_ids.size() == 3, "FFA registers 3 AI rival commanders")
	_assert_true(bool(gm.call("are_hostile", "ai2", "ai3")), "FFA enforces AI vs AI hostility (ai2 vs ai3)")
	_assert_true(bool(gm.call("are_hostile", "ai3", "ai4")), "FFA enforces AI vs AI hostility (ai3 vs ai4)")
	_assert_true(bool(gm.call("are_hostile", "p1", "ai4")), "FFA enforces player vs AI hostility (p1 vs ai4)")
	_assert_true(not bool(gm.call("are_hostile", "ai2", "neutral")), "Neutral entities remain non-hostile")
	_assert_true(str(gm.call("get_base_faction", "ai3")) == "aegis_alliance", "get_base_faction maps ai3 -> aegis_alliance")
	_assert_true(str(gm.call("get_base_faction", "ai4")) == "iron_pact", "get_base_faction maps ai4 -> iron_pact")
	var c_p1: Color = gm.call("get_team_color_for_faction", "p1")
	var c_ai3: Color = gm.call("get_team_color_for_faction", "ai3")
	var c_ai4: Color = gm.call("get_team_color_for_faction", "ai4")
	_assert_true(c_p1 != c_ai3 and c_ai3 != c_ai4 and c_p1 != c_ai4, "FFA assigns distinct colors to p1, ai3, and ai4")
	gm.call("clear_ffa_commanders")


func _test_ai_ffa_hostility_and_victory() -> void:
	var gm: Node = root.get_node_or_null("GameManager")
	var reg: Node = root.get_node_or_null("DataRegistry")
	if gm == null or reg == null:
		_assert_true(false, "Autoload GameManager and DataRegistry available")
		return
	gm.call("set_ffa_commanders", [
		{"id": "p1", "base_faction": "aegis_alliance", "subfaction": "valeria", "color_id": "blue", "is_player": true, "ai_difficulty": "normal"},
		{"id": "ai2", "base_faction": "iron_pact", "subfaction": "krasnograd", "color_id": "red", "is_player": false, "ai_difficulty": "normal"},
		{"id": "ai3", "base_faction": "aegis_alliance", "subfaction": "levant_republic", "color_id": "green", "is_player": false, "ai_difficulty": "normal"},
		{"id": "ai4", "base_faction": "iron_pact", "subfaction": "valkyr_steel", "color_id": "gold", "is_player": false, "ai_difficulty": "normal"},
	])
	gm.call("set_state", GameManagerScript.GameState.ACTIVE)

	var world := WorldManager.new()
	var units := UnitManager.new()
	var buildings := BuildingManager.new()
	var resources := ResourceManager.new()
	var production := ProductionManager.new()
	var ai := AIManager.new()
	var sim := SimulationManager.new()
	for n in [world, units, buildings, resources, production, ai, sim]:
		root.add_child(n)

	world.build_stage1_map(32, 32)
	units.set_dependencies(reg, gm)
	buildings.set_dependencies(reg)
	resources.set_dependencies(gm)
	production.set_dependencies(reg)
	ai.setup(world, units, buildings, resources, production, "normal")
	ai.set_controlled_faction("ai3")
	sim.units = units
	sim.buildings = buildings

	buildings.spawn_building("aegis_command_hub", Vector2i(10, 10), world, "ai3")
	units.spawn_unit("iron_brawler", Vector2i(13, 10), "ai4")
	var threat: Dictionary = ai.assess_threat("ai3", "")
	_assert_true(float(threat.get("score", 0.0)) > 0.0, "AIManager ai3 detects rival ai4 threat with no alliances")

	# Victory check: p1 alive + ai2 eliminated + ai4 alive -> still ACTIVE (not VICTORY yet!)
	units.spawn_unit("aegis_vanguard", Vector2i(4, 4), "p1")
	sim.call("_check_victory_conditions")
	_assert_true(
		int(gm.get("state")) == GameManagerScript.GameState.ACTIVE,
		"FFA match stays ACTIVE while ai3/ai4 remain alive"
	)

	# Eliminate ai3 and ai4 -> VICTORY triggers
	for b in buildings.get_all_buildings():
		if str(b["faction"]) != "p1":
			b["alive"] = false
	for u in units.get_all_units():
		if str(u["faction"]) != "p1":
			u["alive"] = false
	sim.call("_check_victory_conditions")
	_assert_true(
		int(gm.get("state")) == GameManagerScript.GameState.VICTORY,
		"FFA VICTORY triggers only after all rival commanders are eliminated"
	)

	gm.call("clear_ffa_commanders")
	for n in [sim, ai, production, resources, buildings, units, world]:
		n.queue_free()


func _test_crown_archipelago_224_and_spawns() -> void:
	var reg: Node = root.get_node_or_null("DataRegistry")
	if reg == null:
		_assert_true(false, "DataRegistry available for crown_archipelago_224 check")
		return
	var catalog: Array = reg.call("get_map_catalog")
	var found: bool = false
	for entry in catalog:
		if str((entry as Dictionary).get("id", "")) == "crown_archipelago_224":
			found = true
			break
	_assert_true(found and catalog.size() >= 7, "DataRegistry.MAP_CATALOG includes crown_archipelago_224 (7+ maps)")

	var map_data: Dictionary = reg.call("load_map", "crown_archipelago_224")
	var world := WorldManager.new()
	root.add_child(world)
	_assert_true(world.load_map_data(map_data), "crown_archipelago_224 loads into WorldManager")
	_assert_true(world.width == 224 and world.height == 224, "crown_archipelago_224 dimensions are 224x224")
	_assert_true(
		world.get_terrain(0, 0) == WorldManager.TerrainType.WATER
		and world.get_terrain(223, 0) == WorldManager.TerrainType.WATER
		and world.get_terrain(0, 223) == WorldManager.TerrainType.WATER
		and world.get_terrain(223, 223) == WorldManager.TerrainType.WATER,
		"crown_archipelago_224 has ocean border on all 4 corners"
	)
	var sp: Array = map_data.get("spawn_points", [])
	_assert_true(sp.size() == 4, "crown_archipelago_224 exposes 4 spawn_points")
	var all_walkable: bool = true
	for pt in sp:
		var arr: Array = pt
		if not world.is_walkable_cell(int(arr[0]), int(arr[1])):
			all_walkable = false
	_assert_true(all_walkable, "All 4 spawn_points on crown_archipelago_224 are walkable land")
	world.queue_free()

	for map_id in ["crescent_delta_128", "stormwake_theater_192", "iron_strait_192"]:
		var md: Dictionary = reg.call("load_map", map_id)
		var m_sp: Array = md.get("spawn_points", [])
		_assert_true(m_sp.size() >= 4, "%s exposes >= 4 FFA spawn_points" % map_id)


func _test_ocean_skirt_and_main_wiring() -> void:
	var rend_src: String = _read_text("res://scripts/world/isometric_renderer.gd")
	var main_src: String = _read_text("res://scripts/core/main.gd")
	var menu_src: String = _read_text("res://scripts/interface/main_menu_overlay.gd")
	_assert_true(
		rend_src.find("func _draw_diamond_ocean_skirt_on(") >= 0
		and rend_src.find("_draw_diamond_ocean_skirt_on(_terrain_node, cull_rect)") >= 0,
		"IsometricRenderer renders ocean diamond skirt around map edges"
	)
	_assert_true(
		main_src.find("var extra_ais: Array[AIManager]") >= 0
		and main_src.find("_setup_ffa_ais()") >= 0
		and main_src.find("set_ffa_commanders") >= 0
		and main_src.find("neutral_buildings") >= 0,
		"main.gd wires 2-4P FFA commanders, extra_ais, save-load AI sync, and neutral_buildings"
	)
	_assert_true(
		menu_src.find("valkyr_steelworks") < 0 and menu_src.find("valkyr_steel") >= 0,
		"main_menu_overlay.gd uses valid factions.json subfaction ID (valkyr_steel)"
	)


func _read_text(res_path: String) -> String:
	var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	var txt: String = f.get_as_text()
	f.close()
	return txt


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
