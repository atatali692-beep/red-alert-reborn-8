extends SceneTree
## Headless Stage 19 test suite validating full Aegis Alliance & Iron Pact
## ground rosters (28 units, 23 buildings, 26 weapons, 12 warheads), full Iron
## Pact playability & prereq chains, 51 direct cameo icon mappings, ballistic
## arcs, homing missiles + trails, chained prism/arc beams, heal beams, all 4
## status effects (emp/burn/slow/heal), CombatManager fire_on_move/min_range/
## target_layers enforcement, EffectManager/ProjectileManager 512 pools &
## priority eviction, and rock-paper-scissors damage matrix.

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
		if bool(u["alive"]):
			sp.insert(int(u["id"]), u["pos"])


func _run_all() -> void:
	var reg: Node = DataRegistryScript.new()
	reg.name = "DataRegistry"
	root.add_child(reg)
	_check(bool(reg.call("load_all")), "DataRegistry loads Stage 19 JSON catalogs")

	var gm: Node = GameManagerScript.new()
	gm.name = "GameManager"
	root.add_child(gm)
	gm.set("player_faction", "aegis_alliance")
	gm.set("enemy_faction", "iron_pact")

	_test_rosters_and_prereqs(reg)
	_test_icons_linkage(reg)
	_test_rps_combat_matrix(reg)

	var world := WorldManager.new()
	world.name = "WorldManager"
	root.add_child(world)
	world.build_stage1_map(32, 32)
	var sp := SpatialHash2D.new(3.0)
	var um := UnitManager.new()
	um.set_dependencies(reg, gm)
	root.add_child(um)
	var bm := BuildingManager.new()
	bm.set_dependencies(reg)
	root.add_child(bm)
	var em := EffectManager.new()
	root.add_child(em)
	var pm := ProjectileManager.new()
	root.add_child(pm)
	var cm := CombatManager.new()
	root.add_child(cm)

	_test_projectiles_and_chains(reg, um, bm, em, pm, sp, world)
	_test_status_effects(world, um, sp)
	_test_effect_pool_priority(em)
	_test_combat_rules(reg, world, um, bm, em, pm, cm, sp)

	print("=== Stage 19 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_rosters_and_prereqs(reg: Node) -> void:
	var units: Dictionary = reg.get("units")
	var buildings: Dictionary = reg.get("buildings")
	var weapons: Dictionary = reg.get("weapons")
	var warheads: Dictionary = reg.get("warheads")

	var aegis_units: int = 0
	var iron_units: int = 0
	var missing_unit_prereq: int = 0
	var missing_weapon: int = 0
	for uid in units.keys():
		var u: Dictionary = units[uid]
		var fac: String = str(u.get("faction", ""))
		if fac == "aegis_alliance":
			aegis_units += 1
		elif fac == "iron_pact":
			iron_units += 1
		var prereq: String = str(u.get("prerequisite", ""))
		if bool(u.get("buildable", false)) and (prereq.is_empty() or not buildings.has(prereq)):
			missing_unit_prereq += 1
		var wid: String = str(u.get("weapon_id", ""))
		if not wid.is_empty() and not weapons.has(wid):
			missing_weapon += 1

	_check(units.size() >= 28, "Total unit catalog has at least 28 units")
	_check(aegis_units >= 14 and iron_units >= 14, "Balanced >= 14 Aegis and >= 14 Iron Pact units")
	_check(missing_unit_prereq == 0, "All buildable units reference valid building prerequisites")
	_check(missing_weapon == 0, "All unit weapons exist in weapons.json")

	var aegis_blds: int = 0
	var iron_blds: int = 0
	var iron_buildable: int = 0
	var missing_bld_prereq: int = 0
	var missing_bld_weapon: int = 0
	for bid in buildings.keys():
		var b: Dictionary = buildings[bid]
		var fac: String = str(b.get("faction", ""))
		if fac == "aegis_alliance":
			aegis_blds += 1
		elif fac == "iron_pact":
			iron_blds += 1
			if bool(b.get("buildable", false)):
				iron_buildable += 1
		var prereq: String = str(b.get("prerequisite", ""))
		if bool(b.get("buildable", false)) and (prereq.is_empty() or not buildings.has(prereq)):
			missing_bld_prereq += 1
		var wid: String = str(b.get("weapon_id", ""))
		if not wid.is_empty() and not weapons.has(wid):
			missing_bld_weapon += 1

	_check(buildings.size() >= 23, "Total building catalog has at least 23 buildings")
	_check(aegis_blds >= 11 and iron_blds >= 11, "Balanced >= 11 Aegis and >= 11 Iron Pact buildings")
	_check(iron_buildable >= 10, "Iron Pact has at least 10 buildable structures (full playability)")
	_check(missing_bld_prereq == 0, "All buildable buildings reference valid prerequisites")
	_check(missing_bld_weapon == 0, "All defense building weapons exist in weapons.json")
	_check(weapons.size() >= 26 and warheads.size() >= 12, "Catalog has at least 26 weapons and 12 warheads")

	# Key Stage 19 archetype flags
	var a_apc: Dictionary = reg.call("get_unit", "aegis_apc")
	var i_btr: Dictionary = reg.call("get_unit", "iron_btr")
	var a_mcv: Dictionary = reg.call("get_unit", "aegis_mcv")
	var i_mcv: Dictionary = reg.call("get_unit", "iron_mcv")
	var i_harv: Dictionary = reg.call("get_unit", "iron_harvester")
	var i_ref: Dictionary = reg.call("get_building", "iron_refinery")
	var i_hound: Dictionary = reg.call("get_unit", "iron_warhound")
	var a_med: Dictionary = reg.call("get_unit", "aegis_medic")
	_check(
		bool(a_apc.get("is_transport", false)) and int(a_apc.get("capacity", 0)) == 5 and bool(a_apc.get("amphibious", false)),
		"Aegis APC is amphibious 5-slot transport"
	)
	_check(
		bool(i_btr.get("is_transport", false)) and int(i_btr.get("capacity", 0)) == 5 and bool(i_btr.get("amphibious", false)),
		"Iron BTR is amphibious 5-slot transport"
	)
	_check(bool(a_mcv.get("is_mcv", false)) and bool(i_mcv.get("is_mcv", false)), "Both factions have MCV units")
	_check(
		str(i_ref.get("free_unit", "")) == "iron_harvester" and str(i_harv.get("weapon_id", "")) == "pact_harvester_mg",
		"Iron refinery spawns armed iron_harvester"
	)
	_check(
		bool(i_hound.get("detects_stealth", false)) and bool(a_med.get("is_medic", false)),
		"Warhound detects stealth and Field Medic flagged is_medic"
	)


func _test_icons_linkage(reg: Node) -> void:
	var mf: FileAccess = FileAccess.open("res://assets/sprites/icons_meta.json", FileAccess.READ)
	_check(mf != null, "icons_meta.json exists and opens")
	if mf == null:
		return
	var meta: Dictionary = JSON.parse_string(mf.get_as_text())
	mf.close()
	var sz: Array = meta.get("size", [0, 0])
	var icons: Dictionary = meta.get("icons", {})
	var aw: int = int(sz[0])
	var ah: int = int(sz[1])
	_check(aw >= 1024 and ah >= 1024 and int(meta.get("grid", 0)) >= 8, "icons_meta.json atlas is at least 1024x1024")
	_check(icons.size() >= 51, "icons_meta.json contains at least 51 cameo icons")

	var missing_icons: int = 0
	var out_of_bounds: int = 0
	var units: Dictionary = reg.get("units")
	var buildings: Dictionary = reg.get("buildings")
	for id_key in units.keys() + buildings.keys():
		if not icons.has(id_key):
			missing_icons += 1
			continue
		var r: Array = icons[id_key]
		if r.size() != 4 or int(r[0]) < 0 or int(r[1]) < 0 or int(r[0]) + int(r[2]) > aw or int(r[1]) + int(r[3]) > ah:
			out_of_bounds += 1
	_check(missing_icons == 0, "All units & buildings have direct cameo icons (zero fallback needed)")
	_check(out_of_bounds == 0, "All cameo rects stay strictly inside atlas bounds")


func _test_rps_combat_matrix(reg: Node) -> void:
	var rifle_vs_inf: float = float(reg.call("compute_damage", "aegis_pulse_rifle", "infantry"))
	var rifle_vs_hvy: float = float(reg.call("compute_damage", "aegis_pulse_rifle", "heavy_armor"))
	var at_vs_hvy: float = float(reg.call("compute_damage", "rocket_pod", "heavy_armor"))
	var at_vs_inf: float = float(reg.call("compute_damage", "rocket_pod", "infantry"))
	var arty_vs_def: float = float(reg.call("compute_damage", "aegis_mortar", "defense"))
	var flak_vs_air: float = float(reg.call("compute_damage", "iron_flak_cannon", "air"))
	var flak_vs_hvy: float = float(reg.call("compute_damage", "iron_flak_cannon", "heavy_armor"))
	var prism_vs_bld: float = float(reg.call("compute_damage", "aegis_prism_beam", "building"))
	var vanguard: Dictionary = reg.call("get_unit", "aegis_vanguard")
	var ironclad: Dictionary = reg.call("get_unit", "iron_brawler")

	_check(rifle_vs_inf > rifle_vs_hvy * 4.0, "RPS: Rifle dominates infantry vs heavy armor")
	_check(at_vs_hvy > at_vs_inf * 2.5, "RPS: AT rockets dominate heavy armor vs infantry")
	_check(arty_vs_def > 100.0, "RPS: Artillery deals heavy siege damage to defenses")
	_check(flak_vs_air > flak_vs_hvy * 4.0, "RPS: Flak/AA dominates air vs heavy armor")
	_check(prism_vs_bld > 90.0, "RPS: Prism beam shreds structures")
	_check(
		float(ironclad.get("max_hp", 0.0)) > float(vanguard.get("max_hp", 0.0))
		and float(vanguard.get("speed", 0.0)) > float(ironclad.get("speed", 0.0)),
		"MBT asymmetry: Ironclad heavier HP vs Vanguard higher speed"
	)


func _test_projectiles_and_chains(
	reg: Node,
	um: UnitManager,
	bm: BuildingManager,
	em: EffectManager,
	pm: ProjectileManager,
	sp: SpatialHash2D,
	world: WorldManager
) -> void:
	_check(ProjectileManager.MAX_PROJECTILES == 512, "ProjectileManager scaled to 512 pool")
	_check(EffectManager.MAX_EFFECTS == 512, "EffectManager scaled to 512 pool")

	# Parabolic arc height check
	var mortar: Dictionary = reg.call("get_weapon", "aegis_mortar")
	pm.spawn(Vector2(4.0, 4.0), Vector2(12.0, 4.0), "ground", -1, "aegis_alliance", mortar)
	_check(pm.get_active_count() == 1, "Mortar projectile spawned in pool")
	pm.step(0.45, um, bm, em, sp)
	var mid_z: float = 0.0
	for p in pm.get_pool():
		if bool(p["active"]):
			mid_z = maxf(mid_z, float(p.get("z_height", 0.0)))
	_check(mid_z > 0.5, "Mortar projectile follows parabolic arc (z_height > 0.5)")
	for _i in range(25):
		pm.step(0.05, um, bm, em, sp)

	# Homing missile + smoke trail check
	var sam: Dictionary = reg.call("get_weapon", "aegis_sam_missile")
	var tgt: int = um.spawn_unit("iron_jackal", Vector2i(14, 14))
	var tu: Dictionary = um.get_unit(tgt)
	tu["pos"] = Vector2(16.0, 14.0)
	_rebuild_spatial(sp, um)
	em.step(10.0)
	pm.spawn(Vector2(10.0, 14.0), Vector2(14.0, 14.0), "unit", tgt, "aegis_alliance", sam)
	pm.step(0.12, um, bm, em, sp)
	var saw_trail: bool = false
	for e in em.get_effects():
		if bool(e["active"]) and str(e.get("kind", "")) == "missile_trail":
			saw_trail = true
			break
	_check(saw_trail, "Homing missile spawns low-priority missile_trail effect")
	for _i in range(20):
		pm.step(0.05, um, bm, em, sp)
	_check(float(um.get_unit(tgt).get("hp", 999.0)) < float(um.get_unit(tgt).get("max_hp", 0.0)), "Homing missile tracks moved target and deals damage")

	# Chained prism beam bounce test
	var e1: int = um.spawn_unit("iron_conscript", Vector2i(20, 20))
	var e2: int = um.spawn_unit("iron_conscript", Vector2i(22, 20))
	var e3: int = um.spawn_unit("iron_conscript", Vector2i(24, 20))
	_rebuild_spatial(sp, um)
	var hp1_before: float = float(um.get_unit(e1)["hp"])
	var hp2_before: float = float(um.get_unit(e2)["hp"])
	var hp3_before: float = float(um.get_unit(e3)["hp"])
	var prism: Dictionary = reg.call("get_weapon", "aegis_prism_beam")
	em.step(10.0)
	pm.spawn(Vector2(15.0, 20.0), um.get_unit(e1)["pos"], "unit", e1, "aegis_alliance", prism)
	for _i in range(10):
		pm.step(0.05, um, bm, em, sp)
	var beam_count: int = 0
	for e in em.get_effects():
		if bool(e["active"]) and str(e.get("kind", "")) == "beam":
			beam_count += 1
	var e1_hit: bool = (not um.get_unit(e1)["alive"]) or float(um.get_unit(e1)["hp"]) < hp1_before
	var e2_hit: bool = (not um.get_unit(e2)["alive"]) or float(um.get_unit(e2)["hp"]) < hp2_before
	var e3_hit: bool = (not um.get_unit(e3)["alive"]) or float(um.get_unit(e3)["hp"]) < hp3_before
	_check(e1_hit and e2_hit and e3_hit, "Prism beam chains across 3 nearby enemy infantry")
	_check(beam_count >= 2, "Chain beam spawns beam VFX segments for bounces")

	# Friendly heal beam test
	var ally: int = um.spawn_unit("aegis_striker", Vector2i(8, 22))
	var ally_d: Dictionary = um.get_unit(ally)
	ally_d["hp"] = 30.0
	var enemy_near: int = um.spawn_unit("iron_conscript", Vector2i(8, 23))
	var enemy_hp_before: float = float(um.get_unit(enemy_near)["hp"])
	var medic_w: Dictionary = reg.call("get_weapon", "aegis_medic_beam")
	em.step(10.0)
	pm.spawn(Vector2(6.0, 22.0), ally_d["pos"], "unit", ally, "aegis_alliance", medic_w)
	for _i in range(10):
		pm.step(0.05, um, bm, em, sp)
	var saw_heal_pulse: bool = false
	for e in em.get_effects():
		if bool(e["active"]) and str(e.get("kind", "")) == "heal_pulse":
			saw_heal_pulse = true
			break
	_check(um.is_healing(ally) and saw_heal_pulse, "Heal beam applies heal status & spawns heal_pulse VFX")
	_check(is_equal_approx(float(um.get_unit(enemy_near)["hp"]), enemy_hp_before), "Heal beam does not damage nearby enemy")
	um.step_movement(1.0, world, sp)
	_check(float(um.get_unit(ally)["hp"]) > 30.0, "Heal status ticks HP regeneration over time")


func _test_status_effects(world: WorldManager, um: UnitManager, sp: SpatialHash2D) -> void:
	var u_emp: int = um.spawn_unit("aegis_vanguard", Vector2i(6, 6))
	var u_burn: int = um.spawn_unit("iron_brawler", Vector2i(6, 8))
	var u_fast: int = um.spawn_unit("aegis_lynx", Vector2i(6, 10))
	var u_slow: int = um.spawn_unit("aegis_lynx", Vector2i(6, 12))
	um.get_unit(u_fast)["state"] = "move"
	um.get_unit(u_fast)["path"] = [Vector2(14.0, 10.0)]
	um.get_unit(u_slow)["state"] = "move"
	um.get_unit(u_slow)["path"] = [Vector2(14.0, 12.0)]
	um.apply_status_effect(u_emp, "emp", 2.0)
	um.apply_status_effect(u_burn, "burn", 2.0, 15.0)
	um.apply_status_effect(u_slow, "slow", 2.5)
	var burn_hp0: float = float(um.get_unit(u_burn)["hp"])
	var slow_x0: float = float(um.get_unit(u_slow)["pos"].x)
	var fast_x0: float = float(um.get_unit(u_fast)["pos"].x)
	_check(um.is_slowed(u_slow), "Slow status reported by is_slowed()")
	_rebuild_spatial(sp, um)
	um.step_movement(0.5, world, sp)
	_check(float(um.get_unit(u_emp)["emp_timer"]) > 1.0, "EMP timer ticks down properly")
	_check(float(um.get_unit(u_burn)["hp"]) < burn_hp0 - 5.0, "Burn status applies DOT damage over time")
	var fast_dx: float = float(um.get_unit(u_fast)["pos"].x) - fast_x0
	var slow_dx: float = float(um.get_unit(u_slow)["pos"].x) - slow_x0
	_check(slow_dx > 0.0 and slow_dx < fast_dx * 0.75, "Slow status significantly reduces unit movement speed")


func _test_effect_pool_priority(em: EffectManager) -> void:
	em.step(20.0)
	for i in range(EffectManager.MAX_EFFECTS):
		em.spawn_damage_smoke(Vector2(float(i % 20), 2.0), 1.0)
	var before: Dictionary = em.get_pool_stats()
	em.spawn_explosion(Vector2(10.0, 10.0), 1.2)
	em.spawn_beam(Vector2(1.0, 1.0), Vector2(5.0, 5.0), Color.CYAN)
	var after: Dictionary = em.get_pool_stats()
	_check(int(before["active"]) == EffectManager.MAX_EFFECTS, "Effect pool can fill to 512 capacity")
	_check(int(after["evicted"]) > int(before["evicted"]), "Critical explosions/beams evict lower-priority ambient slots")
	_check(int(after["critical"]) >= 3, "Critical VFX slots stay active after eviction")


func _test_combat_rules(
	reg: Node,
	world: WorldManager,
	um: UnitManager,
	bm: BuildingManager,
	em: EffectManager,
	pm: ProjectileManager,
	cm: CombatManager,
	sp: SpatialHash2D
) -> void:
	# 1. fire_on_move: false & min_range on artillery
	var mortar_id: int = um.spawn_unit("aegis_artillery", Vector2i(10, 26))
	var close_enemy: int = um.spawn_unit("iron_brawler", Vector2i(11, 26))
	var m_def: Dictionary = reg.call("get_weapon", "aegis_mortar")
	_check(not bool(m_def.get("fire_on_move", true)), "Mortar explicitly sets fire_on_move = false")
	var far_enemy: int = um.spawn_unit("iron_brawler", Vector2i(17, 26))
	um.get_unit(close_enemy)["cooldown"] = 99.0
	um.get_unit(far_enemy)["cooldown"] = 99.0
	var mortar_d: Dictionary = um.get_unit(mortar_id)
	mortar_d["state"] = "move"
	mortar_d["vel"] = Vector2(2.0, 0.0)
	mortar_d["path"] = [Vector2(20.0, 26.0)]
	mortar_d["target_kind"] = "unit"
	mortar_d["target_id"] = far_enemy
	mortar_d["cooldown"] = 0.0
	_rebuild_spatial(sp, um)
	var proj_before: int = pm.get_active_count()
	cm.step(0.1, 0, um, bm, pm, em, sp, world, null)
	_check(pm.get_active_count() == proj_before, "Moving mortar blocked from firing when fire_on_move == false")

	# Point-blank min_range check
	mortar_d["state"] = "attack"
	mortar_d["vel"] = Vector2.ZERO
	mortar_d["path"] = []
	mortar_d["target_id"] = close_enemy
	mortar_d["cooldown"] = 0.0
	cm.step(0.1, 0, um, bm, pm, em, sp, world, null)
	_check(pm.get_active_count() == proj_before, "Artillery blocked from firing inside min_range")

	# 2. target_layers check
	var rifle_w: Dictionary = reg.call("get_weapon", "aegis_pulse_rifle")
	var sam_w: Dictionary = reg.call("get_weapon", "aegis_sam_missile")
	_check(not (rifle_w.get("target_layers", []) as Array).has("air"), "Pulse rifle excludes air target layer")
	_check((sam_w.get("target_layers", []) as Array).has("air"), "SAM missile includes air target layer")

	# 3. Medic auto-acquire wounded friendly infantry (staggered scan % 4)
	var med_id: int = um.spawn_unit("aegis_medic", Vector2i(26, 26))
	var wounded: int = um.spawn_unit("aegis_striker", Vector2i(28, 26))
	um.get_unit(wounded)["hp"] = 25.0
	_rebuild_spatial(sp, um)
	for tick_i in range(4):
		cm.step(0.1, tick_i, um, bm, pm, em, sp, world, null)
	var med_d: Dictionary = um.get_unit(med_id)
	_check(int(med_d.get("target_id", -1)) == wounded, "Field Medic auto-acquires damaged friendly infantry")
