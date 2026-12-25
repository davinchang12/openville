// Where the eye is as core/terrain.gd has it, for what is one thing close by and another from
// afar: the same in the picture and in the shadows, whose own camera is the sun's.

global uniform vec4 eye_now;  // where it is (m), and which way it looks (its turn about y)

uniform float swap_at = 60.0;  // about so far off a plant's stand-in takes its place (m)

// Not all of them in one ring: each at a distance of its own.
float swaps_at(vec2 root) {
	return swap_at * (0.88 + 0.24 * fract(root.x * 0.371 + root.y * 0.733));
}
