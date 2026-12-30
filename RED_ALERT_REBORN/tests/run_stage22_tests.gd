extends SceneTree
## Headless Stage 22 test suite validating AirLayer, Airbases & Helipads
## (4-pad docking & rearming, "air" production tab, strike jet sorties/RTB/orbit,
## helicopters, stratobomber/dirigible, carryall/drop-rotor island drops,
## pure Anti-Air target_layers isolation, cliff-ignoring air Fog/LOS,
## spiraling air crash VFX & 86 cameos).

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")
const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var _failed: int = 0
var _passed: int = 0
var _crashed_events: int = 0
var _last_crash_alt: float = 0.0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _on_air_crashed(_uid: int, _pos: Vector2, altitude: float, _faction: String) -> void:
	_crashed_events += 1
	_last_crash_alt = altitude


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
	_check(bool(reg.call("load_all")), "DataRegistry loads Stage 22 catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	_test_catalog_and_icons(reg)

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
	var fog := FogManager.new()
	root.add_child(fog)
	var bus := CommandBus.new()
	root.add_child(bus)
	bus.set_dependencies(world, um, bm, rm, prod, em)

	um.air_unit_crashed.connect(_on_air_crashed)

	_test_airbase_production_and_sortie(world, um, bm, rm, prod, em, pm, cm, sp)
	_test_pure_aa_isolation_and_bomber_layer(reg, world, um, bm, em, pm, cm, sp)
	_test_air_transport_fog_and_crash(world, um, bm, em, fog, sp, bus)

	print("=== Stage 22 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_catalog_and_icons(reg: Node) -> void:
	var units: Dictionary = reg.get("units")
	var buildings: Dictionary = reg.get("buildings")
	var weapons: Dictionary = reg.get("weapons")
	_check(units.size() >= 48, "Unit catalog expanded to at least 48 units (+8 aircraft)")
	_check(buildings.size() >= 38, "Building catalog expanded to at least 38 buildings (+2 airbases)")
	_check(weapons.size() >= 41, "Weapon catalog expanded to at least 41 weapons (+6 air weapons)")

	for ab_id in ["aegis_airbase", "iron_helipad"]:
		var bdef: Dictionary = reg.call("get_building", ab_id)
		_check(
			str(bdef.get("produces", "")) == "air" and int(bdef.get("air_pad_capacity", 0)) == 4,
			"Airbase %s exposes produces=air and 4 landing pads" % ab_id
		)

	for aa_wid in ["aegis_sam_turret", "iron_flak_turret"]:
		var wdef: Dictionary = reg.call("get_weapon", aa_wid)
		var layers: Array = wdef.get("target_layers", [])
		_check(
			layers.size() == 1 and str(layers[0]) == "air",
			"Pure AA weapon %s strictly targets ['air'] only" % aa_wid
		)

	for u_id in [
		"aegis_falcon",
		"aegis_valkyrie",
		"aegis_stratobomber",
		"aegis_carryall",
		"iron_mig_striker",
		"iron_hind_gunship",
		"iron_leviathan_dirigible",
		"iron_drop_rotor",
	]:
		var udef: Dictionary = reg.call("get_unit", u_id)
		_check(
			str(udef.get("domain", "")) == "air" and float(udef.get("cruise_altitude", 0.0)) > 1.0,
			"Aircraft %s configured on AirLayer domain" % u_id
		)

	var mf: FileAccess = FileAccess.open("res://assets/sprites/icons_meta.json", FileAccess.READ)
	_check(mf != null, "icons_meta.json opens cleanly for Stage 22 cameos")
	if mf != null:
		var meta: Dictionary = JSON.parse_string(mf.get_as_text())
		mf.close()
		var icons: Dictionary = meta.get("icons", {})
		var missing: int = 0
		for k in units.keys() + buildings.keys():
			if not icons.has(k):
				missing += 1
		_check(icons.size() >= 86 and missing == 0, "All 86 units & buildings have direct cameo icons")


func _test_airbase_production_and_sortie(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	prod: ProductionManager,
	em: EffectManager,
	pm: ProjectileManager,
	cm: CombatManager,
	sp: SpatialHash2D
) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	bm.clear()
	pm.clear()
	em.clear()
	prod.reset()
	rm.reset(world, 9000, "aegis_alliance", "iron_pact")

	bm.spawn_building("aegis_command_hub", Vector2i(4, 22), world, "aegis_alliance")
	bm.spawn_building("aegis_power_core", Vector2i(8, 22), world, "aegis_alliance")
	bm.spawn_building("aegis_radar_dome", Vector2i(11, 22), world, "aegis_alliance")
	var ab1: int = bm.spawn_building("aegis_airbase", Vector2i(6, 17), world, "aegis_alliance")
	_check(ab1 > 0 and bm.get_airbase_free_pads(ab1) == 4, "Airbase spawns with 4 free pads")

	var ab2: int = bm.spawn_building("aegis_airbase", Vector2i(10, 17), world, "aegis_alliance")
	_check(
		ab2 > 0 and bm.get_tab_speed_mult("aegis_alliance", "air") > 1.0,
		"Multiple airbases boost air tab build speed multiplier"
	)

	_check(ProductionManager.TABS.has("air"), "ProductionManager.TABS exposes air tab")
	_check(prod.queue_item("air", "aegis_falcon", "aegis_alliance", bm), "Falcon jet queues under air tab")
	var before_a: int = um.count_alive("aegis_alliance")
	for _i in range(60):
		prod.step(0.25, world, um, bm, rm)
		if um.count_alive("aegis_alliance") > before_a:
			break
	_check(um.count_alive("aegis_alliance") == before_a + 1, "Air tab trains Falcon Strike Jet")
	var jet: Dictionary = um.get_all_units().back()
	var jet_id: int = int(jet["id"])
	_check(
		str(jet.get("air_state", "")) == "parked" and is_equal_approx(float(jet.get("altitude", 1.0)), 0.0),
		"Trained Falcon docks parked on Airbase pad at altitude 0.0"
	)
	_check(bm.get_airbase_free_pads(ab1) == 3, "Docked Falcon occupies 1 Airbase pad slot (3/4 free)")

	# Strike mission across river + auto-RTB + pad rearming
	var target_tank: int = um.spawn_unit("iron_brawler", Vector2i(22, 17), "iron_pact")
	um.get_unit(target_tank)["cooldown"] = 99.0
	um.issue_attack_order(jet_id, "unit", target_tank)
	_check(str(um.get_unit(jet_id).get("air_state", "")) == "takeoff", "Attack order initiates Jet takeoff")

	var saw_airborne: bool = false
	var saw_returning: bool = false
	var saw_rearming: bool = false
	for tick in range(180):
		_rebuild_spatial(sp, um)
		um.step_movement(0.1, world, sp, bm)
		cm.step(0.1, tick, um, bm, pm, em, sp, world, null)
		pm.step(0.1, um, bm, em, sp, world)
		var js: String = str(um.get_unit(jet_id).get("air_state", ""))
		if float(um.get_unit(jet_id).get("altitude", 0.0)) > 0.6:
			saw_airborne = true
		if js == "returning":
			saw_returning = true
		if js == "rearming":
			saw_rearming = true
		if saw_rearming and js == "parked" and int(um.get_unit(jet_id).get("ammo", 0)) == 2:
			break
	_check(saw_airborne, "Falcon climbs cleanly above cruise threshold toward strike target")
	_check(saw_returning and saw_rearming, "Falcon empties strike salvo and auto-RTBs to land & rearm")
	_check(
		str(um.get_unit(jet_id).get("air_state", "")) == "parked"
		and int(um.get_unit(jet_id).get("ammo", 0)) == 2,
		"Rearmed Falcon refills ammo (2/2) and returns to parked pad state"
	)

	# Airborne idle jet enters circling patrol orbit + dead jet frees pad slot
	var idle_jet_id: int = um.spawn_unit("iron_mig_striker", Vector2i(18, 12), "iron_pact")
	for _k in range(8):
		_rebuild_spatial(sp, um)
		um.step_movement(0.1, world, sp, bm)
	_check(str(um.get_unit(idle_jet_id).get("air_state", "")) == "circling", "Idle airborne jet transitions into circling patrol")

	bm.release_aircraft_from_airbase(jet_id)
	_check(bm.get_airbase_free_pads(ab1) == 4, "Releasing aircraft restores full 4/4 Airbase pad capacity")


func _test_pure_aa_isolation_and_bomber_layer(
	reg: Node,
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	em: EffectManager,
	pm: ProjectileManager,
	cm: CombatManager,
	sp: SpatialHash2D
) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	bm.clear()
	pm.clear()
	em.clear()

	# Place Aegis SAM Battery + Iron Flak Tower and verify zero friendly/enemy ground damage
	var sam_b: int = bm.spawn_building("aegis_sam_battery", Vector2i(10, 14), world, "aegis_alliance")
	var enemy_tank: int = um.spawn_unit("iron_brawler", Vector2i(14, 14), "iron_pact")
	var enemy_inf: int = um.spawn_unit("iron_conscript", Vector2i(14, 15), "iron_pact")
	var enemy_bunker: int = bm.spawn_building("iron_bunker_turret", Vector2i(15, 13), world, "iron_pact")
	um.get_unit(enemy_tank)["cooldown"] = 99.0
	um.get_unit(enemy_inf)["cooldown"] = 99.0
	bm.get_building(enemy_bunker)["cooldown"] = 99.0

	var t_hp0: float = float(um.get_unit(enemy_tank)["hp"])
	var i_hp0: float = float(um.get_unit(enemy_inf)["hp"])
	var b_hp0: float = float(bm.get_building(enemy_bunker)["hp"])

	# Also put an Iron Hind above the enemy tank/infantry so Flak/SAM splash triggers right over them
	var enemy_heli: int = um.spawn_unit("iron_hind_gunship", Vector2i(14, 14), "iron_pact")
	um.get_unit(enemy_heli)["cooldown"] = 99.0
	var heli_hp0: float = float(um.get_unit(enemy_heli)["hp"])

	# Verify Iron Flak AA splash weapon directly too
	var flak_w: Dictionary = reg.call("get_weapon", "iron_flak_turret")
	pm.spawn(Vector2(10.0, 14.0), Vector2(14.0, 14.0), "unit", enemy_heli, "aegis_alliance", flak_w, -sam_b, 1.0, 0.85, 1.45)

	for tick in range(25):
		_rebuild_spatial(sp, um)
		cm.step(0.1, tick, um, bm, pm, em, sp, world, null)
		pm.step(0.1, um, bm, em, sp, world)

	_check(float(um.get_unit(enemy_heli)["hp"]) < heli_hp0, "SAM Battery & Flak AA damage airborne enemy aircraft")
	_check(
		is_equal_approx(float(um.get_unit(enemy_tank)["hp"]), t_hp0)
		and is_equal_approx(float(um.get_unit(enemy_inf)["hp"]), i_hp0)
		and is_equal_approx(float(bm.get_building(enemy_bunker)["hp"]), b_hp0),
		"Pure Anti-Air direct & splash damage leaves ground tanks, infantry & buildings untouched"
	)

	# Heavy Bomber/Dirigible strikes enemy armor while ground artillery splash cannot hit airborne airframe
	var bomber: int = um.spawn_unit("aegis_stratobomber", Vector2i(20, 20), "aegis_alliance")
	var pact_tank: int = um.spawn_unit("iron_brawler", Vector2i(22, 20), "iron_pact")
	um.get_unit(pact_tank)["cooldown"] = 99.0
	var pt_hp0: float = float(um.get_unit(pact_tank)["hp"])
	var bomb_hp0: float = float(um.get_unit(bomber)["hp"])

	var how_w: Dictionary = reg.call("get_weapon", "iron_howitzer")
	pm.spawn(Vector2(26.0, 20.0), Vector2(20.0, 20.0), "ground", -1, "iron_pact", how_w, -1, 1.0)
	for tick2 in range(18):
		_rebuild_spatial(sp, um)
		cm.step(0.1, tick2, um, bm, pm, em, sp, world, null)
		pm.step(0.1, um, bm, em, sp, world)
	_check(float(um.get_unit(pact_tank)["hp"]) < pt_hp0, "Stratobomber strikes enemy heavy ground armor")
	_check(
		is_equal_approx(float(um.get_unit(bomber)["hp"]), bomb_hp0),
		"Ground artillery HE splash ignores airborne aircraft layer"
	)


func _test_air_transport_fog_and_crash(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	em: EffectManager,
	fog: FogManager,
	sp: SpatialHash2D,
	bus: CommandBus
) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	bm.clear()
	em.clear()
	_crashed_events = 0
	_last_crash_alt = 0.0

	# Transport helicopter loads infantry AND can carry a single light scout vehicle over water
	var heli_id: int = um.spawn_unit("aegis_carryall", Vector2i(8, 16), "aegis_alliance")
	var eng_id: int = um.spawn_unit("aegis_engineer", Vector2i(9, 16), "aegis_alliance")
	bus.enqueue("load_transport", "aegis_alliance", {"transport_id": heli_id, "passenger_id": eng_id})
	_check(bus.flush(1) == 1 and int(um.get_unit(eng_id)["inside_transport"]) == heli_id, "Carryall loads Engineer")

	# Fly across water and verify open-water drop fails while island/shore drop succeeds
	for wy in range(10, 24):
		for wx in range(10, 24):
			world.set_terrain(wx, wy, WorldManager.TerrainType.WATER)
	um.issue_move_order(heli_id, Vector2(17.0, 17.0), world, false, false)
	for _s in range(15):
		_rebuild_spatial(sp, um)
		um.step_movement(0.1, world, sp, bm)
	_check(
		um.unload_transport(heli_id, world) == 0 and (um.get_unit(heli_id)["pos"] as Vector2).x > 11.0,
		"Carryall crosses open water and rejects disembarking over deep sea"
	)

	var scout_heli: int = um.spawn_unit("aegis_carryall", Vector2i(8, 26), "aegis_alliance")
	var lynx_id: int = um.spawn_unit("aegis_lynx", Vector2i(9, 26), "aegis_alliance")
	_check(um.load_transport(scout_heli, lynx_id), "Carryall supports airlifting a light scout vehicle")
	_check(um.unload_transport(scout_heli, world) == 1 and int(um.get_unit(lynx_id)["inside_transport"]) == -1, "Carryall safely unloads light vehicle on walkable terrain")

	# Cliff LOS fog test: build elevation 2 ridge at x=12, y=4..10
	world.build_stage1_map(32, 32)
	for y in range(4, 11):
		world.set_elevation(12, y, 2)
		world.set_terrain(12, y, WorldManager.TerrainType.CLIFF)
	fog.setup(world.width, world.height)
	fog.set_world(world)
	fog.set_enabled(true)
	fog.set_cliff_los(true)

	um.clear()
	um.spawn_unit("aegis_vanguard", Vector2i(9, 7), "aegis_alliance")
	fog.update_vision(um, bm, "aegis_alliance", true)
	var ground_blocked: bool = not fog.is_visible_world(Vector2(14.0, 7.0))

	um.spawn_unit("aegis_valkyrie", Vector2i(9, 7), "aegis_alliance")
	fog.update_vision(um, bm, "aegis_alliance", true)
	_check(ground_blocked and fog.is_visible_world(Vector2(14.0, 7.0)), "Airborne aircraft reveals fog behind high cliffs while ground LOS stays blocked")

	# Downed airborne aircraft triggers spiraling air_crash VFX -> explosion + ground crater
	var doomed: int = um.spawn_unit("iron_mig_striker", Vector2i(20, 10), "iron_pact")
	um.apply_damage(doomed, 9999.0, false)
	_check(_crashed_events == 1 and _last_crash_alt > 1.0, "Downed airborne aircraft emits air_unit_crashed with altitude")
	em.spawn_air_crash(Vector2(20.0, 10.0), _last_crash_alt, 1.0, Color.RED)
	for _c in range(12):
		em.step(0.1)
	_check(not em.get_craters().is_empty(), "Spiraling air_crash completion spawns ground crater & final impact explosion")
