shader_type spatial;
// The land: sand with ripples and footprints, grass that is never one green, what lies under
// the trees of a wood, mud, trodden ground and rock. What there is of each at a place is in
// the mesh's color (core/world_gen.gd `makeup`): red sand, green wood, blue mud, and in alpha
// how far off the nearest paving it is. Between two points of the mesh those only go over
// from one to the other; where grass ends and gravel begins is made out here, frayed by the
// grain. Two texture reads a pixel; a steep face takes its grain from the side.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wet.gdshaderinc"
#include "res://core/land.gdshaderinc"

#ifdef HIGH
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform float sea = 0.0;  // how high the sea stands (m)

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
}

vec2 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

void fragment() {
	vec3 n = normalize(facing);
	bool steep = n.y < 0.55;
	vec2 at = steep ? vec2(world.x + world.z, world.y) : world.xz;
	float away = distance(world, CAMERA_POSITION_WORLD);
	float fine = texture(grain, at * 0.9).r - 0.5;
	vec3 marks = texture(grain, at * 0.037).rgb;
	float wide = marks.g - 0.5;
	float close = 1.0 - smoothstep(25.0, 70.0, away);
	float over = world.y - sea;

	// How much there is of each, its edge frayed a hand here and a step there.
	float fray = (marks.r - 0.5) * 1.3 + fine * 0.45 * close;
	float sand = smoothstep(0.32, 0.62, COLOR.r + fray * 0.4);
	float litter = smoothstep(0.4, 0.72, COLOR.g + fray * 0.55);
	float mud = smoothstep(0.3, 0.56, COLOR.b + fray * 0.4);
	float off = COLOR.a * 16.0 - 2.0;
	float trodden = (1.0 - smoothstep(1.5, 2.5, off + fray * 2.6)) * (1.0 - sand);
	float paved = 1.0 - smoothstep(-0.45, -0.05, off);
	float bare = max(1.0 - smoothstep(0.755, 0.835, n.y + fray * 0.07), smoothstep(160.0, 185.0, over + wide * 50.0));

	// Grass, and close by the tufts of it.
	vec3 color = grass_at(wide, over, 0.5 + (marks.r - 0.5) * 1.2 + fine * 0.7 * close) * (1.0 + fine * (0.2 + 0.6 * close));
	// Under the trees leaves and needles, and moss between them. From afar that is their crowns.
	vec3 floor_of_wood = mix(LITTER, NEEDLES, smoothstep(-0.2, 0.3, fine * 0.6 + (marks.r - 0.5) * 0.9)) * (1.0 + fine * 0.6 * close);
	floor_of_wood = mix(floor_of_wood, LUSH * 0.75, smoothstep(-0.06, 0.16, wide + fine * 0.2 * close) * 0.7);
	floor_of_wood = mix(floor_of_wood, CANOPY * (1.0 + (marks.r - 0.5) * 1.5), smoothstep(60.0, 260.0, away) * 0.9);
	color = mix(color, floor_of_wood, litter);
	// Mud, green where it has been out of the water for a while.
	vec3 mire = mix(MUD, SLIME, smoothstep(0.2, 0.8, over + (marks.r - 0.5) * 1.6)) * (1.0 + fine * 0.5 * close + wide * 0.5);
	// (And sedge on what of it stands clear of the water.)
	mire = mix(mire, color * 0.72, smoothstep(0.35, 0.95, over + wide * 1.1 + (marks.r - 0.5) * 0.8) * 0.8);
	color = mix(color, mire, mud);
	// Sand: ripples the wind made, which bend with the wide marks, and prints of feet.
	if (sand > 0.0) {
		float ripple = sin((at.x * 0.8 + at.y * 1.7) * 5.2 + wide * 26.0) * 0.5 + 0.5;
		vec3 dune = SAND * (1.0 + wide * 0.2 + fine * 0.16 + (ripple - 0.5) * 0.09 * close);
		if (sand > 0.5 && close > 0.01) {
			vec2 cell = floor(at / 0.62);
			vec2 luck = dice(cell);
			vec2 from = at - (cell + 0.5 + (luck - 0.5) * 0.5) * 0.62;
			float turn = dice(floor(at / 7.0)).x * 6.28;
			from = vec2(from.x * cos(turn) + from.y * sin(turn), from.y * cos(turn) - from.x * sin(turn));
			float foot = length(from / vec2(0.06, 0.13));
			// (Only where people have gone: in lanes.)
			dune *= 1.0 - (1.0 - smoothstep(0.6, 1.1, foot)) * step(0.45, luck.x) * smoothstep(0.02, 0.14, wide) * close * 0.22;
		}
		color = mix(color, dune, sand);
	}
	// Along the roads and round what is built: gravel, ground into the earth.
	vec3 gravel = GRAVEL * (1.0 + wide * 0.35 + fine * (0.25 + 0.75 * close));
	color = mix(color, gravel, trodden);
	// Rock: cracks and layers.
	if (bare > 0.0) {
		vec3 rock = mix(ROCK, HIGH_ROCK, smoothstep(120.0, 210.0, over)) * (1.0 + wide * 0.45 + fine * (0.08 + 0.36 * close)) * (1.0 - smoothstep(0.8, 1.0, marks.b) * 0.35);
		if (steep) {
			rock *= 0.95 + 0.07 * sin(world.y * 0.8 + wide * 22.0);
		}
		color = mix(color, rock, bare);
	}
	color = mix(color, PAVED * (1.0 + fine * 0.2 + wide * 0.15), paved);
	// Down under the water it gets darker, and it is wet where the waves come up.
	color *= 1.0 - clamp(-over / 30.0, 0.0, 0.6);
	float damp = 1.0 - smoothstep(0.12, 0.62, over + wide * 0.35);
	color *= mix(1.0, 0.62, damp * max(sand, 0.5)) * (1.0 - city_wet * 0.25);
	// Rain stands where the ground is level and holds it: on earth sooner than on grass, not on
	// sand. In a marsh there is always some.
	float green = (1.0 - trodden) * (1.0 - mud) * (1.0 - bare);
	float pool = smoothstep(0.13, 0.2, -wide - green * 0.05) * smoothstep(0.985, 0.998, n.y) * (1.0 - sand) * smoothstep(0.3, 0.8, city_wet);
	pool = max(pool, mud * smoothstep(0.42, 0.24, over + (marks.r - 0.5) * 0.9));
	color *= 1.0 - pool * 0.5;
	ALBEDO = to_screen(color);
	ROUGHNESS = mix(mix(0.95, 0.38, max(damp * max(sand, mud), city_wet * 0.4)), 0.06, pool);
	SPECULAR = mix(0.25, 0.5, max(damp * sand, pool));
#ifdef HIGH
	vec2 bump = (texture(relief, at * 0.9).xy - 0.5) * 0.5 * (1.0 - pool);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz);
#endif
}
