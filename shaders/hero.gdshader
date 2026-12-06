// Characters: lit by a key light that travels with the camera (upper left, in front), cut into six steps, warm on the lit side
// and cool in the shade - so a figure reads the same from every side. Standing in a shadow or under a cloud dims it.
shader_type spatial;
#include "common.gdshaderinc"
uniform sampler2D albedo_tex : filter_nearest;
uniform vec3 tint = vec3(1.0);
uniform float flash = 0.0;
varying vec3 wpos;
varying vec3 base;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	base = texture(albedo_tex, UV).rgb * tint;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float l = 0.40 + 0.68 * max(dot(NORMAL, normalize(vec3(-0.55, 0.62, 0.56))), 0.0);
		float q = l < 0.50 ? 0.42 : l < 0.66 ? 0.58 : l < 0.82 ? 0.74 : l < 0.97 ? 0.90 : l < 1.09 ? 1.04 : 1.14;
		vec3 hs = mix(vec3(0.80, 0.82, 1.0), vec3(1.03, 1.0, 0.95), smoothstep(0.66, 0.9, q));
		vec3 c = base * q * hs * mix(vec3(0.70, 0.74, 0.88), vec3(1.0), step(0.5, ATTENUATION));
		SPECULAR_LIGHT += finish(mix(c, vec3(1.0), flash), wpos);
	} else {
		SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
	}
}
