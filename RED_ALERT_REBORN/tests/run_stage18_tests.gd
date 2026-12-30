extends SceneTree
## Headless Stage 18 test suite validating default_bus_layout.tres,
## audio_catalog.json OGG budget (<= 12 MB), AudioManager spatial 2D SFX pool,
## rate limiting, UI SFX cooldown, adaptive music stem switching, and priority
## EVA tactical voice queue ordering.

var _failed: int = 0
var _passed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _run_all() -> void:
	_check(FileAccess.file_exists("res://default_bus_layout.tres"), "default_bus_layout.tres exists")
	_check(FileAccess.file_exists("res://data/audio/audio_catalog.json"), "audio_catalog.json exists")

	var am := AudioManager.new()
	root.add_child(am)
	_check(am.load_catalog(), "AudioManager loads audio_catalog.json")

	var stats0: Dictionary = am.get_audio_stats()
	_check(int(stats0.get("catalog_sfx_count", 0)) == 13, "Audio catalog registers exactly 13 SFX cues")
	_check(int(stats0.get("catalog_music_count", 0)) == 3, "Audio catalog registers exactly 3 music stems")
	_check(int(stats0.get("catalog_eva_count", 0)) == 11, "Audio catalog registers exactly 11 EVA cues")
	_check(int(stats0.get("missing_eva_count", -1)) == 0, "Zero missing EVA cues remain in AudioManager")
	_check(am.get_missing_eva_keys().is_empty(), "get_missing_eva_keys returns empty array")
	_check(bool(stats0.get("within_budget", false)) and float(stats0.get("estimated_mb", 99.0)) < 12.0, "Audio catalog stays well within 12 MB OGG budget")

	# Verify every SFX, music, and EVA path declared in audio_catalog.json exists as a real .ogg file
	var cf: FileAccess = FileAccess.open("res://data/audio/audio_catalog.json", FileAccess.READ)
	var cat: Dictionary = JSON.parse_string(cf.get_as_text()) if cf != null else {}
	if cf != null:
		cf.close()
	var missing_sfx_files: int = 0
	for k in (cat.get("sfx", {}) as Dictionary).keys():
		var p: String = str((cat["sfx"][k] as Dictionary).get("path", ""))
		if p.is_empty() or not p.ends_with(".ogg") or not FileAccess.file_exists(p):
			missing_sfx_files += 1
	_check(missing_sfx_files == 0, "All 13 SFX OGG files exist on disk")
	var missing_music_files: int = 0
	for k in (cat.get("music_stems", {}) as Dictionary).keys():
		var p: String = str((cat["music_stems"][k] as Dictionary).get("path", ""))
		if p.is_empty() or not p.ends_with(".ogg") or not FileAccess.file_exists(p):
			missing_music_files += 1
	_check(missing_music_files == 0, "All 3 music stem OGG files exist on disk")
	var missing_eva_files: int = 0
	for k in (cat.get("eva", {}) as Dictionary).keys():
		var p: String = str((cat["eva"][k] as Dictionary).get("path", ""))
		if p.is_empty() or not p.ends_with(".ogg") or not FileAccess.file_exists(p):
			missing_eva_files += 1
	_check(missing_eva_files == 0, "All 11 EVA voice OGG files exist on disk")

	# 1. Rate-limiting, spatial SFX & simultaneous distinct SFX
	am.reset_session()
	_check(am.play_sfx("cannon_fire", 0.08), "First cannon_fire SFX accepted")
	_check(not am.play_sfx("cannon_fire", 0.08), "Immediate duplicate cannon_fire SFX rate-limited")
	_check(am.play_sfx("mg_burst", 0.07) and am.play_sfx("arc_zap", 0.10), "Simultaneous distinct SFX accepted")
	am.step(0.10)
	_check(am.play_sfx_at("cannon_fire", Vector2(128, 64), 0.08), "Spatial cannon_fire accepted after cooldown")
	_check(am.play_sfx_at("crush_inf", Vector2(64, 64), 0.12), "Spatial crush_inf SFX accepted")
	_check(am.play_sfx_at("build_deploy", Vector2(96, 32), 0.16), "Spatial build_deploy SFX accepted")
	_check(am.play_ui_sfx("ui_click"), "UI click SFX accepted")
	_check(not am.play_ui_sfx("ui_click"), "Duplicate immediate UI click rate-limited")

	# 2. Adaptive music state transitions
	_check(am.get_music_state() == "menu", "Initial music state is menu")
	am.set_music_state("ambient")
	_check(am.get_music_state() == "ambient", "Music transitions to ambient")
	am.set_music_state("combat")
	_check(am.get_music_state() == "combat", "Music transitions to combat")

	# 3. Priority EVA voice queue ordering
	am.reset_session()
	var seen_order: Array[String] = []
	am.eva_announced.connect(func(key: String, _cap: String) -> void: seen_order.append(key))
	am.queue_eva("unit_ready")
	am.queue_eva("base_under_attack")
	am.queue_eva("superweapon_detected")
	_check(am.get_eva_queue_size() == 3, "EVA queue holds 3 distinct alerts")
	am.step(3.0)
	_check(seen_order.size() == 1 and seen_order[0] == "superweapon_detected", "Highest-priority superweapon alert plays first")
	am.step(1.0)
	_check(seen_order.size() == 1, "EVA cooldown prevents overlapping next announcement before 2.6s")
	am.step(2.0)
	_check(seen_order.size() == 2 and seen_order[1] == "base_under_attack", "base_under_attack plays before routine unit_ready")
	am.step(3.0)
	_check(seen_order.size() == 3 and seen_order[2] == "unit_ready", "Routine unit_ready plays last")

	# 4. Volume clamping & mute
	am.set_volumes(2.0, -1.0, 0.5, 0.8)
	_check(is_equal_approx(am.master_volume, 1.0) and is_equal_approx(am.music_volume, 0.0), "Volumes clamp cleanly to 0..1")
	_check(am.toggle_mute() == true, "toggle_mute enables mute")
	_check(am.toggle_mute() == false, "toggle_mute disables mute")

	var stats1: Dictionary = am.get_audio_stats()
	_check(int(stats1.get("spatial_play_count", 0)) >= 3 and int(stats1.get("max_voices", 0)) == 12, "Audio stats track spatial plays and voice cap")

	print("=== Stage 18 Tests Complete: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
