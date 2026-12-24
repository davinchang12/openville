shader_type spatial;
render_mode cull_disabled;
// A big one that swims by (core/sea_life.gd): a ray and a turtle beat their wings, a whale
// shark its tail. Dark above, pale below, with spots or a net of plates on its back.

#include "res://core/screen_color.gdshaderinc"

uniform float beat = 0.0;
uniform float wings = 0.0;  // m up and down at a metre from the middle
uniform float tail = 0.0;   // m from side to side at the end
uniform float longest = 1.0;
uniform vec3 back : source_color = vec3(0.2, 0.25, 0.3);
uniform vec3 belly : source_color = vec3(0.85, 0.86, 0.82);
uniform vec3 marks : source_color = vec3(0.8, 0.82, 0.78);
uniform float marks_every = 0.2;  // m
uniform float marks_size = 0.0;   // 0 none, 1 touching

varying vec3 at;
varying float up;

void vertex() {
	at = VERTEX;
	up = NORMAL.y;
	float out_there = abs(VERTEX.x);
	VERTEX.y += sin(beat - out_there * 1.6 - VERTEX.z * 0.6) * wings * out_there * out_there;
	float behind = smoothstep(-0.2, 1.0, VERTEX.z / longest);
	VERTEX.x += sin(beat - VERTEX.z * 3.4 / longest) * tail * behind * behind;
}

void fragment() {
	vec3 color = mix(to_light(belly), to_light(back), smoothstep(-0.25, 0.25, up));
	vec2 cell = at.xz / marks_every;
	cell.x += step(1.0, mod(cell.y, 2.0)) * 0.5;
	float spot = smoothstep(marks_size * 0.5, marks_size * 0.32, length(fract(cell) - 0.5));
	color = mix(color, to_light(marks), spot * smoothstep(0.15, 0.4, up) * step(0.01, marks_size));
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
}
