class_name MobileInputController
extends Control
## Unified Android touchscreen + desktop mouse input controller.
## - Single tap: select unit or issue contextual move/attack order
## - Double tap: select visible friendly units of same type
## - Drag marquee: multi-unit box selection (when mode == "select")
## - One-finger pan mode (when mode == "pan")
## - Two-finger drag & pinch-to-zoom on Android touchscreens

const TOUCH_DRAG_THRESHOLD_PX: float = 28.0
const MOUSE_DRAG_THRESHOLD_PX: float = 10.0
const TOUCH_TINY_MARQUEE_PX: float = 34.0
const TOUCH_DOUBLE_TAP_MS: int = 380
const TOUCH_DOUBLE_TAP_PX: float = 54.0
const STALE_TOUCH_TIMEOUT_MS: int = 2500

var camera: CameraManager
var selection: SelectionManager

var touch_mode: String = "select" # select | pan
var _touches: Dictionary = {}
var _touch_last_ms: Dictionary = {}
var _prev_pinch_dist: float = 0.0
var _prev_two_finger_center: Vector2 = Vector2.ZERO
var _drag_origin: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _active_touch_idx: int = -1
var _rmb_down: bool = false
var _rmb_dragging: bool = false
var _rmb_origin: Vector2 = Vector2.ZERO
var _last_tap_time_ms: int = 0
var _last_tap_pos: Vector2 = Vector2.ZERO


func setup(p_camera: CameraManager, p_selection: SelectionManager) -> void:
	camera = p_camera
	selection = p_selection
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_touch_mode(mode: String) -> void:
	touch_mode = mode
	reset_touch_state()


func reset_touch_state() -> void:
	_touches.clear()
	_touch_last_ms.clear()
	_prev_pinch_dist = 0.0
	_prev_two_finger_center = Vector2.ZERO
	_dragging = false
	_active_touch_idx = -1
	_rmb_down = false
	_rmb_dragging = false
	if selection != null and selection.marquee_active:
		selection.marquee_active = false
	queue_redraw()


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_APPLICATION_FOCUS_OUT
		or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
		or what == NOTIFICATION_APPLICATION_PAUSED
	):
		reset_touch_state()


func _input(event: InputEvent) -> void:
	# Always observe finger release/cancel globally so a finger that starts on
	# the battlefield and drifts onto a HUD button (layer 5) can never leave a
	# stale entry stuck inside _touches forever.
	if not (event is InputEventScreenTouch):
		return
	var ev := event as InputEventScreenTouch
	var is_canceled: bool = bool(ev.get("canceled"))
	if is_canceled or not ev.pressed:
		if _touches.has(ev.index):
			_touch_last_ms.erase(ev.index)
			if is_canceled:
				_touches.erase(ev.index)
				if _touches.is_empty():
					reset_touch_state()
			else:
				# Schedule cleanup if _gui_input didn't consume it (e.g., lifted over HUD)
				call_deferred("_prune_if_still_present", ev.index)


func _prune_if_still_present(idx: int) -> void:
	if _touches.has(idx):
		_touches.erase(idx)
		_touch_last_ms.erase(idx)
		if idx == _active_touch_idx:
			_active_touch_idx = -1
			_dragging = false
			if selection != null and selection.marquee_active:
				selection.marquee_active = false
				queue_redraw()


func _prune_stale_touches(now_ms: int) -> void:
	var stale: Array = []
	for k in _touches.keys():
		var last_t: int = int(_touch_last_ms.get(k, 0))
		if now_ms - last_t > STALE_TOUCH_TIMEOUT_MS:
			stale.append(k)
	for k in stale:
		_touches.erase(k)
		_touch_last_ms.erase(k)
		if int(k) == _active_touch_idx:
			_active_touch_idx = -1
			_dragging = false
			if selection != null:
				selection.marquee_active = false


func _gui_input(event: InputEvent) -> void:
	if camera == null or selection == null:
		return

	if event is InputEventScreenTouch:
		_handle_touch(event)
		accept_event()
	elif event is InputEventScreenDrag:
		_handle_touch_drag(event)
		accept_event()
	elif event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)


func _draw() -> void:
	if selection != null and selection.marquee_active:
		var m_size: Vector2 = selection.marquee_end_screen - selection.marquee_start_screen
		var rect := Rect2(selection.marquee_start_screen, m_size).abs()
		draw_rect(rect, Color(0.28, 0.78, 0.98, 0.16), true)
		draw_rect(rect, Color(0.35, 0.85, 1.0, 0.92), false, 2.0)


func _handle_touch(ev: InputEventScreenTouch) -> void:
	var now_ms: int = Time.get_ticks_msec()
	var is_canceled: bool = bool(ev.get("canceled"))
	if is_canceled:
		_touches.erase(ev.index)
		_touch_last_ms.erase(ev.index)
		if _touches.is_empty():
			reset_touch_state()
		return

	if ev.pressed:
		_prune_stale_touches(now_ms)
		_touches[ev.index] = ev.position
		_touch_last_ms[ev.index] = now_ms
		if _touches.size() == 1:
			_active_touch_idx = ev.index
			_drag_origin = ev.position
			_dragging = false
			if touch_mode == "select":
				selection.marquee_active = false
				selection.marquee_start_screen = ev.position
				selection.marquee_end_screen = ev.position
		elif _touches.size() >= 2:
			_dragging = false
			selection.marquee_active = false
			var pts: Array = _touches.values()
			_prev_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			_prev_two_finger_center = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
			queue_redraw()
	else:
		var had_touch: bool = _touches.has(ev.index)
		var was_single: bool = had_touch and _touches.size() == 1
		var was_active_drag: bool = _dragging
		var was_marquee: bool = selection.marquee_active
		var start_pos: Vector2 = _drag_origin
		_touches.erase(ev.index)
		_touch_last_ms.erase(ev.index)
		if _touches.is_empty():
			_active_touch_idx = -1
			_dragging = false
		if was_single:
			if selection.placement_drag_active:
				var w_iso_end: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * ev.position
				selection.finish_placement_drag(w_iso_end)
				queue_redraw()
			elif was_marquee:
				var rect := Rect2(start_pos, ev.position - start_pos).abs()
				if rect.size.x < TOUCH_TINY_MARQUEE_PX and rect.size.y < TOUCH_TINY_MARQUEE_PX:
					selection.marquee_active = false
					queue_redraw()
					_dispatch_tap(ev.position)
				else:
					selection.marquee_end_screen = ev.position
					_finish_smart_marquee(rect)
					queue_redraw()
			elif not was_active_drag:
				_dispatch_tap(ev.position)
			elif touch_mode == "select" and ev.position.distance_to(start_pos) < TOUCH_TINY_MARQUEE_PX:
				_dispatch_tap(ev.position)
		elif _touches.size() == 1:
			# One finger lifted from a 2-finger pinch; wait cleanly for next single tap
			_prev_pinch_dist = 0.0
			selection.marquee_active = false
			queue_redraw()


func _handle_touch_drag(ev: InputEventScreenDrag) -> void:
	var now_ms: int = Time.get_ticks_msec()
	_prune_stale_touches(now_ms)
	_touches[ev.index] = ev.position
	_touch_last_ms[ev.index] = now_ms
	if _touches.size() >= 2:
		var pts: Array = _touches.values()
		var center: Vector2 = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		var dist: float = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
		if _prev_pinch_dist > 10.0:
			camera.pan_by_screen_delta(center - _prev_two_finger_center)
			camera.zoom_by_factor(dist / _prev_pinch_dist)
		_prev_two_finger_center = center
		_prev_pinch_dist = dist
		return

	if _active_touch_idx != -1 and ev.index != _active_touch_idx:
		return
	if _active_touch_idx == -1:
		_active_touch_idx = ev.index
		_drag_origin = ev.position
		_dragging = false
		if touch_mode == "select":
			selection.marquee_start_screen = ev.position
			selection.marquee_end_screen = ev.position

	if ev.position.distance_to(_drag_origin) > TOUCH_DRAG_THRESHOLD_PX:
		_dragging = true
	if _dragging:
		if selection.is_wall_placement_active():
			var xform: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
			if not selection.placement_drag_active:
				selection.start_placement_drag(xform * _drag_origin)
			selection.update_placement_drag(xform * ev.position)
			queue_redraw()
		elif touch_mode == "pan":
			camera.pan_by_screen_delta(ev.relative)
		else:
			selection.marquee_active = true
			selection.marquee_end_screen = ev.position
			queue_redraw()


func _handle_mouse_button(ev: InputEventMouseButton) -> void:
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
		camera.zoom_by_factor(1.12)
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
		camera.zoom_by_factor(0.89)
		return
	if ev.button_index == MOUSE_BUTTON_RIGHT:
		if ev.pressed:
			_rmb_down = true
			_rmb_dragging = false
			_rmb_origin = ev.position
		else:
			if _rmb_down and not _rmb_dragging:
				_dispatch_tap(ev.position)
			_rmb_down = false
			_rmb_dragging = false
		return
	if ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_drag_origin = ev.position
			_dragging = false
			if touch_mode == "select":
				selection.marquee_start_screen = ev.position
				selection.marquee_end_screen = ev.position
		else:
			if selection.placement_drag_active:
				var w_iso_m: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * ev.position
				selection.finish_placement_drag(w_iso_m)
				queue_redraw()
			elif selection.marquee_active:
				selection.finish_marquee(get_viewport(), camera)
				queue_redraw()
			elif not _dragging:
				_dispatch_tap(ev.position)


func _handle_mouse_motion(ev: InputEventMouseMotion) -> void:
	if ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		camera.pan_by_screen_delta(ev.relative)
		return
	if ev.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		if ev.position.distance_to(_rmb_origin) > MOUSE_DRAG_THRESHOLD_PX:
			_rmb_dragging = true
		if _rmb_dragging:
			camera.pan_by_screen_delta(ev.relative)
		return
	if ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if ev.position.distance_to(_drag_origin) > MOUSE_DRAG_THRESHOLD_PX:
			_dragging = true
		if _dragging:
			if selection.is_wall_placement_active():
				var xform_m: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
				if not selection.placement_drag_active:
					selection.start_placement_drag(xform_m * _drag_origin)
				selection.update_placement_drag(xform_m * ev.position)
				queue_redraw()
			elif touch_mode == "pan":
				camera.pan_by_screen_delta(ev.relative)
			else:
				selection.marquee_active = true
				selection.marquee_end_screen = ev.position
				queue_redraw()


func _dispatch_tap(screen_pos: Vector2) -> void:
	var now_ms: int = Time.get_ticks_msec()
	var dt_ms: int = now_ms - _last_tap_time_ms
	var dist_px: float = screen_pos.distance_to(_last_tap_pos)
	var is_double: bool = dt_ms < TOUCH_DOUBLE_TAP_MS and dist_px < TOUCH_DOUBLE_TAP_PX
	_last_tap_time_ms = now_ms
	_last_tap_pos = screen_pos
	var world_iso: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	selection.handle_tap(world_iso, is_double, camera)


func _finish_smart_marquee(rect: Rect2) -> void:
	var prev_sel: Array[int] = selection.units.get_selected_ids() if selection.units != null else []
	selection.finish_marquee(get_viewport(), camera)
	var after_sel: int = selection.units.get_selected_ids().size() if selection.units != null else 0
	# If player already had units selected and accidentally did a tiny empty drag, treat as move tap
	if not prev_sel.is_empty() and after_sel == 0 and rect.size.x < 56.0 and rect.size.y < 56.0:
		for uid in prev_sel:
			selection.units.set_unit_selected(uid, true)
		_dispatch_tap(rect.get_center())
