extends SceneTree
## Headless Stage 11 test suite validating CommandBus, StatsTracker, AudioManager,
## SaveManager snapshot round-trip, ballistic arcs & status effects, Engineer capture,
## Oil Derrick passive income, Iron Pact symmetry, and FogManager hex export/import.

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


func _run_all() -> void:
	var reg: Node = DataRegistryScript.new()
	reg.name = "DataRegistry"
	root.add_child(reg)
	_check(bool(reg.call("load_all")), "DataRegistry loads expanded Stage 11 JSON")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	# Roster & Weapon symmetry
	for uid in [
		"aegis_ifv", "aegis_rocket_trooper", "aegis_artillery", "aegis_engineer",
		"iron_harvester", "iron_rocket_trooper", "iron_artillery", "iron_engineer"
	]:
		var udef: Dictionary = reg.call("get_unit", uid)
		_check(not udef.is_empty(), "Unit exists: %s" % uid)

	for bid in [
		"iron_power_plant", "iron_barracks", "iron_refinery",
		"iron_radar_station", "iron_tesla_coil", "tech_oil_derrick"
	]:
		var bdef: Dictionary = reg.call("get_building", bid)
		_check(not bdef.is_empty(), "Building exists: %s" % bid)

	var mortar: Dictionary = reg.call("get_weapon", "aegis_mortar")
	var howitzer: Dictionary = reg.call("get_weapon", "iron_howitzer")
	var emp_w: Dictionary = reg.call("get_weapon", "emp_launcher")
	_check(float(mortar.get("arc_height", 0.0)) > 1.5, "Mortar uses parabolic arc height")
	_check(float(mortar.get("min_range", 0.0)) >= 2.0, "Mortar enforces min_range")
	_check(str(howitzer.get("status_effect", "")) == "burn", "Howitzer applies burn effect")
	_check(str(emp_w.get("status_effect", "")) == "emp", "EMP launcher applies emp effect")

	# World + Managers
	var world := WorldManager.new()
	root.add_child(world)
	world.build_stage1_map(32, 32)

	var units := UnitManager.new()
	root.add_child(units)
	units.set_dependencies(reg, gm)

	var buildings := BuildingManager.new()
	root.add_child(buildings)
	buildings.set_dependencies(reg)

	var resources := ResourceManager.new()
	root.add_child(resources)
	resources.set_dependencies(gm)
	resources.reset(world, 2000, "aegis_alliance", "iron_pact")

	var production := ProductionManager.new()
	root.add_child(production)
	production.set_dependencies(reg)

	var effects := EffectManager.new()
	root.add_child(effects)

	var projectiles := ProjectileManager.new()
	root.add_child(projectiles)

	var fog := FogManager.new()
	root.add_child(fog)
	fog.setup(32, 32)

	var stats := StatsTracker.new()
	root.add_child(stats)
	stats.reset("aegis_alliance", "iron_pact")

	var audio := AudioManager.new()
	root.add_child(audio)
	audio.reset_session()

	var bus := CommandBus.new()
	root.add_child(bus)
	bus.set_dependencies(world, units, buildings, resources, production, effects)

	# 1. CommandBus deterministic queue + replay log
	var tank_id: int = units.spawn_unit("aegis_vanguard", Vector2i(10, 20), "aegis_alliance")
	bus.enqueue("move", "aegis_alliance", {"unit_ids": [tank_id], "dest": Vector2(14.0, 20.0)}, 2)
	_check(bus.get_pending_count() == 1, "CommandBus holds pending tick-stamped command")
	_check(bus.flush(1) == 0, "CommandBus defers future tick command")
	_check(bus.flush(2) == 1, "CommandBus executes command on target tick")
	_check(bus.get_command_log().size() == 1, "CommandBus records executed command in log")

	# 2. EMP stun & Burn DOT
	units.apply_status_effect(tank_id, "emp", 2.0)
	_check(units.is_stunned(tank_id), "EMP stuns target unit")
	var pre_hp: float = float(units.get_unit(tank_id)["hp"])
	units.apply_status_effect(tank_id, "burn", 2.0, 20.0)
	var sp := SpatialHash2D.new(3.5)
	sp.insert(tank_id, units.get_unit(tank_id)["pos"])
	units.step_movement(0.5, world, sp)
	_check(float(units.get_unit(tank_id)["hp"]) < pre_hp, "Burn DOT damages unit over time")

	# 3. Parabolic projectile height calculation
	projectiles.spawn(Vector2(5, 5), Vector2(15, 5), "unit", tank_id, "iron_pact", howitzer, -1, 1.0)
	projectiles.step(0.5, units, buildings, effects, sp)
	var found_arc: bool = false
	for p in projectiles.get_pool():
		if bool(p["active"]) and float(p.get("z_height", 0.0)) > 0.5:
			found_arc = true
			break
	_check(found_arc, "Arcing shell computes positive parabolic z_height mid-flight")

	# 4. Oil Derrick passive income + Engineer capture
	var derrick_id: int = buildings.spawn_building("tech_oil_derrick", Vector2i(14, 14), world, "neutral")
	var eng_id: int = units.spawn_unit("aegis_engineer", Vector2i(14, 13), "aegis_alliance")
	_check(units.try_engineer_action(eng_id, derrick_id, buildings), "Engineer captures neutral Oil Derrick")
	_check(str(buildings.get_building(derrick_id)["faction"]) == "aegis_alliance", "Captured derrick switches faction")
	var cr_before: int = resources.get_credits("aegis_alliance")
	resources.step(2.0, world, units, buildings)
	_check(resources.get_credits("aegis_alliance") >= cr_before + 50, "Captured Oil Derrick yields passive credits")

	# 5. StatsTracker metrics
	stats.step(65.0)
	stats.record_unit_trained("aegis_alliance", 3)
	stats.record_unit_lost("iron_pact", "aegis_alliance")
	stats.record_capture("aegis_alliance")
	_check(stats.get_formatted_duration() == "01:05", "StatsTracker formats MM:SS duration")
	_check(int(stats.get_stats("aegis_alliance")["enemies_killed"]) == 1, "StatsTracker credits killer faction")

	# 6. AudioManager rate limiter & EVA queue
	_check(audio.play_sfx("boom", 0.5), "AudioManager allows first SFX play")
	_check(not audio.play_sfx("boom", 0.5), "AudioManager rate-limits rapid duplicate SFX")
	audio.queue_eva("unit_ready")
	audio.queue_eva("unit_ready")
	_check(audio.get_eva_queue_size() == 1, "AudioManager deduplicates queued EVA events")
	audio.step(3.0)
	_check(audio.get_last_eva_caption() == "Unit ready.", "AudioManager emits EVA caption on step")

	# 7. Fog hex round-trip + SaveManager snapshot round-trip
	fog.update_vision(units, buildings, "aegis_alliance", true)
	var f_hex: String = fog.export_cells_hex()
	_check(f_hex.length() == 32 * 32 * 2, "FogManager exports full hex buffer")
	var snap: Dictionary = SaveManager.build_snapshot("frontier_crossing", gm, null, world, units, buildings, resources, fog, stats)
	var cr_saved: int = int(snap["credits_player"])
	resources.spend_credits("aegis_alliance", 500)
	_check(SaveManager.apply_snapshot(snap, gm, null, world, units, buildings, resources, production, fog, stats), "SaveManager applies snapshot cleanly")
	_check(resources.get_credits("aegis_alliance") == cr_saved, "SaveManager restores exact faction credits")

	# 8. Large maps load cleanly
	for map_id in ["crescent_delta_128", "stormwake_theater_192"]:
		var mdata: Dictionary = reg.call("load_map", map_id)
		_check(not mdata.is_empty() and mdata.has("features"), "Large map loads: %s" % map_id)

	print("=== Stage 11 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
