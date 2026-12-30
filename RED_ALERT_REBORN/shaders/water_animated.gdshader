shader_type canvas_item;

// Stage 13 GLES3-compatible (gl_compatibility) animated water shimmer shader.
// Lightweight dual-wave surface ripple and soft crest highlight for mobile GPUs.

uniform vec4 deep_color : source_color = vec4(0.06, 0.24, 0.42, 0.28);
uniform vec4 shallow_color : source_color = vec4(0.18, 0.56, 0.72, 0.20);
uniform vec4 foam_color : source_color = vec4(0.76, 0.94, 1.0, 0.34);
uniform float wave_speed = 1.15;
uniform float wave_scale = 0.032;

varying vec2 v_world_pos;

void vertex() {
	v_world_pos = VERTEX;
}

void fragment() {
	float t = TIME * wave_speed;
	float w1 = sin(v_world_pos.x * wave_scale + v_world_pos.y * wave_scale * 0.8 + t);
	float w2 = cos(v_world_pos.x * wave_scale * 0.7 - v_world_pos.y * wave_scale * 1.3 - t * 0.82);
	float crest = (w1 + w2) * 0.5;
	float depth_mix = clamp(0.5 + crest * 0.5, 0.0, 1.0);
	vec4 base_tint = mix(deep_color, shallow_color, depth_mix);
	float foam_mask = smoothstep(0.68, 0.96, crest);
	COLOR = mix(base_tint, foam_color, foam_mask * foam_color.a);
}
