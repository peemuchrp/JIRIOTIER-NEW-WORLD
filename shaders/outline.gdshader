// Drawn last over the whole low-res picture: a dark line on the far side of every depth step, as inked sprites have.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 line_color : source_color = vec3(0.07, 0.11, 0.15);
uniform float threshold = 0.45;
uniform float strength = 0.62;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

float view_z(vec2 uv, float d, mat4 inv_proj) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float c = view_z(SCREEN_UV, texture(depth_tex, SCREEN_UV).r, INV_PROJECTION_MATRIX);
	float e = 0.0;
	e = max(e, c - view_z(SCREEN_UV + vec2(px.x, 0.0), texture(depth_tex, SCREEN_UV + vec2(px.x, 0.0)).r, INV_PROJECTION_MATRIX));
	e = max(e, c - view_z(SCREEN_UV - vec2(px.x, 0.0), texture(depth_tex, SCREEN_UV - vec2(px.x, 0.0)).r, INV_PROJECTION_MATRIX));
	e = max(e, c - view_z(SCREEN_UV + vec2(0.0, px.y), texture(depth_tex, SCREEN_UV + vec2(0.0, px.y)).r, INV_PROJECTION_MATRIX));
	e = max(e, c - view_z(SCREEN_UV - vec2(0.0, px.y), texture(depth_tex, SCREEN_UV - vec2(0.0, px.y)).r, INV_PROJECTION_MATRIX));
	ALBEDO = line_color;
	ALPHA = step(threshold, e) * strength;
}
