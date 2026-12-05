// Cel / comic shading: hard two-tone light. Shadow color comes from the ambient light.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);

void fragment() {
	ALBEDO = albedo.rgb;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = step(0.02, ndl) * step(0.5, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * lit;
}
