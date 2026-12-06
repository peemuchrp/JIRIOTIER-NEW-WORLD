// River and pond: glass-clear at the bank, turquoise over the shelf, deep blue in the channel; caustics on the bed,
// glints riding the swell, and two foam lines breathing against the shore. Depth is read from the splat map's shore channel.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
#include "common.gdshaderinc"
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = fh(floor(wpos.xz * 14.0));
	float sh = texture(splat_tex, wpos.xz * WORLD_INV).b;          // 1 at the waterline, 0 at full depth
	float t = floor(TIME * 10.0) / 10.0;
	float dep = clamp(1.0 - sh + (d - 0.5) * 0.03, 0.0, 1.0);
	vec3 c = dep < 0.36 ? mix(vec3(0.62, 0.84, 0.93), vec3(0.45, 0.70, 0.87), dep / 0.36) : mix(vec3(0.45, 0.70, 0.87), vec3(0.30, 0.50, 0.78), smoothstep(0.36, 0.95, dep));
	float a = mix(0.7, 0.97, smoothstep(0.0, 0.5, dep));
	vec2 cp = wpos.xz * 1.5;
	float c1 = abs(sin(cp.x * 1.9 + sin(cp.y * 1.6 + t * 1.2) * 1.4)) * abs(sin(cp.y * 2.1 + sin(cp.x * 1.4 - t * 0.9) * 1.4));
	float c2 = abs(sin(cp.x * 1.1 - cp.y * 0.9 + sin(cp.y * 2.3 - t * 0.7) * 1.2)) * abs(sin(cp.y * 1.3 + cp.x * 0.8 + sin(cp.x * 1.9 + t * 1.1) * 1.2));
	float cl = max(smoothstep(0.13, 0.0, c1), smoothstep(0.09, 0.0, c2) * 0.7) * (1.0 - dep) * (1.0 - dep);
	c += vec3(0.26, 0.30, 0.30) * cl; a = min(1.0, a + 0.32 * cl);
	float swl = fn(wpos.xz * 0.33 + vec2(t * 0.22, -t * 0.10));
	if (dep > 0.55 && swl > 0.5) c *= 1.13;
	float band = sin(wpos.x * 0.8 + wpos.z * 1.7 + t * 0.9 + swl * 4.0);
	vec2 gc = floor(wpos.xz * PPM);
	if (dep > 0.3 && band > 0.74 && fh(gc * vec2(0.37, 1.0) + floor(t * 2.5) * 7.0) > 0.93) { c = mix(c, vec3(0.82, 0.97, 1.0), 0.85); a = 1.0; }
	if (fh(gc + floor(t * 3.0) * 17.0) > 0.9985) { c = vec3(1.0); a = 1.0; }
	float sw = sin(sh * 26.0 + t * 1.5 + sin(wpos.x * 0.5 + wpos.z * 0.4) * 1.5);
	if (sw > 0.965 && sh > 0.35 && sh < 0.76 && d > 0.25) { c += vec3(0.20, 0.22, 0.20); a = min(1.0, a + 0.25); }
	float br = sin(t * 1.4 + wpos.x * 0.7 + wpos.z * 0.55);
	float lap = sh + br * 0.03, lap2 = sh - br * 0.035 + (fn(wpos.xz * 1.3) - 0.5) * 0.07;
	if (lap > 0.925) { c = vec3(0.97, 1.0, 0.99); a = 0.96; }
	else if (lap > 0.895 && d > 0.55) { c = vec3(0.90, 0.99, 0.97); a = 0.8; }
	else if (lap2 > 0.795 && lap2 < 0.835 && fn(wpos.xz * 0.9 + vec2(t * 0.3, 0.0)) > 0.36) { c = vec3(0.88, 0.99, 0.97); a = 0.86; }
	ALBEDO = c * mix(vec3(1.0), vec3(0.83, 0.85, 0.93), cloud_at(wpos) * 0.485);
	ALPHA = a;
}
