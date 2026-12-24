shader_type spatial;
render_mode unshaded, depth_draw_never;
// Fuel on asphalt: a dark wet patch with an uneven edge and a little colour on it.

#include "res://core/screen_color.gdshaderinc"

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float round_it = atan(p.y, p.x);
	float edge = 0.78 + 0.12 * sin(round_it * 3.0 + place.x) + 0.08 * sin(round_it * 5.0 + place.y * 2.0);
	float d = length(p);
	vec3 sheen = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + d * 9.0 + place.x);
	ALBEDO = to_screen(mix(vec3(0.008), sheen * 0.05, smoothstep(0.35, 0.7, d)));
	ALPHA = 0.72 * smoothstep(edge, edge - 0.16, d);
}
