shader_type spatial;
render_mode cull_disabled;
// A fish of the school round the wreck (core/sea_floor.gd): it goes its round, tail beating,
// in the haze like everything else down there. Custom data: where on the round it started,
// how wide the round is, how high, and how fast.

#include "res://core/screen_color.gdshaderinc"

varying float back;
varying float kind;

void vertex() {
	back = VERTEX.y;
	kind = step(0.55, INSTANCE_CUSTOM.w);
	float wide = mix(4.0, 9.5, INSTANCE_CUSTOM.y);
	float pace = mix(0.7, 1.3, INSTANCE_CUSTOM.w);
	// They keep together, on a third of the round.
	float at = INSTANCE_CUSTOM.x * 1.7 - TIME * pace * 0.09 + sin(TIME * 0.21 + INSTANCE_CUSTOM.z * 9.0) * 0.12;
	VERTEX.x += sin(TIME * 9.0 * pace + VERTEX.z * 14.0 + INSTANCE_CUSTOM.x * 40.0) * 0.022 * smoothstep(-0.08, 0.18, VERTEX.z);
	// Along the round, -Z ahead.
	mat2 turn = mat2(vec2(cos(at), sin(at)), vec2(-sin(at), cos(at)));
	VERTEX.xz = turn * (VERTEX.xz + vec2(wide, 0.0));
	NORMAL.xz = turn * NORMAL.xz;
	VERTEX.y += INSTANCE_CUSTOM.z * 3.2 + sin(TIME * 0.4 + INSTANCE_CUSTOM.x * 20.0) * 0.25;
}

void fragment() {
	// Dark-backed and silver below, or yellow with a blue back.
	vec3 color = mix(vec3(0.62, 0.68, 0.66), vec3(0.85, 0.6, 0.12), kind);
	color = mix(color, mix(vec3(0.12, 0.2, 0.24), vec3(0.06, 0.2, 0.5), kind), smoothstep(0.008, 0.035, back));
	ALBEDO = to_screen(color);
	ROUGHNESS = 0.35;
	SPECULAR = 0.7;
}
