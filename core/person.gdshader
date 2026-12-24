shader_type spatial;
// People. One mesh, one material and one draw each: what a point is (skin, shirt, hair...)
// comes with the mesh, what colour that is with the person's own material. (Not as instance
// uniforms: the phone's renderer has room for sixteen people's, and whoever is past that is
// black in a browser.) Eyes, a collar, buttons and
// pockets are painted here, by where a point is on a body standing still, so they are as
// sharp as the screen and cost no triangles. See core/body_mesh.gd.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/lamps.gdshaderinc"

global uniform float city_night;
#include "res://core/after_dark.gdshaderinc"

uniform vec4 skin_color : source_color = vec4(0.6, 0.4, 0.3, 1.0);
uniform vec4 top_color : source_color = vec4(0.2, 0.3, 0.6, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.1, 0.1, 0.2, 1.0);
uniform vec4 hair_color : source_color = vec4(0.05, 0.03, 0.02, 1.0);
uniform vec4 shoe_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 cloth_color : source_color = vec4(0.3, 0.2, 0.4, 1.0);
// x: how the top is made (0 T-shirt, 1 shirt, 2 open jacket, 3 uniform, 4 stripes, 5 a
// medic's scrubs, 6 a firefighter's coat, 7 a shirt with big leaves on it, 8 two colors),
// y: beard, z: how full the lips are drawn, w: hair clipped short at the sides and neck.
uniform vec4 looks = vec4(0.0);
// Whose face it is, each from -1 to 1: x how broad the jaw is, y how big the nose, z how big
// the eyes; w how old they are, from 0 to 1.
uniform vec4 features = vec4(0.0);
// What the face shows: x the corners of the mouth (up is positive), y the inner ends of the
// brows (up), z the lids (wider), w how far the mouth is open.
uniform vec4 mood = vec4(0.0);
// x, y: where they look, from -1 to 1 (to their left, up), z: they speak (under 1: by turns
// with somebody else), w: the eyes are shut.
uniform vec4 eyes = vec4(0.0);
uniform float hairline = 1.0; // 0: there is no hair for the forehead to go over into

#ifdef DRESSED
// What only somebody dressed piece by piece needs (core/clothes.gd: you).
uniform float pattern = 0.0; // 1 stripes, 2 dots, 3 checks, 4 a sunset on the chest, 5 leaves
uniform vec4 pattern_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 under_color : source_color = vec4(0.88, 0.86, 0.83, 1.0); // the top under an open jacket
uniform vec4 frame_color : source_color = vec4(0.05, 0.05, 0.05, 1.0); // of glasses
// Tattoos: how far a place is from the edge of the ink (0.5 on it), 4 x 4 drawings.
uniform sampler2D motifs : filter_linear, repeat_disable, hint_default_black;
uniform vec4 inked = vec4(0.0); // which of them, from 1: left arm, right arm, back, neck
#endif

const float SKIN = 0.0;
const float FACE = 1.0;
const float TOP = 2.0;
const float BOTTOM = 3.0;
const float HAIR = 4.0;
const float SHOE = 5.0;
const float SOLE = 6.0;
const float CLOTH = 7.0;
const float FRAME = 9.0;

varying vec3 world;
varying flat vec2 alive; // how far the eyes are shut and the mouth is open, just now

void vertex() {
	if (floor(UV2.y) == FACE) {
		// A blink every few seconds and a mouth that goes with the talking need nobody's
		// script: everyone has their own time for it.
		float own = fract(dot(features, vec4(3.17, 5.31, 7.13, 11.7)) + dot(hair_color.rgb, vec3(31.0)));
		float blink = 1.0 - smoothstep(0.3, 1.0, abs(fract(TIME * (0.2 + 0.09 * own) + own * 7.0) - 0.5) / 0.028);
		float turn = eyes.z > 0.8 ? 1.0 : smoothstep(-0.1, 0.1, sin(TIME * 0.9 + own * 40.0));
		float word = (0.5 + 0.5 * sin(TIME * 19.0 + own * 9.0)) * (0.35 + 0.65 * abs(sin(TIME * 5.3 + own * 5.0)));
		alive = vec2(max(blink, eyes.w), max(mood.w, step(0.1, eyes.z) * turn * word));
		// Along the normals, so it goes with the head however that is held.
		vec3 p = vec3(abs(UV.x), UV.y, UV2.x);
		float jaw = smoothstep(1.605, 1.565, p.y) * smoothstep(1.522, 1.535, p.y) * smoothstep(0.015, 0.045, p.x) * smoothstep(0.02, -0.02, p.z);
		float cheek = exp(-pow(length(vec2(p.x - 0.050, p.y - 1.606)) / 0.020, 2.0)) * step(p.z, -0.02);
		float nose = smoothstep(0.022, 0.014, p.x) * smoothstep(1.585, 1.600, p.y) * smoothstep(1.660, 1.625, p.y) * step(p.z, -0.05);
		VERTEX += NORMAL * (0.0042 * features.x * jaw + (0.0018 * features.z + 0.0012 * max(mood.x, 0.0) - 0.0026 * features.w) * cheek + 0.0028 * features.y * nose);
	} else {
		alive = vec2(0.0);
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 inside a shape whose edge is at `d` = 0 (m, negative inside), smooth over a pixel.
float inside(float d, float pixel) {
	return clamp(0.5 - d / pixel, 0.0, 1.0);
}

float oval(vec2 p, vec2 middle, vec2 size) {
	return (length((p - middle) / size) - 1.0) * min(size.x, size.y);
}

float block(vec2 p, vec2 middle, vec2 size) {
	vec2 d = abs(p - middle) - size;
	return max(d.x, d.y);
}

// A soft line from `a` to `b`: 1 on it, 0 from `wide` on.
float fold(vec2 p, vec2 a, vec2 b, float wide) {
	vec2 along = b - a;
	float far = length(p - a - along * clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0));
	return 1.0 - smoothstep(0.0, wide, far);
}

float uneven(float x) {
	float at = floor(x);
	float on = fract(x);
	return mix(fract(sin(at * 12.99) * 4375.85), fract(sin((at + 1.0) * 12.99) * 4375.85), on * on * (3.0 - 2.0 * on));
}

vec3 with_face(vec3 color, vec3 p, float pixel) {
	vec2 front = vec2(abs(p.x), p.y);
	vec3 skin = skin_color.rgb;
	float woman = step(0.5, looks.z);
	float age = features.w;
	float shut = alive.x;
	float open = alive.y;
	// Warmer over the cheeks and on the tip of the nose.
	float warm = exp(-pow(length(front - vec2(0.045, 1.610)) / 0.019, 2.0)) + 0.6 * exp(-pow(length(front - vec2(0.0, 1.607)) / 0.011, 2.0));
	color = mix(color, color * vec3(1.05, 0.86, 0.82), 0.5 * warm);
	// A beard, thinner towards its edge.
	float ragged = 0.004 * uneven(atan(p.x, -p.z) * 60.0);
	float jaw = smoothstep(1.612, 1.578, p.y + 0.35 * max(0.0, front.x - 0.030) + ragged) + smoothstep(0.0055, 0.001, abs(p.y - 1.5925 - 6.0 * pow(front.x - 0.008, 2.0))) * smoothstep(0.029, 0.023, front.x);
	color = mix(color, hair_color.rgb * 1.1, clamp(jaw, 0.0, 1.0) * looks.y * smoothstep(1.522, 1.545, p.y));

	// The mouth: a line, a lip over it with a dip in the middle, a fuller one under it, and
	// what is seen between them when it opens.
	float width = 0.0225 * (1.0 + 0.13 * max(mood.x, 0.0) - 0.16 * open);
	float u = front.x / width;
	float thick = max(0.0, 1.0 - u * u);
	float parted = 0.0095 * open * thick;
	float line = 1.5785 + 0.0042 * mood.x * (u * u - 0.25) + 0.25 * parted;
	float full = 0.6 + 0.4 * looks.z;
	float upper = p.y - line - 0.0056 * full * sqrt(thick) * (1.0 - 0.28 * exp(-pow(u / 0.18, 2.0)));
	float lower = line - parted - 0.0072 * full * sqrt(thick) - p.y;
	float lips = inside(max(upper, lower), pixel) * step(u, 1.0);
	vec3 lip = skin * mix(vec3(0.84, 0.60, 0.57), vec3(0.90, 0.60, 0.58), woman);
	color = mix(color, lip * (p.y > line ? 0.84 : 1.0 + 0.16 * exp(-pow((p.y - line + parted + 0.0040) / 0.0016, 2.0))), lips * (0.5 + 0.5 * looks.z));
	float gap = inside(max(p.y - line, line - parted - p.y), pixel) * step(u, 1.0) * step(0.02, open);
	color = mix(color, to_screen(p.y > line - 0.0030 ? vec3(0.42, 0.37, 0.31) : vec3(0.022, 0.006, 0.005)), gap);
	color *= 1.0 - 0.55 * inside(abs(p.y - line) - 0.0006, pixel) * (1.0 - smoothstep(0.95, 1.08, u));
	color *= 1.0 - 0.13 * exp(-pow(length((front - vec2(0.0, 1.5640 - parted)) / vec2(0.015, 0.0035)), 2.0));

	// Under the nose, and where its wings go over into the cheek.
	color *= 1.0 - 0.50 * inside(oval(front, vec2(0.0072, 1.5985), vec2(0.0036, 0.0017)), max(pixel, 0.0012));
	color *= 1.0 - 0.22 * fold(front, vec2(0.0172, 1.6095), vec2(0.0162, 1.5985), 0.0030);
	float lined = 0.24 * smoothstep(0.35, 1.0, age);
	color *= 1.0 - (0.05 + lined + 0.14 * max(mood.x, 0.0)) * fold(front, vec2(0.0195, 1.6040), vec2(0.0325, 1.5830), 0.0042);
	color *= 1.0 - lined * 0.8 * (fold(front, vec2(0.0210, 1.6300), vec2(0.0400, 1.6310), 0.0030) + fold(front, vec2(0.0500, 1.6430), vec2(0.0580, 1.6470), 0.0020) + fold(front, vec2(0.0500, 1.6400), vec2(0.0580, 1.6370), 0.0020));
	// The forehead: lines across it with the years or a fright, upright ones between the brows
	// of whoever is angry.
	float wrinkled = max(lined, 0.16 * max(mood.y, 0.0)) * smoothstep(0.042, 0.026, front.x);
	color *= 1.0 - wrinkled * (1.0 - smoothstep(0.0, 0.0016, abs(abs(p.y - 1.6890 + 3.0 * p.x * p.x) - 0.0050)));
	color *= 1.0 - 0.34 * max(-mood.y, 0.0) * fold(front, vec2(0.0052, 1.6600), vec2(0.0062, 1.6720), 0.0020);

	// An eye, in the shade of its socket: from here x is 0 in its middle and grows outwards.
	color *= 1.0 - 0.26 * exp(-pow(length((front - vec2(0.0290, 1.6500)) / vec2(0.0200, 0.0100)), 2.0));
	float size = 1.07 + 0.09 * features.z;
	vec2 e = (front - vec2(0.0315, 1.6432)) / size;
	float across = e.x / 0.0142;
	float y = e.y - 0.0009 * across;
	float arch = max(0.0, 1.0 - across * across);
	float under = -0.0044 * arch;
	float lid = mix(0.0068 * (1.0 + 0.30 * mood.z) * pow(arch, 0.7), under, shut);
	float fine = pixel / size;
	float seen = inside(max(y - lid, under - y), fine) * step(abs(across), 1.0) * (1.0 - step(0.97, shut));
	if (seen > 0.0) {
		vec2 iris = vec2(e.x + eyes.x * 0.0046 * sign(p.x), e.y - 0.0009 - 0.0022 * eyes.y);
		float from = length(iris);
		vec3 own = mix(vec3(0.045, 0.022, 0.012), vec3(0.135, 0.070, 0.030), clamp(0.5 + 0.5 * features.y, 0.0, 1.0));
		vec3 ball = mix(vec3(0.44, 0.40, 0.36), own * mix(1.3, 0.35, smoothstep(0.0040, 0.0062, from)), inside(from - 0.0062, fine));
		ball = mix(ball, vec3(0.006), inside(from - 0.0027, fine));
		ball *= mix(0.55, 1.0, smoothstep(0.0, 0.0034, lid - y));
		ball = mix(ball, vec3(0.95), inside(length(vec2(iris.x * sign(p.x) + 0.0021, iris.y - 0.0021)) - 0.0012, fine));
		color = mix(color, to_screen(ball), seen);
	}
	float lash = inside(abs(y - lid) - mix(0.0007, 0.0012, woman), fine) * (1.0 - smoothstep(0.98, 1.10, abs(across)));
	color = mix(color, to_screen(vec3(0.010, 0.006, 0.005)), 0.85 * lash);
	color *= 1.0 - 0.30 * (1.0 - smoothstep(0.0, 0.0014, abs(y - lid - 0.0036 * (1.0 - 0.7 * shut)))) * smoothstep(1.05, 0.7, abs(across));
	color *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.0012, abs(y - under))) * smoothstep(1.0, 0.8, abs(across));

	// A brow, thickest near the nose.
	float b = (front.x - 0.0315) / 0.0185;
	float over = 1.6638 + 0.0022 * (1.0 - b * b) - 0.0008 * b + 0.0042 * mood.y * (0.35 - 0.65 * b) + 0.0018 * max(mood.z, 0.0);
	float heavy = mix(0.0029, 0.0019, woman) * (1.0 + 0.18 * features.x) * (1.0 - 0.55 * smoothstep(-0.2, 1.0, b)) * smoothstep(-1.25, -0.75, b);
	float brow = inside(abs(p.y - over) - heavy, max(pixel, 0.0013)) * smoothstep(1.04, 0.92, abs(b));
	return mix(color, hair_color.rgb, 0.86 * brow);
}

#ifdef DRESSED
// Skin with drawing number `which` in it; `at` goes from -1 to 1 across the drawing, `fine`
// is a pixel in the same measure.
vec3 tattooed(vec3 skin, vec2 at, float which, float fine) {
	if (which < 0.5 || max(abs(at.x), abs(at.y)) > 1.0) {
		return skin;
	}
	vec2 cell = vec2(mod(which - 1.0, 4.0), floor((which - 1.0) / 4.0));
	float near = textureLod(motifs, (cell + vec2(at.x, -at.y) * 0.5 + 0.5) * 0.25, 0.0).r;
	float soft = clamp(fine * 4.0, 0.05, 0.5);
	return mix(skin, skin * vec3(0.10, 0.13, 0.17), 0.88 * smoothstep(0.5 - soft, 0.5 + soft, near));
}

vec3 printed(vec3 color, vec3 p, float pixel) {
	vec2 at = vec2(abs(p.x) > 0.155 ? atan(p.x - sign(p.x) * 0.2, p.z) * 0.055 : atan(p.x, p.z) * 0.15, p.y);
	vec3 other = pattern_color.rgb;
	if (pattern < 1.5) {
		return mix(color, other, inside(abs(fract(p.y / 0.052) - 0.5) * 0.052 - 0.009, pixel) * step(p.y, 1.44));
	} else if (pattern < 2.5) {
		vec2 cell = vec2(at.x + 0.0225 * mod(floor(p.y / 0.036), 2.0), p.y);
		return mix(color, other, inside(length((fract(cell / vec2(0.045, 0.036)) - 0.5) * vec2(0.045, 0.036)) - 0.0085, pixel));
	} else if (pattern < 3.5) {
		vec2 band = abs(fract(at / 0.062) - 0.5) * 0.062;
		return color * mix(vec3(1.0), other + 0.12, 0.42 * (inside(band.x - 0.011, pixel) + inside(band.y - 0.011, pixel)))
				+ 0.22 * vec3(inside(abs(band.x - 0.026) - 0.0012, pixel) + inside(abs(band.y - 0.026) - 0.0012, pixel));
	} else if (pattern < 4.5) {
		if (p.z > 0.0) {
			return color;
		}
		vec2 q = p.xy - vec2(0.0, 1.285);
		float bars = q.y < 0.012 ? step(0.30 - q.y * 5.0, fract((0.012 - q.y) / 0.0165)) : 1.0;
		color = mix(color, mix(vec3(0.75, 0.10, 0.22), other, clamp(q.y * 9.0 + 0.55, 0.0, 1.0)), inside(length(q) - 0.066, pixel) * bars);
		return mix(color, vec3(0.03, 0.09, 0.13), inside(abs(q.y + 0.072 - 0.004 * sin(p.x * 130.0)) - 0.0028, pixel) * step(abs(p.x), 0.08));
	}
	vec2 cell = at / vec2(0.075, 0.082);
	cell.x += 0.5 * mod(floor(cell.y), 2.0);
	float turn = fract(sin(dot(floor(cell), vec2(12.99, 78.23))) * 43758.5) * 6.283;
	vec2 q = (fract(cell) - 0.5) * vec2(0.075, 0.082);
	q = vec2(q.x * cos(turn) - q.y * sin(turn), q.x * sin(turn) + q.y * cos(turn));
	float leaf = abs(q.x) - 0.011 * (1.0 - pow(q.y / 0.031, 2.0));
	float veins = step(0.22, abs(fract((q.y + abs(q.x) * 1.3) / 0.0085) - 0.5));
	return mix(color, other, inside(leaf, pixel) * step(abs(q.y), 0.031) * veins);
}
#endif

void fragment() {
	float part = floor(UV2.y);
	float shade = clamp((fract(UV2.y) - 0.05) / 0.9, 0.0, 1.0);
	vec3 p = vec3(UV, UV2.x);
	float pixel = max(length(vec2(dFdx(p.y), dFdy(p.y))) + length(vec2(dFdx(p.x), dFdy(p.x))), 0.0002);
	vec2 front = vec2(abs(p.x), p.y);
	bool ahead = p.z < 0.0;
	vec3 color = skin_color.rgb;
	float rough = 0.62;

#ifdef DRESSED
	if (part == SKIN && p.y > 0.9 && front.x > 0.175) {
		// (On the outside of a forearm, the right way up with the arm hanging.)
		color = tattooed(color, vec2(-p.z * sign(p.x) / 0.040, (p.y - 1.030) / 0.056), front.x < 0.196 ? 0.0 : (p.x < 0.0 ? inked.x : inked.y), pixel / 0.04);
	} else if (part == FACE && p.y < 1.53 && p.x > 0.0) {
		color = tattooed(color, vec2(-(p.z - 0.020), p.y - 1.492) / 0.027, inked.w, pixel / 0.027);
	}
#endif
	if (part == SKIN && front.x > 0.14 && p.y < 0.790) {
		// Between the fingers, for when they are too far off to be drawn one by one.
		float across = (p.z + 0.018) / mix(1.0, 0.86, clamp((0.802 - p.y) / 0.085, 0.0, 1.0)) + 0.016;
		color *= 1.0 - 0.35 * inside(abs(fract(across / 0.0187 + 0.5) - 0.5) * 0.0187 - 0.0010, pixel) * step(abs(across - 0.0187), 0.022);
	} else if (part == SKIN && p.y > 1.55) {
		// The hollow of an ear, and the rim round it.
		vec2 ear = vec2(p.z - 0.012, p.y - 1.636);
		color *= 1.0 - 0.34 * smoothstep(1.0, 0.55, length(ear / vec2(0.0085, 0.0170))) - 0.16 * (1.0 - smoothstep(0.0, 0.0018, abs(oval(ear, vec2(0.0), vec2(0.0115, 0.0215)))));
	} else if (part == FACE) {
		// Sideburns and the back of the neck, where the hair is too short to stand out.
		float edge = min(p.z + 0.030 - 0.55 * max(0.0, p.y - 1.672) - 0.35 * max(0.0, 1.650 - p.y), 0.55 * (p.y - 1.618 + 0.66 * max(0.0, p.z)));
		color = mix(color, hair_color.rgb * 1.15, looks.w * 0.88 * smoothstep(-0.004, 0.010, edge));
		if (ahead && p.y > 1.5) {
			color = with_face(color, p, pixel);
		}
		// Nobody's hair begins at a line: it thins out over the last of the skin.
		float ends = 1.6580 - 0.62 * p.z - p.y + 0.005 * uneven(atan(p.x, -p.z) * 23.0) + 0.0035 * uneven(atan(p.x, -p.z) * 120.0);
		color = mix(color, hair_color.rgb, hairline * 0.9 * smoothstep(0.013, 0.000, ends));
	} else if (part == TOP || part == BOTTOM) {
		rough = 0.95;
		color = part == TOP ? top_color.rgb : bottom_color.rgb;
		// Cloth creases where the body bends: at the waist and an elbow, at a knee, over a shoe.
		float bend = part == TOP ? exp(-pow((p.y - 1.09) / 0.07, 2.0)) + step(0.15, front.x) * exp(-pow((p.y - 1.15) / 0.05, 2.0))
				: exp(-pow((p.y - 0.48) / 0.06, 2.0)) + exp(-pow((p.y - 0.11) / 0.05, 2.0)) + 0.8 * exp(-pow((p.y - 0.87) / 0.035, 2.0));
		float crease = 1.0 - abs(sin(p.y * 47.0 - p.x * 19.0 + p.z * 26.0 + 1.1 * sin(p.x * 23.0 + p.y * 9.0)));
		color *= 1.0 - 0.15 * crease * crease * min(bend, 1.0);
		if (part == BOTTOM) {
			color *= 1.0 + 0.14 * exp(-pow((p.y - 0.70) / 0.12, 2.0)) * smoothstep(0.02, 0.07, -p.z);
			color *= 1.0 - 0.3 * inside(abs(p.y - 0.075) - 0.0012, pixel);
#ifndef DRESSED
			if (looks.x > 4.5 && looks.x < 6.5) {
				// A band that shines back in a headlight, round each shin.
				color = mix(color, looks.x > 5.5 ? vec3(0.78, 0.86, 0.2) : vec3(0.72, 0.76, 0.78), inside(abs(p.y - 0.27) - 0.022, pixel));
				color = mix(color, vec3(0.8, 0.82, 0.82), inside(abs(p.y - 0.27) - 0.009, pixel));
			}
#endif
		} else {
			float torso = step(front.x, 0.15);
			float style = floor(looks.x + 0.5);
#ifdef DRESSED
			vec3 under = under_color.rgb;
			if (pattern > 0.5) {
				if (style == 2.0) {
					under = printed(under, p, pixel);
				} else {
					color = printed(color, p, pixel);
				}
			}
#else
			const vec3 under = vec3(0.72, 0.70, 0.66);
#endif
#ifndef DRESSED
			// (What only those in the street wear; for somebody dressed piece by piece 5 is nothing.)
			if (style == 5.0) {
				// Scrubs: a yoke in the service's green, a band round the chest and a cross.
				vec3 green = vec3(0.02, 0.36, 0.33);
				color = mix(color, green, inside(1.335 - p.y, pixel));
				color = mix(color, vec3(0.70, 0.75, 0.78), inside(abs(p.y - 1.085) - 0.020, pixel) * torso);
				color = mix(color, green, inside(abs(abs(p.y - 1.085) - 0.026) - 0.006, pixel) * torso);
				vec2 cross_at = ahead ? p.xy - vec2(-0.080, 1.275) : p.xy - vec2(0.0, 1.215);
				float arm = ahead ? 0.018 : 0.062;
				float plus = min(block(cross_at, vec2(0.0), vec2(arm, arm * 0.34)), block(cross_at, vec2(0.0), vec2(arm * 0.34, arm)));
				color = mix(color, green, inside(plus, pixel) * torso);
				float neck = front.x - max(0.0, (p.y - 1.405) * 0.62);
				color = mix(color, skin_color.rgb * 0.88, ahead ? inside(neck, pixel) * step(1.405, p.y) : 0.0);
				color *= 1.0 - 0.3 * (ahead ? inside(abs(neck - 0.006) - 0.0015, pixel) * step(1.40, p.y) : 0.0);
				color *= 1.0 - 0.25 * inside(abs(p.y - 0.920) - 0.0012, pixel);
			} else if (style == 6.0) {
				// A heavy coat: bands of lime and silver round the body and the arms, a flap down
				// the front, a collar that stands up.
				float band = min(abs(p.y - 1.045), abs(p.y - 1.275));
				color = mix(color, vec3(0.78, 0.86, 0.2), inside(band - 0.026, pixel));
				color = mix(color, vec3(0.8, 0.82, 0.82), inside(band - 0.011, pixel));
				if (ahead) {
					color *= 1.0 - 0.4 * inside(abs(front.x - 0.028) - 0.0016, pixel) * torso;
					color *= 1.0 - 0.35 * inside(abs(block(front, vec2(0.100, 1.000), vec2(0.034, 0.026))) - 0.0014, pixel);
				}
				color = mix(color, vec3(0.05, 0.05, 0.06), torso * inside(1.452 - p.y, pixel));
				color *= 1.0 - 0.3 * inside(abs(p.y - 0.920) - 0.0016, pixel);
			} else if (style == 7.0) {
				// Big leaves and flowers, the ground between them in the shirt's own color.
				vec2 at = vec2(p.x + p.z * 0.7, p.y) * 11.0;
				vec2 cell = floor(at);
				vec2 luck = fract(sin(vec2(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.13)))) * 4375.85);
				vec2 off = at - cell - 0.5 - (luck - 0.5) * 0.35;
				float turn = atan(off.y, off.x) + luck.x * 6.28;
				float petal = length(off) - (0.27 + (luck.y > 0.5 ? 0.035 : 0.07) * cos(turn * (luck.y > 0.5 ? 5.0 : 2.0)));
				vec3 print = luck.y > 0.5 ? vec3(0.94, 0.88, 0.78) : mix(color * 0.45, vec3(0.05, 0.3, 0.2), 0.5);
				color = mix(color, print, inside(petal / 11.0, pixel) * 0.9);
				float neck = front.x - max(0.0, (p.y - 1.395) * 0.5);
				color = mix(color, skin_color.rgb * 0.88, ahead ? inside(neck, pixel) * step(1.395, p.y) : 0.0);
				color *= 1.0 - 0.3 * (ahead ? inside(abs(front.x - 0.012) - 0.0010, pixel) * step(p.y, 1.395) : 0.0);
				color *= 1.0 - 0.3 * inside(abs(p.y - 0.920) - 0.0012, pixel) - 0.25 * step(0.170, front.x) * inside(abs(p.y - 1.243) - 0.0012, pixel);
			} else if (style == 8.0) {
				// The shoulders and sleeves in another shade, with a pale line where they meet.
				float seam = p.y - 1.27 - 0.25 * front.x;
				color = mix(color, color * 0.42 + vec3(0.03, 0.04, 0.07), inside(-seam, pixel));
				color = mix(color, vec3(0.86, 0.84, 0.8), inside(abs(seam) - 0.010, pixel) * torso);
				color *= 1.0 - 0.18 * torso * smoothstep(1.4735, 1.4765, p.y) - 0.25 * inside(abs(p.y - 0.920) - 0.0012, pixel);
			} else
#endif
			if (style == 0.0 || style == 4.0) {
				if (style == 4.0) {
					color = mix(color, vec3(0.82, 0.80, 0.76), inside(abs(fract(p.y / 0.052) - 0.5) * 0.052 - 0.009, pixel) * step(p.y, 1.44));
				}
				color *= 1.0 - 0.18 * torso * smoothstep(1.4735, 1.4765, p.y);
				color *= 1.0 - 0.25 * inside(abs(p.y - 0.920) - 0.0012, pixel) - 0.25 * step(0.170, front.x) * inside(abs(p.y - 1.243) - 0.0012, pixel);
			} else if (style == 2.0) {
				// Open in front, over a pale T-shirt.
				float edge = front.x - (0.030 + 0.022 * smoothstep(0.95, 1.40, p.y));
				float seen = ahead ? inside(edge, pixel) : 0.0;
				color = mix(color, under * (0.72 + 0.28 * smoothstep(0.0, 0.02, -edge)), seen);
				if (ahead) {
					color *= 1.0 - 0.35 * inside(abs(edge - 0.002) - 0.0018, pixel);
					color *= 1.0 - 0.3 * inside(abs(block(front, vec2(0.105, 1.02), vec2(0.028, 0.035))) - 0.0011, pixel);
				}
				color *= 1.0 - 0.2 * torso * inside(abs(p.y - 0.940) - 0.0015, pixel);
			} else {
				// A collar, open at the neck, and buttons down the front.
				float collar = p.y - (ahead ? 1.428 + 0.85 * abs(front.x - 0.036) : 1.466);
				if (ahead) {
					float neck = front.x - max(0.0, (p.y - 1.418) * 0.36);
					color = mix(color, style == 3.0 ? vec3(0.02) : skin_color.rgb * 0.85, inside(neck, pixel) * step(1.418, p.y));
					color *= 1.0 - 0.28 * inside(abs(front.x - 0.014) - 0.0010, pixel) * step(p.y, 1.42);
					vec2 button = vec2(p.x, (fract(p.y / 0.082) - 0.5) * 0.082);
					color = mix(color, style == 3.0 ? vec3(0.75, 0.6, 0.25) : vec3(0.85), inside(length(button) - 0.0048, pixel) * step(p.y, 1.41));
					color *= 1.0 - 0.28 * inside(abs(block(style == 3.0 ? front : p.xy, vec2(0.078, 1.292), vec2(0.036, 0.038))) - 0.0010, pixel);
				}
				color *= 1.0 - 0.38 * torso * inside(abs(collar) - 0.0018, pixel) + 0.07 * torso * step(0.0, collar);
				if (style == 3.0) {
					if (ahead) {
						float badge = min(oval(p.xy, vec2(-0.080, 1.350), vec2(0.016, 0.019)), block(p.xy, vec2(-0.080, 1.362), vec2(0.014, 0.008)));
						color = mix(color, vec3(0.80, 0.62, 0.22), inside(badge, pixel));
						color = mix(color, vec3(0.75, 0.75, 0.72), inside(block(p.xy, vec2(0.080, 1.350), vec2(0.024, 0.006)), pixel));
					}
					color = mix(color, vec3(0.78, 0.62, 0.28), step(0.215, front.x) * inside(oval(vec2(p.z, p.y), vec2(0.0, 1.345), vec2(0.026, 0.030)), pixel));
				}
			}
		}
	} else if (part == HAIR) {
		// In strands of all widths, that are not to be told apart from further off.
		float round_it = atan(p.x, p.z) + 0.10 * sin(p.y * 60.0);
		float strand = 0.55 * uneven(round_it * 17.0) + 0.45 * uneven(round_it * 61.0 + p.y * 9.0) - 0.5;
		color = hair_color.rgb * (1.0 + 0.36 * strand * clamp(1.4 - pixel / 0.006, 0.0, 1.0));
		rough = 0.55;
	} else if (part == SHOE) {
		color = shoe_color.rgb;
		if (p.z < -0.02 && p.z > -0.125) {
			float across = abs(front.x - 0.098);
			color = mix(color, vec3(0.75), 0.8 * inside(abs(fract(-p.z / 0.018) - 0.5) * 0.018 - 0.0028, pixel) * step(across, 0.018) * step(0.05, p.y));
		}
		rough = 0.6;
	} else if (part == SOLE) {
		color = mix(vec3(0.62, 0.60, 0.56), shoe_color.rgb * 0.4, step(shoe_color.r + shoe_color.g + shoe_color.b, 0.35));
	} else if (part == CLOTH) {
		// A headscarf falls in long folds from the chin to the shoulders.
		float fold = sin(p.x * 60.0 + (p.y - 1.5) * 55.0 * sign(p.x)) * 0.6 + sin(p.y * 90.0 + p.x * 20.0) * 0.4;
		color = cloth_color.rgb * (1.0 + 0.13 * fold * smoothstep(1.56, 1.48, p.y));
		rough = 0.95;
#ifdef DRESSED
	} else if (part == FRAME) {
		color = frame_color.rgb;
		rough = 0.35;
#endif
	} else if (part > CLOTH) {
		color = vec3(0.022, 0.022, 0.026);
		rough = 0.45;
		if (ahead && p.y < 1.1) {
			color = mix(color, vec3(0.6, 0.55, 0.4), inside(block(p.xy, vec2(0.0, 1.029), vec2(0.022, 0.015)), pixel));
		} else if (ahead && p.z < -0.08) {
			color = mix(color, vec3(0.80, 0.62, 0.22), inside(oval(p.xy, vec2(0.0, 1.732), vec2(0.014, 0.014)), pixel));
		}
	}
#ifdef DRESSED
	if (part == TOP && looks.x > 4.5) {
		// Nothing on: the chest and the shoulders, and what is drawn on the back.
		float pecs = ahead ? exp(-pow((p.y - 1.262 - 1.6 * pow(front.x - 0.075, 2.0)) / 0.007, 2.0)) * smoothstep(0.13, 0.10, front.x) * smoothstep(0.012, 0.04, front.x) : 0.0;
		float middle = exp(-pow(front.x / 0.006, 2.0)) * smoothstep(1.42, 1.36, p.y) * smoothstep(1.05, 1.12, p.y);
		color = skin_color.rgb * (1.0 - 0.16 * pecs - 0.13 * middle);
		if (!ahead) {
			color = tattooed(color, vec2(p.x, p.y - 1.285) / 0.118, inked.z, pixel / 0.118);
		}
		rough = 0.62;
	}
#endif
	color *= mix(0.35, 1.0, shade);
	ALBEDO = color;
	if (city_night > 0.02) {
		// (Where no lamp is a light, those who walk under one are lit by the map of them, most
		// from above.)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 lit = lamps_at(world) + yard_lamps_at(world);
#else
		vec3 lit = yard_lamps_at(world);
#endif
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
		vec3 own = to_light(color);
		EMISSION = to_screen((own * lit * (0.55 + 0.9 * up) + moonlit(own, lit, up, NORMAL, VIEW)) * city_night);
	}
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
