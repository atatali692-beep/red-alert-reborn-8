class_name EffectManager
extends Node
## Priority-tiered pooled visual effects manager (512 scaled slots) for muzzle
## flashes, sparks, explosions, shockwaves, smoke puffs, chained beam arcs,
## missile smoke trails, heal pulses, order rings, craters, and death decals.

const MAX_EFFECTS: int = 512
const MAX_CRATERS: int = 96
const MAX_DEATH_DECALS: int = 96
const DAMAGE_VFX_INTERVAL: float = 0.22
const POOL_PRIORITY_CAP: int = 384

const PRIO_AMBIENT: int = 0
const PRIO_COMBAT: int = 1
const PRIO_CRITICAL: int = 2

var _effects: Array[Dictionary] = []
var _craters: Array[Dictionary] = []
var _death_decals: Array[Dictionary] = []
var _next_crater_idx: int = 0
var _next_decal_idx: int = 0
var _damage_vfx_timer: float = 0.0
var _damage_vfx_phase: int = 0
var _evicted_count: int = 0
var _dropped_count: int = 0


func _ready() -> void:
	_effects.clear()
	for i in range(MAX_EFFECTS):
		_effects.append({
			"active": false,
			"kind": "explosion",
			"pos": Vector2.ZERO,
			"from_pos": Vector2.ZERO,
			"to_pos": Vector2.ZERO,
			"width": 2.4,
			"altitude": 0.0,
			"age": 0.0,
			"lifetime": 0.5,
			"scale": 1.0,
			"color": Color.ORANGE,
			"priority": PRIO_COMBAT,
		})
	_craters.clear()
	_death_decals.clear()


func clear() -> void:
	for e in _effects:
		e["active"] = false
	_craters.clear()
	_death_decals.clear()
	_next_crater_idx = 0
	_next_decal_idx = 0
	_damage_vfx_timer = 0.0
	_damage_vfx_phase = 0
	_evicted_count = 0
	_dropped_count = 0


func get_effects() -> Array[Dictionary]:
	return _effects


func get_craters() -> Array[Dictionary]:
	return _craters


func get_death_decals() -> Array[Dictionary]:
	return _death_decals


func get_active_effect_count() -> int:
	var count: int = 0
	for e in _effects:
		if bool(e["active"]):
			count += 1
	return count


func get_pool_stats() -> Dictionary:
	var active: int = 0
	var ambient: int = 0
	var combat: int = 0
	var critical: int = 0
	for e in _effects:
		if not bool(e["active"]):
			continue
		active += 1
		var pr: int = int(e.get("priority", PRIO_COMBAT))
		if pr <= PRIO_AMBIENT:
			ambient += 1
		elif pr == PRIO_COMBAT:
			combat += 1
		else:
			critical += 1
	return {
		"capacity": MAX_EFFECTS,
		"priority_cap": POOL_PRIORITY_CAP,
		"active": active,
		"ambient": ambient,
		"combat": combat,
		"critical": critical,
		"evicted": _evicted_count,
		"dropped": _dropped_count,
	}


func spawn_muzzle_flash(pos: Vector2, color: Color) -> void:
	_spawn("muzzle", pos, 0.11, 0.65, color, PRIO_COMBAT)


func spawn_spark(pos: Vector2, color: Color) -> void:
	_spawn("spark", pos, 0.18, 0.45, color, PRIO_COMBAT)


func spawn_missile_trail(pos: Vector2, color: Color = Color(0.88, 0.90, 0.94, 0.55)) -> void:
	if get_active_effect_count() >= POOL_PRIORITY_CAP:
		return
	_spawn("missile_trail", pos, 0.42, 0.35, color, PRIO_AMBIENT)


func spawn_water_wake(pos: Vector2, scale: float = 0.65) -> void:
	if get_active_effect_count() >= POOL_PRIORITY_CAP:
		return
	_spawn("water_wake", pos, 0.55, scale, Color(0.58, 0.92, 1.0, 0.62), PRIO_AMBIENT)


func spawn_heal_pulse(pos: Vector2) -> void:
	_spawn("heal_pulse", pos, 0.55, 0.9, Color(0.22, 0.92, 0.58, 0.85), PRIO_COMBAT)


func spawn_beam(
	from_pos: Vector2,
	to_pos: Vector2,
	color: Color,
	lifetime: float = 0.24,
	width: float = 2.8
) -> void:
	var slot: Dictionary = _acquire_slot(PRIO_CRITICAL)
	if slot.is_empty():
		return
	slot["active"] = true
	slot["kind"] = "beam"
	slot["pos"] = (from_pos + to_pos) * 0.5
	slot["from_pos"] = from_pos
	slot["to_pos"] = to_pos
	slot["width"] = width
	slot["age"] = 0.0
	slot["lifetime"] = lifetime
	slot["scale"] = 1.0
	slot["color"] = color
	slot["priority"] = PRIO_CRITICAL


func spawn_explosion(pos: Vector2, scale: float, tint: Color = Color(1.0, 0.52, 0.12)) -> void:
	_spawn("explosion", pos, 0.52, scale, tint, PRIO_CRITICAL)
	_spawn("shockwave", pos, 0.42, scale * 1.35, Color(1.0, 0.85, 0.5), PRIO_CRITICAL)
	if get_active_effect_count() < POOL_PRIORITY_CAP:
		_spawn("smoke", pos + Vector2(0.0, -0.15), 1.15, scale * 1.1, Color(0.18, 0.18, 0.2), PRIO_AMBIENT)


func spawn_air_crash(
	pos: Vector2,
	altitude: float = 1.75,
	scale: float = 1.0,
	tint: Color = Color(0.95, 0.45, 0.16)
) -> void:
	var slot: Dictionary = _acquire_slot(PRIO_CRITICAL)
	if slot.is_empty():
		spawn_explosion(pos, 1.15 * scale, tint)
		spawn_crater(pos, 0.85 * scale)
		return
	slot["active"] = true
	slot["kind"] = "air_crash"
	slot["pos"] = pos
	slot["altitude"] = maxf(0.5, altitude)
	slot["age"] = 0.0
	slot["lifetime"] = clampf(0.55 + altitude * 0.22, 0.65, 1.25)
	slot["scale"] = scale
	slot["color"] = tint
	slot["priority"] = PRIO_CRITICAL


func spawn_crater(pos: Vector2, scale: float) -> void:
	var crater := {"pos": pos, "scale": scale}
	if _craters.size() < MAX_CRATERS:
		_craters.append(crater)
	else:
		_craters[_next_crater_idx] = crater
		_next_crater_idx = (_next_crater_idx + 1) % MAX_CRATERS


func spawn_death_decal(pos: Vector2, dir_idx: int, is_aegis: bool, crushed: bool) -> void:
	var decal := {
		"pos": pos,
		"dir_idx": dir_idx % 8,
		"is_aegis": is_aegis,
		"crushed": crushed,
		"age": 0.0,
		"lifetime": 18.0,
	}
	if _death_decals.size() < MAX_DEATH_DECALS:
		_death_decals.append(decal)
	else:
		_death_decals[_next_decal_idx] = decal
		_next_decal_idx = (_next_decal_idx + 1) % MAX_DEATH_DECALS


func spawn_crush_puff(pos: Vector2) -> void:
	_spawn("crush_puff", pos, 0.48, 0.68, Color(0.68, 0.18, 0.16, 0.9), PRIO_COMBAT)


func spawn_damage_fire(pos: Vector2, scale: float) -> void:
	_spawn("fire", pos, 0.62, scale, Color(1.0, 0.56, 0.14), PRIO_AMBIENT)


func spawn_damage_smoke(pos: Vector2, scale: float) -> void:
	_spawn("smoke", pos, 1.35, scale, Color(0.22, 0.22, 0.24), PRIO_AMBIENT)


func spawn_command_ring(pos: Vector2, is_attack: bool) -> void:
	var col: Color = Color(0.95, 0.28, 0.24) if is_attack else Color(0.32, 0.82, 0.98)
	_spawn("order_ring", pos, 0.55, 1.0, col, PRIO_COMBAT)


func step(dt: float) -> void:
	for e in _effects:
		if not bool(e["active"]):
			continue
		e["age"] = float(e["age"]) + dt
		if float(e["age"]) >= float(e["lifetime"]):
			var kind_done: String = str(e["kind"])
			var pos_done: Vector2 = e["pos"]
			var sc_done: float = float(e["scale"])
			var col_done: Color = e["color"]
			e["active"] = false
			if kind_done == "air_crash":
				spawn_explosion(pos_done, 1.15 * sc_done, col_done)
				spawn_crater(pos_done, 0.85 * sc_done)
	var i: int = _death_decals.size() - 1
	while i >= 0:
		var d: Dictionary = _death_decals[i]
		d["age"] = float(d["age"]) + dt
		if float(d["age"]) >= float(d["lifetime"]):
			_death_decals.remove_at(i)
			_next_decal_idx = mini(_next_decal_idx, maxi(0, _death_decals.size() - 1))
		i -= 1


func step_damage_vfx(dt: float, units: UnitManager, buildings: BuildingManager) -> void:
	_damage_vfx_timer += dt
	if _damage_vfx_timer < DAMAGE_VFX_INTERVAL:
		return
	_damage_vfx_timer = 0.0
	_damage_vfx_phase += 1
	# Preserve >=25% of the pool for active combat explosions, beams, and muzzle flashes
	if get_active_effect_count() >= POOL_PRIORITY_CAP:
		return
	var phase_f: float = float(_damage_vfx_phase % 5) - 2.0
	var drift := Vector2(phase_f * 0.14, -0.18)
	if buildings != null:
		for b in buildings.get_all_buildings():
			if not b["alive"]:
				continue
			var ratio_b: float = float(b["hp"]) / maxf(1.0, float(b["max_hp"]))
			if ratio_b >= 0.55:
				continue
			var bp: Vector2 = Vector2(b["pos"]) + drift
			spawn_damage_smoke(bp + Vector2(0.0, -0.15), 0.72)
			if ratio_b < 0.35:
				spawn_damage_fire(bp + Vector2(-drift.x * 0.5, 0.05), 0.58)
	if units != null:
		for u in units.get_all_units():
			if not u["alive"] or str(u["category"]) != "vehicle":
				continue
			var ratio_u: float = float(u["hp"]) / maxf(1.0, float(u["max_hp"]))
			if ratio_u < 0.45 and ((int(u["id"]) + _damage_vfx_phase) % 2 == 0):
				spawn_damage_smoke(Vector2(u["pos"]) + drift * 0.5, 0.42)


func _spawn(
	kind: String,
	pos: Vector2,
	lifetime: float,
	scale: float,
	color: Color,
	priority: int = PRIO_COMBAT
) -> void:
	var slot: Dictionary = _acquire_slot(priority)
	if slot.is_empty():
		return
	slot["active"] = true
	slot["kind"] = kind
	slot["pos"] = pos
	slot["age"] = 0.0
	slot["lifetime"] = lifetime
	slot["scale"] = scale
	slot["color"] = color
	slot["priority"] = priority


func _acquire_slot(priority: int) -> Dictionary:
	var evict_idx: int = -1
	var evict_age: float = -1.0
	for i in range(_effects.size()):
		var e: Dictionary = _effects[i]
		if not bool(e["active"]):
			return e
		var e_prio: int = int(e.get("priority", PRIO_COMBAT))
		if e_prio < priority:
			var age_ratio: float = float(e["age"]) / maxf(0.01, float(e["lifetime"]))
			if age_ratio > evict_age:
				evict_age = age_ratio
				evict_idx = i
	if evict_idx >= 0:
		_evicted_count += 1
		return _effects[evict_idx]
	_dropped_count += 1
	return {}
