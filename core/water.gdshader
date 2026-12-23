shader_type spatial;
render_mode cull_disabled;
// The sea: its color goes by how deep it is, from pale over the sand to blue, small waves
// catch the sun, and foam washes up where it is shallow and the open sea is near. The
// surface itself stays flat (what floats asks Water.level). Three texture reads a pixel,
// a fourth in the shallows.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_wet;

uniform vec3 sand : source_color = vec3(0.62, 0.8, 0.68);
uniform vec3 shallow : source_color = vec3(0.12, 0.62, 0.64);
uniform vec3 deep : source_color = vec3(0.02, 0.24, 0.4);
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depths : filter_linear_mipmap, repeat_disable, hint_default_white;  // r: 0..1 of depth_range
uniform float depth_range = 20.0;
uniform vec4 depth_area = vec4(0.0);  // its corner (m), and 1 / its size

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz;
	float away = distance(world, CAMERA_POSITION_WORLD);
	vec3 a = texture(waves, at * 0.12 + TIME * vec2(0.021, 0.014)).xyz;
	vec3 b = texture(waves, at.yx * 0.029 - TIME * vec2(0.0042, 0.0068)).xyz;
	vec2 slope = (a.xy - 0.5) * 0.34 + (b.xy - 0.5) * 0.3;
	slope *= (1.0 + city_wet * 0.5) * mix(1.0, 0.35, smoothstep(60.0, 1200.0, away));
	NORMAL = normalize((VIEW_MATRIX * vec4(-slope.x, 1.0, -slope.y, 0.0)).xyz);

	vec2 on_map = (at - depth_area.xy) * depth_area.zw;
	float depth = texture(depths, on_map).r * depth_range;
	vec3 color = mix(to_light(sand), to_light(shallow), smoothstep(0.0, 1.6, depth));
	color = mix(color, to_light(deep), smoothstep(1.2, 9.0, depth));
	float foam = 0.0;
	if (depth < 2.0) {
		// Out on the coast the water round about is deep; in a swamp or a river it is not.
		float open = smoothstep(0.7, 2.5, textureLod(depths, on_map, 5.0).r * depth_range);
		float lace = a.x + b.y + a.y * 0.6;  // about 1.3 on average
		float line = sin(depth * 5.5 + TIME * 0.7 + b.x * 9.0);
		foam = smoothstep(0.92, 1.2, line * 0.5 + lace * 0.45) * smoothstep(1.3, 0.3, depth) * 0.8;
		foam = max(foam, smoothstep(0.3, 0.05, depth + (lace - 1.3) * 0.7)) * open;
	}
	ALBEDO = to_screen(mix(color * 0.8, vec3(0.92, 0.96, 0.95), foam));
	ROUGHNESS = mix(mix(0.07, 0.2, smoothstep(100.0, 1500.0, away)), 0.8, foam);
	SPECULAR = 0.5;
}
