class_name CombatManager
extends Node
## Manages staggered target acquisition via SpatialHash2D, turret tracking,
## elevation high-ground bonuses, multi-shot bursts, veterancy scaling, and firing.

const HIGH_GROUND_RANGE_MULT: float = 1.12
const HIGH_GROUND_DAMAGE_MULT: float = 1.12

var _scan_candidates: Array[int] = []


func step(
	dt: float,
	tick_index: int,
	units: UnitManager,
	buildings: BuildingManager,
	projectiles: ProjectileManager,
	effects: EffectManager,
	spatial_hash: SpatialHash2D,
	world_ref: WorldManager = null,
	fog_ref: FogManager = null
) -> int:
	var total_checks: int = 0
	var all_units: Array[Dictionary] = units.get_all_units()
	var all_buildings: Array[Dictionary] = buildings.get_all_buildings()

	var w_ref: WorldManager = world_ref
	if w_ref == null and get_parent() != null:
		w_ref = get_parent().get_node_or_null("WorldManager") as WorldManager

	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog_ref != null and fog_ref.enabled

	for b in all_buildings:
		if b["alive"]:
			b["hit_flash"] = maxf(0.0, float(b["hit_flash"]) - dt)

	var reg: Node = Services.data_registry(self)
	if reg == null:
		return 0

	total_checks += _step_defense_buildings(
		dt, tick_index, units, buildings, projectiles, effects, spatial_hash, reg, w_ref, fog_ref
	)

	for u in all_units:
		if not u["alive"] or int(u.get("garrisoned_in", -1)) >= 0 or int(u.get("inside_transport", -1)) >= 0:
			continue
		if float(u.get("emp_timer", 0.0)) > 0.0:
			continue
		var weapon_id: String = str(u["weapon_id"])
		if weapon_id.is_empty():
			continue
		var primary_weapon: Dictionary = reg.call("get_weapon", weapon_id)
		if primary_weapon.is_empty():
			continue
		var sec_wid: String = str(u.get("secondary_weapon_id", ""))
		var sec_weapon: Dictionary = reg.call("get_weapon", sec_wid) if not sec_wid.is_empty() else {}
		var weapon: Dictionary = primary_weapon

		var u_is_air: bool = str(u.get("domain", "ground")) == "air"
		if u_is_air:
			var air_st: String = str(u.get("air_state", "airborne"))
			if air_st == "parked" or air_st == "rearming" or air_st == "returning":
				continue
			if int(u.get("max_ammo", 0)) > 0 and int(u.get("ammo", 0)) <= 0:
				units.send_aircraft_to_rearm(int(u["id"]), buildings)
				continue

		var uid: int = int(u["id"])
		var pos: Vector2 = u["pos"]
		var faction: String = str(u["faction"])
		var sight_w: float = float(u["sight_range"])
		var state: String = str(u["state"])
		var stance: String = str(u.get("stance", "guard"))

		var target_friendly: bool = bool(primary_weapon.get("target_friendly", false))

		# Validate current target
		var t_kind: String = str(u["target_kind"])
		var t_id: int = int(u["target_id"])
		var target_pos := Vector2.ZERO
		var target_alt: float = 0.0
		var target_valid: bool = false

		if t_kind == "ground" and state == "force_fire":
			var ff_w: Dictionary = _pick_weapon_for_domain(primary_weapon, sec_weapon, "ground")
			if not ff_w.is_empty():
				weapon = ff_w
				target_pos = u.get("target_ground_pos", pos)
				target_alt = 0.0
				target_valid = true
			else:
				u["target_kind"] = ""
				u["target_id"] = -1
				u["state"] = "guard"
		elif not t_kind.is_empty() and t_id >= 0:
			if t_kind == "unit":
				var tu: Dictionary = units.get_unit(t_id)
				if not tu.is_empty() and tu["alive"] and int(tu.get("inside_transport", -1)) < 0 and int(tu.get("garrisoned_in", -1)) < 0:
					var hidden_u: bool = not target_friendly and units.is_unit_stealthed_from(tu, faction)
					var fac_ok: bool = (
						(str(tu["faction"]) == faction and float(tu["hp"]) < float(tu["max_hp"]) - 0.5)
						if target_friendly
						else _are_hostile(faction, str(tu["faction"]))
					)
					var chosen_w: Dictionary = _pick_weapon_for_domain(
						primary_weapon, sec_weapon, str(tu.get("domain", "ground"))
					)
					if fac_ok and not hidden_u and not chosen_w.is_empty():
						weapon = chosen_w
						target_pos = tu["pos"]
						target_alt = float(tu.get("altitude", 0.0))
						target_valid = true
			elif t_kind == "building" and not target_friendly:
				var ground_w: Dictionary = _pick_weapon_for_domain(primary_weapon, sec_weapon, "ground")
				var tb: Dictionary = buildings.get_building(t_id)
				var tb_fac: String = str(tb.get("faction", "")) if not tb.is_empty() else ""
				var tb_hostile: bool = _are_hostile(faction, tb_fac)
				if not tb_hostile and tb_fac == "neutral":
					var tb_gfac: String = str(tb.get("garrison_faction", ""))
					tb_hostile = _are_hostile(faction, tb_gfac)
				if not ground_w.is_empty() and not tb.is_empty() and tb["alive"] and tb_hostile:
					weapon = ground_w
					target_pos = tb["pos"]
					target_alt = 0.0
					target_valid = true
			if not target_valid:
				u["target_kind"] = ""
				u["target_id"] = -1
				u["burst_remaining"] = 0
				if state == "attack":
					u["state"] = "guard"

		# Staggered auto-acquire scan (every 4 ticks per unit slice)
		if not target_valid and (state == "idle" or state == "guard" or state == "attack_move"):
			if (uid + tick_index) % 4 == 0:
				var best_d: float = sight_w * sight_w
				var checks: int = spatial_hash.query_radius(pos, sight_w, _scan_candidates)
				total_checks += checks
				for cid in _scan_candidates:
					if cid == uid:
						continue
					var cand: Dictionary = units.get_unit(cid)
					if cand.is_empty() or not cand["alive"] or int(cand.get("inside_transport", -1)) >= 0 or int(cand.get("garrisoned_in", -1)) >= 0:
						continue
					if target_friendly:
						if str(cand["faction"]) != faction or str(cand["category"]) != "infantry":
							continue
						if float(cand["hp"]) >= float(cand["max_hp"]) - 0.5:
							continue
					else:
						if not _are_hostile(faction, str(cand["faction"])):
							continue
						if units.is_unit_stealthed_from(cand, faction):
							continue
						if _pick_weapon_for_domain(primary_weapon, sec_weapon, str(cand.get("domain", "ground"))).is_empty():
							continue
						if use_fog and faction == player_f and not fog_ref.is_visible_world(cand["pos"]):
							continue
					var d2: float = pos.distance_squared_to(cand["pos"])
					if d2 < best_d:
						best_d = d2
						t_kind = "unit"
						t_id = cid
						target_pos = cand["pos"]
						target_alt = float(cand.get("altitude", 0.0))
						target_valid = true
						weapon = _pick_weapon_for_domain(primary_weapon, sec_weapon, str(cand.get("domain", "ground")))
						if weapon.is_empty():
							weapon = primary_weapon
				# Fallback to visible enemy buildings if unit can target ground layer
				var bld_w: Dictionary = _pick_weapon_for_domain(primary_weapon, sec_weapon, "ground")
				if not target_valid and not target_friendly and not bld_w.is_empty():
					for b in all_buildings:
						if not b["alive"]:
							continue
						var b_fac: String = str(b["faction"])
						if b_fac == "neutral":
							var g_fac_b: String = str(b.get("garrison_faction", ""))
							if not _are_hostile(faction, g_fac_b):
								continue
						elif not _are_hostile(faction, b_fac):
							continue
						if use_fog and faction == player_f and not fog_ref.is_explored_world(b["pos"]):
							continue
						if not u_is_air and w_ref != null and not w_ref.has_line_of_sight(pos, b["pos"]):
							continue
						var d2b: float = pos.distance_squared_to(b["pos"])
						if d2b < best_d:
							best_d = d2b
							t_kind = "building"
							t_id = int(b["id"])
							target_pos = b["pos"]
							target_alt = 0.0
							target_valid = true
							weapon = bld_w
				if target_valid:
					u["target_kind"] = t_kind
					u["target_id"] = t_id

		if not target_valid:
			continue

		var base_range: float = float(weapon.get("range", 5.0))

		var high_ground: bool = false
		if w_ref != null:
			high_ground = (
				w_ref.get_elevation_at_world(pos) > w_ref.get_elevation_at_world(target_pos)
			)
		var range_w: float = base_range * (HIGH_GROUND_RANGE_MULT if high_ground else 1.0)

		var to_target: Vector2 = target_pos - pos
		var dist: float = to_target.length()
		var desired_angle: float = to_target.angle()
		var turn_spd: float = float(u["turn_rate"])
		if bool(u["has_turret"]):
			turn_spd = float(u["turret_turn_rate"])
		var diff: float = wrapf(desired_angle - float(u["turret_angle"]), -PI, PI)
		var max_step: float = turn_spd * dt
		if absf(diff) <= max_step:
			u["turret_angle"] = desired_angle
		else:
			u["turret_angle"] = float(u["turret_angle"]) + signf(diff) * max_step

		if not bool(u["has_turret"]):
			u["facing"] = u["turret_angle"]

		var has_los: bool = u_is_air or target_alt > 0.15 or w_ref == null or w_ref.has_line_of_sight(pos, target_pos)
		# Explicit attack order moves unit closer if outside weapon range or blocked by cliff
		if dist > range_w or not has_los:
			u["burst_remaining"] = 0
			if (state == "attack" or state == "force_fire") and stance != "hold" and (u["path"] as PackedVector2Array).is_empty():
				var approach_dir: Vector2 = (pos - target_pos).normalized()
				var stand_off: Vector2 = target_pos + approach_dir * (range_w * 0.82)
				if u_is_air:
					u["path"] = PackedVector2Array([pos, stand_off])
					u["path_index"] = 1
					u["move_goal"] = stand_off
					if str(u.get("air_state", "")) == "circling":
						u["air_state"] = "airborne"
				elif w_ref != null:
					u["path"] = w_ref.find_path(pos, stand_off)
					u["path_index"] = 1 if (u["path"] as PackedVector2Array).size() > 1 else 0
			continue
		elif state == "attack" or state == "attack_move" or state == "force_fire":
			# Hold position once inside effective firing envelope
			if dist <= range_w * 0.92 and (state == "attack" or state == "force_fire"):
				u["path"] = PackedVector2Array()
				u["path_index"] = 0

		var min_range_w: float = float(weapon.get("min_range", 0.0))
		if dist < min_range_w:
			u["burst_remaining"] = 0
			continue
		var must_stop: bool = bool(weapon.get("must_stop_to_fire", false)) or not bool(weapon.get("fire_on_move", true))
		if must_stop and (u["vel"] as Vector2).length_squared() > 0.08:
			continue

		if absf(diff) >= 0.35:
			continue

		var burst_rem: int = int(u.get("burst_remaining", 0))
		var burst_wait: float = float(u.get("burst_timer", 0.0))
		var should_fire: bool = false
		var starting_burst: bool = false

		if burst_rem > 0 and burst_wait <= 0.0:
			should_fire = true
			u["burst_remaining"] = burst_rem - 1
			u["burst_timer"] = float(weapon.get("burst_delay", 0.12))
		elif float(u["cooldown"]) <= 0.0:
			should_fire = true
			starting_burst = true

		if not should_fire:
			continue

		if starting_burst:
			var rate_mult: float = units.get_fire_rate_multiplier(uid)
			u["cooldown"] = float(weapon.get("cooldown", 1.5)) * rate_mult
			var burst_total: int = maxi(1, int(weapon.get("burst", 1)))
			if burst_total > 1:
				u["burst_remaining"] = burst_total - 1
				u["burst_timer"] = float(weapon.get("burst_delay", 0.12))

		u["recoil"] = 1.0
		var rev_on_fire: float = float(u.get("stealth_reveal_on_fire", 0.0))
		if rev_on_fire > 0.0:
			u["stealth_reveal_timer"] = maxf(float(u.get("stealth_reveal_timer", 0.0)), rev_on_fire)
		var muzzle_dir: Vector2 = Vector2.from_angle(float(u["turret_angle"]))
		var muzzle_offset: Vector2 = muzzle_dir * (float(u["radius"]) * 1.15)
		var muzzle_pos: Vector2 = pos + muzzle_offset
		var dmg_mult: float = units.get_damage_multiplier(uid)
		if high_ground:
			dmg_mult *= HIGH_GROUND_DAMAGE_MULT
		projectiles.spawn(
			muzzle_pos,
			target_pos,
			t_kind,
			t_id,
			faction,
			weapon,
			uid,
			dmg_mult,
			float(u.get("altitude", 0.0)),
			target_alt
		)
		effects.spawn_muzzle_flash(muzzle_pos, Color(str(weapon.get("muzzle_color", "#FBBF24"))))
		if u_is_air:
			var max_a: int = int(u.get("max_ammo", 0))
			if max_a > 0:
				var rem_a: int = maxi(0, int(u.get("ammo", max_a)) - 1)
				u["ammo"] = rem_a
				if rem_a <= 0:
					units.send_aircraft_to_rearm(uid, buildings)

	return total_checks


func _step_defense_buildings(
	dt: float,
	tick_index: int,
	units: UnitManager,
	buildings: BuildingManager,
	projectiles: ProjectileManager,
	effects: EffectManager,
	spatial_hash: SpatialHash2D,
	reg: Node,
	w_ref: WorldManager = null,
	fog_ref: FogManager = null
) -> int:
	var checks: int = 0
	var pwr_cache: Dictionary = {}
	var player_f: String = Services.player_faction(self)
	var use_fog: bool = fog_ref != null and fog_ref.enabled
	for b in buildings.get_all_buildings():
		if not b["alive"]:
			continue
		var occ: Array = b.get("garrison_occupants", [])
		if not occ.is_empty():
			checks += _step_garrison_fire(
				b, occ, dt, units, projectiles, effects, spatial_hash, reg, w_ref, fog_ref, player_f, use_fog
			)
		var weapon_id: String = str(b.get("weapon_id", ""))
		if weapon_id.is_empty():
			continue
		var cd: float = maxf(0.0, float(b.get("cooldown", 0.0)) - dt)
		b["cooldown"] = cd

		var faction: String = str(b["faction"])
		if not pwr_cache.has(faction):
			pwr_cache[faction] = bool(buildings.get_power_balance(faction)["low_power"])
		if float(b.get("emp_timer", 0.0)) > 0.0:
			continue
		# Classic RA2 rule: powered base defenses go offline under low power
		if int(b.get("power_delta", 0)) < 0 and bool(pwr_cache[faction]):
			continue
		if cd > 0.0:
			continue

		var bid: int = int(b["id"])
		if (bid + tick_index) % 2 != 0:
			continue

		var weapon: Dictionary = reg.call("get_weapon", weapon_id)
		if weapon.is_empty():
			continue
		var pos: Vector2 = b["pos"]
		var range_w: float = float(weapon.get("range", 7.0))
		var min_r_b: float = float(weapon.get("min_range", 0.0))
		var min_r_b2: float = min_r_b * min_r_b
		var b_layers: Array = weapon.get("target_layers", ["ground"])
		checks += spatial_hash.query_radius(pos, range_w, _scan_candidates)
		var best_id: int = -1
		var best_d2: float = range_w * range_w
		var best_pos := Vector2.ZERO
		var best_alt: float = 0.0
		for cid in _scan_candidates:
			var cand: Dictionary = units.get_unit(cid)
			if cand.is_empty() or not cand["alive"] or not _are_hostile(faction, str(cand["faction"])):
				continue
			if int(cand.get("inside_transport", -1)) >= 0 or int(cand.get("garrisoned_in", -1)) >= 0 or units.is_unit_stealthed_from(cand, faction):
				continue
			var cand_dom: String = str(cand.get("domain", "ground"))
			if not b_layers.has(cand_dom):
				continue
			if use_fog and faction == player_f and not fog_ref.is_visible_world(cand["pos"]):
				continue
			if cand_dom != "air" and w_ref != null and not w_ref.has_line_of_sight(pos, cand["pos"]):
				continue
			var d2: float = pos.distance_squared_to(cand["pos"])
			if d2 < min_r_b2:
				continue
			if d2 < best_d2:
				best_d2 = d2
				best_id = cid
				best_pos = cand["pos"]
				best_alt = float(cand.get("altitude", 0.0))
		if best_id < 0:
			continue

		var desired_b_ang: float = (best_pos - pos).angle()
		var b_turn: float = float(b.get("turret_turn_rate", 4.8)) * dt * 2.0
		var b_diff: float = wrapf(desired_b_ang - float(b["turret_angle"]), -PI, PI)
		if absf(b_diff) <= b_turn:
			b["turret_angle"] = desired_b_ang
		else:
			b["turret_angle"] = float(b["turret_angle"]) + signf(b_diff) * b_turn
			continue
		b["cooldown"] = float(weapon.get("cooldown", 1.35))
		var muzzle_dir: Vector2 = Vector2.from_angle(float(b["turret_angle"]))
		var muzzle_pos: Vector2 = pos + muzzle_dir * 0.65
		projectiles.spawn(muzzle_pos, best_pos, "unit", best_id, faction, weapon, -bid, 1.0, 0.85, best_alt)
		effects.spawn_muzzle_flash(muzzle_pos, Color(str(weapon.get("muzzle_color", "#38BDF8"))))
	return checks


func _step_garrison_fire(
	b: Dictionary,
	occ: Array,
	dt: float,
	units: UnitManager,
	projectiles: ProjectileManager,
	effects: EffectManager,
	spatial_hash: SpatialHash2D,
	reg: Node,
	w_ref: WorldManager,
	fog_ref: FogManager,
	player_f: String,
	use_fog: bool
) -> int:
	var g_cd: float = maxf(0.0, float(b.get("garrison_cooldown", 0.0)) - dt)
	b["garrison_cooldown"] = g_cd
	if g_cd > 0.0:
		return 0
	var g_fac: String = str(b.get("garrison_faction", ""))
	if g_fac.is_empty():
		return 0
	var lead_wid: String = ""
	for entry in occ:
		var wid_e: String = str(entry.get("weapon_id", ""))
		if not wid_e.is_empty():
			lead_wid = wid_e
			break
	if lead_wid.is_empty():
		return 0
	var w_def: Dictionary = reg.call("get_weapon", lead_wid)
	if w_def.is_empty():
		return 0
	var pos: Vector2 = b["pos"]
	var range_g: float = float(w_def.get("range", 4.5)) + 2.0
	var g_layers: Array = w_def.get("target_layers", ["ground"])
	var checks: int = spatial_hash.query_radius(pos, range_g, _scan_candidates)
	var best_id: int = -1
	var best_d2: float = range_g * range_g
	var best_pos := Vector2.ZERO
	var best_alt: float = 0.0
	for cid in _scan_candidates:
		var cand: Dictionary = units.get_unit(cid)
		if cand.is_empty() or not cand["alive"] or not _are_hostile(g_fac, str(cand["faction"])):
			continue
		if int(cand.get("inside_transport", -1)) >= 0 or int(cand.get("garrisoned_in", -1)) >= 0 or units.is_unit_stealthed_from(cand, g_fac):
			continue
		var cand_dom: String = str(cand.get("domain", "ground"))
		if not g_layers.has(cand_dom):
			continue
		if use_fog and g_fac == player_f and not fog_ref.is_visible_world(cand["pos"]):
			continue
		if cand_dom != "air" and w_ref != null and not w_ref.has_line_of_sight(pos, cand["pos"]):
			continue
		var d2: float = pos.distance_squared_to(cand["pos"])
		if d2 < best_d2:
			best_d2 = d2
			best_id = cid
			best_pos = cand["pos"]
			best_alt = float(cand.get("altitude", 0.0))
	if best_id < 0:
		return checks
	var volley_mult: float = 1.25 * (1.0 + 0.18 * float(occ.size() - 1))
	b["garrison_cooldown"] = maxf(0.42, float(w_def.get("cooldown", 0.9)) * 0.85)
	projectiles.spawn(pos, best_pos, "unit", best_id, g_fac, w_def, -int(b["id"]), volley_mult, 0.0, best_alt)
	if effects != null:
		effects.spawn_muzzle_flash(pos + (best_pos - pos).normalized() * 0.7, Color(str(w_def.get("muzzle_color", "#FDE047"))))
	return checks


func _pick_weapon_for_domain(
	primary: Dictionary, secondary: Dictionary, domain: String
) -> Dictionary:
	if (primary.get("target_layers", ["ground"]) as Array).has(domain):
		return primary
	if not secondary.is_empty() and (secondary.get("target_layers", []) as Array).has(domain):
		return secondary
	return {}


func _are_hostile(fac_a: String, fac_b: String) -> bool:
	var gm: Node = Services.game_manager(self)
	if gm != null and gm.has_method("are_hostile"):
		return bool(gm.call("are_hostile", fac_a, fac_b))
	if fac_a.is_empty() or fac_b.is_empty() or fac_a == "neutral" or fac_b == "neutral":
		return false
	return fac_a != fac_b
