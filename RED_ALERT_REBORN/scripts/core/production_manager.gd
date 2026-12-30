class_name ProductionManager
extends Node
## Classic RA2-style per-faction production queues for Buildings, Infantry, and
## Vehicles with prerequisite checks, real-time credit drain, low-power slowdown,
## cancellation refunds, ready-to-place building state, and rally spawning.

signal production_completed(faction_id: String, tab: String, item_id: String)
signal production_failed(faction_id: String, tab: String, item_id: String, refund: int, reason: String)
signal building_placed(faction_id: String, type_id: String, origin: Vector2i, building_id: int)
signal unit_trained(faction_id: String, type_id: String, unit_id: int)

const TABS: Array[String] = ["building", "defense", "infantry", "vehicle", "naval", "air"]
const MAX_QUEUE_LEN: int = 6

var _queues: Dictionary = {}
var _ready_building: Dictionary = {}
var _ready_defense: Dictionary = {}
var _data_registry: Node = null


func set_dependencies(p_data_registry: Node) -> void:
	_data_registry = p_data_registry


func reset() -> void:
	_queues.clear()
	_ready_building.clear()
	_ready_defense.clear()


func get_available_items(tab: String, faction_id: String) -> Array[Dictionary]:
	var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
	if reg == null:
		return []
	var gm: Node = Services.game_manager(self)
	var base_f: String = (
		str(gm.call("get_base_faction", faction_id))
		if gm != null and gm.has_method("get_base_faction")
		else faction_id
	)
	var out: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	if tab == "building" or tab == "defense":
		var b_dict: Dictionary = reg.get("buildings")
		for key in b_dict.keys():
			var d: Dictionary = b_dict[key]
			var d_id: String = str(d.get("id", key))
			if seen_ids.has(d_id):
				continue
			var d_tab: String = str(d.get("category_tab", "building"))
			if (
				str(d.get("faction", "")) == base_f
				and bool(d.get("buildable", false))
				and d_tab == tab
			):
				seen_ids[d_id] = true
				out.append(d)
	else:
		var u_dict: Dictionary = reg.get("units")
		for key in u_dict.keys():
			var u: Dictionary = u_dict[key]
			var u_id: String = str(u.get("id", key))
			if seen_ids.has(u_id):
				continue
			if (
				str(u.get("faction", "")) == base_f
				and bool(u.get("buildable", false))
				and str(u.get("category", "")) == tab
			):
				seen_ids[u_id] = true
				out.append(u)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("cost", 0))
		var cb: int = int(b.get("cost", 0))
		if ca != cb:
			return ca < cb
		var na: String = str(a.get("short_name", a.get("name", a.get("id", ""))))
		var nb: String = str(b.get("short_name", b.get("name", b.get("id", ""))))
		if na != nb:
			return na < nb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return out


func can_queue_item(
	tab: String, item_id: String, faction_id: String, buildings: BuildingManager
) -> bool:
	var def: Dictionary = _get_item_def(tab, item_id)
	if def.is_empty():
		return false
	if not bool(def.get("buildable", false)):
		return false
	if (tab == "building" or tab == "defense") and not get_ready_for_tab(faction_id, tab).is_empty():
		return false
	var prereq: String = str(def.get("prerequisite", ""))
	if not prereq.is_empty() and (buildings == null or not buildings.has_building_type(prereq, faction_id)):
		return false
	if _is_unit_tab(tab) and not _has_producer_for_tab(tab, faction_id, buildings):
		return false
	var q: Array = _get_queue(faction_id, tab)
	return q.size() < MAX_QUEUE_LEN


func get_missing_prereq_label(
	tab: String, item_id: String, faction_id: String, buildings: BuildingManager
) -> String:
	var def: Dictionary = _get_item_def(tab, item_id)
	if def.is_empty():
		return ""
	var missing: Array[String] = []
	var prereq: String = str(def.get("prerequisite", ""))
	if not prereq.is_empty() and buildings != null and not buildings.has_building_type(prereq, faction_id):
		var prereq_lbl: String = prereq
		var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
		if reg != null:
			var pdef: Dictionary = reg.call("get_building", prereq)
			if not pdef.is_empty():
				prereq_lbl = str(pdef.get("short_name", pdef.get("name", prereq)))
		missing.append(prereq_lbl)
	if _is_unit_tab(tab) and not _has_producer_for_tab(tab, faction_id, buildings):
		var prod_lbl: String = _producer_label_for_tab(tab, faction_id)
		if not missing.has(prod_lbl):
			missing.append(prod_lbl)
	return " + ".join(missing)


func get_effective_item_cost(
	tab: String, item_id: String, faction_id: String, buildings: BuildingManager = null
) -> int:
	var def: Dictionary = _get_item_def(tab, item_id)
	if def.is_empty():
		return 0
	var base_cost: float = float(def.get("cost", 100))
	var gm: Node = Services.game_manager(self)
	var cost_mult: float = 1.0
	if gm != null and gm.has_method("get_faction_bonus_value"):
		if tab == "vehicle":
			cost_mult = float(gm.call("get_faction_bonus_value", faction_id, "vehicle_cost_mult", 1.0))
		elif tab == "infantry":
			cost_mult = float(gm.call("get_faction_bonus_value", faction_id, "infantry_cost_mult", 1.0))
	if buildings != null:
		cost_mult *= buildings.get_factory_cost_mult(faction_id, tab)
	return maxi(1, int(round(base_cost * cost_mult)))


func queue_item(
	tab: String,
	item_id: String,
	faction_id: String,
	buildings: BuildingManager
) -> bool:
	if not can_queue_item(tab, item_id, faction_id, buildings):
		return false
	var def: Dictionary = _get_item_def(tab, item_id)
	var total_cost: int = get_effective_item_cost(tab, item_id, faction_id, buildings)
	var build_time: float = maxf(0.5, float(def.get("build_time", 4.0)))
	var q: Array = _get_queue(faction_id, tab)
	# Building and Defense tabs each allow one active structure construction at a time
	if (tab == "building" or tab == "defense") and not q.is_empty():
		return false
	q.append({
		"id": item_id,
		"tab": tab,
		"cost": total_cost,
		"spent": 0,
		"build_time": build_time,
		"progress": 0.0,
		"stalled": false,
	})
	return true


func cancel_item(tab: String, faction_id: String, resources: ResourceManager) -> int:
	var q: Array = _get_queue(faction_id, tab)
	if q.is_empty():
		return 0
	var entry: Dictionary = q.pop_back()
	var refund: int = int(entry["spent"])
	if refund > 0 and resources != null:
		resources.add_credits(faction_id, refund)
	return refund


func get_active_entry(faction_id: String, tab: String) -> Dictionary:
	var q: Array = _get_queue(faction_id, tab)
	if q.is_empty():
		return {}
	return q[0]


func get_queue_count(faction_id: String, tab: String, item_id: String = "") -> int:
	var q: Array = _get_queue(faction_id, tab)
	if item_id.is_empty():
		return q.size()
	var cnt: int = 0
	for entry in q:
		if str(entry["id"]) == item_id:
			cnt += 1
	return cnt


func get_ready_building(faction_id: String) -> String:
	return str(_ready_building.get(faction_id, ""))


func get_ready_for_tab(faction_id: String, tab: String) -> String:
	if tab == "defense":
		return str(_ready_defense.get(faction_id, ""))
	return str(_ready_building.get(faction_id, ""))


func place_ready_building(
	faction_id: String,
	origin: Vector2i,
	world: WorldManager,
	buildings: BuildingManager,
	units: UnitManager,
	tab: String = "building"
) -> int:
	var ready_id: String = get_ready_for_tab(faction_id, tab)
	if ready_id.is_empty():
		return -1
	var def: Dictionary = _get_item_def(tab, ready_id)
	if def.is_empty():
		return -1
	if not buildings.can_place_structure_def(origin, def, faction_id, world):
		return -1
	var bid: int = buildings.spawn_building(ready_id, origin, world, faction_id)
	if bid <= 0:
		return -1
	buildings.start_construction_unfold(bid, 0.85)
	if tab == "defense":
		_ready_defense.erase(faction_id)
	else:
		_ready_building.erase(faction_id)
	building_placed.emit(faction_id, ready_id, origin, bid)

	# Classic RA2 refinery perk: spawns a free ore harvester immediately
	var free_unit: String = str(def.get("free_unit", ""))
	if not free_unit.is_empty() and units != null:
		var spawn_cell: Vector2i = buildings.get_spawn_cell_near(bid, world)
		var uid: int = units.spawn_unit(free_unit, spawn_cell, faction_id)
		if uid > 0:
			unit_trained.emit(faction_id, free_unit, uid)
	return bid


func step(
	dt: float,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager
) -> void:
	if resources == null or buildings == null:
		return
	var gm: Node = Services.game_manager(self)
	for faction_id in _queues.keys():
		var f_id: String = str(faction_id)
		var sub_b_spd: float = 1.0
		if gm != null and gm.has_method("get_faction_bonus_value"):
			sub_b_spd = float(gm.call("get_faction_bonus_value", f_id, "build_speed_mult", 1.0))
		var f_queues: Dictionary = _queues[faction_id]
		for tab in TABS:
			if not f_queues.has(tab):
				continue
			var q: Array = f_queues[tab]
			if q.is_empty():
				continue
			if _is_unit_tab(tab) and not _has_producer_for_tab(tab, f_id, buildings):
				_refund_queue(f_id, tab, q, resources, "producer lost")
				continue
			var spd_mult: float = buildings.get_tab_speed_mult(f_id, tab) * sub_b_spd
			var entry: Dictionary = q[0]
			var b_time: float = float(entry["build_time"])
			var total_cost: int = int(entry["cost"])
			var cur_prog: float = float(entry["progress"])
			var target_prog: float = minf(1.0, cur_prog + (dt * spd_mult) / b_time)
			var target_spent: int = int(ceil(float(total_cost) * target_prog))
			var due: int = maxi(0, target_spent - int(entry["spent"]))
			var paid: int = resources.drain_credits_partial(f_id, due)

			if due > 0 and paid < due:
				var paid_frac: float = float(paid) / float(total_cost)
				entry["spent"] = int(entry["spent"]) + paid
				entry["progress"] = minf(1.0, cur_prog + paid_frac)
				entry["stalled"] = true
				continue

			entry["stalled"] = false
			entry["spent"] = int(entry["spent"]) + paid
			entry["progress"] = target_prog

			if float(entry["progress"]) >= 0.999 and int(entry["spent"]) >= total_cost:
				q.pop_front()
				_complete_entry(f_id, tab, entry, world, units, buildings, resources)


func _complete_entry(
	faction_id: String,
	tab: String,
	entry: Dictionary,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager
) -> bool:
	var item_id: String = str(entry["id"])
	if tab == "building":
		_ready_building[faction_id] = item_id
		production_completed.emit(faction_id, tab, item_id)
		return true
	if tab == "defense":
		_ready_defense[faction_id] = item_id
		production_completed.emit(faction_id, tab, item_id)
		return true
	if tab == "air":
		var airbase: Dictionary = buildings.find_available_airbase(faction_id, -1, true)
		if airbase.is_empty():
			airbase = buildings.find_available_airbase(faction_id, -1, false)
		if airbase.is_empty() or units == null or world == null:
			_refund_entry(faction_id, tab, entry, resources, "no airbase")
			return false
		var ab_id: int = int(airbase["id"])
		var ab_cell := Vector2i(int(round(float(airbase["pos"].x))), int(round(float(airbase["pos"].y))))
		var a_uid: int = units.spawn_unit(item_id, ab_cell, faction_id)
		if a_uid <= 0:
			_refund_entry(faction_id, tab, entry, resources, "spawn failed")
			return false
		var slot_idx: int = buildings.assign_aircraft_to_airbase(ab_id, a_uid)
		if slot_idx >= 0:
			var pad_pos: Vector2 = buildings.get_airbase_pad_world_pos(ab_id, slot_idx)
			units.dock_aircraft_at_airbase(a_uid, ab_id, pad_pos)
		else:
			units.issue_move_order(a_uid, airbase["rally_point"], world, false, false)
		production_completed.emit(faction_id, tab, item_id)
		unit_trained.emit(faction_id, item_id, a_uid)
		return true
	var prod: Dictionary = buildings.find_producer_building(tab, faction_id)
	if prod.is_empty() or units == null or world == null:
		_refund_entry(faction_id, tab, entry, resources, "no producer")
		return false
	var spawn_cell: Vector2i = (
		buildings.get_naval_spawn_cell_near(int(prod["id"]), world)
		if tab == "naval"
		else buildings.get_spawn_cell_near(int(prod["id"]), world)
	)
	if tab == "naval" and not world.is_naval_cell(spawn_cell.x, spawn_cell.y):
		_refund_entry(faction_id, tab, entry, resources, "blocked water exit")
		return false
	var uid: int = units.spawn_unit(item_id, spawn_cell, faction_id)
	if uid <= 0:
		_refund_entry(faction_id, tab, entry, resources, "spawn failed")
		return false
	var rally: Vector2 = prod["rally_point"]
	units.issue_move_order(uid, rally, world, false, false)
	production_completed.emit(faction_id, tab, item_id)
	unit_trained.emit(faction_id, item_id, uid)
	return true


func _is_unit_tab(tab: String) -> bool:
	return tab == "infantry" or tab == "vehicle" or tab == "naval" or tab == "air"


func _has_producer_for_tab(
	tab: String, faction_id: String, buildings: BuildingManager
) -> bool:
	if buildings == null:
		return false
	if tab == "air":
		return not buildings.find_available_airbase(faction_id, -1, false).is_empty()
	return not buildings.find_producer_building(tab, faction_id).is_empty()


func _producer_label_for_tab(tab: String, faction_id: String) -> String:
	var gm: Node = Services.game_manager(self)
	var base_f: String = str(gm.call("get_base_faction", faction_id)) if gm != null and gm.has_method("get_base_faction") else faction_id
	var is_aegis: bool = base_f == "aegis_alliance"
	match tab:
		"infantry":
			return "Barracks"
		"vehicle":
			return "War Factory" if is_aegis else "Vehicle Depot"
		"naval":
			return "Shipyard" if is_aegis else "Dockyard"
		"air":
			return "Airbase" if is_aegis else "Helipad"
	return tab


func _refund_entry(
	faction_id: String,
	tab: String,
	entry: Dictionary,
	resources: ResourceManager,
	reason: String
) -> int:
	var refund: int = maxi(0, int(entry.get("spent", 0)))
	if refund > 0 and resources != null:
		resources.add_credits(faction_id, refund)
	production_failed.emit(faction_id, tab, str(entry.get("id", "")), refund, reason)
	return refund


func _refund_queue(
	faction_id: String,
	tab: String,
	q: Array,
	resources: ResourceManager,
	reason: String
) -> void:
	while not q.is_empty():
		var entry: Dictionary = q.pop_front()
		_refund_entry(faction_id, tab, entry, resources, reason)


func _get_queue(faction_id: String, tab: String) -> Array:
	if not _queues.has(faction_id):
		_queues[faction_id] = {}
	var f_map: Dictionary = _queues[faction_id]
	if not f_map.has(tab):
		f_map[tab] = []
	return f_map[tab]


func _get_item_def(tab: String, item_id: String) -> Dictionary:
	var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
	if reg == null:
		return {}
	if tab == "building" or tab == "defense":
		return reg.call("get_building", item_id)
	return reg.call("get_unit", item_id)
