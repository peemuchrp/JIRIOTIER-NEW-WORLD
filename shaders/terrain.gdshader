shader_type spatial;
#include "common.gdshaderinc"
uniform float water_level = -0.5;
varying vec3 wpos;
varying vec3 base;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

void fragment() {
	float d = texture(noise_tex, wpos.xz * 0.21).r;
	vec3 c = ground_color(wpos);
	// worn path: two tones of dirt, ragged edge
	float path = COLOR.r + (d - 0.5) * 0.35;
	vec3 dirt = d > 0.6 ? vec3(0.74, 0.62, 0.45) : (d > 0.36 ? vec3(0.68, 0.56, 0.41) : vec3(0.60, 0.49, 0.37));
	if (path > 0.5) c = dirt;
	// stone floor of the ruin
	float paved = COLOR.g + (d - 0.5) * 0.5;
	if (paved > 0.5) {
		// flagstones: rows of slabs, every other row shifted, each slab its own tone, a dark joint between
		vec2 g = wpos.xz / vec2(1.5, 1.1);
		g.x += floor(g.y) * 0.5;
		vec2 f = fract(g);
		float h = fract(sin(dot(floor(g), vec2(12.99, 78.23))) * 43758.5);
		c = h > 0.66 ? vec3(0.70, 0.70, 0.64) : (h > 0.33 ? vec3(0.64, 0.65, 0.61) : vec3(0.58, 0.61, 0.60));
		if (h > 0.9) c = vec3(0.52, 0.62, 0.42);                         // a mossy one now and then
		if (min(f.x, f.y) < 0.06 || max(f.x, f.y) > 0.97) c = vec3(0.42, 0.46, 0.46);
	}
	// rock where it is steep
	float steep = 1.0 - wnrm.y + (d - 0.5) * 0.08;
	if (steep > 0.2) c = d > 0.5 ? vec3(0.52, 0.53, 0.55) : vec3(0.44, 0.46, 0.50);
	// shore: wet sand, then the bed under water
	float hh = wpos.y - water_level + (d - 0.5) * 0.16;
	if (hh < 0.22) c = vec3(0.80, 0.73, 0.52);
	if (hh < 0.06) c = vec3(0.63, 0.60, 0.46);
	if (hh < -0.25) c = vec3(0.42, 0.58, 0.52);
	if (hh < -0.6) c = vec3(0.30, 0.48, 0.50);
	base = c;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		SPECULAR_LIGHT += sun_shade(base, step(0.02, dot(NORMAL, LIGHT)) * step(0.5, ATTENUATION), cloud_light(wpos));
	} else {
		SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
	}
}
