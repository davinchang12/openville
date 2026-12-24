shader_type spatial;
// All of a vehicle in one material: the color of each point is in the mesh, and what it is
// made of (paint, glass, rubber, a lamp) is a column of a small table of finishes, which
// its UV looks up (core/car_paint.gd). Paint has a clear coat over it and glass is glass:
// both mirror the sky, the street and the sun, worked out for the cost of a few sums, so
// that a car shines on a phone as well. On HIGH the engine's own reflections do the paint.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/lamps.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"

global uniform float city_night;
global uniform float city_wet;

uniform sampler2D finishes : filter_nearest, repeat_disable;  // r: clear coat (1), glass (0.5) or a lamp (0.25), g: roughness, b: metallic
uniform sampler2D glows : filter_nearest, repeat_disable;  // what a lamp shines with, sRGB

varying vec3 world;
varying vec3 place;  // on the vehicle itself (m)

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX;
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

void fragment() {
	vec3 finish = texture(finishes, UV).rgb;
	vec3 glow = pow(texture(glows, UV).rgb, vec3(2.2));
	bool coat = finish.r > 0.75;
	bool glass = finish.r > 0.37 && !coat;
	bool lamp = finish.r > 0.12 && finish.r < 0.37;
	vec3 color = COLOR.rgb;
	vec3 way = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	vec3 shine = glow * (0.3 + city_night * 4.0);
	if (glass) {
		// Dark, as a cabin is from outside, and the sky on it.
		color = color * 0.16;
		shine += mirrored(way, 0.0) * (0.16 + 0.84 * edge);
	} else if (lamp) {
		// Small bright cups in a darker bowl, behind a clear lens.
		vec2 cup = vec2(place.x + place.z * 0.5, place.y) / 0.075;
		float blur = max(fwidth(cup.x), fwidth(cup.y));
		float bowl = mix(1.0 - smoothstep(0.22, 0.5, length(fract(cup) - 0.5)), 0.55, clamp(blur * 2.0 - 0.3, 0.0, 1.0));
		color *= 0.35 + 0.75 * bowl;
		shine = shine * (0.5 + 0.9 * bowl) + mirrored(way, 0.0) * (0.07 + 0.8 * edge);
	} else {
		// Dust off the road, up to the sills.
		color *= mix(vec3(0.8, 0.77, 0.72), vec3(1.0), smoothstep(0.12, 0.62, place.y));
	}
#ifdef HIGH
	CLEARCOAT = coat ? 1.0 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.12;
	float lamps = 0.35;
#else
	if (coat) {
		shine += mirrored(way, 0.15) * (0.05 + 0.75 * edge);
	}
	float lamps = 1.0;
#endif
	if (city_night > 0.02) {
		vec3 lit = lamps_at(world) * city_night * lamps;
		// (From above: a roof catches it, a sill hardly.)
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
		shine += lit * (color * (0.5 + 0.9 * up) + (coat || glass ? 0.05 + 0.4 * edge : 0.0) * up);
	}
	ALBEDO = to_screen(color);
	METALLIC = finish.b;
	ROUGHNESS = mix(finish.g, finish.g * 0.6, city_wet);
	SPECULAR = 0.5;
	EMISSION = to_screen(shine);
}
