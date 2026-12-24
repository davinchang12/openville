shader_type spatial;
render_mode cull_disabled;
// One fish of a shoal that goes about (core/sea_life.gd). Each has its place in the shoal
// (custom data: across, up, along, and what sets it apart); whoever swims into it, they
// part before them and close again behind.

#include "res://core/screen_color.gdshaderinc"

uniform vec3 ahead = vec3(0.0, 0.0, -1.0);
uniform vec3 diver = vec3(0.0, -1000.0, 0.0);
uniform vec3 room = vec3(5.0, 2.0, 7.0);  // m the shoal takes
uniform float size = 1.0;
uniform float haste = 0.0;  // 0 at its ease, 1 in flight
uniform float beat = 0.0;   // how often the tails have gone so far
uniform vec3 back : source_color = vec3(0.1, 0.2, 0.3);
uniform vec3 side : source_color = vec3(0.7, 0.75, 0.72);
uniform vec3 stripe : source_color = vec3(0.7, 0.75, 0.72);

varying vec3 at;

void vertex() {
	at = VERTEX;
	vec3 home = MODEL_MATRIX[3].xyz;
	float own = INSTANCE_CUSTOM.w;
	vec3 slot = (INSTANCE_CUSTOM.xyz - 0.5) * room * mix(1.0, 0.75, haste);
	slot += vec3(sin(TIME * 0.5 + own * 40.0), sin(TIME * 0.7 + own * 23.0) * 0.5, cos(TIME * 0.43 + own * 31.0)) * 0.3;
	vec3 flat_side = normalize(cross(ahead, vec3(0.0, 1.0, 0.0)));
	vec3 place = flat_side * slot.x + vec3(0.0, slot.y, 0.0) + ahead * slot.z;
	vec3 off = home + place - diver;
	float push = smoothstep(4.2, 0.6, length(off));
	off = normalize(off + vec3(0.001));
	place += off * push * 3.2;
	vec3 way = normalize(ahead + off * push * 1.6 + vec3(0.0, sin(TIME * 0.6 + own * 17.0) * 0.12, 0.0));
	vec3 right = normalize(cross(way, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(right, way);
	vec3 body = VERTEX;
	body.x += sin(beat * (0.8 + own * 0.4) - VERTEX.z * 14.0 + own * 40.0) * 0.024 * smoothstep(-0.08, 0.18, VERTEX.z);
	mat3 turn = mat3(right, up, -way);
	VERTEX = turn * body * size * (0.8 + own * 0.6) + place;
	NORMAL = turn * NORMAL;
}

void fragment() {
	vec3 color = mix(to_light(side), to_light(back), smoothstep(0.004, 0.034, at.y));
	color = mix(color, to_light(stripe), smoothstep(0.010, 0.004, abs(at.y - 0.004)) * smoothstep(0.13, 0.09, abs(at.z)));
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.3;
	SPECULAR = 0.7;
}
