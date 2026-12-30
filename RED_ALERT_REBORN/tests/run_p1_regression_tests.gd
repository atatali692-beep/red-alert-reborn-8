extends SceneTree
## Headless P1 stabilization regression test suite covering:
## 1. BiomeManager alias resolution for tropical/strait while keeping 5 core biomes
## 2. iron_conscript prerequisite parity (iron_barracks)
## 3. iron_strait_192.json deep harbor coves inside HQ build radius, starting naval units, and stepped ramps
## 4. ProductionManager.get_available_items() deduplication and cost-ascending sorting

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")
const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var _passed: int = 0
var _failed: int = 0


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
	_check(bool(reg.call("load_all")), "P1 DataRegistry loads all catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	var world := WorldManager.new()
	world.name = "WorldManager"
	root.add_child(world)
	var bm := BuildingManager.new()
	bm.set_dependencies(reg)
	root.add_child(bm)
	var um := UnitManager.new()
	um.set_dependencies(reg, gm)
	root.add_child(um)
	var prod := ProductionManager.new()
	prod.set_dependencies(reg)
	root.add_child(prod)

	_test_p1_biome_aliases()
	_test_p1_iron_conscript_prereq(reg)
	_test_p1_iron_strait_harbors_and_ramps(reg, world, bm, um)
	_test_p1_production_sorting_and_dedup(prod)

	print("=== P1 Regression Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_p1_biome_aliases() -> void:
	var bmgr := BiomeManager.new()
	_check(bmgr.get_biome_ids().size() == 5, "P1 keeps exactly 5 core biomes (Stage 17 intact)")
	_check(bmgr.normalize_biome_id("tropical") == "archipelago", "P1 tropical biome resolves to archipelago")
	_check(bmgr.normalize_biome_id("strait") == "archipelago", "P1 strait biome resolves to archipelago")


func _test_p1_iron_conscript_prereq(reg: Node) -> void:
	var conscript: Dictionary = reg.call("get_unit", "iron_conscript")
	var striker: Dictionary = reg.call("get_unit", "aegis_striker")
	_check(str(conscript.get("prerequisite", "")) == "iron_barracks", "P1 iron_conscript requires iron_barracks")
	_check(str(striker.get("prerequisite", "")) == "aegis_barracks", "P1 aegis_striker requires aegis_barracks")


func _test_p1_iron_strait_harbors_and_ramps(
	reg: Node,
	world: WorldManager,
	bm: BuildingManager,
	um: UnitManager
) -> void:
	var map_data: Dictionary = reg.call("load_map", "iron_strait_192")
	_check(not map_data.is_empty(), "P1 iron_strait_192 loads via DataRegistry")
	if map_data.is_empty():
		return
	world.load_map_data(map_data)
	bm.clear()
	um.clear()

	# Spawn starting HQ buildings and confirm Shipyard/Dockyard can be placed immediately inside HQ build radius
	bm.spawn_building("aegis_command_hub", Vector2i(36, 142), world, "aegis_alliance")
	bm.spawn_building("iron_outpost_hq", Vector2i(144, 38), world, "iron_pact")
	var sy_def: Dictionary = reg.call("get_building", "aegis_shipyard")
	var dy_def: Dictionary = reg.call("get_building", "iron_dockyard")
	_check(
		bm.can_place_structure_def(Vector2i(39, 135), sy_def, "aegis_alliance", world),
		"P1 Aegis Shipyard is placeable immediately inside HQ build radius on iron_strait_192"
	)
	_check(
		bm.can_place_structure_def(Vector2i(142, 31), dy_def, "iron_pact", world),
		"P1 Iron Dockyard is placeable immediately inside HQ build radius on iron_strait_192"
	)

	# Verify starting patrol vessels spawn on deep navigable water
	_check(world.is_naval_cell(44, 132), "P1 Aegis patrol corvette spawn cell (44,132) is naval deep water")
	_check(world.is_naval_cell(144, 28), "P1 Iron patrol boat spawn cell (144,28) is naval deep water")

	# Verify stepped elevation 1 ramp aprons
	_check(world.get_terrain(24, 150) == WorldManager.TerrainType.RAMP and world.get_elevation(24, 150) == 1, "P1 player cliff ramp starts at elevation 1")
	_check(world.get_terrain(164, 38) == WorldManager.TerrainType.RAMP and world.get_elevation(164, 38) == 1, "P1 enemy cliff ramp starts at elevation 1")


func _test_p1_production_sorting_and_dedup(prod: ProductionManager) -> void:
	for fac in ["aegis_alliance", "iron_pact"]:
		for tab in ["building", "defense", "infantry", "vehicle", "naval", "air"]:
			var items: Array[Dictionary] = prod.get_available_items(tab, fac)
			var seen: Dictionary = {}
			var dup_ok: bool = true
			var sort_ok: bool = true
			var prev_cost: int = -1
			for item in items:
				var iid: String = str(item.get("id", ""))
				if seen.has(iid):
					dup_ok = false
				seen[iid] = true
				var c: int = int(item.get("cost", 0))
				if c < prev_cost:
					sort_ok = false
				prev_cost = c
			_check(dup_ok, "P1 %s/%s sidebar has zero duplicate items" % [fac, tab])
			_check(sort_ok, "P1 %s/%s sidebar is sorted by ascending cost" % [fac, tab])
