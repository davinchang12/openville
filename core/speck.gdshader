shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// A speck adrift in the water, one of those round the camera (core/diving.gd). They stay
// where they are in the world and the box they are in goes with the camera: whoever leaves it
// on one side comes in on the other.

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 home = INV_VIEW_MATRIX[3].xyz;
	vec3 place = at + vec3(sin(TIME * 0.3 + at.x), TIME * 0.05, cos(TIME * 0.23 + at.z)) * 0.2 - 2.0 * home;
	place = mod(place + 6.0, 12.0) - 6.0;
	vec4 seen = VIEW_MATRIX * vec4(home + place, 1.0);
	seen.xy += VERTEX.xy;
	POSITION = PROJECTION_MATRIX * seen;
	VERTEX = (inverse(MODELVIEW_MATRIX) * seen).xyz;
}

void fragment() {
	float off = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.7, 0.9, 0.88);
	ALPHA = smoothstep(1.0, 0.2, off) * 0.4;
}
