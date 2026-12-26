// The room behind a window, worked out from where you look: no texture reads, no triangles.
// `place`, `n` and `look` (from the eye) in the thing's own axes; `lamp`: what hangs in the
// middle of the room shines with, on by `night` (0 to 1). Over a shop people live, who go to bed.

#ifndef THE_HOUR
#define THE_HOUR
global uniform float city_late;  // 0 through the evening, 1 in the small hours, when nearly everyone sleeps (core/day_night.gd)
#endif

vec4 room_dice(vec3 p) {
	vec4 q = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

vec3 room_behind(vec3 place, vec3 n, vec3 look, vec3 lamp, float night) {
	if (abs(n.y) > 0.6) {
		return vec3(0.0);
	}
	vec3 along = normalize(vec3(n.z, 0.0, -n.x));
	vec2 at = vec2(dot(place, along), place.y);
	vec3 d = vec3(dot(look, along), look.y, max(-dot(look, n), 0.001));
	vec3 room = vec3(3.6, 3.2, 3.4);
	vec2 cell = floor(at / room.xy);
	vec4 luck = room_dice(vec3(cell, floor(dot(place, n) * 0.5)));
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
	vec3 bulb = lamp * (0.7 + luck.x * 0.6);
	if (cell.y > 0.0) {
		bulb *= step(fract(luck.x * 7.0 + luck.y * 3.0), 0.8 - 0.65 * city_late);
	}
	return seen * (0.2 * (1.0 - night) + 0.004 + bulb * night * (curtain ? 1.3 : 2.6));
}
