shader_type spatial;
// Everything that is built in a street, in one material and so in one draw however many
// colors and stuffs it has: plaster, metal, lacquer, lamps and neon, windows to look into,
// walls with their windows drawn on, traffic lights. What a point is made of is in its UV.x
// (Materials.BUILT), what it shines with at night in CUSTOM0.
//
// Plaster has a fine grain, long faint streaks of weather and dirt that gathers toward the
// ground, as surface.gdshader's kinds do: two texture reads, a third for the shade by day or for
// the lamps' light at night, and on HIGH one more for relief. The rest reads only that.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/lamps.gdshaderinc"
#include "res://core/rooms.gdshaderinc"
#include "res://core/facade.gdshaderinc"
#include "res://core/wet.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#include "res://core/sunlight.gdshaderinc"
#include "res://core/wind.gdshaderinc"

global uniform float city_night;
global uniform float city_shut;  // how far the shops have their storm shutters down, and parasols are shut (core/weather.gd)

#ifdef HIGH
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;  // r fine, g wide, b cracks
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#else
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
#endif
// Which of the traffic lights are on: 0 to 2 red, yellow and green along z, 3 to 5 along x
// (core/traffic.gd).
uniform float lit[6];
#ifdef DISSOLVES
uniform float there = 1.0;  // how much of it is to be seen: a block comes, or goes (core/change_over.gd)
#endif
uniform float stands = 0.0;  // how high the ground is that the lamps light (m)
uniform float lamps_near = 0.4;  // on HIGH: of the map's light close by, where lamps are lights

const float PLASTIC = 1.0;
const float LACQUER = 2.0;
const float SHINING = 3.0;
const float WINDOW = 4.0;
const float SIGNAL = 5.0;
const float FACE = 6.0;
const float FLIES = 7.0;
const float TRUNK = 8.0;
const float CANVAS = 9.0;
const float SHUTTER = 10.0;
const float PARASOL = 11.0;

varying flat float made;
varying flat float style;
varying flat float own;
varying vec3 place;  // on the thing itself (m), so nothing slides over what moves
varying vec3 facing;
varying vec3 world;
varying vec3 look;  // from the eye, in the thing's own axes
varying vec3 lamp;

// Cloth made fast to a pole at a spot: from there it goes `along` m out and `aside` m to the side,
// the way the wind has it, and hangs where there is little of that.
vec3 flown(vec3 at, float along, float aside, inout vec3 normal) {
	float hard = length(wind_now.xy);
	vec2 way = wind_now.xy / max(hard, 0.001);
	float hangs = mix(2.8, 0.1, smoothstep(0.02, 0.4, hard * gust_at(at.xz)));
	vec3 out_to = normalize(vec3(way.x, -hangs, way.y));
	vec3 beside = vec3(-way.y, 0.0, way.x);
	float beat = along * 5.5 + at.y * 1.3 - TIME * 9.0;
	float loose = min(along, 0.7) * (0.06 + 0.1 * hard);
	normal = normalize(beside * normal.z + vec3(0.0, normal.y, 0.0) - out_to * normal.z * cos(beat) * loose * 5.5);
	return out_to * along + beside * (aside + sin(beat) * loose);
}

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat3 axes = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	own = 0.0;
	made = UV.x < -900.0 ? floor(-999.5 - UV.x) : FACE;
	if (made == FLIES) {
		vec3 normal = NORMAL;
		VERTEX += flown((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, UV.y, CUSTOM0.x, normal) * axes / size;
		NORMAL = normal * axes;
	} else if (made > FLIES) {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		if (made == SHUTTER) {
			at = vec3(0.0, max(mix(3.6, 0.0, city_shut) - at.y, 0.0), 0.0);  // (rolled up: there is nothing of it)
		} else if (made == PARASOL) {
			// (Its rim comes in to the pole and hangs down it: core/city_shapes.gd, parasol.)
			vec3 rim = axes * (NORMAL * size);
			float is_rim = step(0.1, length(rim.xz));
			at = city_shut * is_rim * vec3(-normalize(rim.xz + vec2(0.0001)) * 1.23, -0.9).xzy;
			made = 0.0;
		} else {
			own = made == TRUNK ? -1.0 : 0.0;
			at = made == TRUNK ? swayed(at) : beaten(at);
			made = 0.0;
		}
		VERTEX += at * axes / size;
	}
	if (city_flood > 0.01 && NORMAL.y > 0.9) {
		// (The paint on a street is under the water, when that is up.)
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.y -= 0.2 * step(abs(at.y), 0.1) * step(0.4, flooded_at(at));
	}
	place = VERTEX * size;
	facing = NORMAL / size;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	look = place - (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * axes;
	// The palette's colors, as they are written in the mesh.
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	style = 0.0;
	lamp = vec3(0.0);
	if (made == FACE) {
		float code = floor(CUSTOM0.x + 0.5);
		own = mod(code, 64.0);
		style = mod(floor(code / 64.0), 16.0);
	} else if (made == SIGNAL) {
		lamp = COLOR.rgb * lit[int(CUSTOM0.x + 0.5)];
	} else if (made != FLIES) {
		lamp = glow_of(CUSTOM0.x);
	}
}

void fragment() {
#ifdef DISSOLVES
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= there) {
		discard;
	}
#endif
	vec3 color = COLOR.rgb;
	vec3 shine = vec3(0.0);
	vec3 n = normalize(facing);
	vec2 blur = fwidth(UV);
	float rough = 0.88;
	float metal = 0.0;
	float gloss = 0.3;
	float takes_light = 1.0;  // of the street lamps
	float sun = 1.0;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sun = sun_on(world, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), own < 0.0 ? 9.0 : world.y - stands, FRAGCOORD.xy);  // (a trunk is not in its own shade)
#endif
	if (made < 0.5) {
		vec3 side = abs(n);
		bool flat_face = side.y > max(side.x, side.z);
		bool by_x = side.x > side.z;
		vec2 at = flat_face ? place.xz : (by_x ? place.zy : place.xy);
		float fine = texture(grain, at).r - 0.5;
		// On walls the wide marks are drawn out downward, the way rain leaves them.
		// (On the ground they are its hollows: the road's, and where a wet street shows the lamps.)
		float wide = texture(grain, flat_face ? world.xz * STANDS_BY : at * vec2(0.13, 0.03)).g - 0.5;
		color *= 1.0 + fine * 0.12 + wide * 0.2;
		if (flat_face) {
			// Paving and roofs shine a little in the rain, and dry in patches.
			float wet = wet_at(clamp(wide * 1.1 + fine * 0.5 + 0.5, 0.0, 1.0)) * step(0.5, n.y);
			float puddle = stands_at(wide, -0.05) * step(0.5, n.y);
			color *= 1.0 - wet * 0.4 - puddle * 0.15;
			rough = mix(mix(0.88, 0.35, wet), 0.06, puddle);
			gloss = mix(gloss, 0.9, puddle);
#ifndef HIGH
			if (wet > 0.01) {
				vec3 toward = normalize(world - CAMERA_POSITION_WORLD);
				float flat_on = 1.0 - clamp(-toward.y, 0.0, 1.0);
				shine = mirrored_in(reflect(toward, vec3(0.0, 1.0, 0.0)), 0.3, sun) * (0.03 + 0.8 * flat_on * flat_on * flat_on * flat_on * flat_on) * mix(wet * 0.4, 0.85, puddle);
			}
#endif
		} else {
			// Splashed and brushed against near the ground.
			float low_down = smoothstep(1.7 + wide * 2.4, -0.1, world.y);
			color *= mix(vec3(1.0), vec3(0.66, 0.6, 0.53), low_down * 0.8);
		}
#ifdef HIGH
		vec2 bump = (texture(relief, at).xy - 0.5) * 0.3;
		vec3 lean = flat_face ? vec3(bump.x, 0.0, bump.y) : (by_x ? vec3(0.0, bump.y, bump.x) : vec3(bump, 0.0));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean, 0.0)).xyz);
#endif
	} else if (made == PLASTIC) {
		rough = 0.42;
		gloss = 0.5;
	} else if (made == LACQUER) {
		rough = 0.24;
		metal = 0.2;
		gloss = 0.65;
	} else if (made == SHINING) {
		shine = lamp * (0.3 + city_night * 3.0);
		rough = 0.5;
		takes_light = 0.0;
	} else if (made == WINDOW) {
		shine = room_behind(place, n, look, lamp, city_night);
		color *= 0.35;
		metal = 0.35;
		gloss = 0.9;
		rough = 0.05;
		takes_light = 0.0;
	} else if (made == SHUTTER) {
		float rib = abs(fract(place.y * 6.0) - 0.5) * 2.0;
		color *= 0.68 + 0.4 * smoothstep(0.1, 0.5, rib) * clamp(0.12 / max(fwidth(place.y * 6.0), 0.001), 0.0, 1.0);
		rough = 0.5;
		gloss = 0.5;
	} else if (made == FLIES) {
		rough = 0.95;
		gloss = 0.15;
	} else if (made == SIGNAL) {
		shine = lamp * 3.0;
		color *= 0.25;
		rough = 0.4;
		takes_light = 0.0;
	} else {
		float glass = facade_look(UV, blur, style, own, city_night, color, shine);
		color *= 1.0 - glass * city_night * 0.5;
		rough = mix(0.85, 0.12, glass);
		metal = glass * 0.4;
		gloss = mix(0.35, 0.8, glass);
		takes_light = 1.0 - glass;
	}
#ifdef HIGH
	// (There the lamps near you are lights; this is for the rest, down the street, and for
	// what the shops and signs throw.)
	takes_light *= mix(lamps_near, 1.0, smoothstep(90.0, 150.0, distance(world, CAMERA_POSITION_WORLD)));
#endif
	if (city_night > 0.02 && takes_light > 0.0) {
		float height = smoothstep(8.5, 3.0, world.y - stands) * (n.y > 0.5 ? 1.0 : 0.6);
		shine += color * lamps_at(world) * height * city_night * takes_light * 1.7;
	}
	ALBEDO = to_screen(color);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = gloss;
	EMISSION = to_screen(shine);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun, gloss);
#endif
}
