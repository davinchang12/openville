shader_type spatial;
// The walls of big buildings, and of every building far away: a wall whose windows are
// drawn here and not built, so a tower of forty floors is a handful of triangles and a
// block a kilometre off still has its lights on at night.
//
// UV counts windows along a wall and floors up it, so a whole number of them fits whatever
// the wall's size. CUSTOM0.x is a code (see MeshBatcher.put_face()): which block of the city
// it stands on, how its windows look (STYLE), and its own dice.
//   0 plain   1 a window to each room   2 glass from floor to floor   3 a band of glass
//   4 tall windows between piers   5 corrugated, small windows high up   6 it shines itself
// With FAR_AWAY it is what stands in for the city's blocks: one that is built in full just
// now (near_blocks) is folded away.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;
#ifdef FAR_AWAY
uniform sampler2D near_blocks : filter_nearest, repeat_disable, hint_default_black;
#endif

varying flat float style;
varying flat float own;

void vertex() {
	float code = floor(CUSTOM0.x + 0.5);
	own = mod(code, 64.0);
	style = mod(floor(code / 64.0), 8.0);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
#ifdef FAR_AWAY
	int block = int(floor(code / 512.0));
	if (texelFetch(near_blocks, ivec2(block % 32, block / 32), 0).r > 0.5) {
		VERTEX = vec3(0.0, -50.0, 0.0);
	}
#endif
}

vec4 dice(vec3 p) {
	vec4 q = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

/** How much of the pixel is between low and high, across the cell and up it. */
float pane(vec2 at, vec2 low, vec2 high, vec2 blur) {
	vec2 within = clamp((at - low) / blur + 0.5, 0.0, 1.0) * clamp((high - at) / blur + 0.5, 0.0, 1.0);
	return within.x * within.y;
}

void fragment() {
	vec3 color = COLOR.rgb;
	vec3 shine = vec3(0.0);
	float glass = 0.0;
	ROUGHNESS = 0.85;
	if (style > 5.5) {
		shine = color * (0.15 + city_night * 1.6);
	} else if (style > 0.5) {
		vec2 cell = floor(UV);
		vec2 at = UV - cell;
		vec2 blur = max(fwidth(UV), vec2(0.0001));
		vec2 low = vec2(0.24, 0.26);
		vec2 high = vec2(0.76, 0.76);
		float lived_in = 0.42;
		vec3 pale = vec3(0.09, 0.15, 0.2);
		if (style > 4.5) {
			low = vec2(0.2, 0.62);
			high = vec2(0.8, 0.82);
			lived_in = 0.12;
			color *= 0.93 + 0.07 * sin(UV.x * 44.0) * clamp(1.5 - blur.x * 30.0, 0.0, 1.0);
		} else if (style > 3.5) {
			low = vec2(0.17, 0.1);
			high = vec2(0.83, 0.9);
			lived_in = 0.34;
		} else if (style > 2.5) {
			low = vec2(-1.0, 0.3);
			high = vec2(2.0, 0.84);
		} else if (style > 1.5) {
			low = vec2(0.03, 0.05);
			high = vec2(0.97, 0.97);
			lived_in = 0.3;
			pale = color * 0.45;
		}
		// (Smaller than a pixel, windows are as dark a wall as their share of it.)
		vec2 size = min(high, vec2(1.0)) - max(low, vec2(0.0));
		float small = smoothstep(0.45, 1.1, max(blur.x, blur.y));
		glass = mix(pane(at, low, high, blur), size.x * size.y, small);
		if (cell.y < 0.0) {
			glass = 0.0;
		}
		vec4 luck = dice(vec3(cell, own + 3.0));
		// By day the glass has the sky in it: paler toward the top of each pane.
		vec3 sky = pale * (0.75 + 0.5 * luck.w * (1.0 - small)) + vec3(0.05, 0.07, 0.09) * at.y;
		color = mix(color, sky, glass);
		// By night some rooms are lit, whole floors of an office together.
		float share = lived_in * (style > 1.5 && style < 2.5 ? 0.4 + 1.2 * dice(vec3(cell.y, own, 7.0)).x : 1.0);
		float lit = mix(step(luck.x, share), share, small);
		vec3 bulb = mix(vec3(1.0, 0.66, 0.36), vec3(0.95, 0.9, 0.78), style > 1.5 && style < 2.5 ? 0.75 : luck.y);
		shine = bulb * lit * glass * (0.35 + 0.65 * luck.z) * city_night * 1.15;
	}
	ALBEDO = to_screen(color * (1.0 - glass * city_night * 0.5));
	ROUGHNESS = mix(0.85, 0.12, glass);
	METALLIC = glass * 0.4;
	SPECULAR = mix(0.35, 0.8, glass);
	EMISSION = to_screen(shine);
}
