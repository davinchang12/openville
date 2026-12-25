// The wind as core/wind.gd has it, for what gives way to it. Its gusts go over the land with the
// air: one passes a palm, the next palm, and the one after that.

global uniform vec4 wind_now;  // where it blows to (x, z), as long as it is hard; how far the air has gone (m)

// How much of the wind there is at a spot just now: 0.24 between two gusts, 1 in one.
float gust_at(vec2 at) {
	vec2 p = (at - wind_now.zw) * 0.0261799388;  // (once round in 240 m)
	float slow = sin(p.x * 3.0 + p.y * 2.0 + 1.3 * sin(p.y * 4.0 - p.x));
	return 0.62 + 0.28 * slow + 0.1 * sin(p.y * 9.0 - p.x * 7.0 + slow);
}

// How far a stem gives way (m, in the world) so many metres up it, rooted at a spot. Whatever
// hangs on it goes along.
vec3 bent(vec2 root, float high) {
	float by = dot(wind_now.xy, wind_now.xy) * gust_at(root) * high * high * 0.013;
	vec2 way = wind_now.xy / max(length(wind_now.xy), 0.001);
	return vec3(way.x * by, -by * by * 0.5 / max(high, 1.0), way.y * by);
}

// How far a tree of the street (core/street_kit.gd) gives way at a place on it: its trunk and its
// crown the same, by how high up they are. (Streets lie at 0.)
vec3 swayed(vec3 at) {
	float up = max(at.y - 0.2, 0.0) / 7.5;
	return vec3(wind_now.x, 0.0, wind_now.y) * length(wind_now.xy) * gust_at(at.xz) * up * up * 0.8;
}

// The cloth of an awning, whose lip hangs free: it swells, and its edge beats.
vec3 beaten(vec3 at) {
	float hard = length(wind_now.xy);
	float beat = TIME * (3.0 + 6.0 * hard) + (at.x + at.z) * 2.1;
	float free = smoothstep(2.7, 2.42, at.y);
	return vec3(wind_now.x, 0.0, wind_now.y) * free * (0.09 + 0.09 * sin(beat)) + vec3(0.0, 0.035 * hard * sin(beat * 0.6) * free, 0.0);
}

// How far a leaf is blown (m, in the world): it streams out with the wind, and flutters.
vec3 blown(vec3 leaf, vec2 root) {
	float hard = length(wind_now.xy);
	float beat = TIME * 2.6 + root.x * 0.11 + root.y * 0.07;
	vec3 out_with_it = vec3(wind_now.x, 0.0, wind_now.y) * gust_at(leaf.xz) * hard * 0.95;
	out_with_it.y = -0.3 * length(out_with_it);
	return out_with_it + vec3(sin(beat) + 0.4 * sin(beat * 2.7 + leaf.y), 0.45 * sin(beat * 1.9 + leaf.x * 1.3), 0.5 * cos(beat * 1.3 + leaf.z)) * (0.05 + 0.17 * hard);
}
