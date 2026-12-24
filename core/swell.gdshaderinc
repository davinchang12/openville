// The swell as core/swell.gd has it: the same waves, the same clock. Whoever draws something
// that rides on it (the sea itself, a wake) sets `swell` from Swell.table() and the map of depths
// (core/water.gd does it for all of them).

global uniform vec2 sea_now;  // the clock (s), how high the sea goes

uniform vec4 swell[4];
uniform float swell_reach = 1.0;  // how much further than on a phone it is seen
uniform sampler2D depths : filter_linear_mipmap, repeat_disable, hint_default_white;  // r: square root of depth / depth_range
uniform float depth_range = 20.0;
uniform vec4 depth_area = vec4(0.0);  // its corner (m), and 1 / its size

float deep_at(vec2 at) {
	float root = textureLod(depths, (at - depth_area.xy) * depth_area.zw, 0.0).r;
	return root * root * depth_range;
}

// How far the sea stands over its level at a spot (y) and its slope there (x, z). Seen from
// `away` m the short waves go first: the net they are drawn on is too wide for them.
vec3 swell_at(vec2 at, float water, float away) {
	float much = sea_now.y * smoothstep(1.0, 9.0, water);
	vec3 lift = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		float number = length(swell[i].xy);
		float phase = dot(at, swell[i].xy) - sea_now.x * swell[i].z;
		float high = swell[i].w * (1.0 - smoothstep(12.0, 30.0, away * number / swell_reach));
		lift += vec3(cos(phase) * swell[i].x, sin(phase), cos(phase) * swell[i].y) * high;
	}
	return lift * much;
}
