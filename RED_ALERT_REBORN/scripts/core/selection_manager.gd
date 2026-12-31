class_name SelectionManager
extends Node
## Handles single-tap selection, box marquee multi-selection, double-tap same-type
## selection, and contextual Move / Attack-Move / Attack / Guard / Stop orders.

signal selection_changed(selected_count: int)

var units: UnitManager
var buildings: BuildingManager
var world: WorldManager
var effects: EffectManager
var resources: ResourceManager
var production: ProductionManager
var fog: FogManager = null
var command_bus: CommandBus = null

var marquee_active: bool = false
var marquee_start_screen: Vector2 = Vector2.ZERO
var marquee_end_screen: Vector2 = Vector2.ZERO
var attack_move_armed: bool = false
var force_fire_armed: bool = false
var rally_point_armed: bool = false
var repair_mode_armed: bool = false
var queue_mode: bool = false
var group_assign_mode: bool = false
var placement_active: bool = false
var placement_tab: String = "building"
var placement_type_id: String = ""
var placement_cell: Vector2i = Vector2i(10, 20)
var placement_footprint: Vector2i = Vector2i(2, 2)
var placement_valid: bool = false
var placement_gate_axis: String = "x"
var placement_drag_active: bool = false
var placement_drag_start: Vector2i = Vector2i.ZERO
var placement_drag_cells: Array[Vector2i] = []

var _control_groups: Dictionary = {
	1: [],
	2: [],
	3: [],
	4: [],
	5: [],
}


func set_fog(p_fog: FogManager) -> void:
	fog = p_fog


func set_command_bus(p_bus: CommandBus) -> void:
	command_bus = p_bus


func set_economy(p_resources: ResourceManager, p_production: ProductionManager) -> void:
	resources = p_resources
	production = p_production


func setup(
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_world: WorldManager,
	p_effects: EffectManager
) -> void:
	units = p_units
	buildings = p_buildings
	world = p_world
	effects = p_effects


func handle_tap(world_iso_pos: Vector2, is_double_tap: bool, camera: Camera2D) -> void:
	var player_f: String = Services.player_faction(self)
	if placement_active and production != null:
		update_placement_hover(world_iso_pos)
		var bid: int = production.place_ready_building(
			player_f, placement_cell, world, buildings, units, placement_tab
		)
		if bid > 0:
			var placed_b: Dictionary = buildings.get_building(bid)
			if bool(placed_b.get("is_gate", false)):
				buildings.set_gate_axis(bid, placement_gate_axis)
			placement_active = false
			placement_drag_active = false
			placement_drag_cells.clear()
			placement_tab = "building"
			placement_type_id = ""
			if not placed_b.is_empty():
				effects.spawn_command_ring(placed_b["pos"], false)
		else:
			effects.spawn_command_ring(
				Vector2(float(placement_cell.x), float(placement_cell.y)), true
			)
		return

	var selected_ids: Array[int] = units.get_selected_ids()
	var has_unit_sel: bool = not selected_ids.is_empty()
	var pick_friendly_u: bool = (not has_unit_sel) or is_double_tap
	var hit_unit: Dictionary = _pick_unit(world_iso_pos, has_unit_sel, pick_friendly_u)
	var hit_building: Dictionary = _pick_building(world_iso_pos, has_unit_sel)
	var q_order: bool = queue_mode or Input.is_key_pressed(KEY_SHIFT)

	if repair_mode_armed:
		if not hit_building.is_empty() and str(hit_building["faction"]) == player_f:
			var r_bid: int = int(hit_building["id"])
			var needs_fix: bool = float(hit_building["hp"]) < float(hit_building["max_hp"]) - 0.5
			if needs_fix:
				if command_bus != null:
					command_bus.enqueue("repair_building", player_f, {"building_id": r_bid})
				else:
					buildings.toggle_repair(r_bid)
				effects.spawn_command_ring(hit_building["pos"], false)
			else:
				effects.spawn_command_ring(hit_building["pos"], true)
		else:
			repair_mode_armed = false
		return

	if rally_point_armed:
		rally_point_armed = false
		var sel_b_arm: Dictionary = buildings.get_selected_building()
		if not sel_b_arm.is_empty() and str(sel_b_arm["faction"]) == player_f and not str(sel_b_arm["produces"]).is_empty():
			var r_arm_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
			r_arm_dest = Vector2(
				clampf(r_arm_dest.x, 0.5, float(world.width) - 1.5),
				clampf(r_arm_dest.y, 0.5, float(world.height) - 1.5)
			)
			if command_bus != null:
				command_bus.enqueue("rally_point", player_f, {"building_id": int(sel_b_arm["id"]), "dest": r_arm_dest})
			else:
				buildings.set_rally_point(int(sel_b_arm["id"]), r_arm_dest, world)
				effects.spawn_command_ring(r_arm_dest, false)
			return

	if force_fire_armed and not selected_ids.is_empty():
		force_fire_armed = false
		var ff_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
		ff_dest = Vector2(
			clampf(ff_dest.x, 0.5, float(world.width) - 1.5),
			clampf(ff_dest.y, 0.5, float(world.height) - 1.5)
		)
		if command_bus != null:
			command_bus.enqueue("force_fire", player_f, {"unit_ids": selected_ids, "pos": ff_dest})
		else:
			for uid_ff in selected_ids:
				units.issue_force_fire_order(uid_ff, ff_dest)
			effects.spawn_command_ring(ff_dest, true)
		return
	if attack_move_armed and not selected_ids.is_empty():
		# Contextual Attack-Move command if armed
		attack_move_armed = false
		var grid_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
		if command_bus != null:
			command_bus.enqueue("attack_move", player_f, {"unit_ids": selected_ids, "dest": grid_dest, "queue": q_order})
		else:
			units.issue_group_move(selected_ids, grid_dest, world, true, q_order)
			effects.spawn_command_ring(grid_dest, true)
	elif not hit_unit.is_empty() and str(hit_unit["faction"]) == player_f:
		# Tap friendly transport with eligible passenger(s) selected in reach -> embark
		var hit_tid: int = int(hit_unit["id"])
		if not is_double_tap and bool(hit_unit.get("is_transport", false)) and not selected_ids.is_empty() and not selected_ids.has(hit_tid):
			var load_ids: Array[int] = _collect_loadable_for_transport(selected_ids, hit_unit)
			if not load_ids.is_empty():
				for pid in load_ids:
					if command_bus != null:
						command_bus.enqueue("load_transport", player_f, {"transport_id": hit_tid, "passenger_id": pid})
					else:
						units.load_transport(hit_tid, pid, world)
				effects.spawn_command_ring(hit_unit["pos"], false)
				selection_changed.emit(units.get_selected_ids().size())
				return
		if is_double_tap and bool(hit_unit.get("is_mcv", false)):
			units.clear_selection()
			buildings.clear_selection()
			units.set_unit_selected(hit_tid, true)
			var dep_res: int = command_deploy_mcv()
			effects.spawn_command_ring(hit_unit["pos"], dep_res < 0)
			rally_point_armed = false
			selection_changed.emit(units.get_selected_ids().size())
			return
		if has_unit_sel and not is_double_tap:
			var mv_u_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
			mv_u_dest = Vector2(
				clampf(mv_u_dest.x, 0.5, float(world.width) - 1.5),
				clampf(mv_u_dest.y, 0.5, float(world.height) - 1.5)
			)
			if command_bus != null:
				command_bus.enqueue("move", player_f, {"unit_ids": selected_ids, "dest": mv_u_dest, "queue": q_order})
			else:
				units.issue_group_move(selected_ids, mv_u_dest, world, false, q_order)
				effects.spawn_command_ring(mv_u_dest, false)
			return
		# Tap friendly unit -> select (or double-tap to select all visible same type)
		if not is_double_tap and not Input.is_key_pressed(KEY_SHIFT):
			units.clear_selection()
			buildings.clear_selection()
		elif is_double_tap:
			units.clear_selection()
			buildings.clear_selection()
		if is_double_tap:
			_select_visible_same_type(str(hit_unit["type_id"]), camera)
		else:
			units.set_unit_selected(hit_tid, true)
		rally_point_armed = false
		selection_changed.emit(units.get_selected_ids().size())
	elif not hit_unit.is_empty() and _is_hostile(player_f, str(hit_unit["faction"])):
		# Tap enemy unit -> attack order if units selected
		if not selected_ids.is_empty():
			if command_bus != null:
				command_bus.enqueue("attack", player_f, {"unit_ids": selected_ids, "target_kind": "unit", "target_id": int(hit_unit["id"]), "pos": hit_unit["pos"]})
			else:
				for uid in selected_ids:
					units.issue_attack_order(uid, "unit", int(hit_unit["id"]))
				effects.spawn_command_ring(hit_unit["pos"], true)
	elif not hit_building.is_empty() and str(hit_building["faction"]) != player_f:
		if selected_ids.is_empty():
			var sel_b_en: Dictionary = buildings.get_selected_building() if buildings != null else {}
			if (
				not is_double_tap
				and not sel_b_en.is_empty()
				and str(sel_b_en["faction"]) == player_f
				and not str(sel_b_en.get("produces", "")).is_empty()
			):
				var r_en_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
				r_en_dest = Vector2(
					clampf(r_en_dest.x, 0.5, float(world.width) - 1.5),
					clampf(r_en_dest.y, 0.5, float(world.height) - 1.5)
				)
				if command_bus != null:
					command_bus.enqueue("rally_point", player_f, {"building_id": int(sel_b_en["id"]), "dest": r_en_dest})
				else:
					buildings.set_rally_point(int(sel_b_en["id"]), r_en_dest, world)
					effects.spawn_command_ring(r_en_dest, false)
				return
		# Engineer capture if selected engineer is in range; garrison empty/friendly neutral building if infantry selected; else attack
		var eng_id: int = _find_selected_engineer(selected_ids)
		var b_occ: Array = hit_building.get("garrison_occupants", [])
		var b_gfac: String = str(hit_building.get("garrison_faction", ""))
		var can_garr_neutral: bool = (
			bool(hit_building.get("garrisonable", false))
			and str(hit_building["faction"]) == "neutral"
			and (b_occ.is_empty() or b_gfac == player_f)
			and b_occ.size() < int(hit_building.get("garrison_capacity", 0))
		)
		var garr_uids: Array[int] = _collect_selected_infantry_in_garrison_reach(selected_ids, hit_building) if can_garr_neutral else []
		if eng_id > 0 and _is_engineer_in_reach(eng_id, hit_building):
			if command_bus != null:
				command_bus.enqueue("engineer_action", player_f, {"unit_id": eng_id, "building_id": int(hit_building["id"])})
			else:
				units.try_engineer_action(eng_id, int(hit_building["id"]), buildings)
				effects.spawn_command_ring(hit_building["pos"], false)
		elif not garr_uids.is_empty():
			var slots_left: int = int(hit_building.get("garrison_capacity", 0)) - b_occ.size()
			for gid in garr_uids:
				if slots_left <= 0:
					break
				if command_bus != null:
					command_bus.enqueue("garrison", player_f, {"building_id": int(hit_building["id"]), "unit_id": gid})
				else:
					buildings.garrison_unit(int(hit_building["id"]), gid, units)
				slots_left -= 1
			effects.spawn_command_ring(hit_building["pos"], false)
		elif not selected_ids.is_empty():
			if command_bus != null:
				command_bus.enqueue("attack", player_f, {"unit_ids": selected_ids, "target_kind": "building", "target_id": int(hit_building["id"]), "pos": hit_building["pos"]})
			else:
				for uid in selected_ids:
					units.issue_attack_order(uid, "building", int(hit_building["id"]))
				effects.spawn_command_ring(hit_building["pos"], true)
	elif not hit_building.is_empty() and str(hit_building["faction"]) == player_f:
		# Tap friendly damaged building with selected engineer -> instant repair; friendly garrisonable with infantry -> garrison
		var eng_f_id: int = _find_selected_engineer(selected_ids)
		var f_occ: Array = hit_building.get("garrison_occupants", [])
		var can_garr_friendly: bool = (
			bool(hit_building.get("garrisonable", false))
			and (f_occ.is_empty() or str(hit_building.get("garrison_faction", "")) == player_f)
			and f_occ.size() < int(hit_building.get("garrison_capacity", 0))
		)
		var garr_f_uids: Array[int] = _collect_selected_infantry_in_garrison_reach(selected_ids, hit_building) if can_garr_friendly else []
		if eng_f_id > 0 and float(hit_building["hp"]) < float(hit_building["max_hp"]) - 1.0 and _is_engineer_in_reach(eng_f_id, hit_building):
			if command_bus != null:
				command_bus.enqueue("engineer_action", player_f, {"unit_id": eng_f_id, "building_id": int(hit_building["id"])})
			else:
				units.try_engineer_action(eng_f_id, int(hit_building["id"]), buildings)
				effects.spawn_command_ring(hit_building["pos"], false)
		elif not garr_f_uids.is_empty():
			var f_slots: int = int(hit_building.get("garrison_capacity", 0)) - f_occ.size()
			for gid in garr_f_uids:
				if f_slots <= 0:
					break
				if command_bus != null:
					command_bus.enqueue("garrison", player_f, {"building_id": int(hit_building["id"]), "unit_id": gid})
				else:
					buildings.garrison_unit(int(hit_building["id"]), gid, units)
				f_slots -= 1
			effects.spawn_command_ring(hit_building["pos"], false)
		elif bool(hit_building.get("is_refinery", false)) and resources != null and not _collect_selected_harvesters(selected_ids, true).is_empty():
			var harv_dump_ids: Array[int] = _collect_selected_harvesters(selected_ids, true)
			if command_bus != null:
				command_bus.enqueue("force_dump", player_f, {"unit_ids": harv_dump_ids, "building_id": int(hit_building["id"])})
			else:
				for hid in harv_dump_ids:
					resources.command_force_dump(hid, buildings, world, units, int(hit_building["id"]))
				effects.spawn_command_ring(hit_building["pos"], false)
		else:
			if has_unit_sel and not is_double_tap:
				# Smart Tap: single tap over an idle friendly building while units are selected moves them there
				var mv_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
				mv_dest = Vector2(
					clampf(mv_dest.x, 0.5, float(world.width) - 1.5),
					clampf(mv_dest.y, 0.5, float(world.height) - 1.5)
				)
				if command_bus != null:
					command_bus.enqueue("move", player_f, {"unit_ids": selected_ids, "dest": mv_dest, "queue": q_order})
				else:
					units.issue_group_move(selected_ids, mv_dest, world, false, q_order)
					effects.spawn_command_ring(mv_dest, false)
				return
			# Tap friendly building (no units selected, or double-tap) -> select building with confirmation ring
			units.clear_selection()
			buildings.clear_selection()
			hit_building["selected"] = true
			rally_point_armed = false
			effects.spawn_command_ring(hit_building["pos"], false)
			selection_changed.emit(0)
	elif not selected_ids.is_empty():
		# Tap ore cell with harvester(s) -> harvest_patch; otherwise normal move order
		var dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
		dest = Vector2(
			clampf(dest.x, 0.5, float(world.width) - 1.5),
			clampf(dest.y, 0.5, float(world.height) - 1.5)
		)
		var tap_cell := Vector2i(int(round(dest.x)), int(round(dest.y)))
		var eng_br_id: int = _find_selected_engineer(selected_ids)
		if eng_br_id > 0 and _is_collapsed_bridge_cell(tap_cell):
			if command_bus != null:
				command_bus.enqueue("repair_bridge", player_f, {"unit_id": eng_br_id, "cell": tap_cell})
			else:
				units.issue_engineer_repair_bridge_order(eng_br_id, tap_cell, world)
			effects.spawn_command_ring(Vector2(float(tap_cell.x), float(tap_cell.y)), false)
			return
		var tap_is_ore: bool = (
			world.in_bounds_v(tap_cell)
			and world.get_terrain(tap_cell.x, tap_cell.y) == WorldManager.TerrainType.ORE
			and world.get_ore_amount(tap_cell.x, tap_cell.y) > 0
			and resources != null
		)
		var harv_ids: Array[int] = _collect_selected_harvesters(selected_ids, false) if tap_is_ore else []
		if not harv_ids.is_empty():
			if command_bus != null:
				command_bus.enqueue("harvest_patch", player_f, {"unit_ids": harv_ids, "cell": tap_cell})
			else:
				for hid in harv_ids:
					resources.command_harvest_cell(hid, tap_cell, world, units)
				effects.spawn_command_ring(Vector2(float(tap_cell.x), float(tap_cell.y)), false)
			var other_ids: Array[int] = []
			for uid in selected_ids:
				if not harv_ids.has(uid):
					other_ids.append(uid)
			if not other_ids.is_empty():
				if command_bus != null:
					command_bus.enqueue("move", player_f, {"unit_ids": other_ids, "dest": dest, "queue": q_order})
				else:
					units.issue_group_move(other_ids, dest, world, false, q_order)
					effects.spawn_command_ring(dest, false)
		elif command_bus != null:
			command_bus.enqueue("move", player_f, {"unit_ids": selected_ids, "dest": dest, "queue": q_order})
		else:
			units.issue_group_move(selected_ids, dest, world, false, q_order)
			effects.spawn_command_ring(dest, false)
	else:
		var sel_b_cur: Dictionary = buildings.get_selected_building() if buildings != null else {}
		if (
			not is_double_tap
			and not sel_b_cur.is_empty()
			and str(sel_b_cur["faction"]) == player_f
			and not str(sel_b_cur.get("produces", "")).is_empty()
		):
			var r_dest: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
			r_dest = Vector2(
				clampf(r_dest.x, 0.5, float(world.width) - 1.5),
				clampf(r_dest.y, 0.5, float(world.height) - 1.5)
			)
			if command_bus != null:
				command_bus.enqueue("rally_point", player_f, {"building_id": int(sel_b_cur["id"]), "dest": r_dest})
			else:
				buildings.set_rally_point(int(sel_b_cur["id"]), r_dest, world)
				effects.spawn_command_ring(r_dest, false)
			return
		units.clear_selection()
		buildings.clear_selection()
		rally_point_armed = false
		selection_changed.emit(0)


func finish_marquee(viewport: Viewport, _camera: Camera2D) -> void:
	marquee_active = false
	var rect := Rect2(marquee_start_screen, marquee_end_screen - marquee_start_screen).abs()
	if rect.size.x < 18.0 and rect.size.y < 18.0:
		return
	units.clear_selection()
	buildings.clear_selection()
	var xform: Transform2D = viewport.get_canvas_transform()
	var player_f: String = Services.player_faction(self)
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		var alt_px: float = float(u.get("altitude", 0.0)) * IsometricRenderer.AIR_ALTITUDE_PX
		var iso_pos: Vector2 = world.grid_to_iso(u["pos"]) + Vector2(0.0, -alt_px)
		var screen_pos: Vector2 = xform * iso_pos
		if rect.has_point(screen_pos):
			u["selected"] = true
	selection_changed.emit(units.get_selected_ids().size())


func clear_selection() -> void:
	attack_move_armed = false
	force_fire_armed = false
	rally_point_armed = false
	repair_mode_armed = false
	if units != null:
		units.clear_selection()
	if buildings != null:
		buildings.clear_selection()
	selection_changed.emit(0)


func command_stop() -> void:
	attack_move_armed = false
	force_fire_armed = false
	rally_point_armed = false
	var ids: Array[int] = units.get_selected_ids()
	if ids.is_empty():
		return
	if command_bus != null:
		command_bus.enqueue("stop", Services.player_faction(self), {"unit_ids": ids})
		return
	for uid in ids:
		units.issue_stop_order(uid)


func command_guard() -> void:
	attack_move_armed = false
	force_fire_armed = false
	rally_point_armed = false
	var ids: Array[int] = units.get_selected_ids()
	if ids.is_empty():
		return
	if command_bus != null:
		command_bus.enqueue("guard", Services.player_faction(self), {"unit_ids": ids})
		return
	for uid in ids:
		units.issue_guard_order(uid)


func command_scatter() -> void:
	attack_move_armed = false
	force_fire_armed = false
	rally_point_armed = false
	var ids: Array[int] = units.get_selected_ids()
	if ids.is_empty():
		return
	if command_bus != null:
		command_bus.enqueue("scatter", Services.player_faction(self), {"unit_ids": ids})
		return
	units.issue_scatter_order(ids, world)
	var center := Vector2.ZERO
	var count: int = 0
	for uid in ids:
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"]:
			center += Vector2(u["pos"])
			count += 1
	if count > 0:
		effects.spawn_command_ring(center / float(count), false)


func arm_attack_move() -> void:
	if units.get_selected_ids().is_empty():
		return
	force_fire_armed = false
	rally_point_armed = false
	repair_mode_armed = false
	attack_move_armed = not attack_move_armed


func arm_force_fire() -> void:
	if units.get_selected_ids().is_empty():
		return
	attack_move_armed = false
	rally_point_armed = false
	repair_mode_armed = false
	force_fire_armed = not force_fire_armed


func arm_repair_mode() -> bool:
	attack_move_armed = false
	force_fire_armed = false
	rally_point_armed = false
	placement_active = false
	placement_drag_active = false
	placement_drag_cells.clear()
	repair_mode_armed = not repair_mode_armed
	return repair_mode_armed


func arm_rally_point() -> bool:
	if buildings == null:
		return false
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty() or str(sel_b["faction"]) != Services.player_faction(self) or str(sel_b["produces"]).is_empty():
		rally_point_armed = false
		return false
	attack_move_armed = false
	force_fire_armed = false
	repair_mode_armed = false
	placement_active = false
	rally_point_armed = not rally_point_armed
	return rally_point_armed


func toggle_queue_mode() -> bool:
	queue_mode = not queue_mode
	return queue_mode


func toggle_group_assign_mode() -> bool:
	group_assign_mode = not group_assign_mode
	return group_assign_mode


func arm_building_placement(type_id: String, tab: String = "building") -> bool:
	var reg: Node = Services.data_registry(self)
	if reg == null or type_id.is_empty():
		return false
	var def: Dictionary = reg.call("get_building", type_id)
	if def.is_empty():
		return false
	var fp_arr: Array = def.get("footprint", [2, 2])
	placement_active = true
	placement_tab = tab
	placement_type_id = type_id
	placement_footprint = Vector2i(int(fp_arr[0]), int(fp_arr[1]))
	attack_move_armed = false
	force_fire_armed = false
	rally_point_armed = false
	repair_mode_armed = false
	placement_drag_active = false
	placement_drag_cells.clear()
	placement_valid = buildings.can_place_structure_def(
		placement_cell, def, Services.player_faction(self), world
	)
	return true


func cancel_placement() -> void:
	placement_active = false
	placement_tab = "building"
	placement_type_id = ""
	placement_valid = false
	placement_drag_active = false
	placement_drag_cells.clear()
	rally_point_armed = false
	repair_mode_armed = false


func is_wall_placement_active() -> bool:
	if not placement_active or placement_type_id.is_empty():
		return false
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return false
	var def: Dictionary = reg.call("get_building", placement_type_id)
	return bool(def.get("is_wall", false))


func is_gate_placement_active() -> bool:
	if not placement_active or placement_type_id.is_empty():
		return false
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return false
	var def: Dictionary = reg.call("get_building", placement_type_id)
	return bool(def.get("is_gate", false))


func rotate_placement_gate() -> String:
	placement_gate_axis = "y" if placement_gate_axis == "x" else "x"
	return placement_gate_axis


func start_placement_drag(world_iso_pos: Vector2) -> void:
	if not is_wall_placement_active() or world == null:
		return
	update_placement_hover(world_iso_pos)
	placement_drag_active = true
	placement_drag_start = placement_cell
	placement_drag_cells = [placement_cell]


func update_placement_drag(world_iso_pos: Vector2) -> void:
	if not placement_drag_active or world == null or buildings == null:
		return
	update_placement_hover(world_iso_pos)
	placement_drag_cells = buildings.get_wall_line_cells(placement_drag_start, placement_cell, 24)


func finish_placement_drag(world_iso_pos: Vector2) -> int:
	if not placement_drag_active or world == null or buildings == null:
		return 0
	update_placement_drag(world_iso_pos)
	var cells: Array[Vector2i] = placement_drag_cells.duplicate()
	placement_drag_active = false
	placement_drag_cells.clear()
	if cells.is_empty() or production == null:
		return 0
	var player_f: String = Services.player_faction(self)
	var reg: Node = Services.data_registry(self)
	var def: Dictionary = reg.call("get_building", placement_type_id) if reg != null else {}
	var seg_cost: int = int(def.get("cost", 100))
	var placed: int = 0
	var used_ready: bool = false
	for c in cells:
		if not used_ready:
			var bid: int = production.place_ready_building(
				player_f, c, world, buildings, units, placement_tab
			)
			if bid > 0:
				used_ready = true
				placed += 1
				buildings.start_construction_unfold(bid, 0.85)
		elif buildings.can_place_structure_def(c, def, player_f, world):
			if resources != null and resources.spend_credits(player_f, seg_cost):
				var extra_bid: int = buildings.spawn_building(placement_type_id, c, world, player_f)
				if extra_bid > 0:
					buildings.start_construction_unfold(extra_bid, 0.85)
					placed += 1
	if used_ready:
		placement_active = false
		placement_tab = "building"
		placement_type_id = ""
		var last_c: Vector2i = cells[cells.size() - 1]
		effects.spawn_command_ring(Vector2(float(last_c.x), float(last_c.y)), false)
	return placed


func update_placement_hover(world_iso_pos: Vector2) -> void:
	if not placement_active or world == null:
		return
	var g: Vector2 = world.iso_to_grid_accurate(world_iso_pos)
	var ox: int = clampi(int(round(g.x)) - int(placement_footprint.x * 0.5), 0, world.width - 1)
	var oy: int = clampi(int(round(g.y)) - int(placement_footprint.y * 0.5), 0, world.height - 1)
	placement_cell = Vector2i(ox, oy)
	var reg: Node = Services.data_registry(self)
	var def: Dictionary = reg.call("get_building", placement_type_id) if reg != null else {}
	placement_valid = buildings.can_place_structure_def(
		placement_cell, def, Services.player_faction(self), world
	)


func command_repair_building() -> bool:
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty():
		return false
	var bid: int = int(sel_b["id"])
	if command_bus != null:
		command_bus.enqueue("repair_building", Services.player_faction(self), {"building_id": bid})
		return not bool(sel_b.get("repairing", false))
	return buildings.toggle_repair(bid)


func command_sell_building() -> int:
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty():
		return 0
	var bid: int = int(sel_b["id"])
	if command_bus != null:
		var hp_ratio: float = clampf(float(sel_b["hp"]) / maxf(1.0, float(sel_b["max_hp"])), 0.25, 1.0)
		var est_refund: int = int(round(float(sel_b["cost"]) * BuildingManager.SELL_REFUND_RATIO * hp_ratio))
		command_bus.enqueue("sell_building", Services.player_faction(self), {"building_id": bid})
		return est_refund
	return buildings.sell_building(bid, resources, units, world)


func command_deploy_mcv() -> int:
	if units == null or buildings == null or world == null:
		return -1
	var player_f: String = Services.player_faction(self)
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"] or not bool(u.get("is_mcv", false)):
			continue
		if command_bus != null:
			command_bus.enqueue("deploy_mcv", player_f, {"unit_id": uid})
			return uid
		return units.deploy_mcv(uid, buildings, world)
	return -1


func command_pack_hq() -> int:
	if units == null or buildings == null or world == null:
		return -1
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty() or not bool(sel_b.get("is_hq", false)):
		return -1
	var player_f: String = Services.player_faction(self)
	var bid: int = int(sel_b["id"])
	if str(sel_b["faction"]) != player_f:
		return -1
	if command_bus != null:
		command_bus.enqueue("pack_hq", player_f, {"building_id": bid})
		return bid
	return buildings.pack_hq_to_mcv(bid, units, world)


func command_toggle_gate() -> bool:
	if buildings == null:
		return false
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty() or not bool(sel_b.get("is_gate", false)):
		return false
	var player_f: String = Services.player_faction(self)
	if str(sel_b["faction"]) != player_f:
		return false
	var bid: int = int(sel_b["id"])
	if command_bus != null:
		command_bus.enqueue("toggle_gate", player_f, {"building_id": bid})
		return true
	return buildings.toggle_gate(bid)


func command_rotate_gate() -> bool:
	if buildings == null:
		return false
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty() or not bool(sel_b.get("is_gate", false)):
		return false
	var player_f: String = Services.player_faction(self)
	if str(sel_b["faction"]) != player_f:
		return false
	var bid: int = int(sel_b["id"])
	if command_bus != null:
		command_bus.enqueue("rotate_gate", player_f, {"building_id": bid})
		return true
	return buildings.rotate_gate(bid)


func command_garrison_nearest() -> bool:
	if units == null or buildings == null:
		return false
	var player_f: String = Services.player_faction(self)
	var target_b: Dictionary = _find_garrison_target_for_selected(player_f)
	if target_b.is_empty():
		return false
	var bid: int = int(target_b["id"])
	var garr_ids: Array[int] = _collect_selected_infantry_in_garrison_reach(units.get_selected_ids(), target_b)
	if garr_ids.is_empty():
		return false
	var occ: Array = target_b.get("garrison_occupants", [])
	var slots: int = int(target_b.get("garrison_capacity", 0)) - occ.size()
	for gid in garr_ids:
		if slots <= 0:
			break
		if command_bus != null:
			command_bus.enqueue("garrison", player_f, {"building_id": bid, "unit_id": gid})
		else:
			buildings.garrison_unit(bid, gid, units)
		slots -= 1
	if effects != null:
		effects.spawn_command_ring(target_b["pos"], false)
	selection_changed.emit(units.get_selected_ids().size())
	return true


func command_ungarrison() -> bool:
	if units == null or buildings == null or world == null:
		return false
	var sel_b: Dictionary = buildings.get_selected_building()
	if sel_b.is_empty():
		return false
	var occ: Array = sel_b.get("garrison_occupants", [])
	if occ.is_empty():
		return false
	var player_f: String = Services.player_faction(self)
	var g_fac: String = str(sel_b.get("garrison_faction", ""))
	if str(sel_b["faction"]) != player_f and g_fac != player_f:
		return false
	var bid: int = int(sel_b["id"])
	if command_bus != null:
		command_bus.enqueue("ungarrison", player_f, {"building_id": bid})
		return true
	return buildings.ungarrison_all(bid, units, world) > 0


func command_repair_bridge_nearest() -> bool:
	if units == null or world == null:
		return false
	var info: Dictionary = find_repairable_bridge_for_selected()
	if info.is_empty():
		return false
	var eng_id: int = int(info["unit_id"])
	var cell: Vector2i = info["cell"]
	var player_f: String = Services.player_faction(self)
	if command_bus != null:
		command_bus.enqueue("repair_bridge", player_f, {"unit_id": eng_id, "cell": cell})
		return true
	return units.try_engineer_repair_bridge(eng_id, cell, world)


func command_load_transport_nearest() -> bool:
	if units == null:
		return false
	var info: Dictionary = find_loadable_passenger_for_transport()
	if info.is_empty():
		return false
	var tid: int = int(info["transport_id"])
	var pid: int = int(info["passenger_id"])
	var player_f: String = Services.player_faction(self)
	if command_bus != null:
		command_bus.enqueue("load_transport", player_f, {"transport_id": tid, "passenger_id": pid})
		return true
	return units.load_transport(tid, pid, world)


func command_unload_transport() -> bool:
	if units == null or world == null:
		return false
	var player_f: String = Services.player_faction(self)
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"] or not bool(u.get("is_transport", false)):
			continue
		if (u.get("passengers", []) as Array).is_empty():
			continue
		if command_bus != null:
			command_bus.enqueue("unload_transport", player_f, {"transport_id": uid})
			return true
		return units.unload_transport(uid, world) > 0
	return false


func can_garrison_selected() -> bool:
	if units == null or buildings == null:
		return false
	return not _find_garrison_target_for_selected(Services.player_faction(self)).is_empty()


func find_repairable_bridge_for_selected() -> Dictionary:
	if units == null or world == null:
		return {}
	var eng_id: int = _find_selected_engineer(units.get_selected_ids())
	if eng_id <= 0:
		return {}
	var eng: Dictionary = units.get_unit(eng_id)
	if eng.is_empty() or not eng["alive"]:
		return {}
	var ep: Vector2 = eng["pos"]
	var cx: int = int(round(ep.x))
	var cy: int = int(round(ep.y))
	var best_cell := Vector2i(-1, -1)
	var best_d2: float = 8.0 * 8.0
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			var c := Vector2i(cx + dx, cy + dy)
			if not _is_collapsed_bridge_cell(c):
				continue
			var d2: float = ep.distance_squared_to(Vector2(float(c.x), float(c.y)))
			if d2 <= best_d2:
				best_d2 = d2
				best_cell = c
	if best_cell.x < 0:
		return {}
	return {"unit_id": eng_id, "cell": best_cell}


func find_loadable_passenger_for_transport() -> Dictionary:
	if units == null:
		return {}
	var player_f: String = Services.player_faction(self)
	var tr: Dictionary = {}
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"] and bool(u.get("is_transport", false)):
			tr = u
			break
	if tr.is_empty():
		return {}
	var tid: int = int(tr["id"])
	if int(tr.get("inside_transport", -1)) >= 0 or int(tr.get("garrisoned_in", -1)) >= 0:
		return {}
	var pass_list: Array = tr.get("passengers", [])
	var cap: int = int(tr.get("capacity", 0))
	if cap <= 0 or pass_list.size() >= cap:
		return {}
	if not pass_list.is_empty():
		var first_p: Dictionary = units.get_unit(int(pass_list[0]))
		if not first_p.is_empty() and str(first_p.get("category", "")) == "vehicle":
			return {}
	var is_heli_tr: bool = str(tr.get("air_mode", "")) == "transport_heli"
	if str(tr.get("domain", "ground")) == "air":
		if str(tr.get("air_state", "")) == "returning":
			return {}
		if (tr.get("vel", Vector2.ZERO) as Vector2).length() > 1.5:
			return {}
	var tr_pos: Vector2 = tr["pos"]
	var best_pid: int = -1
	var best_d2: float = 2.6 * 2.6
	for cand in units.get_all_units():
		var cid: int = int(cand["id"])
		if cid == tid or not cand["alive"] or str(cand["faction"]) != player_f:
			continue
		if int(cand.get("inside_transport", -1)) >= 0 or int(cand.get("garrisoned_in", -1)) >= 0:
			continue
		var c_cat: String = str(cand.get("category", ""))
		var ok_cat: bool = (c_cat == "infantry") or (
			is_heli_tr
			and pass_list.is_empty()
			and c_cat == "vehicle"
			and not bool(cand.get("is_mcv", false))
			and not bool(cand.get("is_harvester", false))
			and float(cand.get("radius", 1.0)) <= 0.46
		)
		if not ok_cat:
			continue
		var d2: float = tr_pos.distance_squared_to(cand["pos"])
		if d2 <= best_d2:
			best_d2 = d2
			best_pid = cid
	if best_pid < 0:
		return {}
	return {"transport_id": tid, "passenger_id": best_pid}


func command_force_dump_selected() -> bool:
	if resources == null or units == null or buildings == null or world == null:
		return false
	var selected_ids: Array[int] = units.get_selected_ids()
	var harv_ids: Array[int] = _collect_selected_harvesters(selected_ids, true)
	if harv_ids.is_empty():
		return false
	var player_f: String = Services.player_faction(self)
	if command_bus != null:
		command_bus.enqueue("force_dump", player_f, {"unit_ids": harv_ids, "building_id": -1})
		return true
	var any_ok: bool = false
	for hid in harv_ids:
		if resources.command_force_dump(hid, buildings, world, units, -1):
			any_ok = true
	return any_ok


func assign_control_group(slot: int) -> int:
	if slot < 1 or slot > 5:
		return 0
	var ids: Array[int] = units.get_selected_ids()
	_control_groups[slot] = ids.duplicate()
	group_assign_mode = false
	return ids.size()


func recall_control_group(slot: int, camera: Camera2D = null) -> int:
	if slot < 1 or slot > 5:
		return 0
	var pruned: Array[int] = _prune_control_group(slot)
	if pruned.is_empty():
		return 0
	units.clear_selection()
	buildings.clear_selection()
	var center := Vector2.ZERO
	for uid in pruned:
		units.set_unit_selected(uid, true)
		var u: Dictionary = units.get_unit(uid)
		center += Vector2(u["pos"])
	selection_changed.emit(pruned.size())
	if camera != null and camera is CameraManager:
		(camera as CameraManager).focus_world_iso(world.grid_to_iso(center / float(pruned.size())))
	return pruned.size()


func get_control_group_count(slot: int) -> int:
	if slot < 1 or slot > 5:
		return 0
	return _prune_control_group(slot).size()


func select_all_combat(camera: Camera2D = null) -> int:
	var player_f: String = Services.player_faction(self)
	units.clear_selection()
	buildings.clear_selection()
	var count: int = 0
	var center := Vector2.ZERO
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if bool(u.get("is_harvester", false)):
			continue
		u["selected"] = true
		center += Vector2(u["pos"])
		count += 1
	selection_changed.emit(count)
	if count > 0 and camera != null and camera is CameraManager:
		(camera as CameraManager).focus_world_iso(world.grid_to_iso(center / float(count)))
	return count


func select_idle_harvester(camera: Camera2D = null) -> bool:
	var player_f: String = Services.player_faction(self)
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if not bool(u.get("is_harvester", false)):
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		if resources != null and resources.get_harvester_state(int(u["id"])) != "idle":
			continue
		if str(u.get("state", "idle")) != "idle":
			continue
		units.clear_selection()
		buildings.clear_selection()
		u["selected"] = true
		selection_changed.emit(1)
		if camera != null and camera is CameraManager:
			(camera as CameraManager).focus_world_iso(world.grid_to_iso(u["pos"]))
		return true
	return false


func handle_control_group_button(slot: int, camera: Camera2D = null) -> void:
	if group_assign_mode:
		assign_control_group(slot)
	else:
		recall_control_group(slot, camera)


func filter_selected_by_category(category: String) -> int:
	var kept: int = 0
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if str(u["category"]) == category:
			kept += 1
		else:
			u["selected"] = false
	selection_changed.emit(kept)
	return kept


func _prune_control_group(slot: int) -> Array[int]:
	var alive_ids: Array[int] = []
	var stored: Array = _control_groups.get(slot, [])
	for raw_id in stored:
		var uid: int = int(raw_id)
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"]:
			alive_ids.append(uid)
	_control_groups[slot] = alive_ids
	return alive_ids


func _select_visible_same_type(type_id: String, camera: Camera2D) -> void:
	var vp: Viewport = camera.get_viewport()
	var vp_rect := Rect2(Vector2.ZERO, vp.get_visible_rect().size)
	var xform: Transform2D = vp.get_canvas_transform()
	var player_f: String = Services.player_faction(self)
	for u in units.get_all_units():
		if not u["alive"] or str(u["faction"]) != player_f:
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		if str(u["type_id"]) != type_id:
			continue
		var alt_s: float = float(u.get("altitude", 0.0)) * IsometricRenderer.AIR_ALTITUDE_PX
		var screen_pos: Vector2 = xform * (world.grid_to_iso(u["pos"]) + Vector2(0.0, -alt_s))
		if vp_rect.has_point(screen_pos):
			u["selected"] = true


func _is_hostile(fac_a: String, fac_b: String) -> bool:
	var gm: Node = Services.game_manager(self)
	if gm != null and gm.has_method("are_hostile"):
		return bool(gm.call("are_hostile", fac_a, fac_b))
	return not fac_a.is_empty() and not fac_b.is_empty() and fac_a != "neutral" and fac_b != "neutral" and fac_a != fac_b


func _pick_unit(
	world_iso_pos: Vector2,
	has_selection: bool = false,
	allow_friendly: bool = true
) -> Dictionary:
	var best_u: Dictionary = {}
	var zoom_x: float = 1.0
	var vp: Viewport = get_viewport()
	if vp != null:
		zoom_x = maxf(0.25, vp.get_canvas_transform().get_scale().x)
	# Keep enemies easy to tap; only pick friendly units when requested (or transports for boarding)
	var enemy_r: float = clampf(46.0 / zoom_x, 38.0, 96.0)
	var friend_r: float = clampf(22.0 / zoom_x, 18.0, 36.0) if has_selection else clampf(40.0 / zoom_x, 32.0, 78.0)
	var best_d: float = maxf(enemy_r, friend_r)
	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog != null and fog.enabled
	for u in units.get_all_units():
		if not u["alive"]:
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		var is_own_u: bool = str(u["faction"]) == player_f
		if is_own_u and not allow_friendly and not bool(u.get("is_transport", false)):
			continue
		if units.is_unit_stealthed_from(u, player_f):
			continue
		if use_fog and not is_own_u and not fog.is_visible_world(u["pos"]):
			continue
		var alt_px: float = float(u.get("altitude", 0.0)) * IsometricRenderer.AIR_ALTITUDE_PX
		var u_iso: Vector2 = world.grid_to_iso(u["pos"]) + Vector2(0.0, -14.0 - alt_px)
		var d: float = world_iso_pos.distance_to(u_iso)
		var max_r: float = friend_r if is_own_u else enemy_r
		if d <= max_r and d < best_d:
			best_d = d
			best_u = u
	return best_u


func _pick_building(world_iso_pos: Vector2, has_selection: bool = false) -> Dictionary:
	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog != null and fog.enabled
	var best_b: Dictionary = {}
	var best_depth: float = -999999.0
	var best_dist: float = 999999.0
	for b in buildings.get_all_buildings():
		if not b["alive"]:
			continue
		if use_fog and str(b["faction"]) != player_f and not fog.is_explored_world(b["pos"]):
			continue
		var bp: Vector2 = b["pos"]
		var base_iso: Vector2 = world.grid_to_iso(bp)
		var fp: Vector2i = b["footprint"]
		var is_own: bool = str(b["faction"]) == player_f
		var is_low: bool = bool(b.get("is_wall", false)) or bool(b.get("is_gate", false))
		var scale_f: float = 0.72 if (has_selection and is_own and not repair_mode_armed) else 1.0
		# Ground isometric diamond test
		var rx: float = maxf(34.0, float(fp.x) * 52.0 * scale_f)
		var ry: float = maxf(24.0, float(fp.y) * 28.0 * scale_f)
		var norm_d: float = absf(world_iso_pos.x - base_iso.x) / rx + absf(world_iso_pos.y - base_iso.y) / ry
		# Visual extruded body/roof hit box (fixes missed clicks on tall structures)
		var body_h: float = 34.0 if is_low else maxf(68.0, float(maxi(fp.x, fp.y)) * 46.0)
		var body_w: float = maxf(34.0, float(fp.x) * 44.0) * scale_f
		var body_rect := Rect2(
			base_iso.x - body_w,
			base_iso.y - body_h * scale_f,
			body_w * 2.0,
			body_h * scale_f + 16.0
		)
		var hit_body: bool = body_rect.has_point(world_iso_pos) and (not has_selection or not is_own or repair_mode_armed)
		if norm_d <= 1.0 or hit_body:
			var depth: float = bp.x + bp.y
			var dist: float = world_iso_pos.distance_to(base_iso + Vector2(0.0, -body_h * 0.35))
			if depth > best_depth + 0.01 or (absf(depth - best_depth) <= 0.01 and dist < best_dist):
				best_depth = depth
				best_dist = dist
				best_b = b
	return best_b


func _find_selected_engineer(selected_ids: Array[int]) -> int:
	for uid in selected_ids:
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"] and bool(u.get("is_engineer", false)):
			return uid
	return -1


func _collect_selected_harvesters(selected_ids: Array[int], require_cargo: bool = false) -> Array[int]:
	var out: Array[int] = []
	for uid in selected_ids:
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if not bool(u.get("is_harvester", false)):
			continue
		if require_cargo and (resources == null or resources.get_harvester_cargo(uid) <= 0.1):
			continue
		out.append(uid)
	return out


func _is_engineer_in_reach(eng_id: int, target_b: Dictionary) -> bool:
	var eng: Dictionary = units.get_unit(eng_id)
	if eng.is_empty() or not eng["alive"] or target_b.is_empty():
		return false
	var fp: Vector2i = target_b.get("footprint", Vector2i(2, 2))
	var max_reach: float = float(maxi(fp.x, fp.y)) * 0.75 + 1.5
	return (eng["pos"] as Vector2).distance_to(target_b["pos"]) <= max_reach


func _is_collapsed_bridge_cell(cell: Vector2i) -> bool:
	if world == null or not world.in_bounds_v(cell):
		return false
	if world.get_terrain(cell.x, cell.y) != WorldManager.TerrainType.WATER:
		return false
	var idx: int = cell.y * world.width + cell.x
	return (int(world.cell_flags[idx]) & WorldManager.FLAG_DESTRUCTIBLE_BRIDGE) != 0


func _collect_selected_infantry_in_garrison_reach(selected_ids: Array[int], target_b: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if target_b.is_empty() or not bool(target_b.get("garrisonable", false)):
		return out
	var max_reach: float = float(maxi((target_b["footprint"] as Vector2i).x, 2)) + 1.8
	for uid in selected_ids:
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if str(u["category"]) != "infantry":
			continue
		if int(u.get("garrisoned_in", -1)) >= 0 or int(u.get("inside_transport", -1)) >= 0:
			continue
		if (u["pos"] as Vector2).distance_to(target_b["pos"]) <= max_reach:
			out.append(uid)
	return out


func _find_garrison_target_for_selected(player_f: String) -> Dictionary:
	var sel_ids: Array[int] = units.get_selected_ids()
	if sel_ids.is_empty():
		return {}
	for b in buildings.get_all_buildings():
		if not b["alive"] or not bool(b.get("garrisonable", false)):
			continue
		var b_fac: String = str(b["faction"])
		if b_fac != player_f and b_fac != "neutral":
			continue
		var occ: Array = b.get("garrison_occupants", [])
		if not occ.is_empty() and str(b.get("garrison_faction", "")) != player_f:
			continue
		if occ.size() >= int(b.get("garrison_capacity", 0)):
			continue
		if not _collect_selected_infantry_in_garrison_reach(sel_ids, b).is_empty():
			return b
	return {}


func _collect_loadable_for_transport(selected_ids: Array[int], tr: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var tid: int = int(tr["id"])
	if int(tr.get("inside_transport", -1)) >= 0 or int(tr.get("garrisoned_in", -1)) >= 0:
		return out
	var pass_list: Array = tr.get("passengers", [])
	var cap: int = int(tr.get("capacity", 0))
	if cap <= 0 or pass_list.size() >= cap:
		return out
	if not pass_list.is_empty():
		var first_p: Dictionary = units.get_unit(int(pass_list[0]))
		if not first_p.is_empty() and str(first_p.get("category", "")) == "vehicle":
			return out
	var is_heli_tr: bool = str(tr.get("air_mode", "")) == "transport_heli"
	if str(tr.get("domain", "ground")) == "air":
		if str(tr.get("air_state", "")) == "returning":
			return out
		if (tr.get("vel", Vector2.ZERO) as Vector2).length() > 1.5:
			return out
	var tr_pos: Vector2 = tr["pos"]
	var slots: int = cap - pass_list.size()
	for uid in selected_ids:
		if uid == tid or slots <= 0:
			continue
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		if tr_pos.distance_to(u["pos"]) > 2.6:
			continue
		var c_cat: String = str(u.get("category", ""))
		if c_cat == "infantry":
			out.append(uid)
			slots -= 1
		elif (
			is_heli_tr
			and pass_list.is_empty()
			and out.is_empty()
			and c_cat == "vehicle"
			and not bool(u.get("is_mcv", false))
			and not bool(u.get("is_harvester", false))
			and float(u.get("radius", 1.0)) <= 0.46
		):
			out.append(uid)
			break
	return out
