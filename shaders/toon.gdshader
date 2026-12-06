// Stone, weapons and the hero: the texture, cut into sun and shade.
shader_type spatial;
#include "common.gdshaderinc"
uniform sampler2D albedo_tex : filter_nearest;
uniform sampler2D emission_tex : filter_nearest, source_color, hint_default_black;
uniform float emission_power = 0.0;
uniform vec3 tint = vec3(1.0);
uniform bool use_vertex_color = false;
varying vec3 wpos;
varying vec3 base;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	base = t.rgb * tint;
	if (use_vertex_color) base *= COLOR.rgb;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = texture(emission_tex, UV).rgb * emission_power * (0.8 + 0.2 * sin(TIME * 1.7 + wpos.x));
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		SPECULAR_LIGHT += sun_shade(base, step(0.08, dot(NORMAL, LIGHT)) * step(0.5, ATTENUATION), cloud_light(wpos));
	} else {
		SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
	}
}
