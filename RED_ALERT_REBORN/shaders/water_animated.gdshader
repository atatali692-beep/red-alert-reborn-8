shader_type canvas_item;

// VENTURIS: Command — GLES3-compatible (gl_compatibility) Living Ocean Shader.
// Multi-directional swells, caustic shimmer, whitecap crests, specular sun glint,
// and slow drifting cloud shadows tuned for smooth 60 FPS on Android GPUs.

uniform vec4 deep_color : source_color = vec4(0.03, 0.16, 0.34, 0.42);
uniform vec4 mid_color : source_color = vec4(0.06, 0.30, 0.50, 0.34);
uniform vec4 shallow_color : source_color = vec4(0.14, 0.56, 0.72, 0.26);
uniform vec4 foam_color : source_color = vec4(0.84, 0.96, 1.0, 0.52);
uniform vec4 glint_color : source_color = vec4(1.0, 0.96, 0.84, 0.36);
uniform float wave_speed = 1.25;
uniform float wave_scale = 0.028;

varying vec2 v_world_pos;

void vertex() {
	v_world_pos = VERTEX;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_pos * wave_scale;

	// Layered directional swells (Gerstner-inspired non-linear crests)
	float s1 = sin(dot(p, vec2(1.0, 0.62)) + t * 1.05);
	float s2 = sin(dot(p, vec2(-0.78, 1.18)) + t * 0.86 + 1.4);
	float s3 = cos(dot(p, vec2(1.85, -1.32)) - t * 1.55);
	float s4 = sin(dot(p, vec2(-2.2, -1.6)) + t * 1.85 + 2.1);
	float swell = (s1 * 0.42 + s2 * 0.34 + s3 * 0.14 + s4 * 0.10);

	// Dual caustic web highlight
	float c1 = abs(sin(p.x * 2.3 + p.y * 1.4 + t * 0.92 + s2 * 0.7));
	float c2 = abs(cos(p.x * 1.7 - p.y * 2.5 - t * 0.78 + s1 * 0.6));
	float caustic = pow(clamp(1.0 - c1 * c2, 0.0, 1.0), 3.0);

	// Depth & swell tint blending
	float crest_t = clamp(0.5 + swell * 0.58, 0.0, 1.0);
	vec4 water = mix(deep_color, mid_color, smoothstep(0.10, 0.65, crest_t));
	water = mix(water, shallow_color, smoothstep(0.55, 0.98, crest_t));
	water.rgb += shallow_color.rgb * caustic * 0.24;

	// Drifting macro cloud shadows for vast ocean scale
	float cloud = 0.5 + 0.5 * sin(v_world_pos.x * 0.0022 + v_world_pos.y * 0.0011 + t * 0.09);
	float shadow_mul = mix(0.84, 1.08, smoothstep(0.22, 0.78, cloud));
	water.rgb *= shadow_mul;

	// Rolling whitecap foam along steep crests
	float foam_mask = smoothstep(0.62, 0.94, swell) * (0.65 + 0.35 * sin(p.x * 4.5 + t * 1.6));
	water = mix(water, foam_color, clamp(foam_mask * foam_color.a, 0.0, 0.75));

	// Directional sun specular glints on angled facets
	float slope = s3 * 0.6 + s4 * 0.4 + s1 * 0.3;
	float glint = pow(clamp(slope * 0.5 + 0.5, 0.0, 1.0), 14.0) * smoothstep(0.25, 0.85, cloud);
	water.rgb += glint_color.rgb * glint * glint_color.a;
	water.a = clamp(water.a + glint * 0.16 + foam_mask * 0.14, 0.18, 0.82);

	COLOR = water;
}
