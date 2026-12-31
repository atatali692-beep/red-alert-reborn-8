class_name CommandBus
extends Node
## Deterministic RTS command intent queue separating player/AI input from simulation
## ticks. Provides tick-stamped command execution and a rolling replay-ready log.

signal command_executed(entry: Dictionary)

const MAX_LOG_SIZE: int = 2048

var record_log: bool = true

var _pending: Array[Dictionary] = []
var _log: Array[Dictionary] = []
var _next_seq: int = 1

var _world: WorldManager = null
var _units: UnitManager = null
var _buildings: BuildingManager = null
var _resources: ResourceManager = null
var _production: ProductionManager = null
var _effects: EffectManager = null


func set_dependencies(
	p_world: WorldManager,
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_resources: ResourceManager = null,
	p_production: ProductionManager = null,
	p_effects: EffectManager = null
) -> void:
	_world = p_world
	_units = p_units
	_buildings = p_buildings
	_resources = p_resources
	_production = p_production
	_effects = p_effects


func reset() -> void:
	_pending.clear()
	_log.clear()
	_next_seq = 1


func clear_log() -> void:
	_log.clear()


func get_pending_count() -> int:
	return _pending.size()


func get_command_log() -> Array[Dictionary]:
	return _log


func enqueue(kind: String, faction_id: String, payload: Dictionary = {}, target_tick: int = 0) -> int:
	var seq: int = _next_seq
	_next_seq += 1
	_pending.append({
		"seq": seq,
		"tick": target_tick,
		"kind": kind,
		"faction": faction_id,
		"payload": payload.duplicate(true),
	})
	return seq


func flush(current_tick: int) -> int:
	if _pending.is_empty():
		return 0
	var remaining: Array[Dictionary] = []
	var executed: int = 0
	for cmd in _pending:
		if int(cmd["tick"]) > current_tick:
			remaining.append(cmd)
			continue
		cmd["executed_tick"] = current_tick
		_execute(cmd)
		if record_log:
			_log.append(cmd)
			if _log.size() > MAX_LOG_SIZE:
				_log.pop_front()
		command_executed.emit(cmd)
		executed += 1
	_pending = remaining
	return executed


func _execute(cmd: Dictionary) -> void:
	var kind: String = str(cmd["kind"])
	var faction: String = str(cmd["faction"])
	var data: Dictionary = cmd.get("payload", {})

	if kind == "move" or kind == "attack_move":
		if _units == null or _world == null:
			return
		var ids: Array[int] = _to_int_array(data.get("unit_ids", []))
		var dest: Vector2 = data.get("dest", Vector2.ZERO)
		var is_am: bool = (kind == "attack_move")
		var q_order: bool = bool(data.get("queue", false))
		_units.issue_group_move(ids, dest, _world, is_am, q_order)
		if _effects != null and not ids.is_empty():
			_effects.spawn_command_ring(dest, is_am)
	elif kind == "attack":
		if _units == null:
			return
		var t_kind: String = str(data.get("target_kind", "unit"))
		var t_id: int = int(data.get("target_id", -1))
		for uid in _to_int_array(data.get("unit_ids", [])):
			_units.issue_attack_order(uid, t_kind, t_id)
		if _effects != null and data.has("pos"):
			_effects.spawn_command_ring(data["pos"], true)
	elif kind == "force_fire":
		if _units == null:
			return
		var ff_pos: Vector2 = data.get("pos", Vector2.ZERO)
		for uid in _to_int_array(data.get("unit_ids", [])):
			_units.issue_force_fire_order(uid, ff_pos)
		if _effects != null:
			_effects.spawn_command_ring(ff_pos, true)
	elif kind == "stop":
		if _units == null:
			return
		for uid in _to_int_array(data.get("unit_ids", [])):
			_units.issue_stop_order(uid)
	elif kind == "guard":
		if _units == null:
			return
		for uid in _to_int_array(data.get("unit_ids", [])):
			_units.issue_guard_order(uid)
	elif kind == "scatter":
		if _units == null or _world == null:
			return
		var s_ids: Array[int] = _to_int_array(data.get("unit_ids", []))
		_units.issue_scatter_order(s_ids, _world)
	else:
		_execute_building_cmd(kind, faction, data)


func _execute_building_cmd(kind: String, faction: String, data: Dictionary) -> void:
	match kind:
		"queue_prod":
			if _production != null and _buildings != null:
				_production.queue_item(
					str(data.get("tab", "building")),
					str(data.get("item_id", "")),
					faction,
					_buildings
				)
		"cancel_prod":
			if _production != null and _resources != null:
				_production.cancel_item(str(data.get("tab", "building")), faction, _resources)
		"place_building":
			if _production != null and _buildings != null and _world != null:
				var origin: Vector2i = data.get("origin", Vector2i.ZERO)
				var tab: String = str(data.get("tab", "building"))
				var bid: int = _production.place_ready_building(
					faction, origin, _world, _buildings, _units, tab
				)
				if bid > 0 and _effects != null:
					var b: Dictionary = _buildings.get_building(bid)
					if not b.is_empty():
						_effects.spawn_command_ring(b["pos"], false)
		"sell_building":
			if _buildings != null:
				_buildings.sell_building(int(data.get("building_id", -1)), _resources, _units, _world)
		"repair_building":
			if _buildings != null:
				_buildings.toggle_repair(int(data.get("building_id", -1)))
		"rally_point":
			if _buildings != null and _world != null:
				var r_dest: Vector2 = data.get("dest", Vector2.ZERO)
				_buildings.set_rally_point(int(data.get("building_id", -1)), r_dest, _world)
				if _effects != null:
					_effects.spawn_command_ring(r_dest, false)
		"engineer_action":
			if _units != null and _buildings != null:
				var eng_id: int = int(data.get("unit_id", -1))
				var b_id: int = int(data.get("building_id", -1))
				var sab: bool = bool(data.get("sabotage", false))
				var outcome: String = _units.try_engineer_action_detailed(eng_id, b_id, _buildings, sab)
				if not outcome.is_empty() and _effects != null:
					var tb: Dictionary = _buildings.get_building(b_id)
					if not tb.is_empty():
						_effects.spawn_command_ring(tb["pos"], outcome == "sabotage")
		"deploy_mcv":
			if _units != null and _buildings != null and _world != null:
				_units.deploy_mcv(int(data.get("unit_id", -1)), _buildings, _world)
		"pack_hq":
			if _units != null and _buildings != null and _world != null:
				_buildings.pack_hq_to_mcv(int(data.get("building_id", -1)), _units, _world)
		"toggle_gate":
			if _buildings != null:
				_buildings.toggle_gate(int(data.get("building_id", -1)))
		"rotate_gate":
			if _buildings != null:
				_buildings.rotate_gate(int(data.get("building_id", -1)))
		"garrison":
			if _units != null and _buildings != null:
				_buildings.garrison_unit(int(data.get("building_id", -1)), int(data.get("unit_id", -1)), _units)
		"ungarrison":
			if _units != null and _buildings != null and _world != null:
				_buildings.ungarrison_all(int(data.get("building_id", -1)), _units, _world)
		"repair_bridge":
			if _units != null and _world != null:
				var cell_v: Vector2i = data.get("cell", Vector2i.ZERO)
				_units.issue_engineer_repair_bridge_order(int(data.get("unit_id", -1)), cell_v, _world)
		"load_transport":
			if _units != null:
				_units.load_transport(int(data.get("transport_id", -1)), int(data.get("passenger_id", -1)), _world)
		"unload_transport":
			if _units != null and _world != null:
				_units.unload_transport(int(data.get("transport_id", -1)), _world)
		"harvest_patch":
			if _resources != null and _units != null and _world != null:
				var h_cell: Vector2i = data.get("cell", Vector2i(-1, -1))
				for h_uid in _to_int_array(data.get("unit_ids", [])):
					_resources.command_harvest_cell(h_uid, h_cell, _world, _units)
				if _effects != null and h_cell.x >= 0:
					_effects.spawn_command_ring(Vector2(float(h_cell.x), float(h_cell.y)), false)
		"force_dump":
			if _resources != null and _buildings != null and _world != null and _units != null:
				var ref_id: int = int(data.get("building_id", -1))
				for d_uid in _to_int_array(data.get("unit_ids", [])):
					_resources.command_force_dump(d_uid, _buildings, _world, _units, ref_id)
				if _effects != null and ref_id > 0:
					var rb: Dictionary = _buildings.get_building(ref_id)
					if not rb.is_empty():
						_effects.spawn_command_ring(rb["pos"], false)


func _to_int_array(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		for item in raw:
			out.append(int(item))
	return out
