shader_type spatial;
render_mode cull_disabled;
// The sea: its color goes by how deep it is, from pale over the sand to blue, the swell lifts
// it (what floats asks Water.swell), small waves catch the sun, foam washes up where it is
// shallow and the open sea is near, and in a wind the crests break. Three texture reads a
// pixel, a fourth in the shallows; the shade is read at each point of its net.

#include "res://core/screen_color.gdshaderinc"
#include "res://core/mirrored.gdshaderinc"
#include "res://core/swell.gdshaderinc"
#include "res://core/wind.gdshaderinc"
#include "res://core/wet.gdshaderinc"
#include "res://core/sunlight.gdshaderinc"

global uniform float city_night;

uniform vec3 sand : source_color = vec3(0.62, 0.8, 0.68);
uniform vec3 shallow : source_color = vec3(0.12, 0.62, 0.64);
uniform vec3 deep : source_color = vec3(0.02, 0.24, 0.4);
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 world;
varying float sun;  // how much of it comes there
varying vec3 lift;  // of the swell: y how high it stands, x and z how it leans

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lift = swell_at(world.xz, deep_at(world.xz), distance(world, CAMERA_POSITION_WORLD));
	VERTEX.y += lift.y;
	world.y += lift.y;
	// (Far out its points are too wide apart for any.)
	sun = mix(sun_at(world.xz, world.y, 0.0, vec2(0.0)), 1.0, clamp(distance(world, CAMERA_POSITION_WORLD) / 60.0 - 1.0, 0.0, 1.0));
}

void fragment() {
	vec2 at = world.xz;
	float away = distance(world, CAMERA_POSITION_WORLD);
	vec3 a = texture(waves, at * 0.12 + TIME * vec2(0.021, 0.014)).xyz;
	vec3 b = texture(waves, at.yx * 0.029 - TIME * vec2(0.0042, 0.0068)).xyz;
	vec2 slope = (a.xy - 0.5) * 0.34 + (b.xy - 0.5) * 0.3;
	slope *= (0.8 + 0.7 * length(wind_now.xy)) * mix(1.0, 0.35, smoothstep(60.0, 1200.0, away));
	slope += lift.xz;
	NORMAL = normalize((VIEW_MATRIX * vec4(-slope.x, 1.0, -slope.y, 0.0)).xyz);
	if (!FRONT_FACING) {
		// From below: overhead the sky comes through it, further off it mirrors the deep.
		float up = (world.y - CAMERA_POSITION_WORLD.y) / max(away, 0.01) + (slope.x + slope.y) * 1.4;
		vec3 through = mix(vec3(0.01, 0.12, 0.16), vec3(0.34, 0.8, 0.82), smoothstep(0.5, 0.95, up));
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = to_screen(through * (1.0 - city_night * 0.93));
	} else {

		vec2 on_map = (at - depth_area.xy) * depth_area.zw;
		float depth = texture(depths, on_map).r;
		depth *= depth * depth_range;
		vec3 color = mix(to_light(sand), to_light(shallow), smoothstep(0.0, 1.6, depth));
		color = mix(color, to_light(deep), smoothstep(1.2, 9.0, depth));
		// Under cloud it is as grey as what is over it.
		color = mix(color, vec3(dot(color, vec3(0.3, 0.5, 0.2))) * vec3(0.62, 0.85, 0.86), air_now.z * 0.6);
		float foam = 0.0;
		if (depth < 1.1) {
			// Out on the coast the water round about is deep; in a swamp or a river it is not.
			float open = smoothstep(0.17, 0.33, textureLod(depths, on_map, 5.0).r);
			// (There no sand shines through it either: it is brown and green with what rots in it.)
			color = mix(color, vec3(0.062, 0.085, 0.04), (1.0 - open) * smoothstep(1.1, 0.45, depth) * 0.85);
			// A soft white edge where it meets the land, frayed and thinner further out, and now
			// and then the last of a wave rolling in.
			float lace = a.x + b.y + a.y * 0.6 - 1.3;  // -0.4 to 0.4
			float edge = depth + lace * 0.35;
			float wave = smoothstep(0.55, 1.0, sin(depth * 8.0 + TIME * 0.7 + b.x * 7.0)) * smoothstep(-0.05, 0.3, lace);
			foam = max(smoothstep(0.3, -0.02, edge) * 0.8, wave * smoothstep(1.1, 0.35, depth) * 0.65) * open;
		}
		// A sea that runs high breaks: white on the crests, torn by the small waves.
		foam = max(foam, smoothstep(0.32, 0.62, lift.y + (a.x + b.y - 1.0) * 0.5) * smoothstep(1.0, 1.7, sea_now.y) * 0.7);
		ALBEDO = to_screen(mix(color * 0.8, vec3(0.92, 0.96, 0.95), foam));
		ROUGHNESS = mix(mix(0.07, 0.2, smoothstep(100.0, 1500.0, away)), 0.8, foam);
		SPECULAR = 0.5;
		// The sun's path over the water: sparks where a small wave happens to face it.
		vec3 way = normalize(world - CAMERA_POSITION_WORLD);
		vec3 facet = normalize(vec3(-(a.x - 0.5) * 0.9 - (b.x - 0.5) * 0.7 - lift.x, 1.0, -(a.y - 0.5) * 0.9 - (b.y - 0.5) * 0.7 - lift.z));
		float toward = max(dot(reflect(way, facet), sun_way), 0.0);
		EMISSION = to_screen(sun_glint * sun * smoothstep(0.985, 0.999, toward) * 0.55 * (1.0 - foam));
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	sunny = vec2(sun, SPECULAR);
#endif
}
