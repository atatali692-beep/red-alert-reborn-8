class_name AIManager
extends Node
## Stage 8 multi-layer strategic Iron Pact AI controller:
## difficulty cadence scaling, threat assessment, power safety, base rebuilds,
## counter-unit production, economy reserve, and multi-prong attack squads.

const DECISION_INTERVAL: float = 2.5
const FIRST_WAVE_DELAY: float = 6.0
const WAVE_INTERVAL: float = 18.0
const PASSIVE_DRIP_PER_SEC: float = 22.0
const MAX_AI_UNITS: int = 14
const COST_CONSCRIPT: int = 150
const COST_BRAWLER: int = 550
const COST_DEPOT: int = 1600
const COST_BUNKER: int = 700
const DEPOT_POWER_DRAIN: int = 40
const BUNKER_POWER_DRAIN: int = 20
const THREAT_RADIUS: float = 9.0
const FLANK_OFFSET_CELLS: float = 6.0
const MAX_INTERCEPT_SQUAD: int = 4
const ECONOMY_RESERVE_CREDITS: int = 450

const DIFFICULTY_PROFILES: Dictionary = {
	"easy": {
		"decision_interval": 3.5,
		"first_wave_delay": 10.0,
		"wave_interval": 24.0,
		"drip_per_sec": 14.0,
		"max_units": 10,
		"max_wave_size": 4,
		"max_turrets": 1,
		"rebuild_enabled": false,
	},
	"normal": {
		"decision_interval": 2.5,
		"first_wave_delay": 6.0,
		"wave_interval": 18.0,
		"drip_per_sec": 22.0,
		"max_units": 14,
		"max_wave_size": 6,
		"max_turrets": 3,
		"rebuild_enabled": true,
	},
	"hard": {
		"decision_interval": 1.6,
		"first_wave_delay": 4.5,
		"wave_interval": 13.5,
		"drip_per_sec": 30.0,
		"max_units": 18,
		"max_wave_size": 8,
		"max_turrets": 3,
		"rebuild_enabled": true,
	},
}

var wave_count: int = 0
var last_wave_prongs: int = 0
var last_threat_score: float = 0.0
var last_threat_pos: Vector2 = Vector2(-1.0, -1.0)
var last_primary_target: Vector2 = Vector2.ZERO
var last_flank_target: Vector2 = Vector2.ZERO
var last_build_action: String = ""
var power_safe_pause: bool = false

var _difficulty: String = "normal"
var _profile: Dictionary = DIFFICULTY_PROFILES["normal"]
var _world: WorldManager
var _units: UnitManager
var _buildings: BuildingManager
var _resources: ResourceManager
var _production: ProductionManager
var _decision_timer: float = 0.0
var _wave_timer: float = 0.0
var _drip_accum: float = 0.0
var _wave_sent: bool = false
var _controlled_faction: String = ""

# Reusable scratch buffers (Zero Waste: avoid per-tick allocations)
var _enemy_ids_buf: Array[int] = []
var _defenders_buf: Array[int] = []
var _squad_a_buf: Array[int] = []
var _squad_b_buf: Array[int] = []


func setup(
	p_world: WorldManager,
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_resources: ResourceManager = null,
	p_production: ProductionManager = null,
	p_difficulty: String = "normal"
) -> void:
	_world = p_world
	_units = p_units
	_buildings = p_buildings
	_resources = p_resources
	_production = p_production
	set_difficulty(p_difficulty)
	_decision_timer = 1.5
	_wave_timer = float(_profile["first_wave_delay"])
	_drip_accum = 0.0
	_wave_sent = false
	wave_count = 0
	last_wave_prongs = 0
	last_threat_score = 0.0
	last_threat_pos = Vector2(-1.0, -1.0)
	last_primary_target = Vector2.ZERO
	last_flank_target = Vector2.ZERO
	last_build_action = ""
	power_safe_pause = false


func set_difficulty(diff: String) -> void:
	var key: String = diff.to_lower()
	if not DIFFICULTY_PROFILES.has(key):
		key = "normal"
	_difficulty = key
	_profile = DIFFICULTY_PROFILES[key]


func get_difficulty() -> String:
	return _difficulty


func set_controlled_faction(owner_id: String) -> void:
	_controlled_faction = owner_id


func get_controlled_faction() -> String:
	return _controlled_faction if not _controlled_faction.is_empty() else Services.enemy_faction(self)


func _is_aegis_faction(owner_id: String) -> bool:
	var gm: Node = Services.game_manager(self)
	if gm != null and gm.has_method("get_base_faction"):
		return str(gm.call("get_base_faction", owner_id)) == "aegis_alliance"
	return owner_id == "aegis_alliance"


func _is_hostile_match(own_f: String, other_f: String, explicit_target: String) -> bool:
	if not explicit_target.is_empty():
		return other_f == explicit_target
	return not other_f.is_empty() and other_f != "neutral" and other_f != own_f


func step(dt: float, _tick_index: int) -> void:
	if _units == null or _buildings == null or _world == null:
		return

	var enemy_faction: String = get_controlled_faction()
	if _resources != null:
		_drip_accum += float(_profile["drip_per_sec"]) * dt
		if _drip_accum >= 1.0:
			var whole: int = int(floor(_drip_accum))
			_drip_accum -= float(whole)
			_resources.add_credits(enemy_faction, whole)

	_wave_timer -= dt
	_decision_timer -= dt
	if _decision_timer > 0.0:
		return
	_decision_timer = float(_profile["decision_interval"])

	var target_filter: String = ""
	var threat: Dictionary = assess_threat(enemy_faction, target_filter)
	last_threat_score = float(threat["score"])
	last_threat_pos = threat["pos"]

	_step_build_order(enemy_faction, target_filter, threat)
	_try_reinforce(enemy_faction, target_filter)

	_collect_alive_units(enemy_faction, _enemy_ids_buf)
	if _enemy_ids_buf.is_empty():
		return

	# Priority 1: intercept threats near or damaging this AI base
	if bool(threat["in_danger"]):
		_dispatch_defenders(threat["pos"])
		return

	# Priority 2: launch escalating multi-prong attack waves against nearest rival (FFA: no alliances)
	if _wave_timer <= 0.0 and _has_player_presence(target_filter, enemy_faction):
		_launch_attack_wave(target_filter, enemy_faction)


func assess_threat(enemy_faction: String, player_faction: String) -> Dictionary:
	var score: float = 0.0
	var weighted_pos := Vector2.ZERO
	var total_w: float = 0.0
	var damaged_pos := Vector2(-1.0, -1.0)
	var base_positions: Array[Vector2] = []

	for b in _buildings.get_all_buildings():
		if not b["alive"] or str(b["faction"]) != enemy_faction:
			continue
		base_positions.append(b["pos"])
		if damaged_pos.x < 0.0 and float(b["hp"]) < float(b["max_hp"]) - 1.0:
			damaged_pos = b["pos"]

	if not base_positions.is_empty():
		var r2: float = THREAT_RADIUS * THREAT_RADIUS
		for u in _units.get_all_units():
			if (
				not u["alive"]
				or not _is_hostile_match(enemy_faction, str(u["faction"]), player_faction)
				or int(u.get("garrisoned_in", -1)) >= 0
				or int(u.get("inside_transport", -1)) >= 0
			):
				continue
			var u_pos: Vector2 = u["pos"]
			for bp in base_positions:
				if u_pos.distance_squared_to(bp) <= r2:
					var w: float = 2.2 if str(u.get("category", "")) == "vehicle" else 1.0
					score += w
					weighted_pos += u_pos * w
					total_w += w
					break

	var out_pos := Vector2(-1.0, -1.0)
	if total_w > 0.0:
		out_pos = weighted_pos / total_w
	elif damaged_pos.x >= 0.0:
		out_pos = damaged_pos
		score = 1.0

	var in_danger: bool = score > 0.0 or damaged_pos.x >= 0.0
	return {
		"score": score,
		"pos": out_pos,
		"in_danger": in_danger,
		"damaged_building": damaged_pos.x >= 0.0,
	}


func choose_counter_unit(enemy_faction: String, player_faction: String) -> String:
	var credits: int = _resources.get_credits(enemy_faction) if _resources != null else 0
	var is_aegis: bool = _is_aegis_faction(enemy_faction)
	var inf_id: String = "aegis_striker" if is_aegis else "iron_conscript"
	var armor_id: String = "aegis_vanguard" if is_aegis else "iron_brawler"
	var armor_cost: int = _get_unit_cost(armor_id, COST_BRAWLER)
	if credits < armor_cost:
		return inf_id

	var p_veh: int = 0
	var p_inf: int = 0
	for u in _units.get_all_units():
		if (
			not u["alive"]
			or not _is_hostile_match(enemy_faction, str(u["faction"]), player_faction)
			or int(u.get("garrisoned_in", -1)) >= 0
			or int(u.get("inside_transport", -1)) >= 0
		):
			continue
		if str(u.get("category", "")) == "vehicle":
			p_veh += 1
		else:
			p_inf += 1

	# Heavy armor pressure -> counter with heavy tanks
	if p_veh > p_inf:
		return armor_id
	# Large infantry swarm -> match efficiently with rapid-fire troopers
	if p_inf >= 4 and p_inf >= p_veh * 2:
		return inf_id
	return armor_id if (wave_count % 2 == 0) else inf_id


func get_debug_summary() -> Dictionary:
	return {
		"difficulty": _difficulty,
		"wave_count": wave_count,
		"last_wave_prongs": last_wave_prongs,
		"last_threat_score": last_threat_score,
		"power_safe_pause": power_safe_pause,
		"last_build_action": last_build_action,
		"max_units": int(_profile["max_units"]),
		"drip_per_sec": float(_profile["drip_per_sec"]),
	}


func _step_build_order(
	enemy_faction: String, player_faction: String, threat: Dictionary
) -> void:
	last_build_action = ""
	power_safe_pause = false
	if _resources == null or not bool(_profile["rebuild_enabled"]):
		return

	var is_aegis: bool = _is_aegis_faction(enemy_faction)
	var power_id: String = "aegis_power_core" if is_aegis else "iron_power_plant"
	var barracks_id: String = "aegis_barracks" if is_aegis else "iron_barracks"
	var refinery_id: String = "aegis_refinery" if is_aegis else "iron_refinery"
	var depot_id: String = "aegis_war_factory" if is_aegis else "iron_depot"
	var turret_id: String = "aegis_defense_turret" if is_aegis else "iron_bunker_turret"
	var radar_id: String = "aegis_radar_dome" if is_aegis else "iron_radar_station"
	var tech_id: String = "aegis_tech_lab" if is_aegis else "iron_tech_lab"
	var aa_id: String = "aegis_sam_battery" if is_aegis else "iron_flak_tower"

	var hq: Dictionary = _find_hq_building(enemy_faction)
	var depot_cost: int = _get_building_cost(depot_id, COST_DEPOT)
	var turret_cost: int = _get_building_cost(turret_id, COST_BUNKER)
	var depot_drain: int = abs(_get_building_power_delta(depot_id, -DEPOT_POWER_DRAIN))
	var turret_drain: int = abs(_get_building_power_delta(turret_id, -BUNKER_POWER_DRAIN))

	var pwr: Dictionary = _buildings.get_power_balance(enemy_faction)
	var net_pwr: int = int(pwr["net"])
	var credits: int = _resources.get_credits(enemy_faction)
	var aim_pos: Vector2 = threat["pos"]
	if aim_pos.x < 0.0:
		aim_pos = _find_player_target_pos(player_faction, enemy_faction)

	# Power safety & auto-recovery: if HQ is alive and power runs low, build a Power Plant
	if bool(pwr["low_power"]) or net_pwr < turret_drain:
		power_safe_pause = true
		if not hq.is_empty():
			var pwr_cost: int = _get_building_cost(power_id, 800)
			if credits >= pwr_cost and _try_place_ai_building(power_id, hq["pos"], aim_pos, enemy_faction):
				last_build_action = power_id
		return

	if hq.is_empty():
		return

	var has_depot: bool = _buildings.has_building_type(depot_id, enemy_faction)

	# Priority A: rebuild lost Armor Depot / War Factory when power & credits permit
	if not has_depot and net_pwr >= depot_drain and credits >= depot_cost:
		if _try_place_ai_building(depot_id, hq["pos"], aim_pos, enemy_faction):
			last_build_action = depot_id
			return

	# Priority B: expand Defense Turrets facing threats up to difficulty cap
	var turret_cap: int = int(_profile["max_turrets"])
	var turret_count: int = _count_buildings_of_type(turret_id, enemy_faction)
	var reserve: int = depot_cost if not has_depot else 0
	if turret_count < turret_cap and credits >= turret_cost + reserve:
		if _try_place_ai_building(turret_id, hq["pos"], aim_pos, enemy_faction):
			last_build_action = turret_id
			return

	# Priority C (RA2 expansion): ensure Power buffer, Barracks, Refinery, Radar, AA, Tech Lab
	var pwr_buffer_cost: int = _get_building_cost(power_id, 800)
	if net_pwr < 45 and credits >= pwr_buffer_cost + reserve:
		if _try_place_ai_building(power_id, hq["pos"], aim_pos, enemy_faction):
			last_build_action = power_id
			return

	if not _buildings.has_building_type(barracks_id, enemy_faction):
		var bar_cost: int = _get_building_cost(barracks_id, 500)
		if net_pwr >= abs(_get_building_power_delta(barracks_id, -30)) and credits >= bar_cost + reserve:
			if _try_place_ai_building(barracks_id, hq["pos"], aim_pos, enemy_faction):
				last_build_action = barracks_id
				return

	if not _buildings.has_building_type(refinery_id, enemy_faction):
		var ref_cost: int = _get_building_cost(refinery_id, 2000)
		if net_pwr >= abs(_get_building_power_delta(refinery_id, -30)) and credits >= ref_cost:
			if _try_place_ai_building(refinery_id, hq["pos"], aim_pos, enemy_faction, true):
				last_build_action = refinery_id
				return

	var has_radar: bool = _buildings.has_building_type(radar_id, enemy_faction)
	if not has_radar and _difficulty != "easy":
		var rad_cost: int = _get_building_cost(radar_id, 1000)
		var rad_drain: int = abs(_get_building_power_delta(radar_id, -40))
		if net_pwr >= rad_drain and credits >= rad_cost:
			if _try_place_ai_building(radar_id, hq["pos"], aim_pos, enemy_faction):
				last_build_action = radar_id
				return

	if has_radar and _count_hostile_by_domain(enemy_faction, player_faction, "air") > 0:
		if _count_buildings_of_type(aa_id, enemy_faction) < 2:
			var aa_cost: int = _get_building_cost(aa_id, 800)
			if net_pwr >= abs(_get_building_power_delta(aa_id, -25)) and credits >= aa_cost:
				if _try_place_ai_building(aa_id, hq["pos"], aim_pos, enemy_faction):
					last_build_action = aa_id
					return

	if has_radar and _difficulty == "hard" and not _buildings.has_building_type(tech_id, enemy_faction):
		var tech_cost: int = _get_building_cost(tech_id, 2000)
		var tech_drain: int = abs(_get_building_power_delta(tech_id, -80))
		if net_pwr >= tech_drain and credits >= tech_cost:
			if _try_place_ai_building(tech_id, hq["pos"], aim_pos, enemy_faction):
				last_build_action = tech_id


func _try_place_ai_building(
	type_id: String,
	hq_pos: Vector2,
	aim_pos: Vector2,
	faction_id: String,
	spawn_free_unit: bool = false
) -> bool:
	var cost: int = _get_building_cost(type_id, 0)
	if cost > 0 and _resources.get_credits(faction_id) < cost:
		return false
	var fp: Vector2i = _get_building_footprint(type_id, Vector2i(2, 2))
	var orig: Vector2i = _find_build_origin(hq_pos, fp, aim_pos, faction_id)
	if orig.x < 0:
		return false
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var bdef: Dictionary = reg.call("get_building", type_id)
		if not bdef.is_empty() and not _buildings.can_place_structure_def(orig, bdef, faction_id, _world):
			return false
	if cost > 0 and not _resources.spend_credits(faction_id, cost):
		return false
	var bid: int = _buildings.spawn_building(type_id, orig, _world, faction_id)
	if bid <= 0:
		if cost > 0:
			_resources.add_credits(faction_id, cost)
		return false
	_buildings.start_construction_unfold(bid, 0.85)
	if spawn_free_unit and reg != null:
		var bdef_u: Dictionary = reg.call("get_building", type_id)
		var free_u: String = str(bdef_u.get("free_unit", ""))
		if not free_u.is_empty():
			var sc: Vector2i = _buildings.get_spawn_cell_near(bid, _world)
			_units.spawn_unit(free_u, sc, faction_id)
	return true


func _choose_reinforce_unit(enemy_faction: String, player_faction: String) -> String:
	var credits: int = _resources.get_credits(enemy_faction) if _resources != null else 0
	var is_aegis: bool = _is_aegis_faction(enemy_faction)
	var has_barracks: bool = _buildings.has_building_type(
		"aegis_barracks" if is_aegis else "iron_barracks", enemy_faction
	)
	var has_factory: bool = _buildings.has_building_type(
		"aegis_war_factory" if is_aegis else "iron_depot", enemy_faction
	)
	var has_radar: bool = _buildings.has_building_type(
		"aegis_radar_dome" if is_aegis else "iron_radar_station", enemy_faction
	)
	var has_tech: bool = _buildings.has_building_type(
		"aegis_tech_lab" if is_aegis else "iron_tech_lab", enemy_faction
	)
	var has_ref: bool = _buildings.has_building_type(
		"aegis_refinery" if is_aegis else "iron_refinery", enemy_faction
	)

	# Economy protection: replace lost Harvester if Refinery is active
	if has_ref and has_factory and _count_own_harvesters(enemy_faction) == 0:
		var harv_id: String = "aegis_harvester" if is_aegis else "iron_harvester"
		if credits >= _get_unit_cost(harv_id, 1400):
			return harv_id

	# Counter hostile aircraft with dedicated AA units
	if _count_hostile_by_domain(enemy_faction, player_faction, "air") > 0:
		var aa_veh: String = "aegis_mobile_aa" if is_aegis else "iron_mobile_aa"
		if has_factory and credits >= _get_unit_cost(aa_veh, 750):
			return aa_veh
		var aa_inf: String = "aegis_skyguard" if is_aegis else "iron_flak_trooper"
		if has_barracks and credits >= _get_unit_cost(aa_inf, 320):
			return aa_inf

	# Tech Lab heavy armor late-game escalation
	if has_tech and has_factory and (wave_count % 3 == 0):
		var heavy_id: String = "aegis_prism_tank" if is_aegis else "iron_titan_tank"
		if credits >= _get_unit_cost(heavy_id, 1500):
			return heavy_id

	# Radar unlocks artillery fire support
	if has_radar and has_factory and wave_count >= 2 and (wave_count % 4 == 1):
		var art_id: String = "aegis_artillery" if is_aegis else "iron_artillery"
		if credits >= _get_unit_cost(art_id, 1150):
			return art_id

	var base_pick: String = choose_counter_unit(enemy_faction, player_faction)
	var is_base_armor: bool = (base_pick == "aegis_vanguard" or base_pick == "iron_brawler")

	# Mix rocket troopers against armor when Barracks exists
	if is_base_armor and has_barracks and (_units.count_alive(enemy_faction) % 3 == 1):
		var rkt_id: String = "aegis_rocket_trooper" if is_aegis else "iron_rocket_trooper"
		if credits >= _get_unit_cost(rkt_id, 350):
			return rkt_id

	# Occasional IFV / scout raider variety from War Factory
	if has_factory and is_base_armor and (_units.count_alive(enemy_faction) % 4 == 2):
		var fast_id: String = "aegis_ifv" if is_aegis else "iron_flak_track"
		if credits >= _get_unit_cost(fast_id, 600):
			return fast_id

	return base_pick


func _count_own_harvesters(faction_id: String) -> int:
	var c: int = 0
	for u in _units.get_all_units():
		if u["alive"] and str(u["faction"]) == faction_id and bool(u.get("is_harvester", false)):
			c += 1
	return c


func _count_hostile_by_domain(own_f: String, explicit_target: String, domain_name: String) -> int:
	var c: int = 0
	for u in _units.get_all_units():
		if (
			u["alive"]
			and _is_hostile_match(own_f, str(u["faction"]), explicit_target)
			and str(u.get("domain", "ground")) == domain_name
		):
			c += 1
	return c


func _try_reinforce(enemy_faction: String, player_faction: String) -> void:
	if _resources == null:
		return
	var alive_count: int = _units.count_alive(enemy_faction)
	if alive_count >= int(_profile["max_units"]):
		return

	var depot_id: String = "aegis_war_factory" if _is_aegis_faction(enemy_faction) else "iron_depot"
	var has_depot: bool = _buildings.has_building_type(depot_id, enemy_faction)
	var credits: int = _resources.get_credits(enemy_faction)
	if (
		bool(_profile["rebuild_enabled"])
		and not has_depot
		and alive_count >= 2
		and credits < ECONOMY_RESERVE_CREDITS
	):
		return

	var unit_type: String = _choose_reinforce_unit(enemy_faction, player_faction)
	if unit_type.is_empty():
		return
	var reg: Node = Services.data_registry(self)
	var u_cat: String = "vehicle"
	if reg != null:
		var udef: Dictionary = reg.call("get_unit", unit_type)
		if not udef.is_empty():
			u_cat = str(udef.get("category", "vehicle"))

	var producer: Dictionary = _buildings.find_producer_building(u_cat, enemy_faction)
	if producer.is_empty():
		producer = _buildings.find_producer_building("vehicle", enemy_faction)
	if producer.is_empty():
		producer = _buildings.find_producer_building("infantry", enemy_faction)
	if producer.is_empty():
		producer = _buildings.get_nearest_refinery(Vector2.ZERO, enemy_faction)
	if producer.is_empty():
		return

	var spawn_cell: Vector2i = _buildings.get_spawn_cell_near(int(producer["id"]), _world)
	if spawn_cell.x < 0 or spawn_cell.y < 0:
		return
	var fallback_cost: int = COST_BRAWLER if u_cat == "vehicle" else COST_CONSCRIPT
	var cost: int = _get_unit_cost(unit_type, fallback_cost)
	if not _resources.spend_credits(enemy_faction, cost):
		return
	var spawned_id: int = _units.spawn_unit(unit_type, spawn_cell, enemy_faction)
	if spawned_id <= 0:
		_resources.add_credits(enemy_faction, cost)


func _dispatch_defenders(threat_pos: Vector2) -> void:
	_defenders_buf.clear()
	for uid in _enemy_ids_buf:
		var u: Dictionary = _units.get_unit(uid)
		var st: String = str(u.get("state", "idle"))
		if st == "idle" or st == "guard":
			_defenders_buf.append(uid)
			if _defenders_buf.size() >= MAX_INTERCEPT_SQUAD:
				break
	if _defenders_buf.is_empty():
		for uid in _enemy_ids_buf:
			_defenders_buf.append(uid)
			if _defenders_buf.size() >= 2:
				break
	if not _defenders_buf.is_empty():
		_units.issue_group_move(_defenders_buf, threat_pos, _world, true)


func _launch_attack_wave(player_faction: String, own_faction: String = "") -> void:
	wave_count += 1
	_wave_sent = true
	_wave_timer = float(_profile["wave_interval"])

	var target_pos: Vector2 = _find_player_target_pos(player_faction, own_faction)
	var max_wave: int = int(_profile["max_wave_size"])
	var wave_size: int = mini(_enemy_ids_buf.size(), mini(2 + wave_count, max_wave))
	last_primary_target = target_pos
	last_flank_target = target_pos

	_squad_a_buf.clear()
	_squad_b_buf.clear()

	if wave_count >= 2 and wave_size >= 4:
		var half: int = int(ceil(float(wave_size) * 0.5))
		for i in range(wave_size):
			if i < half:
				_squad_a_buf.append(_enemy_ids_buf[i])
			else:
				_squad_b_buf.append(_enemy_ids_buf[i])
		var flank_pos: Vector2 = _compute_flank_target(target_pos)
		last_flank_target = flank_pos
		last_wave_prongs = 2
		_units.issue_group_move(_squad_a_buf, target_pos, _world, true)
		_units.issue_group_move(_squad_b_buf, flank_pos, _world, true)
		return

	for i in range(wave_size):
		_squad_a_buf.append(_enemy_ids_buf[i])
	last_wave_prongs = 1
	_units.issue_group_move(_squad_a_buf, target_pos, _world, true)


func _compute_flank_target(target_pos: Vector2) -> Vector2:
	var origin: Vector2 = target_pos
	if not _enemy_ids_buf.is_empty():
		var lead_u: Dictionary = _units.get_unit(_enemy_ids_buf[0])
		if not lead_u.is_empty():
			origin = lead_u.get("pos", target_pos)
	var dir: Vector2 = (target_pos - origin).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2(-1.0, 1.0).normalized()
	var sign_dir: float = 1.0 if (wave_count % 2 == 0) else -1.0
	var perp := Vector2(-dir.y * sign_dir, dir.x * sign_dir)
	var max_x: float = float(_world.width - 2)
	var max_y: float = float(_world.height - 2)
	var raw_cell := Vector2i(
		int(clampf(round(target_pos.x + perp.x * FLANK_OFFSET_CELLS), 1.0, max_x)),
		int(clampf(round(target_pos.y + perp.y * FLANK_OFFSET_CELLS), 1.0, max_y))
	)
	var safe_cell: Vector2i = _world.find_nearest_walkable(raw_cell)
	return Vector2(float(safe_cell.x), float(safe_cell.y))


func _find_build_origin(
	hq_pos: Vector2, fp: Vector2i, toward_pos: Vector2, faction_id: String
) -> Vector2i:
	var base := Vector2i(int(round(hq_pos.x)), int(round(hq_pos.y)))
	var dir: Vector2 = (toward_pos - hq_pos).normalized()
	var best_cell := Vector2i(-1, -1)
	var best_score: float = -1e9
	for ring in range(2, 6):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(abs(dx), abs(dy)) != ring:
					continue
				var cand := Vector2i(base.x + dx, base.y + dy)
				if not _buildings.can_place_structure(cand, fp, faction_id, _world):
					continue
				var center := Vector2(
					float(cand.x) + float(fp.x - 1) * 0.5,
					float(cand.y) + float(fp.y - 1) * 0.5
				)
				var align: float = (center - hq_pos).normalized().dot(dir)
				var score: float = align * 2.0 - float(ring) * 0.35
				if score > best_score:
					best_score = score
					best_cell = cand
	return best_cell


func _get_unit_cost(type_id: String, fallback: int) -> int:
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var def: Dictionary = reg.call("get_unit", type_id)
		if not def.is_empty():
			return int(def.get("cost", fallback))
	return fallback


func _get_building_cost(type_id: String, fallback: int) -> int:
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var def: Dictionary = reg.call("get_building", type_id)
		if not def.is_empty():
			return int(def.get("cost", fallback))
	return fallback


func _get_building_power_delta(type_id: String, fallback: int) -> int:
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var def: Dictionary = reg.call("get_building", type_id)
		if not def.is_empty():
			return int(def.get("power_delta", fallback))
	return fallback


func _find_hq_building(faction_id: String) -> Dictionary:
	return _buildings.find_hq_building(faction_id)


func _count_buildings_of_type(type_id: String, faction_id: String) -> int:
	var count: int = 0
	for b in _buildings.get_all_buildings():
		if b["alive"] and str(b["faction"]) == faction_id and str(b["type_id"]) == type_id:
			count += 1
	return count


func _get_building_footprint(type_id: String, fallback: Vector2i) -> Vector2i:
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var def: Dictionary = reg.call("get_building", type_id)
		if not def.is_empty():
			var fp_raw: Variant = def.get("footprint", null)
			if typeof(fp_raw) == TYPE_ARRAY and (fp_raw as Array).size() >= 2:
				var fp_arr: Array = fp_raw
				return Vector2i(maxi(1, int(fp_arr[0])), maxi(1, int(fp_arr[1])))
	return fallback


func _collect_alive_units(faction_id: String, out_buf: Array[int]) -> void:
	out_buf.clear()
	for u in _units.get_all_units():
		if (
			u["alive"]
			and str(u["faction"]) == faction_id
			and not bool(u.get("is_harvester", false))
			and int(u.get("garrisoned_in", -1)) < 0
			and int(u.get("inside_transport", -1)) < 0
			and str(u.get("category", "")) != "naval"
		):
			out_buf.append(int(u["id"]))


func _has_player_presence(player_faction: String, own_faction: String = "") -> bool:
	if not player_faction.is_empty():
		return _units.count_alive(player_faction) > 0 or _buildings.count_alive(player_faction) > 0
	var own_f: String = own_faction if not own_faction.is_empty() else get_controlled_faction()
	for b in _buildings.get_all_buildings():
		if b["alive"] and _is_hostile_match(own_f, str(b["faction"]), ""):
			return true
	for u in _units.get_all_units():
		if u["alive"] and _is_hostile_match(own_f, str(u["faction"]), ""):
			return true
	return false


func _find_player_target_pos(player_faction: String, own_faction: String = "") -> Vector2:
	var own_f: String = own_faction if not own_faction.is_empty() else get_controlled_faction()
	var ref_pos := Vector2(float(_world.width) * 0.5, float(_world.height) * 0.5)
	if not _enemy_ids_buf.is_empty():
		var lead: Dictionary = _units.get_unit(_enemy_ids_buf[0])
		if not lead.is_empty():
			ref_pos = lead["pos"]
	else:
		var hq: Dictionary = _find_hq_building(own_f)
		if not hq.is_empty():
			ref_pos = hq["pos"]
	var best_pos := Vector2(-1.0, -1.0)
	var best_d2: float = 1e18
	for b in _buildings.get_all_buildings():
		if b["alive"] and _is_hostile_match(own_f, str(b["faction"]), player_faction):
			var bp: Vector2 = b["pos"]
			var d2: float = bp.distance_squared_to(ref_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_pos = bp
	if best_pos.x >= 0.0:
		return best_pos
	for u in _units.get_all_units():
		if u["alive"] and _is_hostile_match(own_f, str(u["faction"]), player_faction):
			var up: Vector2 = u["pos"]
			var d2: float = up.distance_squared_to(ref_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_pos = up
	if best_pos.x >= 0.0:
		return best_pos
	return Vector2(float(_world.width) * 0.5, float(_world.height) * 0.5)
