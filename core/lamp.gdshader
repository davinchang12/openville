shader_type spatial;
// A lamp of the color its mesh has: dull by day, bright at night.

global uniform float city_night;

void fragment() {
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = color;
	EMISSION = color * (0.3 + city_night * 4.0);
	ROUGHNESS = 0.5;
}
