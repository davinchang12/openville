shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The water a boat leaves behind it (core/wakes.gd): a strip along where it went, wider and
// thinner the older it is, churned white down the middle and with a crest along either edge.
// It rides the swell with the sea.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/swell.gdshaderinc"

const int POINTS = 24;

uniform vec4 trail[24];  // where it was (x, z), how long ago (s), how much water it threw (0 to 1)
uniform float beam = 1.0;  // half as wide as the hull (m)
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec2 at;
varying float across;
varying float age;
varying float much;

void vertex() {
	int i = int(VERTEX.z + 0.5);
	vec4 here = trail[i];
	vec2 along = trail[max(i - 1, 0)].xy - trail[min(i + 1, POINTS - 1)].xy;
	along = length(along) > 0.01 ? normalize(along) : vec2(0.0, -1.0);
	across = VERTEX.x;
	age = here.z;
	much = here.w;
	float wide = beam * (0.75 + 0.35 * much) + age * mix(0.25, 0.95, much);
	at = here.xy + vec2(-along.y, along.x) * across * wide;
	float away = distance(vec3(at.x, 0.0, at.y), CAMERA_POSITION_WORLD);
	float lift = swell_at(at, deep_at(at), away).y;
	// Its edges stand up a little: the wave it pushed aside.
	lift += 0.05 + away * 0.0015 + 0.16 * much * exp(-age * 0.5) * smoothstep(0.55, 0.9, abs(across));
	VERTEX = vec3(at.x, 0.0, at.y) - MODEL_MATRIX[3].xyz;
	VERTEX.y = lift;
}

void fragment() {
	float grain = texture(waves, at * 0.21 + vec2(TIME * 0.03, 0.0)).x + texture(waves, at.yx * 0.067).y - 1.0;  // -0.5 to 0.5
	float side = abs(across);
	float churned = smoothstep(0.7, 0.0, side) * exp(-age * 0.4);
	float crest = smoothstep(0.16, 0.0, abs(side - 0.86)) * exp(-age * 0.55) * 0.55;
	// Torn into lace as it ages: the grain counts for more of what is left.
	float foam = (churned + crest) * much + grain * (0.9 + age * 0.12) - 0.16 - age * 0.02;
	ALPHA = clamp(smoothstep(0.0, 0.85, foam), 0.0, 1.0) * 0.8 * smoothstep(1.0, 0.94, side) * smoothstep(9.0, 5.0, age);
	ALBEDO = to_screen(vec3(0.78, 0.88, 0.9));
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
