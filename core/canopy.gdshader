shader_type spatial;
render_mode cull_disabled;
// The cloth of a parachute (core/canopy.gd): nine cells side by side that the air blows up,
// and light comes through. It streams out narrow and fills; the toggles pull its back edge
// down on their side; held down too long it folds and drops back; and it flutters.

#include "res://core/screen_color.gdshaderinc"

uniform float filled = 1.0;
uniform float pull_left = 0.0;
uniform float pull_right = 0.0;
uniform float folded = 0.0;

varying float side;

void vertex() {
	// UV: across (-1 to 1) and from the front edge (0) to the back (1). UV2.x: how far it
	// goes with the cloth (a line's lower end does not), UV2.y: 1 on a line.
	float goes = UV2.x;
	float across = UV.x;
	float back = UV.y;
	float pull = mix(pull_left, pull_right, smoothstep(-0.35, 0.35, across));
	vec3 at = VERTEX;
	at.y -= goes * pull * pow(back, 2.5) * 0.85;
	at.z -= goes * pull * pow(back, 2.5) * 0.2;
	at.x *= mix(1.0, mix(0.13, 1.0, filled) - 0.35 * folded, goes);
	at.y += goes * (1.0 - filled) * (0.4 - abs(across) * 0.9 + back * 1.1);
	at.y -= goes * folded * abs(across) * 1.3;
	float loose = 0.012 + (1.0 - filled) * 0.16 + folded * 0.12;
	at.y += goes * loose * sin(TIME * 17.0 + across * 21.0 + back * 6.0) * (0.3 + back);
	VERTEX = at;
	side = UV2.y;
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

void fragment() {
	ALBEDO = to_screen(COLOR.rgb);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = COLOR.rgb * 0.75 * (1.0 - side);
}
