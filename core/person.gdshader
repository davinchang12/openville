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

void vertex() {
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
		// Between the fingers.
		float across = p.z + 0.024 - (p.y - 0.748) * 0.2;
		color *= 1.0 - 0.35 * inside(abs(fract(across / 0.0165 + 0.5) - 0.5) * 0.0165 - 0.0009, pixel) * step(abs(across), 0.025);
	} else if (part == FACE) {
		// Sideburns and the back of the neck, where the hair is too short to stand out.
		float edge = min(p.z + 0.030 - 0.55 * max(0.0, p.y - 1.672) - 0.35 * max(0.0, 1.650 - p.y), 0.55 * (p.y - 1.618 + 0.66 * max(0.0, p.z)));
		color = mix(color, hair_color.rgb * 1.15, looks.w * 0.88 * smoothstep(-0.004, 0.010, edge));
		if (ahead && p.y > 1.5) {
			color = mix(color, color * vec3(1.04, 0.88, 0.85), 0.4 * exp(-pow(length(front - vec2(0.043, 1.612)) / 0.018, 2.0)));
			float jaw = smoothstep(1.612, 1.580, p.y + 0.35 * max(0.0, front.x - 0.030)) + smoothstep(0.004, 0.0, abs(p.y - 1.5935)) * step(front.x, 0.026);
			color = mix(color, hair_color.rgb, clamp(jaw, 0.0, 1.0) * looks.y * smoothstep(1.522, 1.545, p.y));
			vec2 mouth = vec2(front.x, p.y - 4.0 * p.x * p.x);
			float lips = inside(oval(mouth, vec2(0.0, 1.5785), vec2(0.0245, 0.0070)), pixel);
			color = mix(color, skin_color.rgb * vec3(0.86, 0.56, 0.54), lips * (0.55 + 0.45 * looks.z));
			color *= 1.0 - 0.45 * inside(block(mouth, vec2(0.0, 1.5785), vec2(0.021, 0.0008)), pixel);
			// (A socket's shade, then the eye in it, then the lid over that.)
			color *= 1.0 - 0.22 * exp(-pow(length((front - vec2(0.030, 1.646)) / vec2(0.021, 0.013)), 2.0));
			vec2 eye = vec2(0.0305, 1.6430);
			float open = inside(oval(front, eye, vec2(0.0135, 0.0062)), pixel);
			vec3 ball = mix(vec3(0.62, 0.60, 0.57), vec3(0.055, 0.032, 0.02), inside(oval(front, eye + vec2(-0.0005, 0.0006), vec2(0.0058)), pixel));
			color = mix(color, ball, open);
			color = mix(color, vec3(0.03, 0.02, 0.018), 0.8 * inside(abs(oval(front, eye - vec2(0.0, 0.0008), vec2(0.0145, 0.0078))) - 0.0008, pixel) * step(eye.y + 0.001, p.y));
			float brow = inside(abs(p.y - (1.6625 - 14.0 * pow(front.x - 0.034, 2.0))) - 0.0026, pixel) * inside(abs(front.x - 0.032) - 0.0175, pixel);
			color = mix(color, hair_color.rgb, 0.85 * brow);
		}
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
		float strand = sin(atan(p.x, p.z) * 46.0 + p.y * 30.0) * 0.5 + sin(atan(p.x, p.z) * 27.0 - p.y * 55.0) * 0.5;
		color = hair_color.rgb * (1.0 + 0.28 * strand);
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
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// (Where no lamp is a light, those who walk under one are lit by the map of them, most
	// from above.)
	if (city_night > 0.02) {
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
		EMISSION = to_screen(to_light(color) * (lamps_at(world) * (0.55 + 0.9 * up) + vec3(0.03, 0.035, 0.06)) * city_night);
	}
#endif
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
