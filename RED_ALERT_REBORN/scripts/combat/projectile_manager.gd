class_name ProjectileManager
extends Node
## Scaled pooled projectile simulation (512 slots) supporting parabolic ballistic
## arcs, homing missiles with smoke trails, chained energy beams, friendly heal
## beams, status effects (EMP, burn, slow, heal), SpatialHash2D splash, and XP.

const MAX_PROJECTILES: int = 512
const BUILDING_KILL_XP: int = 150
const MISSILE_TRAIL_INTERVAL: float = 0.08

var _pool: Array[Dictionary] = []
var _splash_candidates: Array[int] = []
var _chain_candidates: Array[int] = []
var _chain_visited: Dictionary = {}


func _ready() -> void:
	_pool.clear()
	for i in range(MAX_PROJECTILES):
		_pool.append({
			"active": false,
			"pos": Vector2.ZERO,
			"prev_pos": Vector2.ZERO,
			"start_pos": Vector2.ZERO,
			"target_pos": Vector2.ZERO,
			"target_kind": "",
			"target_id": -1,
			"owner_unit_id": -1,
			"damage_mult": 1.0,
			"faction": "",
			"weapon_id": "",
			"warhead_id": "",
			"projectile_type": "shell",
			"speed": 12.0,
			"color": Color.WHITE,
			"age": 0.0,
			"flight_time": 0.5,
			"arc_height": 0.0,
			"z_height": 0.0,
			"start_z": 0.0,
			"target_z": 0.0,
			"target_layers": ["ground"],
			"homing": false,
			"trail_timer": 0.0,
			"chain_count": 0,
			"chain_range": 0.0,
			"chain_falloff": 0.65,
			"target_friendly": false,
			"status_effect": "",
			"status_duration": 0.0,
			"status_dps": 0.0,
		})


func clear() -> void:
	for p in _pool:
		p["active"] = false


func get_pool() -> Array[Dictionary]:
	return _pool


func get_active_count() -> int:
	var c: int = 0
	for p in _pool:
		if bool(p["active"]):
			c += 1
	return c


func spawn(
	start_pos: Vector2,
	target_pos: Vector2,
	target_kind: String,
	target_id: int,
	faction: String,
	weapon: Dictionary,
	p_owner_id: int = -1,
	p_damage_mult: float = 1.0,
	p_start_z: float = 0.0,
	p_target_z: float = 0.0
) -> void:
	for p in _pool:
		if bool(p["active"]):
			continue
		var spd: float = maxf(4.0, float(weapon.get("projectile_speed", 12.0)))
		var dist: float = start_pos.distance_to(target_pos)
		p["active"] = true
		p["start_pos"] = start_pos
		p["prev_pos"] = start_pos
		p["pos"] = start_pos
		p["target_pos"] = target_pos
		p["target_kind"] = target_kind
		p["target_id"] = target_id
		p["owner_unit_id"] = p_owner_id
		p["damage_mult"] = maxf(0.1, p_damage_mult)
		p["faction"] = faction
		p["weapon_id"] = str(weapon.get("id", ""))
		p["warhead_id"] = str(weapon.get("warhead_id", ""))
		p["projectile_type"] = str(weapon.get("projectile_type", "shell"))
		p["speed"] = spd
		p["color"] = Color(str(weapon.get("muzzle_color", "#FBBF24")))
		p["age"] = 0.0
		p["flight_time"] = maxf(0.06, dist / spd)
		p["arc_height"] = maxf(0.0, float(weapon.get("arc_height", 0.0)))
		p["start_z"] = p_start_z
		p["target_z"] = p_target_z
		p["z_height"] = p_start_z
		p["target_layers"] = (weapon.get("target_layers", ["ground"]) as Array).duplicate()
		p["homing"] = bool(weapon.get("homing", false))
		p["trail_timer"] = 0.0
		p["chain_count"] = maxi(0, int(weapon.get("chain_count", 0)))
		p["chain_range"] = maxf(0.0, float(weapon.get("chain_range", 0.0)))
		p["chain_falloff"] = clampf(float(weapon.get("chain_falloff", 0.65)), 0.25, 1.0)
		p["target_friendly"] = bool(weapon.get("target_friendly", false))
		p["status_effect"] = str(weapon.get("status_effect", ""))
		p["status_duration"] = float(weapon.get("status_duration", 0.0))
		p["status_dps"] = float(weapon.get("status_dps", 0.0))
		return


func step(
	dt: float,
	units: UnitManager,
	buildings: BuildingManager,
	effects: EffectManager,
	spatial_hash: SpatialHash2D = null,
	world_ref: WorldManager = null
) -> void:
	for p in _pool:
		if not bool(p["active"]):
			continue
		p["prev_pos"] = p["pos"]
		if bool(p.get("homing", false)):
			var tk: String = str(p["target_kind"])
			var tid: int = int(p["target_id"])
			if tk == "unit":
				var tu: Dictionary = units.get_unit(tid)
				if not tu.is_empty() and tu["alive"] and int(tu.get("inside_transport", -1)) < 0 and int(tu.get("garrisoned_in", -1)) < 0:
					p["target_pos"] = tu["pos"]
					p["target_z"] = float(tu.get("altitude", 0.0))
			elif tk == "building":
				var tb: Dictionary = buildings.get_building(tid)
				if not tb.is_empty() and tb["alive"]:
					p["target_pos"] = tb["pos"]
					p["target_z"] = 0.0
		p["age"] = float(p["age"]) + dt
		var t: float = clampf(float(p["age"]) / float(p["flight_time"]), 0.0, 1.0)
		p["pos"] = (p["start_pos"] as Vector2).lerp(p["target_pos"], t)
		var arc_h: float = float(p.get("arc_height", 0.0))
		var base_z: float = lerpf(float(p.get("start_z", 0.0)), float(p.get("target_z", 0.0)), t)
		p["z_height"] = base_z + 4.0 * arc_h * t * (1.0 - t)
		var ptype_s: String = str(p.get("projectile_type", ""))
		if (bool(p.get("homing", false)) or ptype_s == "torpedo") and effects != null:
			p["trail_timer"] = float(p.get("trail_timer", 0.0)) + dt
			if float(p["trail_timer"]) >= MISSILE_TRAIL_INTERVAL:
				p["trail_timer"] = 0.0
				if ptype_s == "torpedo":
					effects.spawn_water_wake(p["pos"], 0.65)
				else:
					effects.spawn_missile_trail(p["pos"])
		if t >= 1.0:
			_detonate(p, units, buildings, effects, spatial_hash, world_ref)
			p["active"] = false


func _detonate(
	p: Dictionary,
	units: UnitManager,
	buildings: BuildingManager,
	effects: EffectManager,
	spatial_hash: SpatialHash2D,
	world_ref: WorldManager = null
) -> void:
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	var impact_pos: Vector2 = p["target_pos"]
	var weapon_id: String = str(p["weapon_id"])
	var warhead: Dictionary = reg.call("get_warhead", str(p["warhead_id"]))
	var splash: float = float(warhead.get("splash_radius", 0.0))
	var ptype: String = str(p["projectile_type"])
	var attacker_faction: String = str(p["faction"])
	var owner_id: int = int(p["owner_unit_id"])
	var dmg_mult: float = float(p["damage_mult"])
	var s_effect: String = str(p.get("status_effect", ""))
	var s_dur: float = float(p.get("status_duration", 0.0))
	var s_dps: float = float(p.get("status_dps", 0.0))
	var t_layers: Array = p.get("target_layers", ["ground"])

	# Friendly support / heal beam branch
	if bool(p.get("target_friendly", false)):
		var f_id: int = int(p["target_id"])
		if str(p["target_kind"]) == "unit":
			var fu: Dictionary = units.get_unit(f_id)
			if not fu.is_empty() and fu["alive"] and str(fu["faction"]) == attacker_faction:
				if not s_effect.is_empty() and s_dur > 0.0:
					units.apply_status_effect(f_id, s_effect, s_dur, s_dps)
				if effects != null:
					effects.spawn_beam(p["start_pos"], fu["pos"], p["color"], 0.28, 2.6)
					effects.spawn_heal_pulse(fu["pos"])
		return

	if ptype == "tracer":
		effects.spawn_spark(impact_pos, p["color"])
	elif ptype == "chain_beam" or ptype == "arc_lance":
		effects.spawn_beam(p["start_pos"], impact_pos, p["color"], 0.28, 3.4)
		effects.spawn_explosion(impact_pos, 0.65, p["color"])
	else:
		var escale: float = 0.55 if ptype == "rail_bolt" else 0.9
		effects.spawn_explosion(impact_pos, escale, p["color"])
	if splash >= 0.80 and t_layers.has("ground"):
		effects.spawn_crater(impact_pos, 0.72)

	var prone_mult: float = float(warhead.get("prone_mult", 0.55))

	if splash > 0.05:
		_apply_splash_units(
			impact_pos, splash, weapon_id, attacker_faction, owner_id, dmg_mult, prone_mult,
			reg, units, spatial_hash, t_layers, s_effect, s_dur, s_dps
		)
		if t_layers.has("ground"):
			for b in buildings.get_all_buildings():
				if not b["alive"]:
					continue
				var b_fac: String = str(b["faction"])
				var b_hostile: bool = _are_hostile(attacker_faction, b_fac)
				if not b_hostile and b_fac == "neutral":
					var b_gfac: String = str(b.get("garrison_faction", ""))
					b_hostile = _are_hostile(attacker_faction, b_gfac)
				if not b_hostile:
					continue
				var fp: Vector2i = b.get("footprint", Vector2i(2, 2))
				var b_rad: float = float(maxi(fp.x, fp.y)) * 0.55 + 0.35
				var db: float = impact_pos.distance_to(b["pos"])
				if db <= splash + b_rad:
					var falloff_b: float = maxf(0.0, db - b_rad * 0.45) / maxf(0.4, splash + 0.6)
					var b_armor: String = str(b["armor"])
					var dmg_b: float = float(
						reg.call("compute_damage", weapon_id, b_armor, falloff_b)
					) * dmg_mult
					if s_effect == "emp" and s_dur > 0.0:
						buildings.apply_emp(int(b["id"]), s_dur)
					if bool(warhead.get("clear_garrison", false)):
						buildings.clear_garrison(int(b["id"]), units, b.get("world_ref", null), 65.0)
					if buildings.apply_damage(int(b["id"]), dmg_b, units, b.get("world_ref", null)) and owner_id > 0:
						units.award_xp(owner_id, BUILDING_KILL_XP)
	else:
		var t_kind: String = str(p["target_kind"])
		var t_id: int = int(p["target_id"])
		if t_kind == "unit":
			var tu: Dictionary = units.get_unit(t_id)
			if not tu.is_empty() and tu["alive"] and int(tu.get("inside_transport", -1)) < 0 and int(tu.get("garrisoned_in", -1)) < 0 and t_layers.has(str(tu.get("domain", "ground"))):
				if impact_pos.distance_to(tu["pos"]) <= 1.65:
					var tu_armor: String = str(tu["armor"])
					var dmg_u: float = float(
						reg.call("compute_damage", weapon_id, tu_armor, 0.0)
					) * dmg_mult
					if not s_effect.is_empty() and s_dur > 0.0:
						units.apply_status_effect(t_id, s_effect, s_dur, s_dps)
					if units.apply_damage(t_id, dmg_u, true, prone_mult) and owner_id > 0:
						units.award_xp(owner_id, int(tu.get("xp_value", 50)))
		elif t_kind == "building" and t_layers.has("ground"):
			var tb: Dictionary = buildings.get_building(t_id)
			if not tb.is_empty() and tb["alive"]:
				var fp_d: Vector2i = tb.get("footprint", Vector2i(2, 2))
				var hit_rad: float = float(maxi(fp_d.x, fp_d.y)) * 0.85 + 1.5
				if impact_pos.distance_to(tb["pos"]) <= hit_rad:
					var tb_armor: String = str(tb["armor"])
					var dmg_bd: float = float(
						reg.call("compute_damage", weapon_id, tb_armor, 0.0)
					) * dmg_mult
					if s_effect == "emp" and s_dur > 0.0:
						buildings.apply_emp(t_id, s_dur)
					if bool(warhead.get("clear_garrison", false)):
						buildings.clear_garrison(t_id, units, tb.get("world_ref", null), 75.0)
					if buildings.apply_damage(t_id, dmg_bd, units, tb.get("world_ref", null)) and owner_id > 0:
						units.award_xp(owner_id, BUILDING_KILL_XP)

	if world_ref != null and t_layers.has("ground") and (splash > 0.05 or float(warhead.get("bridge_damage_mult", 0.0)) > 0.0):
		var wh_id: String = str(p["warhead_id"])
		var b_mult: float = float(warhead.get("bridge_damage_mult", 0.0))
		if b_mult <= 0.0 and (wh_id == "artillery_he" or wh_id == "heavy_he" or wh_id == "incendiary_warhead"):
			b_mult = 1.0
		if b_mult > 0.0:
			var rad_i: int = int(ceil(maxf(0.5, splash)))
			var cx0: int = int(round(impact_pos.x))
			var cy0: int = int(round(impact_pos.y))
			var base_b_dmg: float = float(reg.call("compute_damage", weapon_id, "building", 0.0)) * dmg_mult * b_mult
			for oy in range(-rad_i, rad_i + 1):
				for ox in range(-rad_i, rad_i + 1):
					var bcx: int = cx0 + ox
					var bcy: int = cy0 + oy
					if world_ref.get_terrain(bcx, bcy) != WorldManager.TerrainType.BRIDGE:
						continue
					var d_cell: float = impact_pos.distance_to(Vector2(float(bcx), float(bcy)))
					if d_cell <= maxf(0.85, splash + 0.35):
						if world_ref.damage_bridge_cell(bcx, bcy, base_b_dmg):
							units.handle_bridge_collapsed(Vector2i(bcx, bcy))

	# Chained energy beam bounces across nearby unvisited enemy units
	var chain_count: int = int(p.get("chain_count", 0))
	var chain_range: float = float(p.get("chain_range", 0.0))
	if chain_count > 0 and chain_range > 0.1:
		_apply_chain_arcs(p, impact_pos, prone_mult, reg, units, effects, spatial_hash)


func _apply_chain_arcs(
	p: Dictionary,
	start_pos: Vector2,
	prone_mult: float,
	reg: Node,
	units: UnitManager,
	effects: EffectManager,
	spatial_hash: SpatialHash2D
) -> void:
	var max_hops: int = int(p.get("chain_count", 0))
	var chain_range: float = float(p.get("chain_range", 0.0))
	var falloff: float = float(p.get("chain_falloff", 0.65))
	var weapon_id: String = str(p["weapon_id"])
	var attacker_faction: String = str(p["faction"])
	var owner_id: int = int(p["owner_unit_id"])
	var base_mult: float = float(p["damage_mult"])
	var s_effect: String = str(p.get("status_effect", ""))
	var s_dur: float = float(p.get("status_duration", 0.0))
	var s_dps: float = float(p.get("status_dps", 0.0))
	var t_layers: Array = p.get("target_layers", ["ground"])
	_chain_visited.clear()
	if str(p["target_kind"]) == "unit" and int(p["target_id"]) >= 0:
		_chain_visited[int(p["target_id"])] = true
	var cur_pos: Vector2 = start_pos
	var hop_mult: float = base_mult
	var range_sq: float = chain_range * chain_range
	for _hop in range(max_hops):
		hop_mult *= falloff
		var next_id: int = -1
		var best_d2: float = range_sq
		var next_pos := Vector2.ZERO
		if spatial_hash != null:
			spatial_hash.query_radius(cur_pos, chain_range, _chain_candidates)
			for cid in _chain_candidates:
				if _chain_visited.has(cid):
					continue
				var cand: Dictionary = units.get_unit(cid)
				if cand.is_empty() or not cand["alive"] or not _are_hostile(attacker_faction, str(cand["faction"])):
					continue
				if int(cand.get("inside_transport", -1)) >= 0 or int(cand.get("garrisoned_in", -1)) >= 0:
					continue
				if units.is_unit_stealthed_from(cand, attacker_faction):
					continue
				if not t_layers.has(str(cand.get("domain", "ground"))):
					continue
				var d2: float = cur_pos.distance_squared_to(cand["pos"])
				if d2 <= best_d2:
					best_d2 = d2
					next_id = cid
					next_pos = cand["pos"]
		else:
			for u in units.get_all_units():
				var uid: int = int(u["id"])
				if not u["alive"] or not _are_hostile(attacker_faction, str(u["faction"])) or _chain_visited.has(uid):
					continue
				if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
					continue
				if units.is_unit_stealthed_from(u, attacker_faction):
					continue
				if not t_layers.has(str(u.get("domain", "ground"))):
					continue
				var d2_fb: float = cur_pos.distance_squared_to(u["pos"])
				if d2_fb <= best_d2:
					best_d2 = d2_fb
					next_id = uid
					next_pos = u["pos"]
		if next_id < 0:
			break
		_chain_visited[next_id] = true
		var target_u: Dictionary = units.get_unit(next_id)
		var dmg_c: float = float(reg.call("compute_damage", weapon_id, str(target_u["armor"]), 0.0)) * hop_mult
		if not s_effect.is_empty() and s_dur > 0.0:
			units.apply_status_effect(next_id, s_effect, s_dur * falloff, s_dps)
		if units.apply_damage(next_id, dmg_c, true, prone_mult) and owner_id > 0:
			units.award_xp(owner_id, int(target_u.get("xp_value", 50)))
		if effects != null:
			effects.spawn_beam(cur_pos, next_pos, p["color"], 0.26, 2.2)
			effects.spawn_spark(next_pos, p["color"])
		cur_pos = next_pos


func _apply_splash_units(
	impact_pos: Vector2,
	splash: float,
	weapon_id: String,
	attacker_faction: String,
	owner_id: int,
	dmg_mult: float,
	prone_mult: float,
	reg: Node,
	units: UnitManager,
	spatial_hash: SpatialHash2D,
	target_layers: Array,
	s_effect: String = "",
	s_dur: float = 0.0,
	s_dps: float = 0.0
) -> void:
	if spatial_hash != null:
		spatial_hash.query_radius(impact_pos, splash + 0.65, _splash_candidates)
		for cid in _splash_candidates:
			var u: Dictionary = units.get_unit(cid)
			if u.is_empty() or not u["alive"] or not _are_hostile(attacker_faction, str(u["faction"])):
				continue
			if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
				continue
			if not target_layers.has(str(u.get("domain", "ground"))):
				continue
			_damage_splash_target(
				u, impact_pos, splash, weapon_id, owner_id, dmg_mult, prone_mult, reg, units,
				s_effect, s_dur, s_dps
			)
		return
	for u in units.get_all_units():
		if not u["alive"] or not _are_hostile(attacker_faction, str(u["faction"])):
			continue
		if int(u.get("inside_transport", -1)) >= 0 or int(u.get("garrisoned_in", -1)) >= 0:
			continue
		if not target_layers.has(str(u.get("domain", "ground"))):
			continue
		_damage_splash_target(
			u, impact_pos, splash, weapon_id, owner_id, dmg_mult, prone_mult, reg, units,
			s_effect, s_dur, s_dps
		)


func _damage_splash_target(
	u: Dictionary,
	impact_pos: Vector2,
	splash: float,
	weapon_id: String,
	owner_id: int,
	dmg_mult: float,
	prone_mult: float,
	reg: Node,
	units: UnitManager,
	s_effect: String = "",
	s_dur: float = 0.0,
	s_dps: float = 0.0
) -> void:
	var d: float = impact_pos.distance_to(u["pos"])
	if d > splash + float(u["radius"]):
		return
	var ratio_u: float = d / maxf(0.2, splash)
	var u_armor: String = str(u["armor"])
	var dmg: float = float(reg.call("compute_damage", weapon_id, u_armor, ratio_u)) * dmg_mult
	if not s_effect.is_empty() and s_dur > 0.0:
		units.apply_status_effect(int(u["id"]), s_effect, s_dur, s_dps)
	if units.apply_damage(int(u["id"]), dmg, true, prone_mult) and owner_id > 0:
		units.award_xp(owner_id, int(u.get("xp_value", 50)))


func _are_hostile(fac_a: String, fac_b: String) -> bool:
	var gm: Node = Services.game_manager(self)
	if gm != null and gm.has_method("are_hostile"):
		return bool(gm.call("are_hostile", fac_a, fac_b))
	if fac_a.is_empty() or fac_b.is_empty() or fac_a == "neutral" or fac_b == "neutral":
		return false
	return fac_a != fac_b

