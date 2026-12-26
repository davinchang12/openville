shader_type spatial;
// Animals. One mesh, one material and one draw each: which of its coat's colors a point has
// comes with the mesh (core/animal_mesh.gd), what those are with the coat. Eyes, a mask or a
// hood, stripes, patches and rings are painted here, by where a point is on an animal
// standing still, so they are as sharp as the screen and cost no triangles.
// tools/draw_animals.py paints with the same sums.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#include "res://core/sunlight.gdshaderinc"

// (Amounts of light, not what a screen shows.)
uniform vec3 palette[18];
uniform vec3 hood_color = vec3(0.0);
// Where a mask or a hood is (either side alike), and how far it reaches; 0: none.
uniform vec4 hood = vec4(0.0);
uniform vec3 mark_color = vec3(0.0);
// 0 none, 1 patches, 2 stripes, 3 bands, 4 rings of the tail, 5 saddles.
uniform int pattern = 0;
uniform float marks = 1.0;
uniform float marks_from = 0.0;
uniform float tail_from = 0.0;
uniform vec4 eye = vec4(0.0, 0.0, 0.0, 0.001);
// How long the fur is drawn: hairs to the meter; 0 for feathers and scales.
uniform float fur = 0.0;
uniform float shine = 0.25;

varying vec3 first;
varying vec3 second;
varying vec3 world;
varying vec3 paint;  // how far to the second color, how far up it faced, belly and back or not

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float code = floor(COLOR.r * 255.0 + 0.5);
	float shaded = step(127.5, code);
	first = palette[int(code - 128.0 * shaded)];
	second = palette[int(floor(COLOR.g * 255.0 + 0.5))];
	paint = vec3(COLOR.b, COLOR.a * 2.0 - 1.0, shaded);
}

float bump(vec3 p) {
	return (sin(p.x * 1.7 + 2.1 * sin(p.y * 1.3 + 0.7)) + sin(p.y * 1.9 + 1.7 * sin(p.z * 1.1 + 2.3)) + sin(p.z * 1.5 + 1.9 * sin(p.x * 1.2 + 4.1))) / 3.0;
}

void fragment() {
	vec3 p = vec3(UV, UV2.x);
	vec3 either = vec3(abs(p.x), p.yz);
	vec3 color = mix(first, second, clamp(paint.x, 0.0, 1.0));
	vec3 belly = mix(color, palette[2], smoothstep(0.25, 0.8, -paint.y));
	color = mix(color, mix(belly, palette[1], 0.8 * smoothstep(0.55, 0.95, paint.y)), paint.z);
	if (hood.w > 0.0) {
		color = mix(color, hood_color * 0.9, 1.0 - smoothstep(hood.w * 0.8, hood.w, distance(either, hood.xyz)));
	}
	if (pattern > 0) {
		float lumps = bump(either * marks);
		float on = 0.0;
		if (pattern == 1) {
			on = smoothstep(0.10, 0.17, bump(vec3(p.x * 0.6 * marks + 1.0, p.yz * marks))) * smoothstep(marks_from, marks_from * 1.2 + 0.01, p.y);
		} else if (pattern == 2) {
			on = smoothstep(0.25, 0.75, sin(p.z * marks * 3.0 + lumps * 2.2 + p.y * marks)) * 0.45;
		} else if (pattern == 3) {
			on = smoothstep(0.1, 0.7, sin(p.z * marks + lumps * 1.2)) * 0.7;
		} else if (pattern == 4) {
			on = smoothstep(-0.1, 0.4, sin(p.z * marks)) * smoothstep(tail_from, tail_from + 0.02, p.z);
		} else {
			on = smoothstep(0.0, 0.35, sin(p.z * marks) + 0.25 * lumps) * smoothstep(0.008, 0.02, p.y);
		}
		color = mix(color, mark_color * 0.8, on);
	}
	// Hair lies backward: short strokes, gone where a pixel is wider than they are.
	float pixel = length(fwidth(p));
	float hair = bump(vec3(p.x, p.y, p.z * 0.28) * fur) * (1.0 - smoothstep(0.15, 0.6, pixel * fur * 0.3));
	color *= 1.0 + 0.22 * hair + 0.07 * bump(p * (fur * 0.06 + 6.0));
	float look = distance(either, eye.xyz);
	float seen = 1.0 - smoothstep(eye.w - pixel * 0.7, eye.w + pixel * 0.7, look);
	color = mix(color, vec3(0.012, 0.009, 0.007), seen);
	ALBEDO = to_screen(color);
	ROUGHNESS = mix(1.0 - shine * 0.6, 0.12, seen);
	SPECULAR = mix(shine, 0.6, seen);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun_at(world.xz, world.y, world.y - shade_now.y, FRAGCOORD.xy), SPECULAR);
#endif
}
