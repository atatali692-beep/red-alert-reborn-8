extends Node2D
## Main scene bootstrapper wiring World, Simulation, Units, Buildings,
## Combat, Projectiles, Effects, AI, Camera, Selection, Touch Input, HUD,
## and the Red Alert 2-style Main Menu / Skirmish Setup Lobby.

const GameManagerScript = preload("res://scripts/core/game_manager.gd")

var world: WorldManager
var units: UnitManager
var buildings: BuildingManager
var projectiles: ProjectileManager
var effects: EffectManager
var combat: CombatManager
var ai: AIManager
var sim: SimulationManager
var resources: ResourceManager
var production: ProductionManager
var fog: FogManager
var command_bus: CommandBus
var stats: StatsTracker
var audio: AudioManager
var pathfinder: PathfindingManager
var selection: SelectionManager
var camera: CameraManager
var renderer: IsometricRenderer
var input_layer: CanvasLayer
var input_ctrl: MobileInputController
var hud: HudController
var menu_overlay: MainMenuOverlay
var extra_ais: Array[AIManager] = []

var _map_index: int = 0
var _active_config: Dictionary = {}
var _match_active: bool = false
var _combat_music_timer: float = 0.0
var _music_poll_accum: float = 0.0


func _ready() -> void:
	world = WorldManager.new()
	world.name = "WorldManager"
	add_child(world)

	units = UnitManager.new()
	units.name = "UnitManager"
	add_child(units)

	buildings = BuildingManager.new()
	buildings.name = "BuildingManager"
	add_child(buildings)

	projectiles = ProjectileManager.new()
	projectiles.name = "ProjectileManager"
	add_child(projectiles)

	effects = EffectManager.new()
	effects.name = "EffectManager"
	add_child(effects)

	combat = CombatManager.new()
	combat.name = "CombatManager"
	add_child(combat)

	ai = AIManager.new()
	ai.name = "AIManager"
	add_child(ai)

	sim = SimulationManager.new()
	sim.name = "SimulationManager"
	add_child(sim)

	resources = ResourceManager.new()
	resources.name = "ResourceManager"
	add_child(resources)

	production = ProductionManager.new()
	production.name = "ProductionManager"
	add_child(production)

	fog = FogManager.new()
	fog.name = "FogManager"
	add_child(fog)

	command_bus = CommandBus.new()
	command_bus.name = "CommandBus"
	add_child(command_bus)

	stats = StatsTracker.new()
	stats.name = "StatsTracker"
	add_child(stats)

	audio = AudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)

	pathfinder = PathfindingManager.new()
	pathfinder.name = "PathfindingManager"
	add_child(pathfinder)

	selection = SelectionManager.new()
	selection.name = "SelectionManager"
	add_child(selection)

	camera = CameraManager.new()
	camera.name = "CameraManager"
	camera.enabled = true
	add_child(camera)

	renderer = IsometricRenderer.new()
	renderer.name = "IsometricRenderer"
	add_child(renderer)

	input_layer = CanvasLayer.new()
	input_layer.name = "InputLayer"
	input_layer.layer = 1
	add_child(input_layer)

	input_ctrl = MobileInputController.new()
	input_ctrl.name = "MobileInputController"
	input_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	input_layer.add_child(input_ctrl)

	hud = HudController.new()
	hud.name = "HudController"
	hud.layer = 5
	add_child(hud)

	menu_overlay = MainMenuOverlay.new()
	menu_overlay.name = "MainMenuOverlay"
	menu_overlay.layer = 10
	add_child(menu_overlay)

	units.unit_destroyed.connect(_on_unit_destroyed)
	units.unit_crushed.connect(_on_unit_crushed)
	units.air_unit_crashed.connect(_on_air_unit_crashed)
	buildings.building_destroyed.connect(_on_building_destroyed)
	buildings.building_captured.connect(_on_building_captured)
	production.unit_trained.connect(_on_unit_trained)
	production.building_placed.connect(_on_building_placed)
	production.production_completed.connect(_on_production_completed)
	production.production_failed.connect(_on_production_failed)
	resources.ore_delivered.connect(_on_ore_delivered)
	audio.eva_announced.connect(_on_eva_announced)
	world.bridge_state_changed.connect(_on_bridge_state_changed)
	hud.restart_requested.connect(_start_active_map)
	hud.main_menu_requested.connect(_open_main_menu)
	hud.spawn_stress_requested.connect(_spawn_benchmark_wave)
	hud.grid_overlay_toggled.connect(_on_toggle_grid_overlay)
	hud.fog_toggled.connect(_on_toggle_fog)
	hud.quick_save_requested.connect(_on_quick_save)
	hud.quick_load_requested.connect(_on_quick_load)
	hud.mute_toggled.connect(_on_toggle_mute)
	menu_overlay.launch_skirmish.connect(_on_launch_skirmish)
	menu_overlay.resume_requested.connect(_on_resume_match)
	menu_overlay.save_slot_requested.connect(_on_save_slot)
	menu_overlay.load_slot_requested.connect(_on_load_slot)
	menu_overlay.exit_requested.connect(_on_exit_game)

	renderer.setup(world, units, buildings, projectiles, effects, selection)
	renderer.set_resources(resources)
	renderer.set_fog(fog)
	renderer.set_simulation(sim)
	command_bus.set_dependencies(world, units, buildings, resources, production, effects)
	sim.setup(world, units, buildings, projectiles, effects, combat, ai, resources, production, fog)
	sim.set_runtime_services(command_bus, stats, audio)
	sim.set_pathfinder(pathfinder)
	selection.setup(units, buildings, world, effects)
	selection.set_economy(resources, production)
	selection.set_fog(fog)
	selection.set_command_bus(command_bus)
	input_ctrl.setup(camera, selection)
	hud.setup(sim, units, buildings, selection, input_ctrl, world, camera, renderer)
	hud.set_economy(resources, production)
	hud.set_fog(fog)
	hud.set_runtime_services(stats, audio)
	if hud.minimap != null:
		hud.minimap.set_command_context(selection, command_bus)

	# Show RA2-style Title Menu first without loading or displaying any battlefield map
	var gm: Node = Services.game_manager(self)
	if gm != null:
		gm.call("set_state", GameManagerScript.GameState.PAUSED)
	if audio != null:
		audio.load_settings()
		audio.set_music_state("menu")
	menu_overlay.set_runtime_services(audio)
	renderer.visible = false
	hud.visible = false
	menu_overlay.show_home(false)


func _process(delta: float) -> void:
	sim.advance(delta)
	_update_dynamic_music(delta)


func _update_dynamic_music(delta: float) -> void:
	if not _match_active or audio == null or menu_overlay == null or menu_overlay.visible:
		return
	if _combat_music_timer > 0.0:
		_combat_music_timer = maxf(0.0, _combat_music_timer - delta)
	_music_poll_accum += delta
	if _music_poll_accum >= 0.45:
		_music_poll_accum = 0.0
		if projectiles != null:
			for p in projectiles.get_pool():
				if bool(p["active"]):
					_combat_music_timer = 14.0
					break
		var target_stem: String = "combat" if _combat_music_timer > 0.0 else "ambient"
		audio.set_music_state(target_stem)


func _input(event: InputEvent) -> void:
	if selection == null or not selection.placement_active:
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		var xform: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
		selection.update_placement_hover(xform * event.position)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_ESCAPE:
		if selection.placement_active:
			selection.cancel_placement()
		elif selection.rally_point_armed or selection.attack_move_armed or selection.force_fire_armed:
			selection.rally_point_armed = false
			selection.attack_move_armed = false
			selection.force_fire_armed = false
		elif not units.get_selected_ids().is_empty() or not buildings.get_selected_building().is_empty():
			selection.clear_selection()
		elif not menu_overlay.visible:
			_open_main_menu()
	elif ke.keycode == KEY_X:
		selection.command_scatter()
	elif ke.keycode >= KEY_1 and ke.keycode <= KEY_5:
		var slot: int = int(ke.keycode) - int(KEY_0)
		if ke.ctrl_pressed:
			selection.assign_control_group(slot)
		else:
			selection.recall_control_group(slot, camera)


func _open_main_menu() -> void:
	if input_ctrl != null:
		input_ctrl.reset_touch_state()
	var gm: Node = Services.game_manager(self)
	if gm != null:
		gm.call("set_state", GameManagerScript.GameState.PAUSED)
	hud.visible = false
	if audio != null:
		audio.set_music_state("menu")
	menu_overlay.show_home(_match_active)


func _on_resume_match() -> void:
	if not _match_active:
		return
	if input_ctrl != null:
		input_ctrl.reset_touch_state()
	var gm: Node = Services.game_manager(self)
	if gm != null:
		gm.call("set_state", GameManagerScript.GameState.ACTIVE)
	menu_overlay.hide_menu()
	renderer.visible = true
	hud.visible = true
	if audio != null:
		audio.set_music_state("combat" if _combat_music_timer > 0.0 else "ambient")


func _on_exit_game() -> void:
	get_tree().quit()


func _on_launch_skirmish(config: Dictionary) -> void:
	_active_config = config.duplicate()
	var reg: Node = Services.data_registry(self)
	if reg != null:
		var catalog: Array = reg.call("get_map_catalog")
		var target_id: String = str(config.get("map_id", ""))
		for i in range(catalog.size()):
			if str(catalog[i]["id"]) == target_id:
				_map_index = i
				break
	_match_active = true
	renderer.visible = true
	hud.visible = true
	_start_active_map()


func _cycle_map() -> void:
	if _match_active:
		return
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	var catalog: Array = reg.call("get_map_catalog")
	if catalog.is_empty():
		return
	_map_index = (_map_index + 1) % catalog.size()
	_active_config["map_id"] = str(catalog[_map_index]["id"])
	_start_active_map()


func _on_toggle_grid_overlay() -> void:
	renderer.toggle_grid_overlay()


func _on_toggle_fog() -> void:
	fog.toggle_enabled()
	if fog.enabled:
		fog.update_vision(units, buildings, Services.player_faction(self), true)


func _start_active_map() -> void:
	var reg: Node = Services.data_registry(self)
	var gm: Node = Services.game_manager(self)
	if reg == null or gm == null:
		push_error("Missing DataRegistry or GameManager autoload.")
		return
	var catalog: Array = reg.call("get_map_catalog")
	var map_data: Dictionary = {}
	if not catalog.is_empty():
		var entry: Dictionary = catalog[_map_index % catalog.size()]
		map_data = reg.call("load_map", str(entry["path"]))
	if map_data.is_empty():
		map_data = reg.call("load_mission", "res://data/missions/stage1_skirmish.json")
	if map_data.is_empty():
		push_error("Failed to load active map JSON.")
		return

	var player_f: String = str(_active_config.get("player_faction", map_data.get("player_faction", "aegis_alliance")))
	var enemy_f: String = str(_active_config.get("enemy_faction", map_data.get("enemy_faction", "iron_pact")))
	var start_credits: int = int(_active_config.get("starting_credits", map_data.get("starting_credits", 2500)))
	var use_fog: bool = bool(_active_config.get("fog_enabled", true))

	gm.set("player_faction", player_f)
	gm.set("enemy_faction", enemy_f)
	gm.set("player_subfaction", str(_active_config.get("player_subfaction", "valeria")))
	gm.set("enemy_subfaction", str(_active_config.get("enemy_subfaction", "krasnograd")))
	gm.set("player_color_id", str(_active_config.get("player_color_id", "blue")))
	gm.set("enemy_color_id", str(_active_config.get("enemy_color_id", "red")))
	if _active_config.has("ai_difficulty"):
		gm.call("set_ai_difficulty", str(_active_config["ai_difficulty"]))
	gm.set("starting_credits", start_credits)
	gm.set("credits", start_credits)
	gm.set("fog_enabled", use_fog)
	gm.call("set_sim_hz", int(map_data.get("default_sim_hz", 30)))
	gm.call("set_state", GameManagerScript.GameState.ACTIVE)

	var ffa_raw: Array = _active_config.get("ffa_commanders", [])
	if ffa_raw.size() >= 3 and gm.has_method("set_ffa_commanders"):
		gm.call("set_ffa_commanders", ffa_raw)
		player_f = str(gm.get("player_faction"))
		enemy_f = str(gm.get("enemy_faction"))
	elif gm.has_method("clear_ffa_commanders"):
		gm.call("clear_ffa_commanders")

	units.set_dependencies(reg, gm)
	buildings.set_dependencies(reg)
	resources.set_dependencies(gm)
	production.set_dependencies(reg)
	units.clear()
	buildings.clear()
	projectiles.clear()
	effects.clear()
	selection.cancel_placement()
	if input_ctrl != null:
		input_ctrl.reset_touch_state()
	_clear_extra_ais()
	if not map_data.has("features"):
		world.build_stage1_map(
			int(map_data.get("map_width", 32)),
			int(map_data.get("map_height", 32))
		)
	else:
		world.load_map_data(map_data)
	pathfinder.setup(world)
	resources.reset(world, start_credits, player_f, enemy_f)
	var cmd_ids: Array[String] = _get_active_commander_ids(gm, player_f, enemy_f)
	for cid in cmd_ids:
		if cid != player_f and cid != enemy_f:
			resources.set_starting_credits(cid, start_credits)
	production.reset()
	command_bus.reset()
	stats.reset(player_f, enemy_f)
	audio.reset_session()
	_combat_music_timer = 0.0
	_music_poll_accum = 0.0
	hud.set_economy(resources, production)
	camera.set_bounds_from_world(world.get_world_iso_bounds(), 0.0)
	fog.setup(world.width, world.height)
	fog.set_world(world)
	fog.set_enabled(use_fog)
	_setup_ffa_ais()

	var p_blds: Array = map_data.get("player_buildings", [])
	var e_blds: Array = map_data.get("enemy_buildings", [])
	var spawns: Array = _resolve_spawn_points(map_data, cmd_ids.size())
	if p_blds.is_empty() and e_blds.is_empty():
		for i in range(cmd_ids.size()):
			var cid: String = cmd_ids[i]
			_spawn_skirmish_force(spawns[i], cid, cid == player_f)
	else:
		_spawn_map_entities(p_blds, map_data.get("player_units", []), player_f)
		_spawn_map_entities(e_blds, map_data.get("enemy_units", []), enemy_f)
		for i in range(cmd_ids.size()):
			var cid: String = cmd_ids[i]
			if cid != player_f and cid != enemy_f:
				_spawn_skirmish_force(spawns[i], cid, false)

	var neutral_blds: Array = map_data.get("neutral_buildings", [])
	if not neutral_blds.is_empty():
		_spawn_map_entities(neutral_blds, [], "neutral")

	fog.update_vision(units, buildings, player_f, true)
	for cid in cmd_ids:
		if cid != player_f:
			fog.update_faction_vision(cid, units, buildings)
	var focus_hq: Dictionary = buildings.find_hq_building(player_f)
	if not focus_hq.is_empty():
		camera.focus_world_iso(world.grid_to_iso(focus_hq["pos"]))
	else:
		camera.focus_world_iso(world.grid_to_iso(world.camera_focus_cell))
	sim.reset_benchmark()


func _clear_extra_ais() -> void:
	for x_ai in extra_ais:
		if x_ai != null and is_instance_valid(x_ai):
			x_ai.queue_free()
	extra_ais.clear()
	if sim != null:
		sim.set_extra_ais(extra_ais)


func _setup_ffa_ais() -> void:
	_clear_extra_ais()
	var gm: Node = Services.game_manager(self)
	if gm == null:
		return
	var ai_ids: Array[String] = []
	if gm.has_method("get_ai_commander_ids"):
		var raw_ids: Array = gm.call("get_ai_commander_ids")
		for rid in raw_ids:
			ai_ids.append(str(rid))
	else:
		ai_ids.append(str(gm.get("enemy_faction")))
	if ai_ids.is_empty():
		return
	var base_diff: String = str(gm.get("ai_difficulty"))
	var first_diff: String = str(gm.call("get_commander_difficulty", ai_ids[0])) if gm.has_method("get_commander_difficulty") else base_diff
	ai.setup(world, units, buildings, resources, production, first_diff)
	ai.set_controlled_faction(ai_ids[0])
	for i in range(1, ai_ids.size()):
		var aid: String = ai_ids[i]
		var diff_i: String = str(gm.call("get_commander_difficulty", aid)) if gm.has_method("get_commander_difficulty") else base_diff
		var x_ai := AIManager.new()
		x_ai.name = "AIManager_%s" % aid
		add_child(x_ai)
		x_ai.setup(world, units, buildings, resources, production, diff_i)
		x_ai.set_controlled_faction(aid)
		extra_ais.append(x_ai)
	sim.set_extra_ais(extra_ais)


func _get_active_commander_ids(gm: Node, player_f: String, enemy_f: String) -> Array[String]:
	var out: Array[String] = []
	if gm != null and gm.has_method("get_commander_ids"):
		var raw: Array = gm.call("get_commander_ids")
		for r in raw:
			out.append(str(r))
	if out.is_empty():
		out.append(player_f)
		if enemy_f != player_f:
			out.append(enemy_f)
	return out


func _resolve_spawn_points(map_data: Dictionary, count: int) -> Array:
	var out: Array = []
	var raw_sp: Array = map_data.get("spawn_points", [])
	for sp in raw_sp:
		if sp is Array and (sp as Array).size() >= 2:
			out.append(sp)
	var fallbacks: Array = [
		map_data.get("player_base_origin", [14, world.height - 18]),
		map_data.get("enemy_base_origin", [world.width - 18, 14]),
		[14, 14],
		[world.width - 18, world.height - 18],
	]
	for fb in fallbacks:
		if out.size() >= count:
			break
		out.append(fb)
	return out


func _base_faction_of(owner_id: String) -> String:
	var gm: Node = Services.game_manager(self)
	if gm != null and gm.has_method("get_base_faction"):
		return str(gm.call("get_base_faction", owner_id))
	return owner_id


func _spawn_map_entities(b_entries: Array, u_entries: Array, faction_id: String) -> void:
	for raw_b in b_entries:
		if typeof(raw_b) != TYPE_DICTIONARY:
			continue
		var entry_b: Dictionary = raw_b
		var bc: Variant = entry_b.get("cell", entry_b.get("origin", []))
		var raw_bt: String = str(entry_b.get("type", entry_b.get("type_id", "")))
		if not (bc is Array) or (bc as Array).size() < 2 or raw_bt.is_empty():
			push_warning("Skipping malformed building spawn entry: %s" % str(entry_b))
			continue
		var bc_arr: Array = bc
		var b_type: String = _remap_for_faction(raw_bt, faction_id)
		buildings.spawn_building(b_type, Vector2i(int(bc_arr[0]), int(bc_arr[1])), world, faction_id)
	for raw_u in u_entries:
		if typeof(raw_u) != TYPE_DICTIONARY:
			continue
		var entry_u: Dictionary = raw_u
		var uc: Variant = entry_u.get("cell", entry_u.get("origin", []))
		var raw_ut: String = str(entry_u.get("type", entry_u.get("type_id", "")))
		if not (uc is Array) or (uc as Array).size() < 2 or raw_ut.is_empty():
			push_warning("Skipping malformed unit spawn entry: %s" % str(entry_u))
			continue
		var uc_arr: Array = uc
		var u_cell: Vector2i = world.find_nearest_walkable(Vector2i(int(uc_arr[0]), int(uc_arr[1])))
		var u_type: String = _remap_for_faction(raw_ut, faction_id)
		units.spawn_unit(u_type, u_cell, faction_id)


func _spawn_skirmish_force(origin_arr: Array, faction_id: String, is_player: bool) -> void:
	var ox: int = int(origin_arr[0])
	var oy: int = int(origin_arr[1])
	var is_aegis: bool = _base_faction_of(faction_id) == "aegis_alliance"
	var hq_id: String = "aegis_command_hub" if is_aegis else "iron_outpost_hq"
	buildings.spawn_building(hq_id, Vector2i(ox, oy), world, faction_id)
	if is_aegis:
		buildings.spawn_building("aegis_power_core", Vector2i(ox + 4, oy), world, faction_id)
		buildings.spawn_building("aegis_barracks", Vector2i(ox, oy + 4), world, faction_id)
		buildings.spawn_building("aegis_refinery", Vector2i(ox + 4, oy + 3), world, faction_id)
		buildings.spawn_building("aegis_war_factory", Vector2i(ox - 4, oy + 1), world, faction_id)
		buildings.spawn_building("aegis_defense_turret", Vector2i(ox + 2, oy + 6), world, faction_id)
		var harv_c: Vector2i = world.find_nearest_walkable(Vector2i(ox + 5, oy + 6))
		units.spawn_unit("aegis_harvester", harv_c, faction_id)
	else:
		buildings.spawn_building("iron_power_plant", Vector2i(ox + 4, oy), world, faction_id)
		buildings.spawn_building("iron_barracks", Vector2i(ox, oy + 4), world, faction_id)
		buildings.spawn_building("iron_refinery", Vector2i(ox + 4, oy + 3), world, faction_id)
		buildings.spawn_building("iron_depot", Vector2i(ox - 4, oy + 1), world, faction_id)
		buildings.spawn_building("iron_bunker_turret", Vector2i(ox + 2, oy + 6), world, faction_id)
		var p_harv_c: Vector2i = world.find_nearest_walkable(Vector2i(ox + 5, oy + 6))
		units.spawn_unit("iron_harvester", p_harv_c, faction_id)
	if is_player and world.width >= 48 and world.height >= 48:
		var derrick_c: Vector2i = Vector2i(int(world.width * 0.5) - 1, int(world.height * 0.5) - 1)
		if world.can_place_building(derrick_c, Vector2i(2, 2)):
			buildings.spawn_building("tech_oil_derrick", derrick_c, world, "neutral")
	var tank_id: String = "aegis_vanguard" if is_aegis else "iron_brawler"
	var inf_id: String = "aegis_striker" if is_aegis else "iron_conscript"
	var u_off: int = -3 if is_player else 5
	for i in range(3):
		var tc: Vector2i = world.find_nearest_walkable(Vector2i(ox + i * 2, oy + u_off))
		units.spawn_unit(tank_id, tc, faction_id)
	for j in range(4):
		var ic: Vector2i = world.find_nearest_walkable(Vector2i(ox + j, oy + u_off - (1 if is_player else -1)))
		units.spawn_unit(inf_id, ic, faction_id)


func _remap_for_faction(type_id: String, faction_id: String) -> String:
	if faction_id == "neutral":
		return type_id
	var is_aegis: bool = _base_faction_of(faction_id) == "aegis_alliance"
	var map_to_aegis: Dictionary = {
		"iron_outpost_hq": "aegis_command_hub",
		"iron_power_plant": "aegis_power_core",
		"iron_barracks": "aegis_barracks",
		"iron_refinery": "aegis_refinery",
		"iron_depot": "aegis_war_factory",
		"iron_radar_station": "aegis_radar_dome",
		"iron_tech_lab": "aegis_tech_lab",
		"iron_repair_depot": "aegis_repair_depot",
		"iron_dockyard": "aegis_shipyard",
		"iron_helipad": "aegis_airbase",
		"iron_silo": "aegis_silo",
		"iron_industrial_plant": "aegis_ore_purifier",
		"iron_tesla_coil": "aegis_arc_spire",
		"iron_bunker_turret": "aegis_defense_turret",
		"iron_cannon_turret": "aegis_pillbox",
		"iron_flak_tower": "aegis_sam_battery",
		"iron_sea_mine_turret": "aegis_coastal_battery",
		"iron_wall": "aegis_wall",
		"iron_gate": "aegis_gate",
		"iron_harvester": "aegis_harvester",
		"iron_brawler": "aegis_vanguard",
		"iron_conscript": "aegis_striker",
		"iron_rocket_trooper": "aegis_rocket_trooper",
		"iron_flak_trooper": "aegis_skyguard",
		"iron_artillery": "aegis_artillery",
		"iron_engineer": "aegis_engineer",
		"iron_jackal": "aegis_lynx",
		"iron_flak_track": "aegis_ifv",
		"iron_mobile_aa": "aegis_mobile_aa",
		"iron_btr": "aegis_apc",
		"iron_titan_tank": "aegis_prism_tank",
		"iron_mcv": "aegis_mcv",
	}
	var map_to_pact: Dictionary = {
		"aegis_command_hub": "iron_outpost_hq",
		"aegis_power_core": "iron_power_plant",
		"aegis_barracks": "iron_barracks",
		"aegis_refinery": "iron_refinery",
		"aegis_war_factory": "iron_depot",
		"aegis_defense_turret": "iron_bunker_turret",
		"aegis_radar_dome": "iron_radar_station",
		"aegis_tech_lab": "iron_tech_lab",
		"aegis_repair_depot": "iron_repair_depot",
		"aegis_shipyard": "iron_dockyard",
		"aegis_airbase": "iron_helipad",
		"aegis_silo": "iron_silo",
		"aegis_ore_purifier": "iron_industrial_plant",
		"aegis_arc_spire": "iron_tesla_coil",
		"aegis_pillbox": "iron_cannon_turret",
		"aegis_sam_battery": "iron_flak_tower",
		"aegis_coastal_battery": "iron_sea_mine_turret",
		"aegis_wall": "iron_wall",
		"aegis_gate": "iron_gate",
		"aegis_harvester": "iron_harvester",
		"aegis_vanguard": "iron_brawler",
		"aegis_striker": "iron_conscript",
		"aegis_rocket_trooper": "iron_rocket_trooper",
		"aegis_skyguard": "iron_flak_trooper",
		"aegis_artillery": "iron_artillery",
		"aegis_engineer": "iron_engineer",
		"aegis_lynx": "iron_jackal",
		"aegis_ifv": "iron_flak_track",
		"aegis_mobile_aa": "iron_mobile_aa",
		"aegis_apc": "iron_btr",
		"aegis_prism_tank": "iron_titan_tank",
		"aegis_mcv": "iron_mcv",
	}
	if is_aegis and map_to_aegis.has(type_id):
		return str(map_to_aegis[type_id])
	if not is_aegis and map_to_pact.has(type_id):
		return str(map_to_pact[type_id])
	return type_id


func _spawn_benchmark_wave() -> void:
	var player_f: String = Services.player_faction(self)
	var enemy_f: String = Services.enemy_faction(self)
	var mid_x: int = int(world.width * 0.5)
	var mid_y: int = int(world.height * 0.5)
	var p_tank: String = "aegis_vanguard" if _base_faction_of(player_f) == "aegis_alliance" else "iron_brawler"
	var p_inf: String = "aegis_striker" if _base_faction_of(player_f) == "aegis_alliance" else "iron_conscript"
	var e_tank: String = "aegis_vanguard" if _base_faction_of(enemy_f) == "aegis_alliance" else "iron_brawler"
	var e_inf: String = "aegis_striker" if _base_faction_of(enemy_f) == "aegis_alliance" else "iron_conscript"
	for i in range(5):
		var pcell: Vector2i = world.find_nearest_walkable(Vector2i(mid_x - 5 + i, mid_y + 4))
		units.spawn_unit(p_tank if i < 2 else p_inf, pcell, player_f)
		var ecell: Vector2i = world.find_nearest_walkable(Vector2i(mid_x + 2 + i, mid_y - 4))
		units.spawn_unit(e_tank if i < 2 else e_inf, ecell, enemy_f)


func _on_unit_destroyed(uid: int, pos: Vector2, faction: String, category: String) -> void:
	var gm_u: Node = Services.game_manager(self)
	var cmd_cnt_u: int = (gm_u.call("get_commander_ids") as Array).size() if gm_u != null and gm_u.has_method("get_commander_ids") else 2
	var killer_u: String = ""
	if cmd_cnt_u <= 2:
		killer_u = Services.enemy_faction(self) if faction == Services.player_faction(self) else Services.player_faction(self)
	if stats != null:
		stats.record_unit_lost(faction, killer_u)
	if category == "air" and buildings != null:
		buildings.release_aircraft_from_airbase(uid)
	if audio != null:
		audio.play_sfx(
			"explosion_veh" if (category == "vehicle" or category == "air") else "explosion_inf",
			0.08
		)
	var scale: float = 1.15 if (category == "vehicle" or category == "naval") else 0.55
	effects.spawn_explosion(pos, scale)
	_combat_music_timer = 14.0
	if category == "vehicle":
		effects.spawn_crater(pos, 0.9)
		if camera != null:
			camera.add_shake(7.0, 0.20)
	elif category == "naval":
		if camera != null:
			camera.add_shake(8.5, 0.24)
	elif category == "air":
		if camera != null:
			camera.add_shake(6.0, 0.18)
	else:
		var u: Dictionary = units.get_unit(uid)
		var is_crushed: bool = bool(u.get("crushed", false))
		var ang: float = float(u.get("facing", 0.0))
		var dir_idx: int = int(round(fposmod(ang, TAU) / (TAU / 8.0))) % 8
		var is_aegis: bool = _base_faction_of(faction) == "aegis_alliance"
		effects.spawn_death_decal(pos, dir_idx, is_aegis, is_crushed)


func _on_air_unit_crashed(
	_uid: int, pos: Vector2, altitude: float, faction: String
) -> void:
	var tint: Color = Color("#60A5FA") if _base_faction_of(faction) == "aegis_alliance" else Color("#F87171")
	effects.spawn_air_crash(pos, altitude, 1.0, tint)


func _on_unit_crushed(
	_crusher_id: int, _victim_id: int, pos: Vector2, _victim_faction: String
) -> void:
	if audio != null:
		audio.play_sfx_at("crush_inf", pos, 0.12)
	effects.spawn_crush_puff(pos)


func _on_building_destroyed(_bid: int, pos: Vector2, faction: String) -> void:
	var gm_b: Node = Services.game_manager(self)
	var cmd_cnt_b: int = (gm_b.call("get_commander_ids") as Array).size() if gm_b != null and gm_b.has_method("get_commander_ids") else 2
	var killer_b: String = ""
	if cmd_cnt_b <= 2:
		killer_b = Services.enemy_faction(self) if faction == Services.player_faction(self) else Services.player_faction(self)
	if stats != null:
		stats.record_building_lost(faction, killer_b)
	if audio != null:
		audio.play_sfx("explosion_bld", 0.12)
		if faction == Services.player_faction(self):
			audio.queue_eva("base_under_attack")
	effects.spawn_explosion(pos, 1.9)
	effects.spawn_crater(pos, 1.65)
	_combat_music_timer = 14.0
	if camera != null:
		camera.add_shake(14.0, 0.36)


func _on_building_captured(_bid: int, _old_f: String, new_f: String, _pos: Vector2) -> void:
	if stats != null:
		stats.record_capture(new_f)
	if audio != null and new_f == Services.player_faction(self):
		audio.queue_eva("building_captured", true)


func _on_unit_trained(faction_id: String, _type_id: String, _unit_id: int) -> void:
	if stats != null:
		stats.record_unit_trained(faction_id)


func _on_bridge_state_changed(cell: Vector2i, _intact: bool) -> void:
	if pathfinder != null:
		pathfinder.invalidate_cell(cell)


func _on_building_placed(faction_id: String, _type_id: String, orig: Vector2i, bid: int) -> void:
	if pathfinder != null:
		var b: Dictionary = buildings.get_building(bid)
		var fp: Vector2i = b.get("footprint", Vector2i(2, 2))
		for dy in range(fp.y):
			for dx in range(fp.x):
				pathfinder.invalidate_cell(Vector2i(orig.x + dx, orig.y + dy))
	if stats != null:
		stats.record_building_built(faction_id)
	if audio != null:
		audio.play_sfx_at("build_deploy", Vector2(orig), 0.16)
		if faction_id == Services.player_faction(self):
			audio.queue_eva("building_placed")


func _on_production_completed(faction_id: String, tab: String, _item_id: String) -> void:
	if audio != null and faction_id == Services.player_faction(self):
		if tab == "building" or tab == "defense":
			audio.queue_eva("building_ready")
		else:
			audio.queue_eva("unit_ready")


func _on_production_failed(
	faction_id: String, _tab: String, _item_id: String, refund: int, reason: String
) -> void:
	if faction_id == Services.player_faction(self) and hud != null:
		if refund > 0:
			hud.show_toast("Production refunded +$%d (%s)" % [refund, reason], 2.8)
		else:
			hud.show_toast("Production cancelled (%s)" % reason, 2.4)


func _on_ore_delivered(faction_id: String, amount: int) -> void:
	if stats != null:
		stats.record_credits_earned(faction_id, amount)


func _on_eva_announced(_event_key: String, caption: String) -> void:
	if hud != null:
		hud.show_toast(caption, 2.5)


func _on_toggle_mute() -> void:
	if audio == null:
		return
	var is_muted: bool = audio.toggle_mute()
	audio.save_settings()
	hud.show_toast("Audio Muted" if is_muted else "Audio Active", 1.8)


func _on_quick_save() -> void:
	_on_save_slot("quick")


func _on_save_slot(slot_name: String) -> void:
	if not _match_active:
		return
	var gm: Node = Services.game_manager(self)
	var map_id: String = str(_active_config.get("map_id", "frontier_crossing"))
	var ok: bool = SaveManager.save_match(slot_name, map_id, gm, sim, world, units, buildings, resources, fog, stats)
	hud.show_toast("Game Saved (%s)" % slot_name if ok else "Save Failed", 2.4)


func _on_quick_load() -> void:
	_on_load_slot("quick")


func _on_load_slot(slot_name: String) -> void:
	var snap: Dictionary = SaveManager.read_snapshot(slot_name)
	if snap.is_empty():
		hud.show_toast("Save Slot Not Found (%s)" % slot_name, 2.2)
		return
	var gm: Node = Services.game_manager(self)
	var reg: Node = Services.data_registry(self)
	var map_id: String = str(snap.get("map_id", ""))
	if reg != null and not map_id.is_empty():
		var map_data: Dictionary = reg.call("load_map", map_id)
		if not map_data.is_empty():
			world.load_map_data(map_data)
			pathfinder.setup(world)
			camera.set_bounds_from_world(world.get_world_iso_bounds(), 0.0)
			fog.setup(world.width, world.height)
			fog.set_world(world)
	units.set_dependencies(reg, gm)
	buildings.set_dependencies(reg)
	resources.set_dependencies(gm)
	production.set_dependencies(reg)
	var ok: bool = SaveManager.apply_snapshot(snap, gm, sim, world, units, buildings, resources, production, fog, stats)
	if ok:
		_active_config["map_id"] = map_id
		_match_active = true
		renderer.visible = true
		hud.visible = true
		menu_overlay.hide_menu()
		_setup_ffa_ais()
		if gm != null:
			gm.call("set_state", GameManagerScript.GameState.ACTIVE)
		if audio != null:
			_combat_music_timer = 0.0
			_music_poll_accum = 0.0
			audio.set_music_state("ambient")
		hud.set_economy(resources, production)
		var focus_hq: Dictionary = buildings.find_hq_building(Services.player_faction(self))
		if not focus_hq.is_empty():
			camera.focus_world_iso(world.grid_to_iso(focus_hq["pos"]))
		else:
			camera.focus_world_iso(world.grid_to_iso(world.camera_focus_cell))
		hud.show_toast("Game Loaded: %s (Tick %d)" % [slot_name, sim.tick_count], 2.4)
	else:
		hud.show_toast("Load Failed", 2.2)
