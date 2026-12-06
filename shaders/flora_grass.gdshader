// The grass field (the prototype's flora.js): soft tufts on a lattice fixed in the world, laid out here in the vertex
// shader for the part of the world the camera shows. A tuft takes the colour of the ground under it and is lit as that
// ground is at its root, shadow included, so the field reads as one carpet whose edges break into tufts. Its picture is
// drawn one picture pixel to one texel, upright on the screen, its foot on the texel grid. Flower petals keep their colour.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
#include "common.gdshaderinc"

uniform sampler2D height_tex : filter_nearest, repeat_disable;    // corner heights, one every half metre
uniform sampler2D mask_tex : filter_linear, repeat_disable;       // where grass grows: r density, g tall grass, b flowers
uniform sampler2D ruin_tex : filter_nearest, repeat_disable;      // the ruin's stone floor
uniform sampler2D tuft_tex : filter_nearest, repeat_disable;      // four tufts side by side: two short, a tall one, one in flower
uniform vec3 ruin_box = vec3(20.0, 78.0, 32.0);                   // x0, z0, size of the ruin mask
// the lattice cells that cover the view, as twelve bands of rows: each band's first cell in x, cells per row, number
// of its first card, first row
uniform vec4 band[12];
uniform float cards = 0.0;        // cards in use
uniform float cell = 0.3;         // lattice spacing in metres
uniform float land_cell = 0.5;
uniform vec3 view_mid;            // a point on the camera's axis
uniform vec2 view_half;           // half the picture in metres
uniform vec2 tuft = vec2(0.525, 0.35);   // a tuft's size in metres (a whole number of texels)
uniform vec4 tuft_top = vec4(1.0);     // how much of the picture's height each of the four tufts fills: the card is cut to it
uniform float ppm = 11.4286;      // texels per metre now
uniform vec2 snap_off;            // where texel edges fall against whole texels counted from the camera's axis
uniform float lean = 0.0;         // depth added per metre up the screen: the card tips back toward the ground behind it
uniform vec3 hero;
uniform float wind_time;
uniform float ref_k = 1.0;          // 1: blades in one flat tone (the prototype's reference look), 0: shaded by the picture
uniform vec3 sun_dir = vec3(0.626, 0.742, -0.24);

varying vec2 tuv;
varying vec3 alb;         // the blades' colour and the petals' colour
varying vec3 flw;
varying vec3 l_shade;     // the light on the tuft out of the sun and in it, worked out once per tuft at its root
varying vec3 l_sun;
varying vec3 l_glow;      // firelight and lanterns
varying vec3 base;

float gust(vec2 p, float t) { return smoothstep(0.1, 1.0, sin(dot(p, vec2(0.17, 0.10)) - t * 1.4)) * (0.55 + 0.45 * sin(dot(p, vec2(-0.05, 0.08)) + t * 0.37)); }
float h_at(vec2 ij) { return texelFetch(height_tex, ivec2(ij), 0).r; }

void vertex() {
	vec2 card = VERTEX.xy;
	// which cell of the world's lattice this card draws: the cards are dealt out row by row over the bands
	// (whole numbers throughout; the half keeps the division clear of rounding on any graphics chip)
	float idx = INSTANCE_CUSTOM.x + VERTEX.z;
	vec4 bd = band[0];
	for (int i = 1; i < 12; i++) if (idx >= band[i].z) bd = band[i];
	float li = idx - bd.z, row = floor((li + 0.5) / bd.y);
	vec2 wc = vec2(bd.x + li - row * bd.y, bd.w + row);
	float r1 = fh(wc), r2 = fh(wc + 19.7), r3 = fh(wc + 47.1), r4 = fh(wc + 83.3);
	vec2 bxz = (wc + vec2(r1, r2) * 0.92 + 0.04) * cell;
	vec4 gs = textureLod(mask_tex, bxz * WORLD_INV, 0.0);
	float keep = step(r3, gs.r * 1.1 - 0.06) * step(idx, cards - 0.5);
	vec2 rmu = (bxz - ruin_box.xy) / ruin_box.z;
	if (rmu.x > 0.0 && rmu.y > 0.0 && rmu.x < 1.0 && rmu.y < 1.0 && textureLod(ruin_tex, rmu, 0.0).r > 0.5) keep = 0.0;
	vec3 cam_r = INV_VIEW_MATRIX[0].xyz, cam_u = INV_VIEW_MATRIX[1].xyz, cam_f = -INV_VIEW_MATRIX[2].xyz;
	POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	tuv = vec2(0.0); alb = vec3(0.0); flw = vec3(0.0); l_shade = vec3(0.0); l_sun = vec3(0.0); l_glow = vec3(0.0);
	vec3 root = vec3(0.0), gnrm = vec3(0.0, 1.0, 0.0);
	if (keep > 0.5) {
		vec2 fc = bxz / land_cell, i0 = floor(fc), ff = fc - i0;
		float h00 = h_at(i0), h10 = h_at(i0 + vec2(1.0, 0.0)), h01 = h_at(i0 + vec2(0.0, 1.0)), h11 = h_at(i0 + vec2(1.0, 1.0));
		float hy = mix(mix(h00, h10, ff.x), mix(h01, h11, ff.x), ff.y);
		vec3 gn = normalize(vec3(-((h10 - h00) * (1.0 - ff.y) + (h11 - h01) * ff.y) / land_cell, 1.0, -((h01 - h00) * (1.0 - ff.x) + (h11 - h10) * ff.x) / land_cell));
		vec3 g_base = vec3(bxz.x, hy, bxz.y);
		// in view or not is decided on the screen, at the tuft's own height
		vec3 rp = g_base - view_mid;
		float sx = dot(rp, cam_r), sy = dot(rp, cam_u);
		if (abs(sx) <= view_half.x && sy <= view_half.y && sy >= -view_half.y - tuft.y * 1.2) {
			float midp = smoothstep(0.52, 0.72, fn(bxz * 0.11 + 31.0));      // patches of mid-height grass among the short lawn
			float tall = max(step(0.5, gs.g) * step(r4, 0.5), step(r4, midp * 0.75));
			float fl = step(0.5, gs.b) * step(r4, 0.2) * (1.0 - tall);
			float vv = tall > 0.5 ? 2.0 : (fl > 0.5 ? 3.0 : floor(r4 * 1.999));
			card.y *= tuft_top[int(vv)];
			vec3 g_col = meadow(bxz, textureLod(splat_tex, bxz * WORLD_INV, 0.0)) * (0.95 + 0.1 * fn(bxz * 1.3));
			float fsel = fh(wc + 5.5);
			flw = fsel < 0.4 ? vec3(1.0) : (fsel < 0.6 ? vec3(1.0, 0.86, 0.36) : (fsel < 0.8 ? vec3(1.0, 0.62, 0.74) : vec3(0.76, 0.68, 1.0)));
			// wind: gust fronts cross the field and the tufts lean and brighten as one, by whole texels
			float gst = gust(bxz, wind_time);
			vec3 wv = vec3(0.86, 0.0, 0.5) * (gst * 0.15);
			wv = cam_r * (floor(dot(wv, cam_r) * ppm + 0.5) / ppm);
			g_col *= 1.0 + gst * 0.11;
			// the hero parts the grass and presses it down
			vec2 dp = bxz - hero.xz;
			float dl = length(dp);
			float bk = (1.0 - smoothstep(0.3, 1.35, dl)) * step(abs(hy - hero.y), 1.3);
			vec3 push = vec3(dp.x, 0.0, dp.y) / max(dl, 0.001) * bk * 0.32;
			// lit as the ground under it is, at its root: the same sums as day_light() and lamps(), taken apart so that the
			// colour of each pixel (blade or petal) only has to be multiplied in
			root = g_base + gn * 0.12;
			gnrm = gn;
			vec3 sky = mix(EARTH_COL, SKY_COL, 0.5 * gn.y + 0.5);
			vec3 glow = vec3(0.0);
			for (int i = 0; i < 4; i++) {
				float att = clamp(1.0 - distance(root, lamp_pos[i]) / max(lamp_rng[i], 0.01), 0.0, 1.0);
				glow += lamp_col[i] * floor(att * 6.0 + 0.5) / 6.0;
			}
			l_glow = srgb(glow * 0.36);
			l_shade = finish(sky, root);
			l_sun = finish(SUN_COL * ramp8(dot(gn, sun_dir) * 0.5 + 0.5) + sky, root) - l_shade;
			alb = g_col * (1.0 + 0.1 * smoothstep(0.58, 0.8, fn(bxz * 0.8 + 11.0)));
			// the tuft's foot sits on the texel grid, so its picture keeps its shape as the view moves
			vec2 sp = vec2(dot(g_base, cam_r), dot(g_base, cam_u)) * ppm;
			vec3 foot = g_base + cam_r * ((floor(sp.x - snap_off.x + 0.5) + snap_off.x - sp.x) / ppm) + cam_u * ((floor(sp.y - snap_off.y + 0.5) + snap_off.y - sp.y) / ppm);
			vec3 g_pos = foot + cam_r * (card.x * tuft.x) + cam_u * (card.y * tuft.y * (1.0 - bk * 0.35)) + (wv + push) * card.y;
			// the card tips back toward the ground behind it (the outline pass draws a line at every step in depth, and grass
			// has none). Measured up the screen from the true root, not the snapped foot, so nearer tufts still come first
			g_pos += cam_f * (lean * dot(g_pos - g_base, cam_u));
			tuv = vec2((card.x + 0.5 + vv) * 0.25, 1.0 - card.y);
			POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(g_pos, 1.0));
		}
	}
	// the renderer looks up the sun's shadow where VERTEX is: the root, the same for the whole tuft
	VERTEX = (VIEW_MATRIX * vec4(root, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(gnrm, 0.0)).xyz;
}

void fragment() {
	vec4 t = texture(tuft_tex, tuv);
	if (t.a < 0.5) discard;
	base = srgb(t.a > 0.8 ? alb * mix(t.r, 0.92, ref_k) : flw * t.rgb);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = base * l_glow;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		SPECULAR_LIGHT += base * (l_shade + l_sun * step(0.5, ATTENUATION));
	}
}
