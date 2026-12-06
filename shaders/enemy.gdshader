// Creatures: a colour per vertex under the vale's banded light; eyes and hearts (alpha 1) glow on their own; a white flash when struck.
shader_type spatial;
#include "common.gdshaderinc"
uniform float flash = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 base;
varying float glow;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	base = COLOR.rgb;
	glow = COLOR.a;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = glow > 0.5 ? srgb(mix(COLOR.rgb, vec3(1.0), flash)) : vec3(0.0);
}

void light() {
	if (glow < 0.5) {
		if (LIGHT_IS_DIRECTIONAL) {
			vec3 c = base * (SUN_COL * ramp8(dot(NORMAL, LIGHT) * 0.5 + 0.5) * step(0.5, ATTENUATION) + mix(EARTH_COL, SKY_COL, 0.5 * normalize(wnrm).y + 0.5));
			SPECULAR_LIGHT += finish(mix(c, vec3(1.0), flash), wpos);
		} else {
			SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
		}
	}
}
