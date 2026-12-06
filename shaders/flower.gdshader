shader_type spatial;
render_mode cull_disabled;
#include "common.gdshaderinc"
varying vec3 wpos;
varying vec3 base;
varying vec3 col;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	col = INSTANCE_CUSTOM.rgb;
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float wind = sin(TIME * 1.6 + o.x * 0.35 + o.z * 0.3) * 0.05 * VERTEX.y * 4.0;
	vec3 w = o + right * (VERTEX.x * s + wind) + vec3(0.0, VERTEX.y * s, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	wpos = w;
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float head = step(length(p - vec2(0.0, 0.74)), 0.24);
	float stem = step(abs(p.x), 0.07) * step(p.y, 0.74);
	if (head + stem < 0.5) discard;
	base = head > 0.5 ? (length(p - vec2(0.0, 0.74)) < 0.09 ? vec3(1.0, 0.86, 0.42) : col) : vec3(0.30, 0.50, 0.30);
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
