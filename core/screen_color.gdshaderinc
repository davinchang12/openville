// The Compatibility renderer (phones, browsers) takes ALBEDO, EMISSION and the sky's COLOR
// the way a screen shows them, and hands over source_color uniforms like that too; the
// others work in amounts of light. Shaders here always count in light, so that a color
// halved, brightened or mixed comes out the same on every device.

vec3 to_light(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);  // (the engine's own)
#else
	return c;
#endif
}

vec3 to_screen(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
#else
	return c;
#endif
}

/** What a part shines with (MeshBatcher packs it): its hue, and in a half of how bright. */
vec3 glow_of(vec4 custom) {
	return pow(custom.rgb * custom.a * 2.0, vec3(2.2));
}
