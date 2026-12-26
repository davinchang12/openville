shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// What lamps do beyond themselves (core/night_lights.gd): the haze round each, its image in a
// wet street, the cone under it in damp air, and the light a car's lay on the road before and
// behind it. Each is a few quads, laid out here from where the light is and where you stand; what
// there is nothing of just now is a quad with no size.
//
// The image is worked out and not looked up: the eye's ray goes to a point of the road and on from
// there up to the light. Standing water gives that back as it is, wet asphalt drawn out long
// toward you, and broken by its grit. Two texture reads a pixel of it, none for the rest.
//
// CARS: an instance is a car, with its lamps in pairs; else it is one light. How each is packed is
// written in night_lights.gd.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wet.gdshaderinc"

global uniform float city_night;
global uniform vec3 sky_low;
global uniform float city_shut;  // (the shops have their shutters down)

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;  // r fine, g wide
uniform float up_to = 100.0;  // seen from so far (m)
uniform float share = 1.0;  // how much of an image there is: on HIGH the engine mirrors some of it too

uniform vec3 signals[2];  // what the traffic lights show, along z and along x

const int HALO = 0;
const int IMAGE = 1;
const int KERB = 2;  // what of an image lies on the pavement before the light
const int SHAFT = 3;
const int POOL = 4;
const int SPRAY = 5;  // what the wheels throw up off a wet road, behind each side (UV2.y: which)
const float DARK = 0.02;
const float PAVED = 0.15;  // how much higher that is (core/city_plan.gd, CURB_HEIGHT)
const vec3 HEAD = vec3(1.0, 0.92, 0.76);
const vec3 TAIL = vec3(1.0, 0.03, 0.01);

varying flat int part;
varying flat vec3 light;
varying flat vec4 shape;  // half as wide and as high as it looks from here, how high it is over the ground, and how high the eye is
varying flat vec4 lies;  // which way it is from the eye (x, z), how far, and how far apart the two of a pair look (half)
varying flat float soft;
varying vec3 at;

void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	float damp = air_now.w;
	part = int(UV2.x + 0.5);
#ifdef CARS
	bool rear = UV2.y > 0.5;
	vec4 lamps = rear || part == SPRAY ? COLOR : INSTANCE_CUSTOM;  // how far apart (half), how high, how far along, how strong
	float drop = lamps.y;
	mat3 axes = mat3(MODEL_MATRIX);
	float fast = max(length(axes[1]) - 1.0, 0.0) * 100.0;  // (m/s: PACKED_SPEED)
	axes[1] = normalize(axes[1]);
	vec3 where = MODEL_MATRIX[3].xyz + axes[1] * lamps.y + axes[2] * lamps.z;
	vec3 faces = axes[2] * (rear ? 1.0 : -1.0);
	float hidden = 0.0;
	vec2 size = rear ? vec2(0.18, 0.08) : vec2(0.14, 0.09);
	float walk = 0.0;
	light = (rear ? TAIL * 0.9 : HEAD * 2.6) * abs(lamps.w) * max(city_night, damp * 0.7);
#else
	vec3 where = MODEL_MATRIX[3].xyz;
	vec3 faces = vec3(MODEL_MATRIX[1].x, 0.0, MODEL_MATRIX[1].z);
	vec2 size = MODEL_MATRIX[0].xy;
	float drop = MODEL_MATRIX[1].y;
	float walk = MODEL_MATRIX[0].z;
	float whose = MODEL_MATRIX[2].x;  // a shop's (1), or a traffic light's (10 along z, 11 along x)
	light = COLOR.rgb * city_night * (1.0 - step(0.5, whose) * step(whose, 1.5) * city_shut);
	light *= whose > 9.0 ? signals[int(whose - 9.5)] : vec3(1.0);
	float hidden = 1.0 - COLOR.a;
#endif
#ifdef CARS
	bool moves = true;
#else
	bool moves = false;
#endif
	bool all_round = dot(faces, faces) < 0.1;
	vec2 off = where.xz - eye.xz;
	float away = max(length(off), 0.5);
	vec2 way = off / away;
	vec2 side = vec2(-way.y, way.x);
	float fronts = all_round ? 1.0 : dot(faces.xz, -way);
	float seen = 1.0 - smoothstep(up_to * 0.7, up_to, away);
	float turned_to = smoothstep(0.0, 0.3, fronts);
	float apart = 0.0;
#ifdef CARS
	apart = lamps.x * abs(dot(axes[0].xz, side));
	// (A headlamp looks where the car goes, a tail lamp all round behind it.)
	turned_to *= rear ? 1.0 : 0.25 + 1.5 * pow(max(fronts, 0.0), 6.0);
#else
	size.x = all_round ? size.x : size.x * max(fronts, 0.12);
#endif
	float high = max(eye.y - where.y + drop, 0.4);
	shape = vec4(size, drop, high);
	lies = vec4(way, away, apart);
	vec3 corner = where;
	float there = 0.0;  // (0: a quad with no size)
	if (part == HALO) {
		soft = (0.3 + 1.0 * damp) * (moves ? 0.35 : 1.0) + away * 0.008;
		vec3 across = vec3(side.x, 0.0, side.y);
		vec3 toward = normalize(eye - where);
		vec3 up = cross(toward, across);
		up *= up.y < 0.0 ? -1.0 : 1.0;
		vec2 reach = size + soft + vec2(apart, 0.0);
		at = vec3(UV * reach, 0.0);
		light *= seen * turned_to * mix(0.12, 0.3, damp);
		there = step(0.002, seen * turned_to);
		// (A little toward you, or the wall behind it would cut it.)
		corner += (toward * min(0.5, away * 0.3) + across * at.x + up * at.y) * there;
	} else if (part == IMAGE || part == KERB) {
		// From where it ends to where it begins, on the ground between the light and the eye.
		seen *= turned_to * smoothstep(0.05, 0.3, city_wet) * share * (1.0 - hidden);
		soft = 0.5 + away * 0.075;
		vec2 span = vec2(drop + size.y + soft * 1.8, max(drop - size.y - soft * 1.8, 0.0));
		vec2 reach = away * high / (high + span);
		float kerb = walk > 0.0 ? away - walk / max(fronts, 0.05) : away;
		reach = part == KERB ? max(reach, vec2(kerb)) : min(reach, vec2(kerb));
		there = step(0.002, seen) * step(0.05, reach.y - reach.x) * step(0.3, reach.y);
		reach = max(reach, vec2(0.25));
		float here = mix(reach.x, reach.y, UV.y * 0.5 + 0.5);
		float wide = (size.x + apart + 0.35 + away * 0.035) * here / away;
		vec2 on = eye.xz + way * here + side * UV.x * wide;
		at = vec3(on.x, where.y - drop + (part == KERB ? PAVED : 0.0) + 0.012 + here * 0.0012, on.y);
		corner = mix(where, at, there);
		light *= seen;
	} else if (part == SHAFT) {
		// Seen from the side in rain or fog: the way the light goes.
		vec3 down = all_round ? vec3(0.0, -1.0, 0.0) : faces;
		float long = all_round ? drop : 9.0;
		vec3 across = cross(down, eye - where);
		float aslant = length(across) / max(distance(eye, where), 0.01);
		across /= max(length(across), 0.001);
		float from = UV.y * 0.5 + 0.5;
		at = vec3(UV.x, from, 0.0);
		there = step(0.02, damp * seen) * (all_round ? step(4.0, drop) : 1.0);
#ifndef CARS
		there *= all_round ? 1.0 : 0.0;  // (a sign has none)
#endif
		corner += (down * from * long + across * UV.x * (apart + 0.15 + from * long * 0.45)) * there;
		light *= damp * seen * smoothstep(0.15, 0.7, aslant) * (all_round ? 0.14 : 0.06);
#ifdef CARS
		light *= rear ? 0.0 : 1.0;
	} else if (part == SPRAY) {
		// A plume behind the wheel, longer and higher the faster, seen from wherever you are.
		float much = smoothstep(4.0, 20.0, fast) * smoothstep(0.3, 0.8, city_wet) * seen;
		float long = 1.2 + fast * 0.16;
		float high_up = 0.25 + fast * 0.035;
		vec3 back = axes[2];
		vec3 across = normalize(cross(back, eye - where) + vec3(0.0, 0.0001, 0.0));
		vec3 from = where + axes[0] * COLOR.x * (rear ? 0.9 : -0.9) - axes[1] * (drop - 0.12) - back * 0.5;
		float here = UV.x * 0.5 + 0.5;
		at = vec3(here, UV.y, fast * 0.06);
		there = step(0.01, much);
		corner = mix(where, from + back * here * long + vec3(0.0, here * high_up * 0.5, 0.0) + across * UV.y * (0.12 + here * high_up), there);
		// (By day the sky lights it, by night its own tail lamps, and the headlamps of whoever is behind.)
		light = (sky_low * 0.45 + TAIL * max(city_night, damp * 0.7) * 0.12 * (1.0 - here)) * much;
	} else {
		// On the road before it, wider and weaker the further from the lamps; red behind it.
		// (Yours are a light of their own: less than nothing says so.)
		float long = rear ? 5.0 : 19.0;
		float here = (UV.y * 0.5 + 0.5) * long;
		float wide = lamps.x + 0.5 + here * 0.2;
		at = vec3(UV.x * wide, here, 0.0);
		there = step(0.02, seen) * step(0.0, lamps.w);
		corner += (axes[1] * (0.03 + here * 0.003 - lamps.y) + faces * here + axes[0] * at.x) * there;
		shape = vec4(lamps.x, long, wide, 0.0);
		light *= seen * (rear ? 0.03 : 0.075) * (1.0 - 0.45 * city_wet);
#endif
	}
	// (By day in the rain a car is there for its spray alone.)
	corner = max(light.r, max(light.g, light.b)) < 0.0005 ? where : corner;
	COLOR = vec4(1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(corner, 1.0);
}

/** A bump one wide and one high. */
float bump(float x) {
	float y = max(1.0 - x * x * 0.33, 0.0);
	return y * y * y;
}

void fragment() {
	vec3 given = light;
	if (part == HALO) {
		vec2 past = max(vec2(abs(abs(at.x) - lies.w), abs(at.y)) - shape.xy, 0.0) / soft;
		float left = max(1.0 - length(past), 0.0);
		given *= left * left * left;
	} else if (part == IMAGE || part == KERB) {
		vec2 from = at.xz - CAMERA_POSITION_WORLD.xz;
		float here = max(dot(from, lies.xy), 0.1);
		float fine = texture(grain, at.xz * 1.4).r - 0.5;
		float wide = texture(grain, at.xz * STANDS_BY).g - 0.5;
		// Where the ray from here comes by the light: how far beside it, and how high.
		float beside = dot(from, vec2(-lies.y, lies.x)) * lies.z / here;
		float up = shape.w * (lies.z - here) / here - shape.z;
		float near = 1.0 - smoothstep(12.0, 45.0, here);
		// In water it has its own shape, and trembles where drops fall.
		float water = stands_at(wide, 0.0);
		float ripple = water * air_now.x * sin(at.x * 23.0 + at.z * 19.0 + TIME * 11.0) * 0.12;
		beside = abs(abs(beside + (fine * 0.9 * (1.0 - water) + ripple) * (0.3 + 0.02 * lies.z)) - lies.w);
		vec2 past = max(vec2(beside, abs(up)) - shape.xy, 0.0);
		float clear_cut = (1.0 - smoothstep(0.0, 0.15 + 0.01 * lies.z, past.x)) * (1.0 - smoothstep(0.0, 0.5 + 0.03 * lies.z, past.y));
		float drawn_out = bump(past.x / (0.13 + 0.012 * lies.z)) * bump(past.y / soft);
		drawn_out *= mix(1.0, clamp(0.45 + fine * 3.4, 0.0, 1.9), near) * wet_at(clamp(wide * 1.1 + 0.5, 0.0, 1.0));
		float flat_on = 1.0 - shape.w / length(vec2(shape.w, here));
		given *= mix(drawn_out * 0.5, clear_cut * 0.8 + drawn_out * 0.12, water) * (0.05 + 0.95 * flat_on * flat_on * flat_on);
	} else if (part == SHAFT) {
		float round_it = 1.0 - at.x * at.x;
		given *= round_it * round_it * (1.0 - at.y) * (1.0 - at.y);
	} else if (part == SPRAY) {
		float puffs = texture(grain, vec2(at.x * 0.35 - TIME * (0.9 + at.z), at.y * 0.12 + lies.z * 0.01)).g;
		float edge = 1.0 - at.y * at.y;
		given *= edge * edge * (1.0 - at.x) * smoothstep(0.0, 0.12, at.x) * clamp(puffs * 2.6 - 0.75, 0.0, 1.0);
	} else {
		float left = 1.0 - at.y / shape.y;
		float aside = abs(abs(at.x) - shape.x * 0.7) / (0.45 + at.y * 0.12);
		float edge = 1.0 - smoothstep(0.4, 1.0, abs(at.x) / max(shape.x + 0.5 + at.y * 0.2, 0.1));
		given *= left * left * smoothstep(0.0, 0.18, at.y / shape.y + 0.03) * bump(aside) * edge;
	}
	// (The low tier adds what a screen shows, not light: as much as this makes of a dark street.)
	ALBEDO = to_screen(given + DARK) - to_screen(vec3(DARK));
}
