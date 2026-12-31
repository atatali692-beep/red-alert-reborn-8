class_name HudController
extends CanvasLayer
## Android-first Red Alert 2-inspired tactical HUD with 2-column cameo icon grid
## sidebar, real thumbnail icons, progress overlays, READY badges, power meter,
## control groups G1-G5, minimap, throttled text updates, and Main Menu hook.

signal restart_requested
signal main_menu_requested
signal spawn_stress_requested
signal map_cycle_requested
signal grid_overlay_toggled
signal fog_toggled
signal quick_save_requested
signal quick_load_requested
signal mute_toggled

const GameManagerScript = preload("res://scripts/core/game_manager.gd")
const ICONS_ATLAS_PATH: String = "res://assets/sprites/icons_atlas.png"
const ICONS_META_PATH: String = "res://assets/sprites/icons_meta.json"
const HUD_REFRESH_INTERVAL: float = 0.12

var sim: SimulationManager
var units: UnitManager
var buildings: BuildingManager
var selection: SelectionManager
var input_ctrl: MobileInputController
var world: WorldManager
var renderer: IsometricRenderer
var minimap: MinimapView
var resources: ResourceManager
var production: ProductionManager

var camera_ref: CameraManager
var fog_ref: FogManager
var stats_ref: StatsTracker = null
var audio_ref: AudioManager = null
var _stats_label: Label
var _eva_toast: Label
var _eva_toast_timer: float = 0.0
var _sel_label: Label
var _menu_btn: Button
var _map_btn: Button
var _save_btn: Button
var _load_btn: Button
var _mute_btn: Button
var _grid_btn: Button
var _fog_btn: Button
var _build_toggle_btn: Button
var _hz_btn: Button
var _mode_btn: Button
var _speed_btn: Button
var _pause_btn: Button
var _atk_move_btn: Button
var _force_fire_btn: Button
var _queue_btn: Button
var _grp_set_btn: Button
var _repair_mode_btn: Button
var _repair_btn: Button
var _sell_btn: Button
var _rally_btn: Button
var _deselect_btn: Button
var _dump_btn: Button
var _ctx_scroll: ScrollContainer
var _ctx_row: HBoxContainer
var _deploy_btn: Button
var _pack_hq_btn: Button
var _gate_btn: Button
var _rotate_gate_btn: Button
var _rotate_place_btn: Button
var _garrison_btn: Button
var _ungarrison_btn: Button
var _bridge_btn: Button
var _load_tr_btn: Button
var _unload_tr_btn: Button
var _grp_btns: Array[Button] = []
var _sidebar_wrapper: HBoxContainer
var _power_bar: Control
var _sidebar_panel: PanelContainer
var _sidebar_open: bool = true
var _active_tab: String = "building"
var _tab_btns: Dictionary = {}
var _prod_scroll: ScrollContainer
var _prod_grid: GridContainer
var _prod_status_lbl: Label
var _prod_progress_bar: ProgressBar
var _prod_cancel_btn: Button
var _prod_item_btns: Array[Dictionary] = []
var _last_built_tab: String = ""
var _outcome_panel: PanelContainer
var _outcome_label: Label
var _cancel_mode_btn: Button

var _icons_tex: Texture2D = null
var _icons_meta: Dictionary = {}
var _refresh_accum: float = 1.0


func set_economy(p_resources: ResourceManager, p_production: ProductionManager) -> void:
	resources = p_resources
	production = p_production
	if resources != null and not resources.storage_full.is_connected(_on_storage_full):
		resources.storage_full.connect(_on_storage_full)
	_rebuild_production_items()


func set_fog(p_fog: FogManager) -> void:
	fog_ref = p_fog
	if minimap != null:
		minimap.set_fog(p_fog)


func set_runtime_services(p_stats: StatsTracker, p_audio: AudioManager) -> void:
	stats_ref = p_stats
	audio_ref = p_audio


func show_toast(msg: String, duration: float = 2.8) -> void:
	if _eva_toast == null:
		return
	_eva_toast.text = msg
	_eva_toast.visible = true
	_eva_toast_timer = duration


func setup(
	p_sim: SimulationManager,
	p_units: UnitManager,
	p_buildings: BuildingManager,
	p_selection: SelectionManager,
	p_input_ctrl: MobileInputController,
	p_world: WorldManager,
	p_camera: CameraManager,
	p_renderer: IsometricRenderer = null
) -> void:
	sim = p_sim
	units = p_units
	buildings = p_buildings
	selection = p_selection
	input_ctrl = p_input_ctrl
	world = p_world
	camera_ref = p_camera
	renderer = p_renderer
	_load_cameo_icons()
	_build_ui(p_world, p_camera)


func _load_cameo_icons() -> void:
	if ResourceLoader.exists(ICONS_ATLAS_PATH):
		_icons_tex = load(ICONS_ATLAS_PATH) as Texture2D
	if FileAccess.file_exists(ICONS_META_PATH):
		var file: FileAccess = FileAccess.open(ICONS_META_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_icons_meta = parsed.get("icons", {})


func _get_cameo_texture(item_id: String, icon_id: String = "") -> Texture2D:
	if _icons_tex == null:
		return null
	var lookup: String = item_id
	if not _icons_meta.has(lookup) and not icon_id.is_empty() and _icons_meta.has(icon_id):
		lookup = icon_id
	if not _icons_meta.has(lookup):
		return null
	var arr: Array = _icons_meta[lookup]
	if arr.size() < 4:
		return null
	var at := AtlasTexture.new()
	at.atlas = _icons_tex
	at.region = Rect2(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
	return at


func _build_ui(p_world: WorldManager, p_camera: CameraManager) -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top operational strip
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 10
	top_bar.offset_top = 8
	top_bar.offset_right = -10
	top_bar.offset_bottom = 58
	top_bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.12, 0.90), Color(0.28, 0.42, 0.56)))
	root.add_child(top_bar)

	var top_scroll := ScrollContainer.new()
	top_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	top_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	top_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_bar.add_child(top_scroll)

	var top_hbox := HBoxContainer.new()
	top_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_hbox.add_theme_constant_override("separation", 6)
	top_scroll.add_child(top_hbox)

	_menu_btn = _make_btn("Menu", 58)
	_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	top_hbox.add_child(_menu_btn)

	_stats_label = Label.new()
	_stats_label.custom_minimum_size = Vector2(180, 0)
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stats_label.text = "Cr 2500 | Pwr +90 | FPS 60"
	_stats_label.add_theme_font_size_override("font_size", 13)
	top_hbox.add_child(_stats_label)

	_save_btn = _make_btn("Save", 46)
	_save_btn.pressed.connect(func() -> void: quick_save_requested.emit())
	top_hbox.add_child(_save_btn)

	_load_btn = _make_btn("Load", 46)
	_load_btn.pressed.connect(func() -> void: quick_load_requested.emit())
	top_hbox.add_child(_load_btn)

	_mute_btn = _make_btn("SFX*", 46)
	_mute_btn.pressed.connect(func() -> void: mute_toggled.emit())
	top_hbox.add_child(_mute_btn)

	_grid_btn = _make_btn("Grid")
	_grid_btn.pressed.connect(func() -> void: grid_overlay_toggled.emit())
	top_hbox.add_child(_grid_btn)

	_fog_btn = _make_btn("Fog*")
	_fog_btn.pressed.connect(func() -> void: fog_toggled.emit())
	top_hbox.add_child(_fog_btn)

	_build_toggle_btn = _make_btn("Build*")
	_build_toggle_btn.pressed.connect(func() -> void:
		_sidebar_open = not _sidebar_open
		_sidebar_wrapper.visible = _sidebar_open
	)
	top_hbox.add_child(_build_toggle_btn)

	_hz_btn = _make_btn("30 Hz")
	_hz_btn.pressed.connect(func() -> void:
		var gm: Node = Services.game_manager(self)
		if gm != null:
			gm.call("cycle_sim_hz")
		sim.reset_benchmark()
	)
	top_hbox.add_child(_hz_btn)

	_speed_btn = _make_btn("1.0x")
	_speed_btn.pressed.connect(func() -> void:
		var gm: Node = Services.game_manager(self)
		if gm != null:
			gm.call("cycle_speed")
	)
	top_hbox.add_child(_speed_btn)

	_pause_btn = _make_btn("Pause")
	_pause_btn.pressed.connect(func() -> void:
		var gm: Node = Services.game_manager(self)
		if gm != null:
			gm.call("toggle_pause")
	)
	top_hbox.add_child(_pause_btn)

	# Bottom-left minimap container
	minimap = MinimapView.new()
	minimap.custom_minimum_size = Vector2(164, 164)
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 12
	minimap.offset_top = -176
	minimap.offset_right = 176
	minimap.offset_bottom = -12
	minimap.setup(p_world, units, buildings, p_camera)
	root.add_child(minimap)

	# Bottom-right tactical command deck (Android touch targets >= 42px)
	var cmd_deck := VBoxContainer.new()
	cmd_deck.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cmd_deck.offset_left = -680
	cmd_deck.offset_top = -156
	cmd_deck.offset_right = -12
	cmd_deck.offset_bottom = -10
	cmd_deck.alignment = BoxContainer.ALIGNMENT_END
	cmd_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cmd_deck.add_theme_constant_override("separation", 5)
	root.add_child(cmd_deck)

	_ctx_scroll = ScrollContainer.new()
	_ctx_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_ctx_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_ctx_scroll.custom_minimum_size = Vector2(0, 44)
	_ctx_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ctx_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_ctx_scroll.visible = false
	cmd_deck.add_child(_ctx_scroll)

	_ctx_row = HBoxContainer.new()
	_ctx_row.alignment = BoxContainer.ALIGNMENT_END
	_ctx_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ctx_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctx_row.add_theme_constant_override("separation", 5)
	_ctx_row.visible = false
	_ctx_scroll.add_child(_ctx_row)

	_deploy_btn = _make_btn("Deploy", 60)
	_deploy_btn.visible = false
	_deploy_btn.pressed.connect(func() -> void: selection.command_deploy_mcv())
	_ctx_row.add_child(_deploy_btn)

	_pack_hq_btn = _make_btn("Pack HQ", 64)
	_pack_hq_btn.visible = false
	_pack_hq_btn.pressed.connect(func() -> void: selection.command_pack_hq())
	_ctx_row.add_child(_pack_hq_btn)

	_gate_btn = _make_btn("Gate", 52)
	_gate_btn.visible = false
	_gate_btn.pressed.connect(func() -> void: selection.command_toggle_gate())
	_ctx_row.add_child(_gate_btn)

	_rotate_gate_btn = _make_btn("Rotate", 58)
	_rotate_gate_btn.visible = false
	_rotate_gate_btn.modulate = Color(0.68, 0.90, 1.0)
	_rotate_gate_btn.pressed.connect(func() -> void: selection.command_rotate_gate())
	_ctx_row.add_child(_rotate_gate_btn)

	_garrison_btn = _make_btn("Garrison", 66)
	_garrison_btn.visible = false
	_garrison_btn.pressed.connect(func() -> void: selection.command_garrison_nearest())
	_ctx_row.add_child(_garrison_btn)

	_ungarrison_btn = _make_btn("Eject", 56)
	_ungarrison_btn.visible = false
	_ungarrison_btn.pressed.connect(func() -> void: selection.command_ungarrison())
	_ctx_row.add_child(_ungarrison_btn)

	_bridge_btn = _make_btn("Fix Brg", 62)
	_bridge_btn.visible = false
	_bridge_btn.pressed.connect(func() -> void: selection.command_repair_bridge_nearest())
	_ctx_row.add_child(_bridge_btn)

	_load_tr_btn = _make_btn("Load", 52)
	_load_tr_btn.visible = false
	_load_tr_btn.pressed.connect(func() -> void: selection.command_load_transport_nearest())
	_ctx_row.add_child(_load_tr_btn)

	_unload_tr_btn = _make_btn("Unload", 60)
	_unload_tr_btn.visible = false
	_unload_tr_btn.pressed.connect(func() -> void: selection.command_unload_transport())
	_ctx_row.add_child(_unload_tr_btn)

	_repair_btn = _make_btn("Repair", 64)
	_repair_btn.visible = false
	_repair_btn.modulate = Color(0.72, 1.0, 0.78)
	_repair_btn.pressed.connect(func() -> void:
		var sel_b_r: Dictionary = buildings.get_selected_building() if buildings != null else {}
		if not sel_b_r.is_empty() and float(sel_b_r["hp"]) >= float(sel_b_r["max_hp"]) - 0.5:
			show_toast("Structure already at full HP", 1.8)
			return
		var armed_r: bool = selection.command_repair_building()
		show_toast("Repairing structure..." if armed_r else "Repair paused", 1.6)
	)
	_ctx_row.add_child(_repair_btn)

	_sell_btn = _make_btn("Sell", 56)
	_sell_btn.visible = false
	_sell_btn.modulate = Color(1.0, 0.68, 0.58)
	_sell_btn.pressed.connect(func() -> void: selection.command_sell_building())
	_ctx_row.add_child(_sell_btn)

	_rally_btn = _make_btn("Rally", 60)
	_rally_btn.visible = false
	_rally_btn.modulate = Color(0.62, 0.94, 1.0)
	_rally_btn.pressed.connect(func() -> void:
		if selection.arm_rally_point():
			show_toast("Tap map to set Rally Point", 2.2)
	)
	_ctx_row.add_child(_rally_btn)

	_deselect_btn = _make_btn("Clear", 56)
	_deselect_btn.visible = false
	_deselect_btn.modulate = Color(0.84, 0.88, 0.96)
	_deselect_btn.pressed.connect(func() -> void:
		if selection != null:
			selection.clear_selection()
	)
	_ctx_row.add_child(_deselect_btn)

	var grp_scroll := ScrollContainer.new()
	grp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	grp_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	grp_scroll.custom_minimum_size = Vector2(0, 46)
	grp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grp_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	cmd_deck.add_child(grp_scroll)

	var grp_row := HBoxContainer.new()
	grp_row.alignment = BoxContainer.ALIGNMENT_END
	grp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grp_row.add_theme_constant_override("separation", 5)
	grp_scroll.add_child(grp_row)

	_sel_label = Label.new()
	_sel_label.text = "Sel: 0"
	_sel_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sel_label.add_theme_font_size_override("font_size", 13)
	_sel_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.96))
	_sel_label.add_theme_constant_override("outline_size", 4)
	grp_row.add_child(_sel_label)

	var hq_btn: Button = _make_btn("HQ", 44)
	hq_btn.pressed.connect(func() -> void: _focus_player_hq())
	grp_row.add_child(hq_btn)

	var harv_btn: Button = _make_btn("Harv", 48)
	harv_btn.pressed.connect(func() -> void: selection.select_idle_harvester(camera_ref))
	grp_row.add_child(harv_btn)

	var army_btn: Button = _make_btn("Army", 52)
	army_btn.pressed.connect(func() -> void: selection.select_all_combat(camera_ref))
	grp_row.add_child(army_btn)

	_grp_set_btn = _make_btn("Set", 44)
	_grp_set_btn.pressed.connect(func() -> void: selection.toggle_group_assign_mode())
	grp_row.add_child(_grp_set_btn)

	_grp_btns.clear()
	for slot in range(1, 6):
		var s_copy: int = slot
		var g_btn: Button = _make_btn("G%d" % s_copy, 42)
		g_btn.pressed.connect(func() -> void:
			selection.handle_control_group_button(s_copy, camera_ref)
		)
		grp_row.add_child(g_btn)
		_grp_btns.append(g_btn)

	_queue_btn = _make_btn("Queue", 58)
	_queue_btn.pressed.connect(func() -> void: selection.toggle_queue_mode())
	grp_row.add_child(_queue_btn)

	_dump_btn = _make_btn("Dump", 50)
	_dump_btn.visible = false
	_dump_btn.pressed.connect(func() -> void: selection.command_force_dump_selected())
	grp_row.add_child(_dump_btn)

	# Collapsible RA2-style Cameo Icon Grid Sidebar + vertical Power Meter
	_sidebar_wrapper = HBoxContainer.new()
	_sidebar_wrapper.anchor_left = 1.0
	_sidebar_wrapper.anchor_right = 1.0
	_sidebar_wrapper.anchor_top = 0.0
	_sidebar_wrapper.anchor_bottom = 1.0
	_sidebar_wrapper.offset_left = -318
	_sidebar_wrapper.offset_top = 64
	_sidebar_wrapper.offset_right = -10
	_sidebar_wrapper.offset_bottom = -164
	_sidebar_wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sidebar_wrapper.add_theme_constant_override("separation", 6)
	root.add_child(_sidebar_wrapper)

	_power_bar = Control.new()
	_power_bar.custom_minimum_size = Vector2(20, 0)
	_power_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_power_bar.draw.connect(_draw_power_meter)
	_sidebar_wrapper.add_child(_power_bar)

	_sidebar_panel = PanelContainer.new()
	_sidebar_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sidebar_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar_panel.add_theme_stylebox_override(
		"panel", _make_panel_style(Color(0.05, 0.07, 0.11, 0.94), Color(0.34, 0.52, 0.68))
	)
	_sidebar_wrapper.add_child(_sidebar_panel)

	var sb_vbox := VBoxContainer.new()
	sb_vbox.add_theme_constant_override("separation", 5)
	_sidebar_panel.add_child(sb_vbox)

	# 2x3 touch-friendly production category grid for Android thumbs
	var tab_grid := GridContainer.new()
	tab_grid.columns = 3
	tab_grid.add_theme_constant_override("h_separation", 4)
	tab_grid.add_theme_constant_override("v_separation", 4)
	tab_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb_vbox.add_child(tab_grid)

	var tab_specs: Array[Array] = [
		["building", "Build"],
		["defense", "Defense"],
		["infantry", "Infantry"],
		["vehicle", "Vehicle"],
		["naval", "Naval"],
		["air", "Air"],
	]
	for spec in tab_specs:
		var t_key: String = str(spec[0])
		var t_btn: Button = _make_btn(str(spec[1]), 0)
		t_btn.custom_minimum_size = Vector2(0, 36)
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.pressed.connect(func() -> void:
			_active_tab = t_key
			_rebuild_production_items()
		)
		tab_grid.add_child(t_btn)
		_tab_btns[t_key] = t_btn

	_prod_status_lbl = Label.new()
	_prod_status_lbl.text = "Queue: Idle"
	_prod_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prod_status_lbl.add_theme_font_size_override("font_size", 12)
	sb_vbox.add_child(_prod_status_lbl)

	_prod_progress_bar = ProgressBar.new()
	_prod_progress_bar.min_value = 0.0
	_prod_progress_bar.max_value = 100.0
	_prod_progress_bar.value = 0.0
	_prod_progress_bar.show_percentage = false
	_prod_progress_bar.custom_minimum_size = Vector2(0, 10)
	sb_vbox.add_child(_prod_progress_bar)

	# 2-Column RA2-style Cameo Icon Grid inside a touch-friendly ScrollContainer
	_prod_scroll = ScrollContainer.new()
	_prod_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prod_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_prod_scroll.follow_focus = true
	_prod_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	sb_vbox.add_child(_prod_scroll)

	_prod_grid = GridContainer.new()
	_prod_grid.columns = 2
	_prod_grid.add_theme_constant_override("h_separation", 6)
	_prod_grid.add_theme_constant_override("v_separation", 6)
	_prod_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prod_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_prod_scroll.add_child(_prod_grid)

	_prod_cancel_btn = _make_btn("Cancel")
	_prod_cancel_btn.pressed.connect(func() -> void:
		if production == null or resources == null:
			return
		var p_f: String = Services.player_faction(self)
		var is_struct: bool = _active_tab == "building" or _active_tab == "defense"
		if is_struct and not production.get_ready_for_tab(p_f, _active_tab).is_empty():
			selection.cancel_placement()
		else:
			production.cancel_item(_active_tab, p_f, resources)
	)
	sb_vbox.add_child(_prod_cancel_btn)

	var cmd_scroll := ScrollContainer.new()
	cmd_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	cmd_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cmd_scroll.custom_minimum_size = Vector2(0, 46)
	cmd_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	cmd_deck.add_child(cmd_scroll)

	var cmd_bar := HBoxContainer.new()
	cmd_bar.alignment = BoxContainer.ALIGNMENT_END
	cmd_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cmd_bar.add_theme_constant_override("separation", 6)
	cmd_scroll.add_child(cmd_bar)

	_mode_btn = _make_btn("Mode: Select")
	_mode_btn.pressed.connect(func() -> void:
		var next_mode: String = "pan" if input_ctrl.touch_mode == "select" else "select"
		input_ctrl.set_touch_mode(next_mode)
		_mode_btn.text = "Mode: PAN" if next_mode == "pan" else "Mode: Select"
		_mode_btn.modulate = Color(1.0, 0.78, 0.25) if next_mode == "pan" else Color.WHITE
	)
	cmd_bar.add_child(_mode_btn)

	_repair_mode_btn = _make_btn("Repair", 58)
	_repair_mode_btn.modulate = Color.WHITE
	_repair_mode_btn.pressed.connect(func() -> void:
		var armed: bool = selection.arm_repair_mode()
		show_toast("Tap any damaged structure to repair" if armed else "Repair mode off", 1.8)
	)
	cmd_bar.add_child(_repair_mode_btn)

	_atk_move_btn = _make_btn("Attack-Move")
	_atk_move_btn.pressed.connect(func() -> void: selection.arm_attack_move())
	cmd_bar.add_child(_atk_move_btn)

	_force_fire_btn = _make_btn("Force-Fire")
	_force_fire_btn.pressed.connect(func() -> void: selection.arm_force_fire())
	cmd_bar.add_child(_force_fire_btn)

	var scatter_btn: Button = _make_btn("Scatter")
	scatter_btn.pressed.connect(func() -> void: selection.command_scatter())
	cmd_bar.add_child(scatter_btn)

	var guard_btn: Button = _make_btn("Guard")
	guard_btn.pressed.connect(func() -> void: selection.command_guard())
	cmd_bar.add_child(guard_btn)

	var stop_btn: Button = _make_btn("Stop")
	stop_btn.pressed.connect(func() -> void: selection.command_stop())
	cmd_bar.add_child(stop_btn)

	var bench_btn: Button = _make_btn("+10 Units")
	bench_btn.visible = false
	bench_btn.pressed.connect(func() -> void: spawn_stress_requested.emit())
	cmd_bar.add_child(bench_btn)

	_cancel_mode_btn = _make_btn("CANCEL BUILD", 190)
	_cancel_mode_btn.visible = false
	_cancel_mode_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_cancel_mode_btn.offset_left = -105
	_cancel_mode_btn.offset_top = 86
	_cancel_mode_btn.offset_right = 105
	_cancel_mode_btn.offset_bottom = 132
	_cancel_mode_btn.modulate = Color(1.0, 0.36, 0.34)
	_cancel_mode_btn.pressed.connect(func() -> void:
		if selection == null:
			return
		selection.cancel_placement()
		selection.attack_move_armed = false
		selection.force_fire_armed = false
		selection.rally_point_armed = false
		selection.repair_mode_armed = false
		if input_ctrl != null and input_ctrl.touch_mode != "select":
			input_ctrl.set_touch_mode("select")
			_mode_btn.text = "Mode: Select"
			_mode_btn.modulate = Color.WHITE
	)
	root.add_child(_cancel_mode_btn)

	_rotate_place_btn = _make_btn("ROTATE GATE", 140)
	_rotate_place_btn.visible = false
	_rotate_place_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_rotate_place_btn.offset_left = 116
	_rotate_place_btn.offset_top = 86
	_rotate_place_btn.offset_right = 256
	_rotate_place_btn.offset_bottom = 132
	_rotate_place_btn.modulate = Color(0.55, 0.92, 1.0)
	_rotate_place_btn.pressed.connect(func() -> void:
		if selection != null:
			var axis: String = selection.rotate_placement_gate()
			show_toast("Gate axis: %s" % ("NE-SW" if axis == "y" else "NW-SE"), 1.4)
	)
	root.add_child(_rotate_place_btn)

	_eva_toast = Label.new()
	_eva_toast.visible = false
	_eva_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eva_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_eva_toast.offset_top = 60
	_eva_toast.offset_bottom = 84
	_eva_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_eva_toast.add_theme_font_size_override("font_size", 14)
	_eva_toast.modulate = Color(1.0, 0.88, 0.36)
	root.add_child(_eva_toast)

	# Victory / Defeat banner with Battle Statistics
	_outcome_panel = PanelContainer.new()
	_outcome_panel.visible = false
	_outcome_panel.set_anchors_preset(Control.PRESET_CENTER)
	_outcome_panel.offset_left = -250
	_outcome_panel.offset_top = -130
	_outcome_panel.offset_right = 250
	_outcome_panel.offset_bottom = 130
	_outcome_panel.add_theme_stylebox_override(
		"panel", _make_panel_style(Color(0.05, 0.08, 0.13, 0.96), Color(0.95, 0.72, 0.18))
	)
	root.add_child(_outcome_panel)

	var ovbox := VBoxContainer.new()
	ovbox.alignment = BoxContainer.ALIGNMENT_CENTER
	ovbox.add_theme_constant_override("separation", 10)
	_outcome_panel.add_child(ovbox)

	_outcome_label = Label.new()
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.add_theme_font_size_override("font_size", 16)
	ovbox.add_child(_outcome_label)

	var obtn_row := HBoxContainer.new()
	obtn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	obtn_row.add_theme_constant_override("separation", 10)
	ovbox.add_child(obtn_row)

	var restart_btn: Button = _make_btn("Rematch", 120)
	restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	obtn_row.add_child(restart_btn)

	var menu_back_btn: Button = _make_btn("Skirmish Menu", 140)
	menu_back_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	obtn_row.add_child(menu_back_btn)


func _make_btn(label_text: String, min_w: float = 0.0) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, 42)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 12)
	return btn


func _make_panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _focus_player_hq() -> void:
	if buildings == null or camera_ref == null or world == null:
		return
	var hq: Dictionary = buildings.find_hq_building(Services.player_faction(self))
	if not hq.is_empty():
		camera_ref.focus_world_iso(world.grid_to_iso(hq["pos"]))


func _rebuild_production_items() -> void:
	if _prod_grid == null or production == null:
		return
	for child in _prod_grid.get_children():
		child.queue_free()
	_prod_item_btns.clear()
	_last_built_tab = _active_tab
	var player_f: String = Services.player_faction(self)
	var items: Array[Dictionary] = production.get_available_items(_active_tab, player_f)
	for def in items:
		var item_id: String = str(def["id"])
		var icon_id: String = str(def.get("icon_id", ""))
		var s_name: String = str(def.get("short_name", item_id))
		var cost_v: int = int(def.get("cost", 0))
		var pwr_delta: int = int(def.get("power_delta", 0))
		var role_tag: String = str(def.get("role_tag", ""))
		var cameo: Dictionary = _create_cameo_tile(item_id, s_name, cost_v, pwr_delta, icon_id, role_tag)
		_prod_grid.add_child(cameo["root"])
		_prod_item_btns.append(cameo)


func _create_cameo_tile(
	item_id: String, s_name: String, cost_v: int, pwr_delta: int, icon_id: String = "", role_tag: String = ""
) -> Dictionary:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(118, 108)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	var normal_style: StyleBoxFlat = _make_panel_style(Color(0.08, 0.11, 0.16, 0.96), Color(0.28, 0.44, 0.62))
	normal_style.content_margin_left = 2
	normal_style.content_margin_right = 2
	normal_style.content_margin_top = 2
	normal_style.content_margin_bottom = 2
	frame.add_theme_stylebox_override("panel", normal_style)

	var overlay_root := Control.new()
	overlay_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay_root.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_child(overlay_root)

	var img := TextureRect.new()
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.texture = _get_cameo_texture(item_id, icon_id)
	overlay_root.add_child(img)

	# Build progress sweep veil drawn right over the cameo
	var sweep := ColorRect.new()
	sweep.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sweep.color = Color(0.10, 0.65, 0.96, 0.34)
	sweep.anchor_bottom = 0.0
	sweep.visible = false
	sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(sweep)

	# Locked / dimmed veil
	var lock_veil := ColorRect.new()
	lock_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock_veil.color = Color(0.02, 0.03, 0.05, 0.68)
	lock_veil.visible = false
	lock_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(lock_veil)

	# Bottom opaque caption strip (covers baked atlas labels completely)
	var cap_bg := ColorRect.new()
	cap_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap_bg.offset_top = -34
	cap_bg.color = Color(0.03, 0.06, 0.11, 1.0)
	cap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(cap_bg)

	var cap_lbl := Label.new()
	cap_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap_lbl.offset_top = -34
	cap_lbl.offset_left = 2
	cap_lbl.offset_right = -2
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap_lbl.add_theme_font_size_override("font_size", 11)
	cap_lbl.text = "%s\n$%d" % [s_name, cost_v]
	cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(cap_lbl)

	# Top-right opaque backing + queue badge or power delta tag (hides baked pills)
	var badge_bg := ColorRect.new()
	badge_bg.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge_bg.offset_left = -56
	badge_bg.offset_top = 0
	badge_bg.offset_right = 0
	badge_bg.offset_bottom = 22
	badge_bg.color = Color(0.03, 0.06, 0.11, 0.98)
	badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(badge_bg)

	var badge_lbl := Label.new()
	badge_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge_lbl.offset_left = -52
	badge_lbl.offset_top = 2
	badge_lbl.offset_right = -4
	badge_lbl.offset_bottom = 20
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_lbl.add_theme_font_size_override("font_size", 11)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(badge_lbl)

	# Top-left READY / LOCK tag with dark backing
	var status_bg := ColorRect.new()
	status_bg.set_anchors_preset(Control.PRESET_TOP_LEFT)
	status_bg.offset_left = 0
	status_bg.offset_top = 0
	status_bg.offset_right = 68
	status_bg.offset_bottom = 20
	status_bg.color = Color(0.03, 0.06, 0.11, 0.94)
	status_bg.visible = false
	status_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(status_bg)

	var status_lbl := Label.new()
	status_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	status_lbl.offset_left = 4
	status_lbl.offset_top = 2
	status_lbl.offset_right = 112
	status_lbl.offset_bottom = 20
	status_lbl.add_theme_font_size_override("font_size", 10)
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(status_lbl)

	# Transparent click button with MOUSE_FILTER_PASS so vertical touch drags scroll cleanly
	var click_btn := Button.new()
	click_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	click_btn.flat = true
	click_btn.focus_mode = Control.FOCUS_NONE
	click_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	click_btn.tooltip_text = "%s ($%d)" % [s_name, cost_v]
	if not role_tag.is_empty():
		click_btn.tooltip_text += " [%s]" % role_tag
	if pwr_delta != 0:
		click_btn.tooltip_text += " | PWR %+d" % pwr_delta
	click_btn.pressed.connect(func() -> void: _on_prod_item_pressed(item_id))
	overlay_root.add_child(click_btn)

	return {
		"id": item_id,
		"short_name": s_name,
		"cost": cost_v,
		"pwr_delta": pwr_delta,
		"root": frame,
		"img": img,
		"sweep": sweep,
		"lock_veil": lock_veil,
		"cap_lbl": cap_lbl,
		"badge_lbl": badge_lbl,
		"status_bg": status_bg,
		"status_lbl": status_lbl,
		"btn": click_btn,
		"style": normal_style,
	}


func _on_prod_item_pressed(item_id: String) -> void:
	if production == null:
		return
	var player_f: String = Services.player_faction(self)
	var is_struct: bool = _active_tab == "building" or _active_tab == "defense"
	if is_struct and production.get_ready_for_tab(player_f, _active_tab) == item_id:
		selection.arm_building_placement(item_id, _active_tab)
		return
	production.queue_item(_active_tab, item_id, player_f, buildings)


func _process(delta: float) -> void:
	if sim == null or units == null or buildings == null:
		return
	_refresh_accum += delta
	if _refresh_accum < HUD_REFRESH_INTERVAL:
		return
	_refresh_accum = 0.0

	var gm: Node = Services.game_manager(self)
	if gm == null:
		return
	var player_f: String = str(gm.get("player_faction"))
	var enemy_f: String = str(gm.get("enemy_faction"))
	var pwr: Dictionary = buildings.get_power_balance(player_f)
	var net_pwr: int = int(pwr["net"])
	var p_units: int = units.count_alive(player_f)
	var e_units: int = 0
	var is_ffa: bool = false
	if gm.has_method("get_ai_commander_ids"):
		var ai_ids: Array = gm.call("get_ai_commander_ids")
		is_ffa = ai_ids.size() > 1
		for aid in ai_ids:
			e_units += units.count_alive(str(aid))
	else:
		e_units = units.count_alive(enemy_f)
	var credits_val: int = int(gm.get("credits"))
	var hz_val: int = int(gm.get("sim_hz"))
	var spd_val: float = float(gm.get("game_speed"))
	var cur_state: int = int(gm.get("state"))

	if renderer != null:
		var rstats: Dictionary = renderer.get_render_stats()
		_grid_btn.text = "Grid*" if bool(rstats.get("grid_overlay", false)) else "Grid"
	if _eva_toast != null and _eva_toast.visible:
		_eva_toast_timer -= HUD_REFRESH_INTERVAL
		if _eva_toast_timer <= 0.0:
			_eva_toast.visible = false
	if audio_ref != null and _mute_btn != null:
		_mute_btn.text = "Mute" if audio_ref.muted else "SFX*"
	if fog_ref != null and _fog_btn != null:
		_fog_btn.text = "Fog*" if fog_ref.enabled else "Fog"

	var pwr_tag: String = " LOW!" if bool(pwr["low_power"]) else ""
	var inc_txt: String = ""
	if resources != null:
		var cap_v: int = resources.get_storage_capacity(player_f, buildings)
		var cap_s: String = "/%d" % cap_v if cap_v > 0 else ""
		var full_s: String = " SILO!" if resources.is_storage_full(player_f, buildings) else ""
		inc_txt = "%s%s (+%d/m)" % [cap_s, full_s, resources.get_income_per_minute(player_f)]

	_stats_label.text = (
		"Cr %d%s | Pwr %+d%s | %d vs %d"
		% [
			credits_val,
			inc_txt,
			net_pwr,
			pwr_tag,
			p_units,
			e_units,
		]
	)
	_build_toggle_btn.text = "Build*" if _sidebar_open else "Build"
	_hz_btn.text = "%d Hz" % hz_val
	_speed_btn.text = "%.1fx" % spd_val
	_pause_btn.text = "Resume" if cur_state == GameManagerScript.GameState.PAUSED else "Pause"

	var summary: Dictionary = units.get_selected_summary()
	var s_tot: int = int(summary["total"])
	var s_veh: int = int(summary["vehicles"])
	var s_inf: int = int(summary["infantry"])
	var s_vet: int = int(summary["veterans"]) + int(summary["elites"])
	var sel_b: Dictionary = buildings.get_selected_building()
	var show_b_ops: bool = not sel_b.is_empty() and str(sel_b["faction"]) == player_f
	if s_tot == 0:
		if show_b_ops:
			var b_hp_pct: int = int(round(clampf(float(sel_b["hp"]) / maxf(1.0, float(sel_b["max_hp"])), 0.0, 1.0) * 100.0))
			var rep_tag: String = " [R]" if bool(sel_b["repairing"]) else ""
			_sel_label.text = "%s %d%%%s" % [str(sel_b.get("short_name", "Bld")), b_hp_pct, rep_tag]
		else:
			_sel_label.text = "Sel: 0"
	elif s_vet > 0:
		_sel_label.text = "Sel:%d (%dV/%dI %d*)" % [s_tot, s_veh, s_inf, s_vet]
	else:
		_sel_label.text = "Sel:%d (%dV/%dI)" % [s_tot, s_veh, s_inf]

	_repair_btn.visible = show_b_ops
	_sell_btn.visible = show_b_ops
	if show_b_ops:
		_repair_btn.text = "Repair*" if bool(sel_b["repairing"]) else "Repair"
	var show_rally: bool = show_b_ops and not str(sel_b.get("produces", "")).is_empty()
	if _rally_btn != null:
		_rally_btn.visible = show_rally
		_rally_btn.text = "Rally*" if (show_rally and selection.rally_point_armed) else "Rally"
	if _dump_btn != null:
		_dump_btn.visible = _has_selected_harvester()
	_refresh_contextual_touch_controls(sel_b, player_f)

	_atk_move_btn.text = "Atk-Move*" if selection.attack_move_armed else "Atk-Move"
	if _repair_mode_btn != null:
		_repair_mode_btn.text = "Repair*" if selection.repair_mode_armed else "Repair"
		_repair_mode_btn.modulate = (
			Color(1.0, 0.88, 0.25) if selection.repair_mode_armed else Color.WHITE
		)
	if _force_fire_btn != null:
		_force_fire_btn.text = "Force-Fire*" if selection.force_fire_armed else "Force-Fire"
	if _rotate_place_btn != null:
		_rotate_place_btn.visible = selection.is_gate_placement_active()
	if _cancel_mode_btn != null:
		if selection.placement_active:
			if selection.is_wall_placement_active():
				_cancel_mode_btn.text = "DRAG LINE OR TAP WALL  •  CANCEL"
			elif selection.is_gate_placement_active():
				_cancel_mode_btn.text = "TAP TO PLACE GATE  •  CANCEL"
			else:
				_cancel_mode_btn.text = "TAP VALID TILE TO PLACE  •  CANCEL"
			_cancel_mode_btn.visible = true
		elif selection.repair_mode_armed:
			_cancel_mode_btn.text = "TAP STRUCTURE TO REPAIR  •  CANCEL"
			_cancel_mode_btn.visible = true
		elif selection.rally_point_armed:
			_cancel_mode_btn.text = "TAP RALLY POINT  •  CANCEL"
			_cancel_mode_btn.visible = true
		elif selection.attack_move_armed:
			_cancel_mode_btn.text = "TAP DESTINATION  •  CANCEL ATK-MOVE"
			_cancel_mode_btn.visible = true
		elif selection.force_fire_armed:
			_cancel_mode_btn.text = "TAP TARGET  •  CANCEL FIRE"
			_cancel_mode_btn.visible = true
		elif input_ctrl != null and input_ctrl.touch_mode == "pan":
			_cancel_mode_btn.text = "PAN MODE  •  EXIT TO SELECT"
			_cancel_mode_btn.visible = true
		else:
			_cancel_mode_btn.visible = false
	_queue_btn.text = "Queue*" if selection.queue_mode else "Queue"
	_queue_btn.modulate = Color(1.0, 0.84, 0.34) if selection.queue_mode else Color.WHITE
	_grp_set_btn.text = "Set*" if selection.group_assign_mode else "Set"
	for i in range(_grp_btns.size()):
		var cnt: int = selection.get_control_group_count(i + 1)
		_grp_btns[i].text = "G%d:%d" % [i + 1, cnt] if cnt > 0 else "G%d" % (i + 1)
	_refresh_production_sidebar(player_f)

	if cur_state == GameManagerScript.GameState.VICTORY:
		_outcome_panel.visible = true
		var enemy_name: String = (
			"All Rivals"
			if is_ffa
			else (str(gm.call("get_faction_display_name", enemy_f)) if gm.has_method("get_faction_display_name") else "Enemy")
		)
		var summary_v: String = stats_ref.get_summary_text(player_f, enemy_f) if stats_ref != null else ""
		_outcome_label.text = "VICTORY — %s Defeated\n\n%s" % [enemy_name, summary_v]
	elif cur_state == GameManagerScript.GameState.DEFEAT:
		_outcome_panel.visible = true
		var player_name: String = str(gm.call("get_faction_display_name", player_f)) if gm.has_method("get_faction_display_name") else "Command"
		var summary_d: String = stats_ref.get_summary_text(player_f, enemy_f) if stats_ref != null else ""
		_outcome_label.text = "DEFEAT — %s Lost\n\n%s" % [player_name, summary_d]
	else:
		_outcome_panel.visible = false


func _refresh_production_sidebar(player_f: String) -> void:
	if production == null or _sidebar_wrapper == null or not _sidebar_wrapper.visible:
		return
	if _power_bar != null:
		_power_bar.queue_redraw()
	if _last_built_tab != _active_tab:
		_rebuild_production_items()
	for tk in _tab_btns.keys():
		var tb: Button = _tab_btns[tk]
		var lbl: String = _tab_short_label(str(tk))
		var is_active: bool = str(tk) == _active_tab
		tb.text = "%s*" % lbl if is_active else lbl
		tb.modulate = Color(0.55, 0.94, 1.0) if is_active else Color.WHITE

	var is_struct: bool = _active_tab == "building" or _active_tab == "defense"
	var ready_id: String = production.get_ready_for_tab(player_f, _active_tab) if is_struct else ""
	var active: Dictionary = production.get_active_entry(player_f, _active_tab)
	var active_id: String = str(active.get("id", "")) if not active.is_empty() else ""
	var active_prog: float = float(active.get("progress", 0.0)) if not active.is_empty() else 0.0

	if is_struct and not ready_id.is_empty():
		_prod_status_lbl.text = "READY: Tap map to place"
		_prod_progress_bar.value = 100.0
		_prod_progress_bar.modulate = Color(0.24, 0.96, 0.56)
	elif active.is_empty():
		_prod_status_lbl.text = "Queue: Idle"
		_prod_progress_bar.value = 0.0
		_prod_progress_bar.modulate = Color(0.50, 0.62, 0.78)
	else:
		var pct: int = int(round(active_prog * 100.0))
		var stalled: bool = bool(active["stalled"])
		_prod_status_lbl.text = "%d%%%s" % [pct, " (Low Cr)" if stalled else ""]
		_prod_progress_bar.value = clampf(active_prog * 100.0, 0.0, 100.0)
		_prod_progress_bar.modulate = (
			Color(0.98, 0.72, 0.18) if stalled else Color(0.26, 0.85, 1.0)
		)

	for entry in _prod_item_btns:
		var item_id: String = str(entry["id"])
		var s_name: String = str(entry["short_name"])
		var cost_v: int = int(entry["cost"])
		var pwr_d: int = int(entry["pwr_delta"])
		var btn: Button = entry["btn"]
		var sweep: ColorRect = entry["sweep"]
		var lock_veil: ColorRect = entry["lock_veil"]
		var cap_lbl: Label = entry["cap_lbl"]
		var badge_lbl: Label = entry["badge_lbl"]
		var status_lbl: Label = entry["status_lbl"]
		var style: StyleBoxFlat = entry["style"]

		var q_cnt: int = production.get_queue_count(player_f, _active_tab, item_id)
		var is_ready: bool = is_struct and ready_id == item_id
		var can_q: bool = production.can_queue_item(_active_tab, item_id, player_f, buildings)
		var missing_req: String = production.get_missing_prereq_label(
			_active_tab, item_id, player_f, buildings
		)
		var eff_cost: int = production.get_effective_item_cost(_active_tab, item_id, player_f, buildings)
		if eff_cost <= 0:
			eff_cost = cost_v

		cap_lbl.text = "%s\n$%d" % [s_name, eff_cost]
		cap_lbl.modulate = Color(0.45, 0.98, 0.68) if eff_cost < cost_v else Color.WHITE
		if is_ready:
			style.border_color = Color(0.22, 0.96, 0.52)
			status_lbl.text = "READY"
			status_lbl.modulate = Color(0.32, 1.0, 0.58)
			badge_lbl.text = ""
			sweep.visible = false
			lock_veil.visible = false
			btn.disabled = false
		elif q_cnt > 0:
			style.border_color = Color(0.28, 0.84, 1.0)
			status_lbl.text = ("%d%%" % int(round(active_prog * 100.0))) if active_id == item_id else "QUEUED"
			status_lbl.modulate = Color(0.42, 0.92, 1.0)
			badge_lbl.text = "x%d" % q_cnt
			badge_lbl.modulate = Color(1.0, 0.90, 0.35)
			sweep.visible = (active_id == item_id)
			sweep.anchor_bottom = clampf(active_prog, 0.0, 1.0)
			lock_veil.visible = false
			btn.disabled = false
		elif not can_q and not missing_req.is_empty():
			style.border_color = Color(0.28, 0.30, 0.36)
			status_lbl.text = "REQ:%s" % missing_req.left(12)
			status_lbl.modulate = Color(0.95, 0.56, 0.38)
			badge_lbl.text = ""
			sweep.visible = false
			lock_veil.visible = true
			btn.disabled = true
			btn.tooltip_text = "%s — Requires: %s" % [s_name, missing_req]
		else:
			style.border_color = Color(0.28, 0.44, 0.62) if can_q else Color(0.26, 0.28, 0.34)
			status_lbl.text = ""
			badge_lbl.text = ("%+d" % pwr_d) if pwr_d != 0 else ""
			badge_lbl.modulate = Color(0.34, 0.94, 0.54) if pwr_d > 0 else Color(0.98, 0.62, 0.32)
			sweep.visible = false
			lock_veil.visible = not can_q
			btn.disabled = not can_q
		var status_bg: ColorRect = entry.get("status_bg", null)
		if status_bg != null:
			status_bg.visible = not status_lbl.text.is_empty()


func _tab_short_label(tab_key: String) -> String:
	if tab_key == "building":
		return "Build"
	if tab_key == "defense":
		return "Defense"
	if tab_key == "infantry":
		return "Infantry"
	if tab_key == "naval":
		return "Naval"
	if tab_key == "air":
		return "Air"
	return "Vehicle"


func _draw_power_meter() -> void:
	if _power_bar == null or buildings == null:
		return
	var sz: Vector2 = _power_bar.size
	_power_bar.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.08, 0.12, 0.94))
	_power_bar.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.30, 0.42, 0.54), false, 1.2)
	var player_f: String = Services.player_faction(self)
	var pwr: Dictionary = buildings.get_power_balance(player_f)
	var produced: float = float(pwr["produced"])
	var drained: float = float(pwr["drained"])
	var net_pwr: int = int(pwr["net"])
	var low_pwr: bool = bool(pwr["low_power"])
	var max_scale: float = maxf(240.0, maxf(produced, drained) * 1.15)
	var segs: int = 14
	var gap: float = 3.0
	var pad: float = 4.0
	var usable_h: float = maxf(20.0, sz.y - pad * 2.0)
	var seg_h: float = (usable_h - gap * float(segs - 1)) / float(segs)
	var prod_segs: int = clampi(int(ceil(produced / max_scale * float(segs))), 0, segs)
	var drain_ratio: float = clampf(drained / max_scale, 0.0, 1.0)
	var fill_col := Color(0.18, 0.88, 0.46)
	if low_pwr:
		fill_col = Color(0.96, 0.24, 0.22)
	elif net_pwr <= 40:
		fill_col = Color(0.96, 0.72, 0.16)
	for i in range(segs):
		var sy: float = sz.y - pad - seg_h - float(i) * (seg_h + gap)
		var r := Rect2(pad, sy, maxf(4.0, sz.x - pad * 2.0), seg_h)
		_power_bar.draw_rect(r, fill_col if i < prod_segs else Color(0.15, 0.19, 0.24, 0.75))
	var marker_y: float = sz.y - pad - drain_ratio * usable_h
	_power_bar.draw_line(
		Vector2(1.0, marker_y),
		Vector2(sz.x - 1.0, marker_y),
		Color(1.0, 0.96, 0.82, 0.95),
		2.0
	)


func _on_storage_full(faction_id: String) -> void:
	if faction_id == Services.player_faction(self):
		show_toast("Silos needed — Ore storage full!", 3.0)


func _has_selected_harvester() -> bool:
	if units == null:
		return false
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if not u.is_empty() and u["alive"] and bool(u.get("is_harvester", false)):
			return true
	return false


func _refresh_contextual_touch_controls(sel_b: Dictionary, player_f: String) -> void:
	if _ctx_row == null or selection == null or units == null:
		return
	var show_deploy: bool = false
	var show_unload: bool = false
	for uid in units.get_selected_ids():
		var u: Dictionary = units.get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		if bool(u.get("is_mcv", false)):
			show_deploy = true
		if bool(u.get("is_transport", false)) and not (u.get("passengers", []) as Array).is_empty():
			show_unload = true
	var is_own_b: bool = not sel_b.is_empty() and str(sel_b.get("faction", "")) == player_f
	var show_pack_hq: bool = is_own_b and bool(sel_b.get("is_hq", false))
	var show_gate: bool = is_own_b and bool(sel_b.get("is_gate", false))
	var occ: Array = sel_b.get("garrison_occupants", []) if not sel_b.is_empty() else []
	var show_ungarr: bool = (
		not sel_b.is_empty()
		and not occ.is_empty()
		and (is_own_b or str(sel_b.get("garrison_faction", "")) == player_f)
	)
	var show_garr: bool = selection.can_garrison_selected()
	var show_bridge: bool = not selection.find_repairable_bridge_for_selected().is_empty()
	var show_load: bool = not selection.find_loadable_passenger_for_transport().is_empty()

	_deploy_btn.visible = show_deploy
	_pack_hq_btn.visible = show_pack_hq
	_gate_btn.visible = show_gate
	if _rotate_gate_btn != null:
		_rotate_gate_btn.visible = show_gate
	if show_gate:
		_gate_btn.text = "Close Gate" if bool(sel_b.get("gate_open", false)) else "Open Gate"
	_garrison_btn.visible = show_garr
	_ungarrison_btn.visible = show_ungarr
	_bridge_btn.visible = show_bridge
	_load_tr_btn.visible = show_load
	_unload_tr_btn.visible = show_unload
	var has_any_sel: bool = not units.get_selected_ids().is_empty() or not sel_b.is_empty()
	if _deselect_btn != null:
		_deselect_btn.visible = has_any_sel
	var show_rally: bool = is_own_b and not str(sel_b.get("produces", "")).is_empty()
	var any_ctx: bool = (
		has_any_sel
		or is_own_b
		or show_rally
		or show_deploy
		or show_pack_hq
		or show_gate
		or show_garr
		or show_ungarr
		or show_bridge
		or show_load
		or show_unload
	)
	_ctx_row.visible = any_ctx
	if _ctx_scroll != null:
		_ctx_scroll.visible = any_ctx
