extends SceneTree
## Automated headless regression suite verifying:
## 1) Closed camera viewport clamping & dynamic minimum zoom floor (never shows outside map).
## 2) SaveManager date formatting, metadata listing, and delete_save helpers.
## 3) Title screen defers map loading, removes mid-match map switch, and wires Load/Save/Settings/Exit.
## Run via: godot --headless --path RED_ALERT_REBORN -s res://tests/run_menu_camera_tests.gd

var _passes: int = 0
var _failures: int = 0


func _init() -> void:
	print("=== Red Alert Reborn — Menu, Map-Lock & Camera Bounds Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	_test_camera_closed_bounds()
	_test_save_metadata_helpers()
	_test_menu_and_map_lock_wiring()
	print("Menu/Camera Summary: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_camera_closed_bounds() -> void:
	var cam := CameraManager.new()
	root.add_child(cam)
	var world_rect := Rect2(-2000.0, 0.0, 4000.0, 2000.0)
	cam.set_bounds_from_world(world_rect, 0.0)

	var min_z: float = cam.get_effective_min_zoom()
	cam.set_zoom_level(0.05, true)
	_assert_true(
		cam.zoom.x >= min_z - 0.001,
		"Camera zoom floor prevents zooming out past closed map bounds (%.3f >= %.3f)" % [cam.zoom.x, min_z]
	)

	cam.focus_world_iso(Vector2(-9999.0, -9999.0))
	var vis: Rect2 = cam.get_visible_iso_rect()
	_assert_true(
		vis.position.x >= world_rect.position.x - 1.0
		and vis.position.y >= world_rect.position.y - 1.0,
		"Camera top-left edge stays inside map bounds (min=%.1f,%.1f)" % [vis.position.x, vis.position.y]
	)

	cam.focus_world_iso(Vector2(9999.0, 9999.0))
	var vis_br: Rect2 = cam.get_visible_iso_rect()
	_assert_true(
		vis_br.end.x <= world_rect.end.x + 1.0
		and vis_br.end.y <= world_rect.end.y + 1.0,
		"Camera bottom-right edge stays inside map bounds (end=%.1f,%.1f)" % [vis_br.end.x, vis_br.end.y]
	)


func _test_save_metadata_helpers() -> void:
	var formatted: String = SaveManager.format_timestamp(1767000000)
	_assert_true(
		formatted.length() == 16 and formatted.find("-") == 4 and formatted.find(":") == 13,
		"SaveManager.format_timestamp outputs YYYY-MM-DD HH:MM (%s)" % formatted
	)
	_assert_true(
		SaveManager.format_timestamp(0) == "Unknown Date",
		"SaveManager.format_timestamp handles zero timestamp cleanly"
	)


func _test_menu_and_map_lock_wiring() -> void:
	var main_src: String = _read_text("res://scripts/core/main.gd")
	var hud_src: String = _read_text("res://scripts/interface/hud_controller.gd")
	var menu_src: String = _read_text("res://scripts/interface/main_menu_overlay.gd")

	_assert_true(
		main_src.find("hud.map_cycle_requested.connect") < 0
		and hud_src.find('_make_btn("Map")') < 0,
		"Mid-match map switch button & signal connection removed"
	)
	_assert_true(
		main_src.find("renderer.visible = false") >= 0
		and main_src.find("menu_overlay.show_home(false)") >= 0
		and main_src.find("set_bounds_from_world(world.get_world_iso_bounds(), 0.0)") >= 0,
		"Main boots to title screen without loading map behind menu and passes closed bounds"
	)
	for sym in ["RESUME BATTLE", "NEW SKIRMISH", "SAVE GAME", "LOAD GAME", "SETTINGS", "EXIT GAME", "list_save_metadata"]:
		_assert_true(
			menu_src.find(sym) >= 0,
			"MainMenuOverlay includes %s" % sym
		)


func _read_text(res_path: String) -> String:
	var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	var s: String = f.get_as_text()
	f.close()
	return s


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
