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
varying vec3 world;

void vertex() {
	float code = floor(CUSTOM0.x + 0.5);
	own = mod(code, 64.0);
	style = mod(floor(code / 64.0), 8.0);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	int block = int(floor(code / 512.0));
	if (texelFetch(near_blocks, ivec2(block % 32, block / 32), 0).r > 0.5) {
		VERTEX = vec3(0.0, -50.0, 0.0);
	}
}

// A flat roof, `rim` m in from its edge: a parapet, stains, and here and there the machines
// that stand on roofs, each with its shade beside it.
vec3 roof(vec3 color, float rim, vec2 at, float blur) {
	vec4 stain = facade_dice(vec3(floor(at / 3.1), own));
	color *= 0.86 + 0.2 * stain.x;
	color *= 1.0 - 0.4 * smoothstep(1.3, 0.5, rim) * smoothstep(0.35 - blur, 0.45 + blur, rim);
	color = mix(vec3(0.62, 0.59, 0.54), color, smoothstep(0.4 - blur, 0.4 + blur, rim));
	vec2 cell = floor(at / 5.2);
	vec4 luck = facade_dice(vec3(cell, own + 11.0));
	if (luck.x > 0.5 && rim > 1.4) {
		vec2 off = at - (cell + 0.3 + luck.yz * 0.4) * 5.2;
		vec2 reach = vec2(0.6 + luck.w, 0.5 + luck.y * 0.9);
		float shade = facade_pane(off - vec2(0.45, 0.4), -reach, reach, vec2(blur));
		float body = facade_pane(off, -reach, reach, vec2(blur));
		color *= 1.0 - 0.5 * shade * (1.0 - body);
		vec3 stuff = luck.z > 0.72 ? vec3(0.03, 0.06, 0.12) : vec3(0.5, 0.52, 0.53) * (0.7 + 0.6 * luck.w);
		float grille = 0.82 + 0.18 * step(0.5, fract(off.x * 3.0)) * clamp(1.0 - blur * 3.0, 0.0, 1.0);
		color = mix(color, stuff * grille, body);
	}
	return color;
}

void fragment() {
	vec3 color = COLOR.rgb;
	vec3 shine;
	float rim = max(UV.x, UV.y);
	float blur = max(fwidth(world.x), fwidth(world.z));
	float glass = facade_look(UV, fwidth(UV), style > 6.5 ? 0.0 : style, own, city_night, color, shine);
	if (style > 6.5) {
		color = roof(color, rim, world.xz, blur);
	}
	ALBEDO = to_screen(color * (1.0 - glass * city_night * 0.5));
	ROUGHNESS = mix(0.85, 0.12, glass);
	METALLIC = glass * 0.4;
	SPECULAR = mix(0.35, 0.8, glass);
	EMISSION = to_screen(shine);
}
