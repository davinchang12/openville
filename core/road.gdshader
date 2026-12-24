shader_type spatial;
// Asphalt, the city's streets and the roads outside it: fine grit, lanes worn pale by tyres
// with a darker line of oil between, mended patches, cracks, and puddles in the rain.
// Two texture reads a pixel, a third at night for the lamps, and on HIGH one for relief.
//
// Far terrain is coarse (a vertex every 16 m) and would poke through the road, so a road
// outside the city rises a little with distance from the camera. Within near_distance the
// terrain is always detailed and the road sits exactly on it.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;
global uniform float city_wet;

uniform vec4 tint : source_color = vec4(1.0);
#ifdef HIGH
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;  // r fine, g wide, b cracks
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#else
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
#endif
uniform sampler2D lamp_light : filter_linear, repeat_disable, hint_default_black;
uniform vec4 lamp_area = vec4(0.0);  // its corner (m), and 1 / its size
uniform float worn = 1.0;  // 0 for the paint on the road
uniform float pitch = 0.0;  // the city's streets: from one's middle to the next's (m)
uniform float half_width = 6.0;
uniform float lane = 2.8;  // from the middle of the road to the middle of a lane
uniform bool ribbon = false;  // a road of its own: UV.x is meters from its middle
uniform float near_distance = 260.0;
uniform float far_distance = 520.0;
uniform float far_lift = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += smoothstep(near_distance, far_distance, distance(world, CAMERA_POSITION_WORLD)) * far_lift;
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

vec2 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

/** x: how worn by tyres, y: how oily, `across` meters from the road's middle. */
vec2 traffic(float across) {
	float off = abs(across) - lane;
	float wheel = (abs(off) - 0.78) / 0.32;
	float drip = off / 0.34;
	return vec2(exp(-wheel * wheel), exp(-drip * drip));
}

void fragment() {
	vec2 at = world.xz;
	float fine = texture(grain, at * 1.4).r - 0.5;
	vec3 marks = texture(grain, at * 0.061).rgb;
	float wide = marks.g - 0.5;
	vec3 color = to_light(tint.rgb) * COLOR.rgb * (1.0 + (fine * 0.45 + wide * 0.26) * mix(0.35, 1.0, worn));

	vec2 use = vec2(0.0);
	if (ribbon) {
		use = traffic(UV.x);
	} else if (pitch > 0.0) {
		vec2 g = at - pitch * floor(at / pitch + 0.5);
		vec2 on = step(abs(g), vec2(half_width));
		use = (traffic(g.x) * on.x + traffic(g.y) * on.y) * (1.0 - on.x * on.y * 0.6);
	}
	use *= worn * (0.75 + wide);
	color *= 1.0 + use.x * 0.14 - use.y * 0.13;

	// Where the road was dug up and mended: a darker square with a line of tar round it.
	vec2 plot = floor(at / vec2(11.0, 8.0));
	vec2 luck = dice(plot);
	float patch_edge = 0.0;
	if (luck.x > 0.74 && worn > 0.5) {
		vec2 reach = vec2(1.0, 0.8) + luck.yx * vec2(1.9, 1.4);
		vec2 in_plot = at - (plot + 0.5) * vec2(11.0, 8.0) - (luck.yx - 0.5) * 2.0;
		vec2 to_edge = reach - abs(in_plot);
		float inside = min(to_edge.x, to_edge.y);
		float blur = fwidth(at.x) + fwidth(at.y) + 0.02;
		color *= 1.0 - smoothstep(-blur, blur, inside) * (0.12 + luck.y * 0.14);
		patch_edge = 1.0 - smoothstep(0.03, 0.05 + blur, abs(inside));
	}
	float crack = smoothstep(0.88, 1.0, marks.b) * smoothstep(-0.02, 0.06, wide);
	color *= 1.0 - max(crack * 0.6, patch_edge) * 0.35 * worn;

	float puddle = smoothstep(0.03, 0.16, -wide + use.x * 0.04) * smoothstep(0.35, 0.9, city_wet);
	ROUGHNESS = mix(mix(0.92, 0.42, city_wet), 0.04, puddle);
	SPECULAR = mix(mix(0.35, 0.6, city_wet), 1.0, puddle);
	color *= 1.0 - city_wet * 0.35 - puddle * 0.2;
	ALBEDO = to_screen(color);
#ifdef HIGH
	vec2 bump = (texture(relief, at * 1.4).xy - 0.5) * 0.45 * (1.0 - puddle);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz);
	// (There the lamps near you are lights; this is for the rest, down the street.)
	float drawn_lamps = smoothstep(90.0, 150.0, distance(world, CAMERA_POSITION_WORLD));
#else
	float drawn_lamps = 1.0;
#endif
	if (city_night > 0.02 && drawn_lamps > 0.0 && lamp_area.z > 0.0) {
		float lamp = texture(lamp_light, (at - lamp_area.xy) * lamp_area.zw).r;
		EMISSION = to_screen((color + city_wet * 0.02) * (1.0 - puddle * 0.6) * vec3(1.0, 0.7, 0.42) * lamp * city_night * drawn_lamps * 1.3);
	}
}
