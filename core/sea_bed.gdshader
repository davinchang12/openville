shader_type spatial;
// The sea floor, seen by whoever is down there (core/sea_bed.gd): sand in ripples, with the
// net of light the waves throw on it, fainter the deeper it is.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;

uniform sampler2D net : filter_linear_mipmap, repeat_enable, hint_default_black;  // bright lines
uniform float surface = 0.0;  // m
uniform vec3 sand : source_color = vec3(0.71, 0.62, 0.46);
uniform vec3 silt : source_color = vec3(0.4, 0.42, 0.36);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz;
	float deep = max(surface - world.y, 0.0);
	float away = distance(world, CAMERA_POSITION_WORLD);
	float patches = texture(net, at * 0.013).r;
	float bend = sin(at.x * 0.31) * 1.7 + sin(at.y * 0.23 + at.x * 0.11) * 2.1;
	float ripple = sin((at.y * 0.8 + at.x * 0.45) * 7.0 + bend * 2.0) * smoothstep(22.0, 4.0, away);
	vec3 color = mix(to_light(sand), to_light(silt), clamp(patches * 0.9 + deep * 0.012, 0.0, 1.0)) * (1.0 + ripple * 0.09);
	float light = min(texture(net, at * 0.105 + TIME * vec2(0.011, 0.006)).r, texture(net, at.yx * 0.088 - TIME * vec2(0.007, 0.012)).r);
	light = smoothstep(0.42, 0.95, light) * exp(-deep * 0.075) * (1.0 - city_night) * smoothstep(40.0, 10.0, away);
	ALBEDO = to_screen(color * (0.8 + light * 2.4));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
