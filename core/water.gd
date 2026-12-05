extends MeshInstance3D
## The sea (and the water in rivers and swamps, which are carved below sea level).
## One large plane that follows the player; waves come from scrolling normal maps.

const SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.07, 0.27, 0.36);
uniform vec3 shallow : source_color = vec3(0.16, 0.48, 0.52);
uniform sampler2D waves_a : hint_normal, repeat_enable;
uniform sampler2D waves_b : hint_normal, repeat_enable;
uniform float wave_strength = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz;
	vec3 na = texture(waves_a, uv * 0.031 + TIME * vec2(0.010, 0.006)).xyz;
	vec3 nb = texture(waves_b, uv * 0.053 - TIME * vec2(0.007, 0.011)).xyz;
	NORMAL_MAP = normalize(mix(na, nb, 0.5));
	NORMAL_MAP_DEPTH = wave_strength;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(shallow, deep, facing);
	ROUGHNESS = 0.06;
	METALLIC = 0.1;
	SPECULAR = 0.6;
}
"""

var follow: Node3D


func setup(sea_level: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(9000, 9000)
	mesh = plane
	position.y = sea_level
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("waves_a", Materials.noise_texture("water_a", 256, 0.04, true))
	m.set_shader_parameter("waves_b", Materials.noise_texture("water_b", 256, 0.07, true))
	material_override = m


func _process(_delta: float) -> void:
	if follow:
		position.x = snappedf(follow.global_position.x, 64.0)
		position.z = snappedf(follow.global_position.z, 64.0)
