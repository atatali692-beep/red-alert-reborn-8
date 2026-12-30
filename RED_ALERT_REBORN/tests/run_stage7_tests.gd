extends SceneTree
## Automated headless Stage 7 verification suite:
## - Full 5-class armor/warhead matrix (incl. defense) & prone_mult catalog
## - Infantry prone stance (dive on hit, damage reduction, speed penalty, recovery)
## - Tank-crushes-infantry (enemy crushed + XP + signal; friendly spared)
## - Pooled fallen/crushed infantry death decals (ring cap & expiry)
## - WorldManager Bresenham Line-of-Sight occlusion across cliffs & CombatManager gating
## - Damaged building smoke/fire & vehicle smoke VFX + pool priority cap + HE craters
## - Integrated 30 Hz Stage 7 simulation benchmark (40 units)
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage7_tests.gd

var _failures: int = 0
var _passes: int = 0
var _crush_events: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — Stage 7 Automated Tests ===")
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

	_assert_true(bool(registry.call("load_all")), "DataRegistry loads Stage 7 catalogs")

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
	var selection := SelectionManager.new()

	for node_ref in [
		world, units, buildings, projectiles, effects, combat, ai, sim,
		resources, production, fog, selection
	]:
		root.add_child(node_ref)

	var pf: String = "aegis_alliance"
	var ef: String = "iron_pact"
	units.set_dependencies(registry, game_mgr)
	buildings.set_dependencies(registry)
	resources.set_dependencies(game_mgr)
	production.set_dependencies(registry)
	world.load_map_data(fc_data)
	resources.reset(world, 5000, pf, ef)
	production.reset()
	fog.setup(world.width, world.height)
	sim.setup(world, units, buildings, projectiles, effects, combat, ai, resources, production, fog)
	selection.setup(units, buildings, world, effects)
	selection.set_economy(resources, production)
	ai.setup(world, units, buildings, resources, production)
	units.unit_crushed.connect(_on_unit_crushed)

	_test_armor_matrix(registry)
	_test_prone_stance(world, units, sim)
	_test_tank_crush(world, units, sim, pf, ef)
	_test_death_decals(effects)
	_test_line_of_sight(world, units, buildings, projectiles, effects, combat, sim, pf, ef)
	_test_damage_vfx_and_craters(registry, world, units, buildings, projectiles, effects, sim, pf, ef)
	_test_benchmark_30hz(world, units, buildings, projectiles, effects, sim, pf, ef)

	print("Stage 7 Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _on_unit_crushed(
	_crusher_id: int, _victim_id: int, _pos: Vector2, _victim_faction: String
) -> void:
	_crush_events += 1


func _test_armor_matrix(registry: Node) -> void:
	var armors := ["infantry", "light_armor", "heavy_armor", "building", "defense"]
	var warheads := ["ap_precision", "kinetic_rifle", "heavy_he", "auto_cannon"]
	var matrix_ok: bool = true
	for wid in warheads:
		var wh: Dictionary = registry.call("get_warhead", wid)
		var verses: Dictionary = wh.get("verses", {})
		if not wh.has("prone_mult"):
			matrix_ok = false
		for arm in armors:
			if not verses.has(arm):
				matrix_ok = false
	_assert_true(matrix_ok, "All 4 warheads define 5 armor classes and prone_mult")

	var turrets_ok: bool = true
	for bid in ["aegis_defense_turret", "aegis_arc_spire", "iron_bunker_turret"]:
		var bdef: Dictionary = registry.call("get_building", bid)
		if str(bdef.get("armor", "")) != "defense":
			turrets_ok = false
	_assert_true(turrets_ok, "All 3 defense structures use armor='defense'")

	var he_def: float = float(registry.call("compute_damage", "pact_bunker_cannon", "defense", 0.0))
	var rifle_def: float = float(
		registry.call("compute_damage", "aegis_pulse_rifle", "defense", 0.0)
	)
	_assert_true(
		he_def > rifle_def * 10.0,
		"HE vs defense (%.1f) far exceeds rifle vs defense (%.1f)" % [he_def, rifle_def]
	)


func _test_prone_stance(world: WorldManager, units: UnitManager, sim: SimulationManager) -> void:
	units.clear()
	var tr_id: int = units.spawn_unit("iron_conscript", Vector2i(6, 20), "iron_pact")
	var ctrl_id: int = units.spawn_unit("iron_conscript", Vector2i(6, 22), "iron_pact")
	var tr: Dictionary = units.get_unit(tr_id)
	var ctrl: Dictionary = units.get_unit(ctrl_id)
	_assert_true(not units.is_prone(tr_id), "Infantry spawns standing (not prone)")

	var hp0: float = float(tr["hp"])
	units.apply_damage(tr_id, 20.0, true, 0.55)
	var hp1: float = float(tr["hp"])
	_assert_true(
		units.is_prone(tr_id) and is_equal_approx(hp0 - hp1, 20.0),
		"First non-lethal hit deals full damage and forces infantry prone"
	)

	units.apply_damage(tr_id, 20.0, true, 0.55)
	var hp2: float = float(tr["hp"])
	_assert_true(
		is_equal_approx(hp1 - hp2, 11.0),
		"Prone infantry reduces follow-up hit via prone_mult (%.1f dmg)" % (hp1 - hp2)
	)

	units.issue_move_order(tr_id, Vector2(10.0, 20.0), world)
	units.issue_move_order(ctrl_id, Vector2(10.0, 22.0), world)
	for _i in range(15):
		sim.spatial_hash.clear()
		sim.spatial_hash.insert(tr_id, tr["pos"])
		sim.spatial_hash.insert(ctrl_id, ctrl["pos"])
		units.step_movement(1.0 / 30.0, world, sim.spatial_hash)
	var dist_prone: float = (tr["pos"] as Vector2).x - 6.0
	var dist_stand: float = (ctrl["pos"] as Vector2).x - 6.0
	_assert_true(
		dist_prone < dist_stand * 0.65,
		"Prone movement speed halved (prone %.2f vs stand %.2f)" % [dist_prone, dist_stand]
	)

	for _r in range(135):
		units.step_movement(1.0 / 30.0, world, sim.spatial_hash)
	_assert_true(not units.is_prone(tr_id), "Prone infantry recovers after prone_duration")


func _test_tank_crush(
	world: WorldManager,
	units: UnitManager,
	sim: SimulationManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	_crush_events = 0
	var tank_id: int = units.spawn_unit("aegis_vanguard", Vector2i(8, 20), pf)
	var friend_id: int = units.spawn_unit("aegis_striker", Vector2i(9, 20), pf)
	var enemy_id: int = units.spawn_unit("iron_conscript", Vector2i(11, 20), ef)
	var tank: Dictionary = units.get_unit(tank_id)
	var friend: Dictionary = units.get_unit(friend_id)
	var enemy: Dictionary = units.get_unit(enemy_id)
	units.issue_stop_order(friend_id)
	units.issue_stop_order(enemy_id)
	var xp0: int = int(tank["xp"])
	units.issue_move_order(tank_id, Vector2(13.0, 20.0), world)
	for _t in range(75):
		sim.spatial_hash.clear()
		for u in units.get_all_units():
			if u["alive"]:
				sim.spatial_hash.insert(int(u["id"]), u["pos"])
		units.step_movement(1.0 / 30.0, world, sim.spatial_hash)
	_assert_true(
		bool(friend["alive"]) and not bool(friend["crushed"]),
		"Moving tank spares friendly infantry"
	)
	_assert_true(
		not bool(enemy["alive"])
		and bool(enemy["crushed"])
		and _crush_events >= 1
		and int(tank["xp"]) > xp0,
		"Moving tank crushes enemy infantry, emits signal, and awards XP"
	)


func _test_death_decals(effects: EffectManager) -> void:
	effects.clear()
	for i in range(EffectManager.MAX_DEATH_DECALS + 12):
		effects.spawn_death_decal(Vector2(float(i % 10), 20.0), i % 8, i % 2 == 0, i % 3 == 0)
	_assert_true(
		effects.get_death_decals().size() == EffectManager.MAX_DEATH_DECALS,
		"Death decal ring buffer caps cleanly at %d" % EffectManager.MAX_DEATH_DECALS
	)
	for _s in range(19):
		effects.step(1.0)
	_assert_true(effects.get_death_decals().is_empty(), "Death decals expire after lifetime")


func _test_line_of_sight(
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	projectiles: ProjectileManager,
	effects: EffectManager,
	combat: CombatManager,
	sim: SimulationManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	projectiles.clear()
	effects.clear()
	_assert_true(
		world.has_line_of_sight(Vector2(6.0, 20.0), Vector2(10.0, 20.0)),
		"Flat open grass has clear LOS"
	)
	var old_t: int = world.get_terrain(8, 20)
	var old_z: int = world.get_elevation(8, 20)
	world.set_terrain(8, 20, WorldManager.TerrainType.CLIFF)
	world.set_elevation(8, 20, 2)
	_assert_true(
		not world.has_line_of_sight(Vector2(6.0, 20.0), Vector2(10.0, 20.0)),
		"Elevated cliff ridge blocks LOS between low-ground cells"
	)
	_assert_true(
		world.has_line_of_sight(Vector2(8.0, 20.0), Vector2(10.0, 20.0)),
		"High-ground unit retains clear LOS down from cliff"
	)

	var a_id: int = units.spawn_unit("aegis_vanguard", Vector2i(6, 20), pf)
	var b_id: int = units.spawn_unit("iron_brawler", Vector2i(10, 20), ef)
	var b_u: Dictionary = units.get_unit(b_id)
	var b_hp0: float = float(b_u["hp"])
	for _k in range(45):
		sim.spatial_hash.clear()
		sim.spatial_hash.insert(a_id, units.get_unit(a_id)["pos"])
		sim.spatial_hash.insert(b_id, b_u["pos"])
		combat.step(1.0 / 30.0, _k, units, buildings, projectiles, effects, sim.spatial_hash, world)
		projectiles.step(1.0 / 30.0, units, buildings, effects, sim.spatial_hash)
	_assert_true(
		is_equal_approx(float(b_u["hp"]), b_hp0),
		"CombatManager blocks firing through elevated cliff wall"
	)
	world.set_terrain(8, 20, old_t)
	world.set_elevation(8, 20, old_z)


func _test_damage_vfx_and_craters(
	registry: Node,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	projectiles: ProjectileManager,
	effects: EffectManager,
	sim: SimulationManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	projectiles.clear()
	effects.clear()

	var bar_id: int = buildings.spawn_building("aegis_barracks", Vector2i(5, 22), world, pf)
	var bar: Dictionary = buildings.get_building(bar_id)
	bar["hp"] = float(bar["max_hp"]) * 0.50
	effects.step_damage_vfx(0.25, units, buildings)
	var smoke_cnt: int = _count_effect_kind(effects, "smoke")
	var fire_cnt: int = _count_effect_kind(effects, "fire")
	_assert_true(smoke_cnt >= 1 and fire_cnt == 0, "Building <55% HP emits smoke only")

	bar["hp"] = float(bar["max_hp"]) * 0.25
	effects.step_damage_vfx(0.25, units, buildings)
	_assert_true(
		_count_effect_kind(effects, "fire") >= 1,
		"Critical building <35% HP emits drifting fire"
	)

	effects.clear()
	var dmg_tank_id: int = units.spawn_unit("aegis_vanguard", Vector2i(6, 20), pf)
	var dmg_tank: Dictionary = units.get_unit(dmg_tank_id)
	dmg_tank["hp"] = float(dmg_tank["max_hp"]) * 0.35
	effects.step_damage_vfx(0.25, units, buildings)
	effects.step_damage_vfx(0.25, units, buildings)
	_assert_true(
		_count_effect_kind(effects, "smoke") >= 1,
		"Heavy-damaged vehicle <45% HP emits smoke"
	)

	effects.clear()
	for _p in range(EffectManager.POOL_PRIORITY_CAP):
		effects.spawn_spark(Vector2(6.0, 20.0), Color.WHITE)
	var pre_cap: int = effects.get_active_effect_count()
	effects.step_damage_vfx(0.25, units, buildings)
	_assert_true(
		effects.get_active_effect_count() == pre_cap,
		"Pool priority cap (%d) suppresses ambient damage VFX" % EffectManager.POOL_PRIORITY_CAP
	)

	var he_weapon: Dictionary = registry.call("get_weapon", "pact_heavy_shell")
	projectiles.spawn(Vector2(8.0, 20.0), Vector2(9.0, 20.0), "unit", -1, ef, he_weapon, -1, 1.0)
	for _h in range(15):
		projectiles.step(1.0 / 30.0, units, buildings, effects, sim.spatial_hash)
	_assert_true(
		effects.get_craters().size() >= 1,
		"Heavy HE splash spawns persistent ground crater decal"
	)
	for c in range(EffectManager.MAX_CRATERS + 12):
		effects.spawn_crater(Vector2(float(c % 8), 21.0), 0.7)
	_assert_true(
		effects.get_craters().size() == EffectManager.MAX_CRATERS,
		"Crater ring buffer caps cleanly at %d" % EffectManager.MAX_CRATERS
	)


func _test_benchmark_30hz(
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	projectiles: ProjectileManager,
	effects: EffectManager,
	sim: SimulationManager,
	pf: String,
	ef: String
) -> void:
	units.clear()
	buildings.clear()
	projectiles.clear()
	effects.clear()
	var b1: int = buildings.spawn_building("aegis_command_hub", Vector2i(5, 22), world, pf)
	buildings.get_building(b1)["hp"] = 300.0
	var b2: int = buildings.spawn_building("iron_outpost_hq", Vector2i(23, 6), world, ef)
	buildings.get_building(b2)["hp"] = 350.0
	for i in range(10):
		var px: int = 6 + (i % 5)
		var py: int = 19 - int(i / 5.0)
		units.spawn_unit("aegis_vanguard", Vector2i(px, py), pf)
		var s_id: int = units.spawn_unit("aegis_striker", Vector2i(px, py - 2), pf)
		if i % 2 == 0:
			units.apply_damage(s_id, 10.0, true, 0.55)
		units.spawn_unit("iron_brawler", Vector2i(16 + (i % 5), 11 + int(i / 5.0)), ef)
		units.spawn_unit("iron_conscript", Vector2i(16 + (i % 5), 13 + int(i / 5.0)), ef)

	var t0: int = Time.get_ticks_usec()
	for _tk in range(30):
		sim.run_single_tick(1.0 / 30.0)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 30000.0
	print("Stage 7 Bench 30 Hz (40 units, LOS & VFX) | avg tick: %.3f ms" % avg_ms)
	_assert_true(avg_ms < 25.0, "Stage 7 integrated 30 Hz tick under budget (%.3f ms)" % avg_ms)


func _count_effect_kind(effects: EffectManager, kind: String) -> int:
	var n: int = 0
	for e in effects.get_effects():
		if bool(e["active"]) and str(e["kind"]) == kind:
			n += 1
	return n


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
