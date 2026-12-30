class_name CameraManager
extends Camera2D
## Smooth isometric camera with strictly closed viewport clamping inside map bounds,
## dynamic minimum zoom floor so the screen never reveals outside the map,
## two-finger/keyboard pan, pinch zoom, and minimap jump support.

const MIN_ZOOM: float = 0.25
const MAX_ZOOM: float = 1.80

var _target_zoom: float = 0.78
var _min_zoom: float = MIN_ZOOM
var _min_bound := Vector2(-2100.0, -120.0)
var _max_bound := Vector2(2100.0, 2150.0)
var _shake_strength: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_phase: float = 0.0


func _ready() -> void:
	_min_zoom = _compute_min_zoom()
	_target_zoom = clampf(_target_zoom, _min_zoom, MAX_ZOOM)
	zoom = Vector2(_target_zoom, _target_zoom)
	position_smoothing_enabled = false
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)


func set_bounds_from_world(iso_bounds: Rect2, margin_px: float = 0.0) -> void:
	_min_bound = iso_bounds.position - Vector2(margin_px, margin_px)
	_max_bound = iso_bounds.end + Vector2(margin_px, margin_px)
	_min_zoom = _compute_min_zoom()
	_target_zoom = clampf(_target_zoom, _min_zoom, MAX_ZOOM)
	if zoom.x < _min_zoom:
		zoom = Vector2(_target_zoom, _target_zoom)
	position = _clamp_pos(position, zoom.x)


func get_effective_min_zoom() -> float:
	return _min_zoom


func get_visible_iso_rect() -> Rect2:
	var vp_sz: Vector2 = _get_vp_size()
	var half_sz: Vector2 = vp_sz * 0.5 / maxf(zoom.x, 0.001)
	return Rect2(position - half_sz, half_sz * 2.0)


func focus_world_iso(iso_pos: Vector2) -> void:
	position = _clamp_pos(iso_pos, zoom.x)


func pan_by_screen_delta(screen_delta: Vector2) -> void:
	position = _clamp_pos(position - screen_delta / maxf(zoom.x, 0.001), zoom.x)


func zoom_by_factor(factor: float) -> void:
	_min_zoom = _compute_min_zoom()
	_target_zoom = clampf(_target_zoom * factor, _min_zoom, MAX_ZOOM)


func set_zoom_level(z: float, immediate: bool = false) -> void:
	_min_zoom = _compute_min_zoom()
	_target_zoom = clampf(z, _min_zoom, MAX_ZOOM)
	if immediate:
		zoom = Vector2(_target_zoom, _target_zoom)
		position = _clamp_pos(position, zoom.x)


func add_shake(strength: float, duration: float = 0.24) -> void:
	if strength <= 0.0 or duration <= 0.0:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(_shake_duration, duration)
	_shake_timer = maxf(_shake_timer, duration)


func get_shake_intensity() -> float:
	if _shake_timer <= 0.0 or _shake_duration <= 0.0:
		return 0.0
	return _shake_strength * clampf(_shake_timer / _shake_duration, 0.0, 1.0)


func get_safe_area_insets() -> Dictionary:
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe_r: Rect2i = DisplayServer.get_display_safe_area()
	if win_sz.x <= 0 or win_sz.y <= 0 or not safe_r.has_area():
		return {"left": 0, "top": 0, "right": 0, "bottom": 0}
	var right_inset: int = maxi(0, win_sz.x - (safe_r.position.x + safe_r.size.x))
	var bottom_inset: int = maxi(0, win_sz.y - (safe_r.position.y + safe_r.size.y))
	return {
		"left": maxi(0, safe_r.position.x),
		"top": maxi(0, safe_r.position.y),
		"right": right_inset,
		"bottom": bottom_inset,
	}


func step_shake(delta: float) -> void:
	if _shake_timer <= 0.0:
		offset = Vector2.ZERO
		_shake_strength = 0.0
		_shake_duration = 0.0
		return
	_shake_timer = maxf(0.0, _shake_timer - delta)
	_shake_phase += delta * 58.0
	var cur: float = get_shake_intensity()
	offset = Vector2(sin(_shake_phase) * cur, cos(_shake_phase * 1.37) * cur * 0.72)


func _process(delta: float) -> void:
	var next_z: float = clampf(
		lerpf(zoom.x, _target_zoom, clampf(delta * 10.0, 0.0, 1.0)),
		_min_zoom,
		MAX_ZOOM
	)
	zoom = Vector2(next_z, next_z)

	# Desktop keyboard pan convenience while testing in editor
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if dir.length_squared() > 0.0:
		position = _clamp_pos(position + dir.normalized() * 680.0 * delta / zoom.x, zoom.x)
	else:
		position = _clamp_pos(position, zoom.x)
	step_shake(delta)


func _on_viewport_resized() -> void:
	_min_zoom = _compute_min_zoom()
	_target_zoom = clampf(_target_zoom, _min_zoom, MAX_ZOOM)
	zoom = Vector2(maxf(zoom.x, _min_zoom), maxf(zoom.y, _min_zoom))
	position = _clamp_pos(position, zoom.x)


func _get_vp_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return Vector2(1280.0, 720.0)
	var sz: Vector2 = vp.get_visible_rect().size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return Vector2(1280.0, 720.0)
	return sz


func _compute_min_zoom() -> float:
	var vp_sz: Vector2 = _get_vp_size()
	var bw: float = maxf(1.0, _max_bound.x - _min_bound.x)
	var bh: float = maxf(1.0, _max_bound.y - _min_bound.y)
	var fit_z: float = maxf(vp_sz.x / bw, vp_sz.y / bh)
	return clampf(fit_z, MIN_ZOOM, MAX_ZOOM)


func _clamp_pos(p: Vector2, cur_zoom: float = -1.0) -> Vector2:
	var z: float = cur_zoom if cur_zoom > 0.001 else maxf(zoom.x, 0.001)
	var half_sz: Vector2 = _get_vp_size() * 0.5 / z
	var min_x: float = _min_bound.x + half_sz.x
	var max_x: float = _max_bound.x - half_sz.x
	var min_y: float = _min_bound.y + half_sz.y
	var max_y: float = _max_bound.y - half_sz.y
	var cx: float = (_min_bound.x + _max_bound.x) * 0.5 if min_x > max_x else clampf(p.x, min_x, max_x)
	var cy: float = (_min_bound.y + _max_bound.y) * 0.5 if min_y > max_y else clampf(p.y, min_y, max_y)
	return Vector2(cx, cy)
