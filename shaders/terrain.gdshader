// The land: meadow, dirt paths, sand, paving, cobbles, layered rock on the steep faces, and the river bed.
// What lies where comes from the splat map; every edge is ragged by noise fixed in the world, so it holds still.
shader_type spatial;
#include "common.gdshaderinc"
uniform sampler2D cobble_tex : filter_linear, repeat_disable;
uniform float water_level = -0.3;
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 base;
varying float built;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

// a one-texel dot (pebble, grain) at a fixed spot in each cell of 1/c metres
float gdot(vec2 p, float c, float seed) {
	vec2 cl = floor(p * c);
	vec2 q = (cl + 0.3 + vec2(fh(cl + seed), fh(cl + seed + 7.3)) * 0.4) / c;
	return all(equal(floor(q * PPM), floor(p * PPM))) ? fh(cl + seed + 3.1) : -1.0;
}

void fragment() {
	vec3 wn = normalize(wnrm);
	vec3 wq = floor(wpos * 14.0);
	float d = fh(wq.xz + wq.y * 7.13);
	float de = fn(wpos.xz * 6.5 + 3.0) * 0.65 + fn(wpos.xz * 13.0 + 9.0) * 0.35;
	vec2 cell2 = floor(wpos.xz * 9.3);
	vec4 m = texture(splat_tex, wpos.xz * WORLD_INV);
	float n1 = fn(wpos.xz * 0.21), n2 = fn(wpos.xz * 0.83 + 13.7);
	vec3 c = meadow(wpos.xz, m) * (0.945 + d * 0.03);
	built = 0.0;
	float sa = m.b + (de - 0.5) * 0.26 + (n2 - 0.5) * 0.18;
	if (sa > 0.42) { c = n2 < 0.5 ? vec3(0.80, 0.71, 0.49) : vec3(0.86, 0.78, 0.56); if (gdot(wpos.xz, 4.65, 91.0) > 0.84) c *= 0.84; }
	if (sa > 0.93) c = vec3(0.66, 0.61, 0.46);
	float pa = m.g + (n2 - 0.5) * 0.34 + (de - 0.5) * 0.22;
	if (pa > 0.5) {
		c = n1 < 0.45 ? vec3(0.62, 0.45, 0.28) : vec3(0.70, 0.52, 0.31);
		float pb = gdot(wpos.xz, 4.65, 17.0);
		if (pb > 0.94) c = vec3(0.82, 0.72, 0.54); else if (pb >= 0.0 && pb < 0.08) c *= 0.84;
	} else if (pa > 0.36) c = mix(c, vec3(0.45, 0.44, 0.22), 0.6);
	float st = m.a + (de - 0.5) * 0.16;
	if (st > 0.5) {
		vec2 tq = wpos.xz * 0.8 + vec2(0.0, floor(wpos.x * 0.8) * 0.5); vec2 tf = fract(tq); float tone = fh(floor(tq) + 5.0);
		c = tone < 0.4 ? vec3(0.60, 0.59, 0.56) : (tone < 0.8 ? vec3(0.68, 0.66, 0.62) : vec3(0.54, 0.55, 0.52));
		if (tf.x < 0.07 || tf.y < 0.08) c = vec3(0.36, 0.37, 0.36);
		if (n2 > 0.72 && d > 0.35) c = vec3(0.33, 0.50, 0.26);
	}
	// steep ground turns to layered rock, with a ragged turf lip where it meets the grass
	float steep = wn.y + (d - 0.5) * 0.10 + (n2 - 0.5) * 0.08;
	if (steep < 0.80 && st <= 0.5) {
		float y = wpos.y, along = wpos.x + wpos.z, sn = fn(vec2(along * 0.55, y * 0.45));
		float band = floor(y * 1.7 + sn * 1.9), bt = fh(vec2(band, 3.0));
		vec3 rk = bt < 0.35 ? vec3(0.50, 0.45, 0.43) : (bt < 0.75 ? vec3(0.62, 0.55, 0.49) : vec3(0.73, 0.65, 0.55));
		float cx = along * 2.3 + sn * 2.4; if (fh(vec2(floor(cx), band)) > 0.8 && fract(cx) < 0.16) rk *= 0.7;
		if (fract(y * 1.7 + sn * 1.9) < 0.12) rk *= 0.82;
		rk *= 0.93 + d * 0.12;
		if (fract(y / 2.5 + 0.02) > 0.9 + (d - 0.5) * 0.06 || steep > 0.76) rk = m.b > 0.5 ? vec3(0.74, 0.66, 0.46) : (d > 0.45 ? vec3(0.21, 0.44, 0.19) : vec3(0.36, 0.60, 0.23));
		if (y < water_level + 0.22) rk *= 0.7;
		c = rk;
	}
	// the bed seen through clear water: rippled sand, pebbles, weed
	if (wpos.y < water_level - 0.02) {
		c = n1 < 0.5 ? vec3(0.82, 0.77, 0.58) : vec3(0.75, 0.71, 0.54);
		if (sin((wpos.x + n2 * 3.0) * 2.2 + wpos.z * 0.9) > 0.72) c *= 1.08;
		float pb2 = fh(cell2 + 3.0); if (pb2 > 0.945) c = vec3(0.45, 0.46, 0.45); else if (pb2 < 0.03) c = vec3(0.62, 0.64, 0.62);
		if (fn(wpos.xz * 0.6 + 40.0) > 0.70 && d > 0.4) c = vec3(0.28, 0.52, 0.36);
		if (steep < 0.8) c *= 0.8;
	}
	// cobbles: stones a hand and a half across; toward a patch's rim more and more are missing, so turf shows between
	if (texture(cobble_tex, wpos.xz * WORLD_INV).r > 0.0) {
		vec2 q = (floor(wpos.xz * PPM) + 0.5) / PPM / 0.34, qi = floor(q), qf = fract(q), id = qi; float f1 = 9.0, f2 = 9.0;
		for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j)); vec2 p = o + 0.15 + 0.7 * vec2(fh(qi + o), fh(qi + o + 7.7)) - qf; float dd = dot(p, p);
			if (dd < f1) { f2 = f1; f1 = dd; id = qi + o; } else if (dd < f2) f2 = dd; }
		float rr = 1.0 - texture(cobble_tex, (id + 0.5) * 0.34 * WORLD_INV).r;
		if (rr < 1.0 && fh(id + 5.0) >= smoothstep(0.55, 1.0, rr)) {
			bool joint = sqrt(f2) - sqrt(f1) < 1.2 / (0.34 * PPM);
			c = joint ? vec3(0.690, 0.520, 0.340) : vec3(0.800, 0.690, 0.540) * (0.94 + 0.10 * fh(id + 3.0));
			built = 1.0;
		}
	}
	base = c;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = step(0.5, ATTENUATION);
		if (built > 0.5) SPECULAR_LIGHT += built_light(base, vec3(0.60, 0.68, 0.89), sh, wpos);
		else SPECULAR_LIGHT += day_light(base, normalize(wnrm), dot(NORMAL, LIGHT), sh, wpos);
	} else {
		SPECULAR_LIGHT += lamp(base, LIGHT_COLOR, ATTENUATION);
	}
}
