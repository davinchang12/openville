shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, world_vertex_coords;
// Rain, the splashes it makes, leaves in the wind and steam off a wet street, round the camera
// (core/in_the_air.gd). What is not there just now is a quad with no size: nothing to draw.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/after_dark.gdshaderinc"
#include "res://core/wind.gdshaderinc"

global uniform vec3 sky_low;
global uniform float city_night;

uniform vec3 box = vec3(24.0, 16.0, 24.0);
uniform vec4 much = vec4(0.0);  // rain; and of splashes, leaves and steam how many there may be
uniform vec3 fallen;  // how far the rain has come (m, within the box)
uniform vec3 rush = vec3(0.0, -10.0, 0.0);  // how it goes past the eye (m/s)
uniform float branches = 0.0;
uniform float ground = 0.0;  // how high it is (m)
uniform float dry = 0.0;  // no rain nearer than this (m)

uniform vec4 beam_at[3];  // the headlamps nearest you: where they are, and how strong (0: none)
uniform vec3 beam_to[3];  // and which way they look

varying flat float kind;
varying flat float own;
varying vec3 shade;
varying float thin;

vec2 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Round the eye, whichever box of them that is.
vec3 near_you(vec3 at, vec3 eye, vec3 size) {
	return eye + mod(at - eye + size * 0.5, size) - size * 0.5;
}

// What the headlamps nearest you throw on a drop there. (It shines most against the light.)
vec3 beams_on(vec3 at, vec3 eye) {
	float lit = 0.0;
	for (int k = 0; k < 3; k++) {
		vec3 off = at - beam_at[k].xyz;
		float along = dot(off, beam_to[k]);
		float aside = length(off - beam_to[k] * along);
		float against = 0.6 + 1.4 * max(dot(normalize(eye - at), beam_to[k]), 0.0);
		lit += beam_at[k].w * step(0.3, along) * smoothstep(0.7 + along * 0.42, 0.0, aside) * against / (1.0 + along * along * 0.012);
	}
	return vec3(1.0, 0.92, 0.76) * lit;
}

void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	own = UV2.x;
	kind = floor(UV2.y + 0.5);
	thin = 0.0;
	vec3 at = eye;
	vec3 corner = vec3(0.0);
	float lamps_reach = 0.0;
	if (kind < 0.5) {
		// (Finer and shorter in a drizzle.)
		at = near_you(VERTEX + fallen, eye, box) + vec3(0.0, 2.0, 0.0);
		float away = distance(at, eye);
		if (own < much.x && away > max(dry, 0.7)) {
			vec3 along = normalize(rush);
			vec3 across = normalize(cross(along, at - eye));
			float long = clamp(length(rush) * 0.042, 0.25, 1.3) * mix(0.55, 1.0, much.x);
			corner = along * (UV.y - 0.5) * long + across * UV.x * (0.005 + away * 0.0008);
			thin = smoothstep(12.5, 7.0, away) * smoothstep(0.7, 2.0, away) * mix(0.5, 1.0, much.x);
			lamps_reach = smoothstep(8.0, 4.0, at.y - ground);
		}
	} else if (kind < 1.5) {
		float beat = TIME * 2.8 + own * 37.0;
		at.xz = near_you(vec3(VERTEX.x, 0.0, VERTEX.z) + vec3(dice(vec2(floor(beat), own * 91.0)) * 20.0, 0.0).xzy, eye, vec3(20.0)).xz;
		at.y = ground + 0.02;
		float since = fract(beat);
		float away = distance(at, eye);
		if (own < much.x * much.y && away > dry) {
			corner = vec3(UV.x, 0.0, UV.y * 2.0 - 1.0) * (0.03 + 0.1 * since);
			// (On a dark street a ring as bright as by day would be all one sees.)
			thin = (1.0 - since) * smoothstep(10.0, 6.0, away) * mix(1.0, 0.5, city_night);
			lamps_reach = 1.0;
		}
	} else if (kind < 2.5) {
		// A leaf hops along the street as the gusts take it.
		at = near_you(VERTEX + vec3(wind_now.z, 0.0, wind_now.w), eye, box);
		float beat = TIME * (1.3 + own) + own * 40.0;
		float gust = gust_at(at.xz);
		at.y = ground + 0.04 + abs(sin(beat)) * abs(sin(beat * 0.37)) * 1.5 * gust;
		if (own < much.z) {
			float turn = beat * 3.1;
			vec3 one = vec3(cos(turn), 0.4 * sin(turn * 0.7), sin(turn));
			vec3 other = vec3(-sin(turn) * cos(turn * 0.6), sin(turn * 0.6), cos(turn) * cos(turn * 0.6));
			corner = (one * UV.x * 0.5 + other * (UV.y - 0.5)) * (own > 0.8 * much.z ? 0.24 : 0.1);
			thin = smoothstep(12.0, 9.0, distance(at, eye));
			lamps_reach = 1.0;
		}
	} else if (kind > 3.5) {
		// Fronds off the palms, flat on the ground: each stays where it lies.
		vec3 size = vec3(56.0, 1.0, 56.0);
		vec3 place = VERTEX / box * size;
		at = near_you(place, eye, size);
		at.y = ground + 0.05;
		vec2 luck = dice(floor((at.xz - place.xz) / size.xz + 0.5) + own * 57.0);
		if (luck.x < branches * 0.75) {
			float turn = luck.y * 6.283;
			vec2 along = vec2(cos(turn), sin(turn)) * (0.7 + luck.x);
			corner = vec3(along.x, 0.0, along.y) * (UV.y * 2.0 - 1.0) * 0.95 + vec3(-along.y, 0.0, along.x) * UV.x * 0.42;
			thin = smoothstep(27.0, 20.0, distance(at, eye));
			lamps_reach = 1.0;
		}
	} else {
		float beat = TIME * 0.11 + own * 5.0;
		at = near_you(VERTEX + vec3(dice(vec2(floor(beat), own * 17.0)) * box.x, 0.0).xzy, eye, box);
		float since = fract(beat);
		at.y = ground + 0.1 + since * 1.3;
		if (much.w > 0.01) {
			vec3 across = normalize(vec3(at.z - eye.z, 0.0, eye.x - at.x));
			corner = across * UV.x * (0.9 + since) + vec3(wind_now.x * since * 2.0, UV.y * (0.7 + since * 1.2), wind_now.y * since * 2.0);
			thin = sin(since * 3.1416) * much.w * smoothstep(1.5, 4.0, distance(at, eye)) * smoothstep(12.0, 9.0, distance(at, eye));
		}
	}
	shade = sky_low;
	if (city_night > 0.02 && lamps_reach > 0.0) {
		shade += lamps_about(at) * city_night * lamps_reach * 1.5;
	}
	if (kind < 1.5 && thin > 0.0) {
		shade += beams_on(at, eye) * 0.9;
	}
	VERTEX = at + corner;
}

void fragment() {
	vec3 color = shade;
	float there = thin;
	if (kind < 0.5) {
		color = color * 1.1 + 0.01;
		there *= (1.0 - abs(UV.x)) * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y) * 0.55;
	} else if (kind < 1.5) {
		// (A ring going out over the wet ground.)
		float off = abs(length(vec2(UV.x, UV.y * 2.0 - 1.0)) - 0.75);
		color = color * 1.2 + 0.01;
		there *= smoothstep(0.24, 0.0, off) * 0.55;
	} else if (kind < 2.5) {
		vec3 leaf = mix(vec3(0.16, 0.13, 0.03), vec3(0.09, 0.16, 0.03), step(0.4, fract(own * 13.7)));
		bool paper = own > 0.8 * much.z;
		color = (paper ? vec3(0.7, 0.68, 0.62) : leaf * 1.6) * (color + 0.02);
		vec2 p = vec2(UV.x, UV.y * 2.0 - 1.0);
		there *= paper ? 1.0 : smoothstep(1.0, 0.85, abs(p.x) * 1.6 + p.y * p.y);
	} else if (kind > 3.5) {
		// (A stem, and leaves aslant from it on both sides.)
		float off = abs(UV.x);
		float leaves = smoothstep(0.25, 0.4, abs(fract(UV.y * 13.0 - off * 2.5) - 0.5)) * step(off, sin(3.1416 * pow(UV.y, 0.7)));
		color = mix(vec3(0.1, 0.17, 0.045), vec3(0.2, 0.15, 0.06), fract(own * 7.3)) * 1.5 * (color + 0.02);
		there *= max(leaves, step(off, 0.06));
	} else {
		vec2 p = vec2(UV.x, UV.y * 2.0 - 1.0);
		color = color * 0.9 + 0.05;
		there *= pow(max(1.0 - dot(p, p), 0.0), 1.5) * 0.13;
	}
	ALBEDO = to_screen(color);
	ALPHA = there;
}
