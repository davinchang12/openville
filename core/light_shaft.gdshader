shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
// Daylight coming down through the waves (core/diving.gd): soft at both edges, gone at its
// foot, and never quite still.

uniform float strength = 0.15;

void fragment() {
	float across = sin(UV.x * PI);
	float flicker = 0.6 + 0.4 * sin(TIME * (0.5 + fract(UV2.x * 0.37)) + UV2.x * 2.4);
	ALBEDO = vec3(0.55, 0.95, 0.95);
	ALPHA = across * across * (1.0 - UV.y) * (1.0 - UV.y) * smoothstep(0.0, 0.03, UV.y) * strength * flicker;
}
