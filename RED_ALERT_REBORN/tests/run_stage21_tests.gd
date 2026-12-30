extends SceneTree
## Headless Stage 21 test suite validating Destructible Bridges, Naval Warfare
## (Shipyards/Dockyards on deep water, Naval production tab & water spawns,
## Stealth Submarines & Sonar detection, Destroyer depth charges, Torpedo wakes,
## HPA* land/naval bridge state sync, ground drowning vs amphibious survival,
## Engineer bridge repair, Amphibious transports, iron_strait_192 & 76 cameos).

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")
const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var _failed: int = 0
var _passed: int = 0
var _drowned_events: int = 0
var _bridge_events: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _on_unit_drowned(_uid: int, _pos: Vector2, _fac: String) -> void:
	_drowned_events += 1


func _on_bridge_changed(_cell: Vector2i, _intact: bool) -> void:
	_bridge_events += 1


func _rebuild_spatial(sp: SpatialHash2D, um: UnitManager) -> void:
	sp.clear()
	for u in um.get_all_units():
		if (
			bool(u["alive"])
			and int(u.get("garrisoned_in", -1)) < 0
			and int(u.get("inside_transport", -1)) < 0
		):
			sp.insert(int(u["id"]), u["pos"])


func _run_all() -> void:
	var reg: Node = DataRegistryScript.new()
	reg.name = "DataRegistry"
	root.add_child(reg)
	_check(bool(reg.call("load_all")), "DataRegistry loads Stage 21 catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	_test_catalog_and_atlas(reg)

	var world := WorldManager.new()
	world.name = "WorldManager"
	root.add_child(world)
	var pf := PathfindingManager.new()
	pf.name = "PathfindingManager"
	root.add_child(pf)
	var sp := SpatialHash2D.new(3.0)
	var um := UnitManager.new()
	um.set_dependencies(reg, gm)
	root.add_child(um)
	var bm := BuildingManager.new()
	bm.set_dependencies(reg)
	root.add_child(bm)
	var rm := ResourceManager.new()
	root.add_child(rm)
	var prod := ProductionManager.new()
	prod.set_dependencies(reg)
	root.add_child(prod)
	var em := EffectManager.new()
	root.add_child(em)
	var pm := ProjectileManager.new()
	root.add_child(pm)
	var cm := CombatManager.new()
	root.add_child(cm)
	var bus := CommandBus.new()
	root.add_child(bus)
	bus.set_dependencies(world, um, bm, rm, prod, em)

	world.bridge_state_changed.connect(pf.on_bridge_state_changed)
	world.bridge_state_changed.connect(_on_bridge_changed)
	um.unit_drowned.connect(_on_unit_drowned)

	_test_shipyard_and_naval_production(reg, world, pf, um, bm, rm, prod)
	_test_stealth_sonar_secondary_and_torpedo(reg, world, um, bm, em, pm, cm, sp)
	_test_amphibious_transport(um, sp, bus)
	_test_bridges_collapse_and_repair(reg, world, pf, um, bm, rm, em, pm, sp, bus)

	print("=== Stage 21 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_catalog_and_atlas(reg: Node) -> void:
	var units: Dictionary = reg.get("units")
	var buildings: Dictionary = reg.get("buildings")
	var weapons: Dictionary = reg.get("weapons")
	var warheads: Dictionary = reg.get("warheads")
	_check(units.size() >= 40, "Unit catalog expanded to at least 40 units (12 naval/amphibious)")
	_check(buildings.size() >= 36, "Building catalog expanded to at least 36 structures (+4 naval/coastal)")
	_check(weapons.size() >= 35, "Weapon catalog expanded to at least 35 weapons")
	_check(warheads.size() >= 14, "Warhead catalog expanded to at least 14 warheads")

	var torp_wh: Dictionary = reg.call("get_warhead", "torpedo")
	var dc_wh: Dictionary = reg.call("get_warhead", "depth_charge")
	_check(
		float(torp_wh.get("bridge_damage_mult", 0.0)) > 0.5 and float((dc_wh.get("verses", {}) as Dictionary).get("submarine", 0.0)) >= 1.5,
		"Torpedo & depth_charge warheads expose naval/sub/bridge multipliers"
	)

	var catalog: Array = reg.call("get_map_catalog")
	var has_strait: bool = false
	for entry in catalog:
		if str((entry as Dictionary).get("id", "")) == "iron_strait_192":
			has_strait = true
			break
	_check(has_strait and catalog.size() >= 6, "DataRegistry.MAP_CATALOG includes iron_strait_192")

	var mf: FileAccess = FileAccess.open("res://assets/sprites/icons_meta.json", FileAccess.READ)
	_check(mf != null, "icons_meta.json opens cleanly")
	if mf != null:
		var meta: Dictionary = JSON.parse_string(mf.get_as_text())
		mf.close()
		var icons: Dictionary = meta.get("icons", {})
		var missing: int = 0
		for k in units.keys() + buildings.keys():
			if not icons.has(k):
				missing += 1
		var size_arr: Array = meta.get("size", [0, 0])
		var aw: int = int(size_arr[0]) if size_arr.size() >= 2 else 0
		var ah: int = int(size_arr[1]) if size_arr.size() >= 2 else 0
		_check(aw >= 2048 and ah >= 1024, "Cameo atlas upgraded to POT 2048x1024+")
		_check(icons.size() >= 76 and missing == 0, "All 76 units & buildings have direct cameo icons")


func _test_shipyard_and_naval_production(
	reg: Node,
	world: WorldManager,
	pf: PathfindingManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	prod: ProductionManager
) -> void:
	var map_data: Dictionary = reg.call("load_map", "iron_strait_192")
	_check(world.load_map_data(map_data), "iron_strait_192 loads into WorldManager")
	_check(world.width == 192 and world.height == 192, "iron_strait_192 dimensions are 192x192")
	pf.setup(world)
	rm.reset(world, 9000, "aegis_alliance", "iron_pact")
	um.clear()
	bm.clear()
	prod.reset()

	# Verify shoreline depth tiers & bridges on iron_strait_192
	_check(world.get_water_depth(103, 145) >= 2, "Open strait off eastern shore has deep water (>= 2)")
	_check(world.get_terrain(95, 126) == WorldManager.TerrainType.BRIDGE, "iron_strait_192 places intact bridge lanes")

	# Coastal Command Hub at (95, 145) + Power Core prerequisite at (92, 145)
	var coastal_hq: int = bm.spawn_building("aegis_command_hub", Vector2i(95, 145), world, "aegis_alliance")
	var coastal_pwr: int = bm.spawn_building("aegis_power_core", Vector2i(92, 145), world, "aegis_alliance")
	_check(coastal_hq > 0 and coastal_pwr > 0, "Coastal Command Hub and Power Core spawned near shoreline")
	var shipyard_def: Dictionary = reg.call("get_building", "aegis_shipyard")
	_check(not bm.can_place_structure_def(Vector2i(86, 145), shipyard_def, "aegis_alliance", world), "Shipyard rejected on solid land")
	_check(not world.is_water_placement_valid(Vector2i(100, 145), Vector2i(3, 3), 2), "Shipyard rejected on shallow/land shoreline")
	_check(bm.can_place_structure_def(Vector2i(103, 144), shipyard_def, "aegis_alliance", world), "Shipyard allowed on deep water within coastal build radius")

	# Place Shipyard via ProductionManager naval build & train Corvette from "naval" tab
	_check(prod.queue_item("building", "aegis_shipyard", "aegis_alliance", bm), "Shipyard queues under building tab")
	for _i in range(80):
		prod.step(0.25, world, um, bm, rm)
		if prod.get_ready_building("aegis_alliance") == "aegis_shipyard":
			break
	_check(prod.get_ready_building("aegis_alliance") == "aegis_shipyard", "Shipyard completes ready state")
	var sy_id: int = prod.place_ready_building("aegis_alliance", Vector2i(103, 144), world, bm, um, "building")
	_check(sy_id > 0 and bm.has_building_type("aegis_shipyard", "aegis_alliance"), "ProductionManager places Shipyard on deep water")

	var nav_cell: Vector2i = bm.get_naval_spawn_cell_near(sy_id, world)
	_check(world.is_naval_cell(nav_cell.x, nav_cell.y), "get_naval_spawn_cell_near picks adjacent open water")

	_check(ProductionManager.TABS.has("naval"), "ProductionManager.TABS exposes naval queue tab")
	_check(prod.queue_item("naval", "aegis_corvette", "aegis_alliance", bm), "Corvette queues under naval production tab")
	var trained_before: int = um.count_alive("aegis_alliance")
	for _j in range(60):
		prod.step(0.25, world, um, bm, rm)
		if um.count_alive("aegis_alliance") > trained_before:
			break
	_check(um.count_alive("aegis_alliance") == trained_before + 1, "Naval tab trains Corvette at Shipyard")
	var spawned_corv: Dictionary = um.get_all_units().back() if not um.get_all_units().is_empty() else {}
	var sc_cell := Vector2i(
		int(round(float(spawned_corv.get("pos", Vector2.ZERO).x))),
		int(round(float(spawned_corv.get("pos", Vector2.ZERO).y)))
	)
	_check(
		str(spawned_corv.get("type_id", "")) == "aegis_corvette" and world.is_naval_cell(sc_cell.x, sc_cell.y),
		"Trained Corvette spawns in open water"
	)

	# Naval A* pathfinding across strait
	var sea_path: PackedVector2Array = pf.find_path(Vector2(107.0, 145.0), Vector2(115.0, 128.0), PathfindingManager.Domain.NAVAL)
	_check(sea_path.size() >= 2, "PathfindingManager routes naval ships across open strait")


func _test_stealth_sonar_secondary_and_torpedo(
	reg: Node,
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	em: EffectManager,
	pm: ProjectileManager,
	cm: CombatManager,
	sp: SpatialHash2D
) -> void:
	um.clear()
	pm.clear()
	em.clear()

	# Open deep water zone on iron_strait_192 at y=130, x=110..124
	var sub_id: int = um.spawn_unit("iron_kraken_sub", Vector2i(110, 130), "iron_pact")
	var tank_id: int = um.spawn_unit("aegis_vanguard", Vector2i(100, 146), "aegis_alliance")
	um.get_unit(sub_id)["cooldown"] = 99.0
	um.get_unit(tank_id)["cooldown"] = 99.0
	um.step_sonar_detection(0.1)
	_check(um.is_unit_stealthed_from(um.get_unit(sub_id), "aegis_alliance"), "Submerged Kraken Sub starts stealthed from Aegis without sonar")

	# Spawn Aegis Destroyer inside sonar range (9.0) and depth charge range (6.8)
	var dest_id: int = um.spawn_unit("aegis_destroyer", Vector2i(115, 130), "aegis_alliance")
	um.step_sonar_detection(0.1)
	_check(dest_id > 0 and not um.is_unit_stealthed_from(um.get_unit(sub_id), "aegis_alliance"), "Destroyer sonar detects stealthed submarine")
	_check(bool(um.get_unit(sub_id).get("detected_by_enemy", false)), "Detected submarine flagged detected_by_enemy = true")

	var sub_hp0: float = float(um.get_unit(sub_id)["hp"])
	var fired_dc: bool = false
	_rebuild_spatial(sp, um)
	# Step 14 combat ticks (1.4s) so Destroyer acquires sub, rotates turret, and fires secondary depth_charge_mortar
	for t in range(14):
		um.step_sonar_detection(0.1)
		cm.step(0.1, t, um, bm, pm, em, sp, world, null)
		pm.step(0.1, um, bm, em, sp, world)
		if float(um.get_unit(sub_id)["hp"]) < sub_hp0:
			fired_dc = true
			break
		if pm.get_active_count() > 0:
			fired_dc = true
	for _k in range(12):
		pm.step(0.1, um, bm, em, sp, world)
	_check(fired_dc and float(um.get_unit(sub_id)["hp"]) < sub_hp0, "Destroyer auto-switches to secondary depth_charge_mortar and damages sub")

	# Submarine stealth_reveal_on_fire & torpedo water_wake check
	var sub2: int = um.spawn_unit("aegis_phantom_sub", Vector2i(124, 130), "aegis_alliance")
	var target_boat: int = um.spawn_unit("iron_patrol_boat", Vector2i(129, 130), "iron_pact")
	um.get_unit(sub2)["cooldown"] = 0.0
	um.get_unit(sub2)["facing"] = 0.0
	um.get_unit(sub2)["turret_angle"] = 0.0
	um.get_unit(target_boat)["cooldown"] = 99.0
	pm.clear()
	em.clear()
	_rebuild_spatial(sp, um)
	for t2 in range(6):
		um.step_sonar_detection(0.05)
		cm.step(0.05, t2, um, bm, pm, em, sp, world, null)
		if float(um.get_unit(sub2).get("stealth_reveal_timer", 0.0)) > 0.0:
			break
	# Also verify torpedo wake spawning directly over multiple projectile steps
	var torp_w: Dictionary = reg.call("get_weapon", "torpedo_tube")
	pm.spawn(Vector2(124.0, 130.0), Vector2(129.0, 130.0), "unit", target_boat, "aegis_alliance", torp_w, sub2, 1.0)
	pm.step(0.1, um, bm, em, sp, world)
	pm.step(0.1, um, bm, em, sp, world)
	var has_wake: bool = false
	for fx in em.get_effects():
		if str(fx.get("kind", "")) == "water_wake":
			has_wake = true
			break
	_check(float(um.get_unit(sub2).get("stealth_reveal_timer", 0.0)) > 0.0, "Submarine firing activates stealth_reveal_timer")
	_check(has_wake, "Torpedo flight spawns pooled cyan water_wake effects")


func _test_amphibious_transport(
	um: UnitManager, sp: SpatialHash2D, bus: CommandBus
) -> void:
	var lander_id: int = um.spawn_unit("aegis_hover_lander", Vector2i(88, 146), "aegis_alliance")
	var inf_id: int = um.spawn_unit("aegis_striker", Vector2i(89, 146), "aegis_alliance")
	bus.enqueue("load_transport", "aegis_alliance", {"transport_id": lander_id, "passenger_id": inf_id})
	var exec_load: int = bus.flush(1)
	_check(
		exec_load == 1 and int(um.get_unit(inf_id).get("inside_transport", -1)) == lander_id,
		"CommandBus load_transport embarks infantry into Hover Lander"
	)
	_check((um.get_unit(lander_id).get("passengers", []) as Array).size() == 1, "Hover Lander passenger roster tracks embarked infantry")

	_rebuild_spatial(sp, um)
	var near_ids: Array[int] = []
	sp.query_radius(Vector2(88.0, 146.0), 2.5, near_ids)
	_check(not near_ids.has(inf_id), "Embarked passenger excluded from SpatialHash2D")

	bus.enqueue("unload_transport", "aegis_alliance", {"transport_id": lander_id})
	var exec_unload: int = bus.flush(2)
	_check(
		exec_unload == 1 and int(um.get_unit(inf_id).get("inside_transport", -1)) == -1,
		"CommandBus unload_transport disembarks infantry safely onto passable tile"
	)
	_check((um.get_unit(lander_id).get("passengers", []) as Array).is_empty(), "Hover Lander passenger list clears after disembark")


func _test_bridges_collapse_and_repair(
	reg: Node,
	world: WorldManager,
	pf: PathfindingManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	em: EffectManager,
	pm: ProjectileManager,
	sp: SpatialHash2D,
	bus: CommandBus
) -> void:
	world.build_stage1_map(32, 32)
	pf.setup(world)
	um.clear()
	bm.clear()
	pm.clear()
	rm.reset(world, 5000, "aegis_alliance", "iron_pact")
	_drowned_events = 0
	_bridge_events = 0

	var b_cell := Vector2i(13, 16)
	_check(world.get_terrain(b_cell.x, b_cell.y) == WorldManager.TerrainType.BRIDGE, "Stage1 bridge cell (13,16) starts intact")
	_check(is_equal_approx(world.get_bridge_hp(b_cell.x, b_cell.y), WorldManager.BRIDGE_MAX_HP), "Bridge cell starts at full BRIDGE_MAX_HP")
	_check(world.is_walkable_cell(b_cell.x, b_cell.y) and not world.is_naval_cell(b_cell.x, b_cell.y), "Intact bridge is land-walkable and blocks ships")

	# Ground unit vs amphibious unit standing on bridge cell
	var tank_on_b: int = um.spawn_unit("aegis_vanguard", b_cell, "aegis_alliance")
	var amphib_on_b: int = um.spawn_unit("aegis_hover_lander", b_cell, "aegis_alliance")

	# Artillery shell destroys bridge cell via splash damage + world_ref propagation
	var how_w: Dictionary = reg.call("get_weapon", "iron_howitzer")
	pm.spawn(Vector2(20.0, 16.0), Vector2(float(b_cell.x), float(b_cell.y)), "ground", -1, "iron_pact", how_w, -1, 6.0)
	for _i in range(25):
		pm.step(0.1, um, bm, em, sp, world)

	_check(world.get_terrain(b_cell.x, b_cell.y) == WorldManager.TerrainType.WATER, "HE artillery collapses bridge cell into WATER")
	_check(_bridge_events >= 1 and is_equal_approx(world.get_bridge_hp(b_cell.x, b_cell.y), 0.0), "Destroyed bridge emits bridge_state_changed and sets HP = 0")
	_check(not world.is_walkable_cell(b_cell.x, b_cell.y) and world.is_naval_cell(b_cell.x, b_cell.y), "Collapsed bridge becomes naval-passable & blocks ground units")
	_check(_drowned_events >= 1 and not um.get_unit(tank_on_b)["alive"], "Ground tank on collapsed bridge drowns via unit_drowned")
	_check(bool(um.get_unit(amphib_on_b)["alive"]), "Amphibious Hover Lander survives bridge collapse")

	# Verify Engineer bridge repair via CommandBus restores bridge + PathfindingManager
	var eng_id: int = um.spawn_unit("aegis_engineer", Vector2i(13, 15), "aegis_alliance")
	bus.enqueue("repair_bridge", "aegis_alliance", {"unit_id": eng_id, "cell": b_cell})
	var exec_rep: int = bus.flush(3)
	_check(exec_rep == 1 and world.get_terrain(b_cell.x, b_cell.y) == WorldManager.TerrainType.BRIDGE, "CommandBus repair_bridge restores collapsed bridge")
	_check(is_equal_approx(world.get_bridge_hp(b_cell.x, b_cell.y), WorldManager.BRIDGE_MAX_HP), "Repaired bridge resets to full BRIDGE_MAX_HP")
	_check(world.is_walkable_cell(b_cell.x, b_cell.y) and not um.get_unit(eng_id)["alive"], "Repaired bridge is walkable again and Engineer is consumed")
	_check(pf.find_abstract_chunk_path(Vector2(13.0, 14.0), Vector2(13.0, 18.0), PathfindingManager.Domain.VEHICLE).size() >= 1, "PathfindingManager abstract graph updates after bridge repair")
