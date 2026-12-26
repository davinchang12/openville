shader_type spatial;
// The land: sand with ripples and footprints, grass that is never one green, what lies under
// the trees of a wood, mud, trodden ground and rock. What there is of each at a place is in
// the mesh's color (core/world_gen.gd `makeup`): red sand, green wood, blue mud, and in alpha
// how far off the nearest paving it is. Between two points of the mesh those only go over
// from one to the other; where grass ends and gravel begins is made out here, blade by blade and
// leaf by leaf (core/leaves.gd `ground`): of what there is less of, the pieces that lie highest
// are left. Two texture reads a pixel; a steep face takes its grain from the side.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/wet.gdshaderinc"
#include "res://core/land.gdshaderinc"

#ifdef HIGH
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform sampler2D strewn : filter_linear_mipmap, repeat_enable;  // r blades of grass, g fallen leaves, b grit
uniform float sea = 0.0;  // how high the sea stands (m)

varying vec3 world;
varying vec3 facing;
varying float broad;  // where a meadow is dry and where lush, seen from afar: patches as wide as fields

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	broad = sin(world.x * 0.023 + 1.7 * sin(world.z * 0.013)) * sin(world.z * 0.019 + 1.4 * sin(world.x * 0.011)) * 0.2;
	facing = NORMAL;
}

vec2 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// How much is seen of something with pieces so high (0 to 1), where a share of it lies. `soft`: from
// nearby a piece is there or not; from afar they run together.
float laid(float share, float high, float soft) {
	return smoothstep(0.0, 1.0, (share * (1.0 + soft) - (1.0 - high)) / soft);
}

void fragment() {
	vec3 n = normalize(facing);
	bool steep = n.y < 0.55;
	vec2 at = steep ? vec2(world.x + world.z, world.y) : world.xz;
	float away = distance(world, CAMERA_POSITION_WORLD);
	vec3 made = texture(strewn, at * 0.45).rgb;
	vec3 marks = texture(grain, at * 0.037).rgb;
	float wide = marks.g - 0.5;
	float spread = marks.r - 0.5;
	float fine = made.b - 0.42;
	float close = 1.0 - smoothstep(25.0, 70.0, away);
	// (The marks repeat every 27 m: over a hillside that was camouflage.)
	float even = smoothstep(30.0, 110.0, away);
	float over = world.y - sea;

	// How much there is of each, before its pieces are laid.
	float soft = mix(1.0, 0.3, close);
	float turf = smoothstep(0.78, 0.22, COLOR.r + (spread * 0.45 + wide * 0.2) * (1.0 - even * 0.7));
	float sand = 1.0 - laid(turf, made.r * 1.2, soft);
	float litter = smoothstep(0.2, 0.85, COLOR.g + spread * 0.5);
	float mud = smoothstep(0.18, 0.7, COLOR.b + spread * 0.4 + (made.b - made.r) * 0.35 * close);
	float off = COLOR.a * 16.0 - 2.0;
	float trodden = laid(1.0 - smoothstep(0.9, 3.1, off + spread * 2.8), made.b * 1.25, soft) * (1.0 - sand);
	float paved = 1.0 - smoothstep(-0.45, -0.05, off);
	float bare = max(1.0 - smoothstep(0.755, 0.835, n.y + spread * 0.09 + fine * 0.05 * close), smoothstep(160.0, 185.0, over + wide * 50.0));

	// Grass, blade by blade; yellower where it runs out into the sand.
	float blades = 0.52 + made.r * 1.05;
	vec3 color = mix(grass_at(mix(wide, broad, even * 0.9), over, 0.5 + spread * mix(0.9, 0.12, even)), DRY, smoothstep(0.9, 0.3, turf) * 0.6) * blades;
	// Under the trees: earth and moss, and leaves on it, here a drift of them and there a few. From afar
	// that is the trees' crowns.
	if (litter > 0.0) {
		float many = clamp(0.58 + wide * 0.8 + spread * 0.7, 0.0, 1.0);
		vec3 earth = mix(EARTH, MOSS, smoothstep(-0.2, 0.25, wide + spread * 0.5)) * (0.6 + 0.85 * made.b);
		float tone = mix(0.4, sin(made.g * 19.0) * 0.5 + 0.5, close * 0.8);
		vec3 fallen = mix(LITTER * 1.15, NEEDLES * 1.1, tone) * (0.75 + 0.4 * made.g);
		vec3 floor_of_wood = mix(color, earth, smoothstep(0.1, 0.85, many + fine * 0.5) * 0.7);
		floor_of_wood = mix(floor_of_wood, fallen, laid(many * 0.95, made.g, mix(0.95, 0.12, close)) * 0.9);
		floor_of_wood = mix(floor_of_wood, CANOPY * (1.0 + spread * 1.5), smoothstep(60.0, 260.0, away) * 0.9);
		color = mix(color, floor_of_wood, litter);
	}
	// Mud, and sedge that grows the thicker the more of it stands clear of the water.
	if (mud > 0.0) {
		float stands = over + wide * 1.6 + spread * 0.8;
		vec3 mire = mix(MUD * 1.25, SILT, smoothstep(-0.1, 0.8, stands)) * (0.65 + 0.8 * made.b);
		vec3 sedge = mix(SLIME, DRY * 0.75, smoothstep(0.3, 1.4, stands)) * (0.5 + 1.1 * made.r);
		mire = mix(mire, sedge, laid(smoothstep(-0.15, 0.95, stands), made.r * 1.15, soft));
		color = mix(color, mire, mud);
	}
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
	vec3 gravel = GRAVEL * (1.0 + wide * 0.35 + fine * 1.1);
	color = mix(color, gravel, trodden);
	// Rock: cracks and layers.
	if (bare > 0.0) {
		vec3 rock = mix(ROCK, HIGH_ROCK, smoothstep(120.0, 210.0, over)) * (1.0 + wide * 0.45 + fine * 0.5) * (1.0 - smoothstep(0.8, 1.0, marks.b) * 0.35);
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
	pool = max(pool, mud * smoothstep(0.44, 0.02, over + spread * 0.9 + (made.r - 0.4) * 0.3 * close));
	color = mix(color, color * 0.55 + POOL, pool * 0.85);
	ALBEDO = to_screen(color);
	ROUGHNESS = mix(mix(0.95, 0.38, max(damp * max(sand, mud), city_wet * 0.4)), mix(0.06, 0.4, made.b * mud), pool);
	SPECULAR = mix(0.25, 0.5, max(damp * sand, pool));
#ifdef HIGH
	vec2 bump = (texture(relief, at * 0.9).xy - 0.5) * 0.5 * (1.0 - pool);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz);
#endif
}
