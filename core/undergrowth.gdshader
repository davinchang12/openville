shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_lambert_wrap;
// What grows low about you (core/undergrowth.gd): tufts, fans, ferns, flowers, reeds, stones.
// Each instance is a square of the land in a window before the eye. As the eye goes on, the
// squares that fall behind come up again in front, and what is on a square goes by the square:
// so each tuft stands where it always has, nothing is ever laid out anew, and at the far end
// they come up out of the ground little by little.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wind.gdshaderinc"
#include "res://core/swaps.gdshaderinc"
#include "res://core/land.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#define SUN_WRAPS
#define SUN_SHINES_THROUGH
#include "res://core/sunlight.gdshaderinc"

uniform sampler2D card : filter_nearest, repeat_disable;  // the ground: core/terrain_tile.gd `card`
uniform vec2 card_middle = vec2(0.0);  // the tile you are on; it and those about it are on the card
uniform float card_cell = 4.0;
uniform int card_cells = 64;  // of a tile's side

uniform float across = 40.0;  // squares to the window's side
uniform float apart = 1.0;    // (m)
uniform float reach = 30.0;   // (m)
uniform float share = 1.0;
uniform float patchy = 0.0;
uniform float clear = 1.0;    // so far off roads and walls (m)
uniform vec2 sizes = vec2(0.7, 1.2);
uniform vec2 wood = vec2(0.0, 1.0);
uniform vec2 wet = vec2(0.0, 1.0);
uniform vec2 sand = vec2(0.0, 1.0);
uniform vec2 height = vec2(0.0, 100.0);  // over the sea (m)
uniform vec2 slope = vec2(0.0, 1.0);
uniform float like_ground = 0.0;  // how much of its color is the ground's
uniform float sea_at = 0.0;

varying vec3 tint;
varying float sun;

vec4 dice(vec2 cell) {
	vec4 p = fract(mod(cell, 4096.0).xyxy * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	p += dot(p, p.wzxy + 33.33);
	return fract((p.xxyz + p.yzzw) * p.zywx);
}

// The card at a corner of the land's net of points.
vec4 at_corner(ivec2 corner) {
	int side = card_cells * 3;
	ivec2 off = corner - ivec2(card_middle) * card_cells;
	if (min(off.x, off.y) < -card_cells || max(off.x, off.y) >= card_cells * 2) {
		return vec4(0.0, -100.0, 0.0, 0.0);
	}
	return texelFetch(card, (corner + side * 64) % side, 0);  // (never less than 0: what % makes of that is anyone's guess)
}

// How well something from a to b goes with what it wants: 1 well within, 0 well outside.
float within(float what, vec2 range, float soft) {
	return smoothstep(range.x - soft, range.x + soft, what) * (1.0 - smoothstep(range.y - soft, range.y + soft, what));
}

void vertex() {
	vec2 square = MODEL_MATRIX[3].xz;
	vec2 ahead = vec2(-sin(eye_now.w), -cos(eye_now.w));
	vec2 first = floor((eye_now.xz + ahead * across * apart * 0.36) / apart - across * 0.5);
	vec2 cell = first + mod(square - first, across);
	vec4 luck = dice(cell);
	vec2 at = (cell + 0.5 + (luck.xy - 0.5) * 0.95) * apart;

	// The ground there, as its triangles have it.
	vec2 on = at / card_cell;
	ivec2 corner = ivec2(floor(on));
	vec2 in_cell = on - floor(on);
	vec4 b = at_corner(corner + ivec2(1, 0));
	vec4 c = at_corner(corner + ivec2(0, 1));
	vec4 here;
	vec2 rise;
	if (in_cell.x + in_cell.y <= 1.0) {
		vec4 a = at_corner(corner);
		here = a + (b - a) * in_cell.x + (c - a) * in_cell.y;
		rise = vec2(b.r - a.r, c.r - a.r) / card_cell;
	} else {
		vec4 d = at_corner(corner + ivec2(1, 1));
		here = d + (c - d) * (1.0 - in_cell.x) + (b - d) * (1.0 - in_cell.y);
		rise = vec2(d.r - c.r, d.r - b.r) / card_cell;
	}

	// Does it grow here, and how well?
	float over = here.r - sea_at;
	float well = within(here.b, wood * 1.2 - 0.1, 0.1) * within(max(here.a, 0.0), wet * 1.2 - 0.1, 0.1) * within(max(-here.a, 0.0), sand * 1.2 - 0.1, 0.1)
			* within(over, height, 0.25) * (1.0 - smoothstep(slope.y * 0.8, slope.y, abs(rise.x) + abs(rise.y))) * smoothstep(clear, clear + 1.2, here.g);
	float bed = 0.5 + 0.5 * sin(at.x * 0.23 + 1.7 * sin(at.y * 0.11)) * sin(at.y * 0.19 + 1.3 * sin(at.x * 0.13));
	well *= share * mix(1.0, smoothstep(0.35, 0.75, bed), patchy);
	float away = distance(at, eye_now.xz) / reach;
	float grown = smoothstep(0.0, 0.3, well - luck.z) * (1.0 - smoothstep(0.62, 1.0, away + (luck.w - 0.5) * 0.3));
	// (None of it right before the eye, where a blade is as big as a tree.)
	grown *= smoothstep(1.0, 2.2, distance(vec3(at.x, clamp(eye_now.y, here.r, here.r + 1.2), at.y), eye_now.xyz));
	float size = mix(sizes.x, sizes.y, fract(luck.w * 7.31)) * grown;

	float turn = luck.x * 39.0;
	vec3 local = vec3(VERTEX.x * cos(turn) + VERTEX.z * sin(turn), VERTEX.y, VERTEX.z * cos(turn) - VERTEX.x * sin(turn)) * size;
	local.xz *= 1.0 + away * like_ground;  // (thin blades would be lost further off: there a tuft is wider)
	vec3 stands = vec3(at.x, here.r - 0.03, at.y);
	vec3 place = stands + local;
	place.y += dot(rise, local.xz);
	place += (bent(at, local.y) * 6.0 + blown(place, at) * COLOR.a * COLOR.a * 0.55) * min(size, 1.0);
	if (size < 0.03) {
		place = vec3(at.x, here.r - 50.0, at.y);  // (all its corners in one: nothing to draw)
	}
	vec3 up = normalize(vec3(-rise.x, 1.0, -rise.y));
	vec3 facing = vec3(NORMAL.x * cos(turn) + NORMAL.z * sin(turn), NORMAL.y, NORMAL.z * cos(turn) - NORMAL.x * sin(turn));
	sun = sun_at(at, here.r, 0.0, vec2(0.0));
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(facing * 0.6 + up, 0.0)).xyz);

	// Its foot is as the ground is, its tips its own.
	float wide = textureLod(grain, at * 0.037, 3.0).g - 0.5;  // (as terrain.gdshader has it)
	vec3 ground = grass_at(wide, over, 0.5);
	vec3 own = COLOR.rgb * (0.82 + 0.36 * luck.y);
	float up_it = clamp(COLOR.a, 0.0, 1.0);
	tint = mix(own, ground * mix(0.62, 1.55, up_it) * (0.86 + 0.28 * luck.y), like_ground);
}

void fragment() {
	ALBEDO = to_screen(tint);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = tint * 0.35;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun, SPECULAR);
#endif
}
