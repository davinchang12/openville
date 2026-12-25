shader_type spatial;
// The land: sand with ripples and footprints, grass that is never one green, bare earth and
// rock. What it is made of at a place is in the color core/world_gen.gd gives the mesh
// (sand is pale and yellow, grass green, rock neither). Two texture reads a pixel; a steep
// face takes its grain from the side.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wet.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;  // r fine, g wide, b cracks
#ifdef HIGH
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform float sea = 0.0;  // how high the sea stands (m)

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

vec2 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

void fragment() {
	vec3 n = normalize(facing);
	bool steep = n.y < 0.55;
	vec2 at = steep ? vec2(world.x + world.z, world.y) : world.xz;
	float away = distance(world, CAMERA_POSITION_WORLD);
	float fine = texture(grain, at * 0.9).r - 0.5;
	vec3 marks = texture(grain, at * 0.037).rgb;
	float wide = marks.g - 0.5;
	vec3 color = COLOR.rgb;
	float green = clamp((color.g - max(color.r, color.b)) * 14.0, 0.0, 1.0);
	float sand = clamp((color.r - color.b) * 3.4 - 0.55, 0.0, 1.0) * smoothstep(0.22, 0.4, color.g) * (1.0 - green);
	float close = 1.0 - smoothstep(25.0, 70.0, away);

	// Grass: dry and lush patches, and close by the tufts of it.
	vec3 grass = color * mix(vec3(0.76, 0.86, 0.76), vec3(1.24, 1.06, 0.9), smoothstep(-0.26, 0.28, wide));
	grass *= 1.0 + fine * (0.2 + 0.7 * close);
	// Sand: ripples the wind made, which bend with the wide marks, and prints of feet.
	float ripple = sin((at.x * 0.8 + at.y * 1.7) * 5.2 + wide * 26.0) * 0.5 + 0.5;
	vec3 dune = color * (1.0 + wide * 0.2 + fine * 0.16 + (ripple - 0.5) * 0.09 * close);
	float prints = 0.0;
	if (sand > 0.5 && close > 0.01) {
		vec2 cell = floor(at / 0.62);
		vec2 luck = dice(cell);
		vec2 off = at - (cell + 0.5 + (luck - 0.5) * 0.5) * 0.62;
		float turn = dice(floor(at / 7.0)).x * 6.28;
		off = vec2(off.x * cos(turn) + off.y * sin(turn), off.y * cos(turn) - off.x * sin(turn));
		float foot = length(off / vec2(0.06, 0.13));
		// (Only where people have gone: in lanes.)
		prints = (1.0 - smoothstep(0.6, 1.1, foot)) * step(0.45, luck.x) * smoothstep(0.02, 0.14, wide) * close;
	}
	dune *= 1.0 - prints * 0.22;
	// Rock and earth: cracks and layers.
	vec3 rock = color * (1.0 + wide * 0.4 + fine * (0.08 + 0.32 * close)) * (1.0 - smoothstep(0.8, 1.0, marks.b) * 0.3);
	if (steep) {
		rock *= 0.94 + 0.08 * sin(world.y * 0.8 + wide * 9.0);
	}
	color = mix(mix(rock, dune, sand), grass, green);
	// Wet where the waves come up, a darker band above the water.
	float damp = 1.0 - smoothstep(0.12, 0.62, world.y - sea + wide * 0.35);
	color *= mix(1.0, 0.6, damp * max(sand, 0.5)) * (1.0 - city_wet * 0.25);
	// Rain stands where the ground is level and holds it: on earth sooner than on grass, not on sand.
	float pool = smoothstep(0.13, 0.2, -wide - green * 0.05) * smoothstep(0.985, 0.998, n.y) * (1.0 - sand) * smoothstep(0.3, 0.8, city_wet);
	color *= 1.0 - pool * 0.5;
	ALBEDO = to_screen(color);
	ROUGHNESS = mix(mix(0.95, 0.38, max(damp * sand, city_wet * 0.4)), 0.06, pool);
	SPECULAR = mix(0.25, 0.5, max(damp, pool));
#ifdef HIGH
	vec2 bump = (texture(relief, at * 0.9).xy - 0.5) * 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz);
#endif
}
