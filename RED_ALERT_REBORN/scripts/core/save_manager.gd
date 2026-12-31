class_name SaveManager
extends RefCounted
## Versioned JSON match snapshot serializer/deserializer for Save/Load persistence.
## Stores saves cleanly under user://saves/<slot>.rarsav without risking crashes.

const SAVE_VERSION: int = 1
const SAVE_DIR: String = "user://saves/"
const SETTINGS_PATH: String = "user://settings.cfg"


static func ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


static func get_slot_path(slot: String) -> String:
	var clean: String = slot.strip_edges().to_lower()
	clean = clean.replace("/", "_").replace("\\", "_").replace("..", "")
	if clean.is_empty():
		clean = "quick"
	return SAVE_DIR + clean + ".rarsav"


static func list_saves() -> Array[String]:
	ensure_save_dir()
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".rarsav"):
			out.append(fname.trim_suffix(".rarsav"))
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func delete_save(slot: String) -> bool:
	var path: String = get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


static func format_timestamp(unix_ts: int) -> String:
	if unix_ts <= 0:
		return "Unknown Date"
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	return "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]


static func list_save_metadata() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for slot in list_saves():
		var snap: Dictionary = read_snapshot(slot)
		if snap.is_empty():
			continue
		entries.append({
			"slot": slot,
			"map_id": str(snap.get("map_id", "unknown")),
			"timestamp": int(snap.get("timestamp", 0)),
			"date_label": format_timestamp(int(snap.get("timestamp", 0))),
			"tick_count": int(snap.get("tick_count", 0)),
			"player_faction": str(snap.get("player_faction", "aegis_alliance")),
			"enemy_faction": str(snap.get("enemy_faction", "iron_pact")),
			"credits_player": int(snap.get("credits_player", 0)),
			"ai_difficulty": str(snap.get("ai_difficulty", "normal")),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["timestamp"]) > int(b["timestamp"])
	)
	return entries


static func build_snapshot(
	map_id: String,
	gm: Node,
	sim: SimulationManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	fog: FogManager = null,
	stats: StatsTracker = null
) -> Dictionary:
	var player_f: String = str(gm.get("player_faction")) if gm != null else "aegis_alliance"
	var enemy_f: String = str(gm.get("enemy_faction")) if gm != null else "iron_pact"
	var b_list: Array = []
	var b_idx_by_id: Dictionary = {}
	if buildings != null:
		for b in buildings.get_all_buildings():
			if not bool(b["alive"]):
				continue
			var orig: Vector2i = b["origin"]
			var rally: Vector2 = b["rally_point"]
			b_idx_by_id[int(b["id"])] = b_list.size()
			b_list.append({
				"type_id": str(b["type_id"]),
				"faction": str(b["faction"]),
				"origin": [orig.x, orig.y],
				"hp": float(b["hp"]),
				"repairing": bool(b.get("repairing", false)),
				"gate_open": bool(b.get("gate_open", false)),
				"gate_axis": str(b.get("gate_axis", "x")),
				"garrison_faction": str(b.get("garrison_faction", "")),
				"rally": [rally.x, rally.y],
			})
	var u_list: Array = []
	var u_idx_by_id: Dictionary = {}
	var live_units: Array = []
	if units != null:
		for u in units.get_all_units():
			if not bool(u["alive"]):
				continue
			u_idx_by_id[int(u["id"])] = live_units.size()
			live_units.append(u)
		for u in live_units:
			var pos: Vector2 = u["pos"]
			var u_entry: Dictionary = {
				"type_id": str(u["type_id"]),
				"faction": str(u["faction"]),
				"pos": [pos.x, pos.y],
				"hp": float(u["hp"]),
				"facing": float(u["facing"]),
				"turret_angle": float(u["turret_angle"]),
				"xp": int(u.get("xp", 0)),
				"kills": int(u.get("kills", 0)),
				"veterancy": int(u.get("veterancy", 0)),
				"state": str(u.get("state", "idle")),
				"altitude": float(u.get("altitude", 0.0)),
				"air_state": str(u.get("air_state", "")),
			}
			var garr_bid: int = int(u.get("garrisoned_in", -1))
			if garr_bid >= 0 and b_idx_by_id.has(garr_bid):
				u_entry["garrison_b_idx"] = int(b_idx_by_id[garr_bid])
			var tr_uid: int = int(u.get("inside_transport", -1))
			if tr_uid >= 0 and u_idx_by_id.has(tr_uid):
				u_entry["transport_u_idx"] = int(u_idx_by_id[tr_uid])
			u_list.append(u_entry)
	var fog_hex: String = ""
	if fog != null:
		fog_hex = fog.export_cells_hex()
	var ffa_list: Array = []
	var credits_by_cmd: Dictionary = {}
	if gm != null and gm.has_method("get_commander_ids"):
		var raw_ffa: Variant = gm.get("ffa_commanders")
		if typeof(raw_ffa) == TYPE_ARRAY:
			ffa_list = (raw_ffa as Array).duplicate(true)
		if resources != null:
			for cid in gm.call("get_commander_ids"):
				var cs: String = str(cid)
				credits_by_cmd[cs] = resources.get_credits(cs)

	return {
		"version": SAVE_VERSION,
		"timestamp": int(Time.get_unix_time_from_system()),
		"map_id": map_id,
		"tick_count": sim.tick_count if sim != null else 0,
		"player_faction": player_f,
		"enemy_faction": enemy_f,
		"player_subfaction": str(gm.get("player_subfaction")) if gm != null else "",
		"enemy_subfaction": str(gm.get("enemy_subfaction")) if gm != null else "",
		"player_color_id": str(gm.get("player_color_id")) if gm != null else "blue",
		"enemy_color_id": str(gm.get("enemy_color_id")) if gm != null else "red",
		"ai_difficulty": str(gm.get("ai_difficulty")) if gm != null else "normal",
		"fog_enabled": fog.enabled if fog != null else true,
		"credits_player": resources.get_credits(player_f) if resources != null else 2500,
		"credits_enemy": resources.get_credits(enemy_f) if resources != null else 2500,
		"ffa_commanders": ffa_list,
		"credits_by_commander": credits_by_cmd,
		"world_size": [world.width, world.height] if world != null else [32, 32],
		"buildings": b_list,
		"units": u_list,
		"fog_hex": fog_hex,
		"stats": stats.to_dict() if stats != null else {},
	}


static func save_match(
	slot: String,
	map_id: String,
	gm: Node,
	sim: SimulationManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	fog: FogManager = null,
	stats: StatsTracker = null
) -> bool:
	ensure_save_dir()
	var snap: Dictionary = build_snapshot(
		map_id, gm, sim, world, units, buildings, resources, fog, stats
	)
	var file: FileAccess = FileAccess.open(get_slot_path(slot), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(snap))
	file.close()
	return true


static func read_snapshot(slot: String) -> Dictionary:
	var path: String = get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var snap: Dictionary = parsed
	if int(snap.get("version", 0)) != SAVE_VERSION:
		return {}
	return snap


static func apply_snapshot(
	snap: Dictionary,
	gm: Node,
	sim: SimulationManager,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager,
	resources: ResourceManager,
	production: ProductionManager = null,
	fog: FogManager = null,
	stats: StatsTracker = null
) -> bool:
	if snap.is_empty() or world == null or units == null or buildings == null:
		return false
	if int(snap.get("version", 0)) != SAVE_VERSION:
		return false

	var player_f: String = str(snap.get("player_faction", "aegis_alliance"))
	var enemy_f: String = str(snap.get("enemy_faction", "iron_pact"))
	if gm != null:
		gm.set("player_faction", player_f)
		gm.set("enemy_faction", enemy_f)
		if snap.has("player_subfaction"):
			gm.set("player_subfaction", str(snap["player_subfaction"]))
		if snap.has("enemy_subfaction"):
			gm.set("enemy_subfaction", str(snap["enemy_subfaction"]))
		if snap.has("player_color_id"):
			gm.set("player_color_id", str(snap["player_color_id"]))
		if snap.has("enemy_color_id"):
			gm.set("enemy_color_id", str(snap["enemy_color_id"]))
		if snap.has("ai_difficulty") and gm.has_method("set_ai_difficulty"):
			gm.call("set_ai_difficulty", str(snap["ai_difficulty"]))
		if gm.has_method("set_ffa_commanders"):
			var ffa_raw: Variant = snap.get("ffa_commanders", [])
			if typeof(ffa_raw) == TYPE_ARRAY and not (ffa_raw as Array).is_empty():
				gm.call("set_ffa_commanders", ffa_raw)
			elif gm.has_method("clear_ffa_commanders"):
				gm.call("clear_ffa_commanders")

	units.clear()
	buildings.clear()
	if production != null:
		production.reset()
	if sim != null:
		sim.tick_count = int(snap.get("tick_count", 0))
		if sim.projectiles != null:
			sim.projectiles.clear()
		if sim.effects != null:
			sim.effects.clear()
		if sim.command_bus != null:
			sim.command_bus.reset()

	var b_raw_list: Variant = snap.get("buildings", [])
	var b_arr: Array = b_raw_list if typeof(b_raw_list) == TYPE_ARRAY else []
	var b_id_by_idx: Array[int] = []
	for b_raw in b_arr:
		var bid: int = -1
		if typeof(b_raw) == TYPE_DICTIONARY:
			var bd: Dictionary = b_raw
			var orig_raw: Variant = bd.get("origin", null)
			if typeof(orig_raw) == TYPE_ARRAY and (orig_raw as Array).size() >= 2:
				var orig_arr: Array = orig_raw
				bid = buildings.spawn_building(
					str(bd.get("type_id", "")),
					Vector2i(int(orig_arr[0]), int(orig_arr[1])),
					world,
					str(bd.get("faction", player_f))
				)
				if bid > 0:
					var b: Dictionary = buildings.get_building(bid)
					b["hp"] = clampf(float(bd.get("hp", b["max_hp"])), 1.0, float(b["max_hp"]))
					b["repairing"] = bool(bd.get("repairing", false))
					if bool(bd.get("gate_open", false)):
						buildings.set_gate_open(bid, true)
					if bd.has("gate_axis"):
						buildings.set_gate_axis(bid, str(bd.get("gate_axis", "x")))
					var g_fac: String = str(bd.get("garrison_faction", ""))
					if not g_fac.is_empty():
						b["garrison_faction"] = g_fac
					var rally_raw: Variant = bd.get("rally", null)
					if typeof(rally_raw) == TYPE_ARRAY and (rally_raw as Array).size() >= 2:
						var rally_arr: Array = rally_raw
						b["rally_point"] = Vector2(float(rally_arr[0]), float(rally_arr[1]))
		b_id_by_idx.append(bid)

	var u_raw_list: Variant = snap.get("units", [])
	var u_arr: Array = u_raw_list if typeof(u_raw_list) == TYPE_ARRAY else []
	var u_id_by_idx: Array[int] = []
	for u_raw in u_arr:
		var uid: int = -1
		if typeof(u_raw) == TYPE_DICTIONARY:
			var ud: Dictionary = u_raw
			var pos_raw: Variant = ud.get("pos", null)
			if typeof(pos_raw) == TYPE_ARRAY and (pos_raw as Array).size() >= 2:
				var pos_arr: Array = pos_raw
				var pos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
				var cell := Vector2i(int(round(pos.x)), int(round(pos.y)))
				uid = units.spawn_unit(
					str(ud.get("type_id", "")),
					cell,
					str(ud.get("faction", player_f))
				)
				if uid > 0:
					var u: Dictionary = units.get_unit(uid)
					u["pos"] = pos
					u["prev_pos"] = pos
					u["hp"] = clampf(float(ud.get("hp", u["max_hp"])), 1.0, float(u["max_hp"]))
					u["facing"] = float(ud.get("facing", u["facing"]))
					u["turret_angle"] = float(ud.get("turret_angle", u["turret_angle"]))
					u["xp"] = int(ud.get("xp", 0))
					u["kills"] = int(ud.get("kills", 0))
					u["veterancy"] = int(ud.get("veterancy", 0))
					u["state"] = str(ud.get("state", "idle"))
					if ud.has("altitude"):
						u["altitude"] = float(ud["altitude"])
					if ud.has("air_state"):
						u["air_state"] = str(ud["air_state"])
		u_id_by_idx.append(uid)

	# Second pass: restore garrison & transport passenger links after all entities exist
	for i in range(u_arr.size()):
		var uid: int = u_id_by_idx[i]
		if uid <= 0:
			continue
		var ud: Dictionary = u_arr[i]
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty():
			continue
		if ud.has("garrison_b_idx"):
			var gb_idx: int = int(ud["garrison_b_idx"])
			if gb_idx >= 0 and gb_idx < b_id_by_idx.size():
				var target_bid: int = b_id_by_idx[gb_idx]
				if target_bid > 0:
					var tb: Dictionary = buildings.get_building(target_bid)
					if not tb.is_empty():
						var occ: Array = tb["garrison_occupants"]
						var already_in: bool = false
						for entry in occ:
							if typeof(entry) == TYPE_DICTIONARY and int(entry.get("uid", -1)) == uid:
								already_in = true
								break
						if not already_in:
							occ.append({
								"uid": uid,
								"weapon_id": str(u.get("weapon_id", "")),
								"faction": str(u["faction"]),
							})
						if str(tb.get("garrison_faction", "")).is_empty():
							tb["garrison_faction"] = str(u["faction"])
						u["garrisoned_in"] = target_bid
		if ud.has("transport_u_idx"):
			var tu_idx: int = int(ud["transport_u_idx"])
			if tu_idx >= 0 and tu_idx < u_id_by_idx.size():
				var target_tid: int = u_id_by_idx[tu_idx]
				if target_tid > 0 and target_tid != uid:
					var tr: Dictionary = units.get_unit(target_tid)
					if not tr.is_empty():
						var pass_list: Array = tr["passengers"]
						if not pass_list.has(uid):
							pass_list.append(uid)
						u["inside_transport"] = target_tid

	if resources != null:
		resources.reset(world, 0, player_f, enemy_f)
		var cb_raw: Variant = snap.get("credits_by_commander", {})
		if typeof(cb_raw) == TYPE_DICTIONARY and not (cb_raw as Dictionary).is_empty():
			var cbm: Dictionary = cb_raw
			for ck in cbm.keys():
				var cks: String = str(ck)
				if cks != player_f and cks != enemy_f:
					resources.add_credits(cks, int(cbm[ck]))
			resources.add_credits(player_f, int(cbm.get(player_f, snap.get("credits_player", 2500))))
			resources.add_credits(enemy_f, int(cbm.get(enemy_f, snap.get("credits_enemy", 2500))))
		else:
			resources.add_credits(player_f, int(snap.get("credits_player", 2500)))
			resources.add_credits(enemy_f, int(snap.get("credits_enemy", 2500)))

	if fog != null:
		fog.set_enabled(bool(snap.get("fog_enabled", true)))
		var hex: String = str(snap.get("fog_hex", ""))
		if not hex.is_empty():
			fog.import_cells_hex(hex)

	if stats != null and typeof(snap.get("stats", null)) == TYPE_DICTIONARY:
		stats.from_dict(snap["stats"])

	return true
