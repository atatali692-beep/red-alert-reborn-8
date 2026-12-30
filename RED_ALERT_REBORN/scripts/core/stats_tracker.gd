class_name StatsTracker
extends Node
## Tracks per-faction RTS match statistics for live HUD and post-match summary screens.

var match_time_sec: float = 0.0
var _stats: Dictionary = {}


func reset(player_f: String = "aegis_alliance", enemy_f: String = "iron_pact") -> void:
	match_time_sec = 0.0
	_stats.clear()
	_ensure_faction(player_f)
	_ensure_faction(enemy_f)


func step(dt: float) -> void:
	match_time_sec += maxf(0.0, dt)


func record_unit_trained(faction_id: String, count: int = 1) -> void:
	var s: Dictionary = _ensure_faction(faction_id)
	s["units_trained"] = int(s["units_trained"]) + count


func record_unit_lost(faction_id: String, attacker_faction: String = "") -> void:
	var s: Dictionary = _ensure_faction(faction_id)
	s["units_lost"] = int(s["units_lost"]) + 1
	if not attacker_faction.is_empty() and attacker_faction != faction_id:
		var a: Dictionary = _ensure_faction(attacker_faction)
		a["enemies_killed"] = int(a["enemies_killed"]) + 1


func record_building_built(faction_id: String) -> void:
	var s: Dictionary = _ensure_faction(faction_id)
	s["buildings_built"] = int(s["buildings_built"]) + 1


func record_building_lost(faction_id: String, attacker_faction: String = "") -> void:
	var s: Dictionary = _ensure_faction(faction_id)
	s["buildings_lost"] = int(s["buildings_lost"]) + 1
	if not attacker_faction.is_empty() and attacker_faction != faction_id:
		var a: Dictionary = _ensure_faction(attacker_faction)
		a["buildings_destroyed"] = int(a["buildings_destroyed"]) + 1


func record_credits_earned(faction_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var s: Dictionary = _ensure_faction(faction_id)
	s["credits_earned"] = int(s["credits_earned"]) + amount


func record_credits_spent(faction_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var s: Dictionary = _ensure_faction(faction_id)
	s["credits_spent"] = int(s["credits_spent"]) + amount


func record_capture(faction_id: String) -> void:
	var s: Dictionary = _ensure_faction(faction_id)
	s["captures"] = int(s["captures"]) + 1


func get_stats(faction_id: String) -> Dictionary:
	return _ensure_faction(faction_id).duplicate()


func get_formatted_duration() -> String:
	var total: int = int(floor(match_time_sec))
	var mins: int = int(floor(float(total) / 60.0))
	var secs: int = total % 60
	return "%02d:%02d" % [mins, secs]


func get_summary_text(player_f: String, enemy_f: String) -> String:
	var p: Dictionary = _ensure_faction(player_f)
	var e: Dictionary = _ensure_faction(enemy_f)
	return (
		"Time: %s  |  Captures: %d\n"
		+ "Kills: %d  |  Losses: %d  |  Trained: %d\n"
		+ "Built: %d  |  Lost: %d  |  Earned: $%d\n"
		+ "Enemy Trained: %d  |  Enemy Losses: %d"
	) % [
		get_formatted_duration(),
		int(p["captures"]),
		int(p["enemies_killed"]),
		int(p["units_lost"]),
		int(p["units_trained"]),
		int(p["buildings_built"]),
		int(p["buildings_lost"]),
		int(p["credits_earned"]),
		int(e["units_trained"]),
		int(e["units_lost"]),
	]


func to_dict() -> Dictionary:
	return {
		"match_time_sec": match_time_sec,
		"factions": _stats.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	match_time_sec = float(data.get("match_time_sec", 0.0))
	var raw_f: Variant = data.get("factions", {})
	if typeof(raw_f) == TYPE_DICTIONARY:
		_stats = (raw_f as Dictionary).duplicate(true)


func _ensure_faction(faction_id: String) -> Dictionary:
	if not _stats.has(faction_id):
		_stats[faction_id] = {
			"units_trained": 0,
			"units_lost": 0,
			"enemies_killed": 0,
			"buildings_built": 0,
			"buildings_lost": 0,
			"buildings_destroyed": 0,
			"credits_earned": 0,
			"credits_spent": 0,
			"captures": 0,
		}
	return _stats[faction_id]
