shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// A lamp's light in dark water (core/submarine.gd), on a cone that is a metre wide a metre
// out: brightest at the lamp, gone at its end, and with no edge to it, since looked at from
// the side there is least of the water between you and the rim that is lit.

varying float out_by;
varying vec3 facing;

void vertex() {
	out_by = -VERTEX.z;
	facing = normalize(MODELVIEW_NORMAL_MATRIX * vec3(VERTEX.xy / max(out_by, 0.01), 1.0));
}

void fragment() {
	float seen = abs(dot(normalize(facing), VIEW));
	float left = 1.0 - out_by;
	ALBEDO = vec3(0.62, 0.86, 0.9);
	ALPHA = smoothstep(0.05, 0.75, seen) * left * left * 0.3;
}
