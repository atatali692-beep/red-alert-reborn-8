# gdlint: disable=max-public-methods
class_name BuildingManager
extends Node
## Manages player and enemy base structures, footprints, build radii,
## power ledger, repair ticks, selling refunds, rally points, and destruction.

signal building_destroyed(building_id: int, center_pos: Vector2, faction: String)
signal building_sold(building_id: int, refund: int, faction: String)
signal building_captured(building_id: int, old_faction: String, new_faction: String, center_pos: Vector2)
signal hq_packed(building_id: int, unit_id: int, faction: String)
signal garrison_changed(building_id: int, occupant_count: int)
signal wall_crushed(building_id: int, crusher_uid: int, center_pos: Vector2)

const SELL_REFUND_RATIO: float = 0.50
const REPAIR_HP_PER_SEC: float = 48.0
const REPAIR_CREDIT_RATIO: float = 0.35
const REPAIR_DEPOT_HP_PER_SEC: float = 42.0
const REPAIR_DEPOT_COST_RATIO: float = 0.25
const WALL_CRUSH_REACH: float = 1.65

var _next_id: int = 1
var _buildings: Array[Dictionary] = []
var _id_to_index: Dictionary = {}
var _primary_producers: Dictionary = {}
var _data_registry: Node = null


func set_dependencies(p_data_registry: Node) -> void:
	_data_registry = p_data_registry


func clear() -> void:
	_buildings.clear()
	_id_to_index.clear()
	_primary_producers.clear()
	_next_id = 1


func spawn_building(
	type_id: String,
	origin_cell: Vector2i,
	world: WorldManager,
	faction_override: String = ""
) -> int:
	var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
	if reg == null:
		push_error("BuildingManager missing DataRegistry dependency")
		return -1
	var def: Dictionary = reg.call("get_building", type_id)
	if def.is_empty():
		push_error("BuildingManager unknown building type: %s" % type_id)
		return -1
	var bid: int = _next_id
	_next_id += 1
	var fp_arr: Array = def.get("footprint", [2, 2])
	var fp := Vector2i(int(fp_arr[0]), int(fp_arr[1]))
	var center := Vector2(
		float(origin_cell.x) + float(fp.x - 1) * 0.5,
		float(origin_cell.y) + float(fp.y - 1) * 0.5
	)
	var faction_id: String = faction_override
	if faction_id.is_empty():
		faction_id = str(def.get("faction", "aegis_alliance"))

	world.set_building_footprint(origin_cell, fp, true)
	var default_rally: Vector2 = center + Vector2(float(fp.x) * 0.5 + 1.5, float(fp.y) * 0.5 + 1.2)

	var b := {
		"id": bid,
		"type_id": type_id,
		"name": str(def.get("name", type_id)),
		"short_name": str(def.get("short_name", type_id)),
		"faction": faction_id,
		"visual_style": str(def.get("visual_style", "hq_aegis")),
		"role_tint": str(def.get("role_tint", "")),
		"origin": origin_cell,
		"footprint": fp,
		"pos": center,
		"armor": str(def.get("armor", "building")),
		"hp": float(def.get("max_hp", 1000.0)),
		"max_hp": float(def.get("max_hp", 1000.0)),
		"cost": int(def.get("cost", 1000)),
		"power_delta": int(def.get("power_delta", 0)),
		"sight_range": float(def.get("sight_range", 6.0)),
		"build_radius": int(def.get("build_radius", 5)),
		"is_refinery": bool(def.get("is_refinery", false)),
		"is_radar": bool(def.get("is_radar", false)),
		"passive_income": int(def.get("passive_income", 0)),
		"capturable": bool(def.get("capturable", true)),
		"category_tab": str(def.get("category_tab", "building")),
		"produces": str(def.get("produces", "")),
		"weapon_id": str(def.get("weapon_id", "")),
		"cooldown": 0.0,
		"emp_timer": 0.0,
		"turret_angle": -0.785,
		"turret_turn_rate": float(def.get("turret_turn_rate", 4.8)),
		"repairing": false,
		"rally_point": Vector2(
			clampf(default_rally.x, 1.0, float(world.width) - 2.0),
			clampf(default_rally.y, 1.0, float(world.height) - 2.0)
		),
		"selected": false,
		"alive": true,
		"hit_flash": 0.0,
		"build_progress": 1.0,
		"build_unfold_rate": 1.0,
		"anim_phase": 0.0,
		"pack_to_unit": str(def.get("pack_to_unit", "")),
		"is_hq": not str(def.get("pack_to_unit", "")).is_empty(),
		"is_wall": bool(def.get("is_wall", false)),
		"is_gate": bool(def.get("is_gate", false)),
		"gate_open": false,
		"gate_axis": "x",
		"crushable_wall": bool(def.get("crushable_wall", false)),
		"is_repair_depot": bool(def.get("is_repair_depot", false)),
		"repair_radius": float(def.get("repair_radius", 3.2)),
		"is_hospital": bool(def.get("is_hospital", false)),
		"passive_heal_infantry": float(def.get("passive_heal_infantry", 0.0)),
		"garrisonable": bool(def.get("garrisonable", false)),
		"garrison_capacity": int(def.get("garrison_capacity", 0)),
		"garrison_occupants": [],
		"garrison_faction": "",
		"garrison_cooldown": 0.0,
		"air_pad_capacity": int(def.get("air_pad_capacity", 0)),
		"assigned_aircraft": [],
		"is_silo": bool(def.get("is_silo", false)),
		"storage_bonus": int(def.get("storage_bonus", 0)),
		"ore_yield_bonus": float(def.get("ore_yield_bonus", 0.0)),
		"vehicle_naval_cost_discount": float(def.get("vehicle_naval_cost_discount", 0.0)),
		"harvester_dock_slots": int(def.get("harvester_dock_slots", 3 if bool(def.get("is_refinery", false)) else 0)),
		"survivor_count": int(def.get("survivor_count", 0)),
		"world_ref": world,
	}
	_id_to_index[bid] = _buildings.size()
	_buildings.append(b)
	return bid


func get_all_buildings() -> Array[Dictionary]:
	return _buildings


func get_building(bid: int) -> Dictionary:
	if not _id_to_index.has(bid):
		return {}
	return _buildings[int(_id_to_index[bid])]


func get_selected_building() -> Dictionary:
	for b in _buildings:
		if b["alive"] and b["selected"]:
			return b
	return {}


func clear_selection() -> void:
	for b in _buildings:
		b["selected"] = false


func count_alive(faction_id: String = "") -> int:
	var c: int = 0
	for b in _buildings:
		if not b["alive"]:
			continue
		if faction_id.is_empty() or str(b["faction"]) == faction_id:
			c += 1
	return c


func has_building_type(type_id: String, faction_id: String) -> bool:
	for b in _buildings:
		if b["alive"] and str(b["faction"]) == faction_id and str(b["type_id"]) == type_id:
			return true
	return false


func has_radar_building(faction_id: String) -> bool:
	for b in _buildings:
		if b["alive"] and str(b["faction"]) == faction_id and bool(b.get("is_radar", false)):
			return true
	return false


func has_active_radar(faction_id: String) -> bool:
	if not has_radar_building(faction_id):
		return false
	var pwr: Dictionary = get_power_balance(faction_id)
	return not bool(pwr["low_power"])


func find_producer_building(category: String, faction_id: String) -> Dictionary:
	var pkey: String = "%s:%s" % [faction_id, category]
	if _primary_producers.has(pkey):
		var pb: Dictionary = get_building(int(_primary_producers[pkey]))
		if not pb.is_empty() and pb["alive"] and str(pb["faction"]) == faction_id and str(pb["produces"]) == category:
			return pb
		_primary_producers.erase(pkey)
	var first_b: Dictionary = {}
	for b in _buildings:
		if b["alive"] and str(b["faction"]) == faction_id and str(b["produces"]) == category:
			if bool(b.get("selected", false)):
				return b
			if first_b.is_empty():
				first_b = b
	return first_b


func find_hq_building(faction_id: String) -> Dictionary:
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		var tid: String = str(b["type_id"])
		if tid == "aegis_command_hub" or tid == "iron_outpost_hq" or tid.find("command") != -1 or tid.find("_hq") != -1:
			return b
	return {}


func get_nearest_refinery(pos: Vector2, faction_id: String) -> Dictionary:
	var best_ref: Dictionary = {}
	var best_d2: float = 1e12
	var fallback_hq: Dictionary = {}
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		if bool(b["is_refinery"]):
			var d2: float = pos.distance_squared_to(b["pos"])
			if d2 < best_d2:
				best_d2 = d2
				best_ref = b
		elif str(b["type_id"]) == "aegis_command_hub" or str(b["type_id"]) == "iron_outpost_hq":
			fallback_hq = b
	return best_ref if not best_ref.is_empty() else fallback_hq


func is_within_build_radius(origin: Vector2i, fp: Vector2i, faction_id: String) -> bool:
	var target_center := Vector2(
		float(origin.x) + float(fp.x - 1) * 0.5,
		float(origin.y) + float(fp.y - 1) * 0.5
	)
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		var rad: float = float(b["build_radius"]) + float(maxi(fp.x, fp.y)) * 0.5
		if target_center.distance_to(b["pos"]) <= rad:
			return true
	return false


func can_place_structure(
	origin: Vector2i, fp: Vector2i, faction_id: String, world: WorldManager
) -> bool:
	if world == null:
		return false
	if not world.can_place_building(origin, fp):
		return false
	return is_within_build_radius(origin, fp, faction_id)


func can_place_structure_def(
	origin: Vector2i, def: Dictionary, faction_id: String, world: WorldManager
) -> bool:
	if world == null or def.is_empty():
		return false
	var fp_arr: Array = def.get("footprint", [2, 2])
	var fp := Vector2i(int(fp_arr[0]), int(fp_arr[1]))
	if str(def.get("placement_domain", "land")) == "water":
		var min_d: int = int(def.get("min_water_depth", 2))
		if not _is_coastal_water_valid(origin, fp, min_d, world):
			return false
		return _is_within_water_build_radius(origin, fp, faction_id, 20.0)
	return can_place_structure(origin, fp, faction_id, world)


func _is_coastal_water_valid(
	origin: Vector2i, fp: Vector2i, min_d: int, world: WorldManager
) -> bool:
	var has_deep: bool = false
	for dy in range(fp.y):
		for dx in range(fp.x):
			var tx: int = origin.x + dx
			var ty: int = origin.y + dy
			if not world.in_bounds(tx, ty):
				return false
			var idx: int = ty * world.width + tx
			if world.blocked_buildings[idx] > 0:
				return false
			if world.terrain[idx] != WorldManager.TerrainType.WATER:
				return false
			var wd: int = int(world.water_depth[idx])
			if wd < 1:
				return false
			if wd >= min_d:
				has_deep = true
	return has_deep


func _is_within_water_build_radius(
	origin: Vector2i, fp: Vector2i, faction_id: String, min_rad: float
) -> bool:
	var target_center := Vector2(
		float(origin.x) + float(fp.x - 1) * 0.5,
		float(origin.y) + float(fp.y - 1) * 0.5
	)
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		var rad: float = maxf(float(b["build_radius"]), min_rad) + float(maxi(fp.x, fp.y)) * 0.5
		if target_center.distance_to(b["pos"]) <= rad:
			return true
	return false


func get_spawn_cell_near(bid: int, world: WorldManager) -> Vector2i:
	var b: Dictionary = get_building(bid)
	if b.is_empty():
		return Vector2i(1, 1)
	var orig: Vector2i = b["origin"]
	var fp: Vector2i = b["footprint"]
	for ring in range(1, 4):
		for dy in range(-ring, fp.y + ring):
			for dx in range(-ring, fp.x + ring):
				if dx >= 0 and dx < fp.x and dy >= 0 and dy < fp.y:
					continue
				var cx: int = orig.x + dx
				var cy: int = orig.y + dy
				if world.is_walkable_cell(cx, cy):
					return Vector2i(cx, cy)
	return world.find_nearest_walkable(Vector2i(orig.x + fp.x, orig.y + fp.y))


func get_naval_spawn_cell_near(bid: int, world: WorldManager) -> Vector2i:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or world == null:
		return Vector2i(1, 1)
	var orig: Vector2i = b["origin"]
	var fp: Vector2i = b["footprint"]
	for ring in range(1, 7):
		for dy in range(-ring, fp.y + ring):
			for dx in range(-ring, fp.x + ring):
				if dx >= 0 and dx < fp.x and dy >= 0 and dy < fp.y:
					continue
				var cx: int = orig.x + dx
				var cy: int = orig.y + dy
				if world.is_naval_cell(cx, cy):
					return Vector2i(cx, cy)
	return orig


func set_rally_point(bid: int, dest: Vector2, world: WorldManager) -> void:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return
	var clamped := Vector2(
		clampf(dest.x, 0.5, float(world.width) - 1.5),
		clampf(dest.y, 0.5, float(world.height) - 1.5)
	)
	b["rally_point"] = clamped
	var prod_cat: String = str(b.get("produces", ""))
	if not prod_cat.is_empty():
		_primary_producers["%s:%s" % [str(b["faction"]), prod_cat]] = bid


func get_power_balance(faction_id: String) -> Dictionary:
	var produced: int = 0
	var drained: int = 0
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		var delta: int = int(b["power_delta"])
		if delta >= 0:
			produced += delta
		else:
			drained += abs(delta)
	return {
		"produced": produced,
		"drained": drained,
		"net": produced - drained,
		"low_power": produced < drained,
	}


func get_production_speed_mult(faction_id: String) -> float:
	var pwr: Dictionary = get_power_balance(faction_id)
	return 0.5 if bool(pwr["low_power"]) else 1.0


func get_tab_speed_mult(faction_id: String, tab: String) -> float:
	var base: float = get_production_speed_mult(faction_id)
	if tab == "infantry" or tab == "vehicle" or tab == "naval" or tab == "air":
		var fac_count: int = 0
		for b in _buildings:
			if b["alive"] and str(b["faction"]) == faction_id and str(b["produces"]) == tab:
				fac_count += 1
		if fac_count > 1:
			base *= minf(2.0, 1.0 + 0.25 * float(fac_count - 1))
	return base


func toggle_repair(bid: int) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return false
	if float(b["hp"]) >= float(b["max_hp"]) - 0.1:
		b["repairing"] = false
		return false
	b["repairing"] = not bool(b["repairing"])
	return bool(b["repairing"])


func step_repairs(dt: float, resources: ResourceManager) -> void:
	if resources == null:
		return
	for b in _buildings:
		if not b["alive"] or not bool(b["repairing"]):
			continue
		var max_hp: float = float(b["max_hp"])
		var cur_hp: float = float(b["hp"])
		if cur_hp >= max_hp - 0.05:
			b["hp"] = max_hp
			b["repairing"] = false
			continue
		var faction: String = str(b["faction"])
		var spd_mult: float = get_production_speed_mult(faction)
		var heal: float = minf(max_hp - cur_hp, REPAIR_HP_PER_SEC * spd_mult * dt)
		var unit_cost: float = float(b["cost"]) / maxf(1.0, max_hp)
		var cred_need: int = maxi(1, int(ceil(heal * unit_cost * REPAIR_CREDIT_RATIO)))
		if resources.spend_credits(faction, cred_need):
			b["hp"] = minf(max_hp, cur_hp + heal)
			if float(b["hp"]) >= max_hp - 0.05:
				b["hp"] = max_hp
				b["repairing"] = false


func sell_building(
	bid: int,
	resources: ResourceManager,
	units: UnitManager = null,
	world: WorldManager = null
) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return 0
	var hp_ratio: float = clampf(float(b["hp"]) / maxf(1.0, float(b["max_hp"])), 0.25, 1.0)
	var refund: int = int(round(float(b["cost"]) * SELL_REFUND_RATIO * hp_ratio))
	var faction: String = str(b["faction"])
	var w: WorldManager = world if world != null else b["world_ref"]
	if units != null and w != null:
		ungarrison_all(bid, units, w, 1.0)
	b["hp"] = 0.0
	b["alive"] = false
	b["selected"] = false
	b["repairing"] = false
	_detach_assigned_aircraft(b, units)
	if w != null:
		w.set_building_footprint(b["origin"], b["footprint"], false)
		if units != null:
			_spawn_survivors(b, units, w)
	if resources != null and refund > 0:
		resources.add_credits(faction, refund)
	building_sold.emit(bid, refund, faction)
	return refund


func apply_damage(
	bid: int,
	amount: float,
	units: UnitManager = null,
	world: WorldManager = null
) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return false
	b["hp"] = float(b["hp"]) - amount
	b["hit_flash"] = 0.16
	if float(b["hp"]) <= 0.0:
		var w: WorldManager = world if world != null else b["world_ref"]
		if units != null and w != null:
			ungarrison_all(bid, units, w, 0.5)
		b["hp"] = 0.0
		b["alive"] = false
		b["selected"] = false
		b["repairing"] = false
		_detach_assigned_aircraft(b, units)
		if w != null:
			w.set_building_footprint(b["origin"], b["footprint"], false)
			if units != null:
				_spawn_survivors(b, units, w)
		building_destroyed.emit(bid, b["pos"], str(b["faction"]))
		return true
	return false


func capture_building(bid: int, new_faction: String) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or new_faction.is_empty():
		return false
	if not bool(b.get("capturable", true)):
		return false
	var old_faction: String = str(b["faction"])
	if old_faction == new_faction:
		return false
	_detach_assigned_aircraft(b, null)
	b["faction"] = new_faction
	b["selected"] = false
	b["repairing"] = false
	b["emp_timer"] = 0.0
	b["hit_flash"] = 0.25
	building_captured.emit(bid, old_faction, new_faction, b["pos"])
	return true


func get_passive_income_per_sec(faction_id: String) -> int:
	var total: int = 0
	for b in _buildings:
		if b["alive"] and str(b["faction"]) == faction_id:
			total += int(b.get("passive_income", 0))
	return total


func apply_emp(bid: int, duration: float) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or duration <= 0.0:
		return false
	b["emp_timer"] = maxf(float(b.get("emp_timer", 0.0)), duration)
	return true


func step_status_effects(dt: float) -> void:
	for b in _buildings:
		if not b["alive"]:
			continue
		var emp_t: float = float(b.get("emp_timer", 0.0))
		if emp_t > 0.0:
			b["emp_timer"] = maxf(0.0, emp_t - dt)


func start_construction_unfold(bid: int, duration: float = 0.85) -> void:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return
	b["build_progress"] = 0.0
	b["build_unfold_rate"] = 1.0 / maxf(0.1, duration)


func get_damage_state(bid: int) -> String:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return "destroyed"
	var ratio: float = float(b["hp"]) / maxf(1.0, float(b["max_hp"]))
	if ratio <= 0.25:
		return "critical"
	if ratio <= 0.50:
		return "damaged"
	return "intact"


func step_visual_anims(dt: float) -> void:
	for b in _buildings:
		if not b["alive"]:
			continue
		var prog: float = float(b.get("build_progress", 1.0))
		if prog < 1.0:
			b["build_progress"] = minf(1.0, prog + dt * float(b.get("build_unfold_rate", 1.0)))
		b["anim_phase"] = fposmod(float(b.get("anim_phase", 0.0)) + dt, TAU * 16.0)


func pack_hq_to_mcv(bid: int, units: UnitManager, world: WorldManager) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or units == null or world == null:
		return -1
	var mcv_type: String = str(b.get("pack_to_unit", ""))
	if mcv_type.is_empty():
		return -1
	var faction: String = str(b["faction"])
	var hp_ratio: float = clampf(float(b["hp"]) / maxf(1.0, float(b["max_hp"])), 0.1, 1.0)
	var center_cell := Vector2i(int(round(float(b["pos"].x))), int(round(float(b["pos"].y))))
	b["hp"] = 0.0
	b["alive"] = false
	b["selected"] = false
	b["repairing"] = false
	world.set_building_footprint(b["origin"], b["footprint"], false)
	var uid: int = units.spawn_unit(mcv_type, center_cell, faction)
	if uid > 0:
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty():
			u["hp"] = maxf(1.0, float(u["max_hp"]) * hp_ratio)
			u["pos"] = b["pos"]
			u["prev_pos"] = b["pos"]
		hq_packed.emit(bid, uid, faction)
	return uid


func get_wall_autotile_mask(bid: int) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return 0
	if not bool(b.get("is_wall", false)) and not bool(b.get("is_gate", false)):
		return 0
	var orig: Vector2i = b["origin"]
	var mask: int = 0
	for other in _buildings:
		if not other["alive"] or int(other["id"]) == bid:
			continue
		if not bool(other.get("is_wall", false)) and not bool(other.get("is_gate", false)):
			continue
		var oo: Vector2i = other["origin"]
		if oo == orig + Vector2i(0, -1):
			mask |= 1 # North
		elif oo == orig + Vector2i(1, 0):
			mask |= 2 # East
		elif oo == orig + Vector2i(0, 1):
			mask |= 4 # South
		elif oo == orig + Vector2i(-1, 0):
			mask |= 8 # West
	return mask


func set_gate_open(bid: int, is_open: bool) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or not bool(b.get("is_gate", false)):
		return false
	b["gate_open"] = is_open
	var w: WorldManager = b["world_ref"]
	if w != null:
		w.set_building_footprint(b["origin"], b["footprint"], not is_open)
	return true


func toggle_gate(bid: int) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or not bool(b.get("is_gate", false)):
		return false
	return set_gate_open(bid, not bool(b.get("gate_open", false)))


func set_gate_axis(bid: int, axis: String) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or not bool(b.get("is_gate", false)):
		return false
	b["gate_axis"] = "y" if axis == "y" else "x"
	return true


func rotate_gate(bid: int) -> bool:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or not bool(b.get("is_gate", false)):
		return false
	var next_axis: String = "y" if str(b.get("gate_axis", "x")) == "x" else "x"
	b["gate_axis"] = next_axis
	return true


func get_wall_line_cells(start: Vector2i, end: Vector2i, max_len: int = 24) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var dx: int = end.x - start.x
	var dy: int = end.y - start.y
	if absi(dx) >= absi(dy):
		var step_x: int = 1 if dx >= 0 else -1
		var count: int = mini(absi(dx), max_len - 1)
		for i in range(count + 1):
			cells.append(Vector2i(start.x + i * step_x, start.y))
	else:
		var step_y: int = 1 if dy >= 0 else -1
		var count: int = mini(absi(dy), max_len - 1)
		for i in range(count + 1):
			cells.append(Vector2i(start.x, start.y + i * step_y))
	return cells


func try_crush_wall(uid: int, bid: int, units: UnitManager) -> bool:
	if units == null:
		return false
	var u: Dictionary = units.get_unit(uid)
	var b: Dictionary = get_building(bid)
	if u.is_empty() or not u["alive"] or b.is_empty() or not b["alive"]:
		return false
	if not bool(u.get("crush_capable", false)) or not bool(b.get("crushable_wall", false)):
		return false
	if str(u["faction"]) == str(b["faction"]):
		return false
	if (u["pos"] as Vector2).distance_to(b["pos"]) > WALL_CRUSH_REACH:
		return false
	b["hp"] = 0.0
	b["alive"] = false
	b["selected"] = false
	var w: WorldManager = b["world_ref"]
	if w != null:
		w.set_building_footprint(b["origin"], b["footprint"], false)
	wall_crushed.emit(bid, uid, b["pos"])
	building_destroyed.emit(bid, b["pos"], str(b["faction"]))
	return true


func garrison_unit(bid: int, uid: int, units: UnitManager) -> bool:
	if units == null:
		return false
	var b: Dictionary = get_building(bid)
	var u: Dictionary = units.get_unit(uid)
	if b.is_empty() or not b["alive"] or u.is_empty() or not u["alive"]:
		return false
	if not bool(b.get("garrisonable", false)):
		return false
	if str(u["category"]) != "infantry" or int(u.get("garrisoned_in", -1)) >= 0 or int(u.get("inside_transport", -1)) >= 0:
		return false
	var occ: Array = b["garrison_occupants"]
	var cap: int = int(b.get("garrison_capacity", 0))
	if occ.size() >= cap:
		return false
	var u_fac: String = str(u["faction"])
	var g_fac: String = str(b.get("garrison_faction", ""))
	if not occ.is_empty() and g_fac != u_fac:
		return false
	if (u["pos"] as Vector2).distance_to(b["pos"]) > float(maxi((b["footprint"] as Vector2i).x, 2)) + 1.8:
		return false
	occ.append({
		"uid": uid,
		"weapon_id": str(u.get("weapon_id", "")),
		"faction": u_fac,
	})
	b["garrison_faction"] = u_fac
	u["garrisoned_in"] = bid
	u["selected"] = false
	u["state"] = "idle"
	u["vel"] = Vector2.ZERO
	u["path"] = PackedVector2Array()
	u["pos"] = b["pos"]
	u["prev_pos"] = b["pos"]
	garrison_changed.emit(bid, occ.size())
	return true


func ungarrison_all(bid: int, units: UnitManager, world: WorldManager, hp_mult: float = 1.0) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or units == null or world == null:
		return 0
	var occ: Array = b.get("garrison_occupants", [])
	var released: int = 0
	for entry in occ:
		var uid: int = int(entry.get("uid", -1))
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		var cell: Vector2i = get_spawn_cell_near(bid, world)
		var pos := Vector2(float(cell.x), float(cell.y))
		u["garrisoned_in"] = -1
		u["pos"] = pos
		u["prev_pos"] = pos
		if hp_mult < 0.999:
			u["hp"] = maxf(1.0, float(u["hp"]) * hp_mult)
		released += 1
	occ.clear()
	b["garrison_faction"] = ""
	garrison_changed.emit(bid, 0)
	return released


func clear_garrison(bid: int, units: UnitManager, world: WorldManager, damage: float = 65.0) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or units == null or world == null:
		return 0
	var occ: Array = b.get("garrison_occupants", [])
	if occ.is_empty():
		return 0
	var affected: int = 0
	var snapshot: Array = occ.duplicate()
	occ.clear()
	b["garrison_faction"] = ""
	for entry in snapshot:
		var uid: int = int(entry.get("uid", -1))
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		var cell: Vector2i = get_spawn_cell_near(bid, world)
		var pos := Vector2(float(cell.x), float(cell.y))
		u["garrisoned_in"] = -1
		u["pos"] = pos
		u["prev_pos"] = pos
		units.apply_damage(uid, damage, false)
		affected += 1
	garrison_changed.emit(bid, 0)
	return affected


func step_repair_depots(
	dt: float, units: UnitManager, resources: ResourceManager, effects: EffectManager = null
) -> int:
	if units == null or resources == null:
		return 0
	var healed_units: int = 0
	for b in _buildings:
		if not b["alive"] or not bool(b.get("is_repair_depot", false)):
			continue
		if float(b.get("emp_timer", 0.0)) > 0.0:
			continue
		var fac: String = str(b["faction"])
		var rad: float = float(b.get("repair_radius", 3.2))
		var rad_sq: float = rad * rad
		var spd_mult: float = get_production_speed_mult(fac)
		var b_pos: Vector2 = b["pos"]
		for u in units.get_all_units():
			if not u["alive"] or str(u["faction"]) != fac or str(u["category"]) != "vehicle":
				continue
			if float(u["hp"]) >= float(u["max_hp"]) - 0.5:
				continue
			if b_pos.distance_squared_to(u["pos"]) > rad_sq:
				continue
			var heal: float = minf(
				float(u["max_hp"]) - float(u["hp"]),
				REPAIR_DEPOT_HP_PER_SEC * spd_mult * dt
			)
			var cred_need: int = maxi(1, int(ceil(heal * REPAIR_DEPOT_COST_RATIO)))
			if resources.spend_credits(fac, cred_need):
				u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + heal)
				healed_units += 1
				if effects != null:
					effects.spawn_heal_pulse(u["pos"])
	return healed_units


func step_tech_hospitals(dt: float, units: UnitManager) -> int:
	if units == null:
		return 0
	var heal_rates: Dictionary = {}
	for b in _buildings:
		if not b["alive"] or not bool(b.get("is_hospital", false)):
			continue
		var fac: String = str(b["faction"])
		if fac.is_empty() or fac == "neutral":
			continue
		heal_rates[fac] = float(heal_rates.get(fac, 0.0)) + float(b.get("passive_heal_infantry", 6.0))
	if heal_rates.is_empty():
		return 0
	var healed_count: int = 0
	for u in units.get_all_units():
		if not u["alive"] or str(u["category"]) != "infantry":
			continue
		var u_fac: String = str(u["faction"])
		if not heal_rates.has(u_fac):
			continue
		if float(u["hp"]) < float(u["max_hp"]) - 0.1:
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + float(heal_rates[u_fac]) * dt)
			healed_count += 1
	return healed_count


func get_airbase_free_pads(bid: int) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"]:
		return 0
	var cap: int = int(b.get("air_pad_capacity", 0))
	if cap <= 0:
		return 0
	var assigned: Array = b.get("assigned_aircraft", [])
	return maxi(0, cap - assigned.size())


func find_available_airbase(
	faction_id: String, preferred_id: int = -1, require_free_pad: bool = true
) -> Dictionary:
	if preferred_id > 0:
		var pref: Dictionary = get_building(preferred_id)
		if (
			not pref.is_empty()
			and pref["alive"]
			and str(pref["faction"]) == faction_id
			and str(pref.get("produces", "")) == "air"
		):
			if not require_free_pad or get_airbase_free_pads(preferred_id) > 0:
				return pref
	var best: Dictionary = {}
	var best_free: int = -1
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id or str(b.get("produces", "")) != "air":
			continue
		var free_pads: int = get_airbase_free_pads(int(b["id"]))
		if require_free_pad and free_pads <= 0:
			continue
		if free_pads > best_free:
			best_free = free_pads
			best = b
	return best


func assign_aircraft_to_airbase(bid: int, uid: int) -> int:
	var b: Dictionary = get_building(bid)
	if b.is_empty() or not b["alive"] or uid <= 0:
		return -1
	var cap: int = int(b.get("air_pad_capacity", 0))
	if cap <= 0:
		return -1
	var assigned: Array = b["assigned_aircraft"]
	var existing_idx: int = assigned.find(uid)
	if existing_idx >= 0:
		return existing_idx
	if assigned.size() >= cap:
		return -1
	release_aircraft_from_airbase(uid)
	assigned.append(uid)
	return assigned.size() - 1


func release_aircraft_from_airbase(uid: int) -> void:
	for b in _buildings:
		var assigned: Array = b.get("assigned_aircraft", [])
		var idx: int = assigned.find(uid)
		if idx >= 0:
			assigned.remove_at(idx)


func get_airbase_pad_world_pos(bid: int, slot_index: int) -> Vector2:
	var b: Dictionary = get_building(bid)
	if b.is_empty():
		return Vector2.ZERO
	var offsets: Array[Vector2] = [
		Vector2(-1.15, -0.55),
		Vector2(0.05, -0.55),
		Vector2(-0.45, 0.72),
		Vector2(0.75, 0.72),
	]
	var safe_idx: int = maxi(0, slot_index) % offsets.size()
	return Vector2(b["pos"]) + offsets[safe_idx]


func _detach_assigned_aircraft(b: Dictionary, units: UnitManager) -> void:
	var assigned: Array = b.get("assigned_aircraft", [])
	if units != null:
		for raw_uid in assigned:
			var u: Dictionary = units.get_unit(int(raw_uid))
			if not u.is_empty() and u["alive"]:
				u["home_airbase_id"] = -1
	assigned.clear()


func _spawn_survivors(b: Dictionary, units: UnitManager, world: WorldManager) -> int:
	var count: int = int(b.get("survivor_count", 0))
	if count <= 0:
		return 0
	var fac: String = str(b["faction"])
	if fac.is_empty() or fac == "neutral":
		return 0
	var gm: Node = Services.game_manager(self)
	var base_f: String = (
		str(gm.call("get_base_faction", fac))
		if gm != null and gm.has_method("get_base_faction")
		else fac
	)
	if base_f != "aegis_alliance" and base_f != "iron_pact":
		return 0
	var inf_type: String = "aegis_striker" if base_f == "aegis_alliance" else "iron_conscript"
	var spawned: int = 0
	for _i in range(count):
		var cell: Vector2i = get_spawn_cell_near(int(b["id"]), world)
		if units.spawn_unit(inf_type, cell, fac) > 0:
			spawned += 1
	return spawned


func get_ore_storage_capacity(faction_id: String) -> int:
	var cap: int = 0
	for b in _buildings:
		if b["alive"] and str(b["faction"]) == faction_id:
			cap += int(b.get("storage_bonus", 0))
	return cap


func get_ore_yield_building_mult(faction_id: String) -> float:
	var best_bonus: float = 0.0
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		best_bonus = maxf(best_bonus, float(b.get("ore_yield_bonus", 0.0)))
	return 1.0 + best_bonus


func get_factory_cost_mult(faction_id: String, tab: String) -> float:
	if tab != "vehicle" and tab != "naval":
		return 1.0
	var best_discount: float = 0.0
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id:
			continue
		best_discount = maxf(best_discount, float(b.get("vehicle_naval_cost_discount", 0.0)))
	return clampf(1.0 - best_discount, 0.5, 1.0)


func get_refineries(faction_id: String) -> Array[Dictionary]:
	var refs: Array[Dictionary] = []
	var hqs: Array[Dictionary] = []
	for b in _buildings:
		if not b["alive"] or str(b["faction"]) != faction_id or not bool(b["is_refinery"]):
			continue
		var tid: String = str(b["type_id"])
		if tid.find("refinery") != -1:
			refs.append(b)
		else:
			hqs.append(b)
	return refs if not refs.is_empty() else hqs


func get_refinery_dock_pos(bid: int, slot_index: int, world: WorldManager = null) -> Vector2:
	var b: Dictionary = get_building(bid)
	if b.is_empty():
		return Vector2.ZERO
	var bp: Vector2 = b["pos"]
	var fp: Vector2i = b.get("footprint", Vector2i(3, 2))
	var rx: float = float(fp.x) * 0.5 + 1.05
	var ry: float = float(fp.y) * 0.5 + 1.05
	var offsets: Array[Vector2] = [
		Vector2(0.0, ry),
		Vector2(-rx, 0.4),
		Vector2(rx, 0.4),
		Vector2(-rx * 0.7, ry + 1.15),
		Vector2(rx * 0.7, ry + 1.15),
		Vector2(0.0, -ry),
	]
	var off: Vector2 = offsets[maxi(0, slot_index) % offsets.size()]
	var raw: Vector2 = bp + off
	if world == null:
		return raw
	var w_cell := Vector2i(
		clampi(int(round(raw.x)), 0, world.width - 1),
		clampi(int(round(raw.y)), 0, world.height - 1)
	)
	var safe: Vector2i = world.find_nearest_walkable(w_cell, 5)
	return Vector2(float(safe.x), float(safe.y))
