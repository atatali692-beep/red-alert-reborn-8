class_name MainMenuOverlay
extends CanvasLayer
## VENTURIS: Command — Modern 2027 Cinematic Main Menu & Tactical Lobby overlay.
## Displays animated key-art backdrop with atmospheric embers, radar sweep,
## asymmetric obsidian glassmorphic command rail, skirmish theater configuration,
## saved battle browser, settings, and faction briefings.

signal launch_skirmish(config: Dictionary)
signal resume_requested()
signal save_slot_requested(slot_name: String)
signal load_slot_requested(slot_name: String)
signal exit_requested()
signal settings_changed()

const KEYART_PATH: String = "res://assets/branding/venturis_keyart.jpg"
const ICON_PATH: String = "res://assets/branding/venturis_icon_192.png"

const OBSIDIAN_BG: Color = Color(0.03, 0.05, 0.09, 1.0)
const GLASS_HOME: Color = Color(0.04, 0.07, 0.12, 0.80)
const GLASS_PANEL: Color = Color(0.04, 0.07, 0.13, 0.90)
const CARD_BG: Color = Color(0.07, 0.11, 0.18, 0.86)
const ACCENT_CYAN: Color = Color(0.24, 0.82, 0.99)
const ACCENT_GOLD: Color = Color(0.96, 0.75, 0.24)
const ACCENT_GREEN: Color = Color(0.20, 0.90, 0.56)
const ACCENT_RED: Color = Color(0.94, 0.30, 0.28)
const TEXT_MUTED: Color = Color(0.68, 0.79, 0.90)
const BORDER_SUBTLE: Color = Color(0.24, 0.42, 0.58, 0.65)

var _root: Control
var _keyart_rect: TextureRect
var _fx_layer: Control
var _home_panel: PanelContainer
var _lobby_panel: PanelContainer
var _load_panel: PanelContainer
var _settings_panel: PanelContainer
var _about_panel: PanelContainer
var _corner_sig: Label

var _resume_btn: Button
var _save_menu_btn: Button
var _save_bar: HBoxContainer
var _save_name_edit: LineEdit
var _saves_list: VBoxContainer
var _master_slider: HSlider
var _music_slider: HSlider
var _sfx_slider: HSlider
var _voice_slider: HSlider
var _mute_check: CheckButton
var _speed_opt: OptionButton
var _hz_opt: OptionButton

var _match_active: bool = false
var _audio_ref: AudioManager
var _anim_t: float = 0.0
var _intro_alpha: float = 0.0
var _particles: Array[Dictionary] = []

var _map_list: VBoxContainer
var _map_title_lbl: Label
var _map_desc_lbl: Label
var _map_preview: Control
var _preview_map_data: Dictionary = {}
var _map_btns: Dictionary = {}

var _p_faction_btn: OptionButton
var _p_sub_btn: OptionButton
var _p_bonus_lbl: Label
var _p_color_row: HBoxContainer
var _p_color_btns: Dictionary = {}

var _e_faction_btn: OptionButton
var _e_sub_btn: OptionButton
var _e_bonus_lbl: Label
var _e_color_row: HBoxContainer
var _e_color_btns: Dictionary = {}

var _diff_btn: OptionButton
var _cred_btn: OptionButton
var _fog_check: CheckButton

var _selected_map_id: String = "crown_archipelago_224"
var _p_faction: String = "aegis_alliance"
var _p_sub: String = "levant_republic"
var _p_color: String = "blue"
var _e_faction: String = "iron_pact"
var _e_sub: String = "al_qasr"
var _e_color: String = "red"
var _difficulty: String = "normal"
var _credits: int = 5000
var _fog_enabled: bool = true
var _player_count: int = 2
var _ai3_faction: String = "aegis_alliance"
var _ai4_faction: String = "iron_pact"
var _ffa_count_btn: OptionButton
var _ai3_row: HBoxContainer
var _ai4_row: HBoxContainer


func _ready() -> void:
	layer = 10
	_init_particles()
	_build_ui()
	_populate_from_registry()
	show_home()


func _process(delta: float) -> void:
	if not visible:
		return
	var dt: float = minf(delta, 0.05)
	_anim_t += dt
	if _intro_alpha < 1.0:
		_intro_alpha = minf(1.0, _intro_alpha + dt * 2.2)
		if _home_panel != null:
			_home_panel.modulate = Color(1.0, 1.0, 1.0, _intro_alpha)
		if _corner_sig != null:
			_corner_sig.modulate = Color(1.0, 1.0, 1.0, _intro_alpha * 0.72)

	if _keyart_rect != null and _keyart_rect.texture != null:
		var sz: Vector2 = _keyart_rect.size
		if sz.x > 10.0 and sz.y > 10.0:
			var zoom: float = 1.09 + sin(_anim_t * 0.22) * 0.025
			var pan_x: float = sin(_anim_t * 0.14) * sz.x * 0.018
			var pan_y: float = cos(_anim_t * 0.11) * sz.y * 0.012
			_keyart_rect.pivot_offset = sz * 0.5
			_keyart_rect.scale = Vector2(zoom, zoom)
			_keyart_rect.position = Vector2(pan_x, pan_y)

	for p in _particles:
		p["x"] = float(p["x"]) + float(p["vx"]) * dt
		p["y"] = float(p["y"]) + float(p["vy"]) * dt
		if float(p["y"]) < -0.04 or float(p["x"]) > 1.05:
			p["x"] = fposmod(float(p["seed"]) * 0.73 + _anim_t * 0.09, 1.0)
			p["y"] = 1.03

	if _fx_layer != null:
		_fx_layer.queue_redraw()
	if _lobby_panel != null and _lobby_panel.visible and _map_preview != null:
		_map_preview.queue_redraw()


func set_runtime_services(audio: AudioManager) -> void:
	_audio_ref = audio


func set_match_active(active: bool) -> void:
	_match_active = active
	if _resume_btn != null:
		_resume_btn.visible = active
	if _save_menu_btn != null:
		_save_menu_btn.visible = active


func show_home(match_active: bool = false) -> void:
	set_match_active(match_active)
	visible = true
	_intro_alpha = 0.0
	_home_panel.visible = true
	_lobby_panel.visible = false
	_load_panel.visible = false
	_settings_panel.visible = false
	_about_panel.visible = false
	if _corner_sig != null:
		_corner_sig.visible = true


func show_lobby() -> void:
	visible = true
	_home_panel.visible = false
	_lobby_panel.visible = true
	_load_panel.visible = false
	_settings_panel.visible = false
	_about_panel.visible = false
	if _corner_sig != null:
		_corner_sig.visible = false
	_refresh_lobby_view()


func show_load_panel(include_save: bool = false) -> void:
	visible = true
	_home_panel.visible = false
	_lobby_panel.visible = false
	_load_panel.visible = true
	_settings_panel.visible = false
	_about_panel.visible = false
	if _corner_sig != null:
		_corner_sig.visible = false
	if _save_bar != null:
		_save_bar.visible = include_save or _match_active
	_refresh_saves_list()


func show_settings_panel() -> void:
	visible = true
	_home_panel.visible = false
	_lobby_panel.visible = false
	_load_panel.visible = false
	_settings_panel.visible = true
	_about_panel.visible = false
	if _corner_sig != null:
		_corner_sig.visible = false
	_sync_settings_from_runtime()


func hide_menu() -> void:
	visible = false


func _init_particles() -> void:
	_particles.clear()
	for i in range(28):
		var fi: float = float(i)
		var is_ember: bool = (i % 3) == 0
		_particles.append({
			"x": fposmod(fi * 0.371, 1.0),
			"y": fposmod(fi * 0.619, 1.0),
			"vx": 0.008 + fposmod(fi * 0.017, 0.016),
			"vy": -(0.015 + fposmod(fi * 0.023, 0.032)),
			"r": 1.3 + fposmod(fi * 0.71, 2.2),
			"ember": is_ember,
			"seed": fi + 1.0,
		})


func _safe_load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			return ImageTexture.create_from_image(img)
	return null


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.clip_contents = true
	add_child(_root)

	var base_bg := ColorRect.new()
	base_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	base_bg.color = OBSIDIAN_BG
	_root.add_child(base_bg)

	_keyart_rect = TextureRect.new()
	_keyart_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_keyart_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_keyart_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_keyart_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keyart_rect.texture = _safe_load_texture(KEYART_PATH)
	_root.add_child(_keyart_rect)

	_fx_layer = Control.new()
	_fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.draw.connect(_draw_backdrop_fx)
	_root.add_child(_fx_layer)

	_corner_sig = Label.new()
	_corner_sig.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_corner_sig.offset_left = -360
	_corner_sig.offset_top = -34
	_corner_sig.offset_right = -24
	_corner_sig.offset_bottom = -12
	_corner_sig.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_corner_sig.add_theme_font_size_override("font_size", 11)
	_corner_sig.text = "VENTURIS: COMMAND  v1.0  •  TACTICAL OPERATIONS"
	_corner_sig.modulate = Color(0.76, 0.88, 0.98, 0.72)
	_root.add_child(_corner_sig)

	_build_home_panel()
	_build_lobby_panel()
	_build_load_panel()
	_build_settings_panel()
	_build_about_panel()


func _draw_backdrop_fx() -> void:
	if _fx_layer == null:
		return
	var sz: Vector2 = _fx_layer.size
	if sz.x <= 4.0 or sz.y <= 4.0:
		return

	# Left-to-right obsidian gradient scrim so command rail pops while key-art shines
	var bands: int = 18
	for i in range(bands):
		var t: float = float(i) / float(bands)
		var x0: float = sz.x * t
		var bw: float = (sz.x / float(bands)) + 1.0
		var scrim_a: float = 0.74 * pow(1.0 - t, 1.55) + 0.14
		if _lobby_panel != null and (
			_lobby_panel.visible or _load_panel.visible
			or _settings_panel.visible or _about_panel.visible
		):
			scrim_a = maxf(scrim_a, 0.56)
		_fx_layer.draw_rect(Rect2(x0, 0.0, bw, sz.y), Color(0.02, 0.04, 0.08, scrim_a))

	# Subtle top and bottom cinematic letterbox vignettes
	_fx_layer.draw_rect(Rect2(0.0, 0.0, sz.x, sz.y * 0.11), Color(0.01, 0.03, 0.06, 0.42))
	_fx_layer.draw_rect(Rect2(0.0, sz.y * 0.84, sz.x, sz.y * 0.16), Color(0.01, 0.03, 0.06, 0.58))

	# Tactical HUD hairline grid accents on the right side
	var grid_col := Color(0.24, 0.82, 0.99, 0.05)
	for g in range(1, 5):
		var gx: float = sz.x * (0.42 + float(g) * 0.12)
		_fx_layer.draw_line(Vector2(gx, sz.y * 0.08), Vector2(gx, sz.y * 0.92), grid_col, 1.0)
	_fx_layer.draw_line(
		Vector2(sz.x * 0.36, sz.y * 0.88),
		Vector2(sz.x * 0.96, sz.y * 0.88),
		Color(0.96, 0.75, 0.24, 0.16),
		1.0
	)

	# Rotating faint radar sweep centered behind the right theater showcase
	var rc := Vector2(sz.x * 0.74, sz.y * 0.52)
	var rr: float = minf(sz.x, sz.y) * 0.36
	_fx_layer.draw_arc(rc, rr, 0.0, TAU, 64, Color(0.24, 0.82, 0.99, 0.06), 1.0)
	_fx_layer.draw_arc(rc, rr * 0.62, 0.0, TAU, 48, Color(0.24, 0.82, 0.99, 0.05), 1.0)
	var sweep_a: float = fposmod(_anim_t * 0.65, TAU)
	_fx_layer.draw_line(
		rc,
		rc + Vector2(cos(sweep_a), sin(sweep_a)) * rr,
		Color(0.24, 0.82, 0.99, 0.11),
		1.5
	)

	# Ambient embers and sunlit ocean mist particles
	for p in _particles:
		var px: float = float(p["x"]) * sz.x
		var py: float = float(p["y"]) * sz.y
		var r: float = float(p["r"])
		var pulse: float = 0.45 + 0.55 * sin(_anim_t * 2.4 + float(p["seed"]))
		var col: Color
		if bool(p["ember"]):
			col = Color(1.0, 0.66, 0.24, 0.28 * pulse)
		else:
			col = Color(0.45, 0.86, 1.0, 0.20 * pulse)
		_fx_layer.draw_circle(Vector2(px, py), r, col)


func _build_home_panel() -> void:
	_home_panel = PanelContainer.new()
	_home_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_home_panel.offset_left = 44
	_home_panel.offset_top = -300
	_home_panel.offset_right = 434
	_home_panel.offset_bottom = 300
	_home_panel.add_theme_stylebox_override("panel", _rail_style())
	_root.add_child(_home_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 9)
	_home_panel.add_child(vbox)

	# Brand crest + bold asymmetric wordmark
	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 14)
	brand_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.add_child(brand_row)

	var crest := TextureRect.new()
	crest.custom_minimum_size = Vector2(68, 68)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.texture = _safe_load_texture(ICON_PATH)
	brand_row.add_child(crest)

	var word_col := VBoxContainer.new()
	word_col.alignment = BoxContainer.ALIGNMENT_CENTER
	word_col.add_theme_constant_override("separation", 0)
	brand_row.add_child(word_col)

	var title := Label.new()
	title.text = "VENTURIS"
	title.add_theme_font_size_override("font_size", 36)
	title.modulate = Color(0.97, 0.98, 1.0)
	word_col.add_child(title)

	var sub_badge := Label.new()
	sub_badge.text = "TACTICAL  COMMAND"
	sub_badge.add_theme_font_size_override("font_size", 12)
	sub_badge.modulate = ACCENT_GOLD
	word_col.add_child(sub_badge)

	var div_line := ColorRect.new()
	div_line.custom_minimum_size = Vector2(0, 2)
	div_line.color = Color(0.24, 0.82, 0.99, 0.45)
	vbox.add_child(div_line)

	var tagline := Label.new()
	tagline.text = "AEGIS ALLIANCE   •   IRON PACT"
	tagline.add_theme_font_size_override("font_size", 11)
	tagline.modulate = TEXT_MUTED
	vbox.add_child(tagline)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(sp)

	_resume_btn = _make_btn("RESUME BATTLE", 50, ACCENT_GREEN, true)
	_resume_btn.visible = false
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vbox.add_child(_resume_btn)

	var skirmish_btn := _make_btn("NEW SKIRMISH", 54, ACCENT_GOLD, true)
	skirmish_btn.add_theme_font_size_override("font_size", 16)
	skirmish_btn.pressed.connect(show_lobby)
	vbox.add_child(skirmish_btn)

	_save_menu_btn = _make_btn("SAVE GAME", 46, ACCENT_GOLD, false)
	_save_menu_btn.visible = false
	_save_menu_btn.pressed.connect(func() -> void: show_load_panel(true))
	vbox.add_child(_save_menu_btn)

	var load_btn := _make_btn("LOAD GAME", 46, ACCENT_CYAN, false)
	load_btn.pressed.connect(func() -> void: show_load_panel(false))
	vbox.add_child(load_btn)

	var settings_btn := _make_btn("SETTINGS", 46, Color(0.68, 0.78, 0.92), false)
	settings_btn.pressed.connect(show_settings_panel)
	vbox.add_child(settings_btn)

	var about_btn := _make_btn("FACTIONS BRIEFING", 44, Color(0.56, 0.70, 0.86), false)
	about_btn.pressed.connect(func() -> void:
		_home_panel.visible = false
		_about_panel.visible = true
		if _corner_sig != null:
			_corner_sig.visible = false
	)
	vbox.add_child(about_btn)

	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(sp2)

	var exit_btn := _make_btn("EXIT GAME", 42, ACCENT_RED, false)
	exit_btn.pressed.connect(func() -> void: exit_requested.emit())
	vbox.add_child(exit_btn)


func _build_lobby_panel() -> void:
	_lobby_panel = PanelContainer.new()
	_lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
	_lobby_panel.offset_left = -580
	_lobby_panel.offset_top = -322
	_lobby_panel.offset_right = 580
	_lobby_panel.offset_bottom = 322
	_lobby_panel.add_theme_stylebox_override("panel", _glass_style(GLASS_PANEL, ACCENT_CYAN, 2, 18))
	_root.add_child(_lobby_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	_lobby_panel.add_child(outer)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer.add_child(header)

	var badge := TextureRect.new()
	badge.custom_minimum_size = Vector2(32, 32)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture = _safe_load_texture(ICON_PATH)
	header.add_child(badge)

	var h_title := Label.new()
	h_title.text = "THEATER DEPLOYMENT  •  SKIRMISH SETUP"
	h_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_title.add_theme_font_size_override("font_size", 21)
	h_title.modulate = Color(0.96, 0.98, 1.0)
	header.add_child(h_title)

	var back_btn := _make_btn("BACK", 38, Color(0.70, 0.80, 0.92), false)
	back_btn.custom_minimum_size = Vector2(96, 38)
	back_btn.pressed.connect(func() -> void: show_home(_match_active))
	header.add_child(back_btn)

	var rule_line := ColorRect.new()
	rule_line.custom_minimum_size = Vector2(0, 1)
	rule_line.color = Color(0.24, 0.82, 0.99, 0.35)
	outer.add_child(rule_line)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	outer.add_child(cols)

	# --- Column 1: Theater Map & Live Radar Preview ---
	var map_col := VBoxContainer.new()
	map_col.custom_minimum_size = Vector2(326, 0)
	map_col.add_theme_constant_override("separation", 8)
	cols.add_child(map_col)

	var mlbl := Label.new()
	mlbl.text = "01  THEATER MAP"
	mlbl.add_theme_font_size_override("font_size", 12)
	mlbl.modulate = ACCENT_GOLD
	map_col.add_child(mlbl)

	var m_scroll := ScrollContainer.new()
	m_scroll.custom_minimum_size = Vector2(0, 185)
	m_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	map_col.add_child(m_scroll)

	_map_list = VBoxContainer.new()
	_map_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_list.add_theme_constant_override("separation", 5)
	m_scroll.add_child(_map_list)

	_map_preview = Control.new()
	_map_preview.custom_minimum_size = Vector2(296, 196)
	_map_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_preview.draw.connect(_draw_map_preview)
	map_col.add_child(_map_preview)

	_map_title_lbl = Label.new()
	_map_title_lbl.add_theme_font_size_override("font_size", 14)
	_map_title_lbl.modulate = ACCENT_CYAN
	map_col.add_child(_map_title_lbl)

	_map_desc_lbl = Label.new()
	_map_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_desc_lbl.add_theme_font_size_override("font_size", 12)
	_map_desc_lbl.modulate = TEXT_MUTED
	map_col.add_child(_map_desc_lbl)

	# --- Column 2: Forces (Player & Enemy AI) ---
	var forces_col := VBoxContainer.new()
	forces_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forces_col.add_theme_constant_override("separation", 10)
	cols.add_child(forces_col)

	var flbl := Label.new()
	flbl.text = "02  COMMANDERS, NATIONS & COLORS"
	flbl.add_theme_font_size_override("font_size", 12)
	flbl.modulate = ACCENT_GOLD
	forces_col.add_child(flbl)

	var p_box := PanelContainer.new()
	p_box.add_theme_stylebox_override(
		"panel", _glass_style(Color(0.06, 0.12, 0.20, 0.90), ACCENT_CYAN, 1, 12)
	)
	forces_col.add_child(p_box)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 6)
	p_box.add_child(pv)

	var ph := Label.new()
	ph.text = "YOUR COMMAND  (PLAYER)"
	ph.add_theme_font_size_override("font_size", 13)
	ph.modulate = Color(0.50, 0.88, 1.0)
	pv.add_child(ph)

	_p_faction_btn = OptionButton.new()
	_p_faction_btn.custom_minimum_size = Vector2(0, 38)
	_p_faction_btn.add_item("Aegis Alliance", 0)
	_p_faction_btn.add_item("Iron Pact", 1)
	_p_faction_btn.item_selected.connect(func(idx: int) -> void:
		_p_faction = "aegis_alliance" if idx == 0 else "iron_pact"
		_reload_subfaction_options(_p_sub_btn, _p_faction, true)
		_refresh_lobby_view()
	)
	pv.add_child(_p_faction_btn)

	_p_sub_btn = OptionButton.new()
	_p_sub_btn.custom_minimum_size = Vector2(0, 38)
	_p_sub_btn.item_selected.connect(func(idx: int) -> void:
		_p_sub = str(_p_sub_btn.get_item_metadata(idx))
		_refresh_lobby_view()
	)
	pv.add_child(_p_sub_btn)

	_p_bonus_lbl = Label.new()
	_p_bonus_lbl.add_theme_font_size_override("font_size", 12)
	_p_bonus_lbl.modulate = ACCENT_GREEN
	pv.add_child(_p_bonus_lbl)

	var pclbl := Label.new()
	pclbl.text = "Team Color:"
	pclbl.add_theme_font_size_override("font_size", 11)
	pclbl.modulate = TEXT_MUTED
	pv.add_child(pclbl)

	_p_color_row = HBoxContainer.new()
	_p_color_row.add_theme_constant_override("separation", 6)
	pv.add_child(_p_color_row)

	var e_box := PanelContainer.new()
	e_box.add_theme_stylebox_override(
		"panel", _glass_style(Color(0.15, 0.07, 0.10, 0.90), ACCENT_RED, 1, 12)
	)
	forces_col.add_child(e_box)
	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 6)
	e_box.add_child(ev)

	var eh := Label.new()
	eh.text = "ENEMY COMMAND  (AI)"
	eh.add_theme_font_size_override("font_size", 13)
	eh.modulate = Color(1.0, 0.58, 0.54)
	ev.add_child(eh)

	_e_faction_btn = OptionButton.new()
	_e_faction_btn.custom_minimum_size = Vector2(0, 38)
	_e_faction_btn.add_item("Aegis Alliance", 0)
	_e_faction_btn.add_item("Iron Pact", 1)
	_e_faction_btn.select(1)
	_e_faction_btn.item_selected.connect(func(idx: int) -> void:
		_e_faction = "aegis_alliance" if idx == 0 else "iron_pact"
		_reload_subfaction_options(_e_sub_btn, _e_faction, false)
		_refresh_lobby_view()
	)
	ev.add_child(_e_faction_btn)

	_e_sub_btn = OptionButton.new()
	_e_sub_btn.custom_minimum_size = Vector2(0, 38)
	_e_sub_btn.item_selected.connect(func(idx: int) -> void:
		_e_sub = str(_e_sub_btn.get_item_metadata(idx))
		_refresh_lobby_view()
	)
	ev.add_child(_e_sub_btn)

	_e_bonus_lbl = Label.new()
	_e_bonus_lbl.add_theme_font_size_override("font_size", 12)
	_e_bonus_lbl.modulate = Color(1.0, 0.80, 0.44)
	ev.add_child(_e_bonus_lbl)

	var eclbl := Label.new()
	eclbl.text = "AI Color:"
	eclbl.add_theme_font_size_override("font_size", 11)
	eclbl.modulate = TEXT_MUTED
	ev.add_child(eclbl)

	_e_color_row = HBoxContainer.new()
	_e_color_row.add_theme_constant_override("separation", 6)
	ev.add_child(_e_color_row)

	# --- Column 3: Match Rules & Launch ---
	var rules_col := VBoxContainer.new()
	rules_col.custom_minimum_size = Vector2(252, 0)
	rules_col.add_theme_constant_override("separation", 10)
	cols.add_child(rules_col)

	var rlbl := Label.new()
	rlbl.text = "03  MATCH RULES"
	rlbl.add_theme_font_size_override("font_size", 12)
	rlbl.modulate = ACCENT_GOLD
	rules_col.add_child(rlbl)

	var dlbl := Label.new()
	dlbl.text = "AI Difficulty:"
	dlbl.modulate = TEXT_MUTED
	rules_col.add_child(dlbl)

	_diff_btn = OptionButton.new()
	_diff_btn.custom_minimum_size = Vector2(0, 38)
	_diff_btn.add_item("Easy", 0)
	_diff_btn.add_item("Normal", 1)
	_diff_btn.add_item("Hard", 2)
	_diff_btn.select(1)
	_diff_btn.item_selected.connect(func(idx: int) -> void:
		_difficulty = "easy" if idx == 0 else ("normal" if idx == 1 else "hard")
	)
	rules_col.add_child(_diff_btn)

	var crlbl := Label.new()
	crlbl.text = "Starting Credits:"
	crlbl.modulate = TEXT_MUTED
	rules_col.add_child(crlbl)

	_cred_btn = OptionButton.new()
	_cred_btn.custom_minimum_size = Vector2(0, 38)
	_cred_btn.add_item("$2,500 (Tight)", 0)
	_cred_btn.add_item("$5,000 (Standard)", 1)
	_cred_btn.add_item("$10,000 (High Oil)", 2)
	_cred_btn.select(1)
	_cred_btn.item_selected.connect(func(idx: int) -> void:
		_credits = 2500 if idx == 0 else (5000 if idx == 1 else 10000)
	)
	rules_col.add_child(_cred_btn)

	_fog_check = CheckButton.new()
	_fog_check.text = "Fog of War (Shroud)"
	_fog_check.button_pressed = true
	_fog_check.toggled.connect(func(pressed: bool) -> void: _fog_enabled = pressed)
	rules_col.add_child(_fog_check)

	var plbl := Label.new()
	plbl.text = "Free-For-All (No Alliances):"
	plbl.modulate = ACCENT_CYAN
	rules_col.add_child(plbl)

	_ffa_count_btn = OptionButton.new()
	_ffa_count_btn.custom_minimum_size = Vector2(0, 38)
	_ffa_count_btn.add_item("2 Players (1 vs 1)", 0)
	_ffa_count_btn.add_item("3 Players (FFA)", 1)
	_ffa_count_btn.add_item("4 Players (FFA)", 2)
	_ffa_count_btn.select(0)
	_ffa_count_btn.item_selected.connect(func(idx: int) -> void:
		_player_count = idx + 2
		if _ai3_row != null:
			_ai3_row.visible = _player_count >= 3
		if _ai4_row != null:
			_ai4_row.visible = _player_count >= 4
		if _map_preview != null:
			_map_preview.queue_redraw()
	)
	rules_col.add_child(_ffa_count_btn)

	_ai3_row = HBoxContainer.new()
	_ai3_row.visible = false
	var ai3_lbl := Label.new()
	ai3_lbl.text = "AI 3 (Green):"
	ai3_lbl.custom_minimum_size = Vector2(96, 0)
	_ai3_row.add_child(ai3_lbl)
	var ai3_opt := OptionButton.new()
	ai3_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ai3_opt.add_item("Aegis", 0)
	ai3_opt.add_item("Iron Pact", 1)
	ai3_opt.select(0)
	ai3_opt.item_selected.connect(func(idx: int) -> void:
		_ai3_faction = "aegis_alliance" if idx == 0 else "iron_pact"
	)
	_ai3_row.add_child(ai3_opt)
	rules_col.add_child(_ai3_row)

	_ai4_row = HBoxContainer.new()
	_ai4_row.visible = false
	var ai4_lbl := Label.new()
	ai4_lbl.text = "AI 4 (Gold):"
	ai4_lbl.custom_minimum_size = Vector2(96, 0)
	_ai4_row.add_child(ai4_lbl)
	var ai4_opt := OptionButton.new()
	ai4_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ai4_opt.add_item("Aegis", 0)
	ai4_opt.add_item("Iron Pact", 1)
	ai4_opt.select(1)
	ai4_opt.item_selected.connect(func(idx: int) -> void:
		_ai4_faction = "aegis_alliance" if idx == 0 else "iron_pact"
	)
	_ai4_row.add_child(ai4_opt)
	rules_col.add_child(_ai4_row)

	var flex := Control.new()
	flex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_col.add_child(flex)

	var launch_btn := _make_btn("LAUNCH BATTLE", 58, ACCENT_GREEN, true)
	launch_btn.add_theme_font_size_override("font_size", 18)
	launch_btn.pressed.connect(_emit_launch)
	rules_col.add_child(launch_btn)


func _build_load_panel() -> void:
	_load_panel = PanelContainer.new()
	_load_panel.set_anchors_preset(Control.PRESET_CENTER)
	_load_panel.offset_left = -430
	_load_panel.offset_top = -260
	_load_panel.offset_right = 430
	_load_panel.offset_bottom = 260
	_load_panel.add_theme_stylebox_override("panel", _glass_style(GLASS_PANEL, ACCENT_CYAN, 2, 18))
	_root.add_child(_load_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_load_panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)

	var title := Label.new()
	title.text = "SAVED BATTLES  •  LOAD / SAVE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = ACCENT_GOLD
	hdr.add_child(title)

	var back_btn := _make_btn("BACK", 38, Color(0.75, 0.82, 0.92), false)
	back_btn.custom_minimum_size = Vector2(96, 38)
	back_btn.pressed.connect(func() -> void: show_home(_match_active))
	hdr.add_child(back_btn)

	_save_bar = HBoxContainer.new()
	_save_bar.add_theme_constant_override("separation", 8)
	v.add_child(_save_bar)

	_save_name_edit = LineEdit.new()
	_save_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_name_edit.placeholder_text = "Save slot name (e.g. operation_alpha)"
	_save_name_edit.custom_minimum_size = Vector2(0, 42)
	_save_bar.add_child(_save_name_edit)

	var save_btn := _make_btn("Save Slot", 42, ACCENT_GOLD, true)
	save_btn.custom_minimum_size = Vector2(118, 42)
	save_btn.pressed.connect(func() -> void:
		var slot: String = _save_name_edit.text.strip_edges()
		if slot.is_empty():
			slot = "slot_%d" % int(Time.get_unix_time_from_system())
		save_slot_requested.emit(slot)
		_save_name_edit.text = ""
		_refresh_saves_list()
	)
	_save_bar.add_child(save_btn)

	var qsave_btn := _make_btn("Quick Save", 42, ACCENT_GREEN, false)
	qsave_btn.custom_minimum_size = Vector2(118, 42)
	qsave_btn.pressed.connect(func() -> void:
		save_slot_requested.emit("quick")
		_refresh_saves_list()
	)
	_save_bar.add_child(qsave_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_saves_list = VBoxContainer.new()
	_saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_list.add_theme_constant_override("separation", 7)
	scroll.add_child(_saves_list)


func _refresh_saves_list() -> void:
	if _saves_list == null:
		return
	for c in _saves_list.get_children():
		c.queue_free()
	var items: Array[Dictionary] = SaveManager.list_save_metadata()
	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No saved operations found yet."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.modulate = TEXT_MUTED
		_saves_list.add_child(empty_lbl)
		return
	for meta in items:
		var slot_id: String = str(meta["slot"])
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override(
			"panel", _glass_style(CARD_BG, BORDER_SUBTLE, 1, 10)
		)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 13)
		info.text = "%s  •  %s  |  %s\nMap: %s  •  Cr %d  •  Tick %d  •  %s" % [
			slot_id.to_upper(),
			str(meta["date_label"]),
			str(meta["ai_difficulty"]).capitalize(),
			str(meta["map_id"]),
			int(meta["credits_player"]),
			int(meta["tick_count"]),
			str(meta["player_faction"]),
		]
		row.add_child(info)

		var load_b := _make_btn("Load", 40, ACCENT_CYAN, true)
		load_b.custom_minimum_size = Vector2(88, 40)
		load_b.pressed.connect(func() -> void: load_slot_requested.emit(slot_id))
		row.add_child(load_b)

		var del_b := _make_btn("Del", 40, ACCENT_RED, false)
		del_b.custom_minimum_size = Vector2(68, 40)
		del_b.pressed.connect(func() -> void:
			SaveManager.delete_save(slot_id)
			_refresh_saves_list()
		)
		row.add_child(del_b)
		_saves_list.add_child(row_panel)


func _build_settings_panel() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.offset_left = -328
	_settings_panel.offset_top = -246
	_settings_panel.offset_right = 328
	_settings_panel.offset_bottom = 246
	_settings_panel.add_theme_stylebox_override("panel", _glass_style(GLASS_PANEL, ACCENT_CYAN, 2, 18))
	_root.add_child(_settings_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 11)
	_settings_panel.add_child(v)

	var title := Label.new()
	title.text = "SYSTEM SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.modulate = ACCENT_GOLD
	v.add_child(title)

	_master_slider = _add_slider_row(v, "Master Volume")
	_music_slider = _add_slider_row(v, "Music Volume")
	_sfx_slider = _add_slider_row(v, "SFX Volume")
	_voice_slider = _add_slider_row(v, "Command Voice")

	_mute_check = CheckButton.new()
	_mute_check.text = "Mute All Audio"
	v.add_child(_mute_check)

	var spd_row := HBoxContainer.new()
	var spd_lbl := Label.new()
	spd_lbl.text = "Default Speed:"
	spd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_row.add_child(spd_lbl)
	_speed_opt = OptionButton.new()
	_speed_opt.custom_minimum_size = Vector2(150, 36)
	_speed_opt.add_item("1.0x", 0)
	_speed_opt.add_item("1.5x", 1)
	_speed_opt.add_item("2.0x", 2)
	spd_row.add_child(_speed_opt)
	v.add_child(spd_row)

	var hz_row := HBoxContainer.new()
	var hz_lbl := Label.new()
	hz_lbl.text = "Simulation Rate:"
	hz_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hz_row.add_child(hz_lbl)
	_hz_opt = OptionButton.new()
	_hz_opt.custom_minimum_size = Vector2(150, 36)
	_hz_opt.add_item("20 Hz (Battery)", 0)
	_hz_opt.add_item("30 Hz (Balanced)", 1)
	_hz_opt.add_item("60 Hz (Smooth)", 2)
	hz_row.add_child(_hz_opt)
	v.add_child(hz_row)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)

	var apply_btn := _make_btn("APPLY & SAVE", 46, ACCENT_GREEN, true)
	apply_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_btn.pressed.connect(func() -> void:
		_apply_settings_to_runtime()
		show_home(_match_active)
	)
	btns.add_child(apply_btn)

	var back_btn := _make_btn("BACK", 46, Color(0.75, 0.82, 0.92), false)
	back_btn.custom_minimum_size = Vector2(116, 46)
	back_btn.pressed.connect(func() -> void: show_home(_match_active))
	btns.add_child(back_btn)


func _add_slider_row(parent: VBoxContainer, label_text: String) -> HSlider:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(154, 0)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	parent.add_child(row)
	return sl


func _sync_settings_from_runtime() -> void:
	if _audio_ref != null:
		_master_slider.value = _audio_ref.master_volume
		_music_slider.value = _audio_ref.music_volume
		_sfx_slider.value = _audio_ref.sfx_volume
		_voice_slider.value = _audio_ref.voice_volume
		_mute_check.button_pressed = _audio_ref.muted
	var gm: Node = Services.game_manager(self)
	if gm != null:
		var spd: float = float(gm.get("game_speed"))
		_speed_opt.select(2 if spd >= 1.9 else (1 if spd >= 1.4 else 0))
		var hz: int = int(gm.get("sim_hz"))
		_hz_opt.select(2 if hz >= 60 else (0 if hz <= 20 else 1))


func _apply_settings_to_runtime() -> void:
	if _audio_ref != null:
		_audio_ref.set_volumes(
			_master_slider.value,
			_music_slider.value,
			_sfx_slider.value,
			_voice_slider.value
		)
		_audio_ref.set_muted(_mute_check.button_pressed)
		_audio_ref.save_settings()
	var gm: Node = Services.game_manager(self)
	if gm != null:
		var spd_idx: int = _speed_opt.selected
		gm.set("game_speed", 2.0 if spd_idx == 2 else (1.5 if spd_idx == 1 else 1.0))
		var hz_idx: int = _hz_opt.selected
		gm.call("set_sim_hz", 60 if hz_idx == 2 else (20 if hz_idx == 0 else 30))
	settings_changed.emit()


func _build_about_panel() -> void:
	_about_panel = PanelContainer.new()
	_about_panel.set_anchors_preset(Control.PRESET_CENTER)
	_about_panel.offset_left = -380
	_about_panel.offset_top = -238
	_about_panel.offset_right = 380
	_about_panel.offset_bottom = 238
	_about_panel.add_theme_stylebox_override("panel", _glass_style(GLASS_PANEL, ACCENT_GOLD, 2, 18))
	_root.add_child(_about_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_about_panel.add_child(v)

	var t := Label.new()
	t.text = "VENTURIS  •  FACTIONS & SUB-NATIONS BRIEFING"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 20)
	t.modulate = ACCENT_GOLD
	v.add_child(t)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.text = (
		"AEGIS ALLIANCE — High precision, rapid rail turrets & balanced naval doctrine.\n"
		+ "  • Federation of Valeria: +8% Build Speed\n"
		+ "  • Levant Maritime Republic (جمهورية المشرق البحرية): +15% Harvest Speed, +10% Ore Yield\n"
		+ "  • Oasis Accord (تحالف الواحة): +12% Vehicle Speed, -5% Vehicle Cost\n"
		+ "  • Boreal Union: +10% Vehicle Armor HP\n\n"
		+ "IRON PACT — Heavy armor, siege artillery & relentless armored expansion.\n"
		+ "  • Krasnograd Republic: +10% Vehicle Armor HP\n"
		+ "  • Al-Qasr Vanguard (طليعة القصر): +12% Infantry HP, +10% Build Speed\n"
		+ "  • Dune Syndicate (نقابة الكثبان): +15% Vehicle Speed, +12% Ore Yield\n"
		+ "  • Valkyr Steelworks: -10% Vehicle Cost, -8% Infantry Cost\n\n"
		+ "8 independent commander colors selectable for any faction in skirmish."
	)
	v.add_child(body)

	var close_btn := _make_btn("BACK TO COMMAND", 44, ACCENT_CYAN, true)
	close_btn.pressed.connect(func() -> void: show_home(_match_active))
	v.add_child(close_btn)


func _populate_from_registry() -> void:
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return

	for c in _map_list.get_children():
		c.queue_free()
	_map_btns.clear()
	var catalog: Array = reg.call("get_map_catalog")
	var featured_list: Array = []
	for entry in catalog:
		if bool(entry.get("featured", false)):
			featured_list.append(entry)
	var shown: Array = featured_list if not featured_list.is_empty() else catalog
	for entry in shown:
		var mid: String = str(entry["id"])
		var sz_lbl: String = str(entry.get("size_label", ""))
		var title_s: String = str(entry.get("title", entry.get("short_name", mid)))
		var btn := _make_btn("%s  [%s]" % [title_s, sz_lbl], 40, BORDER_SUBTLE, false)
		btn.pressed.connect(func() -> void:
			_selected_map_id = mid
			_load_preview_map(mid)
			_refresh_lobby_view()
		)
		_map_list.add_child(btn)
		_map_btns[mid] = btn

	var colors: Array = reg.call("get_team_colors")
	_build_color_swatches(_p_color_row, _p_color_btns, colors, true)
	_build_color_swatches(_e_color_row, _e_color_btns, colors, false)

	_reload_subfaction_options(_p_sub_btn, _p_faction, true)
	_reload_subfaction_options(_e_sub_btn, _e_faction, false)
	_load_preview_map(_selected_map_id)


func _build_color_swatches(
	container: HBoxContainer, store: Dictionary, colors: Array, is_player: bool
) -> void:
	for c in container.get_children():
		c.queue_free()
	store.clear()
	for entry in colors:
		var cid: String = str(entry.get("id", "blue"))
		var hex: String = str(entry.get("hex", "#2563EB"))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(32, 32)
		btn.tooltip_text = str(entry.get("name", cid))
		btn.focus_mode = Control.FOCUS_NONE
		var sb := _glass_style(Color(hex), Color(0.15, 0.20, 0.28), 2, 2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.pressed.connect(func() -> void:
			if is_player:
				_p_color = cid
			else:
				_e_color = cid
			_refresh_lobby_view()
		)
		container.add_child(btn)
		store[cid] = sb


func _reload_subfaction_options(btn: OptionButton, faction_id: String, is_player: bool) -> void:
	btn.clear()
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	var subs: Array = reg.call("get_subfactions", faction_id)
	var pick_idx: int = 0
	var wanted: String = _p_sub if is_player else _e_sub
	for i in range(subs.size()):
		var s: Dictionary = subs[i]
		var sid: String = str(s.get("id", ""))
		var label: String = "%s (%s)" % [str(s.get("name", sid)), str(s.get("name_ar", ""))]
		btn.add_item(label, i)
		btn.set_item_metadata(i, sid)
		if sid == wanted:
			pick_idx = i
	if not subs.is_empty():
		btn.select(pick_idx)
		var final_id: String = str(btn.get_item_metadata(pick_idx))
		if is_player:
			_p_sub = final_id
		else:
			_e_sub = final_id


func _load_preview_map(map_id: String) -> void:
	var reg: Node = Services.data_registry(self)
	if reg == null:
		return
	_preview_map_data = reg.call("load_map", map_id)
	for entry in reg.call("get_map_catalog"):
		if str(entry["id"]) == map_id:
			_map_title_lbl.text = "%s (%s • %s)" % [
				str(entry.get("title", map_id)),
				str(entry.get("size_label", "")),
				str(entry.get("biome", "")),
			]
			_map_desc_lbl.text = str(entry.get("description", ""))
			break
	if _map_preview != null:
		_map_preview.queue_redraw()


func _refresh_lobby_view() -> void:
	for mid in _map_btns.keys():
		var b: Button = _map_btns[mid]
		var is_sel: bool = mid == _selected_map_id
		var col: Color = ACCENT_GOLD if is_sel else BORDER_SUBTLE
		b.add_theme_stylebox_override("normal", _btn_style(col, is_sel, false))
		b.modulate = Color(1.0, 0.96, 0.80) if is_sel else Color.WHITE

	for cid in _p_color_btns.keys():
		var sb: StyleBoxFlat = _p_color_btns[cid]
		sb.border_color = Color.WHITE if cid == _p_color else Color(0.10, 0.14, 0.20)
	for cid in _e_color_btns.keys():
		var sb: StyleBoxFlat = _e_color_btns[cid]
		sb.border_color = Color.WHITE if cid == _e_color else Color(0.10, 0.14, 0.20)

	var reg: Node = Services.data_registry(self)
	if reg != null:
		var ps: Dictionary = reg.call("get_subfaction", _p_faction, _p_sub)
		_p_bonus_lbl.text = "Doctrine: %s" % str(ps.get("specialty", "Balanced"))
		var es: Dictionary = reg.call("get_subfaction", _e_faction, _e_sub)
		_e_bonus_lbl.text = "Doctrine: %s" % str(es.get("specialty", "Balanced"))


func _draw_map_preview() -> void:
	if _map_preview == null:
		return
	var sz: Vector2 = _map_preview.size
	_map_preview.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.18, 0.28))
	if not _preview_map_data.is_empty():
		var mw: float = maxf(1.0, float(_preview_map_data.get("width", 32)))
		var mh: float = maxf(1.0, float(_preview_map_data.get("height", 32)))
		var sx: float = sz.x / mw
		var sy: float = sz.y / mh

		for feat in _preview_map_data.get("features", []):
			if typeof(feat) != TYPE_DICTIONARY:
				continue
			var op: String = str(feat.get("op", ""))
			var t: String = str(feat.get("terrain", "grass"))
			var col := Color(0.24, 0.40, 0.24)
			if t == "water":
				col = Color(0.09, 0.34, 0.56)
			elif t == "bridge":
				col = Color(0.76, 0.72, 0.62)
			elif t == "cliff":
				col = Color(0.46, 0.43, 0.38)
			elif t == "road":
				col = Color(0.44, 0.46, 0.48)
			elif t == "ramp":
				col = Color(0.66, 0.56, 0.40)
			elif t == "dirt":
				col = Color(0.40, 0.34, 0.24)
			if op == "rect":
				var r := Rect2(
					float(feat["x"]) * sx,
					float(feat["y"]) * sy,
					float(feat["w"]) * sx,
					float(feat["h"]) * sy
				)
				_map_preview.draw_rect(r, col)
			elif op == "ellipse":
				_map_preview.draw_circle(
					Vector2(float(feat["cx"]) * sx, float(feat["cy"]) * sy),
					maxf(2.0, float(feat["rx"]) * sx),
					col
				)
			elif op == "organic_river":
				var pts: Array = feat.get("points", [])
				var rw: float = maxf(2.0, float(feat.get("half_width", 3.0)) * sx * 2.0)
				for i in range(pts.size() - 1):
					_map_preview.draw_line(
						Vector2(float(pts[i][0]) * sx, float(pts[i][1]) * sy),
						Vector2(float(pts[i + 1][0]) * sx, float(pts[i + 1][1]) * sy),
						Color(0.09, 0.34, 0.56),
						rw
					)
			elif op == "line":
				var lpts: Array = feat.get("points", [])
				for i in range(lpts.size() - 1):
					_map_preview.draw_line(
						Vector2(float(lpts[i][0]) * sx, float(lpts[i][1]) * sy),
						Vector2(float(lpts[i + 1][0]) * sx, float(lpts[i + 1][1]) * sy),
						Color(0.55, 0.58, 0.62),
						1.5
					)
			elif op == "ore_field":
				_map_preview.draw_circle(
					Vector2(float(feat["cx"]) * sx, float(feat["cy"]) * sy),
					maxf(3.0, float(feat["radius"]) * sx),
					ACCENT_GOLD
				)

		# Subtle radar scanline and pulsing spawn beacons
		var sp_raw: Array = _preview_map_data.get("spawn_points", [])
		var marker_cols: Array[Color] = [
			Color(0.28, 0.86, 1.0),
			Color(1.0, 0.32, 0.28),
			Color(0.22, 0.90, 0.44),
			Color(0.98, 0.80, 0.22),
		]
		var pulse_r: float = 7.5 + sin(_anim_t * 3.8) * 2.5
		if sp_raw.size() >= 2:
			for si in range(mini(_player_count, sp_raw.size())):
				var sp: Array = sp_raw[si]
				if sp.size() >= 2:
					var mp := Vector2(float(sp[0]) * sx, float(sp[1]) * sy)
					var mc: Color = marker_cols[si % marker_cols.size()]
					_map_preview.draw_arc(mp, pulse_r, 0.0, TAU, 20, Color(mc.r, mc.g, mc.b, 0.65), 1.3)
					_map_preview.draw_circle(mp, 4.8, mc)
		else:
			var pb: Array = _preview_map_data.get("player_base_origin", [mw * 0.2, mh * 0.8])
			var eb: Array = _preview_map_data.get("enemy_base_origin", [mw * 0.8, mh * 0.2])
			var p0 := Vector2(float(pb[0]) * sx, float(pb[1]) * sy)
			var p1 := Vector2(float(eb[0]) * sx, float(eb[1]) * sy)
			_map_preview.draw_circle(p0, 5.2, marker_cols[0])
			_map_preview.draw_circle(p1, 5.2, marker_cols[1])

	# Tactical corner brackets & frame
	_map_preview.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.24, 0.82, 0.99, 0.60), false, 1.2)
	var b_len: float = 12.0
	var b_col: Color = ACCENT_GOLD
	_map_preview.draw_line(Vector2(0, b_len), Vector2(0, 0), b_col, 2.2)
	_map_preview.draw_line(Vector2(0, 0), Vector2(b_len, 0), b_col, 2.2)
	_map_preview.draw_line(Vector2(sz.x - b_len, 0), Vector2(sz.x, 0), b_col, 2.2)
	_map_preview.draw_line(Vector2(sz.x, 0), Vector2(sz.x, b_len), b_col, 2.2)
	_map_preview.draw_line(Vector2(0, sz.y - b_len), Vector2(0, sz.y), b_col, 2.2)
	_map_preview.draw_line(Vector2(0, sz.y), Vector2(b_len, sz.y), b_col, 2.2)
	_map_preview.draw_line(Vector2(sz.x - b_len, sz.y), Vector2(sz.x, sz.y), b_col, 2.2)
	_map_preview.draw_line(Vector2(sz.x, sz.y - b_len), Vector2(sz.x, sz.y), b_col, 2.2)


func _emit_launch() -> void:
	hide_menu()
	var ffa_list: Array = []
	if _player_count >= 3:
		ffa_list = [
			{
				"id": "p1",
				"base_faction": _p_faction,
				"subfaction": _p_sub,
				"color_id": _p_color,
				"is_player": true,
				"ai_difficulty": _difficulty,
			},
			{
				"id": "ai2",
				"base_faction": _e_faction,
				"subfaction": _e_sub,
				"color_id": _e_color,
				"is_player": false,
				"ai_difficulty": _difficulty,
			},
			{
				"id": "ai3",
				"base_faction": _ai3_faction,
				"subfaction": "levant_republic" if _ai3_faction == "aegis_alliance" else "dune_syndicate",
				"color_id": "green" if _p_color != "green" and _e_color != "green" else "teal",
				"is_player": false,
				"ai_difficulty": _difficulty,
			},
		]
		if _player_count >= 4:
			ffa_list.append({
				"id": "ai4",
				"base_faction": _ai4_faction,
				"subfaction": "oasis_accord" if _ai4_faction == "aegis_alliance" else "valkyr_steel",
				"color_id": "gold" if _p_color != "gold" and _e_color != "gold" else "purple",
				"is_player": false,
				"ai_difficulty": _difficulty,
			})
	launch_skirmish.emit({
		"map_id": _selected_map_id,
		"player_faction": "p1" if _player_count >= 3 else _p_faction,
		"player_subfaction": _p_sub,
		"player_color_id": _p_color,
		"enemy_faction": "ai2" if _player_count >= 3 else _e_faction,
		"enemy_subfaction": _e_sub,
		"enemy_color_id": _e_color,
		"ai_difficulty": _difficulty,
		"starting_credits": _credits,
		"fog_enabled": _fog_enabled,
		"player_count": _player_count,
		"ffa_commanders": ffa_list,
	})


func _make_btn(txt: String, h: float, accent: Color, primary: bool) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0, h)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_stylebox_override("normal", _btn_style(accent, primary, false))
	btn.add_theme_stylebox_override("hover", _btn_style(accent, primary, true))
	btn.add_theme_stylebox_override("pressed", _btn_style(Color.WHITE, true, true))
	return btn


func _btn_style(accent: Color, primary: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if primary:
		sb.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.94 if hover else 0.86)
	else:
		sb.bg_color = Color(0.11, 0.16, 0.24, 0.94) if hover else Color(0.07, 0.11, 0.18, 0.86)
	sb.border_color = Color.WHITE if hover else accent
	sb.border_width_left = 4 if primary else 2
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _rail_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS_HOME
	sb.border_color = Color(0.24, 0.82, 0.99, 0.55)
	sb.border_width_left = 3
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	return sb


func _glass_style(bg: Color, border: Color, bw: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = float(pad)
	sb.content_margin_right = float(pad)
	sb.content_margin_top = float(pad)
	sb.content_margin_bottom = float(pad)
	return sb
