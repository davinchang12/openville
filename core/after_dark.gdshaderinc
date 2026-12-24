// Who and what is about at night away from the street lamps: the lamps of the yard they are in
// (core/yard.gd), of which only its own floor knows otherwise, and the moon and the sky, by which
// anything can be made out. Needs lamps.gdshaderinc and city_night. One texture read, and only
// where there is such a yard near the camera (Materials hands on its map).

global uniform sampler2D yard_light;
global uniform vec4 yard_area;  // as lamp_area; all 0: none is near

vec3 yard_lamps_at(vec3 world) {
	vec2 on_map = (world.xz - yard_area.xy) * yard_area.zw;
	vec2 inside_it = step(vec2(0.0), on_map) * step(on_map, vec2(1.0));
	if (yard_area.z <= 0.0 || inside_it.x * inside_it.y < 0.5) {
		return vec3(0.0);
	}
	return textureLod(yard_light, on_map, 0.0).rgb;
}

// What the moon and the sky give a thing of this color (all in amounts of light), least where
// lamps `lit` it: a little everywhere, and a cool edge, so that somebody in black still stands
// out against the dark. `up`: 1 what faces the sky, 0 what faces the ground.
vec3 moonlit(vec3 color, vec3 lit, float up, vec3 normal, vec3 view) {
	float dark = 1.0 - smoothstep(0.0, 0.35, max(lit.r, lit.b));
	float edge = 1.0 - abs(dot(normal, view));
	return dark * ((color + 0.016) * vec3(0.090, 0.108, 0.165) + vec3(0.020, 0.025, 0.040) * edge * edge * edge) * (0.45 + 0.75 * up);
}
