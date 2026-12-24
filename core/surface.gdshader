shader_type spatial;
#ifdef LEAVES
#ifdef BY_VERTEX
render_mode cull_disabled;  // (a frond of a street's trees is one leaf thick)
#endif
#endif
// Plaster, concrete, wood, leaves: a matt surface with a fine grain, long faint streaks of
// weather and dirt that gathers toward the ground. Textures lie flat on whichever side of
// the thing a face looks to, so a map takes one read and not triplanar mapping's three:
// two reads by day, a third for the lamps' light at night, and on HIGH one more for relief.

#include "res://core/screen_color.gdshaderinc"

global uniform float city_night;

uniform vec4 tint : source_color = vec4(1.0);
#ifdef HIGH
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;  // r fine, g wide, b cracks
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth = 0.3;
#else
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
#endif
uniform sampler2D lamp_light : filter_linear, repeat_disable, hint_default_black;
uniform vec4 lamp_area = vec4(0.0);  // its corner (m), and 1 / its size
uniform float fine_scale = 0.5;
uniform float fine_amount = 0.2;
uniform float wide_amount = 0.2;
uniform float dirt = 0.0;
uniform float slab = 0.0;  // paving: how big its slabs are (m), 0 for none
uniform float rough = 0.9;
#ifdef LEAVES
uniform float see_through = 0.5;  // how much light comes through from behind
#endif

varying vec3 place;  // on the thing itself (m), so nothing slides over what moves
varying vec3 facing;
varying vec3 world;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	place = VERTEX * size;
	facing = NORMAL / size;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The palette's colors, as they are written in the mesh.
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
}

float dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec3 side = abs(normalize(facing));
	bool flat_face = side.y > max(side.x, side.z);
	bool by_x = side.x > side.z;
	vec2 at = flat_face ? place.xz : (by_x ? place.zy : place.xy);
	float fine = texture(grain, at * fine_scale).r - 0.5;
	// On walls the wide marks are drawn out downward, the way rain leaves them.
	float wide = texture(grain, at * (flat_face ? vec2(0.06) : vec2(0.13, 0.03))).g - 0.5;
	vec3 color = to_light(tint.rgb) * COLOR.rgb;
	color *= 1.0 + fine * fine_amount + wide * wide_amount;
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
	ALBEDO = to_screen(color);
	ROUGHNESS = rough;
	SPECULAR = 0.3;
#ifdef LEAVES
	BACKLIGHT = color * see_through;
#endif
#ifdef HIGH
	vec2 bump = (texture(relief, at * fine_scale).xy - 0.5) * relief_depth;
	vec3 lean = flat_face ? vec3(bump.x, 0.0, bump.y) : (by_x ? vec3(0.0, bump.y, bump.x) : vec3(bump, 0.0));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean, 0.0)).xyz);
	// (There the lamps near you are lights; this is for the rest, down the street.)
	float drawn_lamps = smoothstep(90.0, 150.0, distance(world, CAMERA_POSITION_WORLD));
#else
	float drawn_lamps = 1.0;
#endif
	if (city_night > 0.02 && drawn_lamps > 0.0 && lamp_area.z > 0.0) {
		float lamp = texture(lamp_light, (world.xz - lamp_area.xy) * lamp_area.zw).r;
		float height = smoothstep(8.5, 4.0, world.y) * (flat_face ? 1.0 : 0.55);
		EMISSION = to_screen(color * vec3(1.0, 0.7, 0.42) * lamp * height * city_night * drawn_lamps * 1.1);
	}
}
