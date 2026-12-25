// What the weather leaves on the ground (core/weather.gd).

global uniform float city_wet;  // 0 dry, 1 soaked
global uniform vec4 air_now;  // x: how hard it rains, y: how hot the ground is z: how grey the sky is, w: how bad it is to see in (each 0 to 1)

// How wet it is at a spot: the first drops leave it wet here and there, and it dries in
// patches. `lot`: which spots are last to be wet and first to be dry (1), and the other way
// round (0).
float wet_at(float lot) {
	return smoothstep(lot * 0.62, lot * 0.62 + 0.38, city_wet);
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
