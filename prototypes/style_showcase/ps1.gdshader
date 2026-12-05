// Retro PS1 look: vertices snapped to a coarse screen grid (wobble), per-vertex lighting,
// tiny nearest-filtered textures and distance fog.
shader_type spatial;
render_mode vertex_lighting, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : filter_nearest, repeat_enable;
uniform float snap_resolution = 110.0;
uniform vec3 fog_color : source_color = vec3(0.78, 0.6, 0.58);
uniform float fog_start = 20.0;
uniform float fog_end = 85.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_pos, 1.0);
	vec2 ndc = clip.xy / clip.w;
	ndc = floor(ndc * snap_resolution) / snap_resolution;
	clip.xy = ndc * clip.w;
	POSITION = clip;
}

void fragment() {
	vec3 an = abs(world_normal);
	vec2 uv = an.y > max(an.x, an.z) ? world_pos.xz : (an.x > an.z ? world_pos.zy : world_pos.xy);
	vec3 t = texture(tex, uv * 0.6).rgb;
	float f = smoothstep(fog_start, fog_end, length(world_pos - CAMERA_POSITION_WORLD));
	ALBEDO = albedo.rgb * mix(vec3(0.8), vec3(1.1), t) * (1.0 - f);
	EMISSION = fog_color * f;
}
