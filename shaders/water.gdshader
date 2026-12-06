// Flat water: three depth tones, a foam line where it meets the bank, slow glints. Depth comes from the scene behind it.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
#include "common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	float depth = view_z(SCREEN_UV, texture(depth_tex, SCREEN_UV).r, INV_PROJECTION_MATRIX) + VERTEX.z;   // metres of water along the view ray
	vec2 flow = vec2(TIME * 0.03, TIME * 0.05);
	float n = texture(noise_tex, wpos.xz * 0.11 + flow).r;
	float n2 = texture(noise_tex, wpos.xz * 0.23 - flow * 1.3).r;
	vec3 c = vec3(0.42, 0.74, 0.72);
	float a = 0.55;
	if (depth > 0.35 + n * 0.2) { c = vec3(0.32, 0.64, 0.70); a = 0.74; }
	if (depth > 1.0 + n * 0.4) { c = vec3(0.24, 0.52, 0.66); a = 0.86; }
	// glints
	if (n * n2 > 0.36 && depth > 0.3) { c = vec3(0.74, 0.92, 0.90); a = 0.9; }
	// foam along the bank, breathing in and out
	float foam = 0.10 + 0.07 * sin(TIME * 1.4 + wpos.x * 0.6 + wpos.z * 0.5) + (n2 - 0.5) * 0.12;
	if (depth < foam) { c = vec3(0.93, 0.97, 0.94); a = 0.95; }
	ALBEDO = c * cloud_light(wpos);
	ALPHA = a;
}
