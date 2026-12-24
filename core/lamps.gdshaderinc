// What the street lamps, shopfronts and signs of the city light at night: a map of the
// ground from above, drawn by Materials (add_lamp, add_glow). The low tier has no lamps
// that shine, and on high only the near ones do. One texture read.

uniform sampler2D lamp_light : filter_linear, repeat_disable, hint_default_black;
uniform vec4 lamp_area = vec4(0.0);  // its corner (m), and 1 / its size

vec3 lamps_at(vec3 world) {
	vec2 on_map = (world.xz - lamp_area.xy) * lamp_area.zw;
	vec2 inside = step(vec2(0.0), on_map) * step(on_map, vec2(1.0));
	return texture(lamp_light, on_map).rgb * inside.x * inside.y;
}
