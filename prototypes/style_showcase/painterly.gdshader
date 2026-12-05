// Painterly: soft, slightly irregular light falloff, warm light / cool shadow,
// and a strong colored atmospheric haze with distance.
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 haze_color : source_color = vec3(0.98, 0.78, 0.64);
uniform float haze_start = 12.0;
uniform float haze_end = 150.0;
uniform sampler2D brush_noise : repeat_enable;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = length(world_pos - CAMERA_POSITION_WORLD);
	float h = smoothstep(haze_start, haze_end, d) * 0.88;
	float n = texture(brush_noise, world_pos.xz * 0.08 + vec2(world_pos.y * 0.07)).r;
	vec3 base = albedo.rgb * mix(0.9, 1.1, n);
	ALBEDO = base * (1.0 - h);
	EMISSION = haze_color * h;
}

void light() {
	float n = texture(brush_noise, world_pos.zy * 0.12 + vec2(world_pos.x * 0.05)).r;
	float ndl = dot(NORMAL, LIGHT) + (n - 0.5) * 0.4;
	float lit = smoothstep(-0.05, 0.4, ndl) * smoothstep(0.15, 0.85, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * lit;
}
