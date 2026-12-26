shader_type spatial;
// The city from afar (core/city_far.gd): walls with their windows drawn on them, as
// facade.gdshaderinc has them. CUSTOM0.x is a code: which block of the city a point stands
// on, how its windows look, and its own dice. A block that is built in full just now
// (near_blocks) is folded away; while it comes or goes this is a little drawn in, behind it.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/facade.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#include "res://core/sunlight.gdshaderinc"

global uniform float city_night;
uniform sampler2D near_blocks : filter_nearest, repeat_disable, hint_default_black;

varying flat float style;
varying flat float own;
varying vec3 world;

void vertex() {
	float code = floor(CUSTOM0.x + 0.5);
	own = mod(code, 64.0);
	style = mod(floor(code / 64.0), 16.0);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	int block = int(floor(code / 1024.0));
	float away = texelFetch(near_blocks, ivec2(block % 32, block / 32), 0).r;
	if (away > 0.75) {
		VERTEX = vec3(0.0, -50.0, 0.0);
	} else if (away > 0.25) {
		VERTEX -= NORMAL * 0.2;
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

// What else a row of shops has, of which the walls of a tower know nothing: at street level a
// front of glass under a canopy, above it bands round the house or shutters by its windows.
// How much of it is glass goes into `glass`.
void street_front(vec2 uv, vec2 blur, vec3 wall, inout vec3 color, inout vec3 shine, inout float glass) {
	vec4 luck = facade_dice(vec3(own, 5.0, 2.0));
	vec3 trim = luck.x < 0.3 ? vec3(0.012, 0.11, 0.09) : (luck.x < 0.55 ? vec3(0.62, 0.17, 0.09) : (luck.x < 0.8 ? vec3(0.76, 0.70, 0.60) : vec3(0.02, 0.06, 0.18)));
	vec2 at = vec2(fract(uv.x), uv.y);
	vec2 across = vec2(-1.0, 2.0);  // (all the way along)
	if (uv.y < 1.0 && world.y < 4.4) {
		vec4 shop = facade_dice(vec3(floor(uv.x), own, 23.0));
		float pane = facade_pane(at, vec2(0.07, 0.13), vec2(0.93, 0.68), blur);
		vec3 behind = mix(vec3(0.05, 0.08, 0.10), vec3(0.30, 0.26, 0.20), 0.6 * shop.x) * (0.7 + 0.5 * at.y);
		behind = mix(behind, trim, facade_pane(at, vec2(0.60, 0.0), vec2(0.90, 0.62), blur) * step(0.72, shop.y));
		color = mix(wall * mix(0.5, 0.9, smoothstep(0.10, 0.14, uv.y)), behind, pane);
		color *= 1.0 - 0.35 * facade_pane(at, vec2(across.x, 0.62), vec2(across.y, 0.76), blur);
		color = mix(color, vec3(0.74, 0.70, 0.64), facade_pane(at, vec2(across.x, 0.76), vec2(across.y, 0.82), blur));
		glass = pane * 0.7;
		shine = vec3(1.0, 0.56, 0.26) * pane * (0.25 + 0.5 * shop.z) * city_night;
		return;
	}
	at.y = fract(uv.y);
	if (luck.y < 0.55) {
		color = mix(color, trim, 0.85 * facade_pane(at, vec2(across.x, 0.93), vec2(across.y, 0.99), blur));
		color = mix(color, wall * 1.2, facade_pane(at, vec2(0.20, 0.20), vec2(0.80, 0.25), blur));
	} else {
		color = mix(color, trim, facade_pane(at, vec2(0.10, 0.24), vec2(0.23, 0.78), blur) + facade_pane(at, vec2(0.77, 0.24), vec2(0.90, 0.78), blur));
	}
}

void fragment() {
	vec3 color = COLOR.rgb;
	vec3 shine;
	float rim = max(UV.x, UV.y);
	float blur = max(fwidth(world.x), fwidth(world.z));
	bool flat_roof = style > 6.5 && style < 7.5;
	float glass = facade_look(UV, fwidth(UV), flat_roof ? 0.0 : style, own, city_night, color, shine);
	if (flat_roof) {
		color = roof(color, rim, world.xz, blur);
	} else if (UV.x > 999.0) {
		street_front(UV, max(fwidth(UV), vec2(0.0001)), COLOR.rgb, color, shine, glass);
	}
	ALBEDO = to_screen(color * (1.0 - glass * city_night * 0.5));
	ROUGHNESS = mix(0.85, 0.12, glass);
	METALLIC = glass * 0.4;
	SPECULAR = mix(0.35, 0.8, glass);
	EMISSION = to_screen(shine);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun_on(world, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), world.y, FRAGCOORD.xy), SPECULAR);
#endif
}
