shader_type spatial;
// The lamps of the city's traffic lights: all of them one material, whichever is on. A
// lamp's color is its mesh's; which it is (0 to 2 red, yellow and green along z, 3 to 5
// along x) is in CUSTOM0.x, and `lit` says which are on now (core/traffic.gd).

#include "res://core/screen_color.gdshaderinc"

uniform float lit[6];

varying vec3 lamp;

void vertex() {
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	lamp = COLOR.rgb * lit[int(CUSTOM0.x + 0.5)];
}

void fragment() {
	ALBEDO = to_screen(COLOR.rgb * 0.25);
	EMISSION = to_screen(lamp * 3.0);
	ROUGHNESS = 0.4;
}
