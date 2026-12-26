shader_type spatial;
#ifdef LEAVES
#ifdef BY_VERTEX
render_mode cull_disabled, diffuse_lambert_wrap;  // (a frond of a street's trees is one leaf thick)
#endif
#endif
// Plaster, concrete, wood, leaves: a matt surface with a fine grain, long faint streaks of
// weather and dirt that gathers toward the ground. Textures lie flat on whichever side of
// the thing a face looks to, so a map takes one read and not triplanar mapping's three:
// two reads, a third for the shade by day or for the lamps' light at night, and on HIGH one
// more for relief.
// Leaves stir in the wind, the more the higher up they are; the sprays of a crown
// (core/leaves.gd) are drawn out here, and take one read.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/lamps.gdshaderinc"
#ifdef LEAVES
#include "res://core/wind.gdshaderinc"
#include "res://core/leaves.gdshaderinc"
#ifdef BY_VERTEX
#define SUN_WRAPS
#endif
#define SUN_SHINES_THROUGH
#else
#include "res://core/wet.gdshaderinc"
#endif
#include "res://core/mirrored.gdshaderinc"
#include "res://core/sunlight.gdshaderinc"

global uniform float city_night;

uniform vec4 tint : source_color = vec4(1.0);
#ifdef HIGH
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;  // r fine, g wide, b cracks
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth = 0.3;
#else
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
#endif
uniform float fine_scale = 0.5;
uniform float fine_amount = 0.2;
uniform float wide_amount = 0.2;
uniform float dirt = 0.0;
uniform float slab = 0.0;  // paving: how big its slabs are (m), 0 for none
uniform float rough = 0.9;
#ifdef LEAVES
uniform float see_through = 0.5;  // how much light comes through from behind
uniform sampler2D strewn : filter_linear_mipmap, repeat_enable;  // r blades of grass, g leaves
varying float spray;  // 1 on a spray of leaves (core/leaves.gd)
varying float cut;
#endif

varying vec3 place;  // on the thing itself (m), so nothing slides over what moves
varying vec3 facing;
varying vec3 world;

#ifdef DISSOLVES
uniform float there = 1.0;  // how much of it is to be seen: a block comes, or goes (core/change_over.gd)
#endif

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	place = VERTEX * size;
	facing = NORMAL / size;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef LEAVES
	// Every spray of leaves has a flutter of its own. A tree's (StreetKit.sways) go with its trunk
	// as well, and the tips of a palm's fronds stream out with the wind.
	float up = smoothstep(0.6, 7.0, world.y);
	float hard = length(wind_now.xy);
	float gust = TIME * 1.1 + world.x * 0.11 + world.z * 0.07;
	float flutter = TIME * 3.7 + dot(world, vec3(2.3, 1.7, 2.9));
	vec3 push = up * vec3(sin(gust) + 0.4 * sin(gust * 2.7), sin(flutter) * 0.45, cos(gust * 0.8) * 0.5 + sin(flutter * 1.3) * 0.3) * (0.04 + 0.13 * hard);
	if (COLOR.a < 0.75) {
		float tip = clamp((0.6 - COLOR.a) * 2.0, 0.0, 1.0);
		push += swayed(world) + vec3(wind_now.x, -0.45 * hard, wind_now.y) * hard * gust_at(world.xz) * tip * tip * 0.9;
	}
	float steps = floor(UV.y);
	spray = min(steps, 1.0);
	cut = cut_at(distance(world, CAMERA_POSITION_WORLD));
	if (steps > 0.0) {
		UV.y -= steps;
		push += drawn_out(UV, steps * 0.0625, fract(dot(world, vec3(0.731, 0.417, 0.379))), world, normalize(mat3(MODEL_MATRIX) * NORMAL), CAMERA_POSITION_WORLD);
	}
	VERTEX += push * mat3(MODEL_MATRIX) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
#endif
	// The palette's colors, as they are written in the mesh.
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

float dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
#ifdef DISSOLVES
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= there) {
		discard;
	}
#endif
	vec3 side = abs(normalize(facing));
	bool flat_face = side.y > max(side.x, side.z);
	bool by_x = side.x > side.z;
	vec2 at = flat_face ? place.xz : (by_x ? place.zy : place.xy);
	vec3 color = to_light(tint.rgb) * COLOR.rgb;
#ifdef LEAVES
	float wide = 0.0;
	if (spray > 0.5) {
		vec2 leaf = texture(leaves, UV).rg;
		if (leaf.g < cut) {
			discard;
		}
		color *= leaf_light(leaf.r);
	} else {
		// A lawn is blades of grass, a hedge is leaves; neither is ever one green: drier here,
		// lusher there.
		vec2 made = texture(strewn, at * 0.6).rg - vec2(0.42, 0.46);
		wide = texture(grain, at * 0.06).g - 0.5;
		color *= 1.0 + (flat_face ? made.x : made.y) * fine_amount + wide * wide_amount;
		color *= mix(vec3(1.0), vec3(1.3, 1.08, 0.62), clamp(wide * 2.0 + 0.2, 0.0, 0.7));
	}
#else
	float fine = texture(grain, at * fine_scale).r - 0.5;
	// On walls the wide marks are drawn out downward, the way rain leaves them.
	float wide = texture(grain, at * (flat_face ? vec2(0.06) : vec2(0.13, 0.03))).g - 0.5;
	color *= 1.0 + fine * fine_amount + wide * wide_amount;
#endif
	if (slab > 0.0 && flat_face) {
		vec2 stone = at / slab;
		color *= 0.94 + dice(floor(stone)) * 0.12;
		vec2 to_joint = (0.5 - abs(fract(stone) - 0.5)) * slab;
		vec2 blur = fwidth(at) + 0.012;
		vec2 joint = (1.0 - smoothstep(vec2(0.0), blur, to_joint)) * min(vec2(1.0), 0.03 / blur);
		color *= 1.0 - max(joint.x, joint.y) * 0.45;
	}
	if (!flat_face) {
		// Splashed and brushed against near the ground.
		float low_down = smoothstep(1.7 + wide * 2.4, -0.1, world.y);
		color *= mix(vec3(1.0), vec3(0.66, 0.6, 0.53), low_down * dirt);
	}
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	vec3 shine = vec3(0.0);
	float sun = 1.0;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#ifdef LEAVES
	sun = sun_at(world.xz, world.y, world.y, FRAGCOORD.xy);
#else
	sun = sun_on(world, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), world.y, FRAGCOORD.xy);
#endif
#endif
#ifndef LEAVES
	if (slab > 0.0 && flat_face && city_wet > 0.02) {
		// Paving is darker in the rain and dries in patches. In its hollows stands the sky.
		float wet = wet_at(clamp(wide * 1.6 + 0.5, 0.0, 1.0));
		float puddle = stands_at(wide, -0.05) * step(0.0, facing.y);
		color *= 1.0 - wet * 0.4 - puddle * 0.15;
		ROUGHNESS = mix(mix(rough, 0.4, wet), 0.05, puddle);
		SPECULAR = mix(0.3, 0.9, puddle);
#ifndef HIGH
		vec3 toward = normalize(world - CAMERA_POSITION_WORLD);
		float edge = pow(1.0 - clamp(-toward.y, 0.0, 1.0), 5.0);
		shine = mirrored_in(reflect(toward, vec3(0.0, 1.0, 0.0)), 0.3, sun) * (0.03 + 0.8 * edge) * mix(wet * 0.3, 0.8, puddle);
#endif
	}
#endif
	ALBEDO = to_screen(color);
#ifdef LEAVES
	BACKLIGHT = color * see_through;
#ifdef BY_VERTEX
	// (A leaf is lit as part of its crown, whichever side of it you see: from below you look
	// up into the crown's own shade.)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	SPECULAR = 0.1;
	BACKLIGHT *= 0.4;
	ALBEDO *= FRONT_FACING || spray > 0.5 ? 0.92 : 0.7;
#endif
#endif
#ifdef HIGH
	vec2 bump = (texture(relief, at * fine_scale).xy - 0.5) * relief_depth;
	vec3 lean = flat_face ? vec3(bump.x, 0.0, bump.y) : (by_x ? vec3(0.0, bump.y, bump.x) : vec3(bump, 0.0));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean, 0.0)).xyz);
	// (There the lamps near you are lights; this is for the rest, down the street, and for
	// what the shops and signs throw.)
	float drawn_lamps = mix(0.4, 1.0, smoothstep(90.0, 150.0, distance(world, CAMERA_POSITION_WORLD)));
#else
	float drawn_lamps = 1.0;
#endif
	if (city_night > 0.02) {
		float height = smoothstep(8.5, 3.0, world.y) * (flat_face ? 1.0 : 0.6);
		shine += color * lamps_at(world) * height * city_night * drawn_lamps * 1.7;
	}
#ifdef LEAVES
	// (Over the lamps a crown has only the sky's light, and is not black for that.)
	shine += color * vec3(0.05, 0.055, 0.075) * city_night;
#endif
	EMISSION = to_screen(shine);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun, SPECULAR);
#endif
}
