shader_type spatial;
// A window someone lives behind: the sky mirrored in the glass, and behind it a hint of a
// room (a wall, a floor, a ceiling, curtains), worked out from where you look: no texture
// reads, no triangles. At night its lamp is on. In a mesh colored by vertex (BY_VERTEX)
// CUSTOM0 says how that lamp shines; elsewhere it goes by where the window is.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;

uniform vec4 tint : source_color = vec4(1.0);

varying vec3 place;
varying vec3 facing;
varying vec3 look;  // from the eye, in the thing's own axes
#ifdef BY_VERTEX
varying vec3 lamp;
#endif

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat3 axes = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	place = VERTEX * size;
	facing = NORMAL / size;
	look = place - (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * axes;
#ifdef BY_VERTEX
	lamp = glow_of(CUSTOM0.x);
#endif
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

vec4 dice(vec3 p) {
	vec4 q = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

void fragment() {
	vec3 color = to_light(tint.rgb) * COLOR.rgb;
	vec3 inside = vec3(0.0);
	vec3 n = normalize(facing);
	if (abs(n.y) < 0.6) {
		vec3 along = normalize(vec3(n.z, 0.0, -n.x));
		vec2 at = vec2(dot(place, along), place.y);
		vec3 d = vec3(dot(look, along), look.y, max(-dot(look, n), 0.001));
		vec3 room = vec3(3.6, 3.2, 3.4);
		vec2 cell = floor(at / room.xy);
		vec4 luck = dice(vec3(cell, floor(dot(place, n) * 0.5)));
		vec2 from = at - cell * room.xy;
		vec3 reach = vec3((d.x > 0.0 ? room.x - from.x : -from.x) / (abs(d.x) < 0.001 ? 0.001 : d.x),
			(d.y > 0.0 ? room.y - from.y : -from.y) / (abs(d.y) < 0.001 ? 0.001 : d.y), room.z / d.z);
		float hit = min(reach.x, min(reach.y, reach.z));
		vec3 spot = vec3(from, 0.0) + d * hit;
		// Walls in some pale paint, a wooden floor, a white ceiling.
		vec3 wall = mix(vec3(0.62, 0.55, 0.45), vec3(0.42, 0.5, 0.52), luck.y);
		vec3 seen = wall;
		if (hit == reach.y) {
			seen = d.y > 0.0 ? vec3(0.75) : vec3(0.25, 0.17, 0.11);
		} else if (hit == reach.x) {
			seen = wall * 0.75;
		} else if (spot.y < 0.9 + luck.z && abs(spot.x - room.x * luck.w) < 0.75) {
			seen = wall * vec3(0.35, 0.3, 0.28);  // a cupboard against the back wall
		}
		// The lamp hangs in the middle: brightest round it, dim in the corners.
		vec3 off = spot - vec3(room.x * 0.5, room.y - 0.4, room.z * 0.5);
		seen *= 1.7 / (1.0 + dot(off, off) * 0.3);
		float edge = 0.35 + luck.w * 0.6;
		bool curtain = cell.y > 0.0 && luck.z > 0.45 && (from.x < edge || from.x > room.x - edge);
		if (curtain) {
			seen = mix(vec3(0.75, 0.7, 0.6), vec3(0.6, 0.35, 0.28), luck.x) * (0.8 + 0.2 * sin(from.x * 40.0));
		}
#ifdef BY_VERTEX
		vec3 bulb = lamp * (0.7 + luck.x * 0.6);
#else
		vec3 bulb = mix(vec3(1.0, 0.62, 0.3), vec3(1.0, 0.87, 0.68), luck.y) * (0.2 + luck.x * 0.8);
#endif
		inside = seen * (0.2 * (1.0 - city_night) + 0.004 + bulb * city_night * (curtain ? 1.3 : 2.6));
	}
	ALBEDO = to_screen(color * 0.35);
	METALLIC = 0.35;
	SPECULAR = 0.9;
	ROUGHNESS = 0.05;
	EMISSION = to_screen(inside);
}
