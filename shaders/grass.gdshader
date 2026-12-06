// A tuft: one upright card that always faces the camera, cut into three blades, coloured as the ground under it.
shader_type spatial;
render_mode cull_disabled;
#include "common.gdshaderinc"
varying vec3 wpos;
varying vec3 base;
varying vec3 root;
varying float seed;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	seed = INSTANCE_CUSTOM.r;
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float h = VERTEX.y;
	float ph = o.x * 0.35 + o.z * 0.3;
	float wind = (sin(TIME * 1.6 + ph) + 0.5 * sin(TIME * 3.3 + ph * 2.1)) * 0.09 * h * h * 6.0;
	vec3 w = o + right * (VERTEX.x * s + wind) + vec3(0.0, h * s, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	wpos = w;
	root = o;
}

void fragment() {
	// three blades, each a triangle standing on the card's bottom edge
	float y = 1.0 - UV.y;
	float x = UV.x;
	float a = 0.0;
	a = max(a, step(abs(x - 0.20 - y * 0.10), 0.13 * (1.0 - y / 0.75)));
	a = max(a, step(abs(x - 0.50 + y * 0.04 * (seed - 0.5)), 0.15 * (1.0 - y)));
	a = max(a, step(abs(x - 0.80 + y * 0.12), 0.12 * (1.0 - y / 0.62)));
	if (a < 0.5) discard;
	vec3 c = ground_color(root);
	base = y > 0.5 ? c * 1.12 + vec3(0.04, 0.03, 0.0) : (y > 0.18 ? c * 1.02 : c * 0.8);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		SPECULAR_LIGHT += sun_shade(base, step(-2.0, dot(NORMAL, LIGHT)) * step(0.5, ATTENUATION), cloud_light(wpos));
	} else {
		SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
	}
}
