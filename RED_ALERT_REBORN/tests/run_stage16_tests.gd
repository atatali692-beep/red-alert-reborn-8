extends SceneTree
## Headless Stage 16 test suite validating SpriteAtlasManager (2048x2048 ETC2/ASTC
## VRAM budget, per-biome eviction, 16-direction split hull/turret rects),
## UnitManager independent hull/turret tracking & infantry multi-state animations,
## BuildingManager construction unfold & 50%/25% damage states, and
## IsometricRenderer 16-direction helper & Stage 16 render stats.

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
	_check(bool(reg.call("load_all")), "DataRegistry loads JSON catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	# 1. SpriteAtlasManager: VRAM budget, 2048x2048 page estimate, per-biome eviction, 16-dir split rects
	var am := SpriteAtlasManager.new()
	am.register_atlas("terrain_temperate", "temperate", [512, 512], true)
	am.register_atlas("terrain_desert", "desert", [512, 512], true)
	am.register_atlas("buildings_shared", "shared", [1024, 1024], true)
	var raw_before: float = am.get_estimated_raw_vram_mb()
	var evicted: int = am.set_active_biome("temperate")
	_check(evicted == 1, "Per-biome eviction unloads unused desert atlas")
	_check(am.get_estimated_raw_vram_mb() < raw_before, "Evicting unused biome lowers raw VRAM usage")
	_check(am.is_within_budget(), "Atlas VRAM stays within mobile budget")
	var vstats: Dictionary = am.get_vram_stats()
	_check(int(vstats.get("packed_2048_pages_est", 0)) == 1, "Atlases pack into 1 x 2048x2048 page")
	_check(not am.has_split_turret("tank_aegis"), "Fallback active when split hull/turret not registered")
	am.register_split_vehicle("tank_aegis", 16, [128, 128], [128, 128], 4)
	_check(am.has_split_turret("tank_aegis"), "Split hull/turret style registers cleanly")
	var h_rect: Rect2 = am.get_hull_rect("tank_aegis", 5)
	var t_rect: Rect2 = am.get_turret_rect("tank_aegis", 14)
	_check(h_rect == Rect2(128, 128, 128, 128), "Hull rect resolves 16-dir index 5 correctly")
	_check(t_rect == Rect2(256, 384, 128, 128), "Turret rect resolves 16-dir index 14 correctly")

	# 2. UnitManager: independent hull/turret, damage states (50%/25%), infantry anim states
	var units := UnitManager.new()
	root.add_child(units)
	units.set_dependencies(reg, gm)
	var tank_id: int = units.spawn_unit("aegis_vanguard", Vector2i(8, 8), "aegis_alliance")
	var tank: Dictionary = units.get_unit(tank_id)
	tank["has_turret"] = true
	tank["facing"] = 0.0
	tank["turret_angle"] = PI * 0.5
	_check(units.is_turret_offset_from_hull(tank_id), "Detects tank turret tracking sideways from hull")
	_check(units.get_damage_state(tank_id) == "intact", "Full HP tank reports intact")
	tank["hp"] = float(tank["max_hp"]) * 0.45
	_check(units.get_damage_state(tank_id) == "damaged", "45% HP tank reports damaged")
	tank["hp"] = float(tank["max_hp"]) * 0.20
	_check(units.get_damage_state(tank_id) == "critical", "20% HP tank reports critical")

	var inf_id: int = units.spawn_unit("aegis_striker", Vector2i(10, 10), "aegis_alliance")
	var inf: Dictionary = units.get_unit(inf_id)
	_check(units.get_infantry_anim_state(inf_id) == "idle", "Stationary infantry reports idle")
	inf["vel"] = Vector2(1.0, 0.0)
	_check(units.get_infantry_anim_state(inf_id) == "walk", "Moving infantry reports walk")
	inf["recoil"] = 0.8
	_check(units.get_infantry_anim_state(inf_id) == "fire", "Firing infantry reports fire")
	inf["prone_timer"] = 2.0
	_check(units.get_infantry_anim_state(inf_id) == "crawl", "Prone infantry reports crawl")

	# 3. BuildingManager: construction unfold, damage states, animation phase
	var world := WorldManager.new()
	root.add_child(world)
	world.build_stage1_map(32, 32)
	var buildings := BuildingManager.new()
	root.add_child(buildings)
	buildings.set_dependencies(reg)
	var bid: int = buildings.spawn_building("aegis_radar_dome", Vector2i(6, 6), world, "aegis_alliance")
	_check(buildings.get_damage_state(bid) == "intact", "Full HP building reports intact")
	buildings.start_construction_unfold(bid, 0.5)
	_check(is_equal_approx(float(buildings.get_building(bid)["build_progress"]), 0.0), "start_construction_unfold resets progress to 0")
	buildings.step_visual_anims(0.25)
	var b_mid: Dictionary = buildings.get_building(bid)
	_check(float(b_mid["build_progress"]) > 0.4 and float(b_mid["anim_phase"]) > 0.0, "step_visual_anims advances unfold and anim_phase")
	buildings.step_visual_anims(0.5)
	_check(is_equal_approx(float(buildings.get_building(bid)["build_progress"]), 1.0), "Construction unfold completes at 1.0")
	b_mid["hp"] = float(b_mid["max_hp"]) * 0.48
	_check(buildings.get_damage_state(bid) == "damaged", "48% HP building reports damaged")
	b_mid["hp"] = float(b_mid["max_hp"]) * 0.22
	_check(buildings.get_damage_state(bid) == "critical", "22% HP building reports critical")

	# 4. IsometricRenderer: 16-dir index helper & Stage 16 metrics
	var renderer := IsometricRenderer.new()
	root.add_child(renderer)
	_check(int(renderer.call("_angle_to_dir16", 0.0)) == 0, "dir16 maps 0 rad to index 0")
	_check(int(renderer.call("_angle_to_dir16", PI * 0.5)) == 4, "dir16 maps PI/2 rad to index 4")
	_check(int(renderer.call("_angle_to_dir16", PI)) == 8, "dir16 maps PI rad to index 8")
	var rstats: Dictionary = renderer.get_render_stats()
	_check(
		rstats.has("split_turret_ready")
		and rstats.has("atlas_vram_raw_mb")
		and rstats.has("atlas_vram_etc2_mb")
		and rstats.has("active_biome")
		and rstats.has("packed_2048_pages_est"),
		"Render stats include Stage 16 atlas/turret metrics"
	)

	print("=== Stage 16 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
