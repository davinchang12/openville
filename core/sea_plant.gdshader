shader_type spatial;
render_mode cull_disabled;
// What grows on the sea floor (core/sea_plants.gd). UV.x is how far a point goes with the
// water, UV.y how near the tip it is; the colour is the plant's own.

#include "res://core/screen_color.gdshaderinc"

varying vec3 tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float along = dot(root.xz, vec2(0.31, 0.19));
	vec3 sway = vec3(sin(TIME * 0.75 + along + UV.y * 1.3), 0.0, cos(TIME * 0.56 + along * 1.3 + UV.y)) * UV.x;
	// (In metres out in the world, whatever size the plant is.)
	vec3 wide = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float tall = max(wide.y * 0.16, 0.12);
	VERTEX += vec3(dot(MODEL_MATRIX[0].xyz, sway), 0.0, dot(MODEL_MATRIX[2].xyz, sway)) / vec3(wide.x * wide.x, 1.0, wide.z * wide.z) * tall;
	tint = pow(COLOR.rgb, vec3(2.2)) * mix(0.72, 1.25, clamp(UV.y + VERTEX.y * 0.25, 0.0, 1.0));
}

void fragment() {
	ALBEDO = to_screen(tint);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
