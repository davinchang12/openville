shader_type sky;
// What the sky gives the world: soft light in the shadows and what glass, paint and water
// mirror. No sun disc, no clouds, nothing that moves: the engine makes these pictures anew
// each time a value here changes, so core/sky.gd changes them seldom.

#include "res://core/screen_color.gdshaderinc"

uniform vec3 zenith : source_color = vec3(0.14, 0.4, 0.75);
uniform vec3 horizon : source_color = vec3(0.76, 0.88, 0.94);
uniform vec3 glow : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 ground : source_color = vec3(0.5, 0.45, 0.38);  // light back up from the street
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 c = mix(to_light(zenith), to_light(horizon), exp(-up * 4.6));
	c = mix(c, to_light(glow), pow(max(dot(EYEDIR, sun_dir), 0.0), 5.0) * exp(-up * 3.2) * 0.75);
	COLOR = to_screen(mix(c, to_light(ground), smoothstep(0.0, -0.12, EYEDIR.y)));
}
