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
#include "res://core/sunlight.gdshaderinc"

uniform sampler2D finishes : filter_nearest, repeat_disable;  // r: clear coat (1), glass with a light on behind it (0.62), glass (0.5), a lamp (0.25) or a cabin with its lights on (0.07), g: roughness, b: metallic, a: bars (0.35), a net (0.65) or a number plate (1) is drawn on it
uniform sampler2D glows : filter_nearest, repeat_disable;  // what a lamp shines with, sRGB

varying vec3 world;
varying vec3 place;  // on the vehicle itself (m)

// A number plate (core/plates.gd): all the signs there are, eight in a row, and those of this
// vehicle, two in each of the four.
uniform sampler2D signs : filter_linear_mipmap, repeat_disable;
uniform vec3 plate_ink = vec3(0.02);
uniform vec3 plate_field = vec3(0.9);
uniform vec3 plate_band = vec3(0.5);
varying flat vec4 number;
varying flat float alight;  // 0: nobody is at the wheel, and the lamps are off (Plates.DARK)

/** How much of a line of the pattern is here, once it is too fine for the picture the share of it there is. */
float line_of(float along, float share) {
	float wide = fwidth(along);
	float off = abs(fract(along) - 0.5) * 2.0;
	return mix(smoothstep(share + wide * 2.0, max(share - wide * 2.0, 0.0), off), share, clamp(wide * 2.0 - 0.4, 0.0, 1.0));
}

/** `up`: 0 to 1 from the plate's lower edge to its upper one, 2 to 3 on a small one. `blur`: how wide a pixel is there (m). */
vec3 plate(vec2 at, float up, float blur) {
	float wide = up > 1.5 ? 0.028 : 0.048;
	float along = (at.y < 0.0 ? -at.x : at.x) / wide + 3.5;  // (read from ahead or from behind)
	float high = up > 1.5 ? up - 2.0 : up;
	float ink = 0.0;
	if (along > 0.0 && along < 7.0 && high > 0.12 && high < 0.98) {
		int k = int(along);
		int two = int((k < 4 ? (k < 2 ? number.x : number.y) : (k < 6 ? number.z : number.w)) + 0.5);
		int which = (k & 1) == 0 ? two % 32 : two / 32;
		vec2 cell = vec2(float(which % 8), float(which / 8)) + vec2(fract(along), (0.98 - high) / 0.86);
		ink = textureLod(signs, cell / vec2(8.0, 4.0), clamp(log2(blur * 28.0 / wide), 0.0, 3.0)).r;
	}
	ink = mix(ink, 0.3, clamp(blur * 90.0 - 0.6, 0.0, 1.0));
	return mix(high < 0.1 ? plate_band : plate_field, plate_ink, ink);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX;
	number = INSTANCE_CUSTOM;
	alight = number.w > 63.5 ? 0.0 : 1.0;
	number.w = mod(number.w, 64.0);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

void fragment() {
	vec4 finish = texture(finishes, UV);
	// (A plate does not shine: it reads its signs instead.)
	vec3 glow = finish.a > 0.9 ? vec3(0.0) : pow(textureLod(glows, UV, 0.0).rgb, vec3(2.2));
	bool coat = finish.r > 0.75;
	bool glass = finish.r > 0.37 && !coat;
	bool lamp = finish.r > 0.12 && finish.r < 0.37;
	vec3 color = max(COLOR.rgb, vec3(0.0));  // (at the rim of a face it is guessed from beyond it)
	NORMAL = sound(NORMAL, VIEW);
	if (air_now.x > 0.05 && fwidth(place.x) + fwidth(place.z) < 0.03) {
		// Rain strikes the roof and the bonnet: small rings run over what they mirror.
		float top = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		if (top > 0.5) {
			vec2 struck = rings_at(place.xz * 2.2) * 0.3;
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(struck.x, 0.0, struck.y, 0.0)).xyz);
		}
	}
	float sun = 1.0;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sun = sun_at(world.xz, world.y, world.y - shade_now.y, FRAGCOORD.xy);
#endif
	vec3 way = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float edge = glance(NORMAL, VIEW);
	vec3 shine = glow * (0.3 + alight * max(city_night, air_now.w * 0.7) * 4.0);  // (on in the rain and in fog too)
	if (glass) {
		// Dark, as a cabin is from outside, and the sky on it.
		color = color * 0.16;
		shine += mirrored_in(way, 0.0, sun) * (0.16 + 0.84 * edge);
		if (finish.r > 0.56) {
			shine += vec3(0.5, 0.42, 0.28) * city_night * alight;
		}
	} else if (lamp) {
		// Upright flutes in a clear lens.
		float flute = (place.x + place.z) / 0.06;
		float bowl = mix(abs(fract(flute) - 0.5) * 2.0, 0.5, clamp(fwidth(flute) * 2.0 - 0.3, 0.0, 1.0));
		color *= 0.75 + 0.3 * bowl;
		shine = shine * (0.75 + 0.4 * bowl) + mirrored_in(way, 0.0, sun) * (0.07 + 0.8 * edge);
	} else {
		// Dust off the road, up to the sills; washed off in the wet, and all of it a little deeper.
		color *= mix(vec3(0.8, 0.77, 0.72), vec3(1.0), max(smoothstep(0.12, 0.62, place.y), city_wet * 0.8)) * (1.0 - 0.14 * city_wet);
		if (finish.a > 0.9) {
			color *= plate(place.xz, UV.y, fwidth(place.x));
		} else if (finish.a > 0.5) {
			// A net of wires, on the dark behind it.
			vec2 mesh = vec2(place.x + place.y, place.x - place.y) / 0.034;
			color *= mix(0.12, 1.5, max(line_of(mesh.x, 0.24), line_of(mesh.y, 0.24)));
		} else if (finish.a > 0.2) {
			color *= mix(0.12, 1.5, line_of(place.y / 0.036, 0.42));
		}
		if (finish.r > 0.03 && finish.r < 0.12) {
			shine += color * vec3(0.72, 0.65, 0.52) * city_night * alight;
		}
	}
#ifdef HIGH
	CLEARCOAT = coat ? 1.0 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.12;
	float lamps = mix(0.35, 1.0, lamps_of_yard);
#else
	if (coat) {
		shine += mirrored_in(way, 0.15, sun) * (0.05 + 0.75 * edge);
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
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun, SPECULAR);
#endif
}
