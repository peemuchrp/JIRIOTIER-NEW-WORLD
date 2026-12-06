// Everything built or placed: houses, walls, stalls, fences, rocks. Each vertex carries its colour.
// built = true: two flat colours (sun / cool shade) with worked surfaces - plaster patches, stone mottle, uneven tiles,
// wood grain - drawn on the world's own texel grid; which stuff a face is made of is read from its colour.
// built = false: the banded light natural things get.
shader_type spatial;
#include "common.gdshaderinc"
uniform bool built = true;
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 base;
varying vec3 shade_k;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 k = COLOR.rgb, n = normalize(wnrm);
	float t = 1.0;
	shade_k = vec3(0.57, 0.63, 0.80);
	if (built) {
		float mx = max(k.r, max(k.g, k.b)), mn = min(k.r, min(k.g, k.b)), lum = dot(k, vec3(0.3333)), sat = (mx - mn) / max(mx, 1e-3);
		vec2 suv = abs(n.y) > 0.6 ? wpos.xz : vec2(dot(wpos.xz, normalize(vec2(-n.z, n.x) + 1e-4)), wpos.y);
		vec2 px = floor(suv * PPM), sm = px / PPM;
		if (lum > 0.72 && sat < 0.3) {
			float a = fn(sm * 0.85 + 2.3);
			if (a > 0.63) t = 0.93; else if (a < 0.28) t = 1.035;
		} else if (sat < 0.16 && lum > 0.4) {
			float a = fn(sm * 1.5 + 5.1); t = a > 0.62 ? 1.06 : (a < 0.36 ? 0.92 : 1.0);
		} else if (k.r > k.g * 1.5 && k.r > 0.4) {
			shade_k = vec3(0.66, 0.60, 0.68);
			float a = fn(sm * 2.4 + 1.7); t = a > 0.64 ? 1.07 : (a < 0.34 ? 0.92 : 1.0);
		} else if (k.r > k.b * 1.25 && lum < 0.52 && lum > 0.2) {
			vec2 g = abs(n.y) > 0.6 ? vec2(floor(px.x / 2.0), floor(px.y / 9.0)) : vec2(floor(px.x / 9.0), floor(px.y / 2.0));
			float gr = fh(g + 3.0); t = gr > 0.72 ? 1.1 : (gr < 0.25 ? 0.88 : 1.0);
		}
	}
	base = k * t;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = step(0.5, ATTENUATION), ndl = dot(NORMAL, LIGHT);
		if (built) SPECULAR_LIGHT += built_light(base, shade_k, step(0.05, ndl) * sh, wpos);
		else SPECULAR_LIGHT += day_light(base, normalize(wnrm), ndl, sh, wpos);
	} else {
		SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
	}
}
