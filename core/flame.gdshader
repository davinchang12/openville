shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A flame: an upright card that turns to the eye, its shape licked upward by moving waves.

#include "res://core/screen_color.gdshaderinc"

varying float own;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	own = fract(sin(dot(at.xz, vec2(12.9, 78.2))) * 437.5) * 6.283;
	// (Turned round the upright only: seen from above it still stands.)
	vec3 to_eye = INV_VIEW_MATRIX[3].xyz - at;
	vec3 ahead = normalize(vec3(to_eye.x, 0.0, to_eye.z) + vec3(0.0001, 0.0, 0.0));
	vec3 across = vec3(ahead.z, 0.0, -ahead.x);
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 world = at + across * VERTEX.x * size.x + vec3(0.0, 1.0, 0.0) * VERTEX.y * size.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float t = TIME * 5.0 + own;
	float x = (UV.x - 0.5) * 2.0;
	x += (0.22 * sin(up * 7.0 - t * 1.7) + 0.10 * sin(up * 15.0 - t * 2.9)) * up;
	float wide = 0.62 * (1.0 - up) * (0.35 + up * 1.9) + 0.03;
	float body = smoothstep(wide, wide * 0.25, abs(x)) * smoothstep(1.0, 0.72, up + 0.12 * sin(t * 1.3)) * smoothstep(0.0, 0.05, up);
	vec3 hot = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.72, 0.22), body * (1.0 - up * 0.6));
	ALBEDO = to_screen(hot);
	ALPHA = clamp(body * 0.95, 0.0, 1.0);
}
