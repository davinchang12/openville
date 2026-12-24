shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// Everything in a room you walk into (core/room.gd): its walls, floor and furniture, in one
// mesh. The light in it is worked out here from the room's own lamps, the same on every
// device: the engine's sun and sky know nothing of a roof on a renderer without shadows, and
// either flood a room or leave black holes in it. On a phone it is worked out at the corners
// of things, on a laptop at every point.
//
// COLOR is what a thing is painted (as the screen shows it), its alpha how much light gets
// to where it is (worked out once: corners, under furniture). UV.x says what it is made of
// (LOOK), UV.y how much it shines of itself. UV2 goes 0 to 1 across a picture. Everything is
// in the room's own space: x to the right, y up, z from the street inwards.

#include "res://core/screen_color.gdshaderinc"

const int MOST = 8;
const int WOOD = 1;
const int TILES = 2;
const int CHECKS = 3;
const int CARPET = 4;
const int PLANKS = 5;
const int BRICK = 6;
const int MIRROR = 7;
const int DANCE = 8;
const int GAME = 9;
const int POSTER = 10;
const int METAL = 11;
const int CLOTH = 12;
const int FILM = 13;
const int PANELS = 14;
const int STONE = 15;
const int GLASS = 16;

global uniform float city_night;
// xyz: where, w: how far it reaches (m).
uniform vec4 lamp_at[MOST];
// rgb: how bright (light, not screen), a: 0 a lamp, 1 the daylight in the window, above
// that a club's lamp that wanders and changes colour, each with a beat of its own.
uniform vec4 lamp_shine[MOST];
uniform int lamps = 0;
uniform vec3 ambient = vec3(0.3);
uniform sampler2D film : hint_default_black, filter_linear, repeat_disable;

varying vec3 at;
varying vec3 out_of;
varying vec3 lit;
varying vec3 eye;
varying flat int look;
varying float shine;

vec3 hue(float turn) {
	return clamp(abs(fract(turn + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

float dice(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 light_on(vec3 p, vec3 n) {
	vec3 sum = ambient * (0.86 + 0.14 * n.y);
	for (int i = 0; i < lamps; i++) {
		vec4 where = lamp_at[i];
		vec4 how = lamp_shine[i];
		vec3 color = how.rgb;
		if (how.a > 1.5) {
			float beat = TIME * 0.9 + how.a * 2.1;
			where.xz += vec2(sin(beat), cos(beat * 0.73)) * 1.5;
			color *= mix(vec3(0.25), hue(TIME * 0.11 + how.a * 0.27), 0.9) * (0.7 + 0.3 * sin(TIME * 13.4 + how.a));
		} else if (how.a > 0.5) {
			color *= 1.0 - 0.93 * city_night;
		}
		vec3 to = where.xyz - p;
		float off = length(to);
		float near = clamp(1.0 - off * off / (where.w * where.w), 0.0, 1.0);
		sum += color * near * near * (0.38 + 0.62 * clamp(dot(n, to / max(off, 0.05)), 0.0, 1.0));
	}
	return sum;
}

void vertex() {
	at = VERTEX;
	out_of = NORMAL;
	look = int(UV.x + 0.5);
	shine = UV.y;
	// (The room only stands and turns, so turning back is the same as turning over.)
	eye = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
#ifndef HIGH
	lit = light_on(VERTEX, normalize(NORMAL)) * COLOR.a;
#endif
}

// A line where `x` crosses a whole number, `half_wide` to each side of it, as soft as a pixel.
float line(float x, float half_wide, float blur) {
	return clamp((half_wide - abs(fract(x + 0.5) - 0.5)) / blur + 0.5, 0.0, 1.0) * clamp(1.4 - blur * 2.5, 0.0, 1.0);
}

void fragment() {
	vec3 n = normalize(out_of);
	vec3 side = abs(n);
	vec2 q = side.y > 0.6 ? at.xz : (side.x > 0.6 ? at.zy : at.xy);
	vec2 wide = max(fwidth(q), vec2(0.0002));
	vec3 color = COLOR.rgb;
	vec3 glow = color * shine;
	float gloss = 0.0;
	vec3 to_eye = normalize(eye - at);

	if (look == WOOD) {
		float grain = sin((q.y + 0.02 * sin(q.x * 5.0)) * 90.0 + sin(q.x * 3.1) * 2.0);
		color *= 0.94 + 0.06 * grain * clamp(1.0 - wide.y * 25.0, 0.0, 1.0);
		gloss = 0.10;
	} else if (look == PLANKS) {
		float row = floor(q.x / 0.16);
		float along = q.y / 1.7 + fract(row * 0.37);
		color *= 0.84 + 0.24 * dice(vec2(row, floor(along)));
		color *= 1.0 - 0.45 * max(line(q.x / 0.16, 0.02, wide.x / 0.16), line(along, 0.0025, wide.y / 1.7));
		color *= 0.96 + 0.04 * sin(q.x * 160.0 + sin(q.y * 4.0) * 3.0) * clamp(1.0 - wide.x * 40.0, 0.0, 1.0);
		gloss = 0.16;
	} else if (look == TILES) {
		vec2 cell = q / 0.3;
		color *= 0.95 + 0.07 * dice(floor(cell));
		color *= 1.0 - 0.28 * max(line(cell.x, 0.014, wide.x / 0.3), line(cell.y, 0.014, wide.y / 0.3));
		gloss = 0.22;
	} else if (look == CHECKS) {
		vec2 cell = floor(q / 0.42);
		float dark = mod(cell.x + cell.y, 2.0);
		color = mix(color, color * 0.16, mix(dark, 0.5, clamp(wide.x * 3.0 - 0.4, 0.0, 1.0)));
		gloss = 0.26;
	} else if (look == CARPET) {
		vec2 cell = floor(q * 90.0);
		color *= 0.9 + 0.2 * mix(dice(cell), 0.5, clamp(wide.x * 60.0, 0.0, 1.0));
		float figure = sin(q.x * 9.0) * sin(q.y * 9.0);
		color *= 1.0 + 0.12 * smoothstep(0.3, 0.5, figure);
	} else if (look == BRICK) {
		vec2 cell = vec2(q.x / 0.22, q.y / 0.075);
		cell.x += 0.5 * mod(floor(cell.y), 2.0);
		color *= 0.78 + 0.34 * dice(floor(cell));
		color = mix(color, vec3(0.42, 0.38, 0.34), 0.6 * max(line(cell.x, 0.03, wide.x / 0.22), line(cell.y, 0.08, wide.y / 0.075)));
	} else if (look == PANELS) {
		color *= 1.0 - 0.3 * line(q.x / 0.62, 0.012, wide.x / 0.62);
		color *= 1.0 + 0.10 * line(q.x / 0.62 + 0.03, 0.01, wide.x / 0.62);
	} else if (look == STONE) {
		float vein = sin(q.x * 3.1 + 2.6 * sin(q.y * 1.7 + 0.8 * sin(q.x * 4.3)));
		color *= 0.94 + 0.07 * vein - 0.10 * smoothstep(0.985, 1.0, vein);
		color *= 1.0 - 0.18 * max(line(q.x / 0.9, 0.004, wide.x / 0.9), line(q.y / 0.9, 0.004, wide.y / 0.9));
		gloss = 0.34;
	} else if (look == CLOTH) {
		color *= 0.94 + 0.06 * sin(q.x * 420.0) * sin(q.y * 420.0) * clamp(1.0 - wide.x * 120.0, 0.0, 1.0);
	} else if (look == METAL) {
		gloss = 0.55;
	} else if (look == GLASS) {
		gloss = 0.8;
	} else if (look == POSTER || look == GAME) {
		// Pictures of our own: a sun over hills, circles, bars, waves; a game's screen is the
		// same moving, with something that runs across it.
		float own = floor(color.b * 7.99);
		vec3 one = hue(color.r);
		vec3 two = hue(color.r + 0.36 + color.g * 0.3);
		vec2 u = UV2;
		float t = look == GAME ? TIME : 3.0;
		vec3 back = mix(two * 0.35, one * 0.75 + 0.1, u.y);
		float pic;
		if (own < 2.0) {
			pic = 1.0 - smoothstep(0.17, 0.18, length((u - vec2(0.5, 0.62)) * vec2(0.8, 1.0)));
			pic = max(pic, step(u.y, 0.26 + 0.07 * sin(u.x * 9.0 + own * 2.0 + (look == GAME ? t * 1.6 : 0.0))) * 0.6);
		} else if (own < 4.0) {
			pic = step(0.5, fract(length(u - vec2(0.5, 0.5)) * 6.0 - (look == GAME ? t * 0.7 : 0.0)));
		} else if (own < 6.0) {
			pic = step(u.y, 0.2 + 0.55 * dice(vec2(floor(u.x * 8.0), own + (look == GAME ? floor(t * 5.0) : 0.0))));
		} else {
			pic = step(0.72, sin(u.x * 26.0 + u.y * 8.0) * 0.5 + 0.5);
		}
		color = mix(back, mix(one, vec3(1.0, 0.93, 0.78), 0.55), pic * 0.9);
		if (look == GAME) {
			vec2 hero = vec2(fract(t * 0.21), 0.32 + 0.12 * abs(sin(t * 3.1)));
			color = mix(color, vec3(1.0), step(max(abs(u.x - hero.x), abs(u.y - hero.y)), 0.045));
			color *= 0.85 + 0.15 * sin(u.y * 300.0);
			glow = color * 1.15;
		} else {
			vec2 rim = step(abs(u - 0.5), vec2(0.46, 0.47));
			color = mix(vec3(0.86, 0.83, 0.76), color, rim.x * rim.y);
			glow = color * shine;
		}
	} else if (look == FILM) {
		color = vec3(0.0);
		glow = to_light(texture(film, vec2(UV2.x, 1.0 - UV2.y)).rgb) * 1.25;
	} else if (look == MIRROR) {
		// What a mirror shows, without drawing the room twice: its light and its dark, moving
		// with your eye.
		vec3 back = reflect(-to_eye, n);
		float up = back.y * 0.5 + 0.5;
		color = mix(ambient * 0.45 + 0.03, ambient * 0.9 + 0.16, smoothstep(0.2, 0.9, up));
		color += 0.10 * smoothstep(0.90, 1.0, sin((q.x + q.y * 0.6) * 4.0 + back.x * 3.0));
		glow = color * 0.85;
	} else if (look == DANCE) {
		vec2 cell = q / 0.75;
		float on = step(0.45, dice(floor(cell) + floor(TIME * 2.1)));
		vec3 pane = hue(dice(floor(cell)) + floor(TIME * 1.05) * 0.13);
		float edge = max(line(cell.x, 0.035, wide.x / 0.75), line(cell.y, 0.035, wide.y / 0.75));
		color = vec3(0.03);
		glow = pane * (0.10 + 0.55 * on) * (1.0 - edge);
		gloss = 0.3;
	}

#ifdef HIGH
	vec3 bright = light_on(at, n) * COLOR.a;
	if (gloss > 0.0) {
		vec3 shone = vec3(0.0);
		vec3 back = reflect(-to_eye, n);
		for (int i = 0; i < lamps; i++) {
			vec3 to = lamp_at[i].xyz - at;
			float off = length(to);
			float fade = clamp(1.0 - off / (lamp_at[i].w * 1.6), 0.0, 1.0);
			float day = lamp_shine[i].a > 0.5 && lamp_shine[i].a < 1.5 ? 1.0 - 0.93 * city_night : 1.0;
			shone += lamp_shine[i].rgb * day * fade * pow(max(dot(back, to / max(off, 0.05)), 0.0), 42.0);
		}
		glow += shone * gloss * COLOR.a;
	}
#else
	vec3 bright = lit;
	if (gloss > 0.2) {
		glow += ambient * gloss * COLOR.a * pow(1.0 - clamp(dot(n, to_eye), 0.0, 1.0), 4.0);
	}
#endif
	ALBEDO = to_screen(color * bright + glow);
}
