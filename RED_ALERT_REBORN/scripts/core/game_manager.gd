extends Node
## High-level game state controller, speed multiplier, pause state, skirmish config
## (factions, subfactions/nations, independent team colors, starting credits, fog),
## and configurable simulation tick rate (20 / 30 / 60 Hz).

signal state_changed(new_state: GameState)
signal sim_hz_changed(new_hz: int)
signal speed_changed(new_speed: float)

enum GameState {
	ACTIVE,
	PAUSED,
	VICTORY,
	DEFEAT,
}

const ALLOWED_SIM_HZ: Array[int] = [20, 30, 60]
const ALLOWED_SPEEDS: Array[float] = [1.0, 1.5, 2.0]
const ALLOWED_DIFFICULTIES: Array[String] = ["easy", "normal", "hard"]

var state: GameState = GameState.ACTIVE
var sim_hz: int = 30
var game_speed: float = 1.0
var credits: int = 2500
var starting_credits: int = 2500
var fog_enabled: bool = true
var selected_map_id: String = "frontier_crossing"

var player_faction: String = "aegis_alliance"
var enemy_faction: String = "iron_pact"
var player_subfaction: String = "valeria"
var enemy_subfaction: String = "krasnograd"
var player_color_id: String = "blue"
var enemy_color_id: String = "red"
var ai_difficulty: String = "normal"

# Free-For-All commander entries (2..4 slots, no alliances — everyone vs everyone).
# Empty in legacy 2-player mode (falls back to player_faction / enemy_faction).
var ffa_commanders: Array[Dictionary] = []


func set_state(new_state: GameState) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


func toggle_pause() -> void:
	if state == GameState.VICTORY or state == GameState.DEFEAT:
		return
	if state == GameState.PAUSED:
		set_state(GameState.ACTIVE)
	else:
		set_state(GameState.PAUSED)


func set_sim_hz(new_hz: int) -> void:
	if not ALLOWED_SIM_HZ.has(new_hz):
		return
	if sim_hz == new_hz:
		return
	sim_hz = new_hz
	sim_hz_changed.emit(sim_hz)


func cycle_sim_hz() -> void:
	var idx: int = ALLOWED_SIM_HZ.find(sim_hz)
	var next_idx: int = (idx + 1) % ALLOWED_SIM_HZ.size()
	set_sim_hz(ALLOWED_SIM_HZ[next_idx])


func cycle_speed() -> void:
	var idx: int = ALLOWED_SPEEDS.find(game_speed)
	var next_idx: int = (idx + 1) % ALLOWED_SPEEDS.size()
	game_speed = ALLOWED_SPEEDS[next_idx]
	speed_changed.emit(game_speed)


func set_ai_difficulty(diff: String) -> void:
	var key: String = diff.to_lower()
	if ALLOWED_DIFFICULTIES.has(key):
		ai_difficulty = key


func is_running() -> bool:
	return state == GameState.ACTIVE


func set_ffa_commanders(list: Array) -> void:
	ffa_commanders.clear()
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = raw
		var cid: String = str(d.get("id", "")).strip_edges()
		if cid.is_empty():
			continue
		ffa_commanders.append({
			"id": cid,
			"base_faction": str(d.get("base_faction", "aegis_alliance")),
			"subfaction": str(d.get("subfaction", "valeria")),
			"color_id": str(d.get("color_id", "blue")),
			"is_player": bool(d.get("is_player", false)),
			"ai_difficulty": str(d.get("ai_difficulty", ai_difficulty)),
		})
	var found_player: bool = false
	var found_enemy: bool = false
	for c in ffa_commanders:
		if bool(c["is_player"]) and not found_player:
			player_faction = str(c["id"])
			player_subfaction = str(c["subfaction"])
			player_color_id = str(c["color_id"])
			found_player = true
		elif not bool(c["is_player"]) and not found_enemy:
			enemy_faction = str(c["id"])
			enemy_subfaction = str(c["subfaction"])
			enemy_color_id = str(c["color_id"])
			found_enemy = true


func clear_ffa_commanders() -> void:
	ffa_commanders.clear()


func get_commander_entry(owner_id: String) -> Dictionary:
	for c in ffa_commanders:
		if str(c.get("id", "")) == owner_id:
			return c
	return {}


func get_commander_ids() -> Array[String]:
	var out: Array[String] = []
	if not ffa_commanders.is_empty():
		for c in ffa_commanders:
			out.append(str(c["id"]))
		return out
	out.append(player_faction)
	if enemy_faction != player_faction:
		out.append(enemy_faction)
	return out


func get_ai_commander_ids() -> Array[String]:
	var out: Array[String] = []
	if not ffa_commanders.is_empty():
		for c in ffa_commanders:
			if not bool(c.get("is_player", false)):
				out.append(str(c["id"]))
		return out
	if enemy_faction != player_faction:
		out.append(enemy_faction)
	return out


func get_base_faction(owner_id: String) -> String:
	var entry: Dictionary = get_commander_entry(owner_id)
	if not entry.is_empty():
		return str(entry.get("base_faction", "aegis_alliance"))
	if owner_id == "aegis_alliance" or owner_id == "iron_pact":
		return owner_id
	return "aegis_alliance" if owner_id == player_faction else "iron_pact"


func get_commander_difficulty(owner_id: String) -> String:
	var entry: Dictionary = get_commander_entry(owner_id)
	if not entry.is_empty():
		return str(entry.get("ai_difficulty", ai_difficulty))
	return ai_difficulty


func are_hostile(owner_a: String, owner_b: String) -> bool:
	if owner_a.is_empty() or owner_b.is_empty():
		return false
	if owner_a == "neutral" or owner_b == "neutral":
		return false
	return owner_a != owner_b


func get_subfaction_id_for_faction(faction_id: String) -> String:
	var entry: Dictionary = get_commander_entry(faction_id)
	if not entry.is_empty():
		return str(entry.get("subfaction", ""))
	if faction_id == player_faction:
		return player_subfaction
	return enemy_subfaction


func get_team_color_for_faction(faction_id: String) -> Color:
	if faction_id == "neutral":
		return Color("#EAB308")
	var reg: Node = get_node_or_null("/root/DataRegistry")
	var entry: Dictionary = get_commander_entry(faction_id)
	var cid: String = ""
	if not entry.is_empty():
		cid = str(entry.get("color_id", "blue"))
	else:
		cid = player_color_id if faction_id == player_faction else enemy_color_id
	if reg != null and reg.has_method("get_team_color_hex"):
		var hex: String = str(reg.call("get_team_color_hex", cid))
		if not hex.is_empty():
			return Color(hex)
	return Color("#2563EB") if get_base_faction(faction_id) == "aegis_alliance" else Color("#DC2626")


func get_faction_bonus_value(faction_id: String, bonus_key: String, default_val: float = 1.0) -> float:
	var reg: Node = get_node_or_null("/root/DataRegistry")
	if reg == null or not reg.has_method("get_subfaction"):
		return default_val
	var base_f: String = get_base_faction(faction_id)
	var sub_id: String = get_subfaction_id_for_faction(faction_id)
	var sdef: Dictionary = reg.call("get_subfaction", base_f, sub_id)
	if sdef.is_empty():
		return default_val
	var bonuses: Dictionary = sdef.get("bonuses", {})
	return float(bonuses.get(bonus_key, default_val))


func get_faction_display_name(faction_id: String) -> String:
	var reg: Node = get_node_or_null("/root/DataRegistry")
	if reg != null and reg.has_method("get_subfaction"):
		var base_f: String = get_base_faction(faction_id)
		var sub_id: String = get_subfaction_id_for_faction(faction_id)
		var sdef: Dictionary = reg.call("get_subfaction", base_f, sub_id)
		if not sdef.is_empty():
			return str(sdef.get("name", faction_id))
	return "Aegis Alliance" if get_base_faction(faction_id) == "aegis_alliance" else "Iron Pact"
