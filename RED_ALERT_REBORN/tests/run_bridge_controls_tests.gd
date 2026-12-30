extends SceneTree
## Automated headless regression suite verifying:
## 1) Manual Force-Fire command lets armed units (including starting Vanguard tank & artillery)
##    deliberately bombard and collapse bridge cells without an enemy standing on the bridge.
## 2) One Engineer rebuilds an ENTIRE connected collapsed bridge span (RA2 bridge repair hut style)
##    and is consumed.
## 3) Tapping/commanding a collapsed bridge from afar walks the Engineer to the shore and sets
##    pending_bridge_repair_cell.
## 4) IsometricRenderer draws collapsed bridge pilings & shore repair hut marker; HUD exposes Force-Fire.
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_bridge_controls_tests.gd

var _passes: int = 0
var _failures: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — Force-Fire & Bridge Repair Hut Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	var reg: Node = root.get_node_or_null("DataRegistry")
	var gm: Node = root.get_node_or_null("GameManager")
	if reg == null or gm == null:
		_assert_true(false, "DataRegistry and GameManager autoloads available")
		quit(1)
		return
	var world := WorldManager.new()
	var units := UnitManager.new()
	var buildings := BuildingManager.new()
	var projectiles := ProjectileManager.new()
	var effects := EffectManager.new()
	var combat := CombatManager.new()
	var spatial := SpatialHash2D.new(3.5)
	var bus := CommandBus.new()
	for n in [world, units, buildings, projectiles, effects, combat, bus]:
		root.add_child(n)
	units.set_dependencies(reg, gm)
	buildings.set_dependencies(reg)
	bus.set_dependencies(world, units, buildings, null, null, effects)

	world.build_stage1_map(32, 32)
	var b1 := Vector2i(13, 16)
	var b2 := Vector2i(14, 16)
	world.set_terrain(b2.x, b2.y, WorldManager.TerrainType.BRIDGE)
	world.cell_flags[b2.y * world.width + b2.x] |= WorldManager.FLAG_DESTRUCTIBLE_BRIDGE

	# 1) Force-Fire bombardment collapses bridge even with zero enemy units
	var art_id: int = units.spawn_unit("aegis_artillery", Vector2i(10, 16), "aegis_alliance")
	bus.enqueue("force_fire", "aegis_alliance", {"unit_ids": [art_id], "pos": Vector2(float(b1.x), float(b1.y))})
	bus.flush(1)
	var art: Dictionary = units.get_unit(art_id)
	_assert_true(
		str(art.get("state", "")) == "force_fire" and str(art.get("target_kind", "")) == "ground",
		"CommandBus force_fire arms ground bombardment order"
	)
	art["cooldown"] = 0.0
	art["facing"] = 0.0
	art["turret_angle"] = 0.0
	for t in range(180):
		spatial.clear()
		for u in units.get_all_units():
			if u["alive"]:
				spatial.insert(int(u["id"]), u["pos"])
		units.step_movement(0.1, world, spatial, buildings)
		combat.step(0.1, t, units, buildings, projectiles, effects, spatial, world, null)
		projectiles.step(0.1, units, buildings, effects, spatial, world)
		if world.is_collapsed_bridge_cell(b1.x, b1.y):
			break
	_assert_true(
		world.is_collapsed_bridge_cell(b1.x, b1.y),
		"Manual Force-Fire collapses empty bridge cell via real Combat/Projectile pipeline"
	)

	# 2) Starting Aegis Vanguard (ap_precision) also has bridge_damage_mult > 0
	var ap_wh: Dictionary = reg.call("get_warhead", "ap_precision")
	_assert_true(
		float(ap_wh.get("bridge_damage_mult", 0.0)) > 0.0,
		"ap_precision warhead allows starting tanks to bombard bridges"
	)

	# 3) Collapse second adjacent cell, verify 1 Engineer repairs ENTIRE connected span
	world.destroy_bridge_cell(b2.x, b2.y)
	_assert_true(
		world.is_collapsed_bridge_cell(b1.x, b1.y) and world.is_collapsed_bridge_cell(b2.x, b2.y),
		"Two adjacent bridge cells collapsed"
	)
	_assert_true(
		world.has_adjacent_collapsed_bridge(13, 15),
		"Adjacent shore tile reports repair-hut marker needed"
	)
	var far_eng: int = units.spawn_unit("aegis_engineer", Vector2i(13, 10), "aegis_alliance")
	_assert_true(
		units.issue_engineer_repair_bridge_order(far_eng, b1, world),
		"Engineer accepts collapsed bridge repair order from afar"
	)
	_assert_true(
		units.get_unit(far_eng).get("pending_bridge_repair_cell", Vector2i(-1, -1)) == b1,
		"Far Engineer records pending_bridge_repair_cell to auto-repair on arrival"
	)

	var near_eng: int = units.spawn_unit("aegis_engineer", Vector2i(13, 15), "aegis_alliance")
	var ok_span: bool = units.try_engineer_repair_bridge(near_eng, b1, world)
	_assert_true(
		ok_span
		and world.get_terrain(b1.x, b1.y) == WorldManager.TerrainType.BRIDGE
		and world.get_terrain(b2.x, b2.y) == WorldManager.TerrainType.BRIDGE,
		"Single Engineer rebuilds entire connected collapsed bridge span"
	)
	_assert_true(not bool(units.get_unit(near_eng)["alive"]), "Engineer is consumed after rebuilding bridge span")

	# 4) Verify HUD & Renderer wiring
	var hud_src: String = _read_text("res://scripts/interface/hud_controller.gd")
	var rend_src: String = _read_text("res://scripts/world/isometric_renderer.gd")
	_assert_true(
		hud_src.find("_force_fire_btn") >= 0 and hud_src.find("arm_force_fire()") >= 0,
		"HudController exposes Force-Fire button wired to SelectionManager.arm_force_fire()"
	)
	_assert_true(
		rend_src.find("_draw_collapsed_bridge_marker") >= 0
		and rend_src.find("_draw_bridge_repair_hut") >= 0,
		"IsometricRenderer renders broken bridge pilings and shore repair hut marker"
	)

	for n in [bus, combat, effects, projectiles, buildings, units, world]:
		n.queue_free()
	print("Bridge Controls Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _read_text(res_path: String) -> String:
	var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	var txt: String = f.get_as_text()
	f.close()
	return txt


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
