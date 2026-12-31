shader_type canvas_item;

// VENTURIS: Command — Fast, Organic, Zero-Grid Deep Ocean Shader (GLES3 / Android 60 FPS).
// Uses smooth non-aligned directional swells and soft organic foam wisps with zero
// repetitive dot-matrix caustics or heavy pow() calls.

uniform vec4 deep_color : source_color = vec4(0.03, 0.14, 0.27, 0.56);
uniform vec4 mid_color : source_color = vec4(0.06, 0.26, 0.42, 0.46);
uniform vec4 shallow_color : source_color = vec4(0.11, 0.44, 0.58, 0.34);
uniform vec4 foam_color : source_color = vec4(0.82, 0.93, 0.98, 0.38);
uniform vec4 glint_color : source_color = vec4(0.95, 0.94, 0.88, 0.22);
uniform float wave_speed = 0.72;
uniform float wave_scale = 0.011;

varying vec2 v_world_pos;

void vertex() {
	v_world_pos = VERTEX;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_pos * wave_scale;

	// Warp coordinates gently so wave crests break organically (never diagonal stripes)
	float wx = sin(p.y * 0.73 + t * 0.42) * 1.35 + cos(p.x * 0.41 - t * 0.31) * 0.85;
	float wy = cos(p.x * 0.67 + t * 0.37) * 1.25 + sin(p.y * 0.39 + t * 0.29) * 0.80;
	vec2 q = p + vec2(wx, wy) * 0.55;

	float w1 = sin(dot(q, vec2(0.84, 0.54)) * 1.15 + t * 0.95);
	float w2 = sin(dot(q, vec2(-0.46, 0.89)) * 1.65 - t * 0.74 + 1.7);
	float w3 = cos(dot(q, vec2(0.31, -0.95)) * 2.40 + t * 1.10 + 0.8);
	float swell = w1 * 0.52 + w2 * 0.32 + w3 * 0.16;

	// Smooth deep-to-crest ocean color gradient
	float crest = clamp(0.5 + swell * 0.48, 0.0, 1.0);
	vec4 water = mix(deep_color, mid_color, smoothstep(0.18, 0.68, crest));
	water = mix(water, shallow_color, smoothstep(0.68, 1.0, crest));

	// Soft macro cloud lighting for natural open-sea depth
	float macro = 0.5 + 0.5 * sin(v_world_pos.x * 0.0014 - v_world_pos.y * 0.0009 + t * 0.12);
	water.rgb *= mix(0.88, 1.08, macro);

	// Subtle broken whitecap foam only on highest organic crests
	float foam = smoothstep(0.76, 0.98, swell) * smoothstep(0.30, 0.85, 0.5 + 0.5 * w2);
	water = mix(water, foam_color, foam * foam_color.a);

	// Gentle sunlight shimmer (cheap smoothstep instead of expensive pow())
	float glint = smoothstep(0.72, 0.98, w1 * 0.55 + w3 * 0.45) * macro;
	water.rgb += glint_color.rgb * glint * glint_color.a;
	water.a = clamp(mix(deep_color.a, mid_color.a, crest) + foam * 0.14 + glint * 0.08, 0.24, 0.64);

	COLOR = water;
}
