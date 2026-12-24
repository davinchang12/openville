shader_type spatial;
// The city from afar (core/city_far.gd): walls with their windows drawn on them, as
// facade.gdshaderinc has them. CUSTOM0.x is a code: which block of the city a point stands
// on, how its windows look, and its own dice. A block that is built in full just now
// (near_blocks) is folded away.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/facade.gdshaderinc"

global uniform float city_night;
uniform sampler2D near_blocks : filter_nearest, repeat_disable, hint_default_black;

varying flat float style;
varying flat float own;

void vertex() {
	float code = floor(CUSTOM0.x + 0.5);
	own = mod(code, 64.0);
	style = mod(floor(code / 64.0), 8.0);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	int block = int(floor(code / 512.0));
	if (texelFetch(near_blocks, ivec2(block % 32, block / 32), 0).r > 0.5) {
		VERTEX = vec3(0.0, -50.0, 0.0);
	}
}

void fragment() {
	vec3 color = COLOR.rgb;
	vec3 shine;
	float glass = facade_look(UV, fwidth(UV), style, own, city_night, color, shine);
	ALBEDO = to_screen(color * (1.0 - glass * city_night * 0.5));
	ROUGHNESS = mix(0.85, 0.12, glass);
	METALLIC = glass * 0.4;
	SPECULAR = mix(0.35, 0.8, glass);
	EMISSION = to_screen(shine);
}
