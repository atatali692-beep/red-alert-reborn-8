# gdlint: disable=max-public-methods
class_name UnitManager
extends Node
## Centralized data-oriented unit store handling spawning, direction-aligned
## tactical formations, waypoint queueing, scatter orders, guard anchors,
## stuck detection/repathing, elevation-aware movement, veterancy/promotions,
## burst fire state, recoil, and destruction.

signal unit_destroyed(unit_id: int, pos: Vector2, faction: String, category: String)
signal unit_promoted(unit_id: int, new_rank: int)
signal unit_crushed(crusher_id: int, victim_id: int, pos: Vector2, victim_faction: String)
signal mcv_deployed(unit_id: int, building_id: int, faction: String)
signal engineer_sabotaged(eng_id: int, building_id: int, damage: float)
signal unit_drowned(unit_id: int, pos: Vector2, faction: String)
signal air_unit_crashed(unit_id: int, pos: Vector2, altitude: float, faction: String)

const XP_VETERAN: int = 120
const XP_ELITE: int = 300
const MAX_QUEUED_ORDERS: int = 8
const STUCK_CHECK_INTERVAL: float = 1.2
const GUARD_LEASH_RADIUS: float = 8.5

var _next_id: int = 1
var _units: Array[Dictionary] = []
var _id_to_index: Dictionary = {}
var _neighbor_scratch: Array[int] = []
var _data_registry: Node = null
var _game_manager: Node = null


func set_dependencies(p_data_registry: Node, p_game_manager: Node) -> void:
	_data_registry = p_data_registry
	_game_manager = p_game_manager


func clear() -> void:
	_units.clear()
	_id_to_index.clear()
	_next_id = 1


func spawn_unit(type_id: String, cell: Vector2i, faction_override: String = "") -> int:
	var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
	if reg == null:
		push_error("UnitManager missing DataRegistry dependency")
		return -1
	var def: Dictionary = reg.call("get_unit", type_id)
	if def.is_empty():
		push_error("UnitManager unknown unit type: %s" % type_id)
		return -1
	var uid: int = _next_id
	_next_id += 1
	var start_pos := Vector2(float(cell.x), float(cell.y))
	var faction_id: String = faction_override
	if faction_id.is_empty():
		faction_id = str(def.get("faction", "aegis_alliance"))
	var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	var player_f: String = str(gm.get("player_faction")) if gm != null else "aegis_alliance"
	var facing: float = -PI * 0.25 if faction_id == player_f else PI * 0.75
	var max_hp: float = float(def.get("max_hp", 100.0))
	var base_speed: float = float(def.get("speed", 2.0))
	var cat_str: String = str(def.get("category", "vehicle"))
	var sub_hp_mult: float = 1.0
	var sub_spd_mult: float = 1.0
	if gm != null and gm.has_method("get_faction_bonus_value"):
		if cat_str == "vehicle":
			sub_hp_mult = float(gm.call("get_faction_bonus_value", faction_id, "vehicle_hp_mult", 1.0))
			sub_spd_mult = float(gm.call("get_faction_bonus_value", faction_id, "vehicle_speed_mult", 1.0))
		elif cat_str == "infantry":
			sub_hp_mult = float(gm.call("get_faction_bonus_value", faction_id, "infantry_hp_mult", 1.0))
			sub_spd_mult = float(gm.call("get_faction_bonus_value", faction_id, "infantry_speed_mult", 1.0))
	max_hp *= sub_hp_mult
	base_speed *= sub_spd_mult
	var is_harvester: bool = bool(def.get("is_harvester", type_id.find("harvester") != -1))
	var domain_str: String = str(def.get("domain", "ground"))
	var is_air: bool = domain_str == "air"
	var cruise_alt: float = float(def.get("cruise_altitude", 1.75 if is_air else 0.0))
	var max_ammo_val: int = int(def.get("max_ammo", 0))
	var unit := {
		"id": uid,
		"type_id": type_id,
		"name": str(def.get("name", type_id)),
		"faction": faction_id,
		"category": cat_str,
		"is_harvester": is_harvester,
		"visual_style": str(def.get("visual_style", "tank_aegis")),
		"role_tint": str(def.get("role_tint", "")),
		"is_engineer": bool(def.get("is_engineer", false)),
		"is_medic": bool(def.get("is_medic", false)),
		"is_transport": bool(def.get("is_transport", false)),
		"is_mcv": bool(def.get("is_mcv", false)),
		"amphibious": bool(def.get("amphibious", false)),
		"detects_stealth": bool(def.get("detects_stealth", false)),
		"capacity": int(def.get("capacity", 0)),
		"role_tag": str(def.get("role_tag", "")),
		"domain": str(def.get("domain", "ground")),
		"pos": start_pos,
		"prev_pos": start_pos,
		"vel": Vector2.ZERO,
		"facing": facing,
		"turret_angle": facing,
		"has_turret": bool(def.get("has_turret", false)),
		"radius": float(def.get("radius", 0.4)),
		"base_speed": base_speed,
		"speed": base_speed,
		"turn_rate": float(def.get("turn_rate", 5.0)),
		"hull_turn_rate": float(def.get("hull_turn_rate", def.get("turn_rate", 5.0))),
		"turret_turn_rate": float(def.get("turret_turn_rate", 6.0)),
		"sight_range": float(def.get("sight_range", 6.0)),
		"armor": str(def.get("armor", "light_armor")),
		"weapon_id": str(def.get("weapon_id", "")),
		"xp_value": int(def.get("xp_value", 50)),
		"crush_capable": bool(def.get("crush_capable", false)),
		"crushable": bool(def.get("crushable", false)),
		"can_prone": bool(def.get("can_prone", false)),
		"prone_speed_mult": float(def.get("prone_speed_mult", 0.5)),
		"prone_duration": float(def.get("prone_duration", 4.5)),
		"prone_timer": 0.0,
		"emp_timer": 0.0,
		"burn_timer": 0.0,
		"burn_dps": 0.0,
		"slow_timer": 0.0,
		"heal_timer": 0.0,
		"heal_hps": 0.0,
		"crushed": false,
		"hp": max_hp,
		"max_hp": max_hp,
		"shield": float(def.get("max_shield", 0.0)),
		"max_shield": float(def.get("max_shield", 0.0)),
		"shield_regen": float(def.get("shield_regen", 0.0)),
		"shield_delay": float(def.get("shield_delay", 3.5)),
		"shield_regen_timer": 0.0,
		"cargo_capacity": float(def.get("cargo_capacity", 0.0)),
		"harvest_mult": float(def.get("harvest_mult", 1.0)),
		"unload_mult": float(def.get("unload_mult", 1.0)),
		"cooldown": 0.0,
		"burst_remaining": 0,
		"burst_timer": 0.0,
		"recoil": 0.0,
		"walk_phase": 0.0,
		"hit_flash": 0.0,
		"xp": 0,
		"kills": 0,
		"veterancy": 0, # 0 = Rookie | 1 = Veteran | 2 = Elite
		"selected": false,
		"alive": true,
		"state": "idle", # idle | move | attack | attack_move | guard
		"stance": "guard", # guard | hold
		"guard_origin": start_pos,
		"path": PackedVector2Array(),
		"path_index": 0,
		"queued_orders": [],
		"target_kind": "", # unit | building
		"target_id": -1,
		"move_goal": start_pos,
		"stuck_timer": 0.0,
		"stuck_ref_pos": start_pos,
		"deploy_to_building": str(def.get("deploy_to_building", "")),
		"garrisoned_in": -1,
		"secondary_weapon_id": str(def.get("secondary_weapon_id", "")),
		"stealthed": bool(def.get("stealthed", false)),
		"stealth_reveal_on_fire": float(def.get("stealth_reveal_on_fire", 0.0)),
		"stealth_reveal_timer": 0.0,
		"detected_by_enemy": false,
		"sonar_range": float(def.get("sonar_range", 0.0)),
		"passengers": [],
		"inside_transport": -1,
		"air_mode": str(def.get("air_mode", "")),
		"cruise_altitude": cruise_alt,
		"altitude": cruise_alt if is_air else 0.0,
		"max_ammo": max_ammo_val,
		"ammo": max_ammo_val,
		"rearm_rate": float(def.get("rearm_rate", 1.0)),
		"rearm_accum": 0.0,
		"air_state": "airborne" if is_air else "",
		"home_airbase_id": -1,
		"orbit_angle": 0.0,
		"orbit_center": start_pos,
	}
	_id_to_index[uid] = _units.size()
	_units.append(unit)
	return uid


func get_all_units() -> Array[Dictionary]:
	return _units


func get_unit(uid: int) -> Dictionary:
	if not _id_to_index.has(uid):
		return {}
	return _units[int(_id_to_index[uid])]


func count_alive(faction_id: String = "") -> int:
	var c: int = 0
	for u in _units:
		if not u["alive"]:
			continue
		if faction_id.is_empty() or str(u["faction"]) == faction_id:
			c += 1
	return c


func get_selected_ids() -> Array[int]:
	var ids: Array[int] = []
	for u in _units:
		if u["alive"] and u["selected"]:
			ids.append(int(u["id"]))
	return ids


func get_selected_summary() -> Dictionary:
	var vehicles: int = 0
	var infantry: int = 0
	var air_cnt: int = 0
	var naval_cnt: int = 0
	var veterans: int = 0
	var elites: int = 0
	for u in _units:
		if not u["alive"] or not u["selected"]:
			continue
		var cat: String = str(u["category"])
		if cat == "vehicle":
			vehicles += 1
		elif cat == "air":
			air_cnt += 1
		elif cat == "naval":
			naval_cnt += 1
		else:
			infantry += 1
		var rank: int = int(u["veterancy"])
		if rank == 1:
			veterans += 1
		elif rank >= 2:
			elites += 1
	return {
		"total": vehicles + infantry + air_cnt + naval_cnt,
		"vehicles": vehicles,
		"infantry": infantry,
		"air": air_cnt,
		"naval": naval_cnt,
		"veterans": veterans,
		"elites": elites,
	}


func clear_selection() -> void:
	for u in _units:
		u["selected"] = false


func set_unit_selected(uid: int, selected: bool) -> void:
	var u: Dictionary = get_unit(uid)
	if not u.is_empty() and u["alive"]:
		u["selected"] = selected


func get_damage_multiplier(uid: int) -> float:
	var u: Dictionary = get_unit(uid)
	if u.is_empty():
		return 1.0
	var rank: int = int(u["veterancy"])
	if rank >= 2:
		return 1.35
	if rank == 1:
		return 1.15
	return 1.0


func get_fire_rate_multiplier(uid: int) -> float:
	var u: Dictionary = get_unit(uid)
	if u.is_empty():
		return 1.0
	var rank: int = int(u["veterancy"])
	if rank >= 2:
		return 0.72
	if rank == 1:
		return 0.85
	return 1.0


func award_xp(uid: int, amount: int) -> int:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or amount <= 0:
		return 0
	u["xp"] = int(u["xp"]) + amount
	u["kills"] = int(u["kills"]) + 1
	var old_rank: int = int(u["veterancy"])
	var new_rank: int = old_rank
	if int(u["xp"]) >= XP_ELITE:
		new_rank = 2
	elif int(u["xp"]) >= XP_VETERAN:
		new_rank = 1
	if new_rank > old_rank:
		u["veterancy"] = new_rank
		var speed_mult: float = 1.18 if new_rank >= 2 else 1.09
		u["speed"] = float(u["base_speed"]) * speed_mult
		u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + float(u["max_hp"]) * 0.25)
		unit_promoted.emit(uid, new_rank)
	return new_rank


func issue_move_order(
	uid: int,
	world_dest: Vector2,
	world: WorldManager,
	is_attack_move: bool = false,
	queue_order: bool = false
) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	var clamped_dest := Vector2(
		clampf(world_dest.x, 0.5, float(world.width) - 1.5),
		clampf(world_dest.y, 0.5, float(world.height) - 1.5)
	)
	var raw_cell := Vector2i(int(round(clamped_dest.x)), int(round(clamped_dest.y)))
	var dest_cell: Vector2i = raw_cell
	if not _is_cell_passable_for_unit(u, raw_cell.x, raw_cell.y, world):
		if str(u.get("domain", "ground")) == "ground" and not bool(u.get("amphibious", false)):
			dest_cell = world.find_nearest_walkable(raw_cell)
	var safe_dest := Vector2(float(dest_cell.x), float(dest_cell.y))

	var has_active_order: bool = (
		not (u["path"] as PackedVector2Array).is_empty()
		or str(u["state"]) == "attack"
		or str(u["state"]) == "force_fire"
	)
	if queue_order and has_active_order:
		var q: Array = u["queued_orders"]
		if q.size() < MAX_QUEUED_ORDERS:
			q.append({"kind": "attack_move" if is_attack_move else "move", "dest": safe_dest})
		return

	(u["queued_orders"] as Array).clear()
	u["stance"] = "guard"
	_assign_path_order(u, safe_dest, world, is_attack_move)


func issue_group_move(
	unit_ids: Array[int],
	center_dest: Vector2,
	world: WorldManager,
	is_attack_move: bool = false,
	queue_order: bool = false
) -> void:
	if unit_ids.is_empty():
		return

	# Sort vehicles into front rank and infantry behind for classic RA2 combined-arms line
	var centroid := Vector2.ZERO
	var ordered: Array[Dictionary] = []
	for uid in unit_ids:
		var u: Dictionary = get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		centroid += Vector2(u["pos"])
		ordered.append(u)
	if ordered.is_empty():
		return
	centroid /= float(ordered.size())
	ordered.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ac: int = 0 if str(a["category"]) == "vehicle" else 1
			var bc: int = 0 if str(b["category"]) == "vehicle" else 1
			if ac != bc:
				return ac < bc
			return int(a["id"]) < int(b["id"])
	)

	var fwd: Vector2 = center_dest - centroid
	if fwd.length_squared() < 0.01:
		fwd = Vector2(1.0, -1.0)
	fwd = fwd.normalized()
	var right := Vector2(-fwd.y, fwd.x)

	var count: int = ordered.size()
	var cols: int = maxi(1, int(ceil(sqrt(float(count) * 1.6))))
	var rows: int = int(ceil(float(count) / float(cols)))
	var spacing_x: float = 1.35
	var spacing_y: float = 1.30

	for i in range(count):
		var col: int = i % cols
		var row: int = int(floor(float(i) / float(cols)))
		var lateral: float = (float(col) - float(cols - 1) * 0.5) * spacing_x
		var depth: float = (float(rows - 1) * 0.5 - float(row)) * spacing_y
		var dest: Vector2 = center_dest + right * lateral + fwd * depth
		issue_move_order(int(ordered[i]["id"]), dest, world, is_attack_move, queue_order)


func issue_scatter_order(unit_ids: Array[int], world: WorldManager) -> void:
	if unit_ids.is_empty():
		return
	var centroid := Vector2.ZERO
	var count: int = 0
	for uid in unit_ids:
		var u: Dictionary = get_unit(uid)
		if not u.is_empty() and u["alive"]:
			centroid += Vector2(u["pos"])
			count += 1
	if count == 0:
		return
	centroid /= float(count)

	for i in range(unit_ids.size()):
		var u: Dictionary = get_unit(unit_ids[i])
		if u.is_empty() or not u["alive"]:
			continue
		var dir: Vector2 = Vector2(u["pos"]) - centroid
		if dir.length_squared() < 0.04:
			dir = Vector2.from_angle(TAU * float(i) / maxf(1.0, float(count)))
		else:
			dir = dir.normalized()
		var dist: float = 2.1 if str(u["category"]) == "vehicle" else 1.7
		var dest: Vector2 = Vector2(u["pos"]) + dir * dist
		issue_move_order(int(u["id"]), dest, world, false, false)


func issue_attack_order(uid: int, target_kind: String, target_id: int) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	if str(u.get("domain", "ground")) == "air":
		if int(u.get("max_ammo", 0)) > 0 and int(u.get("ammo", 0)) <= 0:
			return
		var ast: String = str(u.get("air_state", "airborne"))
		if ast == "parked" or ast == "rearming" or ast == "returning":
			u["air_state"] = "takeoff"
			u["path"] = PackedVector2Array()
			u["path_index"] = 0
		elif ast == "circling":
			u["air_state"] = "airborne"
	(u["queued_orders"] as Array).clear()
	u["state"] = "attack"
	u["target_kind"] = target_kind
	u["target_id"] = target_id
	u["pending_bridge_repair_cell"] = Vector2i(-1, -1)


func issue_force_fire_order(uid: int, target_pos: Vector2) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	if str(u.get("weapon_id", "")).is_empty():
		return
	if str(u.get("domain", "ground")) == "air":
		if int(u.get("max_ammo", 0)) > 0 and int(u.get("ammo", 0)) <= 0:
			return
		var ast: String = str(u.get("air_state", "airborne"))
		if ast == "parked" or ast == "rearming" or ast == "returning":
			u["air_state"] = "takeoff"
			u["path"] = PackedVector2Array()
			u["path_index"] = 0
		elif ast == "circling":
			u["air_state"] = "airborne"
	(u["queued_orders"] as Array).clear()
	u["state"] = "force_fire"
	u["target_kind"] = "ground"
	u["target_id"] = -1
	u["target_ground_pos"] = target_pos
	u["pending_bridge_repair_cell"] = Vector2i(-1, -1)


func issue_stop_order(uid: int) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	(u["queued_orders"] as Array).clear()
	u["state"] = "idle"
	u["stance"] = "hold"
	u["guard_origin"] = u["pos"]
	u["path"] = PackedVector2Array()
	u["path_index"] = 0
	u["target_kind"] = ""
	u["target_id"] = -1
	u["pending_bridge_repair_cell"] = Vector2i(-1, -1)


func issue_guard_order(uid: int) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	(u["queued_orders"] as Array).clear()
	u["state"] = "guard"
	u["stance"] = "guard"
	u["guard_origin"] = u["pos"]
	u["path"] = PackedVector2Array()
	u["path_index"] = 0
	u["pending_bridge_repair_cell"] = Vector2i(-1, -1)


func is_prone(uid: int) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	return float(u.get("prone_timer", 0.0)) > 0.0


func is_stunned(uid: int) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	return float(u.get("emp_timer", 0.0)) > 0.0


func get_damage_state(uid: int) -> String:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return "destroyed"
	var ratio: float = float(u["hp"]) / maxf(1.0, float(u["max_hp"]))
	if ratio <= 0.25:
		return "critical"
	if ratio <= 0.50:
		return "damaged"
	return "intact"


func get_infantry_anim_state(uid: int) -> String:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return "dead"
	if float(u.get("prone_timer", 0.0)) > 0.0:
		return "crawl"
	if float(u.get("recoil", 0.0)) > 0.35:
		return "fire"
	var v: Vector2 = u.get("vel", Vector2.ZERO)
	if v.length_squared() > 0.04:
		return "walk"
	return "idle"


func is_turret_offset_from_hull(uid: int, threshold_rad: float = 0.22) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or not bool(u.get("has_turret", false)):
		return false
	var diff: float = absf(wrapf(float(u["turret_angle"]) - float(u["facing"]), -PI, PI))
	return diff >= threshold_rad


func is_slowed(uid: int) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	return float(u.get("slow_timer", 0.0)) > 0.0


func is_healing(uid: int) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	return float(u.get("heal_timer", 0.0)) > 0.0


func apply_status_effect(
	uid: int, effect_type: String, duration: float, dps: float = 0.0
) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or duration <= 0.0:
		return false
	if effect_type == "emp":
		u["emp_timer"] = maxf(float(u.get("emp_timer", 0.0)), duration)
		return true
	if effect_type == "burn":
		u["burn_timer"] = maxf(float(u.get("burn_timer", 0.0)), duration)
		u["burn_dps"] = maxf(float(u.get("burn_dps", 0.0)), dps)
		return true
	if effect_type == "slow":
		u["slow_timer"] = maxf(float(u.get("slow_timer", 0.0)), duration)
		return true
	if effect_type == "heal":
		u["heal_timer"] = maxf(float(u.get("heal_timer", 0.0)), duration)
		u["heal_hps"] = maxf(float(u.get("heal_hps", 0.0)), maxf(1.0, dps))
		return true
	return false


func deploy_mcv(uid: int, buildings: BuildingManager, world: WorldManager) -> int:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or buildings == null or world == null:
		return -1
	var b_type: String = str(u.get("deploy_to_building", ""))
	if b_type.is_empty():
		return -1
	var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
	if reg == null:
		return -1
	var bdef: Dictionary = reg.call("get_building", b_type)
	if bdef.is_empty():
		return -1
	var fp_arr: Array = bdef.get("footprint", [3, 3])
	var fp := Vector2i(int(fp_arr[0]), int(fp_arr[1]))
	var pos: Vector2 = u["pos"]
	var origin := Vector2i(
		int(round(pos.x)) - int(floor(float(fp.x) * 0.5)),
		int(round(pos.y)) - int(floor(float(fp.y) * 0.5))
	)
	if not world.can_place_building(origin, fp):
		return -1
	var fac: String = str(u["faction"])
	var hp_ratio: float = clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.1, 1.0)
	var bid: int = buildings.spawn_building(b_type, origin, world, fac)
	if bid <= 0:
		return -1
	var b: Dictionary = buildings.get_building(bid)
	if not b.is_empty():
		b["hp"] = maxf(1.0, float(b["max_hp"]) * hp_ratio)
	buildings.start_construction_unfold(bid, 0.9)
	u["hp"] = 0.0
	u["alive"] = false
	u["selected"] = false
	(u["queued_orders"] as Array).clear()
	mcv_deployed.emit(uid, bid, fac)
	return bid


func try_engineer_action(
	eng_id: int, target_building_id: int, buildings: BuildingManager
) -> bool:
	return not try_engineer_action_detailed(eng_id, target_building_id, buildings, false).is_empty()


func try_engineer_action_detailed(
	eng_id: int,
	target_building_id: int,
	buildings: BuildingManager,
	force_sabotage: bool = false
) -> String:
	var eng: Dictionary = get_unit(eng_id)
	if eng.is_empty() or not eng["alive"] or not bool(eng.get("is_engineer", false)):
		return ""
	if buildings == null:
		return ""
	var tb: Dictionary = buildings.get_building(target_building_id)
	if tb.is_empty() or not tb["alive"]:
		return ""
	var fp: Vector2i = tb.get("footprint", Vector2i(2, 2))
	var max_reach: float = float(maxi(fp.x, fp.y)) * 0.75 + 1.5
	if (eng["pos"] as Vector2).distance_to(tb["pos"]) > max_reach:
		return ""
	var eng_faction: String = str(eng["faction"])
	var b_faction: String = str(tb["faction"])
	var outcome: String = ""
	if b_faction == eng_faction:
		if float(tb["hp"]) < float(tb["max_hp"]) - 0.5:
			tb["hp"] = float(tb["max_hp"])
			tb["repairing"] = false
			outcome = "repair"
	else:
		var can_cap: bool = bool(tb.get("capturable", true)) and not force_sabotage
		if can_cap and buildings.capture_building(target_building_id, eng_faction):
			outcome = "capture"
		else:
			var sab_dmg: float = maxf(400.0, float(tb["max_hp"]) * 0.55)
			buildings.apply_damage(target_building_id, sab_dmg)
			engineer_sabotaged.emit(eng_id, target_building_id, sab_dmg)
			outcome = "sabotage"
	if not outcome.is_empty():
		eng["hp"] = 0.0
		eng["alive"] = false
		eng["selected"] = false
		(eng["queued_orders"] as Array).clear()
		unit_destroyed.emit(eng_id, eng["pos"], eng_faction, str(eng["category"]))
	return outcome


func apply_damage(
	uid: int, amount: float, trigger_prone: bool = true, prone_mult: float = 0.55
) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	var rank: int = int(u["veterancy"])
	var armor_mult: float = 0.80 if rank >= 2 else (0.90 if rank == 1 else 1.0)
	var p_mult: float = prone_mult if float(u.get("prone_timer", 0.0)) > 0.0 else 1.0
	var dmg: float = amount * armor_mult * p_mult
	if float(u.get("max_shield", 0.0)) > 0.0:
		u["shield_regen_timer"] = float(u.get("shield_delay", 3.5))
		var cur_sh: float = float(u.get("shield", 0.0))
		if cur_sh > 0.0:
			var absorbed: float = minf(cur_sh, dmg)
			u["shield"] = cur_sh - absorbed
			dmg -= absorbed
	u["hp"] = float(u["hp"]) - dmg
	u["hit_flash"] = 0.14
	if float(u["hp"]) <= 0.0:
		u["hp"] = 0.0
		u["alive"] = false
		u["selected"] = false
		u["prone_timer"] = 0.0
		(u["queued_orders"] as Array).clear()
		var tr_pass: Array = u.get("passengers", [])
		for pid_raw in tr_pass:
			var pu: Dictionary = get_unit(int(pid_raw))
			if not pu.is_empty() and pu["alive"]:
				pu["hp"] = 0.0
				pu["alive"] = false
				pu["inside_transport"] = -1
				pu["selected"] = false
				unit_destroyed.emit(int(pu["id"]), u["pos"], str(pu["faction"]), str(pu["category"]))
		tr_pass.clear()
		if str(u.get("domain", "ground")) == "air" and float(u.get("altitude", 0.0)) > 0.15:
			air_unit_crashed.emit(uid, u["pos"], float(u["altitude"]), str(u["faction"]))
		unit_destroyed.emit(uid, u["pos"], str(u["faction"]), str(u["category"]))
		return true
	if trigger_prone and bool(u.get("can_prone", false)):
		u["prone_timer"] = float(u.get("prone_duration", 4.5))
	return false


func is_unit_stealthed_from(u: Dictionary, observer_faction: String) -> bool:
	if u.is_empty() or not u["alive"]:
		return false
	if str(u["faction"]) == observer_faction:
		return false
	if not bool(u.get("stealthed", false)):
		return false
	if float(u.get("stealth_reveal_timer", 0.0)) > 0.0:
		return false
	if bool(u.get("detected_by_enemy", false)):
		return false
	return true


func step_sonar_detection(dt: float) -> void:
	for u in _units:
		if not u["alive"]:
			continue
		var rev_t: float = float(u.get("stealth_reveal_timer", 0.0))
		if rev_t > 0.0:
			u["stealth_reveal_timer"] = maxf(0.0, rev_t - dt)
		if bool(u.get("stealthed", false)):
			u["detected_by_enemy"] = false

	for det in _units:
		if not det["alive"] or not bool(det.get("detects_stealth", false)):
			continue
		if int(det.get("inside_transport", -1)) >= 0 or int(det.get("garrisoned_in", -1)) >= 0:
			continue
		var d_fac: String = str(det["faction"])
		var d_rad: float = float(det.get("sonar_range", 0.0))
		if d_rad <= 0.1:
			d_rad = float(det.get("sight_range", 6.5))
		var d_rad_sq: float = d_rad * d_rad
		var d_pos: Vector2 = det["pos"]
		for sub in _units:
			if not sub["alive"] or not bool(sub.get("stealthed", false)) or str(sub["faction"]) == d_fac:
				continue
			if d_pos.distance_squared_to(sub["pos"]) <= d_rad_sq:
				sub["detected_by_enemy"] = true


func handle_bridge_collapsed(cell: Vector2i) -> int:
	var drowned: int = 0
	for u in _units:
		if not u["alive"]:
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		var up: Vector2 = u["pos"]
		var u_cell := Vector2i(int(round(up.x)), int(round(up.y)))
		if u_cell != cell:
			continue
		var dom: String = str(u.get("domain", "ground"))
		var amphib: bool = bool(u.get("amphibious", false)) or dom == "amphibious"
		if dom == "naval" or dom == "sub" or dom == "air" or amphib:
			continue
		var uid: int = int(u["id"])
		var u_fac: String = str(u["faction"])
		u["hp"] = 0.0
		u["alive"] = false
		u["selected"] = false
		(u["queued_orders"] as Array).clear()
		unit_drowned.emit(uid, up, u_fac)
		unit_destroyed.emit(uid, up, u_fac, str(u["category"]))
		drowned += 1
	return drowned


func try_engineer_repair_bridge(eng_id: int, cell: Vector2i, world: WorldManager) -> bool:
	if world == null:
		return false
	var eng: Dictionary = get_unit(eng_id)
	if eng.is_empty() or not eng["alive"] or not bool(eng.get("is_engineer", false)):
		return false
	var target_v := Vector2(float(cell.x), float(cell.y))
	if (eng["pos"] as Vector2).distance_to(target_v) > 2.4:
		return false
	var repaired: int = world.repair_bridge_span(cell.x, cell.y)
	if repaired <= 0:
		return false
	var eng_fac: String = str(eng["faction"])
	eng["hp"] = 0.0
	eng["alive"] = false
	eng["selected"] = false
	eng["pending_bridge_repair_cell"] = Vector2i(-1, -1)
	(eng["queued_orders"] as Array).clear()
	unit_destroyed.emit(eng_id, eng["pos"], eng_fac, str(eng["category"]))
	return true


func issue_engineer_repair_bridge_order(eng_id: int, cell: Vector2i, world: WorldManager) -> bool:
	if world == null:
		return false
	var eng: Dictionary = get_unit(eng_id)
	if eng.is_empty() or not eng["alive"] or not bool(eng.get("is_engineer", false)):
		return false
	if not world.is_collapsed_bridge_cell(cell.x, cell.y):
		return false
	var target_v := Vector2(float(cell.x), float(cell.y))
	if (eng["pos"] as Vector2).distance_to(target_v) <= 2.4:
		return try_engineer_repair_bridge(eng_id, cell, world)
	var shore: Vector2i = world.find_nearest_walkable(cell)
	eng["pending_bridge_repair_cell"] = cell
	issue_move_order(eng_id, Vector2(float(shore.x), float(shore.y)), world, false, false)
	eng["pending_bridge_repair_cell"] = cell
	return true


func dock_aircraft_at_airbase(uid: int, airbase_id: int, pad_pos: Vector2) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	u["home_airbase_id"] = airbase_id
	u["pos"] = pad_pos
	u["prev_pos"] = pad_pos
	u["vel"] = Vector2.ZERO
	u["altitude"] = 0.0
	u["air_state"] = "parked"
	u["state"] = "idle"
	u["orbit_center"] = pad_pos
	u["path"] = PackedVector2Array()
	u["path_index"] = 0
	u["target_kind"] = ""
	u["target_id"] = -1


func send_aircraft_to_rearm(uid: int, buildings: BuildingManager) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or str(u.get("domain", "ground")) != "air" or buildings == null:
		return false
	var fac: String = str(u["faction"])
	var pref_id: int = int(u.get("home_airbase_id", -1))
	var ab: Dictionary = buildings.find_available_airbase(fac, pref_id, true)
	if ab.is_empty():
		ab = buildings.find_available_airbase(fac, pref_id, false)
	if ab.is_empty():
		return false
	var ab_id: int = int(ab["id"])
	var slot_idx: int = buildings.assign_aircraft_to_airbase(ab_id, uid)
	var pad_pos: Vector2 = (
		buildings.get_airbase_pad_world_pos(ab_id, slot_idx)
		if slot_idx >= 0
		else Vector2(ab["pos"])
	)
	if slot_idx >= 0:
		u["home_airbase_id"] = ab_id
	u["air_state"] = "returning"
	u["state"] = "move"
	u["target_kind"] = ""
	u["target_id"] = -1
	u["burst_remaining"] = 0
	u["move_goal"] = pad_pos
	u["path"] = PackedVector2Array([u["pos"], pad_pos])
	u["path_index"] = 1
	return true


func load_transport(transport_id: int, passenger_id: int, world: WorldManager = null) -> bool:
	var tr: Dictionary = get_unit(transport_id)
	var pa: Dictionary = get_unit(passenger_id)
	if tr.is_empty() or not tr["alive"] or pa.is_empty() or not pa["alive"]:
		return false
	if int(tr.get("inside_transport", -1)) >= 0 or int(tr.get("garrisoned_in", -1)) >= 0:
		return false
	if not bool(tr.get("is_transport", false)) or int(tr.get("capacity", 0)) <= 0:
		return false
	if str(tr["faction"]) != str(pa["faction"]):
		return false
	var is_air_tr: bool = str(tr.get("domain", "ground")) == "air"
	if is_air_tr:
		if str(tr.get("air_state", "")) == "returning":
			return false
		var cruise_alt: float = float(tr.get("cruise_altitude", 1.55))
		if float(tr.get("altitude", 0.0)) > cruise_alt + 0.05:
			return false
		if (tr.get("vel", Vector2.ZERO) as Vector2).length() > 1.5:
			return false
		if world != null:
			var tr_cell := Vector2i(int(round(float(tr["pos"].x))), int(round(float(tr["pos"].y))))
			if not world.is_walkable_cell(tr_cell.x, tr_cell.y):
				return false
	var pass_list: Array = tr["passengers"]
	if not pass_list.is_empty():
		var first_p: Dictionary = get_unit(int(pass_list[0]))
		if not first_p.is_empty() and str(first_p.get("category", "")) == "vehicle":
			return false
	var pa_cat: String = str(pa["category"])
	var is_heli_tr: bool = str(tr.get("air_mode", "")) == "transport_heli"
	if pa_cat == "infantry":
		if pass_list.size() >= int(tr["capacity"]):
			return false
	elif (
		is_heli_tr
		and pa_cat == "vehicle"
		and not bool(pa.get("is_mcv", false))
		and not bool(pa.get("is_harvester", false))
		and float(pa.get("radius", 1.0)) <= 0.46
	):
		if not pass_list.is_empty():
			return false
	else:
		return false
	if int(pa.get("inside_transport", -1)) >= 0 or int(pa.get("garrisoned_in", -1)) >= 0:
		return false
	if (tr["pos"] as Vector2).distance_to(pa["pos"]) > 2.6:
		return false
	if is_air_tr:
		tr["altitude"] = minf(float(tr.get("altitude", 1.55)), 0.45)
	pass_list.append(passenger_id)
	pa["inside_transport"] = transport_id
	pa["selected"] = false
	pa["state"] = "idle"
	pa["vel"] = Vector2.ZERO
	pa["path"] = PackedVector2Array()
	pa["pos"] = tr["pos"]
	pa["prev_pos"] = tr["pos"]
	return true


func unload_transport(transport_id: int, world: WorldManager) -> int:
	if world == null:
		return 0
	var tr: Dictionary = get_unit(transport_id)
	if tr.is_empty() or not tr["alive"]:
		return 0
	var pass_list: Array = tr.get("passengers", [])
	if pass_list.is_empty():
		return 0
	var is_air_tr: bool = str(tr.get("domain", "ground")) == "air"
	var orig := Vector2i(int(round(float(tr["pos"].x))), int(round(float(tr["pos"].y))))
	var drop_cell: Vector2i = world.find_nearest_walkable(orig, 6 if is_air_tr else 4)
	if is_air_tr and not world.is_walkable_cell(drop_cell.x, drop_cell.y):
		return 0
	if is_air_tr:
		tr["altitude"] = minf(float(tr.get("altitude", 1.5)), 0.45)
	var drop_pos := Vector2(float(drop_cell.x), float(drop_cell.y))
	var released: int = 0
	for pid_raw in pass_list:
		var pa: Dictionary = get_unit(int(pid_raw))
		if pa.is_empty() or not pa["alive"]:
			continue
		pa["inside_transport"] = -1
		pa["pos"] = drop_pos
		pa["prev_pos"] = drop_pos
		released += 1
	pass_list.clear()
	return released


func step_movement(
	dt: float,
	world: WorldManager,
	spatial_hash: SpatialHash2D,
	buildings: BuildingManager = null
) -> void:
	for u in _units:
		if not u["alive"] or int(u.get("garrisoned_in", -1)) >= 0 or int(u.get("inside_transport", -1)) >= 0:
			if not u["alive"] and int(u.get("home_airbase_id", -1)) > 0 and buildings != null:
				buildings.release_aircraft_from_airbase(int(u["id"]))
				u["home_airbase_id"] = -1
			continue
		u["prev_pos"] = u["pos"]
		u["cooldown"] = maxf(0.0, float(u["cooldown"]) - dt)
		u["burst_timer"] = maxf(0.0, float(u["burst_timer"]) - dt)
		u["recoil"] = maxf(0.0, float(u["recoil"]) - dt * 4.5)
		u["hit_flash"] = maxf(0.0, float(u["hit_flash"]) - dt)
		u["prone_timer"] = maxf(0.0, float(u.get("prone_timer", 0.0)) - dt)
		u["emp_timer"] = maxf(0.0, float(u.get("emp_timer", 0.0)) - dt)
		u["slow_timer"] = maxf(0.0, float(u.get("slow_timer", 0.0)) - dt)

		var heal_t: float = float(u.get("heal_timer", 0.0))
		if heal_t > 0.0:
			u["heal_timer"] = maxf(0.0, heal_t - dt)
			var h_rate: float = float(u.get("heal_hps", 0.0))
			if h_rate > 0.0 and float(u["hp"]) < float(u["max_hp"]):
				u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + h_rate * dt)

		var burn_t: float = float(u.get("burn_timer", 0.0))
		if burn_t > 0.0:
			u["burn_timer"] = maxf(0.0, burn_t - dt)
			var burn_dmg: float = float(u.get("burn_dps", 0.0)) * dt
			if burn_dmg > 0.0:
				if apply_damage(int(u["id"]), burn_dmg, false):
					continue

		if float(u.get("emp_timer", 0.0)) > 0.0:
			u["vel"] = Vector2.ZERO
			continue

		# Veteran / Elite passive self-repair (classic RA2 perk) & Energy Shield recharge
		var rank: int = int(u["veterancy"])
		if rank > 0 and float(u["hp"]) < float(u["max_hp"]):
			var heal_rate: float = 5.5 if rank >= 2 else 2.4
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + heal_rate * dt)
		var max_sh: float = float(u.get("max_shield", 0.0))
		if max_sh > 0.0:
			var sh_wait: float = float(u.get("shield_regen_timer", 0.0))
			if sh_wait > 0.0:
				u["shield_regen_timer"] = maxf(0.0, sh_wait - dt)
			elif float(u.get("shield", 0.0)) < max_sh:
				u["shield"] = minf(max_sh, float(u.get("shield", 0.0)) + float(u.get("shield_regen", 12.0)) * dt)

		var pos: Vector2 = u["pos"]
		var eff_speed: float = float(u["speed"])
		if float(u.get("prone_timer", 0.0)) > 0.0:
			eff_speed *= float(u.get("prone_speed_mult", 0.5))
		if float(u.get("slow_timer", 0.0)) > 0.0:
			eff_speed *= 0.55

		var dom_u: String = str(u.get("domain", "ground"))
		var is_air_u: bool = dom_u == "air"
		var desired_vel := Vector2.ZERO
		if is_air_u:
			var air_step: Dictionary = _step_air_unit(u, dt, world, buildings, eff_speed)
			if bool(air_step.get("skip", false)):
				continue
			desired_vel = air_step.get("desired_vel", Vector2.ZERO)

		var path: PackedVector2Array = u["path"]
		var path_idx: int = int(u["path_index"])

		if path.size() > 0 and path_idx < path.size():
			var wp: Vector2 = path[path_idx]
			var to_wp: Vector2 = wp - pos
			var dist: float = to_wp.length()
			if dist < 0.28:
				path_idx += 1
				u["path_index"] = path_idx
				u["stuck_timer"] = 0.0
				u["stuck_ref_pos"] = pos
				if path_idx >= path.size():
					u["path"] = PackedVector2Array()
					_on_path_complete(u, world)
			else:
				desired_vel = (to_wp / dist) * eff_speed
				if not is_air_u:
					# Stuck detection & single-shot repath if blocked by crowds or building changes
					u["stuck_timer"] = float(u["stuck_timer"]) + dt
					if float(u["stuck_timer"]) >= STUCK_CHECK_INTERVAL:
						var moved: float = pos.distance_to(u["stuck_ref_pos"])
						u["stuck_timer"] = 0.0
						u["stuck_ref_pos"] = pos
						if moved < 0.15:
							var repath: PackedVector2Array = world.find_path(pos, u["move_goal"])
							u["path"] = repath
							u["path_index"] = 1 if repath.size() > 1 else 0
		elif not is_air_u and str(u["state"]) == "guard" and not bool(u.get("is_harvester", false)):
			var g_orig: Vector2 = u.get("guard_origin", pos)
			if pos.distance_to(g_orig) > GUARD_LEASH_RADIUS:
				u["target_kind"] = ""
				u["target_id"] = -1
				var back_p: PackedVector2Array = world.find_path(pos, g_orig)
				u["path"] = back_p
				u["path_index"] = 1 if back_p.size() > 1 else 0

		# Soft local separation & tank-crush check reusing a single spatial hash query
		var sep := Vector2.ZERO
		var radius_u: float = float(u["radius"])
		var uid: int = int(u["id"])
		var can_crush: bool = bool(u.get("crush_capable", false)) and not is_air_u
		var is_crushable_u: bool = bool(u.get("crushable", false)) and not is_air_u
		var u_faction: String = str(u["faction"])
		var moving_fast: bool = desired_vel.length_squared() > 0.25
		spatial_hash.query_radius(pos, radius_u * 2.5, _neighbor_scratch)
		for other_id in _neighbor_scratch:
			if other_id == uid:
				continue
			var other: Dictionary = get_unit(other_id)
			if other.is_empty() or not other["alive"]:
				continue
			var other_is_air: bool = str(other.get("domain", "ground")) == "air"
			if is_air_u != other_is_air:
				continue
			var diff: Vector2 = pos - Vector2(other["pos"])
			var d: float = diff.length()
			var other_r: float = float(other["radius"])
			var is_enemy: bool = _are_hostile(u_faction, str(other["faction"]))
			if can_crush and is_enemy and bool(other.get("crushable", false)):
				if moving_fast and d < radius_u + other_r * 0.72:
					other["crushed"] = true
					var vic_pos: Vector2 = other["pos"]
					var vic_fac: String = str(other["faction"])
					if apply_damage(other_id, 9999.0, false):
						award_xp(uid, int(other.get("xp_value", 30)))
						unit_crushed.emit(uid, other_id, vic_pos, vic_fac)
				continue
			if is_crushable_u and is_enemy and bool(other.get("crush_capable", false)):
				continue
			var min_d: float = radius_u + other_r + 0.08
			if d > 0.001 and d < min_d:
				sep += (diff / d) * ((min_d - d) / min_d) * 1.9

		var final_vel: Vector2 = desired_vel + sep
		if final_vel.length() > eff_speed and eff_speed > 0.0:
			final_vel = final_vel.normalized() * eff_speed

		if final_vel.length_squared() > 0.0004:
			var next_pos: Vector2 = pos + final_vel * dt
			var cur_cell := Vector2i(
				clampi(int(round(pos.x)), 0, world.width - 1),
				clampi(int(round(pos.y)), 0, world.height - 1)
			)
			var next_cell := Vector2i(
				clampi(int(round(next_pos.x)), 0, world.width - 1),
				clampi(int(round(next_pos.y)), 0, world.height - 1)
			)
			var walkable: bool = _is_cell_passable_for_unit(u, next_cell.x, next_cell.y, world)
			var elev_ok: bool = (
				true
				if (dom_u == "naval" or dom_u == "sub" or dom_u == "air")
				else world.can_step_elevation(cur_cell, next_cell)
			)
			if walkable and elev_ok:
				u["pos"] = next_pos
			else:
				# Smooth X-only / Y-only wall-sliding along cliffs, shorelines, and buildings
				var slide_x := Vector2(next_pos.x, pos.y)
				var sx_cell := Vector2i(
					clampi(int(round(slide_x.x)), 0, world.width - 1),
					clampi(int(round(slide_x.y)), 0, world.height - 1)
				)
				var slide_y := Vector2(pos.x, next_pos.y)
				var sy_cell := Vector2i(
					clampi(int(round(slide_y.x)), 0, world.width - 1),
					clampi(int(round(slide_y.y)), 0, world.height - 1)
				)
				var sx_elev: bool = true if (dom_u == "naval" or dom_u == "sub" or dom_u == "air") else world.can_step_elevation(cur_cell, sx_cell)
				var sy_elev: bool = true if (dom_u == "naval" or dom_u == "sub" or dom_u == "air") else world.can_step_elevation(cur_cell, sy_cell)
				if _is_cell_passable_for_unit(u, sx_cell.x, sx_cell.y, world) and sx_elev:
					u["pos"] = slide_x
				elif _is_cell_passable_for_unit(u, sy_cell.x, sy_cell.y, world) and sy_elev:
					u["pos"] = slide_y
				else:
					u["pos"] = Vector2(
						clampf(pos.x, 0.5, float(world.width) - 1.5),
						clampf(pos.y, 0.5, float(world.height) - 1.5)
					)
			var target_angle: float = desired_vel.angle() if desired_vel.length_squared() > 0.04 else final_vel.angle()
			u["facing"] = _rotate_toward(float(u["facing"]), target_angle, float(u.get("hull_turn_rate", u["turn_rate"])) * dt)
			if not bool(u["has_turret"]) or str(u["target_kind"]).is_empty():
				u["turret_angle"] = _rotate_toward(
					float(u["turret_angle"]),
					float(u["facing"]),
					float(u["turn_rate"]) * dt
				)
			u["walk_phase"] = float(u["walk_phase"]) + dt * final_vel.length() * 5.2
		u["vel"] = final_vel


func _step_air_unit(
	u: Dictionary,
	dt: float,
	world: WorldManager,
	buildings: BuildingManager,
	eff_speed: float
) -> Dictionary:
	var uid: int = int(u["id"])
	var pos: Vector2 = u["pos"]
	var air_st: String = str(u.get("air_state", "airborne"))
	var air_mode: String = str(u.get("air_mode", "helicopter"))
	var cruise_alt: float = float(u.get("cruise_altitude", 1.75))
	var cur_alt: float = float(u.get("altitude", cruise_alt))
	var max_ammo: int = int(u.get("max_ammo", 0))
	var ammo: int = int(u.get("ammo", max_ammo))
	var climb_spd: float = 2.4

	if air_st == "parked":
		u["altitude"] = move_toward(cur_alt, 0.0, climb_spd * dt)
		u["vel"] = Vector2.ZERO
		return {"skip": true, "desired_vel": Vector2.ZERO}

	if air_st == "rearming":
		u["altitude"] = move_toward(cur_alt, 0.0, climb_spd * dt)
		u["vel"] = Vector2.ZERO
		if float(u["hp"]) < float(u["max_hp"]):
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + 14.0 * dt)
		if max_ammo > 0 and ammo < max_ammo:
			var acc: float = float(u.get("rearm_accum", 0.0)) + float(u.get("rearm_rate", 1.0)) * dt
			while acc >= 1.0 and ammo < max_ammo:
				acc -= 1.0
				ammo += 1
			u["rearm_accum"] = acc
			u["ammo"] = ammo
		if max_ammo <= 0 or ammo >= max_ammo:
			u["rearm_accum"] = 0.0
			u["air_state"] = "parked"
			u["state"] = "idle"
		return {"skip": true, "desired_vel": Vector2.ZERO}

	if air_st == "returning":
		var goal_p: Vector2 = u.get("move_goal", pos)
		var dist_pad: float = pos.distance_to(goal_p)
		if buildings != null:
			var hb_id: int = int(u.get("home_airbase_id", -1))
			var hb: Dictionary = buildings.get_building(hb_id) if hb_id > 0 else {}
			if hb_id <= 0 or hb.is_empty() or not hb["alive"]:
				if not send_aircraft_to_rearm(uid, buildings):
					u["air_state"] = "circling"
					u["orbit_center"] = pos
					u["path"] = PackedVector2Array()
					u["state"] = "idle"
					return {"skip": false, "desired_vel": Vector2.ZERO}
				goal_p = u.get("move_goal", pos)
				dist_pad = pos.distance_to(goal_p)
		if dist_pad <= 0.65:
			u["pos"] = goal_p
			u["path"] = PackedVector2Array()
			u["path_index"] = 0
			u["vel"] = Vector2.ZERO
			u["altitude"] = 0.0
			u["air_state"] = "rearming"
			u["state"] = "idle"
			return {"skip": true, "desired_vel": Vector2.ZERO}
		var target_ret_alt: float = 0.35 if dist_pad < 1.35 else cruise_alt
		u["altitude"] = move_toward(cur_alt, target_ret_alt, climb_spd * dt)
		return {"skip": false, "desired_vel": Vector2.ZERO}

	u["altitude"] = move_toward(cur_alt, cruise_alt, climb_spd * dt)
	if air_st == "takeoff" and float(u["altitude"]) >= cruise_alt * 0.72:
		u["air_state"] = "airborne"
		air_st = "airborne"

	var path_arr: PackedVector2Array = u["path"]
	if max_ammo > 0 and ammo <= 0 and path_arr.is_empty() and buildings != null:
		if send_aircraft_to_rearm(uid, buildings):
			return {"skip": false, "desired_vel": Vector2.ZERO}

	if air_mode == "jet" and path_arr.is_empty() and str(u["target_kind"]).is_empty():
		if air_st != "circling":
			u["air_state"] = "circling"
			u["orbit_center"] = pos
			air_st = "circling"

	if air_st == "circling":
		if not path_arr.is_empty():
			u["air_state"] = "airborne"
		elif str(u["target_kind"]).is_empty():
			var ang: float = float(u.get("orbit_angle", 0.0)) + (maxf(1.5, eff_speed) / 2.2) * dt
			u["orbit_angle"] = ang
			var orb_c: Vector2 = u.get("orbit_center", pos)
			var orb_p := Vector2(
				clampf(orb_c.x + cos(ang) * 2.0, 1.0, float(world.width) - 2.0),
				clampf(orb_c.y + sin(ang) * 2.0, 1.0, float(world.height) - 2.0)
			)
			var orb_diff: Vector2 = orb_p - pos
			if orb_diff.length_squared() > 0.001:
				return {"skip": false, "desired_vel": orb_diff.normalized() * eff_speed}
	return {"skip": false, "desired_vel": Vector2.ZERO}


func _is_cell_passable_for_unit(u: Dictionary, cx: int, cy: int, world: WorldManager) -> bool:
	var dom: String = str(u.get("domain", "ground"))
	if bool(u.get("amphibious", false)) or dom == "amphibious":
		return world.is_amphibious_cell(cx, cy)
	if dom == "naval" or dom == "sub":
		return world.is_naval_cell(cx, cy)
	if dom == "air":
		return world.in_bounds(cx, cy)
	return world.is_walkable_cell(cx, cy)


func _assign_path_order(
	u: Dictionary, dest: Vector2, world: WorldManager, is_attack_move: bool
) -> void:
	var path: PackedVector2Array = PackedVector2Array()
	var dom: String = str(u.get("domain", "ground"))
	var amphib: bool = bool(u.get("amphibious", false)) or dom == "amphibious"
	var pf: PathfindingManager = get_parent().get_node_or_null("PathfindingManager") as PathfindingManager if get_parent() != null else null
	if pf != null and (dom == "naval" or dom == "sub" or amphib):
		var pf_dom: PathfindingManager.Domain = PathfindingManager.Domain.AMPHIBIOUS
		if dom == "sub":
			pf_dom = PathfindingManager.Domain.SUBMERGED
		elif dom == "naval":
			pf_dom = PathfindingManager.Domain.NAVAL
		path = pf.find_path(u["pos"], dest, pf_dom)
	elif dom == "naval" or dom == "sub" or amphib:
		path = PackedVector2Array([u["pos"], dest])
	elif dom == "air":
		path = PackedVector2Array([u["pos"], dest])
		u["orbit_center"] = dest
		var ast_p: String = str(u.get("air_state", "airborne"))
		if ast_p == "parked" or ast_p == "rearming" or float(u.get("altitude", 0.0)) < 0.25:
			u["air_state"] = "takeoff"
		else:
			u["air_state"] = "airborne"
	else:
		path = world.find_path(u["pos"], dest)
	u["path"] = path
	u["path_index"] = 1 if path.size() > 1 else 0
	u["move_goal"] = dest
	u["guard_origin"] = dest
	u["target_kind"] = ""
	u["target_id"] = -1
	u["stuck_timer"] = 0.0
	u["stuck_ref_pos"] = u["pos"]
	u["state"] = "attack_move" if is_attack_move else "move"


func _on_path_complete(u: Dictionary, world: WorldManager) -> void:
	var pending_br: Vector2i = u.get("pending_bridge_repair_cell", Vector2i(-1, -1))
	if pending_br.x >= 0 and bool(u.get("is_engineer", false)):
		u["pending_bridge_repair_cell"] = Vector2i(-1, -1)
		if try_engineer_repair_bridge(int(u["id"]), pending_br, world):
			return
	var q: Array = u["queued_orders"]
	if not q.is_empty():
		var next_order: Dictionary = q.pop_front()
		var is_am: bool = str(next_order.get("kind", "move")) == "attack_move"
		_assign_path_order(u, next_order.get("dest", u["pos"]), world, is_am)
		return
	if str(u["state"]) == "move" or str(u["state"]) == "attack_move":
		u["state"] = "guard"
		u["guard_origin"] = u["pos"]
		if str(u.get("domain", "ground")) == "air" and str(u.get("air_mode", "")) == "jet":
			if str(u.get("air_state", "")) != "returning":
				u["air_state"] = "circling"
				u["orbit_center"] = u["pos"]


func _rotate_toward(current: float, target: float, max_step: float) -> float:
	var diff: float = wrapf(target - current, -PI, PI)
	if absf(diff) <= max_step:
		return target
	return current + signf(diff) * max_step


func _are_hostile(fac_a: String, fac_b: String) -> bool:
	var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	if gm != null and gm.has_method("are_hostile"):
		return bool(gm.call("are_hostile", fac_a, fac_b))
	if fac_a.is_empty() or fac_b.is_empty() or fac_a == "neutral" or fac_b == "neutral":
		return false
	return fac_a != fac_b
