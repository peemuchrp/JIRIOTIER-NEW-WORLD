// Characters: lit by a key light that travels with the camera (upper left, in front), cut into six steps, warm on the lit side
// and cool in the shade - so a figure reads the same from every side. Standing in a shadow or under a cloud dims it.
shader_type spatial;
render_mode cull_disabled;      // thin cloth and the gaps a moving joint opens show their other side, not the ground behind
#include "common.gdshaderinc"
uniform sampler2D albedo_tex : filter_nearest_mipmap;
uniform vec3 tint = vec3(1.0);
uniform float flash = 0.0;
varying vec3 wpos;
varying vec3 base;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// the smaller copies of the picture only as far as the third: past that, neighbouring patches of the picture would run together
	vec2 tx = UV * vec2(textureSize(albedo_tex, 0));
	float lod = 0.5 * log2(max(max(dot(dFdx(tx), dFdx(tx)), dot(dFdy(tx), dFdy(tx))), 1.0));
	base = textureLod(albedo_tex, UV, clamp(lod - 0.5, 0.0, 3.0)).rgb * tint;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = lamps(base, wpos);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float l = 0.40 + 0.68 * max(dot(NORMAL, normalize(vec3(-0.55, 0.62, 0.56))), 0.0);
		float q = l < 0.50 ? 0.42 : l < 0.66 ? 0.58 : l < 0.82 ? 0.74 : l < 0.97 ? 0.90 : l < 1.09 ? 1.04 : 1.14;
		vec3 hs = mix(vec3(0.80, 0.82, 1.0), vec3(1.03, 1.0, 0.95), smoothstep(0.66, 0.9, q));
		vec3 c = base * q * hs * mix(vec3(0.70, 0.74, 0.88), vec3(1.0), step(0.5, ATTENUATION));
		SPECULAR_LIGHT += finish(mix(c, vec3(1.0), flash), wpos);
	}
}
