shader_type spatial;
render_mode depth_draw_never;
// Ground that wheels and feet have laid bare off a road: a lay-by, a farm track, the bed of a
// ditch (core/roadside_things.gd). It is the gravel of the road's own edge (core/terrain.gdshader)
// and ends as that does, stone by stone among the grass. COLOR.a is how much of it lies there,
// COLOR.r how dark it was trodden. Two texture reads a pixel, and one for the shade by day.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wet.gdshaderinc"
#include "res://core/land.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#include "res://core/sunlight.gdshaderinc"

uniform sampler2D strewn : filter_linear_mipmap, repeat_enable;  // b grit

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// (Far land is coarse, and would poke through.)
	VERTEX.y += smoothstep(40.0, 220.0, distance(world, CAMERA_POSITION_WORLD)) * 0.3;
}

void fragment() {
	float away = distance(world, CAMERA_POSITION_WORLD);
	float grit = texture(strewn, world.xz * 0.45).b;
	vec2 marks = texture(grain, world.xz * 0.037).rg - 0.5;
	float close = 1.0 - smoothstep(25.0, 70.0, away);
	float share = smoothstep(0.1, 0.9, COLOR.a + marks.x * 0.6);
	vec3 color = GRAVEL * COLOR.r * (1.0 + marks.y * 0.35 + (grit - 0.42) * 1.1);
	ALBEDO = to_screen(color * (1.0 - city_wet * 0.25));
	ALPHA = laid(share, grit * 1.25, mix(1.0, 0.3, close)) * smoothstep(0.0, 0.12, COLOR.a);
	ROUGHNESS = mix(0.95, 0.72, city_wet);
	SPECULAR = 0.25;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun_at(world.xz, world.y, 0.0, FRAGCOORD.xy), SPECULAR);
#endif
}
