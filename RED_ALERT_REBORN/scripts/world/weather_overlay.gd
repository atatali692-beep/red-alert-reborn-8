class_name WeatherOverlay
extends Node2D
## Stage 17 lightweight toggleable screen-space weather particle overlay
## (snow, rain, sandstorm) using a fixed-capacity pool with zero per-frame allocations.

const MAX_PARTICLES: int = 96

var enabled: bool = true
var weather_kind: String = "none"
var particle_color: Color = Color(0.85, 0.94, 1.0, 0.35)
var particle_vel: Vector2 = Vector2(-50.0, 280.0)
var particle_size: float = 8.0
var active_count: int = 0
var bounds_size: Vector2 = Vector2(1280.0, 720.0)

var _positions: PackedVector2Array = PackedVector2Array()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4217
	_init_pool()


func set_enabled(p_enabled: bool) -> void:
	enabled = p_enabled
	visible = enabled and weather_kind != "none" and active_count > 0


func toggle_enabled() -> bool:
	set_enabled(not enabled)
	return enabled


func apply_weather_config(kind: String, cfg: Dictionary) -> void:
	weather_kind = kind.strip_edges().to_lower()
	if _positions.size() != MAX_PARTICLES:
		_init_pool()
	if weather_kind == "none" or cfg.is_empty():
		active_count = 0
		visible = false
		return
	var col_hex: String = str(cfg.get("color", "#FFFFFF"))
	var alpha: float = clampf(float(cfg.get("alpha", 0.30)), 0.0, 1.0)
	particle_color = Color(col_hex)
	particle_color.a = alpha
	active_count = clampi(int(cfg.get("count", 64)), 0, MAX_PARTICLES)
	var v_arr: Array = cfg.get("vel", [-40.0, 180.0])
	if v_arr.size() >= 2:
		particle_vel = Vector2(float(v_arr[0]), float(v_arr[1]))
	particle_size = maxf(2.0, float(cfg.get("size", 8.0)))
	visible = enabled and active_count > 0
	for i in range(active_count):
		_positions[i] = Vector2(_rng.randf() * bounds_size.x, _rng.randf() * bounds_size.y)


func step_particles(dt: float) -> void:
	if not enabled or weather_kind == "none" or active_count <= 0:
		return
	var vp: Viewport = get_viewport()
	if vp != null:
		bounds_size = vp.get_visible_rect().size
	var w: float = maxf(64.0, bounds_size.x)
	var h: float = maxf(64.0, bounds_size.y)
	for i in range(active_count):
		var p: Vector2 = _positions[i] + particle_vel * dt
		if p.x < -20.0:
			p.x = w + 10.0
		elif p.x > w + 20.0:
			p.x = -10.0
		if p.y > h + 20.0:
			p.y = -10.0
			p.x = _rng.randf() * w
		_positions[i] = p


func _process(delta: float) -> void:
	if enabled and weather_kind != "none" and active_count > 0:
		step_particles(delta)
		queue_redraw()


func _draw() -> void:
	if not enabled or weather_kind == "none" or active_count <= 0:
		return
	var dir_n: Vector2 = particle_vel.normalized()
	for i in range(active_count):
		var p: Vector2 = _positions[i]
		if weather_kind == "snow":
			draw_circle(p, particle_size * 0.65, particle_color)
		elif weather_kind == "sandstorm":
			draw_line(p, p + dir_n * particle_size * 1.8, particle_color, 2.0)
		else:
			draw_line(p, p + dir_n * particle_size, particle_color, 1.3)


func _init_pool() -> void:
	_positions.resize(MAX_PARTICLES)
	for i in range(MAX_PARTICLES):
		_positions[i] = Vector2(_rng.randf() * bounds_size.x, _rng.randf() * bounds_size.y)
