extends SceneTree
## Headless Stage 12/14/15 test suite validating WorldMap v2 zlib round-trip,
## Gem fields (2x yield), water depth & naval/amphibious passability, destructible
## & repairable bridges, multi-domain PathfindingManager (chunk invalidation & budget),
## FogManager per-faction non-cheating vision + dirty rect, and MinimapView pings.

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

	var world := WorldManager.new()
	root.add_child(world)
	var test_map := {
		"map_id": "stage12_test",
		"title": "Stage 12 Test",
		"biome": "coastal",
		"width": 32,
		"height": 32,
		"features": [
			{"op": "rect", "x": 10, "y": 0, "w": 8, "h": 32, "terrain": "water", "elevation": 0},
			{"op": "rect", "x": 10, "y": 14, "w": 8, "h": 2, "terrain": "bridge", "elevation": 0},
			{"op": "ore_field", "cx": 4, "cy": 8, "radius": 2, "richness": 600, "ore_type": "gold"},
			{"op": "ore_field", "cx": 26, "cy": 8, "radius": 2, "richness": 600, "ore_type": "gems"},
		],
	}
	_check(world.load_map_data(test_map), "WorldManager loads Stage 12 test map")

	# 1. Gems & 2x yield multiplier
	_check(world.get_ore_type(4, 8) == WorldManager.ORE_GOLD, "Gold ore cell typed ORE_GOLD")
	_check(world.get_ore_type(26, 8) == WorldManager.ORE_GEMS, "Gem cell typed ORE_GEMS")
	_check(is_equal_approx(world.get_ore_value_mult(4, 8), 1.0), "Gold ore value mult is 1.0x")
	_check(is_equal_approx(world.get_ore_value_mult(26, 8), 2.0), "Gem ore value mult is 2.0x")
	_check(not world.gem_cells.is_empty(), "WorldManager tracks gem_cells list")

	# 2. Water depth & naval / amphibious layers
	_check(world.get_water_depth(10, 4) == 1, "Shoreline water cell has depth 1")
	_check(world.get_water_depth(13, 4) >= 2, "Mid-channel water cell has depth >= 2")
	_check(world.is_naval_cell(13, 4), "Deep water cell is naval-passable")
	_check(not world.is_naval_cell(4, 4), "Grass cell is not naval-passable")
	_check(world.is_amphibious_cell(4, 4), "Grass cell is amphibious-passable")
	_check(world.is_amphibious_cell(13, 4), "Water cell is amphibious-passable")

	# 3. WorldMap v2 zlib pack/unpack round-trip
	var blob: PackedByteArray = world.export_v2_blob()
	_check(blob.size() > 16 and blob.size() < 32 * 32 * 7, "WorldMapV2 compresses layers below raw size")
	var world2 := WorldManager.new()
	root.add_child(world2)
	_check(world2.load_v2_blob(blob), "WorldMapV2 blob loads into second WorldManager")
	_check(world2.get_ore_type(26, 8) == WorldManager.ORE_GEMS, "WorldMapV2 preserves ORE_GEMS layer")
	_check(world2.get_water_depth(13, 4) == world.get_water_depth(13, 4), "WorldMapV2 preserves water_depth")
	var summary: Dictionary = world2.get_world_map_v2_summary()
	_check(int(summary.get("format_version", 0)) == 2, "WorldMapV2 summary reports version 2")
	_check(int(summary.get("gem_cells", 0)) > 0, "WorldMapV2 summary counts gem cells")

	# 4. Destructible & repairable bridges
	_check(world.is_walkable_cell(13, 14), "Intact bridge cell is walkable")
	_check(world.destroy_bridge_cell(13, 14), "destroy_bridge_cell converts bridge to water")
	_check(not world.is_walkable_cell(13, 14), "Destroyed bridge blocks land movement")
	_check(world.is_naval_cell(13, 14), "Destroyed bridge opens naval passage")
	_check(world.repair_bridge_cell(13, 14), "repair_bridge_cell restores flagged bridge")
	_check(world.is_walkable_cell(13, 14), "Repaired bridge is walkable again")

	# 5. Multi-domain PathfindingManager
	var pf := PathfindingManager.new()
	root.add_child(pf)
	pf.setup(world)
	var air_p: PackedVector2Array = pf.find_path(Vector2(2, 2), Vector2(28, 28), PathfindingManager.Domain.AIR)
	_check(air_p.size() == 2, "AIR domain routes direct straight line")
	var nav_p: PackedVector2Array = pf.find_path(Vector2(13, 2), Vector2(13, 10), PathfindingManager.Domain.NAVAL)
	_check(nav_p.size() > 2, "NAVAL domain routes through water channel")
	var nav_bad: PackedVector2Array = pf.find_path(Vector2(2, 2), Vector2(13, 10), PathfindingManager.Domain.NAVAL)
	_check(nav_bad.is_empty(), "NAVAL domain rejects land start cell")
	var amp_p: PackedVector2Array = pf.find_path(Vector2(6, 5), Vector2(22, 5), PathfindingManager.Domain.AMPHIBIOUS)
	_check(amp_p.size() > 2, "AMPHIBIOUS domain crosses water directly")

	pf.invalidate_cell(Vector2i(13, 14))
	_check(pf.get_dirty_chunk_count() >= 1, "PathfindingManager marks chunk dirty on invalidation")
	var processed_cb := {"count": 0}
	for i in range(10):
		pf.enqueue_path_request(
			i, Vector2(2, 2), Vector2(8, 8), PathfindingManager.Domain.VEHICLE,
			func(_uid: int, _path: PackedVector2Array) -> void: processed_cb["count"] += 1
		)
	var done: int = pf.flush_budget(4)
	_check(done == 4 and pf.get_pending_request_count() == 6, "PathfindingManager enforces per-tick request budget")
	_check(int(processed_cb["count"]) == 4, "PathfindingManager invokes queued path callbacks")

	# 6. FogManager per-faction non-cheating vision + dirty rect
	var units := UnitManager.new()
	root.add_child(units)
	units.set_dependencies(reg, gm)
	var buildings := BuildingManager.new()
	root.add_child(buildings)
	buildings.set_dependencies(reg)
	var fog := FogManager.new()
	root.add_child(fog)
	fog.setup(32, 32)
	units.spawn_unit("aegis_vanguard", Vector2i(4, 24), "aegis_alliance")
	units.spawn_unit("iron_brawler", Vector2i(26, 24), "iron_pact")
	fog.update_vision(units, buildings, "aegis_alliance", true)
	_check(fog.get_last_dirty_rect().has_area(), "FogManager tracks last dirty rect on vision update")
	fog.update_faction_vision("iron_pact", units, buildings)
	_check(fog.is_visible_to_faction("iron_pact", Vector2(26, 24)), "Enemy sees its own unit")
	_check(not fog.is_visible_to_faction("iron_pact", Vector2(4, 24)), "Enemy cannot cheat-see distant player unit")

	# 7. MinimapView distinct alert ping kinds
	var mm := MinimapView.new()
	root.add_child(mm)
	_check(mm.trigger_radar_ping(Vector2(10, 10), "capture"), "MinimapView accepts capture alert ping")
	_check(mm.get_active_ping_count() == 1, "MinimapView tracks active capture ping")
	_check(mm.get_radar_state_label("aegis_alliance") == "ONLINE", "MinimapView radar ONLINE fallback intact")

	print("=== Stage 12 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
