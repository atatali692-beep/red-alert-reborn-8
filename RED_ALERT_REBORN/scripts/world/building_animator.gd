class_name BuildingAnimator
extends RefCounted
## Brings structures to life with continuous AAA idle & production animations:
## steam plumes, turbine cores, sweeping cranes, sequential runway chase lights,
## harbor docking ripples, radar scan arcs, and welding sparks.


static func draw_building_life(
	target: CanvasItem,
	world: WorldManager,
	b: Dictionary,
	dw: float,
	dh: float,
	low_power: bool,
	time_s: float
) -> void:
	var build_prog: float = clampf(float(b.get("build_progress", 1.0)), 0.0, 1.0)
	if build_prog < 0.99:
		return
	var p: Vector2 = world.grid_to_iso(b["pos"])
	var bid: int = int(b.get("id", 0))
	var phase: float = time_s + float(bid) * 0.73
	var tid: String = str(b.get("type_id", "")).to_lower()
	var style: String = str(b.get("visual_style", "")).to_lower()
	var fp: Vector2i = b.get("footprint", Vector2i(2, 2))
	var powered: bool = not low_power

	# Power plants / Reactors: rising cooling steam plumes + turbine core glow
	if tid.find("power") >= 0 or tid.find("reactor") >= 0 or style.find("power") >= 0:
		if powered:
			var core_p: float = 0.50 + 0.50 * sin(phase * 4.6)
			target.draw_circle(
				p + Vector2(0.0, -dh * 0.36),
				8.0 + core_p * 3.5,
				Color(0.22, 0.94, 0.68, 0.24 + core_p * 0.22)
			)
			for i in range(3):
				var st: float = fposmod(phase * 0.55 + float(i) * 0.33, 1.0)
				var sx: float = p.x - 10.0 + sin(phase * 1.4 + float(i)) * 8.0 + st * 12.0
				var sy: float = p.y - dh * 0.56 - st * 42.0
				var sr: float = lerpf(5.0, 14.0, st)
				target.draw_circle(Vector2(sx, sy), sr, Color(0.86, 0.92, 0.98, (1.0 - st) * 0.32))
		return

	# Airbase ops: sequential carrier-style runway chase lights
	if style == "airbase_ops" or tid.find("airbase") >= 0 or tid.find("airfield") >= 0:
		var bp: Vector2 = b["pos"]
		var rw0: Vector2 = world.grid_to_iso(bp + Vector2(-1.68, 0.08))
		var rw1: Vector2 = world.grid_to_iso(bp + Vector2(1.28, 0.08))
		var active_idx: int = int(floor(phase * 7.5)) % 7
		for li in range(7):
			var lt: float = float(li) / 6.0
			var lp: Vector2 = rw0.lerp(rw1, lt)
			var lit: bool = powered and (li == active_idx or li == ((active_idx + 6) % 7))
			var lc := Color(1.0, 0.88, 0.26, 0.95) if lit else Color(0.28, 0.42, 0.56, 0.45)
			var lr: float = 3.8 if lit else 2.2
			target.draw_circle(lp + Vector2(0.0, -7.0), lr, lc)
			target.draw_circle(lp + Vector2(0.0, 7.0), lr, lc)
		return

	# Naval Shipyard: animated docking water ripples + crane strobe
	if style == "shipyard_naval" or tid.find("shipyard") >= 0 or tid.find("naval") >= 0:
		var ring_t: float = fposmod(phase * 0.48, 1.0)
		target.draw_set_transform(p + Vector2(0.0, 10.0), 0.0, Vector2(1.0, 0.5))
		target.draw_arc(
			Vector2.ZERO,
			lerpf(float(fp.x) * 28.0, float(fp.x) * 58.0, ring_t),
			0.0,
			TAU,
			32,
			Color(0.76, 0.94, 1.0, (1.0 - ring_t) * 0.34),
			2.0
		)
		target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var b_on: float = 0.45 + 0.55 * sin(phase * 5.2)
		target.draw_circle(p + Vector2(dw * 0.22, -dh * 0.62), 4.0, Color(1.0, 0.56, 0.14, b_on))
		return

	# War Factory / Vehicle bay: pulsing warning bay chevrons & welding sparks
	if tid.find("factory") >= 0 or tid.find("war_") >= 0 or tid.find("foundry") >= 0:
		if powered:
			var bay_p: float = 0.40 + 0.60 * absf(sin(phase * 3.8))
			target.draw_line(
				p + Vector2(-18.0, 8.0),
				p + Vector2(18.0, 8.0),
				Color(1.0, 0.72, 0.18, bay_p * 0.72),
				2.4
			)
			if sin(phase * 11.0) > 0.78:
				var sp_pos: Vector2 = p + Vector2(sin(phase * 19.0) * 10.0, -dh * 0.26)
				target.draw_circle(sp_pos, 4.5, Color(1.0, 0.94, 0.55, 0.92))
				target.draw_circle(sp_pos, 8.5, Color(1.0, 0.62, 0.18, 0.35))
		return

	# Refinery: sweeping crane arm & rising exhaust puff
	if bool(b.get("is_refinery", false)):
		if powered:
			var crane_base: Vector2 = p + Vector2(-float(fp.x) * 8.0, -dh * 0.52)
			var swing: float = sin(phase * 1.1) * 0.55
			var tip := crane_base + Vector2(cos(swing) * 26.0, -10.0 + sin(swing) * 8.0)
			target.draw_line(crane_base, tip, Color(0.96, 0.74, 0.18, 0.92), 3.0)
			target.draw_circle(tip, 3.2, Color(1.0, 0.90, 0.42, 0.95))
			var et: float = fposmod(phase * 0.65, 1.0)
			target.draw_circle(
				p + Vector2(12.0 + et * 6.0, -dh * 0.58 - et * 26.0),
				lerpf(4.0, 10.0, et),
				Color(0.68, 0.64, 0.58, (1.0 - et) * 0.34)
			)
		return

	# HQ / Tech Center / Radar: holographic sweep beacon
	if bool(b.get("is_hq", false)) or tid.find("tech") >= 0 or bool(b.get("is_radar", false)):
		if powered:
			var hq_pulse: float = fposmod(phase * 0.55, 1.0)
			var hq_col := Color(0.24, 0.88, 1.0, (1.0 - hq_pulse) * 0.42)
			target.draw_set_transform(p + Vector2(0.0, -dh * 0.62), 0.0, Vector2(1.0, 0.45))
			target.draw_arc(Vector2.ZERO, lerpf(6.0, 26.0, hq_pulse), 0.0, TAU, 24, hq_col, 1.6)
			target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var strobe: float = 0.35 + 0.65 * absf(sin(phase * 4.0))
			target.draw_circle(p + Vector2(-dw * 0.14, -dh * 0.68), 3.2, Color(1.0, 0.28, 0.24, strobe))
		return

	# Barracks / Defense / Default: subtle roof status strobe
	if powered and float(fp.x) >= 2.0:
		var def_a: float = 0.35 + 0.65 * absf(sin(phase * 3.0))
		target.draw_circle(p + Vector2(0.0, -dh * 0.62), 2.8, Color(0.26, 0.88, 1.0, def_a))
