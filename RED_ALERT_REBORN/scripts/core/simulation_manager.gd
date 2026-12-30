class_name SimulationManager
extends Node
## Centralized fixed-tick RTS simulation orchestrator.
## Supports live runtime switching between 20 Hz, 30 Hz, and 60 Hz for benchmarking.

signal tick_completed(tick_index: int, tick_ms: float)

const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var accumulator: float = 0.0
var tick_count: int = 0
var last_tick_ms: float = 0.0
var avg_tick_ms: float = 0.0
var peak_tick_ms: float = 0.0
var last_spatial_checks: int = 0
var interpolation_alpha: float = 0.0

var spatial_hash: SpatialHash2D = SpatialHash2D.new(3.5)

var world: WorldManager
var units: UnitManager
var buildings: BuildingManager
var projectiles: ProjectileManager
var effects: EffectManager
var combat: CombatManager
var ai: AIManager
var resources: ResourceManager
var production: ProductionManager
var fog: FogManager
var command_bus: CommandBus = null
var stats: StatsTracker = null
var audio: AudioManager = null
var pathfinder: PathfindingManager = null
var extra_ais: Array[AIManager] = []


func setup(
	p_world: WorldManager,
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_projectiles: ProjectileManager,
	p_effects: EffectManager,
	p_combat: CombatManager,
	p_ai: AIManager,
	p_resources: ResourceManager = null,
	p_production: ProductionManager = null,
	p_fog: FogManager = null
) -> void:
	world = p_world
	units = p_units
	buildings = p_buildings
	projectiles = p_projectiles
	effects = p_effects
	combat = p_combat
	ai = p_ai
	resources = p_resources
	production = p_production
	fog = p_fog
	if world != null and not world.bridge_state_changed.is_connected(_on_bridge_state_changed):
		world.bridge_state_changed.connect(_on_bridge_state_changed)


func set_runtime_services(
	p_command_bus: CommandBus,
	p_stats: StatsTracker = null,
	p_audio: AudioManager = null
) -> void:
	command_bus = p_command_bus
	stats = p_stats
	audio = p_audio


func set_pathfinder(p_pathfinder: PathfindingManager) -> void:
	pathfinder = p_pathfinder


func advance(delta: float) -> void:
	var gm: Node = Services.game_manager(self)
	if gm == null or not bool(gm.call("is_running")):
		return
	var hz: int = maxi(10, int(gm.get("sim_hz")))
	var step: float = 1.0 / float(hz)
	var spd: float = float(gm.get("game_speed"))
	accumulator += minf(delta * spd, 0.25)

	var max_substeps: int = 4
	var steps_done: int = 0
	while accumulator >= step and steps_done < max_substeps:
		run_single_tick(step)
		accumulator -= step
		steps_done += 1

	interpolation_alpha = clampf(accumulator / step, 0.0, 1.0)


func run_single_tick(dt: float) -> void:
	var start_usec: int = Time.get_ticks_usec()
	tick_count += 1

	# Flush deterministic queued player/AI commands before movement & combat
	if command_bus != null:
		command_bus.flush(tick_count)

	# Rebuild spatial hash once per tick for O(1) neighbor queries across combat & steering
	spatial_hash.clear()
	var unit_list: Array[Dictionary] = units.get_all_units()
	for u in unit_list:
		if u["alive"] and int(u.get("garrisoned_in", -1)) < 0 and int(u.get("inside_transport", -1)) < 0:
			spatial_hash.insert(int(u["id"]), u["pos"])

	ai.step(dt, tick_count)
	for x_ai in extra_ais:
		if x_ai != null:
			x_ai.step(dt, tick_count)
	units.step_sonar_detection(dt)
	units.step_movement(dt, world, spatial_hash, buildings)
	buildings.step_status_effects(dt)
	buildings.step_visual_anims(dt)
	buildings.step_tech_hospitals(dt, units)
	last_spatial_checks = combat.step(
		dt, tick_count, units, buildings, projectiles, effects, spatial_hash, world, fog
	)
	projectiles.step(dt, units, buildings, effects, spatial_hash, world)
	if resources != null:
		resources.step(dt, world, units, buildings)
		buildings.step_repairs(dt, resources)
		buildings.step_repair_depots(dt, units, resources, effects)
	if production != null and resources != null:
		production.step(dt, world, units, buildings, resources)
	if pathfinder != null:
		pathfinder.flush_budget()
	if fog != null:
		fog.step(dt, units, buildings, Services.player_faction(self))
		if tick_count % 15 == 0:
			var gm_fog: Node = Services.game_manager(self)
			if gm_fog != null and gm_fog.has_method("get_ai_commander_ids"):
				var ai_ids: Array = gm_fog.call("get_ai_commander_ids")
				for aid in ai_ids:
					fog.update_faction_vision(str(aid), units, buildings)
			else:
				fog.update_faction_vision(Services.enemy_faction(self), units, buildings)
	if stats != null:
		stats.step(dt)
	if audio != null:
		audio.step(dt)
	effects.step_damage_vfx(dt, units, buildings)
	effects.step(dt)
	_check_victory_conditions()

	var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	last_tick_ms = elapsed_ms
	avg_tick_ms = lerpf(avg_tick_ms, elapsed_ms, 0.12)
	if elapsed_ms > peak_tick_ms:
		peak_tick_ms = elapsed_ms
	tick_completed.emit(tick_count, elapsed_ms)


func reset_benchmark() -> void:
	avg_tick_ms = last_tick_ms
	peak_tick_ms = last_tick_ms


func set_extra_ais(list: Array[AIManager]) -> void:
	extra_ais = list


func _check_victory_conditions() -> void:
	var gm: Node = Services.game_manager(self)
	if gm == null:
		return
	var player_f: String = str(gm.get("player_faction"))
	var p_total: int = units.count_alive(player_f) + buildings.count_alive(player_f)
	if p_total == 0:
		gm.call("set_state", GameManagerScript.GameState.DEFEAT)
		return
	var rival_alive: bool = false
	if gm.has_method("get_ai_commander_ids"):
		var ai_ids: Array = gm.call("get_ai_commander_ids")
		for aid in ai_ids:
			var af: String = str(aid)
			if units.count_alive(af) + buildings.count_alive(af) > 0:
				rival_alive = true
				break
	else:
		var enemy_f: String = str(gm.get("enemy_faction"))
		rival_alive = (units.count_alive(enemy_f) + buildings.count_alive(enemy_f)) > 0
	if not rival_alive:
		gm.call("set_state", GameManagerScript.GameState.VICTORY)


func _on_bridge_state_changed(cell: Vector2i, _intact: bool) -> void:
	if pathfinder != null:
		pathfinder.on_bridge_state_changed(cell, _intact)
