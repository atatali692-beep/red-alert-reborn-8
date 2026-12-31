class_name AudioManager
extends Node
## Headless-safe audio bus, pooled SFX rate-limiter, and EVA tactical voice queue.
## Runs cleanly without bundled binary streams; streams can be registered anytime.

signal eva_announced(event_key: String, caption: String)
signal music_state_changed(new_state: String)

const SETTINGS_PATH: String = "user://settings.cfg"
const CATALOG_PATH: String = "res://data/audio/audio_catalog.json"
const MAX_SFX_POOL: int = 8
const MAX_SPATIAL_POOL: int = 8
const MAX_SIMULTANEOUS_VOICES: int = 12
const EVA_COOLDOWN_SEC: float = 2.6
const DEFAULT_AUDIO_BUDGET_MB: float = 12.0

const EVA_CAPTIONS: Dictionary = {
	"unit_ready": "Unit ready.",
	"building_ready": "Construction complete.",
	"building_placed": "Structure deployed.",
	"building_captured": "Structure captured!",
	"base_under_attack": "Warning: base under attack!",
	"low_power": "Warning: low power.",
	"insufficient_funds": "Insufficient funds.",
	"harvester_under_attack": "Harvester under attack!",
	"superweapon_detected": "Warning: superweapon detected!",
	"victory": "Mission accomplished.",
	"defeat": "Mission failed.",
}

var master_volume: float = 0.85
var music_volume: float = 0.55
var sfx_volume: float = 0.85
var voice_volume: float = 0.90
var muted: bool = false
var music_state: String = "menu"

var _sim_time: float = 0.0
var _catalog_sfx: Dictionary = {}
var _catalog_music: Dictionary = {}
var _catalog_eva: Dictionary = {}
var _missing_eva_keys: Array[String] = []
var _estimated_total_mb: float = 0.0
var _target_budget_mb: float = DEFAULT_AUDIO_BUDGET_MB
var _sfx_cooldowns: Dictionary = {}
var _sfx_last_played: Dictionary = {}
var _sfx_streams: Dictionary = {}
var _eva_streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _spatial_pool: Array[AudioStreamPlayer2D] = []
var _music_player: AudioStreamPlayer = null
var _voice_player: AudioStreamPlayer = null
var _eva_queue: Array[String] = []
var _eva_last_time: float = -10.0
var _eva_history: Array[Dictionary] = []
var _sfx_play_count: int = 0
var _spatial_play_count: int = 0
var _buses_initialized: bool = false
var _music_fade_gain: float = 1.0
var _music_fade_dir: float = 0.0
var _music_pending_stream: AudioStream = null


func _ready() -> void:
	init_buses()
	_init_pool()
	load_catalog()
	load_settings()


func _process(delta: float) -> void:
	if _music_player == null:
		return
	if muted:
		if _music_player.playing:
			_music_player.stop()
		return
	if _music_fade_dir < 0.0:
		_music_fade_gain = maxf(0.0, _music_fade_gain - delta * 2.8)
		_music_player.volume_db = _lin_to_db(_music_fade_gain)
		if _music_fade_gain <= 0.02:
			_music_player.stop()
			if _music_pending_stream != null:
				_music_player.stream = _music_pending_stream
				_music_pending_stream = null
				_music_player.play()
				_music_fade_dir = 1.0
			else:
				_music_fade_dir = 0.0
	elif _music_fade_dir > 0.0:
		_music_fade_gain = minf(1.0, _music_fade_gain + delta * 2.2)
		_music_player.volume_db = _lin_to_db(_music_fade_gain)
		if _music_fade_gain >= 0.999:
			_music_player.volume_db = 0.0
			_music_fade_dir = 0.0
	if not _music_player.playing and _music_streams.has(music_state):
		_music_player.stream = _music_streams[music_state]
		_music_fade_gain = 1.0
		_music_player.volume_db = 0.0
		_music_player.play()


func init_buses() -> void:
	if _buses_initialized:
		return
	_buses_initialized = true
	if DisplayServer.get_name() == "headless":
		return
	for bus_name in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	apply_volumes()


func _init_pool() -> void:
	if not _sfx_pool.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		return
	for i in range(MAX_SFX_POOL):
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_sfx_pool.append(player)
	for i in range(MAX_SPATIAL_POOL):
		var sp := AudioStreamPlayer2D.new()
		sp.bus = "SFX"
		sp.max_distance = 1400.0
		add_child(sp)
		_spatial_pool.append(sp)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = "Voice"
	add_child(_voice_player)


func load_catalog(path: String = CATALOG_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	_catalog_sfx = parsed.get("sfx", {})
	_catalog_music = parsed.get("music_stems", {})
	_catalog_eva = parsed.get("eva", {})
	_missing_eva_keys.clear()
	_target_budget_mb = float(parsed.get("target_ogg_budget_mb", DEFAULT_AUDIO_BUDGET_MB))
	_estimated_total_mb = float(parsed.get("estimated_total_mb", 0.0))
	for sfx_key in _catalog_sfx.keys():
		var meta: Dictionary = _catalog_sfx[sfx_key]
		if not _sfx_cooldowns.has(sfx_key):
			_sfx_cooldowns[sfx_key] = maxf(0.02, float(meta.get("cooldown", 0.08)))
		var spath: String = str(meta.get("path", ""))
		if not spath.is_empty() and ResourceLoader.exists(spath):
			var stream_s: AudioStream = load(spath) as AudioStream
			if stream_s != null:
				_sfx_streams[sfx_key] = stream_s
	for m_key in _catalog_music.keys():
		var m_meta: Dictionary = _catalog_music[m_key]
		var mpath: String = str(m_meta.get("path", ""))
		if not mpath.is_empty() and ResourceLoader.exists(mpath):
			var stream_m: AudioStream = load(mpath) as AudioStream
			if stream_m != null:
				if stream_m is AudioStreamOggVorbis:
					(stream_m as AudioStreamOggVorbis).loop = true
				_music_streams[m_key] = stream_m
	for e_key in _catalog_eva.keys():
		var e_meta: Dictionary = _catalog_eva[e_key]
		var epath: String = str(e_meta.get("path", ""))
		var loaded_ok: bool = false
		if not epath.is_empty() and ResourceLoader.exists(epath):
			var stream_e: AudioStream = load(epath) as AudioStream
			if stream_e != null:
				_eva_streams[e_key] = stream_e
				loaded_ok = true
		if not loaded_ok:
			_missing_eva_keys.append(str(e_key))
	return true


func set_muted(value: bool) -> void:
	muted = value
	apply_volumes()


func toggle_mute() -> bool:
	muted = not muted
	apply_volumes()
	return muted


func set_volumes(p_master: float, p_music: float, p_sfx: float, p_voice: float) -> void:
	master_volume = clampf(p_master, 0.0, 1.0)
	music_volume = clampf(p_music, 0.0, 1.0)
	sfx_volume = clampf(p_sfx, 0.0, 1.0)
	voice_volume = clampf(p_voice, 0.0, 1.0)
	apply_volumes()


func apply_volumes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted)
		AudioServer.set_bus_volume_db(master_idx, _lin_to_db(master_volume))
	var music_idx: int = AudioServer.get_bus_index("Music")
	if music_idx >= 0:
		AudioServer.set_bus_volume_db(music_idx, _lin_to_db(music_volume))
	var sfx_idx: int = AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, _lin_to_db(sfx_volume))
	var voice_idx: int = AudioServer.get_bus_index("Voice")
	if voice_idx >= 0:
		AudioServer.set_bus_volume_db(voice_idx, _lin_to_db(voice_volume))


func register_sfx(sfx_key: String, stream: AudioStream, min_cooldown: float = 0.08) -> void:
	_sfx_streams[sfx_key] = stream
	_sfx_cooldowns[sfx_key] = maxf(0.02, min_cooldown)


func can_play_sfx(sfx_key: String, min_cooldown: float = 0.08) -> bool:
	var cd: float = float(_sfx_cooldowns.get(sfx_key, min_cooldown))
	var last_t: float = float(_sfx_last_played.get(sfx_key, -999.0))
	return (_sim_time - last_t) >= cd


func play_sfx(sfx_key: String, min_cooldown: float = 0.08) -> bool:
	if not can_play_sfx(sfx_key, min_cooldown):
		return false
	_sfx_last_played[sfx_key] = _sim_time
	_sfx_play_count += 1
	if muted or not _sfx_streams.has(sfx_key) or _sfx_pool.is_empty():
		return true
	if get_active_voice_count() >= MAX_SIMULTANEOUS_VOICES:
		return false
	var stream: AudioStream = _sfx_streams[sfx_key]
	var jitter: float = float((_catalog_sfx.get(sfx_key, {}) as Dictionary).get("pitch_jitter", 0.0))
	for p in _sfx_pool:
		if not p.playing:
			p.stream = stream
			p.pitch_scale = 1.0 + randf_range(-jitter, jitter) if jitter > 0.0 else 1.0
			p.play()
			return true
	return true


func play_sfx_at(sfx_key: String, world_pos: Vector2, min_cooldown: float = 0.08) -> bool:
	if not can_play_sfx(sfx_key, min_cooldown):
		return false
	_sfx_last_played[sfx_key] = _sim_time
	_spatial_play_count += 1
	if muted or not _sfx_streams.has(sfx_key) or _spatial_pool.is_empty():
		return true
	if get_active_voice_count() >= MAX_SIMULTANEOUS_VOICES:
		return false
	var stream: AudioStream = _sfx_streams[sfx_key]
	var jitter: float = float((_catalog_sfx.get(sfx_key, {}) as Dictionary).get("pitch_jitter", 0.0))
	for sp in _spatial_pool:
		if not sp.playing:
			sp.global_position = world_pos
			sp.stream = stream
			sp.pitch_scale = 1.0 + randf_range(-jitter, jitter) if jitter > 0.0 else 1.0
			sp.play()
			return true
	return true


func play_ui_sfx(ui_key: String = "ui_click") -> bool:
	return play_sfx(ui_key, 0.04)


func register_music_stem(state_key: String, stream: AudioStream) -> void:
	_music_streams[state_key] = stream


func register_eva_stream(event_key: String, stream: AudioStream) -> void:
	_eva_streams[event_key] = stream


func set_music_state(new_state: String) -> void:
	var norm: String = new_state.strip_edges().to_lower()
	if norm.is_empty():
		norm = "ambient"
	if norm == music_state:
		return
	music_state = norm
	if _music_player != null and _music_streams.has(music_state) and not muted:
		var next_stream: AudioStream = _music_streams[music_state]
		if _music_player.playing and _music_player.stream != next_stream:
			_music_pending_stream = next_stream
			_music_fade_dir = -1.0
		elif not _music_player.playing:
			_music_pending_stream = null
			_music_player.stream = next_stream
			_music_fade_gain = 0.0
			_music_player.volume_db = _lin_to_db(0.001)
			_music_player.play()
			_music_fade_dir = 1.0
	music_state_changed.emit(music_state)


func get_music_state() -> String:
	return music_state


func get_active_voice_count() -> int:
	var active: int = 0
	for p in _sfx_pool:
		if p.playing:
			active += 1
	for sp in _spatial_pool:
		if sp.playing:
			active += 1
	return active


func get_eva_priority(event_key: String) -> int:
	var meta: Dictionary = _catalog_eva.get(event_key, {})
	if not meta.is_empty():
		return int(meta.get("priority", 2))
	if event_key == "superweapon_detected" or event_key == "victory" or event_key == "defeat":
		return 6
	if event_key == "base_under_attack":
		return 5
	if event_key == "building_captured" or event_key == "low_power" or event_key == "harvester_under_attack":
		return 4
	return 2


func queue_eva(event_key: String, force_front: bool = false) -> void:
	if event_key.is_empty() or _eva_queue.has(event_key):
		return
	if force_front:
		_eva_queue.push_front(event_key)
	else:
		var prio: int = get_eva_priority(event_key)
		var insert_at: int = _eva_queue.size()
		for i in range(_eva_queue.size()):
			if prio > get_eva_priority(_eva_queue[i]):
				insert_at = i
				break
		_eva_queue.insert(insert_at, event_key)
	while _eva_queue.size() > 6:
		_eva_queue.pop_back()


func step(dt: float) -> void:
	_sim_time += maxf(0.0, dt)
	if _eva_queue.is_empty():
		return
	if (_sim_time - _eva_last_time) < EVA_COOLDOWN_SEC:
		return
	if _voice_player != null and _voice_player.playing:
		return
	var next_key: String = _eva_queue.pop_front()
	_eva_last_time = _sim_time
	var eva_meta: Dictionary = _catalog_eva.get(next_key, {})
	var caption: String = str(eva_meta.get("caption", EVA_CAPTIONS.get(next_key, next_key)))
	if _voice_player != null and _eva_streams.has(next_key) and not muted:
		_voice_player.stream = _eva_streams[next_key]
		_voice_player.play()
	_eva_history.append({"t": _sim_time, "key": next_key, "caption": caption})
	if _eva_history.size() > 24:
		_eva_history.pop_front()
	eva_announced.emit(next_key, caption)


func get_missing_eva_keys() -> Array[String]:
	return _missing_eva_keys


func get_audio_stats() -> Dictionary:
	return {
		"active_voices": get_active_voice_count(),
		"max_voices": MAX_SIMULTANEOUS_VOICES,
		"music_state": music_state,
		"catalog_sfx_count": _catalog_sfx.size(),
		"catalog_music_count": _catalog_music.size(),
		"catalog_eva_count": _catalog_eva.size(),
		"loaded_sfx_streams": _sfx_streams.size(),
		"loaded_music_streams": _music_streams.size(),
		"loaded_eva_streams": _eva_streams.size(),
		"missing_eva_count": _missing_eva_keys.size(),
		"eva_queue_size": _eva_queue.size(),
		"sfx_play_count": _sfx_play_count,
		"spatial_play_count": _spatial_play_count,
		"estimated_mb": _estimated_total_mb,
		"budget_mb": _target_budget_mb,
		"within_budget": _estimated_total_mb <= _target_budget_mb,
	}


func get_eva_queue_size() -> int:
	return _eva_queue.size()


func get_last_eva_caption() -> String:
	if _eva_history.is_empty():
		return ""
	return str(_eva_history[_eva_history.size() - 1]["caption"])


func reset_session() -> void:
	_sim_time = 0.0
	_sfx_last_played.clear()
	_eva_queue.clear()
	_eva_history.clear()
	_eva_last_time = -10.0


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "voice_volume", voice_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	music_volume = float(cfg.get_value("audio", "music_volume", music_volume))
	sfx_volume = float(cfg.get_value("audio", "sfx_volume", sfx_volume))
	voice_volume = float(cfg.get_value("audio", "voice_volume", voice_volume))
	muted = bool(cfg.get_value("audio", "muted", muted))
	apply_volumes()


func _lin_to_db(lin: float) -> float:
	if lin <= 0.001:
		return -80.0
	return 20.0 * log(lin) / log(10.0)
