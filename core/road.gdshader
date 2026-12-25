shader_type spatial;
// Asphalt, the city's streets and the roads outside it: fine grit, lanes worn pale by tyres
// with a darker line of oil between, bays to park in along the kerb, a gutter, manholes,
// mended patches, cracks sealed with tar, and puddles in the rain that have the sky in them.
// Two texture reads a pixel, a third at night for the lamps, and on HIGH one for relief.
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
#else
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
#endif
uniform float worn = 1.0;  // 0 for the paint on the road (as is a point whose UV.y is -1)
uniform float pitch = 0.0;  // the city's streets: from one's middle to the next's (m)
uniform float half_width = 6.0;
uniform float lane = 2.8;  // from the middle of the road to the middle of a lane
uniform bool ribbon = false;  // a road of its own: UV.x is meters from its middle, UV.y how far that is to its kerb (0: it has none)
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
vec2 traffic(float across, float lane_at) {
	float off = abs(across) - lane_at;
	float wheel = (abs(off) - 0.78) / 0.32;
	float drip = off / 0.34;
	return vec2(exp(-wheel * wheel), exp(-drip * drip));
}

void fragment() {
	float wear = UV.y < -0.5 ? 0.0 : worn;
	vec2 at = world.xz;
	float fine = texture(grain, at * 1.4).r - 0.5;
	vec3 marks = texture(grain, at * 0.061).rgb;
	float wide = marks.g - 0.5;
	float blur = fwidth(at.x) + fwidth(at.y) + 0.004;
	float slope = max(fwidth(marks.g), 0.0001);
	vec3 color = to_light(tint.rgb) * COLOR.rgb * (1.0 + (fine * mix(0.5, 0.85, clamp(0.02 / blur, 0.0, 1.0)) + wide * 0.3) * mix(0.35, 1.0, wear));

	vec2 use = vec2(0.0);
	if (ribbon) {
		use = traffic(UV.x, lane + max(UV.y - 6.0, 0.0) * 0.2);  // (a little further out in a wide street: Lanes.WIDER)
	} else if (pitch > 0.0) {
		vec2 g = at - pitch * floor(at / pitch + 0.5);
		vec2 on = step(abs(g), vec2(half_width));
		use = (traffic(g.x, lane) * on.x + traffic(g.y, lane) * on.y) * (1.0 - on.x * on.y * 0.6);
	}
	use *= wear * (0.75 + wide);
	color *= 1.0 + use.x * 0.2 - use.y * 0.2;

	float lines = 0.0;
	float low = 0.0;  // how far the street falls here, toward its gutter
	if (wear > 0.5) {
		// Where the road was dug up and mended: newer, darker asphalt with a ragged edge, long
		// ways along the street more often than square.
		vec2 plot = floor(at / vec2(13.0, 11.0));
		vec2 luck = dice(plot);
		if (luck.x > 0.7) {
			vec2 reach = luck.y > 0.5 ? vec2(0.7 + luck.x, 3.6) : vec2(4.6, 0.6 + luck.x);
			vec2 in_plot = at - (plot + 0.5) * vec2(13.0, 11.0) - (luck.yx - 0.5) * vec2(3.0, 2.0);
			vec2 to_edge = reach - abs(in_plot);
			float inside = min(to_edge.x, to_edge.y) + fine * 0.05;
			color *= 1.0 - smoothstep(-blur, blur + 0.03, inside) * (0.1 + luck.y * 0.1);
			lines = (1.0 - smoothstep(0.015, 0.035 + blur, abs(inside))) * clamp(0.05 / blur, 0.0, 1.0) * 0.5;
		}
		// Manholes, one here and there in a lane.
		vec2 cell = floor(at / 19.0);
		vec2 lid = at - (cell + 0.3 + dice(cell + 7.0) * 0.4) * 19.0;
		float out_from = length(lid);
		if (out_from < 0.5 && pitch + UV.y > 0.0) {
			float iron = 1.0 - smoothstep(0.36 - blur, 0.36 + blur, out_from);
			float studs = step(0.5, fract(lid.x * 9.0)) * step(0.5, fract(lid.y * 9.0)) * clamp(1.0 - blur * 12.0, 0.0, 1.0);
			color = mix(color, vec3(0.045, 0.043, 0.042) * (1.0 + studs * 0.7), iron * 0.8);
			lines = max(lines, (1.0 - smoothstep(0.02, 0.04 + blur, abs(out_from - 0.38))) * 0.8);
		}
		if (UV.y > 0.0 && abs(UV.x) < UV.y + 0.1) {
			// The gutter: pale concrete along the kerb, dirt and leaves washed into it.
			float to_kerb = UV.y - abs(UV.x);
			low = exp(-max(to_kerb, 0.0) * 1.6) * 0.17;
			float gutter = 1.0 - smoothstep(0.38 - blur, 0.38 + blur, to_kerb);
			color = mix(color, vec3(0.2, 0.185, 0.165) * (1.0 + fine * 0.5 + wide * 0.5), gutter * 0.75);
			color *= 1.0 - 0.45 * smoothstep(0.22, 0.0, to_kerb + wide * 0.2);
			lines = max(lines, (1.0 - smoothstep(0.01, 0.02 + blur, abs(to_kerb - 0.38))) * 0.5);
			// Bays to park in, on one side or both: older and paler asphalt with a seam along
			// it, a stain of oil where an engine stood, and worn white lines between them.
			const float BAY = 6.0;
			const float DEEP = 2.0;
			float sides = fract(UV2.y * 7.31);
			float bays = floor((UV2.y - 20.0) / BAY);
			float bay = (UV2.x - (UV2.y - bays * BAY) * 0.5) / BAY;
			if (bays > 1.0 && bay > -0.05 && bay < bays + 0.05 && to_kerb < 2.8 && (sides < 0.4 || (sides < 0.7) == (UV.x > 0.0))) {
				float aside = abs(fract(bay + 0.5) - 0.5) * BAY;
				float strip = 1.0 - smoothstep(DEEP - blur, DEEP + blur, to_kerb);
				color *= 1.0 + strip * 0.16;
				vec2 stood = vec2(BAY * 0.5 - aside, to_kerb - 1.05) * vec2(0.8, 1.7);
				color *= 1.0 - 0.42 * exp(-dot(stood, stood) * (2.0 - wide * 4.0)) * step(0.45, dice(vec2(floor(bay), UV2.y)).x);
				float line = min(max(aside - 0.05, to_kerb - DEEP), max(abs(to_kerb - DEEP) - 0.05, aside - 0.5));
				float paint = (1.0 - smoothstep(-blur * 0.5, blur * 0.5, line)) * step(0.4, to_kerb) * min(1.0, 0.1 / blur);
				color = mix(color, vec3(0.56, 0.55, 0.5), paint * clamp(0.78 + fine * 1.2 + wide * 0.8, 0.0, 1.0));
			}
			// Where one strip of asphalt was laid against the next, and across the street, now and
			// then, where one day's work ended.
			float stretch = UV2.x / 14.0 + sides;
			float across = abs((fract(stretch) - 0.5) * 14.0 + wide * 0.5);
			lines = max(lines, (1.0 - smoothstep(0.02, 0.035 + blur, across)) * step(0.5, dice(vec2(floor(stretch), UV2.y)).y) * clamp(0.05 / blur, 0.0, 1.0) * 0.7);
			lines = max(lines, (1.0 - smoothstep(0.012, 0.024 + blur, abs(abs(UV.x) - 1.25 + wide * 0.14))) * clamp(0.04 / blur, 0.0, 1.0) * 0.6);
		}
		// Here and there long cracks that wander, sealed with a band of tar: where the wide marks
		// are just this dark (half way between two shades of its 256, or a flat spot is all crack).
		float some = smoothstep(0.95, 1.45, sin(at.x * 0.13 + 1.7 * sin(at.y * 0.05)) + 0.6 * sin(at.y * 0.11 + 1.0));
		float level = abs(marks.g - 0.4412) * blur / slope;
		float sealed = (1.0 - smoothstep(0.015, 0.04 + blur, level)) * some * clamp(0.05 / blur, 0.0, 1.0);
		color *= 1.0 - sealed * 0.24;
	}
	float crack = smoothstep(0.86, 1.0, marks.b) * smoothstep(-0.02, 0.06, wide);
	color *= 1.0 - max(crack * 0.7, lines) * 0.45 * wear;
	// (Paint on a road wears through where the tyres go.)
	color = mix(color, color * 0.62, (1.0 - wear) * smoothstep(0.02, 0.24, fine + wide * 0.4));

	// (Tyres dry the lanes they run in first. What stands in the low places goes last, from
	// its edges in.)
	float wet = wet_at(clamp(wide * 1.6 + 0.5 + use.x * 0.25, 0.0, 1.0));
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
	float drawn_lamps = mix(0.4, 1.0, smoothstep(90.0, 150.0, distance(world, CAMERA_POSITION_WORLD)));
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
	if (city_night > 0.02) {
		// (A wet street is dark, and gives back the lamps' own color: the more, the flatter you
		// look along it.)
		float glint = 0.4 + 2.0 * pow(1.0 - clamp(-toward.y, 0.0, 1.0), 4.0);
		vec3 lit = lamps_at(world) * city_night * drawn_lamps;
		shine += lit * (color * 2.6 * (1.0 - 0.5 * max(wet, puddle)) + max(wet, puddle) * glint * (0.03 + 0.15 * puddle) * (1.0 - 0.5 * flood) * max(1.0 + (lap.x + lap.y) * 5.0, 0.0));
	}
	ALBEDO = to_screen(color);
	EMISSION = to_screen(shine);
}
