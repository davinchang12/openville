shader_type spatial;
// All of a vehicle in one material: the color of each point is in the mesh, and what it is
// made of (paint, glass, rubber, a lamp) is a column of a small table of finishes, which
// its UV looks up (core/car_paint.gd). Paint has a clear coat over it and glass is glass:
// both mirror the sky, the street and the sun, worked out for the cost of a few sums, so
// that a car shines on a phone as well. On HIGH the engine's own reflections do the paint.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"

global uniform float city_night;
#include "res://core/wet.gdshaderinc"
#include "res://core/after_dark.gdshaderinc"

uniform sampler2D finishes : filter_nearest, repeat_disable;  // r: clear coat (1), glass with a light on behind it (0.62), glass (0.5), a lamp (0.25) or a cabin with its lights on (0.07), g: roughness, b: metallic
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
	vec3 color = max(COLOR.rgb, vec3(0.0));  // (at the rim of a face it is guessed from beyond it)
	NORMAL = sound(NORMAL, VIEW);
	vec3 way = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float edge = glance(NORMAL, VIEW);
	vec3 shine = glow * (0.3 + max(city_night, air_now.w * 0.7) * 4.0);  // (on in the rain and in fog too)
	if (glass) {
		// Dark, as a cabin is from outside, and the sky on it.
		color = color * 0.16;
		shine += mirrored(way, 0.0) * (0.16 + 0.84 * edge);
		if (finish.r > 0.56) {
			shine += vec3(0.5, 0.42, 0.28) * city_night;
		}
	} else if (lamp) {
		// Upright flutes in a clear lens.
		float flute = (place.x + place.z) / 0.06;
		float bowl = mix(abs(fract(flute) - 0.5) * 2.0, 0.5, clamp(fwidth(flute) * 2.0 - 0.3, 0.0, 1.0));
		color *= 0.75 + 0.3 * bowl;
		shine = shine * (0.75 + 0.4 * bowl) + mirrored(way, 0.0) * (0.07 + 0.8 * edge);
	} else {
		// Dust off the road, up to the sills.
		color *= mix(vec3(0.8, 0.77, 0.72), vec3(1.0), smoothstep(0.12, 0.62, place.y));
		if (finish.r > 0.03 && finish.r < 0.12) {
			shine += color * vec3(0.72, 0.65, 0.52) * city_night;
		}
	}
#ifdef HIGH
	CLEARCOAT = coat ? 1.0 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.12;
	float lamps = mix(0.35, 1.0, lamps_of_yard);
#else
	if (coat) {
		shine += mirrored(way, 0.15) * (0.05 + 0.75 * edge);
	}
	float lamps = 1.0;
#endif
	if (city_night > 0.02) {
		vec3 lit = lamps_about(world) * lamps * city_night;
		// (From above: a roof catches it, a sill hardly.)
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
		shine += lit * (color * (0.5 + 0.9 * up) + (coat || glass ? 0.05 + 0.4 * edge : 0.0) * up) + moonlit(color, lit, up, NORMAL, VIEW) * city_night;
	}
	ALBEDO = to_screen(color);
	METALLIC = finish.b;
	ROUGHNESS = max(mix(finish.g, finish.g * 0.6, city_wet), 0.09);
	SPECULAR = 0.5;
	EMISSION = to_screen(shine);
}
