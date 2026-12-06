// Shared by every world shader: the vale's light, its drifting cloud shadows, and the colour of its meadow.
// Colours are picked as they should appear on screen (sRGB). A surface is its own colour times the light that reaches it:
// warm sun through a stepped ramp (so shading falls in bands, as drawn), plus sky light from above and earth light from below.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D splat_tex : filter_linear, repeat_disable;      // r woodland floor, g path, b sand and shore, a paving

const vec3 SUN_COL = vec3(0.920, 0.830, 0.635);
const vec3 SKY_COL = vec3(0.470, 0.466, 0.419);
const vec3 EARTH_COL = vec3(0.216, 0.179, 0.165);
const vec3 GRADE = vec3(1.02, 1.0, 0.96);
const float WORLD_INV = 1.0 / 256.0;
const float PPM = 11.4286;            // texels per metre at the game's usual zoom: surface detail is drawn on this grid

vec3 srgb(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }

float fh(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float fn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fh(i), fh(i + vec2(1.0, 0.0)), f.x), mix(fh(i + vec2(0.0, 1.0)), fh(i + vec2(1.0, 1.0)), f.x), f.y); }

float ramp8(float x) { float i = floor(clamp(x, 0.0, 0.9999) * 8.0); return i < 4.0 ? 0.0 : (i < 5.0 ? 0.2745 : (i < 6.0 ? 0.5882 : (i < 7.0 ? 0.8431 : 1.0))); }

// how much cloud shadow lies on a spot (0 none .. 1 full); the clouds drift slowly north-east
float cloud_at(vec3 wp) {
	float t = TIME * 0.011;
	return smoothstep(0.50, 0.66, fn(wp.xz * 0.028 + t * vec2(0.5, 0.3)) * 0.68 + fn(wp.xz * 0.085 + t * vec2(1.3, 0.8)) * 0.32);
}

// last step for every colour: cloud shadow, the warm grade, then into the renderer's linear space
vec3 finish(vec3 c, vec3 wp) {
	c *= mix(vec3(1.0), vec3(0.83, 0.85, 0.93), cloud_at(wp) * 0.485);
	return srgb(c * GRADE);
}

// natural things: banded sun + sky. wn is the world normal, ndl the cosine to the sun, shadow 1 in the open
vec3 day_light(vec3 base, vec3 wn, float ndl, float shadow, vec3 wp) {
	vec3 irr = SUN_COL * ramp8(ndl * 0.5 + 0.5) * shadow + mix(EARTH_COL, SKY_COL, 0.5 * wn.y + 0.5);
	return finish(base * irr, wp);
}

// built things: exactly two colours, the face's own in the sun and a cool version of it in the shade
vec3 built_light(vec3 base, vec3 shade_k, float lit, vec3 wp) {
	return finish(mix(base * shade_k, base, lit), wp);
}

// firelight and lanterns: the four nearest, handed over by world.gd, laid over the surface in rings of their colour.
// Done here in the one pass (as glow) instead of as real lights, which would draw everything near them again per lamp.
uniform vec3 lamp_pos[4];
uniform vec3 lamp_col[4];
uniform float lamp_rng[4];
vec3 lamps(vec3 base, vec3 wp) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		float att = clamp(1.0 - distance(wp, lamp_pos[i]) / max(lamp_rng[i], 0.01), 0.0, 1.0);
		sum += lamp_col[i] * floor(att * 6.0 + 0.5) / 6.0;
	}
	return srgb(base * sum * 0.36);
}

// the calm colour of grassy ground; the terrain and the grass tufts both use it, so tufts melt into the field
vec3 meadow(vec2 p, vec4 m) {
	float n1 = fn(p * 0.045), n2 = fn(p * 0.13 + 7.1);
	float t = n1 * 0.65 + n2 * 0.35;
	vec3 c = mix(vec3(0.50, 0.60, 0.28), vec3(0.57, 0.65, 0.30), smoothstep(0.32, 0.72, t));
	c = mix(c, vec3(0.33, 0.45, 0.20), smoothstep(0.45, 0.72, m.r + (n2 - 0.5) * 0.3));
	c = mix(c, vec3(0.58, 0.58, 0.28), smoothstep(0.18, 0.5, m.g) * 0.3);
	c = mix(c, vec3(0.62, 0.62, 0.36), smoothstep(0.25, 0.45, m.b) * 0.5);
	float hy = fn(p * 0.045 + 17.3) * 0.7 + fn(p * 0.14 + 3.9) * 0.3 - m.r * 0.35;
	c = mix(c, vec3(0.43, 0.63, 0.25), smoothstep(0.40, 0.18, hy) * 0.55);
	c = mix(c, vec3(0.68, 0.67, 0.30), smoothstep(0.42, 0.60, hy) * 0.85);
	c = mix(c, vec3(0.77, 0.68, 0.32), smoothstep(0.60, 0.78, hy) * 0.85);
	return c * 0.92;
}
