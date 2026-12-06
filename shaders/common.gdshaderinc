// Shared by every world shader: one noise texture, the cloud shadows that drift over the vale, and the banded light.
uniform sampler2D noise_tex : filter_linear, repeat_enable;

vec3 srgb(vec3 c) { return pow(c, vec3(2.2)); }

// Colours in this project are picked as they should appear on screen (sRGB). Every surface has two versions of its
// colour, in the sun and in the shade, and nothing in between: the shade is deep and only a little cooler (late-afternoon light), a cloud's shadow sits between.
vec3 sun_shade(vec3 base, float lit, float cloud) {
	vec3 c = base * vec3(0.42, 0.45, 0.50);
	if (lit > 0.5) c = cloud > 0.9 ? base * vec3(1.04, 1.0, 0.94) : base * vec3(0.80, 0.80, 0.82);
	return srgb(c);
}

// a lamp or a glowing rune: three rings of its colour laid over the surface
vec3 lamp(vec3 base, vec3 color, float att) {
	return srgb(base) * color * floor(clamp(att, 0.0, 1.0) * 3.0 + 0.5) / 3.0 * 0.06;
}

// 1 in open sun, lower under a passing cloud. Two bands so the shadow has a hard, drawn edge.
float cloud_light(vec3 wp) {
	vec2 uv = wp.xz * 0.008 + vec2(TIME * 0.006, TIME * 0.0035);
	float n = texture(noise_tex, uv).r * 0.65 + texture(noise_tex, uv * 2.7 + 0.37).r * 0.35;
	return mix(0.72, 1.0, step(0.47, n));
}

// The meadow's colour at a world position. Terrain and grass tufts both call this, so tufts melt into the ground.
vec3 ground_color(vec3 wp) {
	float a = texture(noise_tex, wp.xz * 0.011).r;
	float b = texture(noise_tex, wp.xz * 0.047 + 0.5).r;
	float t = a * 0.72 + b * 0.28;
	vec3 c = vec3(0.47, 0.57, 0.22);
	if (t > 0.37) c = vec3(0.55, 0.61, 0.23);
	if (t > 0.58) c = vec3(0.63, 0.66, 0.24);
	if (t > 0.70) c = vec3(0.72, 0.68, 0.26);
	return c;
}
