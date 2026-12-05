shader_type spatial;
// Road surface. Far terrain is coarse (a vertex every 16 m) and would poke through the
// road, so the road rises a little with distance from the camera. Within NEAR meters the
// terrain is always detailed and the road sits exactly on it.

uniform vec4 albedo : source_color = vec4(0.25, 0.25, 0.25, 1.0);
uniform float roughness = 0.9;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform float grain_amount = 0.0;
uniform float grain_scale = 0.08;
uniform float near_distance = 260.0;
uniform float far_distance = 520.0;
uniform float far_lift = 2.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(world_pos, CAMERA_POSITION_WORLD);
	VERTEX.y += smoothstep(near_distance, far_distance, d) * far_lift;
}

void fragment() {
	float g = texture(grain, world_pos.xz * grain_scale).r;
	ALBEDO = albedo.rgb * mix(1.0, 0.75 + g * 0.5, grain_amount);
	ROUGHNESS = roughness;
}
