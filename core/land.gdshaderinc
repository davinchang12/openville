// What the land is made of, for the ground (terrain.gdshader) and for what grows out of it
// (undergrowth.gdshader) or was worn into it (track.gdshader): the grass of a tuft is that of the
// meadow it stands in.

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;  // r fine, g wide, b cracks

const vec3 DRY = vec3(0.3467, 0.3515, 0.0976);
const vec3 LUSH = vec3(0.0976, 0.2122, 0.0482);
const vec3 HILL = vec3(0.2384, 0.2789, 0.0782);
const vec3 LITTER = vec3(0.1221, 0.0823, 0.0423);
const vec3 NEEDLES = vec3(0.2159, 0.1413, 0.0685);
const vec3 CANOPY = vec3(0.0545, 0.1413, 0.0284);
const vec3 MUD = vec3(0.0742, 0.0578, 0.0331);
const vec3 SLIME = vec3(0.1144, 0.1441, 0.0395);
const vec3 EARTH = vec3(0.1050, 0.0850, 0.0450);
const vec3 MOSS = vec3(0.1000, 0.1350, 0.0400);
const vec3 SILT = vec3(0.1150, 0.1050, 0.0500);
const vec3 POOL = vec3(0.0100, 0.0230, 0.0190);  // what of the sky is in standing water
const vec3 SAND = vec3(0.7454, 0.6105, 0.3419);
const vec3 GRAVEL = vec3(0.3515, 0.2961, 0.2016);
const vec3 PAVED = vec3(0.1470, 0.1470, 0.1329);
const vec3 ROCK = vec3(0.2051, 0.1812, 0.1441);
const vec3 HIGH_ROCK = vec3(0.2831, 0.2582, 0.2122);

// How much is seen of something with pieces so high (0 to 1), where a share of it lies. `soft`: from
// nearby a piece is there or not; from afar they run together.
float laid(float share, float high, float soft) {
	return smoothstep(0.0, 1.0, (share * (1.0 + soft) - (1.0 - high)) / soft);
}

// Grass, dry in patches and lush in others, yellower up on the hills. `tuft`: 0 to 1, from
// one to the next.
vec3 grass_at(float wide, float over, float tuft) {
	float dry = smoothstep(-0.12, 0.36, wide + smoothstep(35.0, 120.0, over) * 0.12 + (tuft - 0.5) * 0.4) * 0.68;
	return mix(mix(LUSH, DRY, dry), HILL, smoothstep(50.0, 130.0, over) * 0.55);
}
