extends Node
## Centralized data-driven registry loading JSON definitions for factions, subfactions,
## team colors, units, buildings, weapons, warheads, maps, and missions.

const MAP_CATALOG: Array[Dictionary] = [
	{
		"id": "frontier_crossing",
		"short_name": "Frontier",
		"title": "Frontier Crossing",
		"size_label": "32×32",
		"biome": "Temperate",
		"description": "Classic compact river-bridge skirmish ideal for fast matches.",
		"path": "res://data/maps/frontier_crossing.json",
	},
	{
		"id": "twin_canyons",
		"short_name": "Canyons",
		"title": "Twin Canyons",
		"size_label": "40×40",
		"biome": "Highland",
		"description": "Twin elevated plateaus flanking a contested central valley.",
		"path": "res://data/maps/twin_canyons.json",
	},
	{
		"id": "delta_bastion",
		"short_name": "Delta",
		"title": "Delta Bastion",
		"size_label": "48×48",
		"biome": "Wetlands",
		"description": "Wide fortified delta with rich flank ore fields.",
		"path": "res://data/maps/delta_bastion.json",
	},
	{
		"id": "crescent_delta_128",
		"short_name": "Crescent 128",
		"title": "Crescent Delta (Large)",
		"size_label": "128×128",
		"biome": "Delta River",
		"description": "Sweeping organic river, 3 wide bridges, highland ridges, 6 ore expansions.",
		"path": "res://data/maps/crescent_delta_128.json",
	},
	{
		"id": "stormwake_theater_192",
		"short_name": "Stormwake 192",
		"title": "Stormwake Theater (Huge)",
		"size_label": "192×192",
		"biome": "Epic Theater",
		"description": "Massive dual-river island theater with 4 bridge lanes and 8 ore fields.",
		"path": "res://data/maps/stormwake_theater_192.json",
	},
	{
		"id": "iron_strait_192",
		"short_name": "Iron Strait 192",
		"title": "Iron Strait (Naval 192)",
		"size_label": "192×192",
		"biome": "Tropical Straits",
		"description": "Separated islands with deep naval straits, 4 destructible bridges, and 5 ore fields.",
		"path": "res://data/maps/iron_strait_192.json",
	},
	{
		"id": "crown_archipelago_224",
		"short_name": "Emerald 224",
		"title": "Emerald Continents",
		"size_label": "224×224",
		"biome": "Archipelago",
		"featured": true,
		"description": "Four lush island continents ringed by deep ocean, starting harbors, central gem citadel & 4P naval FFA.",
		"path": "res://data/maps/crown_archipelago_224.json",
	},
	{
		"id": "urban_archipelago_224",
		"short_name": "Urban 224",
		"title": "Urban Archipelago",
		"size_label": "224×224",
		"biome": "Urban",
		"featured": true,
		"description": "Fortified coastal megacities with shipping canals, deep harbors, sea bridges & downtown gem vaults.",
		"path": "res://data/maps/urban_archipelago_224.json",
	},
	{
		"id": "desert_straits_224",
		"short_name": "Desert 224",
		"title": "Desert Straits",
		"size_label": "224×224",
		"biome": "Desert",
		"featured": true,
		"description": "Sun-baked dune continents framing an azure gulf, twin oil ports & rich central oasis island.",
		"path": "res://data/maps/desert_straits_224.json",
	},
	{
		"id": "frozen_fjords_224",
		"short_name": "Frozen 224",
		"title": "Frozen Fjords",
		"size_label": "224×224",
		"biome": "Snow",
		"featured": true,
		"description": "Glacial arctic continents carved by deep fjords, ice-rimmed harbors & polar research island.",
		"path": "res://data/maps/frozen_fjords_224.json",
	},
]

var factions: Dictionary = {}
var team_colors: Array = []
var warheads: Dictionary = {}
var weapons: Dictionary = {}
var units: Dictionary = {}
var buildings: Dictionary = {}
var biomes: Dictionary = {}
var loaded: bool = false


func _ready() -> void:
	load_all()


func load_all() -> bool:
	var faction_data: Dictionary = _load_json("res://data/factions/factions.json")
	var weapon_data: Dictionary = _load_json("res://data/weapons/weapons.json")
	var unit_data: Dictionary = _load_json("res://data/units/units.json")
	var building_data: Dictionary = _load_json("res://data/buildings/buildings.json")
	var biome_data: Dictionary = _load_json("res://data/biomes/biomes.json")

	factions = faction_data.get("factions", {})
	team_colors = faction_data.get("team_colors", [])
	warheads = weapon_data.get("warheads", {})
	weapons = weapon_data.get("weapons", {})
	units = unit_data.get("units", {})
	buildings = building_data.get("buildings", {})
	biomes = biome_data.get("biomes", {})

	loaded = (
		not factions.is_empty()
		and not warheads.is_empty()
		and not weapons.is_empty()
		and not units.is_empty()
		and not buildings.is_empty()
	)
	return loaded


func load_mission(path: String) -> Dictionary:
	return _load_json(path)


func get_map_catalog() -> Array[Dictionary]:
	return MAP_CATALOG


func load_map(path_or_id: String) -> Dictionary:
	if path_or_id.begins_with("res://"):
		return _load_json(path_or_id)
	for entry in MAP_CATALOG:
		if str(entry["id"]) == path_or_id:
			return _load_json(str(entry["path"]))
	return {}


func get_faction(faction_id: String) -> Dictionary:
	return factions.get(faction_id, {})


func get_subfactions(faction_id: String) -> Array:
	var fdef: Dictionary = get_faction(faction_id)
	return fdef.get("subfactions", [])


func get_subfaction(faction_id: String, subfaction_id: String) -> Dictionary:
	for s in get_subfactions(faction_id):
		if typeof(s) == TYPE_DICTIONARY and str(s.get("id", "")) == subfaction_id:
			return s
	var list: Array = get_subfactions(faction_id)
	if not list.is_empty() and typeof(list[0]) == TYPE_DICTIONARY:
		return list[0]
	return {}


func get_team_colors() -> Array:
	return team_colors


func get_team_color_hex(color_id: String) -> String:
	for entry in team_colors:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == color_id:
			return str(entry.get("hex", "#2563EB"))
	return ""


func get_unit(unit_id: String) -> Dictionary:
	return units.get(unit_id, {})


func get_building(building_id: String) -> Dictionary:
	return buildings.get(building_id, {})


func get_weapon(weapon_id: String) -> Dictionary:
	return weapons.get(weapon_id, {})


func get_warhead(warhead_id: String) -> Dictionary:
	return warheads.get(warhead_id, {})


func get_biome(biome_id: String) -> Dictionary:
	return biomes.get(biome_id, {})


func compute_damage(weapon_id: String, target_armor: String, distance_ratio: float = 0.0) -> float:
	var weapon: Dictionary = get_weapon(weapon_id)
	if weapon.is_empty():
		return 0.0
	var base_damage: float = float(weapon.get("damage", 0.0))
	if base_damage <= 0.0:
		return 0.0
	var warhead_id: String = str(weapon.get("warhead_id", ""))
	var warhead: Dictionary = get_warhead(warhead_id)
	var verses: Dictionary = warhead.get("verses", {})
	var multiplier: float = float(verses.get(target_armor, 1.0))
	if multiplier <= 0.0:
		return 0.0
	var falloff: float = clampf(1.0 - distance_ratio * 0.55, 0.25, 1.0)
	return maxf(1.0, base_damage * multiplier * falloff)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataRegistry missing JSON file: %s" % path)
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("DataRegistry failed to open JSON file: %s" % path)
		return {}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DataRegistry invalid JSON root in: %s" % path)
		return {}
	return parsed
