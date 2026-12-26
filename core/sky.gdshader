shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// The sky you see: a ball round the camera, as far away as anything can be. Haze at the
// horizon, a sun, a moon, stars and drifting clouds: two texture reads a pixel, only above
// the horizon. The light and the mirror images the sky gives are sky_light.gdshader's.

#include "res://core/screen_color.gdshaderinc"

uniform vec3 zenith : source_color = vec3(0.14, 0.4, 0.75);
uniform vec3 horizon : source_color = vec3(0.76, 0.88, 0.94);
uniform vec3 glow : source_color = vec3(1.0, 0.94, 0.8);  // the sky round the sun
uniform vec3 cloud_lit : source_color = vec3(1.0);
uniform vec3 cloud_dark : source_color = vec3(0.6, 0.66, 0.74);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform float stars = 0.0;
uniform float cover = 0.0;  // 0 a few clouds, 1 none of the blue left
uniform float front = 0.0;  // a bank of cloud on its way over: 0 not yet to be seen, 1 all over the sky
uniform float front_cover = 0.0;
uniform vec2 front_from = vec2(1.0, 0.0);  // where on the horizon it comes up
uniform float haze = 0.0;
uniform vec3 town_light = vec3(0.0);  // what a city throws up at night, as light
uniform vec2 town_way = vec2(0.0, 1.0);  // which way it is, and how much of it is all round
uniform float town_round = 0.0;
uniform float flash = 0.0;
uniform float bolt = 0.0;  // which way the lightning is (radians)
uniform float gain = 1.0;  // how much brighter than its colors the sky is
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;

varying vec3 way;

void vertex() {
	way = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = CLIP_SPACE_FAR * POSITION.w;
}

float dice(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 d = normalize(way);
	float up = max(d.y, 0.0);
	float near_sun = max(dot(d, sun_dir), 0.0);
	vec3 low_sky = to_light(horizon);
	vec3 round_sun = to_light(glow);
	vec3 sky = mix(to_light(zenith), low_sky, exp(-up * mix(4.6, 0.9, haze)));
	// The side of the sky the sun is on is warmer, most of all along the horizon.
	float warm = pow(near_sun, 5.0) * exp(-up * 3.2) * 0.75 + pow(near_sun, 90.0) * 0.4;
	sky = mix(sky, round_sun, clamp(warm, 0.0, 1.0));

	// Over a city the night is not black: warm low down, and all of the cloud over it from under.
	vec3 town = town_light * mix(pow(max(dot(d.xz, town_way), 0.0), 6.0), 1.0, town_round);
	sky += town * exp(-up * mix(9.0, 4.0, town_round));

	float hidden = 0.0;
	vec3 cloud = vec3(0.0);
	if (d.y > 0.015) {
		vec2 at = d.xz / (d.y + 0.16) * 0.16;
		vec2 wind = vec2(0.0016, 0.0009) * TIME;
		float thick = texture(clouds, at + wind).r * 0.7 + texture(clouds, at * 3.3 + wind * 2.2).r * 0.3;
		// What is coming has a ragged edge, and is darkest right behind it.
		float under = 0.0;
		float shelf = 0.0;
		float bank = 0.0;  // (clear sky over you, cloud over there: down to the horizon it is dark)
		if (front > 0.0) {
			float past = dot(d.xz, front_from) + (thick - 0.5) * 0.5 - 1.3 + 2.6 * front;
			under = smoothstep(-0.12, 0.16, past);
			shelf = under * smoothstep(1.1, 0.1, past) * (1.0 - front * front) * front_cover;
			bank = under * front_cover * (1.0 - cover);
		}
		float over = mix(cover, front_cover, under);
		float edge = mix(0.56, 0.07, over);
		hidden = smoothstep(edge, edge + mix(0.2, 0.34, over), thick) * smoothstep(0.015, mix(mix(0.14, 0.05, under), 0.02, bank), d.y);
		hidden = max(hidden, shelf * smoothstep(0.015, 0.02, d.y));
		// Thin parts let the light through, thick ones are dark underneath.
		float lit = 1.0 - smoothstep(edge + 0.1, edge + 0.46, thick) * mix(0.65, 1.0, over);
		cloud = mix(to_light(cloud_dark), to_light(cloud_lit), lit);
		// (Not yet over you, it is as dark as the sky will be under it.)
		cloud = mix(cloud, vec3(dot(cloud, vec3(0.3, 0.5, 0.2))) * vec3(0.34, 0.4, 0.47), bank) * (1.0 - shelf * 0.55);
		cloud += round_sun * pow(near_sun, 10.0) * (1.0 - hidden) * 0.8;
		cloud += town * (0.35 + 0.9 * thick) * exp(-up * mix(6.0, 0.9, town_round));
		cloud = mix(low_sky, cloud, smoothstep(0.0, mix(mix(0.3, 0.08, under * front_cover), 0.016, bank), d.y));
	}
	if (stars > 0.01) {
		vec3 cell = floor(d * 110.0);
		float pick = dice(cell);
		vec3 off = fract(d * 110.0) - 0.5;
		float star = step(0.972, pick) * smoothstep(0.42, 0.0, length(off)) * fract(pick * 731.0);
		sky += vec3(0.9, 0.95, 1.0) * star * stars * smoothstep(0.02, 0.35, d.y) * 1.6;
		float to_moon = dot(d, moon_dir);
		vec3 across = d - moon_dir * to_moon;
		float face = smoothstep(0.99955, 0.99964, to_moon);
		float seas = texture(clouds, across.xz * 5.0 + across.y * 3.0).r;
		sky = mix(sky, vec3(1.25, 1.22, 1.1) * mix(0.65, 1.0, smoothstep(0.35, 0.6, seas)), face * stars);
		sky += vec3(0.3, 0.38, 0.55) * pow(max(to_moon, 0.0), 220.0) * 0.35 * stars;
	}
	sky += round_sun * smoothstep(0.99982, 0.99990, near_sun) * 9.0 * step(0.0, d.y + 0.01);
	sky = mix(sky, cloud, hidden * 0.95);
	sky += vec3(0.75, 0.8, 1.0) * flash * (0.25 + hidden * 0.5);
	if (flash > 0.15 && d.y > 0.0 && d.y < 0.5) {
		// The bolt itself: a jagged way down out of the cloud.
		float turned = atan(d.z, d.x) - bolt;
		float jag = abs(fract(d.y * 9.0 + bolt) - 0.5) * 0.1 + abs(fract(d.y * 23.0 + bolt * 3.0) - 0.5) * 0.04 + 0.05 * sin(d.y * 11.0 + bolt * 7.0);
		float off = atan(sin(turned), cos(turned)) + jag;
		sky += vec3(0.85, 0.88, 1.0) * smoothstep(0.004, 0.0005, abs(off)) * flash * 6.0;
	}
	// A touch of grain: a smooth sky shows steps on an 8-bit screen.
	sky *= 1.0 + (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.022;
	ALBEDO = to_screen(sky * gain);
	ALPHA = 1.0;
}
