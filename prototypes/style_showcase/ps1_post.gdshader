// Applied to the low-resolution image: reduce colors with an ordered (Bayer) dither.
shader_type canvas_item;

uniform float levels = 20.0;
uniform float pixel_size = 4.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	ivec2 p = ivec2(mod(floor(FRAGCOORD.xy / pixel_size), 4.0));
	int i = p.x + p.y * 4;
	float bayer[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	float threshold = (bayer[i] + 0.5) / 16.0 - 0.5;
	c.rgb = floor(c.rgb * levels + threshold + 0.5) / levels;
	COLOR = c;
}
