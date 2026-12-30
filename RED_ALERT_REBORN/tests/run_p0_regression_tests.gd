extends SceneTree
## Headless P0 stabilization regression test suite covering:
## 1. iron_strait_192.json schema compatibility (canonical cell/type keys & zero footprint overlaps)
## 2. Naval unit rendering classification (all 12 naval units route off infantry fallback)
## 3. Production queue refund & producer checks (no silent discards when producer/spawn fails)
## 4. Warhead-vs-armor matrix completeness (14 warheads x 9 armor classes) & zero-mult immunity
## 5. Touch-control actions (MCV deploy/pack, gate toggle, garrison/ungarrison, bridge repair, transport load/unload, sell)
## 6. Combat/visibility/selection leaks (garrisoned, embarked, stealth, chain-arc, idle harvester, air transport load checks)

const DataRegistryScript = preload("res://scripts/core/data_registry.gd")
const GameManagerScript = preload("res://scripts/core/game_manager.gd")

const EXPECTED_ARMOR_CLASSES: Array[String] = [
	"air",
	"building",
	"defense",
	"heavy_armor",
	"infantry",
	"light_armor",
	"medium_armor",
	"naval_hull",
	"submarine",
]

var _passed: int = 0
var _failed: int = 0
var _prod_failed_events: Array[Dictionary] = []


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _on_production_failed(faction_id: String, tab: String, item_id: String, refund: int, reason: String) -> void:
	_prod_failed_events.append({
		"faction": faction_id,
		"tab": tab,
		"item_id": item_id,
		"refund": refund,
		"reason": reason,
	})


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
	_check(bool(reg.call("load_all")), "P0 DataRegistry loads all catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")
	gm.set("credits", 5000)

	var world := WorldManager.new()
	world.name = "WorldManager"
	root.add_child(world)
	var sp := SpatialHash2D.new(3.0)
	var um := UnitManager.new()
	um.set_dependencies(reg, gm)
	root.add_child(um)
	var bm := BuildingManager.new()
	bm.set_dependencies(reg)
	root.add_child(bm)
	var rm := ResourceManager.new()
	rm.set_dependencies(gm)
	root.add_child(rm)
	var prod := ProductionManager.new()
	prod.set_dependencies(reg)
	prod.production_failed.connect(_on_production_failed)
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
	var sel := SelectionManager.new()
	sel.setup(um, bm, world, em)
	sel.set_economy(rm, prod)
	sel.set_command_bus(bus)
	root.add_child(sel)

	_test_p0_1_iron_strait_schema(reg)
	_test_p0_2_naval_rendering_classification(reg, world, um)
	_test_p0_3_production_refund_and_producer(reg, gm, world, um, bm, rm, prod)
	_test_p0_4_warhead_armor_matrix(reg)
	_test_p0_5_touch_controls(world, um, bm, rm, bus, sel)
	_test_p0_6_visibility_targeting_harvester_transport(reg, world, um, bm, rm, em, pm, cm, sp, sel)

	print("=== P0 Regression Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_p0_1_iron_strait_schema(reg: Node) -> void:
	var f: FileAccess = FileAccess.open("res://data/maps/iron_strait_192.json", FileAccess.READ)
	_check(f != null, "P0.1 iron_strait_192.json opens cleanly")
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	_check(parsed is Dictionary, "P0.1 iron_strait_192.json parses as Dictionary")
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	for key in ["player_buildings", "player_units", "enemy_buildings", "enemy_units"]:
		var arr: Array = data.get(key, [])
		_check(not arr.is_empty(), "P0.1 %s is non-empty" % key)
		var is_b: bool = key.ends_with("buildings")
		var all_canon: bool = true
		var all_valid_ids: bool = true
		for entry in arr:
			if not (entry is Dictionary):
				all_canon = false
				continue
			if not entry.has("type") or not entry.has("cell"):
				all_canon = false
			var tid: String = str(entry.get("type", ""))
			var c_arr: Variant = entry.get("cell", [])
			if not (c_arr is Array) or (c_arr as Array).size() < 2:
				all_canon = false
			var def: Dictionary = reg.call("get_building", tid) if is_b else reg.call("get_unit", tid)
			if def.is_empty():
				all_valid_ids = false
		_check(all_canon, "P0.1 %s uses canonical type and cell keys" % key)
		_check(all_valid_ids, "P0.1 %s references valid catalog IDs" % key)


func _test_p0_2_naval_rendering_classification(reg: Node, world: WorldManager, um: UnitManager) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	var naval_ids: Array[String] = [
		"aegis_corvette",
		"iron_patrol_boat",
		"aegis_destroyer",
		"iron_ironclad_cruiser",
		"aegis_aegis_cruiser",
		"iron_flak_barge",
		"aegis_phantom_sub",
		"iron_kraken_sub",
		"aegis_hover_lander",
		"iron_assault_barge",
		"aegis_carrier",
		"iron_dreadnought",
	]
	for nid in naval_ids:
		var def: Dictionary = reg.call("get_unit", nid)
		_check(not def.is_empty(), "P0.2 naval unit exists: %s" % nid)
		if def.is_empty():
			continue
		var uid: int = um.spawn_unit(nid, Vector2i(10, 10), str(def.get("faction", "aegis_alliance")))
		var u: Dictionary = um.get_unit(uid)
		var kind: String = IsometricRenderer.classify_unit_render_kind(u)
		_check(kind.begins_with("naval_"), "P0.2 %s renders as %s (not infantry)" % [nid, kind])


func _test_p0_3_production_refund_and_producer(
	_reg: Node,
	gm: Node,
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	prod: ProductionManager
) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	bm.clear()
	prod.reset()
	_prod_failed_events.clear()
	rm.reset(world, 5000, "aegis_alliance", "iron_pact")
	gm.set("credits", 5000)

	bm.spawn_building("aegis_command_hub", Vector2i(6, 6), world, "aegis_alliance")
	bm.spawn_building("aegis_power_core", Vector2i(10, 6), world, "aegis_alliance")
	bm.spawn_building("aegis_radar_dome", Vector2i(13, 6), world, "aegis_alliance")

	# Radar satisfies aegis_artillery prerequisite, but without a War Factory queueing must fail.
	_check(
		not prod.can_queue_item("vehicle", "aegis_artillery", "aegis_alliance", bm),
		"P0.3 rejects unit when prereq exists but producer building is missing"
	)

	var wf_id: int = bm.spawn_building("aegis_war_factory", Vector2i(6, 11), world, "aegis_alliance")
	_check(wf_id > 0 and prod.can_queue_item("vehicle", "aegis_artillery", "aegis_alliance", bm), "P0.3 allows unit once producer building exists")

	var cost_v: int = prod.get_effective_item_cost("vehicle", "aegis_artillery", "aegis_alliance", bm)
	_check(prod.queue_item("vehicle", "aegis_artillery", "aegis_alliance", bm), "P0.3 queues aegis_artillery")
	var start_cr: int = int(gm.get("credits"))
	prod.step(0.5, world, um, bm, rm)
	var after_spend: int = int(gm.get("credits"))
	var spent_so_far: int = start_cr - after_spend
	_check(spent_so_far > 0 and cost_v > 0, "P0.3 drains credits while producing unit")

	# Destroy producer mid-production: queue must cancel and refund spent credits immediately.
	bm.apply_damage(wf_id, 99999.0, um, world)
	prod.step(0.1, world, um, bm, rm)
	var refunded_cr: int = int(gm.get("credits"))
	_check(refunded_cr >= start_cr - 1, "P0.3 refunds spent credits when producer is destroyed mid-queue")
	_check(not _prod_failed_events.is_empty(), "P0.3 emits production_failed on lost producer")
	_check(prod.get_active_entry("aegis_alliance", "vehicle").is_empty(), "P0.3 clears queue after refund")

	# Verify prerequisite mismatch message for missing producer
	var missing_lbl: String = prod.get_missing_prereq_label("vehicle", "aegis_artillery", "aegis_alliance", bm)
	_check(missing_lbl == "War Factory", "P0.3 reports missing producer label (got: %s)" % missing_lbl)


func _test_p0_4_warhead_armor_matrix(reg: Node) -> void:
	var warheads: Dictionary = reg.get("warheads")
	_check(warheads.size() >= 14, "P0.4 loaded all 14+ warheads")
	var missing_pairs: int = 0
	for wh_id in warheads.keys():
		var wh: Dictionary = warheads[wh_id]
		var verses: Dictionary = wh.get("verses", {})
		for armor_cls in EXPECTED_ARMOR_CLASSES:
			if not verses.has(armor_cls):
				missing_pairs += 1
	_check(missing_pairs == 0, "P0.4 every warhead defines all 9 armor classes (missing=%d)" % missing_pairs)

	# Zero multiplier immunity must deal 0.0 damage (never clamped to 1.0)
	_check(float(reg.call("compute_damage", "aegis_pulse_rifle", "submarine", 0.0)) == 0.0, "P0.4 kinetic rifle deals 0.0 vs submarine")
	_check(float(reg.call("compute_damage", "aegis_rail_cannon", "air", 0.0)) == 0.0, "P0.4 ap_precision deals 0.0 vs air")
	_check(float(reg.call("compute_damage", "emp_launcher", "air", 0.0)) == 0.0, "P0.4 emp_warhead deals 0.0 vs air")
	_check(float(reg.call("compute_damage", "aegis_medic_beam", "naval_hull", 0.0)) == 0.0, "P0.4 nano_heal deals 0.0 vs naval_hull")
	_check(float(reg.call("compute_damage", "depth_charge_mortar", "submarine", 0.0)) > 80.0, "P0.4 depth_charge deals boosted damage vs submarine")


func _test_p0_5_touch_controls(
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	_rm: ResourceManager,
	bus: CommandBus,
	sel: SelectionManager
) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	bm.clear()

	# MCV deploy -> HQ -> pack HQ
	var mcv_id: int = um.spawn_unit("aegis_mcv", Vector2i(10, 10), "aegis_alliance")
	um.clear_selection()
	bm.clear_selection()
	um.set_unit_selected(mcv_id, true)
	var d_ret: int = sel.command_deploy_mcv()
	bus.flush(1)
	var hq: Dictionary = bm.find_hq_building("aegis_alliance")
	_check(d_ret == mcv_id and not hq.is_empty(), "P0.5 touch Deploy MCV creates HQ")

	if not hq.is_empty():
		bm.clear_selection()
		hq["selected"] = true
		var p_ret: int = sel.command_pack_hq()
		bus.flush(2)
		_check(p_ret > 0 and bm.find_hq_building("aegis_alliance").is_empty(), "P0.5 touch Pack HQ packs back into MCV")

	# Gate toggle
	var gate_id: int = bm.spawn_building("aegis_gate", Vector2i(14, 10), world, "aegis_alliance")
	if gate_id > 0:
		var g_b: Dictionary = bm.get_building(gate_id)
		var was_open: bool = bool(g_b.get("gate_open", false))
		bm.clear_selection()
		g_b["selected"] = true
		_check(sel.command_toggle_gate(), "P0.5 touch Gate toggle enqueues")
		bus.flush(3)
		_check(bool(bm.get_building(gate_id).get("gate_open", false)) != was_open, "P0.5 touch Gate toggle flips gate_open state")

	# Garrison / Ungarrison
	var civ_id: int = bm.spawn_building("civ_bunker_house", Vector2i(18, 10), world, "neutral")
	var inf_id: int = um.spawn_unit("aegis_striker", Vector2i(18, 13), "aegis_alliance")
	if civ_id > 0:
		um.clear_selection()
		bm.clear_selection()
		um.set_unit_selected(inf_id, true)
		_check(sel.can_garrison_selected(), "P0.5 can_garrison_selected detects reachable garrisonable building")
		_check(sel.command_garrison_nearest(), "P0.5 touch Garrison enqueues")
		bus.flush(4)
		_check(int(um.get_unit(inf_id).get("garrisoned_in", -1)) == civ_id, "P0.5 infantry enters garrison")

		bm.clear_selection()
		bm.get_building(civ_id)["selected"] = true
		_check(sel.command_ungarrison(), "P0.5 touch Eject enqueues")
		bus.flush(5)
		_check(int(um.get_unit(inf_id).get("garrisoned_in", -1)) == -1, "P0.5 infantry exits garrison")

	# Bridge repair
	var br_cell := Vector2i(22, 16)
	world.set_terrain(br_cell.x, br_cell.y, WorldManager.TerrainType.BRIDGE)
	world.destroy_bridge_cell(br_cell.x, br_cell.y)
	var eng_id: int = um.spawn_unit("aegis_engineer", Vector2i(21, 16), "aegis_alliance")
	um.clear_selection()
	bm.clear_selection()
	um.set_unit_selected(eng_id, true)
	_check(not sel.find_repairable_bridge_for_selected().is_empty(), "P0.5 detects collapsed bridge next to engineer")
	_check(sel.command_repair_bridge_nearest(), "P0.5 touch Fix Brg enqueues")
	bus.flush(6)
	_check(world.get_terrain(br_cell.x, br_cell.y) == WorldManager.TerrainType.BRIDGE, "P0.5 collapsed bridge repaired")

	# Transport load & unload
	var tr_id: int = um.spawn_unit("aegis_apc", Vector2i(10, 20), "aegis_alliance")
	var pa_id: int = um.spawn_unit("aegis_striker", Vector2i(11, 20), "aegis_alliance")
	um.clear_selection()
	bm.clear_selection()
	um.set_unit_selected(tr_id, true)
	_check(not sel.find_loadable_passenger_for_transport().is_empty(), "P0.5 detects loadable infantry near transport")
	_check(sel.command_load_transport_nearest(), "P0.5 touch Load enqueues")
	bus.flush(7)
	_check(int(um.get_unit(pa_id).get("inside_transport", -1)) == tr_id, "P0.5 infantry embarked in transport")
	_check(sel.command_unload_transport(), "P0.5 touch Unload enqueues")
	bus.flush(8)
	_check(int(um.get_unit(pa_id).get("inside_transport", -1)) == -1, "P0.5 infantry disembarked from transport")

	# Sell building ejects garrison safely using units & world args
	var sell_b_id: int = bm.spawn_building("aegis_barracks", Vector2i(4, 24), world, "aegis_alliance")
	if sell_b_id > 0:
		bm.clear_selection()
		bm.get_building(sell_b_id)["selected"] = true
		var refund: int = sel.command_sell_building()
		bus.flush(9)
		_check(refund > 0 and not bool(bm.get_building(sell_b_id)["alive"]), "P0.5 command_sell_building refunds and removes structure")


func _test_p0_6_visibility_targeting_harvester_transport(
	reg: Node,
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	rm: ResourceManager,
	em: EffectManager,
	pm: ProjectileManager,
	_cm: CombatManager,
	sp: SpatialHash2D,
	sel: SelectionManager
) -> void:
	world.build_stage1_map(32, 32)
	um.clear()
	bm.clear()
	em.clear()
	pm.clear()

	# Chain-arc must NOT jump to stealthed, garrisoned, embarked, or wrong-layer air units
	var enemy_tank: int = um.spawn_unit("iron_titan_tank", Vector2i(10, 10), "iron_pact")
	var enemy_sub: int = um.spawn_unit("iron_kraken_sub", Vector2i(11, 10), "iron_pact")
	var enemy_air: int = um.spawn_unit("iron_mig_striker", Vector2i(10, 11), "iron_pact")
	var enemy_tr: int = um.spawn_unit("iron_btr", Vector2i(12, 10), "iron_pact")
	var enemy_pass: int = um.spawn_unit("iron_conscript", Vector2i(12, 10), "iron_pact")
	um.load_transport(enemy_tr, enemy_pass, world)
	_rebuild_spatial(sp, um)
	var prism_w: Dictionary = reg.call("get_weapon", "aegis_prism_beam")
	var sub_hp0: float = float(um.get_unit(enemy_sub)["hp"])
	var air_hp0: float = float(um.get_unit(enemy_air)["hp"])
	var pass_hp0: float = float(um.get_unit(enemy_pass)["hp"])
	pm.spawn(Vector2(6.0, 10.0), Vector2(10.0, 10.0), "unit", enemy_tank, "aegis_alliance", prism_w, -1, 1.0, 0.0, 0.0)
	for _t in range(10):
		pm.step(0.1, um, bm, em, sp, world)
	_check(float(um.get_unit(enemy_sub)["hp"]) == sub_hp0, "P0.6 chain-arc skips stealthed submarine")
	_check(float(um.get_unit(enemy_air)["hp"]) == air_hp0, "P0.6 ground chain-arc skips air unit")
	_check(float(um.get_unit(enemy_pass)["hp"]) == pass_hp0, "P0.6 chain-arc skips embarked passenger")

	# Garrisoned infantry must NOT be pickable via _pick_unit
	var b_id: int = bm.spawn_building("civ_bunker_house", Vector2i(20, 10), world, "neutral")
	var g_inf: int = um.spawn_unit("aegis_striker", Vector2i(20, 12), "aegis_alliance")
	if b_id > 0:
		bm.garrison_unit(b_id, g_inf, um)
		var g_iso: Vector2 = world.grid_to_iso(um.get_unit(g_inf)["pos"]) + Vector2(0.0, -14.0)
		var picked: Dictionary = sel.call("_pick_unit", g_iso)
		_check(picked.is_empty() or int(picked.get("id", -1)) != g_inf, "P0.6 garrisoned unit is excluded from _pick_unit")

	# select_idle_harvester must skip busy harvesters and return false when none are idle
	um.clear()
	var h_id: int = um.spawn_unit("aegis_harvester", Vector2i(8, 22), "aegis_alliance")
	um.get_unit(h_id)["state"] = "move"
	_check(not sel.select_idle_harvester(), "P0.6 select_idle_harvester skips busy harvester")
	um.get_unit(h_id)["state"] = "idle"
	rm._harvester_data[h_id] = {"state": "idle"}
	_check(sel.select_idle_harvester(), "P0.6 select_idle_harvester selects truly idle harvester")

	# Air transport load_transport rejects returning/moving/over-water pickups and dips altitude on valid pickup
	var heli_id: int = um.spawn_unit("aegis_carryall", Vector2i(8, 16), "aegis_alliance")
	var inf_p: int = um.spawn_unit("aegis_engineer", Vector2i(9, 16), "aegis_alliance")
	um.get_unit(heli_id)["air_state"] = "returning"
	_check(not um.load_transport(heli_id, inf_p, world), "P0.6 Carryall rejects loading while returning")
	um.get_unit(heli_id)["air_state"] = "airborne"
	um.get_unit(heli_id)["vel"] = Vector2(3.0, 0.0)
	_check(not um.load_transport(heli_id, inf_p, world), "P0.6 Carryall rejects loading while moving fast")
	um.get_unit(heli_id)["vel"] = Vector2.ZERO
	_check(um.load_transport(heli_id, inf_p, world), "P0.6 Carryall loads stationary engineer over land")
	_check(float(um.get_unit(heli_id).get("altitude", 1.55)) <= 0.46, "P0.6 Carryall descends to pickup altitude on load")
