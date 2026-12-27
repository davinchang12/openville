shader_type spatial;
// People. One mesh, one material and one draw each: what a point is (skin, shirt, hair...)
// comes with the mesh, what colour that is with the person's own material. (Not as instance
// uniforms: the phone's renderer has room for sixteen people's, and whoever is past that is
// black in a browser.) Eyes, a collar, buttons and
// pockets are painted here, by where a point is on a body standing still, so they are as
// sharp as the screen and cost no triangles. Close by there is more of a person (UV.y of the
// mesh): what has a shape of its own then is not painted as well. See core/body_mesh.gd.
// Folds, strands and the smaller shapes of a face are on one sheet for everybody
// (core/people_sheet.gd): one look into it a pixel.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;
global uniform float city_soaks;  // how wet those are who are out in the rain (core/weather.gd)
#include "res://core/after_dark.gdshaderinc"

uniform vec4 skin_color : source_color = vec4(0.6, 0.4, 0.3, 1.0);
uniform vec4 top_color : source_color = vec4(0.2, 0.3, 0.6, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.1, 0.1, 0.2, 1.0);
uniform vec4 hair_color : source_color = vec4(0.05, 0.03, 0.02, 1.0);
uniform vec4 shoe_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 cloth_color : source_color = vec4(0.3, 0.2, 0.4, 1.0);
// x: how the top is made (0 T-shirt, 1 shirt, 2 open jacket, 3 uniform, 4 stripes, 5 a
// medic's scrubs, 6 a firefighter's coat, 7 a shirt with big leaves on it, 8 two colors, 9 a
// vest, 10 a hoodie, 11 a polo shirt, 12 a vest that is seen from afar, 13 nothing, 14 knitted, 16 with
// something printed on it, 17 checks, 18 a denim jacket, 19 batik, 20 a shirt with a band for a collar,
// 21 a riding jacket, 22 a suit with a tie, 23 dungarees; core/body_mesh.gd TOPS),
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
// How the hair lies: x 0 down from the crown, 1 drawn back, 2 in curls, 3 matted; y how far the
// temples have gone back, 1: the crown as well; z how much its locks stand out; w 1: under a headscarf.
uniform vec4 hair = vec4(0.0, 0.0, 1.0, 0.0);
// How deep it folds: x the top, y what is below; what each is made of: z the top, w what is below (0
// smooth, 1 twill, 2 knitted, 3 linen, 4 leather).
uniform vec4 cloth = vec4(1.0, 1.0, 0.0, 0.0);
uniform sampler2DArray sheet : filter_linear_mipmap, repeat_enable;
// How the top is cut (m on a body standing still): x where it ends, y where its sleeves do, z
// how far down the neckline goes, w 1: open down the front.
uniform vec4 cut = vec4(0.9, 1.21, 0.0, 0.0);
// How they are built, on top of what their bones are (m): x the belly, y the chest, z the seat.
// w 1: what is below hangs from the hips, a skirt.
uniform vec4 figure = vec4(0.0);
uniform vec4 other_color : source_color = vec4(0.82, 0.80, 0.76, 1.0); // of a print, a stripe, a check
uniform vec4 under_color : source_color = vec4(0.88, 0.86, 0.83, 1.0); // the top under an open jacket

#ifdef DRESSED
// What only somebody dressed piece by piece needs (core/clothes.gd: you).
uniform float pattern = 0.0; // 1 stripes, 2 dots, 3 checks, 4 a sunset on the chest, 5 leaves
uniform vec4 pattern_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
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
const float SCALP = 10.0; // hair that lies on the skull, from the hairline up
const float SLEEVE = 11.0;

// The pictures of the sheet.
const float OF_FACE = 0.0;
const float OF_TRUNK = 1.0;
const float OF_SLEEVE = 2.0;
const float OF_LEG = 3.0;
const float OF_DRAPE = 4.0;
const float OF_STRANDS = 5.0;
const float OF_CURLS = 6.0;
const float OF_STUFF = 7.0;
const float STEEP = 0.8;

varying vec3 world;
varying vec3 rest; // where it is on a body standing still
varying flat vec2 creases; // which way round this one's clothes fold, and how much higher (m): nobody's are another's
varying flat vec2 speech; // on a word that counts the brows go up; and the mouth is now wide, now round
varying flat vec4 alive; // how far the eyes are shut and the mouth is open, just now, and where they look

float hashed(float x) {
	return fract(sin(x * 12.9898) * 43758.5453);
}

void vertex() {
	rest = CUSTOM0.xyz;
	float what = floor(UV.x);
	float worn = dot(top_color.rgb + skin_color.rgb, vec3(17.0, 29.0, 11.0)) + figure.x * 300.0;
	creases = vec2(sin(worn * 7.0) < 0.0 ? -1.0 : 1.0, 0.028 * sin(worn * 3.0));
	if (what == FACE) {
		// A blink every few seconds and a mouth that goes with the talking need nobody's
		// script: everyone has their own time for it.
		float own = fract(dot(features, vec4(3.17, 5.31, 7.13, 11.7)) + dot(hair_color.rgb, vec3(31.0)));
		float blink = 1.0 - smoothstep(0.3, 1.0, abs(fract(TIME * (0.2 + 0.09 * own) + own * 7.0) - 0.5) / 0.022);
		float turn = eyes.z > 0.8 ? 1.0 : smoothstep(-0.1, 0.1, sin(TIME * 0.9 + own * 40.0));
		float word = (0.5 + 0.5 * sin(TIME * 19.0 + own * 9.0)) * (0.35 + 0.65 * abs(sin(TIME * 5.3 + own * 5.0)));
		float says = step(0.1, eyes.z) * turn;
		speech = says * vec2(smoothstep(0.45, 0.95, sin(TIME * 2.1 + own * 23.0) * (0.75 + 0.25 * sin(TIME * 0.7 + own * 3.0))), sin(TIME * 7.7 + own * 3.0));
		// Left to themselves eyes never rest: every second or so they go to something else.
		float beat = TIME * (0.55 + 0.3 * own) + own * 11.0;
		float jump = smoothstep(0.0, 0.07, fract(beat));
		vec2 before = vec2(hashed(floor(beat) - 1.0 + own), hashed(floor(beat) + 6.0 + own)) - 0.5;
		vec2 after = vec2(hashed(floor(beat) + own), hashed(floor(beat) + 7.0 + own)) - 0.5;
		vec2 idle = mix(before, after, jump) * vec2(1.1, 0.5) * step(abs(eyes.x) + abs(eyes.y), 0.01);
		alive = vec4(max(blink, eyes.w), max(mood.w, step(0.1, eyes.z) * turn * word), eyes.xy + idle);
		// Along the normals, so it goes with the head however that is held.
		vec3 p = vec3(abs(rest.x), rest.yz);
		float jaw = smoothstep(1.605, 1.565, p.y) * smoothstep(1.522, 1.535, p.y) * smoothstep(0.015, 0.045, p.x) * smoothstep(0.02, -0.02, p.z);
		float cheek = exp(-pow(length(vec2(p.x - 0.050, p.y - 1.606)) / 0.020, 2.0)) * step(p.z, -0.02);
		float nose = smoothstep(0.022, 0.014, p.x) * smoothstep(1.585, 1.600, p.y) * smoothstep(1.660, 1.625, p.y) * step(p.z, -0.05);
		VERTEX += NORMAL * (0.0042 * features.x * jaw + (0.0018 * features.z + 0.0012 * max(mood.x, 0.0) - 0.0026 * features.w) * cheek + 0.0028 * features.y * nose);
	} else {
		alive = vec4(0.0);
		speech = vec2(0.0);
		float middle = smoothstep(0.170, 0.135, abs(rest.x));
		if (what == HAIR || what == SCALP) {
			// What hangs is never quite still.
			float free = clamp(1.62 - rest.y, 0.0, 0.30);
			VERTEX += NORMAL * free * 0.022 * sin(TIME * 1.7 + rest.x * 31.0 + rest.y * 9.0) + vec3(free * 0.018 * sin(TIME * 1.1 + rest.y * 5.0), 0.0, 0.0);
		} else if (middle > 0.0 && what != SKIN && rest.y > 0.70) {
			// A belly over the belt, a chest, a seat; the light goes with them.
			vec3 off = vec3((rest.y - 1.105) / 0.120, (rest.y - 1.315) / 0.075, (rest.y - 0.905) / 0.085);
			vec3 full = exp(-off * off) * figure.xyz * middle;
			full *= vec3(smoothstep(0.055, -0.075, rest.z), smoothstep(0.02, -0.07, rest.z), smoothstep(-0.01, 0.07, rest.z));
			VERTEX += NORMAL * (full.x + full.y + full.z);
			NORMAL = normalize(NORMAL + vec3(0.0, 2.0 * dot(full, off / vec3(0.120, 0.075, 0.085)), 0.0));
			if (hair.w > 0.5 && what == SHOE && UV.y < 0.5 && rest.z < 0.0 && rest.y > 1.25) {
				VERTEX -= NORMAL * 0.016; // (from afar a strap is a few long pieces: in under the headscarf with them)
			}
		}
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

// How far over the hairline a place on the head is (m): the forehead with its temples, down before
// the ear, round over it and down to the nape, and no two hairs of it end side by side.
float over_hairline(vec3 p) {
	float ahead = -p.z / max(length(p.xz), 0.001);
	float edge = 1.7185 - 0.013 * smoothstep(0.95, 0.60, ahead) + (0.012 * step(looks.z, 0.5) + 0.030 * hair.y) * exp(-pow((ahead - 0.80) / 0.080, 2.0)) + 0.016 * hair.y;
	edge = mix(edge, 1.640, smoothstep(0.60, 0.32, ahead));
	edge = mix(edge, 1.676, smoothstep(0.17, 0.03, ahead));
	edge = mix(edge, 1.602, smoothstep(-0.14, -0.46, ahead));
	edge = mix(edge, 1.572, smoothstep(-0.46, -0.95, ahead));
	float round_it = atan(p.x, -p.z);
	float over = p.y - edge - 0.0050 * (uneven(round_it * 21.0) - 0.5) - 0.0060 * (uneven(round_it * 97.0) - 0.5);
	if (hair.y > 0.95) {
		// (Nothing left of it but round the back.)
		over = min(over, min(1.728 + 0.010 * uneven(round_it * 9.0) - p.y, 0.05 - 0.09 * smoothstep(0.02, 0.30, ahead)));
	}
	return over;
}

vec3 with_face(vec3 color, vec3 p, float pixel) {
	vec2 front = vec2(abs(p.x), p.y);
	vec3 skin = skin_color.rgb;
	float woman = step(0.5, looks.z);
	float age = features.w;
	float shut = alive.x;
	float open = alive.y;
	// A beard, thinner towards its edge.
	float ragged = 0.004 * uneven(atan(p.x, -p.z) * 60.0);
	float jaw = smoothstep(1.612, 1.578, p.y + 0.35 * max(0.0, front.x - 0.030) + ragged) + smoothstep(0.0062, 0.002, abs(p.y - 1.5932 + 9.0 * p.x * p.x + 0.5 * ragged)) * smoothstep(0.032, 0.026, front.x);
	color = mix(color, hair_color.rgb * 1.1, clamp(jaw, 0.0, 1.0) * looks.y * smoothstep(1.522, 1.545, p.y));

	// The mouth: a line, a lip over it with a dip in the middle, a fuller one under it, and
	// what is seen between them when it opens.
	float width = 0.0225 * (1.0 + 0.13 * max(mood.x, 0.0) - 0.16 * open + 0.09 * speech.y);
	float u = front.x / width;
	float thick = max(0.0, 1.0 - u * u);
	float parted = 0.0095 * open * thick;
	float line = 1.5785 + 0.0042 * mood.x * (u * u - 0.25) + 0.25 * parted;
	float full = 0.6 + 0.4 * looks.z;
	float upper = p.y - line - 0.0056 * full * sqrt(thick) * (1.0 - 0.28 * exp(-pow(u / 0.18, 2.0)));
	float lower = line - parted - 0.0072 * full * sqrt(thick) - p.y;
	float lips = inside(max(upper, lower), pixel) * step(u, 1.0);
	vec3 lip = skin * mix(vec3(0.82, 0.64, 0.61), vec3(0.87, 0.58, 0.57), woman);
	color = mix(color, lip * (p.y > line ? 0.84 : 1.0 + 0.16 * exp(-pow((p.y - line + parted + 0.0040) / 0.0016, 2.0))), lips * (0.6 + 0.4 * looks.z));
	float gap = inside(max(p.y - line, line - parted - p.y), pixel) * step(u, 1.0) * step(0.02, open);
	color = mix(color, to_screen(p.y > line - 0.0030 ? vec3(0.42, 0.37, 0.31) : vec3(0.022, 0.006, 0.005)), gap);
	color *= 1.0 - 0.62 * inside(abs(p.y - line) - 0.0006 - 0.12 * pixel, pixel) * (1.0 - smoothstep(0.95, 1.08, u));

	// What the years have drawn.
	float lined = 0.24 * smoothstep(0.35, 1.0, age);
	color *= 1.0 - (0.04 + lined + 0.22 * max(mood.x - 0.5, 0.0)) * fold(front, vec2(0.0195, 1.6040), vec2(0.0325, 1.5830), 0.0042);
	color *= 1.0 - lined * 0.8 * (fold(front, vec2(0.0210, 1.6300), vec2(0.0400, 1.6310), 0.0030) + fold(front, vec2(0.0500, 1.6430), vec2(0.0580, 1.6470), 0.0020) + fold(front, vec2(0.0500, 1.6400), vec2(0.0580, 1.6370), 0.0020));
	// The forehead: lines across it with the years or a fright, upright ones between the brows
	// of whoever is angry.
	float wrinkled = max(lined, 0.16 * max(mood.y, 0.0)) * smoothstep(0.042, 0.026, front.x);
	color *= 1.0 - wrinkled * (1.0 - smoothstep(0.0, 0.0016, abs(abs(p.y - 1.6890 + 3.0 * p.x * p.x) - 0.0050)));
	color *= 1.0 - 0.40 * max(-mood.y - 0.15, 0.0) * fold(front, vec2(0.0052, 1.6600), vec2(0.0062, 1.6720), 0.0020);

	// An eye, in the shade of its socket: from here x is 0 in its middle and grows outwards.
	color *= 1.0 - 0.20 * exp(-pow(length((front - vec2(0.0290, 1.6500)) / vec2(0.0210, 0.0105)), 2.0));
	float size = 1.17 + 0.09 * features.z + 0.04 * woman;
	vec2 e = (front - vec2(0.0315, 1.6432)) / size;
	float across = e.x / 0.0142;
	float y = e.y - 0.0009 * across;
	float arch = max(0.0, 1.0 - across * across);
	float under = -0.0044 * arch;
	float lid = mix(0.0061 * (1.0 + 0.36 * mood.z + 0.10 * speech.x + 0.16 * min(alive.w, 0.0)) * pow(arch, 0.7), under, shut);
	float fine = pixel / size;
	float seen = inside(max(y - lid, under - y), fine) * step(abs(across), 1.0) * (1.0 - step(0.97, shut));
	if (seen > 0.0) {
		vec2 iris = vec2(e.x + alive.z * 0.0046 * sign(p.x), e.y - 0.0009 - 0.0022 * alive.w);
		float from = length(iris);
		vec3 own = mix(vec3(0.045, 0.022, 0.012), vec3(0.135, 0.070, 0.030), clamp(0.5 + 0.5 * features.y, 0.0, 1.0));
		vec3 ball = mix(vec3(0.47, 0.43, 0.39), own * mix(1.3, 0.35, smoothstep(0.0040, 0.0062, from)), inside(from - 0.0062, fine));
		ball = mix(ball, vec3(0.006), inside(from - 0.0027, fine));
		ball *= mix(0.55, 1.0, smoothstep(0.0, 0.0034, lid - y));
		ball = mix(ball, vec3(0.95), inside(length(vec2(iris.x * sign(p.x) + 0.0021, iris.y - 0.0021)) - 0.0014, fine));
		color = mix(color, to_screen(ball), seen);
	}
	float lash = inside(abs(y - lid) - mix(0.0008, 0.0013, woman) - 0.10 * fine, fine) * (1.0 - smoothstep(0.98, 1.10, abs(across)));
	// (Hers go on past the corner, and up.)
	lash = max(lash, woman * (1.0 - 0.8 * shut) * fold(e, vec2(0.0118, 0.0018), vec2(0.0150, 0.0034), max(0.0011, fine)));
	color = mix(color, to_screen(vec3(0.010, 0.006, 0.005)), 0.85 * lash);
	color *= 1.0 - 0.30 * (1.0 - smoothstep(0.0, 0.0014, abs(y - lid - 0.0036 * (1.0 - 0.7 * shut)))) * smoothstep(1.05, 0.7, abs(across));
	color *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.0012, abs(y - under))) * smoothstep(1.0, 0.8, abs(across));

	// A brow, thickest near the nose, of hairs that lie outwards and up. (It is what is left of a face
	// from across a street: no thinner than can be seen.)
	float b = (front.x - 0.0320) / 0.0195;
	float over = 1.6640 + 0.0026 * (1.0 - b * b) - 0.0010 * b + 0.0042 * mood.y * (0.35 - 0.65 * b) + 0.0018 * max(mood.z, 0.0) + 0.0016 * speech.x;
	float heavy = mix(0.0037, 0.0021, woman) * (1.0 + 0.22 * features.x) * (1.0 - 0.60 * smoothstep(-0.2, 1.0, b)) * smoothstep(-1.25, -0.75, b);
	float hairs = 0.0016 * (uneven((front.x * 1.6 + front.y) * 900.0) - 0.5) * clamp(1.6 - pixel / 0.0009, 0.0, 1.0);
	float brow = inside(abs(p.y - over + hairs) - heavy - 0.15 * pixel, max(pixel, 0.0016)) * smoothstep(1.06, 0.88, abs(b));
	return mix(color, min(hair_color.rgb, skin * 0.75) * 0.85, mix(0.88, 0.74, woman) * brow);
}

// Wax-dyed cloth: `at` is round the body and up it (m). Four petals about a middle, or ribbons that
// run aslant with waves between them, by the colour it was dyed.
vec3 batik(vec3 ground, vec3 drawn, vec2 at, float pixel) {
	float slant = (at.x + at.y) * 0.7071;
	float along = (at.x - at.y) * 0.7071;
	if (fract(dot(ground, vec3(31.7, 17.3, 53.1))) < 0.5) {
		vec2 cell = vec2(slant, along) / 0.056;
		vec2 off = abs(fract(cell) - 0.5);
		off = off.x > off.y ? off.xy : off.yx;
		float petal = length(vec2(off.x - 0.27, off.y * 2.1)) - 0.19;
		vec3 color = mix(ground, drawn, inside(petal * 0.056, pixel));
		color = mix(color, ground, 0.8 * inside(length(vec2(off.x - 0.27, off.y * 3.4)) * 0.056 - 0.0050, pixel));
		return mix(color, drawn, inside(length(off) * 0.056 - 0.0032, pixel));
	}
	float band = fract(slant / 0.062) - 0.5;
	float wave = abs(fract(along / 0.034 + 0.42 * sin(band * 5.6)) - 0.5) * 0.034 - 0.0095 * (1.0 - 3.2 * band * band);
	vec3 color = mix(ground, drawn, inside(max(wave, abs(band) * 0.062 - 0.0215), pixel));
	color = mix(color, ground * 0.6, inside(abs(abs(band) * 0.062 - 0.0265) - 0.0012, pixel));
	return mix(color, mix(ground, drawn, 0.45), inside(length(vec2(band * 0.062, (fract(along / 0.017) - 0.5) * 0.017)) - 0.0022, pixel));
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

// Where a headscarf ends on a body standing still (body_head.gd's scarf).
float scarf_ends(float aside) {
	return 1.310 + 0.050 * smoothstep(0.08, 0.20, aside) - 0.030 * exp(-pow(aside / 0.07, 2.0));
}

void fragment() {
	float part = floor(UV.x);
	float shade = clamp((fract(UV.x) - 0.05) / 0.9, 0.0, 1.0);
	bool near = UV.y > 0.5;
	bool beneath = UV.y > 1.5; // what is worn under something open
	bool folded = near && !beneath && UV.y > 1.22; // (of a top) its collar
	bool sleeve = part == SLEEVE;
	bool scalp = part == SCALP;
	part = sleeve ? TOP : scalp ? HAIR : part;
	vec3 p = rest;
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	float pixel = max(length(vec2(px.y, py.y)) + length(vec2(px.x, py.x)), 0.0002);
	vec2 front = vec2(abs(p.x), p.y);
	bool ahead = p.z < 0.0;
	// (In front it hangs lower, the further ahead of the neck: there a strap goes in under it.)
	if (hair.w > 0.5 && (part == TOP || (part == SHOE && ahead)) && p.y > scarf_ends(front.x) + (part == SHOE ? 0.26 * p.z + 0.006 : 0.024)) {
		part = CLOTH; // (what of the top or of a strap comes through a headscarf, as they move, is of the scarf)
		sleeve = false;
	}
	vec3 color = skin_color.rgb;
	float rough = 0.64;
	float woman = step(0.5, looks.z);

	// Where on the sheet it is, how much of a metre a point there is, which way across it goes, and
	// how much of it shows.
	vec3 lock = vec3((UV.y - 1.0) * 0.05, p.y, length(p - vec3(0.0, 1.70, 0.02)));
	vec3 lock_x = dFdx(lock);
	vec3 lock_y = dFdy(lock);
	vec2 at = vec2(0.0);
	float picture = -1.0;
	float grain = 0.0022;
	vec3 across = vec3(0.0);
	vec3 up = vec3(0.0, 1.0, 0.0);
	float depth = 1.0;
	bool strand = false;
	// How much of a place on the scalp has hair on it: over the hairline all of it.
	float grown = scalp ? max(smoothstep(-0.0062, 0.0030, over_hairline(p)), smoothstep(1.750, 1.765, p.y) * step(hair.y, 0.95)) : 1.0;
	if (part == FACE) {
		picture = OF_FACE;
		grain = 0.0008;
		at = clamp(vec2((front.x + max(0.0, p.z + 0.055)) / 0.18, (1.80 - p.y) / 0.40), 0.003, 0.997);
		across = vec3(sign(p.x), 0.0, step(-0.055, p.z));
		depth = p.y > 1.5 ? 1.0 - 0.35 * woman : 1.0; // (a woman's is less deeply cut)
	} else if (part == TOP || part == BOTTOM || (part == CLOTH && p.y < 1.68)) {
		bool limb = sleeve || (part == BOTTOM && figure.w < 0.5);
		bool hangs = part == CLOTH || (figure.w > 0.5 && p.y < 0.93);
		vec2 from = p.xz - vec2(limb ? sign(p.x) * (sleeve ? 0.2 - 0.019 * woman : 0.093) : 0.0, 0.0);
		float turned = limb ? sign(p.x) : creases.x;
		at.x = turned * atan(from.x, -from.y) / 6.2832;
		across = vec3(-from.y, 0.0, from.x) * turned / max(length(from), 0.001);
		depth = part == BOTTOM ? cloth.y : part == TOP ? cloth.x * (beneath ? 0.4 : 1.0) : 1.0;
		if (hangs) {
			picture = OF_DRAPE;
			at.y = -p.y;
			at.x += part == CLOTH ? 0.35 * p.y : 0.0;
			grain = 0.0028;
			depth *= part == CLOTH ? (ahead ? smoothstep(1.57, 1.45, p.y) : smoothstep(1.67, 1.50, p.y)) : smoothstep(0.93, 0.72, p.y);
		} else if (sleeve) {
			picture = OF_SLEEVE;
			at.y = clamp((1.42 - p.y) / 0.54, 0.003, 0.997);
			grain = 0.0012;
		} else if (part == BOTTOM) {
			picture = OF_LEG;
			at.y = clamp((0.94 - p.y) / 0.90, 0.003, 0.997);
			grain = 0.0017;
		} else {
			picture = OF_TRUNK;
			at.y = clamp((1.50 + creases.y - p.y) / 0.66, 0.003, 0.997);
		}
	} else if (part == HAIR) {
		grain = 0.0004;
		vec3 off = p - vec3(0.0, 1.70, 0.02);
		if (hair.x > 1.5) {
			picture = OF_CURLS;
			grain = 0.0006;
			at = vec2(atan(off.x, -off.z) * 0.6366, (length(off.xz) - off.y) / 0.32);
			across = vec3(-off.z, 0.0, off.x) / max(length(off.xz), 0.001);
			up = cross(normalize(off), across);
		} else {
			picture = OF_STRANDS;
			strand = near && !scalp;
			if (strand) {
				at = vec2(lock.x / 0.08 + 0.37, lock.z / 0.16);
			} else if (hair.x > 0.5 && p.y > 1.60) {
				at = vec2(atan(off.x, off.y + 0.02) * 1.1141, p.z / 0.16);
				across = vec3(off.y + 0.02, -off.x, 0.0) / max(length(off.xy + vec2(0.0, 0.02)), 0.001);
			} else {
				at = vec2(atan(off.x, -off.z) * 1.1141, (length(off.xz) - off.y) / 0.16);
				across = vec3(-off.z, 0.0, off.x) / max(length(off.xz), 0.001);
			}
			up = vec3(0.0);
		}
		depth = hair.z * grown;
	}
	vec4 look = vec4(0.5);
	if (picture >= 0.0) {
		look = textureLod(sheet, vec3(at, picture), log2(max(length(px), length(py)) / grain) - 0.4);
		vec2 steep = (look.xy - 0.502) * 2.0 * STEEP * depth;
		vec3 slope = across * steep.x + up * steep.y;
		vec2 rise = strand ? steep.x * vec2(lock_x.x, lock_y.x) : vec2(dot(slope, px), dot(slope, py));
		vec3 vx = dFdx(VERTEX);
		vec3 vy = dFdy(VERTEX);
		vec3 a = cross(vy, NORMAL);
		vec3 b = cross(NORMAL, vx);
		float wide = dot(vx, a);
		NORMAL = normalize(abs(wide) * NORMAL - sign(wide) * (rise.x * a + rise.y * b));
	}
	float lit = mix(1.0, look.b * 2.0, min(depth, 1.2));
	float stuff = part == TOP ? (beneath ? 0.0 : cloth.z) : part == BOTTOM ? cloth.w : 0.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// What it is woven of, as far off as that is to be told (a second look into the sheet).
	float point = max(length(px), length(py));
	if (near && stuff > 0.5 && point < 0.0011) {
		float kind = floor(stuff + 0.5) - 1.0;
		vec2 size = kind < 0.5 ? vec2(0.016, 0.032) : kind < 1.5 ? vec2(0.036, 0.072) : kind < 2.5 ? vec2(0.020, 0.040) : vec2(0.060, 0.120);
		vec2 q = clamp(fract(vec2(at.x * (picture == OF_SLEEVE ? 0.36 : picture == OF_LEG ? 0.44 : 1.0), -p.y) / size), 0.02, 0.98);
		vec4 thread = textureLod(sheet, vec3((q + vec2(mod(kind, 2.0), floor(kind * 0.5))) * 0.5, OF_STUFF), min(log2(point * 128.0 / size.x), 3.0));
		lit *= mix(1.0, thread.b * 2.0, smoothstep(0.0011, 0.0005, point));
	}
#endif

#ifdef DRESSED
	if (part == SKIN && p.y > 0.9 && front.x > 0.175) {
		// (On the outside of a forearm, the right way up with the arm hanging.)
		color = tattooed(color, vec2(-p.z * sign(p.x) / 0.040, (p.y - 1.030) / 0.056), front.x < 0.196 ? 0.0 : (p.x < 0.0 ? inked.x : inked.y), pixel / 0.04);
	} else if (part == FACE && p.y < 1.53 && p.x > 0.0) {
		color = tattooed(color, vec2(-(p.z - 0.020), p.y - 1.492) / 0.027, inked.w, pixel / 0.027);
	}
#endif
	if (part == SKIN && front.x > 0.14 && p.y < 0.790 && !near) {
		// Between the fingers, for when they are too far off to be drawn one by one.
		float finger = (p.z + 0.018) / mix(1.0, 0.86, clamp((0.802 - p.y) / 0.085, 0.0, 1.0)) + 0.016;
		color *= 1.0 - 0.35 * inside(abs(fract(finger / 0.0187 + 0.5) - 0.5) * 0.0187 - 0.0010, pixel) * step(abs(finger - 0.0187), 0.022);
	} else if (part == SKIN && p.y < 1.20) {
		// Redder over the joints: the knuckles and the ones after them, elbows, knees.
		float joint = front.x > 0.14 ? max(exp(-pow((p.y - 0.800) / 0.0075, 2.0)), 0.8 * exp(-pow((p.y - 0.760) / 0.0060, 2.0))) * step(p.y, 0.83) + 0.7 * exp(-pow((p.y - 1.135) / 0.022, 2.0)) * smoothstep(0.0, 0.03, p.z)
				: 0.8 * exp(-pow((p.y - 0.492) / 0.030, 2.0)) * smoothstep(0.0, 0.04, -p.z);
		color *= mix(vec3(1.0), vec3(1.0, 0.91, 0.88), joint);
	} else if (part == SKIN && p.y > 1.55) {
		// The hollow of an ear, and the rim round it.
		vec2 ear = vec2(p.z - 0.012, p.y - 1.636);
		color *= (1.0 - 0.42 * smoothstep(1.0, 0.45, length(ear / vec2(0.0085, 0.0170))) - 0.22 * (1.0 - smoothstep(0.0, 0.0018, abs(oval(ear, vec2(0.0), vec2(0.0115, 0.0215)))))) * vec3(1.02, 0.94, 0.92);
	} else if (part == FACE) {
		// Warm where the blood is near, pale over the bone, and a little oily down the middle.
		float red = (look.a - 0.502) * 2.0;
		color *= lit * mix(vec3(1.0), red > 0.0 ? vec3(1.03, 0.90, 0.87) : vec3(0.98, 1.03, 1.04), abs(red));
		rough = mix(0.64, 0.54, smoothstep(0.032, 0.010, front.x) * smoothstep(1.53, 1.56, p.y));
		// Freckles, on some whose skin is fair.
		float fair = near ? smoothstep(0.56, 0.70, to_light(skin_color.rgb).r) * step(0.62, fract(dot(features, vec4(5.7, 9.1, 3.3, 0.0)) + 0.31)) : 0.0;
		if (fair > 0.0) {
			vec2 spot = p.xy / 0.0052;
			vec2 luck = fract(sin(vec2(dot(floor(spot), vec2(12.99, 78.23)), dot(floor(spot), vec2(39.35, 11.13)))) * 4375.85);
			float fleck = length(fract(spot) - 0.3 - 0.4 * luck) - 0.10 - 0.12 * luck.x;
			color *= mix(vec3(1.0), vec3(0.86, 0.72, 0.62), fair * inside(fleck * 0.0052, pixel) * exp(-pow(length((front - vec2(0.026, 1.620)) / vec2(0.036, 0.016)), 2.0)) * clamp(1.5 - pixel / 0.0016, 0.0, 1.0));
		}
		if (ahead && p.y > 1.5) {
			color = with_face(color, p, pixel);
		}
		// Hair too short to stand out: before the ears, down the neck, and the last of the skin that
		// it thins out over.
		float stubbly = smoothstep(-0.0062, hair.y > 0.95 ? 0.0260 : 0.0060, over_hairline(p));
		color = mix(color, hair_color.rgb * 1.10, 0.92 * stubbly * max(hairline * smoothstep(-0.02, -0.05, p.z), looks.w));
	} else if (part == TOP || part == BOTTOM) {
		rough = stuff > 3.5 ? 0.46 : 0.92;
		color = part == TOP ? top_color.rgb : bottom_color.rgb;
		color *= lit;
		if (part == BOTTOM) {
			color *= 1.0 + 0.14 * exp(-pow((p.y - 0.70) / 0.12, 2.0)) * smoothstep(0.02, 0.07, -p.z);
			color *= 1.0 - 0.3 * inside(abs(p.y - 0.075) - 0.0012, pixel);
			// The seam down the side, and a pocket.
			color *= 1.0 - 0.14 * inside(abs(p.z - 0.004) - 0.0011, pixel) * step(0.120, front.x);
			color *= 1.0 - (ahead && !(looks.x < 0.5 && cut.z > 0.0) ? 0.28 * fold(front, vec2(0.092, 1.020), vec2(0.150, 0.925), max(pixel, 0.0026)) : 0.0);
#ifndef DRESSED
			if (looks.x > 4.5 && looks.x < 6.5) {
				// A band that shines back in a headlight, round each shin.
				color = mix(color, looks.x > 5.5 ? vec3(0.78, 0.86, 0.2) : vec3(0.72, 0.76, 0.78), inside(abs(p.y - 0.27) - 0.022, pixel));
				color = mix(color, vec3(0.8, 0.82, 0.82), inside(abs(p.y - 0.27) - 0.009, pixel));
			}
#endif
		} else {
			float torso = sleeve ? 0.0 : 1.0;
			float style = floor(looks.x + 0.5);
			vec3 under = under_color.rgb;
			vec3 bare = skin_color.rgb;
#ifdef DRESSED
			if (pattern > 0.5) {
				if (cut.w > 0.5) {
					under = printed(under, p, pixel);
				} else {
					color = printed(color, p, pixel);
				}
			}
#endif
			if (style == 22.0) {
				// A white collar and a tie, for both of the bodies.
				float tie = front.x - mix(0.0110, 0.0250, smoothstep(1.440, 1.10, p.y)) - 0.0045 * smoothstep(1.436, 1.446, p.y);
				under = mix(under * (1.0 - 0.25 * inside(abs(front.x - 0.030 - 1.1 * max(0.0, 1.462 - p.y)) - 0.0011, pixel) * step(1.425, p.y)),
						other_color.rgb * (1.0 - 0.30 * inside(abs(p.y - 1.437) - 0.0010, pixel)) * (0.88 + 0.24 * step(0.5, fract((p.x + p.y) / 0.022))), ahead ? inside(tie, pixel) : 0.0);
			}
			if (beneath) {
				color = under * (1.0 - 0.18 * smoothstep(1.4735, 1.4765, p.y));
			} else if (style == 5.0) {
#ifndef DRESSED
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
				color = mix(color, bare, ahead ? inside(neck, pixel) * step(1.405, p.y) : 0.0);
				color *= 1.0 - 0.3 * (ahead ? inside(abs(neck - 0.006) - 0.0015, pixel) * step(1.40, p.y) : 0.0);
#endif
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
				color = mix(color, vec3(0.05, 0.05, 0.06), torso * inside(1.462 - p.y, pixel));
			} else {
				// What it is printed or woven with.
				if (style == 4.0) {
					color = mix(color, other_color.rgb, inside(abs(fract(p.y / 0.052) - 0.5) * 0.052 - 0.009, pixel) * step(p.y, 1.44));
				} else if (style == 7.0) {
					// Big leaves and flowers, the ground between them in the shirt's own color.
					vec2 print_at = vec2(p.x + p.z * 0.7, p.y) * 11.0;
					vec2 cell = floor(print_at);
					vec2 luck = fract(sin(vec2(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.13)))) * 4375.85);
					vec2 off = print_at - cell - 0.5 - (luck - 0.5) * 0.35;
					float turn = atan(off.y, off.x) + luck.x * 6.28;
					float petal = length(off) - (0.27 + (luck.y > 0.5 ? 0.035 : 0.07) * cos(turn * (luck.y > 0.5 ? 5.0 : 2.0)));
					vec3 print = luck.y > 0.5 ? vec3(0.94, 0.88, 0.78) : mix(color * 0.45, vec3(0.05, 0.3, 0.2), 0.5);
					color = mix(color, print, inside(petal / 11.0, pixel) * 0.9);
				} else if (style == 8.0) {
					// The shoulders and sleeves in another shade, with a pale line where they meet.
					float seam = p.y - 1.27 - 0.25 * front.x;
					color = mix(color, other_color.rgb, inside(-seam, pixel));
					color *= 1.0 - 0.3 * inside(abs(seam) - 0.0015, pixel);
				} else if (style == 12.0) {
					// A vest that nobody overlooks, over the sleeves of something else.
					color = mix(color, other_color.rgb, torso);
					float band = min(abs(p.y - 1.060), max(abs(front.x - 0.088) - 0.0, 1.060 - p.y));
					color = mix(color, vec3(0.84, 0.86, 0.84), inside(band - 0.017, pixel) * torso);
					color *= 1.0 - (ahead ? 0.45 * inside(front.x - 0.0016, pixel) : 0.0);
				} else if (style == 14.0) {
					float rib = p.y < cut.x + 0.050 || (torso < 0.5 && p.y < cut.y + 0.055) ? 0.20 : 0.0;
					color *= 1.0 - rib * abs(sin(atan(p.x - sign(p.x) * 0.2 * (1.0 - torso), p.z) * 34.0)) * clamp(1.6 - pixel / 0.003, 0.0, 1.0);
					color *= 1.0 - 0.07 * step(0.5, fract(p.y / 0.011)) * clamp(1.6 - pixel / 0.003, 0.0, 1.0);
				} else if (style == 16.0 && ahead) {
					// Something on the chest, not the same on everyone.
					vec2 q = p.xy - vec2(0.0, 1.290);
					float which = floor(4.0 * fract(dot(top_color.rgb, vec3(7.1, 3.3, 5.7)) + dot(other_color.rgb, vec3(2.3, 9.1, 4.9))));
					float drawn = which < 0.5 ? max(length(q) - 0.052, -(length(q - vec2(0.018, 0.014)) - 0.040))
							: which < 1.5 ? block(vec2(q.x, abs(q.y) - 0.017), vec2(0.0), vec2(0.066, 0.009))
							: which < 2.5 ? max(abs(q.x) * 0.9 + q.y - 0.036, -q.y - 0.036 + 0.018 * step(0.021, abs(q.x)))
							: block(q, vec2(0.0), vec2(0.056, 0.030)) * (1.0 - 2.0 * step(length(q) - 0.018, 0.0));
					color = mix(color, other_color.rgb, inside(drawn, pixel));
				} else if (style == 19.0) {
					color = batik(color, other_color.rgb * lit, vec2(sleeve ? atan(p.x - sign(p.x) * 0.2, p.z) * 0.055 : atan(p.x, p.z) * 0.15, p.y), pixel);
				} else if (style == 20.0 && ahead) {
					// Needlework down the front, on both sides of the buttons.
					float beside = abs(front.x - 0.034);
					float stitched = min(abs(beside - 0.0095) - 0.0010, abs(beside + abs(fract(p.y / 0.022) - 0.5) * 0.012 - 0.006) - 0.0009);
					color = mix(color, other_color.rgb, 0.75 * inside(stitched, pixel) * step(1.10, p.y) * torso);
				} else if (style == 21.0) {
					// For the road: the shoulders in another colour, a band that shines back, a zip.
					float yoke = p.y - 1.318 - 0.22 * front.x;
					color = mix(color, other_color.rgb * lit, inside(-yoke, pixel) * mix(step(1.12, p.y), 1.0, torso));
					color = mix(color, vec3(0.80, 0.82, 0.82), inside(abs(yoke + 0.012) - 0.0060, pixel) * torso);
					color *= 1.0 - (ahead ? 0.5 * inside(front.x - 0.0022, pixel) * torso : 0.0);
					color *= 1.0 - (ahead ? 0.3 * inside(abs(front.x - 0.105 + 0.35 * (p.y - 1.05)) - 0.0012, pixel) * step(abs(p.y - 1.05), 0.055) * torso : 0.0);
				} else if (style == 23.0) {
					// Dungarees over a shirt: a bib, two straps that cross behind, brass buttons.
					vec3 bib = bottom_color.rgb * lit;
					float edge = ahead ? max(front.x - 0.108 - 0.9 * max(0.0, 1.13 - p.y), p.y - 1.325) : p.y - 1.10 - 0.25 * max(0.0, 0.10 - front.x);
					float strap = max(abs(front.x - (ahead ? 0.082 : 0.082 * clamp((p.y - 1.13) / 0.33, 0.0, 1.0))) - 0.0165, (ahead ? 1.300 : 1.10) - p.y);
					float over = min(edge, strap);
					color = mix(color, bib * (1.0 - 0.35 * inside(abs(over + 0.004) - 0.0008, pixel)), inside(over, pixel) * torso);
					if (ahead) {
						color *= 1.0 - 0.32 * torso * inside(abs(block(p.xy, vec2(0.0, 1.245), vec2(0.052, 0.042))) - 0.0010, pixel);
						color = mix(color, vec3(0.72, 0.56, 0.26), torso * inside(length(front - vec2(0.082, 1.308)) - 0.0068, pixel));
					}
				} else if (style == 17.0) {
					vec2 weave_at = vec2(torso < 0.5 ? atan(p.x - sign(p.x) * 0.2, p.z) * 0.055 : atan(p.x, p.z) * 0.15, p.y);
					vec2 band = abs(fract(weave_at / 0.066) - 0.5) * 0.066;
					vec2 broad = vec2(inside(band.x - 0.0125, pixel), inside(band.y - 0.0125, pixel));
					color = mix(color, other_color.rgb, 0.40 * (broad.x + broad.y));
					color = mix(color, vec3(0.86, 0.82, 0.74), 0.35 * (inside(abs(band.x - 0.027) - 0.0012, pixel) + inside(abs(band.y - 0.027) - 0.0012, pixel)));
				}
				// How it is put together.
				if (style == 21.0 || style == 23.0) {
					// (Nothing more: they are drawn above.)
				} else if (cut.w > 0.5) {
					// Open in front, over a T-shirt.
					float edge = front.x - (0.030 + 0.022 * smoothstep(0.95, 1.40, p.y));
					float seen = ahead && !near ? inside(edge, pixel) : 0.0;
					if (ahead && style != 17.0) {
						color *= 1.0 - 0.3 * inside(abs(block(front, vec2(0.105, 1.02), vec2(0.028, 0.035))) - 0.0011, pixel);
					}
					if (style == 18.0) {
						vec3 thread = vec3(0.72, 0.50, 0.24);
						float seam = min(abs(p.y - 1.375), abs(front.x - 0.105 + (1.375 - p.y) * 0.13) + step(1.375, p.y));
						color = mix(color * (1.0 + 0.10 * uneven(p.x * 300.0)), thread, 0.6 * inside(seam - 0.0009, pixel) * torso);
						color *= 1.0 - (ahead ? 0.35 * inside(abs(block(front, vec2(0.082, 1.350), vec2(0.032, 0.012))) - 0.0011, pixel) : 0.0);
					}
					color = mix(color, under * (0.72 + 0.28 * smoothstep(0.0, 0.02, -edge)), seen);
					color *= 1.0 - (ahead && !near ? 0.35 * inside(abs(edge - 0.002) - 0.0018, pixel) : 0.0);
				} else if (style == 9.0) {
					// A vest: the shoulders are bare but for two straps.
					float strap = front.x - mix(0.150, 0.094, smoothstep(1.290, 1.420, p.y)) + (looks.z > 0.5 ? 0.012 : 0.0);
					float scoop = (ahead ? 1.385 : 1.425) + 9.0 * front.x * front.x - p.y;
					float off = max(inside(-strap, pixel) * step(1.285, p.y), inside(scoop, pixel));
					float over = abs(front.x - (looks.z > 0.5 ? 0.071 : 0.082)) - 0.0095; // (up and over the shoulder)
					off *= 1.0 - inside(over, pixel) * step(1.40, p.y);
					float edge = p.y > 1.425 ? abs(over) : min(abs(strap), abs(scoop));
					color = mix(color * (1.0 - 0.2 * inside(edge - 0.0025, pixel)), skin_color.rgb, off);
				} else if (style == 10.0) {
					// A hoodie: a pocket for both hands, strings, bands that hold it in.
					if (ahead) {
						float pocket = max(block(p.xy, vec2(0.0, 1.040), vec2(0.108, 0.062)), (front.x - 0.108 + 0.75 * (p.y - 1.030)) * 0.8);
						color *= 1.0 - 0.32 * inside(abs(pocket) - 0.0013, pixel);
						color = mix(color, vec3(0.86, 0.84, 0.80), inside(block(front, vec2(0.026 + 0.05 * (1.44 - p.y), 1.395), vec2(0.0018, 0.050)), pixel));
					}
				} else if (style == 1.0 || style == 3.0 || style == 7.0 || style == 11.0 || style == 17.0 || style == 19.0 || style == 20.0) {
					// A collar, open at the neck, and buttons down the front.
					float collar = p.y - (ahead ? 1.428 + 0.85 * abs(front.x - 0.036) : 1.466);
					float low = style == 7.0 ? 1.385 : 1.412;
					if (ahead) {
						// (No wider than the collar is open; close by it goes on under the points of that, but not behind them.)
						float neck = front.x - clamp((p.y - low) * (style == 7.0 ? 0.55 : near ? 0.95 : 0.62), 0.0, (near ? 0.048 - clamp((p.y - 1.466) * 1.5, 0.0, 0.013) : 0.0325) - 0.004 * woman);
						color = mix(color, style == 3.0 ? vec3(0.02) : bare * mix(0.86, 0.56, smoothstep(1.440, 1.474, p.y)), inside(neck, pixel) * step(low, p.y) * step(style, 19.5) * (folded ? 0.0 : 1.0));
						float buttoned = style == 11.0 ? step(1.330, p.y) : 1.0;
						color *= 1.0 - 0.28 * inside(abs(front.x - 0.014) - 0.0010, pixel) * step(p.y, 1.42) * buttoned;
						vec2 button = vec2(p.x, (fract(p.y / 0.082) - 0.5) * 0.082);
						color = mix(color, style == 3.0 ? vec3(0.75, 0.6, 0.25) : vec3(0.85), inside(length(button) - 0.0048, pixel) * step(p.y, 1.41) * buttoned);
						if (style != 11.0) {
							color *= 1.0 - 0.28 * inside(abs(block(style == 3.0 ? front : p.xy, vec2(0.078, 1.292), vec2(0.036, 0.038))) - 0.0010, pixel);
						}
					}
					if (!near && style < 19.5) {
						color *= 1.0 - 0.38 * torso * inside(abs(collar) - 0.0018, pixel) + 0.07 * torso * step(0.0, collar);
					}
					if (style == 3.0) {
						if (ahead) {
							float badge = min(oval(p.xy, vec2(-0.080, 1.350), vec2(0.016, 0.019)), block(p.xy, vec2(-0.080, 1.362), vec2(0.014, 0.008)));
							color = mix(color, vec3(0.80, 0.62, 0.22), inside(badge, pixel));
							color = mix(color, vec3(0.75, 0.75, 0.72), inside(block(p.xy, vec2(0.080, 1.350), vec2(0.024, 0.006)), pixel));
						}
						color = mix(color, vec3(0.78, 0.62, 0.28), step(0.215, front.x) * inside(oval(vec2(p.z, p.y), vec2(0.0, 1.345), vec2(0.026, 0.030)), pixel));
					}
				} else if (cut.z > 0.0) {
					// A dress or a blouse, cut out at the neck.
					float scoop = (ahead ? 1.480 - cut.z : 1.468) + 7.0 * front.x * front.x - p.y;
					color = mix(color * (1.0 - 0.2 * inside(abs(scoop) - 0.003, pixel)), bare, inside(scoop, pixel) * torso);
				} else if (!near) {
					color *= 1.0 - 0.18 * torso * smoothstep(1.4735, 1.4765, p.y);
				}
				// Where it is hemmed, and where the sleeves are set in.
				color *= 1.0 - 0.25 * torso * inside(abs(p.y - cut.x - 0.020) - 0.0012, pixel) - 0.25 * (1.0 - torso) * inside(abs(p.y - cut.y - 0.018) - 0.0012, pixel) * step(cut.y, 1.25);
				color *= 1.0 - 0.14 * inside(abs(front.x - 0.171) - 0.0012, pixel) * step(1.30, p.y) * step(style, 8.5);
			}
		}
	} else if (part == HAIR) {
		// Strand by strand, some lighter, and a band of light where the crown turns over, which every
		// lock breaks its own way.
		float tone = (look.a - 0.502) * 2.0;
		color = hair_color.rgb * lit * (1.0 + 0.42 * tone);
		float shines = p.y - 1.746 + 0.022 * tone;
		color += (hair_color.rgb * 0.75 + 0.010) * exp(-shines * shines / 0.00026) * (hair.x > 1.5 ? 0.35 : 1.0);
		rough = hair.x > 1.5 ? 0.72 : 0.50;
		if (scalp) {
			grown = clamp(grown + 2.0 * tone * grown * (1.0 - grown), 0.0, 1.0);
			color = mix(skin_color.rgb, color, grown);
			rough = mix(0.58, rough, grown);
		}
	} else if (part == SHOE) {
		color = shoe_color.rgb;
		float laced = abs(front.x - 0.098);
		if (p.y < 0.2) {
			// Sewn together of a cap over the toes, a piece round the heel and one that the laces hold.
			float seam = min(abs(length(vec2(laced * 1.15, p.z + 0.095)) - 0.060) + step(-0.115, p.z), abs(p.z - 0.018 - 0.35 * (p.y - 0.06)));
			seam = min(seam, abs(laced - 0.0245) + step(-0.022, p.z) + step(p.z, -0.128) + step(p.y, 0.05));
			color *= 1.0 - 0.34 * inside(seam - 0.0007, pixel);
			color *= mix(0.72, 1.0, smoothstep(0.030, 0.042, p.y));
		}
		if (p.y < 0.2 && p.z < -0.02 && p.z > -0.125) {
			color = mix(color, vec3(0.75), 0.8 * inside(abs(fract(-p.z / 0.018) - 0.5) * 0.018 - 0.0028, pixel) * step(laced, 0.018) * step(0.05, p.y));
		}
		rough = 0.6;
	} else if (part == SOLE) {
		color = mix(vec3(0.62, 0.60, 0.56), shoe_color.rgb * 0.4, step(shoe_color.r + shoe_color.g + shoe_color.b, 0.35));
	} else if (part == CLOTH) {
		color = cloth_color.rgb * mix(1.0, lit, smoothstep(1.60, 1.52, p.y));
		rough = 0.95;
#ifdef DRESSED
	} else if (part == FRAME) {
		color = frame_color.rgb;
		rough = 0.35;
#endif
	} else if (part > CLOTH && part < SCALP) {
		color = vec3(0.022, 0.022, 0.026);
		rough = 0.45;
		if (ahead && p.y < 1.1) {
			color = mix(color, vec3(0.6, 0.55, 0.4), inside(block(p.xy, vec2(0.0, 1.029), vec2(0.022, 0.015)), pixel));
		} else if (ahead && p.z < -0.08) {
			color = mix(color, vec3(0.80, 0.62, 0.22), inside(oval(p.xy, vec2(0.0, 1.732), vec2(0.014, 0.014)), pixel));
		}
	}
	if (part == TOP && looks.x > 12.5 && looks.x < 13.5) {
		// Nothing on: the chest and the shoulders, and what is drawn on the back.
		float pecs = ahead ? exp(-pow((p.y - 1.262 - 1.6 * pow(front.x - 0.075, 2.0)) / 0.007, 2.0)) * smoothstep(0.13, 0.10, front.x) * smoothstep(0.012, 0.04, front.x) : 0.0;
		float middle = exp(-pow(front.x / 0.006, 2.0)) * smoothstep(1.42, 1.36, p.y) * smoothstep(1.05, 1.12, p.y);
		color = skin_color.rgb * (1.0 - 0.16 * pecs - 0.13 * middle);
#ifdef DRESSED
		if (!ahead) {
			color = tattooed(color, vec2(p.x, p.y - 1.285) / 0.118, inked.z, pixel / 0.118);
		}
#endif
		rough = 0.62;
	}
	color *= mix(0.35, 1.0, shade);
	float wet_edge = 0.0;
	if (city_soaks > 0.02) {
		// Wet through, most of all the shoulders and the hair: darker, and with a gleam at the edge.
		float over = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
		color *= 1.0 - 0.28 * city_soaks * (0.35 + 0.65 * over);
		rough = mix(rough, 0.32, city_soaks * 0.8);
		wet_edge = city_soaks * pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0) * over;
	}
	ALBEDO = color;
	if (city_night > 0.02) {
		// (Where no lamp is a light, those who walk under one are lit by the map of them, most
		// from above.)
		vec3 lamps = lamps_about(world);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		lamps *= lamps_of_yard;
#endif
		float from_above = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
		vec3 own = to_light(color);
		EMISSION = to_screen((own * lamps * (0.55 + 0.9 * from_above) + moonlit(own, lamps, from_above, NORMAL, VIEW)) * city_night);
	}
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.5, city_soaks);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION += wet_edge * vec3(0.10, 0.12, 0.14);
#endif
}
