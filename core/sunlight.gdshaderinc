// The sun by day where nothing throws a shadow into the picture (phones, browsers): how much of
// it comes to a place, and what it does there. core/sun_shade.gd keeps two maps of the ground
// from above, a fine one of what is near and a coarse one of the whole city, and one of them is
// read, once: by day in the place of the lamps' map, which is read by night.
//
// A map's green and blue say how high up the shade of what is solid reaches there (m over the
// sea, blue in more steps and only as far as 12 m), and red how much light comes through what
// stands or hangs over the ground there: trees, awnings, the houses of a village.
//
// (After core/mirrored.gdshaderinc, whose sun this is.)

global uniform sampler2D shade_near : filter_linear, repeat_enable;
global uniform sampler2D shade_far : filter_linear, repeat_enable;
global uniform vec4 shade_near_in;  // where there is one now: from (x, z) to (x, z)
global uniform vec4 shade_far_in;
global uniform vec4 shade_now;  // x: more than 0 while the sun is up and shines, and so far down (m) a ray is followed; y: how high the ground is where the eye is (m); zw: how far a ray goes to the sun for each metre it goes up

const float SHADE_NEAR_WIDE = 320.0;  // (SunShade.NEAR and FAR: how wide the map is, m)
const float SHADE_FAR_WIDE = 1600.0;

float shade_in(vec3 map, float high, float over) {
	float reaches = (map.b < 0.97 ? map.b * 16.0 : map.g * 260.0) - 4.0;
	return clamp((high - reaches) * 2.8 + 0.5, 0.0, 1.0) * (over < 3.6 ? mix(map.r, 1.0, clamp(over * 2.0 - 6.2, 0.0, 1.0)) : 1.0);
}

// How much of the sun there is `high` m over the sea and `over` m over the ground. `spot`: the
// pixel, by which the fine map goes over into the coarse one.
float sun_at(vec2 at, float high, float over, vec2 spot) {
	if (shade_now.x <= 0.0) {
		return 1.0;
	}
	vec2 near = min(at - shade_near_in.xy, shade_near_in.zw - at);
	float within = min(near.x, near.y);
	if (within > 14.0 || (within > 0.0 && within > 14.0 * fract(52.9829189 * fract(dot(spot, vec2(0.06711056, 0.00583715)))))) {
		return shade_in(textureLod(shade_near, at / SHADE_NEAR_WIDE, 0.0).rgb, high, over);
	}
	vec2 far = min(at - shade_far_in.xy, shade_far_in.zw - at);
	within = clamp(min(far.x, far.y) / 80.0, 0.0, 1.0);
	if (within <= 0.0) {
		return 1.0;
	}
	return mix(1.0, shade_in(textureLod(shade_far, at / SHADE_FAR_WIDE, 0.0).rgb, high, over), within);
}

// The same on something that stands still, which way it faces. A wall asks where the ray that comes to
// it would meet the ground, or the shade of an awning would lie on it as it does on the pavement
// (the map has no shade of a house on its own first steps behind a sunny wall: SunShade.OWN). A roof
// asks a step above itself, or it would lie in its own.
float sun_on(vec3 world, vec3 faces, float over, vec2 spot) {
	if (dot(faces, sun_way) <= 0.0) {
		return 0.0;
	}
	if (faces.y > 0.5) {
		return sun_at(world.xz, world.y + clamp(world.y - 0.5, 0.0, 1.0), over > 1.5 ? 9.0 : over, spot);
	}
	float down = over < 5.0 ? clamp(over, 0.0, shade_now.x) : 0.0;
	return sun_at(world.xz + faces.xz * 0.25 - shade_now.zw * down, world.y - down, over, spot);
}

#ifndef NO_LIGHT
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// x: how much of the sun comes here, y: SPECULAR. (fragment() says so.)
varying vec2 sunny;

// The engine's own sums (scene.glsl, light_compute), with the sun taken down by the shade. (Where none
// of it comes they would all be worked out for nothing: that is every wall turned from it, and the shade.)
void light() {
	if (!LIGHT_IS_DIRECTIONAL || sunny.x > 0.0) {
		float lit = dot(NORMAL, LIGHT);
		float up = max(lit, 0.0);
		vec3 comes = LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sunny.x : 1.0);
#ifdef SUN_WRAPS
		float falls = max(0.0, (lit + ROUGHNESS) / ((1.0 + ROUGHNESS) * (1.0 + ROUGHNESS))) / PI;
#else
		float falls = up / PI;
#endif
#ifdef SUN_SHINES_THROUGH
		DIFFUSE_LIGHT += comes * (falls + (1.0 / PI - falls) * BACKLIGHT);
#else
		DIFFUSE_LIGHT += comes * falls;
#endif
		if (up > 0.0) {
			vec3 between = normalize(VIEW + LIGHT);
			float a = ROUGHNESS * ROUGHNESS;
			float h = clamp(dot(NORMAL, between), 0.0, 1.0);
			float v = max(dot(NORMAL, VIEW), 0.0001);
			float k = a / (1.0 - h * h + h * h * a * a);
			float off = 1.0 - clamp(dot(LIGHT, between), 0.0, 1.0);
			vec3 f0 = mix(vec3(0.16 * sunny.y * sunny.y), ALBEDO, METALLIC);
			vec3 edge = f0 + (clamp(50.0 * f0.g, 0.0, 1.0) - f0) * off * off * off * off * off;
			SPECULAR_LIGHT += comes * edge * (up * k * k / PI * 0.5 / mix(2.0 * up * v, up + v, a) * SPECULAR_AMOUNT);
		}
	}
}
#endif
#endif
