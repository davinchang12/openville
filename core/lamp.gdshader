shader_type spatial;
// What shines: a lamp, a sign, neon. Its color by day is its mesh's, what it shines with is
// in CUSTOM0: a little by day, bright at night.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;

varying vec3 lamp;

void vertex() {
	lamp = glow_of(CUSTOM0.x);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

void fragment() {
	ALBEDO = to_screen(COLOR.rgb);
	EMISSION = to_screen(lamp * (0.3 + city_night * 3.0));
	ROUGHNESS = 0.5;
}
