extends SceneTree
## Headless Stage 23 test suite validating Economy Depth:
## Gems vs Gold (2x value, non-regrowing Gems), Storage Silos (cap enforcement,
## overflow signal, resume on placement), Ore Purifier (+25% yield),
## Industrial Plant (-25% vehicle & naval cost), 6 harvesters across 2 refineries
## without deadlock, Phase vs Siege Harvester asymmetry, and CommandBus/Selection
## harvest_patch & force_dump orders.

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")
const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var _failed: int = 0
var _passed: int = 0
var _storage_full_events: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _on_storage_full(_faction_id: String) -> void:
	_storage_full_events += 1


func _rebuild_spatial(sp: SpatialHash2D, um: UnitManager) -> void:
	sp.clear()
	for u in um.get_all_units():
		if bool(u["alive"]) and int(u.get("garrisoned_in", -1)) < 0:
			sp.insert(int(u["id"]), u["pos"])


func _paint_ore_cell(
	world: WorldManager, cx: int, cy: int, amount: int, is_gem: bool
) -> void:
	if not world.in_bounds(cx, cy):
		return
	var idx: int = cy * world.width + cx
	world.terrain[idx] = WorldManager.TerrainType.GRASS
	world.ore_type[idx] = WorldManager.ORE_GEMS if is_gem else WorldManager.ORE_GOLD
	world.set_ore_amount(cx, cy, amount)


func _setup_open_map(world: WorldManager, w: int, h: int) -> void:
	world.load_map_data({
		"map_id": "stage23_arena",
		"title": "Stage 23 Arena",
		"width": w,
		"height": h,
		"features": [],
	})


func _run_all() -> void:
	var reg: Node = DataRegistryScript.new()
	reg.name = "DataRegistry"
	root.add_child(reg)
	_check(bool(reg.call("load_all")), "DataRegistry loads Stage 23 catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	_test_catalog_and_cameos(reg)

	var world := WorldManager.new()
	world.name = "WorldManager"
	root.add_child(world)
	var sp := SpatialHash2D.new(3.5)
	var um := UnitManager.new()
	um.set_dependencies(reg, gm)
	root.add_child(um)
	var bm := BuildingManager.new()
	bm.set_dependencies(reg)
	root.add_child(bm)
	var rm := ResourceManager.new()
	rm.set_dependencies(gm)
	rm.storage_full.connect(_on_storage_full)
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

	_test_gems_and_regrowth(reg, world, um, bm, rm)
	_test_silos_purifier_and_industrial_plant(world, um, bm, rm, prod)
	_test_six_harvesters_two_refineries(world, um, bm, rm, sp)
	_test_harvester_asymmetry_and_commands(world, um, bm, rm, em, pm, cm, bus, sp)

	print("=== Stage 23 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_catalog_and_cameos(reg: Node) -> void:
	var buildings: Dictionary = reg.get("buildings")
	var units: Dictionary = reg.get("units")
	_check(buildings.size() >= 42, "Building catalog expanded to >= 42 structures (Silos + Boosters)")
	_check(units.size() >= 48, "Unit catalog maintains 48 combat & harvester units")

	for bid in ["aegis_silo", "iron_silo"]:
		var bdef: Dictionary = reg.call("get_building", bid)
		_check(
			int(bdef.get("storage_bonus", 0)) == 2500 and bool(bdef.get("is_silo", false)),
			"Silo %s provides +2500 ore storage capacity" % bid
		)

	var pur: Dictionary = reg.call("get_building", "aegis_ore_purifier")
	_check(
		is_equal_approx(float(pur.get("ore_yield_bonus", 0.0)), 0.25),
		"Aegis Ore Purifier grants +25% ore yield multiplier"
	)

	var ind: Dictionary = reg.call("get_building", "iron_industrial_plant")
	_check(
		is_equal_approx(float(ind.get("vehicle_naval_cost_discount", 0.0)), 0.25),
		"Iron Industrial Plant grants -25% vehicle & naval cost discount"
	)

	var a_harv: Dictionary = reg.call("get_unit", "aegis_harvester")
	var i_harv: Dictionary = reg.call("get_unit", "iron_harvester")
	_check(
		float(a_harv.get("max_shield", 0.0)) >= 200.0 and float(a_harv.get("unload_mult", 1.0)) >= 1.4,
		"Phase Harvester has energy shield (200) and fast unload multiplier"
	)
	_check(
		float(i_harv.get("max_hp", 0.0)) >= 800.0
		and float(i_harv.get("cargo_capacity", 0.0)) >= 600.0
		and str(i_harv.get("weapon_id", "")) == "pact_harvester_mg",
		"Siege Harvester has armored 820 HP, 600 cargo capacity, and autocannon defense"
	)

	var f := FileAccess.open("res://assets/sprites/icons_meta.json", FileAccess.READ)
	_check(f != null, "icons_meta.json exists for Stage 23 cameos")
	if f != null:
		var meta: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		var icons: Dictionary = meta.get("icons", {}) if typeof(meta) == TYPE_DICTIONARY else {}
		_check(icons.size() >= 90, "Cameo atlas contains >= 90 icons (got %d)" % icons.size())
		for new_id in ["aegis_silo", "iron_silo", "aegis_ore_purifier", "iron_industrial_plant"]:
			_check(icons.has(new_id), "Cameo icon baked for %s" % new_id)


func _test_gems_and_regrowth(
	reg: Node, world: WorldManager, um: UnitManager, bm: BuildingManager, rm: ResourceManager
) -> void:
	for map_id in ["crescent_delta_128", "stormwake_theater_192", "iron_strait_192"]:
		var mdata: Dictionary = reg.call("load_map", map_id)
		world.load_map_data(mdata)
		_check(
			world.gem_cells.size() > 0,
			"Map %s spawns high-value Gem fields (%d cells)" % [map_id, world.gem_cells.size()]
		)

	_setup_open_map(world, 32, 32)
	_paint_ore_cell(world, 10, 10, 600, true)
	_paint_ore_cell(world, 14, 10, 600, false)

	_check(is_equal_approx(world.get_ore_value_mult(10, 10), 2.0), "Gem cell carries 2.0x credit multiplier")
	_check(is_equal_approx(world.get_ore_value_mult(14, 10), 1.0), "Gold cell carries 1.0x credit multiplier")

	rm.reset(world, 1000, "aegis_alliance", "iron_pact")
	world.set_ore_amount(10, 10, 200)
	world.set_ore_amount(14, 10, 200)
	rm.step(12.5, world, um, bm)
	_check(world.get_ore_amount(10, 10) == 200, "Gem cells do NOT regrow over time")
	_check(world.get_ore_amount(14, 10) > 200, "Gold ore cells regrow normally over time")


func _test_silos_purifier_and_industrial_plant(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	prod: ProductionManager
) -> void:
	_setup_open_map(world, 32, 32)
	_paint_ore_cell(world, 20, 12, 900, false)

	um.clear()
	bm.clear()
	prod.reset()
	_storage_full_events = 0

	bm.spawn_building("aegis_command_hub", Vector2i(6, 10), world, "aegis_alliance")
	var ref_id: int = bm.spawn_building("aegis_refinery", Vector2i(10, 10), world, "aegis_alliance")
	_check(ref_id > 0, "Spawned Aegis Refinery for Silo & Booster tests")
	_check(
		rm.get_storage_capacity("aegis_alliance", bm) == 6000,
		"HQ (3000) + Refinery (3000) establish 6000 base Silo cap"
	)

	rm.reset(world, 5900, "aegis_alliance", "iron_pact")
	var harv_id: int = um.spawn_unit("aegis_harvester", Vector2i(13, 11), "aegis_alliance")
	var hd: Dictionary = rm.call("_ensure_harvester_entry", um.get_unit(harv_id))
	hd["cargo"] = 400.0
	hd["state"] = "unloading"
	hd["drop_building_id"] = ref_id
	for _i in range(20):
		rm.step(0.1, world, um, bm)

	_check(rm.get_credits("aegis_alliance") == 6000, "Credits stop precisely at 6000 storage cap")
	_check(rm.is_storage_full("aegis_alliance", bm), "is_storage_full() reports true at 6000/6000")
	_check(_storage_full_events >= 1, "storage_full signal fired when refinery hit cap")
	_check(rm.get_harvester_cargo(harv_id) >= 295.0, "Harvester preserves remaining cargo while waiting for Silo space")

	var silo_id: int = bm.spawn_building("aegis_silo", Vector2i(6, 15), world, "aegis_alliance")
	_check(silo_id > 0 and rm.get_storage_capacity("aegis_alliance", bm) == 8500, "Aegis Silo expands storage cap to 8500")
	for _i in range(20):
		rm.step(0.1, world, um, bm)
	_check(rm.get_credits("aegis_alliance") > 6150, "Unloading resumes immediately once Silo increases cap")
	_check(not rm.is_storage_full("aegis_alliance", bm), "Storage full warning clears after adding Silo")

	# Ore Purifier +25% bonus test
	var base_yield_mult: float = bm.get_ore_yield_building_mult("aegis_alliance")
	bm.spawn_building("aegis_ore_purifier", Vector2i(15, 15), world, "aegis_alliance")
	var pur_yield_mult: float = bm.get_ore_yield_building_mult("aegis_alliance")
	_check(
		is_equal_approx(base_yield_mult, 1.0) and is_equal_approx(pur_yield_mult, 1.25),
		"Ore Purifier boosts building ore yield multiplier from 1.0x to 1.25x"
	)
	var cr_before: int = rm.get_credits("aegis_alliance")
	hd["cargo"] = 200.0
	hd["value_mult"] = 1.0
	hd["state"] = "unloading"
	hd["drop_building_id"] = ref_id
	for _i in range(25):
		rm.step(0.1, world, um, bm)
	var cr_gained: int = rm.get_credits("aegis_alliance") - cr_before
	_check(cr_gained >= 245, "Unloading 200 ore with Purifier credits ~250 (+25%% -> %d)" % cr_gained)

	# Iron Pact Industrial Plant -25% Vehicle & Naval cost discount
	bm.spawn_building("iron_outpost_hq", Vector2i(22, 20), world, "iron_pact")
	bm.spawn_building("iron_depot", Vector2i(22, 24), world, "iron_pact")
	var v_before: int = prod.get_effective_item_cost("vehicle", "iron_brawler", "iron_pact", bm)
	var n_before: int = prod.get_effective_item_cost("naval", "iron_patrol_boat", "iron_pact", bm)
	bm.spawn_building("iron_industrial_plant", Vector2i(18, 22), world, "iron_pact")
	var v_after: int = prod.get_effective_item_cost("vehicle", "iron_brawler", "iron_pact", bm)
	var n_after: int = prod.get_effective_item_cost("naval", "iron_patrol_boat", "iron_pact", bm)
	_check(
		v_after == int(round(float(v_before) * 0.75)) and v_after < v_before,
		"Industrial Plant cuts Brawler tank cost by 25%% (%d -> %d)" % [v_before, v_after]
	)
	_check(
		n_after == int(round(float(n_before) * 0.75)) and n_after < n_before,
		"Industrial Plant cuts Naval Patrol Boat cost by 25%% (%d -> %d)" % [n_before, n_after]
	)


func _test_six_harvesters_two_refineries(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	sp: SpatialHash2D
) -> void:
	_setup_open_map(world, 40, 40)
	for ox in range(24, 29):
		for oy in range(14, 20):
			_paint_ore_cell(world, ox, oy, 900, false)

	um.clear()
	bm.clear()
	rm.reset(world, 1000, "aegis_alliance", "iron_pact")

	bm.spawn_building("aegis_command_hub", Vector2i(5, 15), world, "aegis_alliance")
	bm.spawn_building("aegis_refinery", Vector2i(10, 10), world, "aegis_alliance")
	bm.spawn_building("aegis_refinery", Vector2i(10, 22), world, "aegis_alliance")

	var harv_ids: Array[int] = []
	for i in range(6):
		var cy: int = 9 + i * 3
		var hid: int = um.spawn_unit("aegis_harvester", Vector2i(15, cy), "aegis_alliance")
		harv_ids.append(hid)

	var min_pair_dist: float = 999.0
	for tick in range(520):
		_rebuild_spatial(sp, um)
		um.step_movement(0.05, world, sp, bm)
		rm.step(0.05, world, um, bm)
		if tick > 40 and tick % 20 == 0:
			for a in range(harv_ids.size()):
				for b in range(a + 1, harv_ids.size()):
					var ua: Dictionary = um.get_unit(harv_ids[a])
					var ub: Dictionary = um.get_unit(harv_ids[b])
					var d: float = (ua["pos"] as Vector2).distance_to(ub["pos"])
					min_pair_dist = minf(min_pair_dist, d)

	var earned: int = rm.get_total_earned("aegis_alliance")
	_check(earned >= 1500, "6 harvesters across 2 refineries harvest & deliver smoothly (+%d Cr)" % earned)
	_check(min_pair_dist >= 0.40, "6-harvester refinery traffic avoids stacking deadlock (min dist %.2f)" % min_pair_dist)


func _test_harvester_asymmetry_and_commands(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	em: EffectManager,
	pm: ProjectileManager,
	cm: CombatManager,
	bus: CommandBus,
	sp: SpatialHash2D
) -> void:
	_setup_open_map(world, 32, 32)
	_paint_ore_cell(world, 22, 16, 800, true)

	um.clear()
	bm.clear()
	rm.reset(world, 2000, "aegis_alliance", "iron_pact")
	bus.reset()

	var ref_id: int = bm.spawn_building("aegis_refinery", Vector2i(8, 14), world, "aegis_alliance")
	var ph_id: int = um.spawn_unit("aegis_harvester", Vector2i(14, 15), "aegis_alliance")
	var ph: Dictionary = um.get_unit(ph_id)
	var hp_init: float = float(ph["hp"])
	um.apply_damage(ph_id, 120.0)
	_check(
		is_equal_approx(float(ph["hp"]), hp_init) and float(ph["shield"]) < 200.0,
		"Phase Harvester shield absorbs 120 incoming damage before HP loss"
	)
	for _t in range(90):
		um.step_movement(0.05, world, sp, bm)
	_check(float(ph["shield"]) > 85.0, "Phase Harvester energy shield recharges after regen delay (%.1f)" % float(ph["shield"]))

	# Siege Harvester armed autocannon test
	var sh_id: int = um.spawn_unit("iron_harvester", Vector2i(18, 10), "iron_pact")
	var target_id: int = um.spawn_unit("aegis_striker", Vector2i(20, 10), "aegis_alliance")
	for tick in range(40):
		_rebuild_spatial(sp, um)
		um.step_movement(0.05, world, sp, bm)
		cm.step(0.05, tick, um, bm, pm, em, sp, world, null)
		pm.step(0.05, um, bm, em, sp, world)
	var tgt: Dictionary = um.get_unit(target_id)
	_check(
		not bool(tgt["alive"]) or float(tgt["hp"]) < float(tgt["max_hp"]),
		"Iron Pact Siege Harvester fires autocannon to defend against raiders (%d alive=%s hp=%.1f)" % [sh_id, str(tgt["alive"]), float(tgt["hp"])]
	)

	# CommandBus harvest_patch & force_dump commands + SelectionManager tap hooks
	bus.enqueue("harvest_patch", "aegis_alliance", {"unit_ids": [ph_id], "cell": Vector2i(22, 16)})
	bus.flush(1)
	_check(rm.get_harvester_state(ph_id) == "seeking_ore", "CommandBus harvest_patch directs Phase Harvester to Gem field")

	var ph_entry: Dictionary = rm.call("_ensure_harvester_entry", ph)
	ph_entry["cargo"] = 180.0
	bus.enqueue("force_dump", "aegis_alliance", {"unit_ids": [ph_id], "building_id": ref_id})
	bus.flush(2)
	_check(rm.get_harvester_state(ph_id) == "returning", "CommandBus force_dump recalls harvester immediately to Refinery")

	var sel := SelectionManager.new()
	sel.setup(um, bm, world, em)
	sel.set_economy(rm, null)
	sel.set_command_bus(bus)
	root.add_child(sel)
	um.clear_selection()
	um.set_unit_selected(ph_id, true)
	sel.handle_tap(world.grid_to_iso(Vector2(22.0, 16.0)), false, null)
	bus.flush(3)
	_check(rm.get_harvester_state(ph_id) == "seeking_ore", "SelectionManager ore tap enqueues harvest_patch command")
	ph_entry["cargo"] = 150.0
	_check(sel.command_force_dump_selected(), "SelectionManager Dump action enqueues force_dump")
	bus.flush(4)
	_check(rm.get_harvester_state(ph_id) == "returning", "SelectionManager force_dump puts harvester in returning state")
