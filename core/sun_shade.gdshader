shader_type spatial;
#ifdef THIN
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#else
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#endif
// Draws a piece of the map of the shade (core/sun_shade.gd): everything that throws some is one
// flat piece, drawn out as far as its shade goes, and each point of it works out how high the
// shade reaches there. Of what is solid the highest one stays (DEPTH). What is THIN takes from
// the light that comes through: trees, awnings, a village's houses.
//
// Of each one the matrix says: [0].xz and [2].xz half of it across and along, on the ground;
// [3].xz its middle; [1] where it begins, how high it is (m) and how dark; [0].y what it is.

const float BOX = 0.0;
const float CROWN = 1.0;
const float PALM = 2.0;
const float OWN = 5.0;  // (SunShade.OWN)
const float GROUND = 3.0;  // where there is nothing else

uniform vec4 piece = vec4(0.0, 0.0, 1.0, 1.0);  // of the ground: its corner, how big (m)
uniform vec4 on_map = vec4(0.0, 0.0, 1.0, 1.0);  // the same on the map, of its size
uniform vec3 sun = vec3(1.0, 0.0, 1.0);  // which way it is on the ground, and how steep
uniform float texel = 0.5;

varying vec2 at;
varying flat vec4 halves;
varying flat vec4 stands;  // its middle, half of its width seen from the sun, its dice
varying flat vec4 what;

void vertex() {
	halves = vec4(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz);
	what = vec4(MODEL_MATRIX[1].xyz, MODEL_MATRIX[0].y);
	vec2 middle = MODEL_MATRIX[3].xz;
	vec2 side = vec2(-sun.y, sun.x);
	float along = abs(dot(halves.xy, sun.xy)) + abs(dot(halves.zw, sun.xy));
	float wide = abs(dot(halves.xy, side)) + abs(dot(halves.zw, side));
	stands = vec4(middle, wide, MODEL_MATRIX[3].y);
	vec2 corner = UV;
	if (what.w == GROUND) {
		at = piece.xy + corner * piece.zw;
	} else {
		// (Drawn out away from the sun; no more of it than lies on the piece.)
		float edge = 1.2 + 2.0 * texel + what.y / sun.z * 0.026;
		vec4 box = vec4(-along - (what.y + 4.0) / sun.z - edge, -wide - edge, along - what.x / sun.z + edge, wide + edge);
		vec2 to_piece = piece.xy + piece.zw * 0.5 - middle;
		vec2 half_piece = piece.zw * 0.5;
		vec2 there = vec2(dot(to_piece, sun.xy), dot(to_piece, side));
		vec2 reach = vec2(dot(half_piece, abs(sun.xy)), dot(half_piece, abs(side)));
		box.xy = max(box.xy, there - reach);
		box.zw = max(min(box.zw, there + reach), box.xy);
		vec2 on = mix(box.xy, box.zw, corner);
		at = middle + sun.xy * on.x + side * on.y;
	}
	POSITION = vec4((on_map.xy + (at - piece.xy) / piece.zw * on_map.zw) * 2.0 - 1.0, 0.5, 1.0);
}

// What the screen gets for a color goes there and back between light and what a screen shows, and
// not quite the same way: this comes out as it was.
vec3 as_it_is(vec3 what_for) {
	vec3 light = pow((what_for + 0.055) / 1.055, vec3(2.4));
	vec3 a = what_for;
	for (int i = 0; i < 3; i++) {
		a -= (a * (a * (a * 0.305306011 + 0.682171111) + 0.012522878) - light) / (a * (a * 0.915918033 + 1.364342222) + 0.012522878);
	}
	return clamp(a, vec3(0.0), vec3(1.0));
}

float lump(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	vec4 q = fract(sin(vec4(dot(cell, vec2(12.71, 31.17)), dot(cell + vec2(1.0, 0.0), vec2(12.71, 31.17)), dot(cell + vec2(0.0, 1.0), vec2(12.71, 31.17)), dot(cell + 1.0, vec2(12.71, 31.17)))) * 4375.85);
	return mix(mix(q.x, q.y, f.x), mix(q.z, q.w, f.x), f.y);
}

// From a place toward the sun: how far it is to the thing and out of it again (m along the ground).
// To its side it is as at its edge.
vec2 through(vec2 from, float beside) {
	vec2 off = from - stands.xy;
	vec2 side = vec2(-sun.y, sun.x);
	off -= side * sign(dot(off, side)) * max(beside + 0.01, 0.0);
	vec2 place = vec2(dot(off, halves.xy) / dot(halves.xy, halves.xy), dot(off, halves.zw) / dot(halves.zw, halves.zw));
	vec2 way = vec2(dot(sun.xy, halves.xy) / dot(halves.xy, halves.xy), dot(sun.xy, halves.zw) / dot(halves.zw, halves.zw));
	way += (step(vec2(0.0), way) * 2.0 - 1.0) * 0.00001;
	vec2 one = (-1.0 - place) / way;
	vec2 other = (1.0 - place) / way;
	vec2 from_it = min(one, other);
	vec2 to = max(one, other);
	return vec2(max(from_it.x, from_it.y), min(to.x, to.y));
}

// How far in behind the wall the sun is on a house has no shade of its own: a wall asks there
// (sunlight.gdshaderinc, sun_on) what else throws some on it.
float own(vec2 way) {
	return min(OWN, (way.y - way.x) * 0.5);
}

void fragment() {
	vec2 inside = min(at - piece.xy, piece.xy + piece.zw - at);
	if (min(inside.x, inside.y) < 0.0) {
		discard;
	}
	float beside = abs(dot(at - stands.xy, vec2(-sun.y, sun.x))) - stands.z;
#ifdef THIN
	float dark;
	if (what.w == BOX) {
		vec2 way = through(at, beside);
		float from = max(way.x, what.x / sun.z);
		float to = min(way.y, what.y / sun.z);
		float soft = max(0.12 + from * 0.012, texel * 0.5);
		dark = smoothstep(-soft, soft, to - from) * smoothstep(soft, -soft, beside);
		if (what.x < 0.5 && way.x < 0.0) {
			dark *= step(own(way), way.y);
		}
	} else {
		// A crown: as round as it is from the side the sun sees, laid down on the ground.
		float high = (what.x + what.y) * 0.5 / sun.z;
		float tall = (what.y - what.x) * 0.5 / sun.z;
		float reach = length(halves.xy);
		vec2 off = at - stands.xy + sun.xy * high;
		vec2 on = vec2(dot(off, sun.xy) / length(vec2(reach, tall)), dot(off, vec2(-sun.y, sun.x)) / reach);
		float out_from = length(on);
		if (what.w == PALM) {
			float frond = cos(atan(on.y, on.x) * 9.0 + stands.w * 6.28) * 0.5 + 0.5;
			dark = smoothstep(1.02, 0.86, out_from) * mix(1.0, smoothstep(0.05, 0.45, frond), smoothstep(0.2, 0.75, out_from));
		} else {
			float ragged = lump(at * 0.8 + stands.w * 91.0);
			dark = smoothstep(1.04, 0.88, out_from + (ragged - 0.5) * 0.35);
			// (Spots of sun, where leaves leave room for it.)
			dark *= 1.0 - 0.75 * smoothstep(0.62, 0.76, lump(at * 1.15 + stands.w * 57.0)) * step(texel, 1.0);
		}
	}
	ALBEDO = as_it_is(vec3(1.0 - dark * what.z, 1.0, 1.0));
#else
	float reaches = -4.0;
	if (what.w != GROUND) {
		vec2 way = through(at, beside);
		float off = max(way.x, 0.0);
		reaches = what.y - off * sun.z;
		// (Softer the further off what throws it is. Wider than the thing by a hand, or the sun would
		// come in between two houses that stand wall to wall.)
		float soft = max(0.1 + off * 0.01, texel * 0.4);
		float in_it = 0.12 - beside;
		reaches = min(reaches, 0.5 + (in_it > 0.0 ? in_it * 100.0 : in_it / soft * 0.5));
		// Nor does it begin before the wall the sun is on.
		reaches = min(reaches, way.y > 0.3 ? 0.5 + (way.y - 0.3) * 40.0 : (way.y - 0.15) / 0.3);
		if (way.x < 0.0 && way.y < own(way)) {
			reaches = -4.0;
		}
		reaches = max(reaches, -4.0);
	}
	ALBEDO = as_it_is(vec3(1.0, clamp((reaches + 4.0) / 260.0, 0.0, 1.0), clamp((reaches + 4.0) / 16.0, 0.0, 1.0)));
	DEPTH = 0.001 + (reaches + 4.0) / 300.0;
#endif
}
