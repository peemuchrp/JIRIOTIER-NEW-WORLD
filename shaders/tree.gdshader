// Leaf cards lit as balls: each crown reads as a few clumps with a sunlit cap, a middle band and a shaded underside.
// The four tones are picked, not multiplied, so the canopy keeps a hand-drawn palette. Normals are baked by tools/convert.py.
shader_type spatial;
render_mode cull_disabled;
#include "common.gdshaderinc"
uniform sampler2D atlas : filter_nearest;
varying vec3 wpos;
varying vec3 vnrm;
varying vec4 inst;
varying float leaf;
varying float lum;
varying vec3 base;

void vertex() {
	inst = INSTANCE_CUSTOM;
	leaf = step(UV.x, 0.874);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = w.x * 0.21 + w.z * 0.17 + VERTEX.y * 0.9;
	float hw = clamp(VERTEX.y / 6.0, 0.0, 1.0);
	float sway = sin(TIME * 1.1 + ph) * 0.05 + sin(TIME * 2.7 + ph * 1.7) * 0.02;
	VERTEX.x += sway * hw * (0.5 + leaf);
	VERTEX.z += sway * 0.6 * hw * (0.5 + leaf);
	wpos = w;
	vnrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) discard;
	// leaves: albedo carries only the atlas brightness (used to nudge the band edges); the colour comes in light()
	ALBEDO = vec3(0.0);
	base = t.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	lum = dot(t.rgb, vec3(0.3, 0.55, 0.15));
}

void light() {
	float lit = step(0.5, ATTENUATION);
	if (leaf > 0.5) {
		if (LIGHT_IS_DIRECTIONAL) {
			float v = dot(normalize(vnrm), LIGHT) + (lum - 0.5) * 0.3;
			vec3 g0 = vec3(0.20, 0.37, 0.40), g1 = vec3(0.27, 0.45, 0.43), g2 = vec3(0.36, 0.57, 0.48), g3 = vec3(0.50, 0.68, 0.48);
			if (inst.a > 0.75) { g0 = vec3(0.46, 0.27, 0.27); g1 = vec3(0.64, 0.36, 0.25); g2 = vec3(0.84, 0.52, 0.26); g3 = vec3(0.95, 0.71, 0.36); }
			else if (inst.a > 0.25) { g0 = vec3(0.17, 0.33, 0.33); g1 = vec3(0.23, 0.42, 0.34); g2 = vec3(0.33, 0.53, 0.33); g3 = vec3(0.47, 0.64, 0.33); }
			vec3 c = lit > 0.5 ? (v > 0.5 ? g3 : (v > 0.08 ? g2 : (v > -0.3 ? g1 : g0))) : (v > 0.35 ? g1 : g0);
			SPECULAR_LIGHT += finish(c * inst.rgb, wpos);
		}
	} else {
		if (LIGHT_IS_DIRECTIONAL) SPECULAR_LIGHT += day_light(base * vec3(0.9, 0.8, 0.75), vec3(0.0, 0.3, 0.0), dot(NORMAL, LIGHT), lit, wpos);
	}
}
