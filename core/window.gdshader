shader_type spatial;
// A window someone lives behind, on a thing with a mesh of its own: the sky mirrored in the
// glass, and behind it a hint of a room (rooms.gdshaderinc). At night its lamp is on, as
// bright as the dice of where the window is say.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/rooms.gdshaderinc"

global uniform float city_night;

uniform vec4 tint : source_color = vec4(1.0);

varying vec3 place;
varying vec3 facing;
varying vec3 look;  // from the eye, in the thing's own axes

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat3 axes = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	place = VERTEX * size;
	facing = NORMAL / size;
	look = place - (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * axes;
}

void fragment() {
	vec3 n = normalize(facing);
	vec4 luck = room_dice(floor(place / 3.4));
	vec3 lamp = mix(vec3(1.0, 0.62, 0.3), vec3(1.0, 0.87, 0.68), luck.y) * (0.2 + luck.x * 0.8);
	ALBEDO = to_screen(to_light(tint.rgb) * 0.35);
	METALLIC = 0.35;
	SPECULAR = 0.9;
	ROUGHNESS = 0.05;
	EMISSION = to_screen(room_behind(place, n, look, lamp, city_night));
}
