class_name EnvironmentPainter
extends RefCounted
## Renders photorealistic 2027 HQ environmental props, real biome ground diamonds
## (desert dunes, snow drifts, urban plazas), cloud shadows, seabirds, fading
## tread tracks, damage smoke, independent turret indicators, and ALL 24 HQ units.

const ENV_ATLAS_PATH: String = "res://assets/environment/env_props_atlas.png"
const UNITS_HQ_PATH: String = "res://assets/environment/units_hq_atlas.png"
const UNITS_SPECIAL_PATH: String = "res://assets/environment/units_special_atlas.png"
const BIOME_DIAMONDS_PATH: String = "res://assets/environment/biome_diamonds.png"
const META_PATH: String = "res://assets/environment/hq_atlases_meta.json"
const MAX_TREAD_MARKS: int = 240

static var _initialized: bool = false
static var _tex_env: Texture2D = null
static var _tex_units: Texture2D = null
static var _tex_special: Texture2D = null
static var _tex_biome_dia: Texture2D = null
static var _env_frames: Dictionary = {}
static var _unit_frames: Dictionary = {}
static var _special_frames: Dictionary = {}
static var _biome_tiles: Dictionary = {}
static var _tread_marks: Array[Dictionary] = []
static var _last_tread_pos: Dictionary = {}


static func ensure_loaded() -> void:
	if _initialized:
		return
	_initialized = true
	if ResourceLoader.exists(ENV_ATLAS_PATH):
		_tex_env = load(ENV_ATLAS_PATH) as Texture2D
	if ResourceLoader.exists(UNITS_HQ_PATH):
		_tex_units = load(UNITS_HQ_PATH) as Texture2D
	if ResourceLoader.exists(UNITS_SPECIAL_PATH):
		_tex_special = load(UNITS_SPECIAL_PATH) as Texture2D
	if ResourceLoader.exists(BIOME_DIAMONDS_PATH):
		_tex_biome_dia = load(BIOME_DIAMONDS_PATH) as Texture2D
	if FileAccess.file_exists(META_PATH):
		var f: FileAccess = FileAccess.open(META_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				_env_frames = (parsed.get("env_props", {}) as Dictionary).get("frames", {})
				_unit_frames = (parsed.get("units_hq", {}) as Dictionary).get("frames", {})
				_special_frames = (parsed.get("units_special", {}) as Dictionary).get("frames", {})
				_biome_tiles = (parsed.get("biome_diamonds", {}) as Dictionary).get("tiles", {})


static func has_env_atlas() -> bool:
	ensure_loaded()
	return _tex_env != null and not _env_frames.is_empty()


static func has_units_atlas() -> bool:
	ensure_loaded()
	return (_tex_units != null and not _unit_frames.is_empty()) or (_tex_special != null and not _special_frames.is_empty())


static func draw_biome_ground_tile(
	canvas: CanvasItem, biome_id: String, dst: Rect2, vseed: int, tint: Color = Color.WHITE
) -> bool:
	ensure_loaded()
	if _tex_biome_dia == null or _biome_tiles.is_empty():
		return false
	var key: String = ""
	if biome_id == "desert":
		key = "desert_a" if (vseed % 2 == 0) else "desert_b"
	elif biome_id == "snow":
		key = "snow_a" if (vseed % 2 == 0) else "snow_b"
	elif biome_id == "urban":
		key = "urban_a" if (vseed % 2 == 0) else "urban_b"
	else:
		return false
	if not _biome_tiles.has(key):
		return false
	var ra: Array = _biome_tiles[key]
	var src_r := Rect2(float(ra[0]), float(ra[1]), float(ra[2]), float(ra[3]))
	canvas.draw_texture_rect_region(_tex_biome_dia, dst, src_r, tint)
	return true


static func resolve_env_sprite_key(kind: String, explicit_sprite: String = "") -> String:
	if not explicit_sprite.is_empty() and _env_frames.has(explicit_sprite):
		return explicit_sprite
	if _env_frames.has(kind):
		return kind
	var low: String = kind.to_lower()
	if low.find("snow") >= 0 or low.find("frost") >= 0:
		return "snow_pine"
	if low.find("ice") >= 0:
		return "ice_boulder"
	if low.find("coconut") >= 0 or low.find("island_palm") >= 0:
		return "coconut_palm"
	if low.find("palm") >= 0:
		return "date_palm"
	if low.find("pine") >= 0:
		return "pine_tree"
	if low.find("grass") >= 0 or low.find("scrub") >= 0 or low.find("bush") >= 0:
		return "grass_bush"
	if low.find("lamp") >= 0:
		return "street_lamp"
	if low.find("container") >= 0 or low.find("crate") >= 0:
		return "cargo_containers"
	if low.find("barricade") >= 0 or low.find("sandbag") >= 0:
		return "barricade_sandbags"
	if low.find("ruin") >= 0:
		return "concrete_ruin"
	if low.find("rock") >= 0 or low.find("boulder") >= 0:
		return "moss_boulder"
	return "oak_tree"


static func draw_prop(
	canvas: CanvasItem, pr: Dictionary, p_iso: Vector2, time_s: float
) -> void:
	ensure_loaded()
	var kind: String = str(pr.get("kind", "oak_tree"))
	var sprite_key: String = resolve_env_sprite_key(kind, str(pr.get("sprite", "")))
	var sc: float = float(pr.get("scale", 1.0))
	var flip_h: bool = bool(pr.get("flip_h", false))
	var tint_str: String = str(pr.get("tint", "#FFFFFF"))
	var tint: Color = Color(tint_str) if tint_str != "#FFFFFF" else Color.WHITE
	if bool(pr.get("burning", false)):
		tint = tint * Color(1.0, 0.78, 0.62, 1.0)

	var draw_h: float = 96.0 * sc
	var sways: bool = false
	match sprite_key:
		"oak_tree":
			draw_h = 112.0 * sc
			sways = true
		"pine_tree", "snow_pine":
			draw_h = 118.0 * sc
			sways = true
		"date_palm", "coconut_palm":
			draw_h = 108.0 * sc
			sways = true
		"grass_bush":
			draw_h = 56.0 * sc
			sways = true
		"street_lamp":
			draw_h = 84.0 * sc
		"concrete_ruin":
			draw_h = 114.0 * sc
		"cargo_containers":
			draw_h = 92.0 * sc
		"barricade_sandbags":
			draw_h = 62.0 * sc
		"moss_boulder", "ice_boulder":
			draw_h = 74.0 * sc

	var sh_w: float = draw_h * (0.48 if sprite_key == "street_lamp" else 0.56)
	var sh_h: float = sh_w * 0.42
	canvas.draw_set_transform(p_iso + Vector2(draw_h * 0.14, 3.0), 0.18, Vector2(1.0, sh_h / maxf(1.0, sh_w)))
	canvas.draw_circle(Vector2.ZERO, sh_w * 0.62, Color(0.02, 0.04, 0.06, 0.30))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if sprite_key == "street_lamp":
		var glow_a: float = 0.22 + 0.04 * sin(time_s * 3.0 + float(pr.get("sway_phase", 0.0)))
		canvas.draw_set_transform(p_iso + Vector2(14.0, 2.0), 0.0, Vector2(1.0, 0.5))
		canvas.draw_circle(Vector2.ZERO, 42.0 * sc, Color(1.0, 0.78, 0.32, glow_a))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if has_env_atlas() and _env_frames.has(sprite_key):
		var meta: Dictionary = _env_frames[sprite_key]
		var ra: Array = meta.get("rect", [0, 0, 256, 256])
		var src_r := Rect2(float(ra[0]), float(ra[1]), float(ra[2]), float(ra[3]))
		var sway_ang: float = 0.0
		if sways:
			var sp: float = float(pr.get("sway_phase", 0.0))
			sway_ang = sin(time_s * 1.45 + sp) * (0.032 if sprite_key == "grass_bush" else 0.018)
		var sx: float = -1.0 if flip_h else 1.0
		var xform := Transform2D(Vector2(sx, 0.0), Vector2(sin(sway_ang), 1.0), p_iso)
		canvas.draw_set_transform_matrix(xform)
		canvas.draw_texture_rect_region(_tex_env, Rect2(-draw_h * 0.5, -draw_h * 0.94, draw_h, draw_h), src_r, tint)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var rad: float = float(pr.get("radius", 18.0)) * sc
		canvas.draw_circle(p_iso + Vector2(0.0, -rad * 0.9), rad * 0.75, pr.get("color", Color("#2E6F3A")))

	if bool(pr.get("burning", false)):
		var fp: float = 0.55 + 0.45 * sin(time_s * 16.0)
		canvas.draw_circle(p_iso + Vector2(0.0, -draw_h * 0.52), 14.0 + fp * 6.0, Color(1.0, 0.42, 0.08, 0.55))
		canvas.draw_circle(p_iso + Vector2(0.0, -draw_h * 0.60), 8.0 + fp * 3.0, Color(1.0, 0.90, 0.42, 0.70))


static func record_tread_mark(uid: int, world_pos: Vector2, heading_rad: float, time_s: float) -> void:
	var prev: Variant = _last_tread_pos.get(uid, null)
	if prev != null and (prev as Vector2).distance_squared_to(world_pos) < 0.22:
		return
	_last_tread_pos[uid] = world_pos
	_tread_marks.append({"pos": world_pos, "ang": heading_rad, "born": time_s})
	while _tread_marks.size() > MAX_TREAD_MARKS:
		_tread_marks.pop_front()


static func draw_tread_marks(canvas: CanvasItem, world: WorldManager, cull_rect: Rect2, time_s: float) -> void:
	if world == null or _tread_marks.is_empty():
		return
	var keep: Array[Dictionary] = []
	for tm in _tread_marks:
		var age: float = time_s - float(tm["born"])
		if age >= 8.0:
			continue
		keep.append(tm)
		var iso: Vector2 = world.grid_to_iso(tm["pos"])
		if not cull_rect.has_point(iso):
			continue
		var a: float = (1.0 - age / 8.0) * 0.28
		var ang: float = float(tm["ang"])
		var fwd := Vector2(cos(ang) - sin(ang), (cos(ang) + sin(ang)) * 0.5).normalized()
		var side := Vector2(-fwd.y, fwd.x) * 8.5
		canvas.draw_line(iso + side - fwd * 5.0, iso + side + fwd * 5.0, Color(0.10, 0.08, 0.06, a), 3.0)
		canvas.draw_line(iso - side - fwd * 5.0, iso - side + fwd * 5.0, Color(0.10, 0.08, 0.06, a), 3.0)
	_tread_marks = keep


static func draw_damage_smoke(
	canvas: CanvasItem, pos: Vector2, hp_ratio: float, time_s: float, seed_id: int
) -> void:
	if hp_ratio > 0.50:
		return
	var ph: float = time_s + float(seed_id) * 0.61
	var puffs: int = 3 if hp_ratio <= 0.25 else 2
	for i in range(puffs):
		var st: float = fposmod(ph * 0.85 + float(i) * (1.0 / float(puffs)), 1.0)
		var sp: Vector2 = pos + Vector2(sin(ph * 2.2 + float(i)) * 7.0 + st * 9.0, -22.0 - st * 34.0)
		var sr: float = lerpf(4.0, 12.5, st)
		var col := Color(0.16, 0.14, 0.14, (1.0 - st) * 0.48)
		if hp_ratio <= 0.25 and i == 0:
			canvas.draw_circle(pos + Vector2(0.0, -20.0), 6.5 + sin(ph * 18.0) * 2.0, Color(1.0, 0.44, 0.10, 0.58))
		canvas.draw_circle(sp, sr, col)


static func draw_turret_vector(
	canvas: CanvasItem, pos: Vector2, hull_ang: float, turret_ang: float, team_col: Color, len_px: float = 22.0
) -> void:
	var diff: float = absf(wrapf(turret_ang - hull_ang, -PI, PI))
	if diff < 0.26:
		return
	var dir := Vector2(cos(turret_ang) - sin(turret_ang), (cos(turret_ang) + sin(turret_ang)) * 0.5)
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	var origin: Vector2 = pos + Vector2(0.0, -18.0)
	canvas.draw_line(origin, origin + dir * len_px, Color(0.08, 0.10, 0.12, 0.72), 4.0)
	canvas.draw_line(origin, origin + dir * (len_px + 2.0), Color(team_col.r, team_col.g, team_col.b, 0.85), 2.0)


static func draw_atmosphere(
	canvas: CanvasItem, world: WorldManager, cull_rect: Rect2, time_s: float
) -> void:
	if world == null:
		return
	var cell_sz: float = 920.0
	var drift_x: float = time_s * 24.0
	var drift_y: float = time_s * 11.0
	var gx0: int = int(floor((cull_rect.position.x - drift_x) / cell_sz)) - 1
	var gx1: int = int(floor((cull_rect.end.x - drift_x) / cell_sz)) + 1
	var gy0: int = int(floor((cull_rect.position.y - drift_y) / cell_sz)) - 1
	var gy1: int = int(floor((cull_rect.end.y - drift_y) / cell_sz)) + 1
	var drawn: int = 0
	for gy in range(gy0, gy1 + 1):
		for gx in range(gx0, gx1 + 1):
			if drawn >= 12:
				break
			var h: int = abs((gx * 73856093) ^ (gy * 19349663)) % 100
			if h > 42:
				continue
			drawn += 1
			var cx: float = float(gx) * cell_sz + drift_x + float((h * 19) % 340)
			var cy: float = float(gy) * cell_sz + drift_y + float((h * 31) % 280)
			var rw: float = 280.0 + float(h % 5) * 44.0
			canvas.draw_set_transform(Vector2(cx, cy), -0.18, Vector2(1.4, 0.58))
			canvas.draw_circle(Vector2.ZERO, rw, Color(0.02, 0.05, 0.09, 0.065))
			canvas.draw_circle(Vector2(rw * 0.35, rw * 0.15), rw * 0.65, Color(0.02, 0.05, 0.09, 0.045))
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for bi in range(4):
		var bp_ang: float = time_s * 0.24 + float(bi) * 1.57
		var bx: float = cull_rect.position.x + fposmod(time_s * (46.0 + float(bi) * 9.0) + float(bi) * 530.0, cull_rect.size.x + 240.0) - 120.0
		var by: float = cull_rect.position.y + cull_rect.size.y * (0.20 + float(bi) * 0.18) + sin(bp_ang) * 48.0
		var wing: float = 6.5 + sin(time_s * 9.0 + float(bi) * 2.1) * 3.5
		var b_pos := Vector2(bx, by)
		canvas.draw_line(b_pos + Vector2(-8.0, -wing * 0.6), b_pos, Color(0.95, 0.97, 1.0, 0.72), 1.6)
		canvas.draw_line(b_pos, b_pos + Vector2(-1.0, wing * 0.5), Color(0.95, 0.97, 1.0, 0.72), 1.6)
		canvas.draw_line(b_pos + Vector2(-5.0, 14.0 - wing * 0.4), b_pos + Vector2(2.0, 14.0), Color(0.02, 0.04, 0.08, 0.22), 1.4)


static func resolve_infantry_sprite(type_id: String, style: String) -> String:
	if type_id.find("warhound") >= 0:
		return "warhound_hq"
	if type_id.find("engineer") >= 0:
		return "engineer_hq"
	if type_id.find("medic") >= 0:
		return "medic_hq"
	if type_id.find("rocket") >= 0 or type_id.find("skyguard") >= 0 or type_id.find("flak") >= 0:
		return "rocket_hq"
	return "trooper_aegis" if style == "infantry_aegis" else "shock_pact"


static func resolve_vehicle_sprite(type_id: String, style: String, is_harv: bool) -> String:
	if type_id == "aegis_mcv" or type_id == "iron_mcv":
		return "mcv_hq"
	if is_harv:
		return "harvester_hq"
	if type_id == "aegis_prism_tank":
		return "prism_hq"
	if type_id == "aegis_artillery" or type_id == "iron_artillery":
		return "mlrs_hq"
	if type_id == "aegis_mobile_aa" or type_id == "iron_mobile_aa" or type_id == "iron_flak_track":
		return "aa_flak_hq"
	if (
		type_id == "aegis_ifv" or type_id == "aegis_lynx" or type_id == "aegis_apc"
		or type_id == "iron_jackal" or type_id == "iron_btr"
	):
		return "ifv_scout_hq"
	if type_id == "iron_titan_tank" or type_id == "iron_brawler" or style == "tank_pact":
		return "titan_twin"
	return "vanguard_mbt"


static func resolve_naval_sprite(render_kind: String, type_id: String) -> String:
	if render_kind == "naval_carrier" or type_id.find("carrier") >= 0:
		return "carrier_hq"
	if render_kind == "naval_sub" or type_id.find("sub") >= 0:
		return "sub_hq"
	if render_kind == "naval_dreadnought" or type_id.find("dreadnought") >= 0:
		return "dreadnought_hq"
	if render_kind == "naval_lander" or type_id.find("lander") >= 0 or type_id.find("barge") >= 0:
		return "lander_hq"
	if render_kind == "naval_corvette" or type_id.find("corvette") >= 0 or type_id.find("patrol") >= 0:
		return "corvette_hq"
	return "destroyer_hq"


static func resolve_air_sprite(mode: String, type_id: String, is_aegis: bool) -> String:
	if type_id == "aegis_stratobomber":
		return "bomber_hq"
	if type_id == "iron_mig_striker" or (mode == "jet" and not is_aegis):
		return "mig_iron_hq"
	if mode == "jet":
		return "strike_jet_hq"
	if mode == "helicopter":
		return "gunship_hq"
	return ""


static func get_frame_facing(frame_key: String) -> String:
	ensure_loaded()
	if _unit_frames.has(frame_key):
		return str((_unit_frames[frame_key] as Dictionary).get("facing", "SW"))
	if _special_frames.has(frame_key):
		return str((_special_frames[frame_key] as Dictionary).get("facing", "SW"))
	return "SW"


static func draw_hq_sprite(
	canvas: CanvasItem,
	frame_key: String,
	pos: Vector2,
	draw_size: float,
	flip_h: bool,
	tint: Color,
	tilt_rad: float = 0.0,
	bottom_align: bool = false
) -> bool:
	ensure_loaded()
	var tex: Texture2D = null
	var meta: Dictionary = {}
	if _unit_frames.has(frame_key) and _tex_units != null:
		tex = _tex_units
		meta = _unit_frames[frame_key]
	elif _special_frames.has(frame_key) and _tex_special != null:
		tex = _tex_special
		meta = _special_frames[frame_key]
	else:
		return false
	var ra: Array = meta.get("rect", [0, 0, 256, 256])
	var src_r := Rect2(float(ra[0]), float(ra[1]), float(ra[2]), float(ra[3]))
	var sx: float = -1.0 if flip_h else 1.0
	canvas.draw_set_transform(pos, tilt_rad, Vector2(sx, 1.0))
	var oy: float = -draw_size * 0.90 if bottom_align else -draw_size * 0.50
	canvas.draw_texture_rect_region(tex, Rect2(-draw_size * 0.5, oy, draw_size, draw_size), src_r, tint)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true
