extends SceneTree
## Headless Stage 14 & Stage 15 test suite validating FogManager dirty-rect
## partial R8 sync + optional cliff LOS occlusion, MinimapView 10 Hz stats &
## distinct alert ping kinds, and PathfindingManager HPA* abstract chunk graph,
## cached shared BFS flow-field group move, and per-tick time/request budget.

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
	_check(bool(reg.call("load_all")), "DataRegistry loads all JSON data")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	# Build a 64x64 test map with a continuous land corridor and a separate water channel
	var world := WorldManager.new()
	root.add_child(world)
	var test_map := {
		"map_id": "stage15_test",
		"title": "Stage 14-15 Test",
		"biome": "coastal",
		"width": 64,
		"height": 64,
		"features": [
			{"op": "rect", "x": 0, "y": 48, "w": 64, "h": 10, "terrain": "water", "elevation": 0},
			{"op": "rect", "x": 20, "y": 48, "w": 6, "h": 10, "terrain": "bridge", "elevation": 0},
		],
	}
	_check(world.load_map_data(test_map), "WorldManager loads 64x64 Stage 14-15 test map")

	# 1. Stage 14: FogManager dirty-rect partial R8 sync & cliff LOS occlusion
	var units := UnitManager.new()
	root.add_child(units)
	units.set_dependencies(reg, gm)
	var buildings := BuildingManager.new()
	root.add_child(buildings)
	buildings.set_dependencies(reg)
	var fog := FogManager.new()
	root.add_child(fog)
	fog.setup(64, 64)
	fog.set_world(world)

	units.spawn_unit("aegis_vanguard", Vector2i(10, 10), "aegis_alliance")
	var synced1: bool = fog.sync_fog_texture()
	_check(synced1 and fog.full_sync_count == 1, "Initial fog sync performs full R8 upload")

	fog.update_vision(units, buildings, "aegis_alliance", true)
	var synced2: bool = fog.sync_fog_texture()
	_check(synced2 and fog.partial_sync_count >= 1, "Localized vision update triggers partial dirty-rect R8 sync")
	_check(fog.is_visible_cell(10, 10), "Unit cell is visible after vision update")

	# Place a tall cliff wall between unit (10,10) and target (14,10)
	for cy in range(7, 14):
		world.set_terrain(12, cy, WorldManager.TerrainType.CLIFF)
		world.set_elevation(12, cy, 2)
	fog.set_cliff_los(true)
	fog.update_vision(units, buildings, "aegis_alliance", true)
	_check(fog.is_visible_cell(10, 10), "Unit still sees its own cell with cliff LOS enabled")
	_check(not fog.is_visible_cell(14, 10), "High cliff blocks visibility behind cliff wall")
	fog.set_cliff_los(false)

	# 2. Stage 14: MinimapView 10 Hz stats & distinct alert ping kinds
	var mm := MinimapView.new()
	root.add_child(mm)
	mm.setup(world, units, buildings, null)
	mm.set_fog(fog)
	var mstats: Dictionary = mm.get_minimap_stats()
	_check(int(mstats.get("refresh_hz", 0)) == 10, "MinimapView reports 10 Hz bitmap refresh rate")
	var p1: bool = mm.trigger_radar_ping(Vector2(10, 10), "capture")
	mm.step_alerts(0.5, "aegis_alliance")
	_check(p1 and mm.get_active_ping_count() == 1, "MinimapView accepts capture alert ping")
	# Wait past PING_COOLDOWN (3.0s) so additional ping shapes register cleanly
	# Note: PING_LIFETIME is 1.8s, so verify each distinct ping kind is accepted
	mm.step_alerts(3.2, "aegis_alliance")
	var p2: bool = mm.trigger_radar_ping(Vector2(20, 20), "harvester")
	mm.step_alerts(3.2, "aegis_alliance")
	var p3: bool = mm.trigger_radar_ping(Vector2(30, 30), "combat")
	mm.step_alerts(3.2, "aegis_alliance")
	var p4: bool = mm.trigger_radar_ping(Vector2(40, 40), "ready")
	_check(p2 and p3 and p4 and mm.get_active_ping_count() >= 1, "MinimapView accepts harvester, combat, and ready ping kinds")

	# 3. Stage 15: PathfindingManager HPA* abstract chunk graph & corridor pathing
	# Carve a continuous open water strip (y=48..57) without bridge for pure naval graph test
	var pf_map := {
		"map_id": "stage15_hpa_test",
		"title": "Stage 15 HPA Test",
		"biome": "coastal",
		"width": 64,
		"height": 64,
		"features": [
			{"op": "rect", "x": 0, "y": 48, "w": 64, "h": 12, "terrain": "water", "elevation": 0},
		],
	}
	var pf_world := WorldManager.new()
	root.add_child(pf_world)
	pf_world.load_map_data(pf_map)

	var pf := PathfindingManager.new()
	root.add_child(pf)
	pf.setup(pf_world)
	var pf_stats: Dictionary = pf.get_stats()
	_check(int(pf_stats.get("land_graph_nodes", 0)) > 0, "PathfindingManager builds land HPA* abstract graph")
	_check(int(pf_stats.get("naval_graph_nodes", 0)) > 0, "PathfindingManager builds naval HPA* abstract graph")

	var land_corridor: Array[Vector2i] = pf.find_abstract_chunk_path(
		Vector2(4, 4), Vector2(58, 4), PathfindingManager.Domain.VEHICLE
	)
	_check(land_corridor.size() >= 4 and land_corridor[0] == Vector2i(0, 0) and land_corridor[-1] == Vector2i(3, 0), "Land HPA* corridor spans chunks (0,0)->(3,0)")

	var naval_corridor: Array[Vector2i] = pf.find_abstract_chunk_path(
		Vector2(4, 54), Vector2(58, 54), PathfindingManager.Domain.NAVAL
	)
	_check(naval_corridor.size() >= 4 and naval_corridor[0] == Vector2i(0, 3) and naval_corridor[-1] == Vector2i(3, 3), "Naval HPA* corridor spans chunks (0,3)->(3,3)")

	var naval_blocked: Array[Vector2i] = pf.find_abstract_chunk_path(
		Vector2(4, 4), Vector2(58, 54), PathfindingManager.Domain.NAVAL
	)
	_check(naval_blocked.is_empty(), "Naval HPA* rejects disconnected land chunk")

	# 4. Stage 15: Shared BFS flow-field group move & LRU caching
	var goal_cell := Vector2i(20, 20)
	var ff1: Dictionary = pf.compute_flow_field(goal_cell, PathfindingManager.Domain.VEHICLE, 16)
	var dist_map: Dictionary = ff1.get("dist", {})
	_check(not ff1.is_empty() and dist_map.has(goal_cell) and int(dist_map[goal_cell]) == 0, "Flow field seeds goal distance 0")
	var hits_before: int = int(pf.get_stats().get("flow_cache_hits", 0))
	var ff2: Dictionary = pf.compute_flow_field(goal_cell, PathfindingManager.Domain.VEHICLE, 16)
	var hits_after: int = int(pf.get_stats().get("flow_cache_hits", 0))
	_check(not ff2.is_empty() and hits_after == hits_before + 1, "Repeat flow field request hits cache")

	var flow_dir: Vector2 = pf.sample_flow_direction(ff1, Vector2(15, 20))
	_check(flow_dir.length() > 0.9 and flow_dir.x > 0.5, "Flow field direction points normalized toward goal")

	# 5. Stage 15: Tick request budget on 50-unit batch & cache invalidation
	for i in range(50):
		pf.enqueue_path_request(i, Vector2(4, 4), Vector2(28, 28), PathfindingManager.Domain.VEHICLE)
	var processed: int = pf.flush_budget(8)
	var stats_after_flush: Dictionary = pf.get_stats()
	_check(processed >= 1 and processed <= 8, "flush_budget respects max request cap on 50-unit batch")
	_check(int(stats_after_flush.get("pending_requests", 0)) == 50 - processed, "Pending queue retains remaining requests")
	_check(float(stats_after_flush.get("last_tick_ms", -1.0)) >= 0.0, "flush_budget reports non-negative last_tick_ms")

	pf.invalidate_chunk(1, 1)
	_check(int(pf.get_stats().get("flow_cache_size", -1)) == 0, "invalidate_chunk clears cached flow fields")

	print("=== Stage 14-15 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
