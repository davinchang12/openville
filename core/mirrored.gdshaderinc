// What a shiny surface mirrors, worked out and not looked up: the sky from its horizon to
// its top, the street under it, and a sun. The sky's colors are core/day_night.gd's, in
// amounts of light.

global uniform vec3 sky_high;
global uniform vec3 sky_low;
global uniform vec3 sun_glint;  // the sun's color, as strong as it shines now
global uniform vec3 sun_way;  // toward it

/** `way`: where the eye's ray goes from here, in the world. */
vec3 mirrored(vec3 way, float blurred) {
	vec3 sky = mix(sky_low, sky_high, smoothstep(0.0, 0.75, way.y));
	vec3 street = mix(sky_low * 0.22, sky_low * 0.1, smoothstep(0.0, -0.5, way.y));
	vec3 seen = mix(street, sky, smoothstep(-0.03 - blurred * 0.3, 0.05 + blurred * 0.3, way.y));
	float toward = max(dot(way, sun_way), 0.0);
	return seen + sun_glint * pow(toward, mix(420.0, 60.0, blurred)) * (1.0 - blurred) * 3.0;
}
