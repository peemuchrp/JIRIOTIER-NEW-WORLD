// The hero's shadow caster: the figure laid flat just above the ground, along the sun's rays. On the ground it throws the same
// shadow the figure would, but none on the figure itself - so the hair and the arms do not blot the body with hard patches.
shader_type spatial;
render_mode unshaded;
uniform vec3 sun_dir = vec3(0.626, 0.742, -0.24);      // towards the sun
uniform float ground_y = 0.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w -= sun_dir * (max(w.y - ground_y - 0.10, 0.0) / max(sun_dir.y, 0.05));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.0);
}
