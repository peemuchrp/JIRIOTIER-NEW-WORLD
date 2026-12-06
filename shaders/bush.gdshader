// Bushes and hedges: lumpy balls of leaf in four picked tones, like the tree crowns.
shader_type spatial;
#include "common.gdshaderinc"
varying vec3 wpos;
varying vec3 onrm;
varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 dir = normalize(VERTEX);
	// lobes: push the ball out and in by noise fixed to the bush
	float lob = fn(dir.xz * 2.3 + o.xz * 3.1 + dir.y * 1.7) * 0.5 + fn(dir.zy * 4.9 + o.zx) * 0.25;
	VERTEX *= 0.72 + lob * 0.62;
	float sway = sin(TIME * 1.3 + o.x * 0.4 + o.z * 0.3) * 0.02 * (VERTEX.y + 0.5);
	VERTEX.x += sway;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	onrm = normalize(mat3(MODEL_MATRIX) * dir);
}

void fragment() {
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = step(0.5, ATTENUATION);
		vec3 wl = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
		vec2 cell = floor(wpos.xz * PPM / 3.0) + floor(wpos.y * PPM / 3.0) * 13.0;
		float v = dot(normalize(onrm), wl) + (fh(cell) - 0.5) * 0.5;
		vec3 g0 = vec3(0.20, 0.37, 0.40), g1 = vec3(0.27, 0.45, 0.43), g2 = vec3(0.36, 0.57, 0.48), g3 = vec3(0.50, 0.68, 0.48);
		if (inst.a > 0.5) { g0 = vec3(0.19, 0.36, 0.22); g1 = vec3(0.28, 0.48, 0.24); g2 = vec3(0.42, 0.60, 0.28); g3 = vec3(0.58, 0.72, 0.34); }
		vec3 c = lit > 0.5 ? (v > 0.55 ? g3 : (v > 0.1 ? g2 : (v > -0.3 ? g1 : g0))) : (v > 0.4 ? g1 : g0);
		SPECULAR_LIGHT += finish(c * inst.rgb, wpos);
	}
}
