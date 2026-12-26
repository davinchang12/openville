shader_type spatial;
// Asphalt, the city's streets and the roads outside it: fine grit, lanes worn pale by tyres
// with a darker line of oil between, what has happened to it over the years (patches, tar,
// cracks, manholes: a picture made at the start, core/street_sheet.gd), and puddles in the
// rain that have the sky in them, and at night the lamps and signs beside the road.
// Two texture reads a pixel, a third at night for the lamps, five more on a wet night for what
// the street mirrors, and on HIGH one for relief.
//
// STREET: a city's own (core/street_mesh.gd says of each piece what it is), with all that is
// painted on it: lines, crossings, arrows, bays, lanes for bicycles. Worked out from how wide
// a pixel is across the street and along it, each by itself: a line down a street is thin to
// the one and endless to the other, and is there as far as one can see.
//
// Far terrain is coarse (a vertex every 16 m) and would poke through the road, so a road
// outside the city rises a little with distance from the camera. Within near_distance the
// terrain is always detailed and the road sits exactly on it.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/lamps.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#include "res://core/wet.gdshaderinc"

global uniform float city_night;

uniform vec4 tint : source_color = vec4(1.0);
#ifdef HIGH
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;  // r fine, g wide, b cracks
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sheet : filter_linear_mipmap_anisotropic, repeat_enable;  // r how pale, g how worn paint is, b how high it lies
#else
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D sheet : filter_linear_mipmap, repeat_enable;
#endif
uniform float worn = 1.0;  // 0 for the paint on the road (as is a point whose UV.y is -1)
uniform float lane = 2.8;  // from the middle of the road to the middle of a lane
uniform bool ribbon = false;  // a road of its own: UV.x is meters from its middle, UV.y along it (0: not known)
uniform float near_distance = 260.0;
uniform float far_distance = 520.0;
uniform float far_lift = 0.0;

const vec2 SHEET = vec2(1.0 / 12.0, 1.0 / 24.0);  // (core/street_sheet.gd)

varying vec3 world;

#ifdef STREET
uniform vec4 middle_line : source_color = vec4(0.88, 0.66, 0.16, 1.0);
uniform vec4 bike_lane : source_color = vec4(0.25, 0.52, 0.44, 1.0);
uniform float waiting = 0.0;  // how deep the red box is that riders wait in, before the cars (m)
uniform float in_by = 0.0;  // how much nearer to the middle one drives, past parked cars (Lanes.PAST_PARKED)
uniform float drives = 1.0;  // 1 on the right, -1 on the left
uniform sampler2D shines : filter_linear, repeat_disable, hint_default_black;  // what shines beside the streets, from above, on the same map as the lamps' light

const vec3 WHITE = vec3(0.64, 0.63, 0.58);
const int STRIP = 1;
const int MEETING = 2;
const int BAYS = 1;
const int BIKES = 2;
const int STOPS = 1;
const int ONWARD = 2;
const int LEFT = 4;
const int RIGHT = 8;
const int SLABS = 1;
const int NET = 2;
const int MURAL = 3;
const float BAY = 6.0;  // how long one is, how deep, and how wide a lane for bicycles is
const float DEEP = 2.0;
const float RIDE = 1.7;

varying flat ivec4 code;  // what it is, its kerbs, its dice, its ends
#endif

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef STREET
	code = ivec4(COLOR * 255.0 + 0.5);
	COLOR = vec4(1.0);
#else
	VERTEX.y += smoothstep(near_distance, far_distance, distance(world, CAMERA_POSITION_WORLD)) * far_lift;
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
#endif
}

/** A bump one wide and one high (as exp(-x * x), without asking for it). */
vec2 bump_at(vec2 x) {
	vec2 y = max(1.0 - x * x * 0.33, 0.0);
	return y * y * y;
}

/** x: how worn by tyres, y: how oily, `across` meters from the road's middle. */
vec2 traffic(float across, float lane_at) {
	float off = abs(across) - lane_at;
	return bump_at(vec2((abs(off) - 0.78) / 0.34, off / 0.36));
}

#ifdef STREET
/** How much of a pixel `wide` meters wide at x a line covers that reaches `reach` to each side. */
float line_at(float x, float reach, float wide) {
	return clamp((min(x + wide * 0.5, reach) - max(x - wide * 0.5, -reach)) / wide, 0.0, 1.0);
}

float between(float x, float from, float to, float wide) {
	return line_at(x - (from + to) * 0.5, (to - from) * 0.5, wide);
}

/** The arrow in a lane, `x` to the right of its middle, `y` back from its tip (m). */
float arrow(float x, float y, int ways, vec2 wide) {
	float onward = float((ways & ONWARD) != 0);
	float out_to = line_at(x, 0.08, wide.x) * between(y, mix(2.0, 1.1, onward), 4.4, wide.y);
	out_to = max(out_to, onward * line_at(x, 0.34 * clamp(y / 1.3, 0.0, 1.0), wide.x) * between(y, 0.0, 1.3, wide.y));
	float turned = max((ways & RIGHT) != 0 ? x : -1.0, (ways & LEFT) != 0 ? -x : -1.0);
	out_to = max(out_to, between(turned, 0.0, 0.62, wide.x) * line_at(y - 2.1, 0.13, wide.y));
	return max(out_to, between(turned, 0.55, 1.1, wide.x) * line_at(y - 2.1, 0.5 * clamp((1.1 - turned) / 0.55, 0.0, 1.0), wide.y));
}

vec3 shines_at(vec2 place) {
	return textureLod(shines, (place - lamp_area.xy) * lamp_area.zw, 0.0).rgb;
}
#endif

void fragment() {
	float wear = UV.y < -0.5 ? 0.0 : worn;
	vec2 at = world.xz;
	vec2 on_sheet = at;
#ifdef STREET
	wear = 1.0;
	float own = float(code.z) / 255.0;
	if (code.x == STRIP) {
		on_sheet = vec2((code.z & 1) == 0 ? UV.x : -UV.x, UV2.x) + vec2(6.0, own * 96.0);
	}
#else
	// (Along the road, there and back, and here more of it and there less: nobody sees it repeat.)
	float told = 1.0;
	if (ribbon && UV.y > 0.5) {
		on_sheet = vec2(UV.x + 6.0, abs(mod(UV.y, 48.0) - 24.0));
		told = 0.65 + 0.35 * sin(UV.y * 0.047 + 1.6 * sin(UV.y * 0.019));
	}
#endif
	float fine = texture(grain, at * 1.4).r - 0.5;
	vec3 past = texture(sheet, on_sheet * SHEET, -0.6).rgb;
#ifndef STREET
	past.r = mix(0.5, past.r, told);
#endif
	float wide = past.b - 0.5;
	float blur = fwidth(at.x) + fwidth(at.y) + 0.004;
	vec3 color = to_light(tint.rgb) * COLOR.rgb * (1.0 + (fine * mix(0.5, 0.85, clamp(0.02 / blur, 0.0, 1.0))) * mix(0.35, 1.0, wear) + (past.r - 0.5) * wear);

	vec2 use = vec2(0.0);
	float low = 0.0;  // how far the street falls here, toward its gutter
#ifdef STREET
	// (No two streets were laid in one year, or of the same stone.)
	color *= mix(0.84, 1.16, own) * mix(vec3(0.96, 1.0, 1.05), vec3(1.05, 1.0, 0.92), fract(own * 7.0));
	vec3 paint = WHITE;
	float laid = 0.0;  // how much paint there is
	float takes = 1.0;  // how much of it tyres and years have taken
	vec2 fuzz = vec2(fwidth(UV.x), fwidth(UV2.x)) + 0.003;
	if (code.x == STRIP) {
		float off = abs(UV.x);
		float to_kerb = UV.y - off;
		float in_lane = 1.6 + UV.y * 0.2 - in_by;  // (a little further out in a wide street: Lanes.WIDER)
		use = traffic(UV.x, in_lane);
		// The gutter: pale concrete along the kerb, dirt and leaves washed into it.
		low = max(1.0 - to_kerb * 0.55, 0.0);
		low *= low * 0.17;
		float gutter = clamp((0.38 - to_kerb) / fuzz.x + 0.5, 0.0, 1.0);
		color = mix(color, vec3(0.23, 0.21, 0.185) * (1.0 + fine * 0.5 + wide * 0.5), gutter * 0.8);
		color *= 1.0 - 0.5 * smoothstep(0.24, 0.0, to_kerb + wide * 0.25) - 0.4 * line_at(to_kerb - 0.38, 0.015, fuzz.x);

		float left_to_go = UV2.y - UV2.x;
		bool out_bound = UV.x * drives > 0.0;  // on the side that drives to its far end
		float ahead = out_bound ? left_to_go : UV2.x;
		int comes_to = out_bound ? code.w >> 4 : code.w & 15;
		float nearest = min(UV2.x, left_to_go);
		int ends = left_to_go < UV2.x ? code.w >> 4 : code.w & 15;
		int kerb = UV.x > 0.0 ? code.y >> 4 : code.y & 15;
		bool bays = (kerb & BAYS) != 0;
		bool bikes = (kerb & BIKES) != 0;
		float edge = UV.y - (bays ? DEEP : 0.0) - (bikes ? RIDE : 0.0) - (kerb == 0 ? 0.55 : 0.0);
		float open = between(nearest, 5.0, 1000.0, fuzz.y);  // (not across the crossings)

		// Bays to park in: older and paler asphalt, a stain of oil where an engine stood, and
		// white lines round them.
		if (bays && to_kerb < DEEP + 0.2) {
			float many = floor((UV2.y - 16.0) / BAY);
			float bay = (UV2.x - (UV2.y - many * BAY) * 0.5) / BAY;
			float inside = step(0.0, bay) * step(bay, many);
			float aside = abs(fract(bay + 0.5) - 0.5) * BAY;
			color *= 1.0 + inside * clamp((DEEP - to_kerb) / fuzz.x + 0.5, 0.0, 1.0) * 0.17;
			vec2 stood = bump_at(vec2((BAY * 0.5 - aside) * 0.6, (to_kerb - 1.05) * 1.2));
			color *= 1.0 - inside * 0.5 * stood.x * stood.y * step(0.4, fract(own * 13.0 + floor(bay) * 0.618));
			float round_it = max(line_at(aside, 0.06, fuzz.y) * step(0.4, to_kerb), line_at(to_kerb - DEEP, 0.06, fuzz.x));
			laid = round_it * step(-0.02, bay) * step(bay, many + 0.02) * step(to_kerb, DEEP + 0.08);
			takes = 1.25;
		}
		// A lane for bicycles, its color bleached by the sun, with arrowheads down it.
		if (bikes) {
			float in_ride = off - edge;
			float strip = between(in_ride, 0.0, RIDE, fuzz.x) * open;
			color = mix(color, to_light(bike_lane.rgb) * (1.0 + fine * 0.5 + (past.r - 0.5) * 1.3), strip * clamp(1.05 - past.g * 0.55, 0.0, 0.85));
			float along = fract(ahead / 13.0) * 13.0 - abs(in_ride - RIDE * 0.5) * 0.8;
			laid = max(laid, step(abs(in_ride - RIDE * 0.5), 0.45) * max(between(along, 2.0, 2.3, fuzz.y), between(along, 2.7, 3.0, fuzz.y)) * open);
			laid = max(laid, line_at(in_ride - RIDE, 0.05, fuzz.x) * open);
		}
		laid = max(laid, line_at(off - edge, kerb == 0 ? 0.05 : 0.07, fuzz.x) * open);
		// Down the middle: two lines where streets are near, dashes between; beside the green
		// of a wide street one on either side.
		float middle = UV.y > 7.9 ? line_at(off - 1.08, 0.06, fuzz.x) * open
				: mix(line_at(UV.x, 0.06, fuzz.x) * line_at(fract(UV2.x / 5.0) * 5.0 - 2.5, 1.3, fuzz.y), line_at(off - 0.13, 0.05, fuzz.x) * open, step(nearest, 17.0));
		if (middle > laid) {
			laid = middle;
			paint = to_light(middle_line.rgb);
		}
		if (nearest < 5.0 && (ends & STOPS) != 0) {
			// The crossing: bars as wide as the gaps between, less two.
			float bars = mix(line_at(fract(UV.x) - 0.5, 0.31, fuzz.x), 0.62, smoothstep(0.4, 1.0, fuzz.x));
			laid = max(laid, bars * between(nearest, 0.5, 3.5, fuzz.y) * step(0.6, to_kerb));
			takes = 0.9;
		}
		if ((comes_to & STOPS) != 0 && ahead < 27.0 && off < edge) {
			laid = max(laid, between(ahead, 4.15, 4.6, fuzz.y) * step(0.28, off));
			if (waiting > 0.0) {
				float box = between(ahead, 5.0, 5.0 + waiting, fuzz.y) * step(0.28, off);
				color = mix(color, vec3(0.3, 0.052, 0.036) * (1.0 + fine * 0.5 + past.r - 0.5), box * clamp(1.15 - past.g * 0.6, 0.0, 0.9));
				laid = max(laid, line_at(ahead - 5.0 - waiting, 0.07, fuzz.y) * step(0.28, off));
			}
			float back = ahead - 7.5 - waiting;
			back -= back > 6.0 ? 11.0 : 0.0;
			if (back > -0.3 && back < 4.7) {
				laid = max(laid, arrow((off - in_lane) * (out_bound == (UV.x > 0.0) ? 1.0 : -1.0), back, comes_to, fuzz));
			}
		}
	} else if (code.x == MEETING) {
		vec2 in_from = max(UV2 - abs(UV), 0.0);  // from the kerb lines of the two streets
		vec2 lanes = 1.6 + UV2 * 0.2 - in_by;
		fuzz = vec2(fwidth(UV.x), fwidth(UV.y)) + 0.003;
		// Straight on, and round the corners: rubber where wheels turn.
		vec2 on = traffic(UV.x, lanes.x) * ((code.w & 12) == 12 ? 1.0 : 0.3) + traffic(UV.y, lanes.y) * ((code.w & 3) == 3 ? 1.0 : 0.3);
		float corner = length(in_from);
		vec2 turns = traffic(corner, UV2.x - lanes.x) + traffic(corner, UV2.x + lanes.x);
		use = min(on, 1.0) * 0.55;
		color *= 1.0 - min(turns.x, 1.0) * (0.06 + fine * 0.3) - turns.y * 0.03;
		float edge = min(in_from.x, in_from.y);
		if (code.y == SLABS) {
			// Slabs of concrete, each a shade of its own, with tar between them.
			vec2 slab = UV / 3.1 + 0.5;
			vec2 each = floor(slab);
			vec2 joint = abs(fract(slab + 0.5) - 0.5) * 3.1;
			color *= vec3(1.42, 1.36, 1.22) * (0.92 + 0.16 * fract(each.x * 0.618 + each.y * 0.382 + own));
			color *= 1.0 - 0.62 * max(line_at(joint.x, 0.03, fuzz.x), line_at(joint.y, 0.03, fuzz.y));
		} else if (code.y == NET) {
			// A yellow net: nobody stands here.
			float across_it = fuzz.x + fuzz.y;
			vec2 net = abs(fract(vec2(UV.x + UV.y, UV.x - UV.y) / 3.0) - 0.5) * 3.0;
			vec2 inside = UV2 - 0.7 - abs(UV);
			laid = max(max(line_at(net.x, 0.1, across_it), line_at(net.y, 0.1, across_it)), max(line_at(inside.x, 0.09, fuzz.x), line_at(inside.y, 0.09, fuzz.y)));
			laid *= step(-0.1, min(inside.x, inside.y));
			paint = vec3(0.68, 0.4, 0.05);
			takes = 0.8;
		} else if (code.y == MURAL) {
			// A sun with its rays and a ring of waves round it, painted by the neighbours.
			float out_from = length(UV);
			float turn = atan(UV.y, UV.x);
			float haze = fuzz.x + fuzz.y;
			float reach = 5.1 + 0.42 * cos(turn * 8.0);
			float ray = clamp(sin(turn * 8.0) * out_from / (8.0 * haze) + 0.5, 0.0, 1.0);
			paint = mix(vec3(0.72, 0.2, 0.13), vec3(0.72, 0.6, 0.42), ray);
			paint = mix(paint, vec3(0.05, 0.33, 0.33), line_at(out_from - 3.5 - 0.3 * sin(turn * 12.0), 0.42, haze));
			paint = mix(paint, WHITE, line_at(out_from - 1.75, 0.16, haze));
			paint = mix(paint, vec3(0.75, 0.42, 0.06), line_at(out_from, 1.6, haze));
			paint = mix(paint, WHITE, line_at(out_from - reach, 0.12, haze));
			laid = line_at(out_from, reach + 0.1, haze) * 0.86;
			takes = 1.1;
		} else {
			// Dots that show the way round the corner.
			laid = line_at(corner - UV2.x, 0.06, fuzz.x + fuzz.y) * step(0.5, fract((in_from.x - in_from.y) * 0.55)) * step(1.5, edge) * step(0.35, own);
		}
	} else {
		color *= 0.8;
	}
#else
	if (ribbon) {
		use = traffic(UV.x, lane);
	}
#endif
	// (Polished in the two tracks of the wheels, oily between them, and more so here than there.)
	use *= wear * clamp(0.8 + wide * 0.3 + fine * 0.6, 0.3, 1.0);
	color *= 1.0 + use.x * (0.26 - fine * 0.3) - use.y * 0.26;
#ifdef STREET
	// (Paint goes where the tyres go, and where the asphalt under it has gone.)
	color = mix(color, paint * (1.0 + fine * 0.35), laid * clamp(1.3 - takes * (past.g * 0.75 + use.x * 0.4 + max(fine, 0.0) * 0.9), 0.06, 0.96));
#else
	color = mix(color, color * 0.62, (1.0 - wear) * smoothstep(0.02, 0.24, fine + wide * 0.4));
#endif

	// (Tyres dry the lanes they run in first. What stands in the low places goes last, from
	// its edges in.)
	// (Its edge follows the grit: not a cloud, but damp in the pores of the stone.)
	float wet = wet_at(clamp(wide * 0.35 + 0.5 + use.x * 0.35 - low * 1.5 + fine * 0.7 * clamp(0.03 / blur, 0.0, 1.0), 0.0, 1.0));
	float shore = mix(0.4, 0.07, smoothstep(0.1, 0.9, city_wet));
	float puddle = smoothstep(shore, shore + mix(0.17, 0.32, air_now.x), -wide + low + use.x * 0.04) * smoothstep(0.02, 0.15, city_wet);
	float flood = 0.0;
	vec2 lap = vec2(0.0);
	if (city_flood > 0.01) {
		// (From the gutters in. It is brown, and hides what is painted under it.)
		flood = smoothstep(0.0, 0.35, flooded_at(world) * 1.35 - 0.35 + low * 2.0 - wide * 0.5);
		puddle = max(puddle, flood);
		color = mix(color, vec3(0.04, 0.037, 0.029), flood * 0.97);
		// (Small waves run over it, and are what tells water from a wet road.)
		vec2 ran = at * vec2(3.3, 3.9) + wide * 2.0;
		ran += 1.1 * sin(ran.yx * 0.37 + TIME * vec2(0.7, 0.9));
		lap = vec2(sin(ran.x + ran.y * 0.6 - TIME * 2.6) + 0.6 * sin(ran.x * 2.3 - ran.y * 1.7 + TIME * 3.4), cos(ran.y * 1.4 + ran.x * 0.5 + TIME * 2.1) + 0.6 * sin(ran.y * 2.9 + ran.x + TIME * 3.9));
		lap *= flood * 0.05 * clamp(0.12 / blur, 0.0, 1.0);
	}
	ROUGHNESS = mix(mix(0.92, 0.42, wet), 0.04, puddle);
	SPECULAR = mix(mix(0.35, 0.6, wet), 1.0, puddle);
	color *= 1.0 - max(wet * 0.35, puddle * 0.35) - puddle * 0.2;
	vec3 shine = vec3(0.0);
	vec3 toward = normalize(world - CAMERA_POSITION_WORLD);
	vec2 rings = vec2(0.0);
	if (puddle > 0.1 && air_now.x > 0.05 && blur < 0.05) {
		rings = rings_at(at) * puddle;
	}
#ifdef HIGH
	vec2 bump = (texture(relief, at * 1.4).xy - 0.5) * 0.45 * (1.0 - puddle);
	bump += rings * 0.35 + lap;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz);
	// (There the lamps near you are lights; this is for the rest, down the street, and for
	// what the shops and signs throw.)
	float drawn_lamps = mix(0.65, 1.0, smoothstep(90.0, 150.0, distance(world, CAMERA_POSITION_WORLD)));
#else
	float drawn_lamps = 1.0;
	if (city_wet > 0.05) {
		float edge = pow(1.0 - clamp(-toward.y, 0.0, 1.0), 5.0);
		shine = mirrored(reflect(toward, normalize(vec3(rings.x * 0.35 + lap.x, 1.0, rings.y * 0.35 + lap.y))), 0.3) * max(0.03 + 0.8 * edge + flood * (0.12 + (lap.x + lap.y) * 0.8), 0.0) * mix(wet * 0.6, mix(0.9, 0.5, clamp(blur * 6.0, 0.0, 1.0)), puddle);
	}
#endif
	if (air_now.y > 0.02) {
		// Far down a hot road the air over it throws the sky back, and it trembles.
		float graze = -toward.y + sin(TIME * 2.3 + at.x * 0.5 + at.y * 0.4) * 0.0025 + wide * 0.006;
		float mirage = (1.0 - smoothstep(0.012, 0.028, graze)) * air_now.y * 0.8;
		color *= 1.0 - mirage;
		shine += mirrored(reflect(toward, vec3(0.0, 1.0, 0.0)), 0.3) * mirage;
	}
#ifdef STREET
	if (city_night > 0.02 && city_wet > 0.05) {
		// What shines beside the street stands on its head in it, drawn out long toward you: where
		// the eye's ray goes from here it passes over the map of that, at five heights.
		// (What is rough about the asphalt scatters it.)
		float run = max(length(toward.xz), 0.001);
		vec2 way = toward.xz / run;
		float each = run / max(-toward.y, 0.03);  // (how far it goes for a meter up)
		vec2 from = at + vec2(-way.y, way.x) * (fine * 1.6 + lap.x * 6.0) * (1.0 - 0.7 * puddle) + (rings + lap) * 3.0;
		// (Near enough to each other that what they find runs together into one long streak.)
		each *= 1.0 + fine * 0.5;
		vec3 seen = vec3(0.0);
		for (float high = 1.0; high < 5.5; high += 1.0) {
			seen += shines_at(from + way * min(each * high * (0.7 + high * 0.14), 16.0 + high * 7.0));
		}
		seen *= 0.62;
		float flat_on = 1.0 - clamp(-toward.y, 0.0, 1.0);
		shine += seen * city_night * mix(wet * 0.55, 0.9, puddle) * (0.1 + 0.9 * flat_on * flat_on * flat_on) * (1.0 - 0.4 * flood);
	}
#endif
	if (city_night > 0.02) {
		// (A wet street is dark, and gives back the lamps' own color: the more, the flatter you
		// look along it.)
		float glint = 0.4 + 2.0 * pow(1.0 - clamp(-toward.y, 0.0, 1.0), 4.0);
		vec3 lit = lamps_at(world) * city_night * drawn_lamps;
#ifdef STREET
		// (Under a lamp it is bright and between two of them dark: a film sees more of that than
		// the map has.)
		lit *= 0.3 + 1.1 * max(lit.r, max(lit.g, lit.b));
#endif
		shine += lit * (color * 3.4 * (1.0 - 0.72 * max(wet, puddle)) + max(wet, puddle) * glint * (0.03 + 0.15 * puddle) * (1.0 - 0.5 * flood) * max(1.0 + (lap.x + lap.y) * 5.0, 0.0));
	}
	ALBEDO = to_screen(color);
	EMISSION = to_screen(shine);
}
