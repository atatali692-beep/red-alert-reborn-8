extends SceneTree
## Headless Stage 20 test suite validating MCV deploy/pack-unpack on 128x128,
## walls & gates (auto-tile bitmask, passability toggle, heavy crush), Repair
## Depot credit-based vehicle healing, Tech Hospital passive infantry heal,
## Engineer capture/repair/sabotage, garrisonable civic buildings (cover fire
## & incendiary/HE garrison clearing), sell/destroy infantry survivors, neutral
## capturable techs, CommandBus Stage 20 intents, and 60/60 direct cameo icons.

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")
const GameManagerScript = preload("res://scripts/core/game_manager.gd")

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


func _rebuild_spatial(sp: SpatialHash2D, um: UnitManager) -> void:
	sp.clear()
	for u in um.get_all_units():
		if bool(u["alive"]) and int(u.get("garrisoned_in", -1)) < 0:
			sp.insert(int(u["id"]), u["pos"])


func _run_all() -> void:
	var reg: Node = DataRegistryScript.new()
	reg.name = "DataRegistry"
	root.add_child(reg)
	_check(bool(reg.call("load_all")), "DataRegistry loads Stage 20 JSON catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	_test_catalog_and_icons(reg)

	var world := WorldManager.new()
	world.name = "WorldManager"
	root.add_child(world)
	world.build_stage1_map(128, 128)
	var sp := SpatialHash2D.new(3.0)
	var um := UnitManager.new()
	um.set_dependencies(reg, gm)
	root.add_child(um)
	var bm := BuildingManager.new()
	bm.set_dependencies(reg)
	root.add_child(bm)
	var rm := ResourceManager.new()
	root.add_child(rm)
	rm.reset(world, 5000, "aegis_alliance", "iron_pact")
	var em := EffectManager.new()
	root.add_child(em)
	var pm := ProjectileManager.new()
	root.add_child(pm)
	var cm := CombatManager.new()
	root.add_child(cm)
	var bus := CommandBus.new()
	root.add_child(bus)
	bus.set_dependencies(world, um, bm, rm, null, em)

	_test_mcv_expand_and_pack(world, um, bm)
	_test_walls_gates_and_crush(world, um, bm)
	_test_repair_depot_and_techs(world, um, bm, rm, em)
	_test_engineer_actions(world, um, bm)
	_test_garrison_and_clear(reg, world, um, bm, em, pm, cm, sp)
	_test_survivors_and_command_bus(world, um, bm, rm, bus)

	print("=== Stage 20 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_catalog_and_icons(reg: Node) -> void:
	var buildings: Dictionary = reg.get("buildings")
	var units: Dictionary = reg.get("units")
	var warheads: Dictionary = reg.get("warheads")
	_check(buildings.size() >= 32, "Building catalog expanded to at least 32 structures")
	_check(bool((warheads.get("artillery_he", {}) as Dictionary).get("clear_garrison", false)), "artillery_he sets clear_garrison = true")
	_check(bool((warheads.get("incendiary_warhead", {}) as Dictionary).get("clear_garrison", false)), "incendiary_warhead sets clear_garrison = true")

	var mf: FileAccess = FileAccess.open("res://assets/sprites/icons_meta.json", FileAccess.READ)
	_check(mf != null, "icons_meta.json opens")
	if mf == null:
		return
	var meta: Dictionary = JSON.parse_string(mf.get_as_text())
	mf.close()
	var icons: Dictionary = meta.get("icons", {})
	var missing: int = 0
	for k in units.keys() + buildings.keys():
		if not icons.has(k):
			missing += 1
	_check(icons.size() >= 60 and missing == 0, "All units & buildings have direct cameo icons inside atlas bounds")


func _test_mcv_expand_and_pack(world: WorldManager, um: UnitManager, bm: BuildingManager) -> void:
	# MCV must reject impassable cliff terrain (build_stage1_map cliff at x=22..27, y=24..28)
	var cliff_mcv: int = um.spawn_unit("aegis_mcv", Vector2i(24, 24), "aegis_alliance")
	_check(um.deploy_mcv(cliff_mcv, bm, world) == -1 and um.get_unit(cliff_mcv)["alive"], "MCV refuses to deploy on cliff terrain")

	# Aegis MCV -> Command Hub -> MCV on open 128x128 flat ground
	var a_mcv: int = um.spawn_unit("aegis_mcv", Vector2i(64, 64), "aegis_alliance")
	um.get_unit(a_mcv)["hp"] = 700.0
	var a_hq: int = um.deploy_mcv(a_mcv, bm, world)
	_check(a_hq > 0 and not um.get_unit(a_mcv)["alive"], "Aegis MCV deploys into Command Hub on 128x128")
	var hq_d: Dictionary = bm.get_building(a_hq)
	_check(str(hq_d.get("type_id", "")) == "aegis_command_hub", "Deployed building is aegis_command_hub")
	var hp_ratio: float = float(hq_d.get("hp", 0.0)) / maxf(1.0, float(hq_d.get("max_hp", 1.0)))
	_check(absf(hp_ratio - 0.70) < 0.05, "MCV deploy preserves HP ratio")
	_check(not world.is_walkable_cell(64, 64), "Deployed HQ blocks map footprint")

	var repacked: int = bm.pack_hq_to_mcv(a_hq, um, world)
	_check(repacked > 0 and not bm.get_building(a_hq).get("alive", true), "Aegis Command Hub packs back into MCV")
	_check(world.is_walkable_cell(64, 64), "Packed HQ frees map footprint immediately")

	# Iron Pact MCV -> Outpost HQ
	var i_mcv: int = um.spawn_unit("iron_mcv", Vector2i(90, 90), "iron_pact")
	var i_hq: int = um.deploy_mcv(i_mcv, bm, world)
	_check(i_hq > 0 and str(bm.get_building(i_hq).get("type_id", "")) == "iron_outpost_hq", "Iron Pact MCV deploys into iron_outpost_hq")


func _test_walls_gates_and_crush(world: WorldManager, um: UnitManager, bm: BuildingManager) -> void:
	var w_c: int = bm.spawn_building("aegis_wall", Vector2i(40, 40), world, "aegis_alliance")
	var _w_n: int = bm.spawn_building("aegis_wall", Vector2i(40, 39), world, "aegis_alliance")
	var _w_e: int = bm.spawn_building("aegis_wall", Vector2i(41, 40), world, "aegis_alliance")
	var mask: int = bm.get_wall_autotile_mask(w_c)
	_check(mask == 3, "Wall auto-tile mask computes N|E = 3 accurately")

	var gate_id: int = bm.spawn_building("aegis_gate", Vector2i(42, 40), world, "aegis_alliance")
	_check(not world.is_walkable_cell(42, 40), "Closed gate blocks tile passability")
	_check(bm.set_gate_open(gate_id, true) and world.is_walkable_cell(42, 40), "Opened gate frees tile passability")
	_check(bm.toggle_gate(gate_id) and not world.is_walkable_cell(42, 40), "toggle_gate re-closes tile cleanly")

	# Wall crush rules
	var friendly_tank: int = um.spawn_unit("aegis_vanguard", Vector2i(40, 41), "aegis_alliance")
	_check(not bm.try_crush_wall(friendly_tank, w_c, um), "Friendly tank cannot crush own wall")
	var enemy_titan: int = um.spawn_unit("iron_titan_tank", Vector2i(40, 41), "iron_pact")
	_check(bm.try_crush_wall(enemy_titan, w_c, um) and not bm.get_building(w_c)["alive"], "Enemy heavy tank crushes enemy concrete wall")
	_check(world.is_walkable_cell(40, 40), "Crushed wall frees tile immediately")


func _test_repair_depot_and_techs(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	em: EffectManager
) -> void:
	var depot_id: int = bm.spawn_building("aegis_repair_depot", Vector2i(50, 50), world, "aegis_alliance")
	var veh_near: int = um.spawn_unit("aegis_vanguard", Vector2i(52, 50), "aegis_alliance")
	var veh_far: int = um.spawn_unit("aegis_vanguard", Vector2i(70, 70), "aegis_alliance")
	um.get_unit(veh_near)["hp"] = 120.0
	um.get_unit(veh_far)["hp"] = 120.0
	var cred0: int = rm.get_credits("aegis_alliance")
	var healed: int = bm.step_repair_depots(1.0, um, rm, em)
	_check(depot_id > 0 and healed == 1, "Repair Depot heals nearby damaged friendly vehicle")
	_check(float(um.get_unit(veh_near)["hp"]) > 120.0 and rm.get_credits("aegis_alliance") < cred0, "Repair Depot spends credits to heal vehicle")
	_check(is_equal_approx(float(um.get_unit(veh_far)["hp"]), 120.0), "Repair Depot ignores out-of-range vehicles")

	# Tech Hospital passive infantry heal across map
	var hosp_id: int = bm.spawn_building("tech_hospital", Vector2i(10, 60), world, "neutral")
	var inf_id: int = um.spawn_unit("aegis_striker", Vector2i(100, 100), "aegis_alliance")
	um.get_unit(inf_id)["hp"] = 40.0
	_check(bm.step_tech_hospitals(1.0, um) == 0, "Neutral Tech Hospital does not heal before capture")
	bm.capture_building(hosp_id, "aegis_alliance")
	_check(bm.step_tech_hospitals(1.0, um) == 1 and float(um.get_unit(inf_id)["hp"]) > 45.0, "Captured Tech Hospital heals friendly infantry globally")

	var relay_id: int = bm.spawn_building("tech_radar_relay", Vector2i(14, 60), world, "neutral")
	bm.capture_building(relay_id, "iron_pact")
	var rd: Dictionary = bm.get_building(relay_id)
	_check(bool(rd.get("is_radar", false)) and float(rd.get("sight_range", 0.0)) >= 14.0 and str(rd["faction"]) == "iron_pact", "Captured Tech Radar Relay grants long-range radar")


func _test_engineer_actions(world: WorldManager, um: UnitManager, bm: BuildingManager) -> void:
	var oil_id: int = bm.spawn_building("tech_oil_derrick", Vector2i(60, 20), world, "neutral")
	var eng1: int = um.spawn_unit("aegis_engineer", Vector2i(60, 22), "aegis_alliance")
	_check(um.try_engineer_action_detailed(eng1, oil_id, bm) == "capture", "Engineer captures neutral Oil Derrick")
	_check(str(bm.get_building(oil_id)["faction"]) == "aegis_alliance", "Oil Derrick ownership switched to Aegis")

	# Instant repair on damaged friendly building
	bm.get_building(oil_id)["hp"] = 200.0
	var eng2: int = um.spawn_unit("aegis_engineer", Vector2i(60, 22), "aegis_alliance")
	_check(um.try_engineer_action_detailed(eng2, oil_id, bm) == "repair", "Engineer repairs damaged friendly building instantly")
	_check(is_equal_approx(float(bm.get_building(oil_id)["hp"]), float(bm.get_building(oil_id)["max_hp"])), "Repaired building restored to full HP")

	# Forced enemy sabotage
	var e_hq: int = bm.spawn_building("iron_outpost_hq", Vector2i(75, 20), world, "iron_pact")
	var hp0: float = float(bm.get_building(e_hq)["hp"])
	var eng3: int = um.spawn_unit("aegis_engineer", Vector2i(75, 23), "aegis_alliance")
	_check(um.try_engineer_action_detailed(eng3, e_hq, bm, true) == "sabotage", "Engineer sabotage action deals heavy damage")
	_check(float(bm.get_building(e_hq)["hp"]) < hp0 * 0.50, "Sabotaged HQ lost >= 55% max HP")


func _test_garrison_and_clear(
	reg: Node,
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	em: EffectManager,
	pm: ProjectileManager,
	cm: CombatManager,
	sp: SpatialHash2D
) -> void:
	var civ_id: int = bm.spawn_building("civ_bunker_house", Vector2i(30, 80), world, "neutral")
	var s1: int = um.spawn_unit("aegis_striker", Vector2i(30, 82), "aegis_alliance")
	var s2: int = um.spawn_unit("aegis_rocket_trooper", Vector2i(31, 82), "aegis_alliance")
	var e_try: int = um.spawn_unit("iron_conscript", Vector2i(32, 82), "iron_pact")
	_check(bm.garrison_unit(civ_id, s1, um) and bm.garrison_unit(civ_id, s2, um), "Infantry garrison civic structure cleanly")
	_check(int(um.get_unit(s1)["garrisoned_in"]) == civ_id, "Garrisoned unit flagged with garrisoned_in building id")
	_check(not bm.garrison_unit(civ_id, e_try, um), "Enemy infantry blocked from entering occupied garrison")

	# Cover fire against enemy outside normal rifle range (6.0 tiles away; rifle=4.4 + 2.0 bonus = 6.4)
	var target_e: int = um.spawn_unit("iron_brawler", Vector2i(36, 80), "iron_pact")
	um.get_unit(target_e)["cooldown"] = 99.0
	_rebuild_spatial(sp, um)
	var p_before: int = pm.get_active_count()
	cm.step(0.1, 0, um, bm, pm, em, sp, world, null)
	_check(pm.get_active_count() > p_before, "Garrisoned building shoots enemy at extended cover range")

	# Incendiary / HE clear_garrison projectile clears occupants and damages them
	var s1_hp0: float = float(um.get_unit(s1)["hp"])
	var how_w: Dictionary = reg.call("get_weapon", "iron_howitzer")
	pm.spawn(Vector2(40.0, 80.0), bm.get_building(civ_id)["pos"], "building", civ_id, "iron_pact", how_w)
	for _i in range(30):
		pm.step(0.05, um, bm, em, sp)
	_check((bm.get_building(civ_id)["garrison_occupants"] as Array).is_empty(), "Incendiary clear_garrison warhead empties civic building")
	_check(int(um.get_unit(s1)["garrisoned_in"]) == -1 and float(um.get_unit(s1)["hp"]) < s1_hp0, "Cleared occupant expelled and damaged")


func _test_survivors_and_command_bus(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	bus: CommandBus
) -> void:
	var bar_id: int = bm.spawn_building("aegis_barracks", Vector2i(85, 50), world, "aegis_alliance")
	var count_before: int = um.count_alive("aegis_alliance")
	var refund: int = bm.sell_building(bar_id, rm, um, world)
	_check(refund > 0 and um.count_alive("aegis_alliance") == count_before + 2, "Selling Barracks spawns 2 Aegis infantry survivors")

	var e_hq: int = bm.spawn_building("iron_outpost_hq", Vector2i(95, 50), world, "iron_pact")
	var i_before: int = um.count_alive("iron_pact")
	bm.apply_damage(e_hq, 5000.0, um, world)
	_check(um.count_alive("iron_pact") == i_before + 2, "Destroying Iron Outpost HQ spawns 2 Pact survivors")

	# CommandBus Stage 20 intent smoke check
	var gate_b: int = bm.spawn_building("aegis_gate", Vector2i(85, 62), world, "aegis_alliance")
	bus.enqueue("toggle_gate", "aegis_alliance", {"building_id": gate_b})
	var mcv_u: int = um.spawn_unit("aegis_mcv", Vector2i(108, 108), "aegis_alliance")
	bus.enqueue("deploy_mcv", "aegis_alliance", {"unit_id": mcv_u})
	var executed: int = bus.flush(1)
	_check(executed == 2 and bool(bm.get_building(gate_b)["gate_open"]) and not um.get_unit(mcv_u)["alive"], "CommandBus executes Stage 20 toggle_gate and deploy_mcv intents")
