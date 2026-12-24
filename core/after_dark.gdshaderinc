// Who and what is about at night. The lamps where the camera is light them: the city's, or
// those of a yard far out of town (core/yard.gd), which its own floor knows and nothing else.
// Materials hands on one map of both. One texture read.

global uniform sampler2D lamps_here;
global uniform vec4 lamps_here_area;  // its corner (m), and 1 / its size; all 0: there is none
global uniform float lamps_of_yard;  // 1: a yard's. None of those is a light on high either.

vec3 lamps_about(vec3 world) {
	vec2 on_map = (world.xz - lamps_here_area.xy) * lamps_here_area.zw;
	vec2 inside_it = step(vec2(0.0), on_map) * step(on_map, vec2(1.0));
	return textureLod(lamps_here, on_map, 0.0).rgb * inside_it.x * inside_it.y * step(0.0000001, lamps_here_area.z);
}

// What the moon and the sky give a thing of this color (all in amounts of light), least where
// lamps `lit` it: a little everywhere, and a cool edge, so that somebody in black still stands
// out against the dark. `up`: 1 what faces the sky, 0 what faces the ground.
vec3 moonlit(vec3 color, vec3 lit, float up, vec3 normal, vec3 view) {
	float dark = 1.0 - smoothstep(0.0, 0.35, max(lit.r, lit.b));
	float edge = 1.0 - abs(dot(normal, view));
	return dark * ((color + 0.016) * vec3(0.090, 0.108, 0.165) + vec3(0.020, 0.025, 0.040) * edge * edge * edge) * (0.45 + 0.75 * up);
}
