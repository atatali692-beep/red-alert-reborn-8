class_name ResourceManager
extends Node
## Manages per-faction credit ledgers, Silo storage limits, Ore Purifier boosters,
## multi-harvester docking queues, automated Gold/Gem mining loops, non-regrowing
## Gems, and explicit harvest-patch / force-dump commands.

signal credits_changed(faction_id: String, new_amount: int)
signal ore_delivered(faction_id: String, amount: int)
signal storage_full(faction_id: String)

const MAX_CARGO: float = 500.0
const HARVEST_RATE: float = 140.0
const UNLOAD_RATE: float = 350.0
const REGROW_INTERVAL: float = 12.0
const REGROW_AMOUNT: int = 24
const REGROW_MAX_CAP: int = 680
const STORAGE_ALERT_COOLDOWN: float = 6.0

var _credits: Dictionary = {}
var _total_earned: Dictionary = {}
var _income_window: Dictionary = {}
var _harvester_data: Dictionary = {}
var _refinery_queues: Dictionary = {}
var _claimed_ore_cells: Dictionary = {}
var _storage_alert_timer: Dictionary = {}
var _ore_baseline: PackedInt32Array = PackedInt32Array()
var _regrow_timer: float = 0.0
var _sim_time: float = 0.0
var _passive_accum: Dictionary = {}
var _game_manager: Node = null


func set_dependencies(p_game_manager: Node) -> void:
	_game_manager = p_game_manager


func reset(world: WorldManager, starting_credits: int, player_f: String, enemy_f: String) -> void:
	_credits.clear()
	_total_earned.clear()
	_income_window.clear()
	_harvester_data.clear()
	_refinery_queues.clear()
	_claimed_ore_cells.clear()
	_storage_alert_timer.clear()
	_passive_accum.clear()
	_regrow_timer = 0.0
	_sim_time = 0.0
	_credits[player_f] = maxi(0, starting_credits)
	_credits[enemy_f] = maxi(0, starting_credits)
	_total_earned[player_f] = 0
	_total_earned[enemy_f] = 0
	_income_window[player_f] = []
	_income_window[enemy_f] = []
	if world != null:
		_ore_baseline = world.ore_amount.duplicate()
	else:
		_ore_baseline = PackedInt32Array()
	_sync_player_credits(player_f)


func set_starting_credits(faction_id: String, amount: int) -> void:
	_credits[faction_id] = maxi(0, amount)
	_total_earned[faction_id] = 0
	_income_window[faction_id] = []
	_sync_player_credits(faction_id)


func get_credits(faction_id: String) -> int:
	return int(_credits.get(faction_id, 0))


func get_total_earned(faction_id: String) -> int:
	return int(_total_earned.get(faction_id, 0))


func get_storage_capacity(faction_id: String, buildings: BuildingManager) -> int:
	if buildings == null:
		return 0
	return buildings.get_ore_storage_capacity(faction_id)


func is_storage_full(faction_id: String, buildings: BuildingManager) -> bool:
	var cap: int = get_storage_capacity(faction_id, buildings)
	if cap <= 0:
		return false
	return get_credits(faction_id) >= cap


func get_income_per_minute(faction_id: String) -> int:
	var events: Array = _income_window.get(faction_id, [])
	var sum_val: int = 0
	var cutoff: float = _sim_time - 60.0
	for ev in events:
		if float(ev["t"]) >= cutoff:
			sum_val += int(ev["amt"])
	return sum_val


func add_credits(faction_id: String, amount: int) -> int:
	if amount <= 0:
		return get_credits(faction_id)
	var cur: int = int(_credits.get(faction_id, 0)) + amount
	_credits[faction_id] = cur
	_total_earned[faction_id] = int(_total_earned.get(faction_id, 0)) + amount
	if not _income_window.has(faction_id):
		_income_window[faction_id] = []
	(_income_window[faction_id] as Array).append({"t": _sim_time, "amt": amount})
	_sync_player_credits(faction_id)
	credits_changed.emit(faction_id, cur)
	return cur


func spend_credits(faction_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var cur: int = int(_credits.get(faction_id, 0))
	if cur < amount:
		return false
	cur -= amount
	_credits[faction_id] = cur
	_sync_player_credits(faction_id)
	credits_changed.emit(faction_id, cur)
	return true


func drain_credits_partial(faction_id: String, amount: int) -> int:
	if amount <= 0:
		return 0
	var cur: int = int(_credits.get(faction_id, 0))
	var paid: int = mini(cur, amount)
	if paid <= 0:
		return 0
	cur -= paid
	_credits[faction_id] = cur
	_sync_player_credits(faction_id)
	credits_changed.emit(faction_id, cur)
	return paid


func get_harvester_cargo(uid: int) -> float:
	if not _harvester_data.has(uid):
		return 0.0
	return float((_harvester_data[uid] as Dictionary)["cargo"])


func get_harvester_max_cargo(uid: int, units: UnitManager = null) -> float:
	if _harvester_data.has(uid):
		var mc: float = float((_harvester_data[uid] as Dictionary).get("max_cargo", MAX_CARGO))
		if mc > 1.0:
			return mc
	if units != null:
		var u: Dictionary = units.get_unit(uid)
		var u_mc: float = float(u.get("cargo_capacity", 0.0))
		if u_mc > 1.0:
			return u_mc
	return MAX_CARGO


func get_harvester_ratio(uid: int) -> float:
	var mc: float = get_harvester_max_cargo(uid)
	return clampf(get_harvester_cargo(uid) / maxf(1.0, mc), 0.0, 1.0)


func get_harvester_state(uid: int) -> String:
	if not _harvester_data.has(uid):
		return "idle"
	return str((_harvester_data[uid] as Dictionary)["state"])


func get_refinery_queue_size(bid: int) -> int:
	var q: Array = _refinery_queues.get(bid, [])
	return q.size()


func command_harvest_cell(
	uid: int, cell: Vector2i, world: WorldManager, units: UnitManager
) -> bool:
	if world == null or units == null:
		return false
	var u: Dictionary = units.get_unit(uid)
	if u.is_empty() or not u["alive"] or not bool(u.get("is_harvester", false)):
		return false
	var target_cell: Vector2i = cell
	if not world.in_bounds_v(target_cell) or world.get_ore_amount(target_cell.x, target_cell.y) <= 0:
		target_cell = find_nearest_ore_cell(Vector2(float(cell.x), float(cell.y)), world)
	if target_cell.x < 0:
		return false
	var hd: Dictionary = _ensure_harvester_entry(u)
	_release_refinery_queue(uid)
	_release_ore_claim(uid)
	hd["ore_cell"] = target_cell
	hd["drop_building_id"] = -1
	hd["manual_override"] = false
	hd["repath_timer"] = 0.0
	hd["state"] = "seeking_ore"
	_claimed_ore_cells[target_cell] = uid
	units.issue_move_order(uid, Vector2(float(target_cell.x), float(target_cell.y)), world, false, false)
	u["state"] = "guard"
	return true


func command_force_dump(
	uid: int,
	buildings: BuildingManager,
	world: WorldManager,
	units: UnitManager,
	target_ref_id: int = -1
) -> bool:
	if buildings == null or world == null or units == null:
		return false
	var u: Dictionary = units.get_unit(uid)
	if u.is_empty() or not u["alive"] or not bool(u.get("is_harvester", false)):
		return false
	var hd: Dictionary = _ensure_harvester_entry(u)
	if float(hd["cargo"]) <= 0.1:
		return false
	var fac: String = str(u["faction"])
	var drop: Dictionary = {}
	if target_ref_id > 0:
		var cand: Dictionary = buildings.get_building(target_ref_id)
		if not cand.is_empty() and cand["alive"] and str(cand["faction"]) == fac and bool(cand["is_refinery"]):
			drop = cand
	if drop.is_empty():
		drop = _pick_best_refinery(u["pos"], fac, buildings)
	if drop.is_empty():
		return false
	_release_ore_claim(uid)
	_release_refinery_queue(uid)
	var bid: int = int(drop["id"])
	hd["drop_building_id"] = bid
	hd["manual_override"] = false
	hd["repath_timer"] = 0.0
	hd["state"] = "returning"
	var slot_idx: int = _enqueue_refinery(bid, uid)
	var dock_p: Vector2 = buildings.get_refinery_dock_pos(bid, slot_idx, world)
	units.issue_move_order(uid, dock_p, world, false, false)
	u["state"] = "guard"
	return true


func find_nearest_ore_cell(origin: Vector2, world: WorldManager) -> Vector2i:
	return find_nearest_unclaimed_ore_cell(origin, world, -1)


func find_nearest_unclaimed_ore_cell(
	origin: Vector2, world: WorldManager, requester_uid: int = -1
) -> Vector2i:
	var best_unclaimed := Vector2i(-1, -1)
	var best_u_d2: float = 1e12
	var best_any := Vector2i(-1, -1)
	var best_a_d2: float = 1e12
	if world == null:
		return best_any
	if not world.ore_cells.is_empty():
		for cell in world.ore_cells:
			if world.get_ore_amount(cell.x, cell.y) <= 0:
				continue
			var dx: float = float(cell.x) - origin.x
			var dy: float = float(cell.y) - origin.y
			var d2: float = dx * dx + dy * dy
			if d2 < best_a_d2:
				best_a_d2 = d2
				best_any = cell
			var claim_uid: int = int(_claimed_ore_cells.get(cell, -1))
			if claim_uid <= 0 or claim_uid == requester_uid:
				if d2 < best_u_d2:
					best_u_d2 = d2
					best_unclaimed = cell
		return best_unclaimed if best_unclaimed.x >= 0 else best_any
	for y in range(world.height):
		for x in range(world.width):
			if world.get_terrain(x, y) != WorldManager.TerrainType.ORE:
				continue
			if world.get_ore_amount(x, y) <= 0:
				continue
			var dx: float = float(x) - origin.x
			var dy: float = float(y) - origin.y
			var d2: float = dx * dx + dy * dy
			if d2 < best_a_d2:
				best_a_d2 = d2
				best_any = Vector2i(x, y)
	return best_any


func step(
	dt: float,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager
) -> void:
	_sim_time += dt
	_prune_income_windows()
	for fk in _storage_alert_timer.keys():
		_storage_alert_timer[fk] = maxf(0.0, float(_storage_alert_timer[fk]) - dt)
	_step_ore_regrowth(dt, world)
	if world == null or units == null or buildings == null:
		return

	_prune_harvester_claims(world, units, buildings)
	_step_passive_income(dt, buildings)

	var all_units: Array[Dictionary] = units.get_all_units()
	for u in all_units:
		if not u["alive"]:
			continue
		if not bool(u.get("is_harvester", str(u["type_id"]).find("harvester") != -1)):
			continue
		_step_harvester(dt, u, world, units, buildings)


func _ensure_harvester_entry(u: Dictionary) -> Dictionary:
	var uid: int = int(u["id"])
	if not _harvester_data.has(uid):
		var mc: float = float(u.get("cargo_capacity", MAX_CARGO))
		if mc <= 1.0:
			mc = MAX_CARGO
		_harvester_data[uid] = {
			"state": "seeking_ore",
			"cargo": 0.0,
			"max_cargo": mc,
			"value_mult": 1.0,
			"ore_cell": Vector2i(-1, -1),
			"drop_building_id": -1,
			"manual_override": false,
			"dock_goal": Vector2(-1.0, -1.0),
			"repath_timer": 0.0,
		}
	return _harvester_data[uid]


func _step_passive_income(dt: float, buildings: BuildingManager) -> void:
	if buildings == null:
		return
	var per_faction: Dictionary = {}
	for b in buildings.get_all_buildings():
		if not b["alive"]:
			continue
		var rate: int = int(b.get("passive_income", 0))
		if rate <= 0:
			continue
		var f_id: String = str(b["faction"])
		if f_id == "neutral" or f_id.is_empty():
			continue
		per_faction[f_id] = int(per_faction.get(f_id, 0)) + rate
	for fk in per_faction.keys():
		var f_id: String = str(fk)
		var acc: float = float(_passive_accum.get(f_id, 0.0)) + float(per_faction[fk]) * dt
		if acc >= 1.0:
			var whole: int = int(floor(acc))
			acc -= float(whole)
			add_credits(f_id, whole)
		_passive_accum[f_id] = acc


func _step_harvester(
	dt: float,
	u: Dictionary,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager
) -> void:
	var uid: int = int(u["id"])
	var hd: Dictionary = _ensure_harvester_entry(u)
	var pos: Vector2 = u["pos"]
	var faction: String = str(u["faction"])
	var max_cargo: float = float(hd["max_cargo"])
	var h_state: String = str(hd["state"])
	hd["repath_timer"] = maxf(0.0, float(hd.get("repath_timer", 0.0)) - dt)

	# Respect explicit player move command while moving; resume auto loop on arrival
	if str(u["state"]) == "move":
		hd["manual_override"] = true
		_release_refinery_queue(uid)
		return
	if bool(hd["manual_override"]):
		hd["manual_override"] = false
		hd["repath_timer"] = 0.0
		h_state = "returning" if float(hd["cargo"]) >= max_cargo * 0.9 else "seeking_ore"
		hd["state"] = h_state

	if h_state == "seeking_ore":
		_step_seeking_ore(uid, u, hd, pos, world, units, max_cargo)
	elif h_state == "harvesting":
		_step_harvesting(dt, uid, u, hd, faction, world, max_cargo)
	elif h_state == "returning":
		_step_returning(uid, u, hd, pos, faction, world, units, buildings)
	elif h_state == "unloading":
		_step_unloading(dt, uid, u, hd, faction, buildings)
	elif h_state == "idle":
		if float(hd["cargo"]) >= max_cargo * 0.8:
			hd["state"] = "returning"
		else:
			var next_ore: Vector2i = find_nearest_unclaimed_ore_cell(pos, world, uid)
			if next_ore.x >= 0:
				hd["ore_cell"] = next_ore
				_claimed_ore_cells[next_ore] = uid
				hd["state"] = "seeking_ore"


func _step_seeking_ore(
	uid: int,
	u: Dictionary,
	hd: Dictionary,
	pos: Vector2,
	world: WorldManager,
	units: UnitManager,
	_max_cargo: float
) -> void:
	_release_refinery_queue(uid)
	var ore_cell: Vector2i = hd["ore_cell"]
	if not world.in_bounds_v(ore_cell) or world.get_ore_amount(ore_cell.x, ore_cell.y) <= 0:
		_release_ore_claim(uid)
		ore_cell = find_nearest_unclaimed_ore_cell(pos, world, uid)
		hd["ore_cell"] = ore_cell
		if ore_cell.x >= 0:
			_claimed_ore_cells[ore_cell] = uid
	if ore_cell.x < 0:
		hd["state"] = "idle"
		return
	var ore_v := Vector2(float(ore_cell.x), float(ore_cell.y))
	if pos.distance_to(ore_v) <= 1.35:
		hd["state"] = "harvesting"
		u["path"] = PackedVector2Array()
		u["path_index"] = 0
	elif (u["path"] as PackedVector2Array).is_empty() and float(hd.get("repath_timer", 0.0)) <= 0.0:
		hd["repath_timer"] = 1.0
		units.issue_move_order(uid, ore_v, world, false, false)
		u["state"] = "guard"


func _step_harvesting(
	dt: float,
	uid: int,
	u: Dictionary,
	hd: Dictionary,
	faction: String,
	world: WorldManager,
	max_cargo: float
) -> void:
	var mine_cell: Vector2i = hd["ore_cell"]
	var avail: int = world.get_ore_amount(mine_cell.x, mine_cell.y)
	if avail <= 0:
		_release_ore_claim(uid)
		if float(hd["cargo"]) >= max_cargo * 0.5:
			hd["state"] = "returning"
		else:
			hd["ore_cell"] = Vector2i(-1, -1)
			hd["state"] = "seeking_ore"
		return
	var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	var h_spd_mult: float = float(u.get("harvest_mult", 1.0))
	if gm != null and gm.has_method("get_faction_bonus_value"):
		h_spd_mult *= float(gm.call("get_faction_bonus_value", faction, "harvest_speed_mult", 1.0))
	var want: float = minf(HARVEST_RATE * h_spd_mult * dt, max_cargo - float(hd["cargo"]))
	var taken: int = mini(avail, maxi(1, int(ceil(want))))
	var cell_mult: float = world.get_ore_value_mult(mine_cell.x, mine_cell.y)
	world.set_ore_amount(mine_cell.x, mine_cell.y, avail - taken)
	hd["cargo"] = minf(max_cargo, float(hd["cargo"]) + float(taken))
	hd["value_mult"] = maxf(float(hd.get("value_mult", 1.0)), cell_mult)
	var to_ore: Vector2 = Vector2(float(mine_cell.x), float(mine_cell.y)) - Vector2(u["pos"])
	if to_ore.length_squared() > 0.04:
		var ore_ang: float = to_ore.angle()
		var ore_diff: float = wrapf(ore_ang - float(u["facing"]), -PI, PI)
		var max_ht: float = float(u.get("hull_turn_rate", u.get("turn_rate", 3.0))) * dt
		u["facing"] = float(u["facing"]) + clampf(ore_diff, -max_ht, max_ht)
	u["vel"] = Vector2.ZERO
	u["walk_phase"] = float(u["walk_phase"]) + dt * 6.0
	if float(hd["cargo"]) >= max_cargo - 0.1:
		_release_ore_claim(uid)
		hd["drop_building_id"] = -1
		hd["state"] = "returning"


func _step_returning(
	uid: int,
	u: Dictionary,
	hd: Dictionary,
	pos: Vector2,
	faction: String,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager
) -> void:
	var drop_id: int = int(hd.get("drop_building_id", -1))
	var drop: Dictionary = buildings.get_building(drop_id) if drop_id > 0 else {}
	if drop.is_empty() or not drop["alive"] or str(drop["faction"]) != faction or not bool(drop["is_refinery"]):
		_release_refinery_queue(uid)
		drop = _pick_best_refinery(pos, faction, buildings)
		drop_id = int(drop.get("id", -1))
		hd["drop_building_id"] = drop_id
	if drop.is_empty():
		hd["state"] = "idle"
		return
	var slot_idx: int = _enqueue_refinery(drop_id, uid)
	var dock_pos: Vector2 = buildings.get_refinery_dock_pos(drop_id, slot_idx, world)
	var dist_dock: float = pos.distance_to(dock_pos)
	var d_pos: Vector2 = drop["pos"]
	var fp: Vector2i = drop["footprint"]
	var dock_dist: float = float(maxi(fp.x, fp.y)) * 0.65 + 1.15
	if slot_idx == 0 and (dist_dock <= 1.25 or pos.distance_to(d_pos) <= dock_dist):
		hd["state"] = "unloading"
		hd["dock_goal"] = Vector2(-1.0, -1.0)
		u["path"] = PackedVector2Array()
		u["path_index"] = 0
		return
	var prev_goal: Vector2 = hd.get("dock_goal", Vector2(-1.0, -1.0))
	var goal_changed: bool = prev_goal.x < 0.0 or prev_goal.distance_to(dock_pos) > 0.6
	if (u["path"] as PackedVector2Array).is_empty() and dist_dock > 0.65 and float(hd.get("repath_timer", 0.0)) <= 0.0:
		hd["dock_goal"] = dock_pos
		hd["repath_timer"] = 1.0
		units.issue_move_order(uid, dock_pos, world, false, false)
		u["state"] = "guard"
	elif goal_changed and dist_dock > 0.65:
		hd["dock_goal"] = dock_pos
		hd["repath_timer"] = 1.0
		units.issue_move_order(uid, dock_pos, world, false, false)
		u["state"] = "guard"


func _step_unloading(
	dt: float,
	uid: int,
	u: Dictionary,
	hd: Dictionary,
	faction: String,
	buildings: BuildingManager
) -> void:
	var cargo: float = float(hd["cargo"])
	var drop_id_u: int = int(hd.get("drop_building_id", -1))
	var drop_u: Dictionary = buildings.get_building(drop_id_u) if drop_id_u > 0 else {}
	if not drop_u.is_empty():
		var to_ref: Vector2 = Vector2(drop_u["pos"]) - Vector2(u["pos"])
		if to_ref.length_squared() > 0.01:
			var ref_ang: float = to_ref.angle()
			var ref_diff: float = wrapf(ref_ang - float(u["facing"]), -PI, PI)
			var max_rt: float = float(u.get("hull_turn_rate", u.get("turn_rate", 3.0))) * dt
			u["facing"] = float(u["facing"]) + clampf(ref_diff, -max_rt, max_rt)
	u["vel"] = Vector2.ZERO
	if cargo <= 0.1:
		hd["cargo"] = 0.0
		hd["value_mult"] = 1.0
		hd["drop_building_id"] = -1
		_release_refinery_queue(uid)
		hd["state"] = "seeking_ore"
		return
	var gm_u: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	var sub_yield: float = 1.0
	if gm_u != null and gm_u.has_method("get_faction_bonus_value"):
		sub_yield = float(gm_u.call("get_faction_bonus_value", faction, "ore_yield_mult", 1.0))
	var bld_yield: float = buildings.get_ore_yield_building_mult(faction)
	var gem_mult: float = float(hd.get("value_mult", 1.0))
	var mult_total: float = sub_yield * bld_yield * gem_mult
	var u_rate_mult: float = float(u.get("unload_mult", 1.0))
	var want_dump: float = minf(cargo, maxf(1.0, UNLOAD_RATE * u_rate_mult * dt))
	var est_credits: int = maxi(1, int(round(want_dump * mult_total)))
	var cap: int = get_storage_capacity(faction, buildings)
	if cap > 0:
		var headroom: int = cap - get_credits(faction)
		if headroom <= 0:
			_notify_storage_full(faction)
			return
		if est_credits > headroom:
			est_credits = headroom
			want_dump = minf(cargo, float(est_credits) / maxf(0.1, mult_total))
	hd["cargo"] = maxf(0.0, cargo - want_dump)
	add_credits(faction, est_credits)
	ore_delivered.emit(faction, est_credits)


func _pick_best_refinery(
	pos: Vector2, faction_id: String, buildings: BuildingManager
) -> Dictionary:
	var refs: Array[Dictionary] = buildings.get_refineries(faction_id)
	var best: Dictionary = {}
	var best_score: float = 1e12
	for r in refs:
		var r_id: int = int(r["id"])
		var score: float = pos.distance_to(r["pos"]) + float(get_refinery_queue_size(r_id)) * 4.5
		if score < best_score:
			best_score = score
			best = r
	return best


func _enqueue_refinery(bid: int, uid: int) -> int:
	if not _refinery_queues.has(bid):
		_refinery_queues[bid] = []
	var q: Array = _refinery_queues[bid]
	var existing: int = q.find(uid)
	if existing >= 0:
		return existing
	q.append(uid)
	return q.size() - 1


func _release_refinery_queue(uid: int) -> void:
	for bid_k in _refinery_queues.keys():
		var q: Array = _refinery_queues[bid_k]
		var idx: int = q.find(uid)
		if idx >= 0:
			q.remove_at(idx)


func _release_ore_claim(uid: int) -> void:
	var drop_cells: Array[Vector2i] = []
	for cell_k in _claimed_ore_cells.keys():
		if int(_claimed_ore_cells[cell_k]) == uid:
			drop_cells.append(cell_k)
	for dc in drop_cells:
		_claimed_ore_cells.erase(dc)


func _prune_harvester_claims(
	world: WorldManager, units: UnitManager, buildings: BuildingManager
) -> void:
	var stale_cells: Array[Vector2i] = []
	for ck in _claimed_ore_cells.keys():
		var uid: int = int(_claimed_ore_cells[ck])
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"] or world.get_ore_amount(ck.x, ck.y) <= 0:
			stale_cells.append(ck)
	for sc in stale_cells:
		_claimed_ore_cells.erase(sc)

	for bk in _refinery_queues.keys():
		var b: Dictionary = buildings.get_building(int(bk))
		var q: Array = _refinery_queues[bk]
		if b.is_empty() or not b["alive"]:
			q.clear()
			continue
		for idx in range(q.size() - 1, -1, -1):
			var h_uid: int = int(q[idx])
			var hu: Dictionary = units.get_unit(h_uid)
			if hu.is_empty() or not hu["alive"]:
				q.remove_at(idx)


func _notify_storage_full(faction_id: String) -> void:
	if float(_storage_alert_timer.get(faction_id, 0.0)) > 0.0:
		return
	_storage_alert_timer[faction_id] = STORAGE_ALERT_COOLDOWN
	storage_full.emit(faction_id)


func _step_ore_regrowth(dt: float, world: WorldManager) -> void:
	if world == null or _ore_baseline.size() != world.ore_amount.size():
		return
	_regrow_timer += dt
	if _regrow_timer < REGROW_INTERVAL:
		return
	_regrow_timer = 0.0
	if not world.ore_cells.is_empty():
		for cell in world.ore_cells:
			if world.get_ore_type(cell.x, cell.y) == WorldManager.ORE_GEMS:
				continue
			var idx: int = cell.y * world.width + cell.x
			var base_amt: int = int(_ore_baseline[idx])
			if base_amt <= 0:
				continue
			var cur_amt: int = world.get_ore_amount(cell.x, cell.y)
			var cap: int = mini(REGROW_MAX_CAP, int(float(base_amt) * 0.75))
			if cur_amt > 0 and cur_amt < cap:
				world.set_ore_amount(cell.x, cell.y, mini(cap, cur_amt + REGROW_AMOUNT))
		return
	for y in range(world.height):
		for x in range(world.width):
			if world.get_ore_type(x, y) == WorldManager.ORE_GEMS:
				continue
			var idx: int = y * world.width + x
			var base_amt: int = int(_ore_baseline[idx])
			if base_amt <= 0:
				continue
			var cur_amt: int = world.get_ore_amount(x, y)
			var cap: int = mini(REGROW_MAX_CAP, int(float(base_amt) * 0.75))
			if cur_amt > 0 and cur_amt < cap:
				world.set_ore_amount(x, y, mini(cap, cur_amt + REGROW_AMOUNT))


func _prune_income_windows() -> void:
	var cutoff: float = _sim_time - 60.0
	for fk in _income_window.keys():
		var arr: Array = _income_window[fk]
		while not arr.is_empty() and float(arr[0]["t"]) < cutoff:
			arr.pop_front()


func _sync_player_credits(faction_id: String) -> void:
	var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	if gm == null:
		return
	if str(gm.get("player_faction")) == faction_id:
		gm.set("credits", int(_credits.get(faction_id, 0)))
