shader_type canvas_item;

// Stage 9 GLES3-compatible (gl_compatibility) 2:1 dimetric Fog of War shader.
// Samples an R8 visibility texture (0 = unexplored, 128 = explored, 255 = visible)
// in one GPU draw call instead of per-tile CPU fog polygons.

uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform vec2 map_size = vec2(32.0, 32.0);
uniform vec2 tile_size = vec2(128.0, 64.0);
uniform vec2 origin_offset = vec2(0.0, 0.0);
uniform vec4 unexplored_color : source_color = vec4(0.02, 0.03, 0.05, 0.90);
uniform vec4 explored_color : source_color = vec4(0.03, 0.05, 0.08, 0.44);
uniform float fog_enabled = 1.0;

varying vec2 v_world_pos;

void vertex() {
	v_world_pos = VERTEX;
}

void fragment() {
	if (fog_enabled < 0.5) {
		COLOR = vec4(0.0);
	} else {
		float half_w = tile_size.x * 0.5;
		float half_h = tile_size.y * 0.5;
		float dx = (v_world_pos.x - origin_offset.x) / half_w;
		float dy = (v_world_pos.y - origin_offset.y) / half_h;
		vec2 grid_pos = vec2((dx + dy) * 0.5, (dy - dx) * 0.5);
		vec2 uv = (grid_pos + vec2(0.5)) / max(map_size, vec2(1.0));
		if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
			COLOR = vec4(0.0);
		} else {
			float v = texture(fog_tex, uv).r;
			float unexp_w = 1.0 - smoothstep(0.08, 0.44, v);
			float exp_w = (1.0 - smoothstep(0.56, 0.92, v)) * (1.0 - unexp_w);
			COLOR = unexplored_color * unexp_w + explored_color * exp_w;
		}
	}
}
