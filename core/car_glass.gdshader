shader_type spatial;
render_mode depth_draw_never, cull_back;
// The windows of a vehicle seen from close by: dark enough to read as glass, clear enough to
// see who is in there, and the sky on them, most where you look along them.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"

void fragment() {
	vec3 way = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	float sky = 0.1 + 0.8 * edge;
	ALPHA = 0.42 + 0.55 * edge;
	ALBEDO = to_screen(vec3(0.004, 0.007, 0.01));
	EMISSION = to_screen(mirrored(way, 0.0) * sky);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
}
