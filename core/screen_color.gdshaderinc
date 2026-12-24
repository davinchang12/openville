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

// What a part shines with: CUSTOM0.x as MeshBatcher packs it, a byte each for red, green
// and blue, 255 for twice what a color can say.
vec3 glow_of(float code) {
	return pow(mod(floor(vec3(code, code / 256.0, code / 65536.0)), 256.0) / 127.5, vec3(2.2));
}
