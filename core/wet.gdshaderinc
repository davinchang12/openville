// What the weather leaves on the ground (core/weather.gd).

global uniform float city_wet;  // 0 dry, 1 soaked
global uniform vec4 air_now;  // x: how hard it rains, y: how hot the ground is z: how grey the sky is, w: how bad it is to see in (each 0 to 1)

global uniform float city_flood;  // how far the low streets are under water

// How deep the water stands in a street there, 0 to 1. (core/weather.gd says the same to cars.)
float flooded_at(vec3 at) {
	float low = 0.5 + 0.5 * sin(at.x * 0.021 + 1.3 * sin(at.z * 0.013)) * cos(at.z * 0.019);
	return city_flood * smoothstep(0.52, 0.72, low) * smoothstep(2.0, 0.6, at.y);
}

// How wet it is at a spot: the first drops leave it wet here and there, and it dries in
// patches. `lot`: which spots are last to be wet and first to be dry (1), and the other way
// round (0).
float wet_at(float lot) {
	return smoothstep(lot * 0.62, lot * 0.62 + 0.38, city_wet);
}

// How much water stands at a spot, 0 to 1. `wide`: the slow ups and downs of the ground there (the
// grain's wide marks at STANDS_BY to the metre, less a half); low: how much lower it lies than that
// says, as by a gutter. It goes last, from its edges in.
const float STANDS_BY = 0.045;
float stands_at(float wide, float low) {
	float shore = mix(0.4, 0.07, smoothstep(0.1, 0.9, city_wet));
	return smoothstep(shore, shore + mix(0.17, 0.32, air_now.x), low - wide) * smoothstep(0.02, 0.15, city_wet);
}

// The rings of the drops that fall in standing water: how it leans there (x, z).
vec2 rings_at(vec2 at) {
	vec2 cell = floor(at * 2.6);
	vec3 q = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	vec2 luck = fract((q.xx + q.yz) * q.zy);
	float since = fract(TIME * 1.4 + luck.x);
	vec2 off = fract(at * 2.6) - 0.5 - (luck - 0.5) * 0.4;
	float far = max(length(off), 0.01);
	float ring = sin((far - since * 0.4) * 42.0) * smoothstep(0.09, 0.0, abs(far - since * 0.4)) * (1.0 - since);
	return off / far * ring * step(luck.y, air_now.x * 1.2);
}
