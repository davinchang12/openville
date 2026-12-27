// What a shiny surface mirrors, worked out and not looked up: the sky from its horizon to
// its top, the street under it, and a sun. The sky's colors are core/day_night.gd's, in
// amounts of light.

global uniform vec3 sky_high;
global uniform vec3 sky_low;
global uniform vec3 sun_glint;  // the sun's color, as strong as it shines now
global uniform vec3 sun_way;  // toward it

/** How much of what a surface mirrors is seen at this angle, from 0 (straight on) to 1. */
float glance(vec3 normal, vec3 view) {
	float off = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	return off * off * off * off * off;
}

// The normal, or straight at you where a face has none: nothing worked out from it is then a
// number, and one such pixel is a white blot once light glows.
vec3 sound(vec3 normal, vec3 view) {
	return dot(normal, normal) > 0.5 ? normal : view;
}

/** `way`: where the eye's ray goes from here, in the world. `sun`: how much of the sun comes there. */
vec3 mirrored_in(vec3 way, float blurred, float sun) {
	vec3 sky = mix(sky_low, sky_high, smoothstep(0.0, 0.75, way.y));
	vec3 street = mix(sky_low * 0.22, sky_low * 0.1, smoothstep(0.0, -0.5, way.y));
	vec3 seen = mix(street, sky, smoothstep(-0.03 - blurred * 0.3, 0.05 + blurred * 0.3, way.y));
	float toward = clamp(dot(way, sun_way), 0.001, 1.0);
	return seen + sun_glint * sun * pow(toward, mix(420.0, 60.0, blurred)) * (1.0 - blurred) * 3.0;
}

vec3 mirrored(vec3 way, float blurred) {
	return mirrored_in(way, blurred, 1.0);
}
