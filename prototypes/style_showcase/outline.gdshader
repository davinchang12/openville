// Inverted-hull outline. Boxes grow along sign(VERTEX) so corners stay sharp;
// round shapes grow along their normals. Thickness is in world units.
shader_type spatial;
render_mode unshaded, cull_front;

uniform vec4 outline_color : source_color = vec4(0.07, 0.06, 0.09, 1.0);
uniform float thickness = 0.035;
uniform int shape = 0;

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 dir = shape == 0 ? sign(VERTEX) : NORMAL;
	VERTEX += dir * thickness / max(s, vec3(0.0001));
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
