// The walls of big buildings, and of every building far away: a wall whose windows are
// drawn here and not built, so a tower of forty floors is a handful of triangles and a
// block a kilometre off still has its lights on at night. And what else is cheaper drawn than
// built: the ribs of a shed, the tiles of a roof, the doors of a container.
//
// UV counts windows along a wall and floors up it, so a whole number of them fits whatever
// the wall's size; `blur` is fwidth(UV). `style` and `own` come out of the wall's code (see
// MeshBatcher.put_face()): how its windows look, and its own dice.
//   0 plain   1 a window to each room   2 glass from floor to floor   3 a band of glass
//   4 tall windows between piers   5 ribbed sheet, a few windows high up   6 it shines itself
//   7 a flat roof (facade.gdshader has it: only from afar)
// Those from 8 on have no windows, and UV is in metres but for a container's (see its shape in
// core/yards.gd):
//   8 a container   9 boards, one over the other   10 roof tiles   11 a roof of ribbed sheet
//   12 bricks

#ifndef THE_HOUR
#define THE_HOUR
global uniform float city_late;  // 0 through the evening, 1 in the small hours, when nearly everyone sleeps (core/day_night.gd)
#endif

vec4 facade_dice(vec3 p) {
	vec4 q = fract(p.xyzx * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

/** How much of the pixel is between low and high, across the cell and up it. */
float facade_pane(vec2 at, vec2 low, vec2 high, vec2 blur) {
	vec2 within = clamp((at - low) / blur + 0.5, 0.0, 1.0) * clamp((high - at) / blur + 0.5, 0.0, 1.0);
	return within.x * within.y;
}

/** Is a pattern that comes back every `every` still to be told apart here (1), or finer than a pixel (0)? */
float facade_near(float blur, float every) {
	return clamp(1.6 - 3.2 * blur / every, 0.0, 1.0);
}

/** A steel box: ribs down its sides, a frame round them, doors at one end, rust where it has been
	knocked. UV.x: 0 to 1 along a side, 2 to 3 across the doors, 4 to 5 across the other end, 6 to
	7 along the top; UV.y 0 to 1. */
vec3 facade_container(vec2 uv, vec2 blur, float own, vec3 color) {
	float side = floor(uv.x * 0.5);
	vec2 size = vec2(side < 0.5 || side > 2.5 ? 6.06 : 2.44, side > 2.5 ? 2.44 : 2.55);
	vec2 at = vec2(uv.x - side * 2.0, uv.y) * size;
	blur *= size;
	vec4 luck = facade_dice(vec3(own, 3.0, 8.0));
	vec2 edge = min(at, size - at);
	vec3 plain = color;
	bool doors = side > 0.5 && side < 1.5;
	if (doors) {
		// Two leaves, two bars down each with their handles.
		float leaf = abs(at.x - 1.22);
		color *= 0.94 - 0.5 * (1.0 - smoothstep(0.015, 0.03 + blur.x, leaf));
		float bar = min(abs(leaf - 0.32), abs(leaf - 0.78));
		color = mix(color, vec3(0.36, 0.38, 0.4), 1.0 - smoothstep(0.022, 0.04 + blur.x, bar));
		color *= 1.0 - 0.45 * facade_pane(vec2(abs(leaf - 0.55), at.y), vec2(-1.0, 1.0), vec2(0.26, 1.1), blur);
	} else {
		float rib = fract(at.x / 0.28);
		float raised = smoothstep(0.06, 0.16, rib) - smoothstep(0.24, 0.34, rib);
		float sunk = smoothstep(0.5, 0.6, rib) - smoothstep(0.74, 0.84, rib);
		color *= 1.0 + (0.2 * raised - 0.3 * sunk + 0.02) * facade_near(blur.x, 0.28);
	}
	if (side < 0.5 && luck.x > 0.35) {
		// Whose it is: a stripe from end to end, or a sign, round or slanting, and two lines by it.
		vec3 ink = luck.z > 0.35 ? vec3(0.78, 0.76, 0.7) : plain * 0.3;
		vec2 off = at - vec2(1.5 + 3.0 * luck.y, 1.55);
		float soft = max(blur.x, blur.y) + 0.01;
		float drawn;
		if (luck.x > 0.8) {
			drawn = facade_pane(at, vec2(-1.0, 0.95), vec2(9.0, 1.4), blur);
		} else {
			float away = luck.x > 0.58 ? length(off) - 0.42 : max(abs(off.x + off.y * 0.5) - 0.36, abs(off.y) - 0.42);
			drawn = (1.0 - smoothstep(0.0, soft, away)) * smoothstep(-0.16 - soft, -0.16, away + 0.3 * step(0.0, off.y));
			drawn = max(drawn, facade_pane(off, vec2(0.65, 0.04), vec2(2.1, 0.26), blur));
			drawn = max(drawn, facade_pane(off, vec2(0.65, -0.24), vec2(1.6, -0.1), blur));
		}
		color = mix(color, ink * (color / max(plain, vec3(0.02))), drawn * 0.9);
	}
	// The frame, its castings at the corners, and what the years have done.
	float frame = 1.0 - smoothstep(0.09, 0.11 + max(blur.x, blur.y), min(edge.x, edge.y));
	color = mix(color, plain * 0.72, frame);
	color *= 1.0 - 0.6 * step(edge.x, 0.18) * step(edge.y, 0.13);
	vec4 worn = facade_dice(vec3(floor(at.x * 3.0), own, 5.0));
	float run = smoothstep(0.8, 1.0, worn.x) * smoothstep(0.5, 0.1, abs(fract(at.x * 3.0) - 0.5)) * smoothstep(2.5 - 2.2 * worn.z, 2.5, at.y) * luck.w;
	color = mix(color, vec3(0.16, 0.06, 0.03), clamp(run * 0.8 + 0.5 * smoothstep(0.28, 0.0, at.y + 0.2 * worn.y) * step(side, 2.5), 0.0, 0.7));
	return color * (0.9 + 0.16 * luck.y);
}

/** Boards, tiles, ribbed sheet and bricks: UV in metres. */
vec3 facade_stuff(vec2 uv, vec2 blur, float style, float own, vec3 color) {
	if (style < 8.5) {
		return facade_container(uv, blur, own, color);
	}
	// (Paler and darker in wide patches, whatever it is.)
	color *= 0.97 + 0.06 * sin(uv.x * 0.9 + own) * sin(uv.y * 1.3 + own * 1.7);
	if (style < 9.5) {
		float row = uv.y / 0.21;
		float lap = fract(row);
		float board = facade_dice(vec3(floor(row), own, 4.0)).x;
		color *= mix(0.93, (0.68 + 0.32 * smoothstep(0.0, 0.2, lap)) * (0.95 + 0.07 * board), facade_near(blur.y, 0.21));
		return color * mix(0.78, 1.0, smoothstep(0.0, 0.9, uv.y));
	}
	if (style < 10.5) {
		vec2 tile = vec2(uv.x / 0.3, uv.y / 0.36);
		tile.x += 0.5 * mod(floor(tile.y), 2.0);
		vec2 on = fract(tile) - vec2(0.5, 0.0);
		float round_top = 1.0 - 4.0 * on.x * on.x;
		float baked = facade_dice(vec3(floor(tile), own)).x;
		float near = facade_near(max(blur.x, blur.y), 0.32);
		return color * mix(0.88, (0.7 + 0.3 * round_top) * (0.72 + 0.28 * smoothstep(0.0, 0.22, on.y)) * (0.92 + 0.26 * baked), near);
	}
	if (style < 11.5) {
		float seam = abs(fract(uv.x / 0.5) - 0.5) * 2.0;
		float lap = fract(uv.y / 2.7);
		float sheet = facade_dice(vec3(floor(uv.x / 0.5), floor(uv.y / 2.7), own)).x;
		color *= 1.0 + (0.16 * smoothstep(0.84, 0.92, seam) - 0.24 * (smoothstep(0.66, 0.78, seam) - smoothstep(0.8, 0.86, seam))) * facade_near(blur.x, 0.5);
		return color * (0.94 + 0.08 * sheet) * (1.0 - 0.18 * smoothstep(0.03, 0.0, lap) * facade_near(blur.y, 0.3));
	}
	vec2 brick = uv / vec2(0.44, 0.15);
	brick.x += 0.5 * mod(floor(brick.y), 2.0);
	vec2 joint = fract(brick);
	float baked = facade_dice(vec3(floor(brick), own)).x;
	float laid = facade_pane(joint, vec2(0.05, 0.14), vec2(1.0), blur / vec2(0.44, 0.15));
	color *= mix(0.97, mix(1.3, 0.84 + 0.26 * baked, laid), facade_near(blur.y, 0.15));
	return color * mix(0.74, 1.0, smoothstep(0.0, 1.1, uv.y));
}

/** Turns `color` (light) into the wall with its windows. How much of it is glass comes back. */
float facade_look(vec2 uv, vec2 blur, float style, float own, float night, inout vec3 color, out vec3 shine) {
	shine = vec3(0.0);
	blur = max(blur, vec2(0.0001));
	if (style > 7.5) {
		color = facade_stuff(uv, blur, style, own, color);
		return 0.0;
	}
	if (style > 5.5) {
		shine = color * (0.15 + night * 1.6);
		return 0.0;
	}
	if (style < 0.5) {
		return 0.0;
	}
	vec2 cell = floor(uv);
	vec2 at = uv - cell;
	vec2 low = vec2(0.24, 0.26);
	vec2 high = vec2(0.76, 0.76);
	float lived_in = 0.42;
	bool office = style > 1.5 && style < 2.5;
	vec3 pale = vec3(0.09, 0.15, 0.2);
	vec4 storey = facade_dice(vec3(cell.y, own, 7.0));
	// Smaller than a pixel, windows are as dark a wall as their share of it.
	float small = smoothstep(0.45, 1.1, max(blur.x, blur.y));
	float cross_wall = 0.0;
	if (style > 4.5) {
		// Ribs, a lap where the sheets meet, a foot of masonry and what the rain has left.
		low = vec2(0.2, 0.68);
		high = vec2(0.8, 0.84);
		lived_in = 0.1;
		float rib = fract(uv.x * 9.0);
		color *= 1.0 + (0.15 * (smoothstep(0.05, 0.2, rib) - smoothstep(0.3, 0.45, rib)) - 0.24 * (smoothstep(0.55, 0.7, rib) - smoothstep(0.8, 0.95, rib))) * facade_near(blur.x, 0.111);
		vec4 stain = facade_dice(vec3(floor(uv.x * 9.0), own, 31.0));
		color *= 1.0 - 0.22 * smoothstep(0.6, 1.0, stain.x) * smoothstep(0.1, 0.95, uv.y) * (1.0 - small);
		color *= 1.0 - 0.3 * smoothstep(0.012 + blur.y, 0.0, abs(uv.y - 0.56));
		color = mix(color, vec3(0.32, 0.31, 0.29) * (0.92 + 0.12 * step(0.5, fract(uv.y * 24.0))), smoothstep(0.17 + blur.y, 0.17, uv.y));
		color *= mix(1.0, 0.72, smoothstep(0.92 - blur.y, 0.92, uv.y));
		// (Only every third bay has a window: a shed is dark.)
		high.y = mod(cell.x + own, 3.0) < 1.5 ? high.y : -1.0;
	} else if (style > 3.5) {
		low = vec2(0.17, 0.1);
		high = vec2(0.83, 0.9);
		lived_in = 0.34;
	} else if (style > 2.5) {
		low = vec2(-1.0, 0.3);
		high = vec2(2.0, 0.84);
		cross_wall = 1.0;
	} else if (office) {
		// Three skins: panes in a grid, bands from corner to corner, fins from foot to crown.
		float skin = mod(own, 3.0);
		low = skin > 1.5 ? vec2(0.13, -1.0) : vec2(skin > 0.5 ? -1.0 : 0.03, 0.17);
		high = skin > 1.5 ? vec2(1.0, 2.0) : vec2(skin > 0.5 ? 2.0 : 0.97, 0.97);
		lived_in = 0.3;
		pale = color * 0.42;
		color *= skin > 1.5 ? 1.25 : 0.8;
		// The machines have a floor to themselves now and then, behind louvres.
		if (mod(cell.y + own, 13.0) > 11.5) {
			color *= mix(0.45, 0.3 + 0.35 * step(0.5, fract(at.y * 7.0)), facade_near(blur.y, 0.14));
			high.y = -1.0;
		}
	}
	vec2 size = max(min(high, vec2(1.0)) - max(low, vec2(0.0)), vec2(0.0));
	float glass = mix(facade_pane(at, low, high, blur), size.x * size.y, small);
	if (cell.y < 0.0) {
		glass = 0.0;
	}
	// Who is at home, and who still works. A flat has two windows side by side (which two goes by
	// the floor), and its people are in or they are not. An office goes by the floor: most are
	// dark, on some a team is late, along one stretch of it, and on one or two they clean.
	float room = office ? floor((cell.x + floor(storey.w * 6.0)) / 6.0) : floor((cell.x + step(0.5, storey.w)) * 0.5);
	vec4 luck = facade_dice(vec3(cell, own + 3.0));
	vec4 home = facade_dice(vec3(room, cell.y, own + 19.0));
	float up = clamp((at.y - low.y) / (high.y - low.y), 0.0, 1.0);
	if (office) {
		up = at.y;
	}
	// By day the glass has the sky in it: paler toward the top of each pane, and in slow wide
	// sweeps across all of them, where a cloud or the tower opposite stands in it. Half of the
	// rooms have their blind down, some further than others.
	float blind = max(luck.y * 1.3 - 0.65, 0.0) * (office ? 0.45 : 1.0);
	float covered = smoothstep(1.0 - blind, 1.03 - blind, up) * step(0.01, blind) * (1.0 - small);
	vec3 sky = pale * (0.85 + 0.3 * luck.w * (1.0 - small)) + vec3(0.05, 0.07, 0.09) * at.y;
	float sweep = sin(uv.x * 0.31 + uv.y * 0.17 + own) + sin(uv.y * 0.29 - uv.x * 0.13 + own * 1.7);
	sky += (office ? vec3(0.14, 0.18, 0.22) : vec3(0.05, 0.07, 0.09)) * smoothstep(0.1, 0.9, sweep) * (1.0 - 0.55 * small);
	sky = mix(sky, vec3(0.36, 0.34, 0.3) * (0.7 + 0.3 * luck.z), covered * 0.75);
	// A sill's shade at the head of a deep window, and the walls between rooms behind a band.
	sky *= 1.0 - 0.45 * smoothstep(0.86, 1.0, up) * (1.0 - small) * (office ? 0.0 : 1.0);
	sky *= 1.0 - 0.5 * cross_wall * (1.0 - smoothstep(0.02, 0.03 + blur.x, min(at.x, 1.0 - at.x))) * (1.0 - small);
	color = mix(color, sky, glass);
	float alight;
	vec3 bulb;
	if (office) {
		float late = step(0.4 + 0.45 * city_late, storey.x) * step(0.6 + 0.2 * city_late, home.x);
		float cleaned = step(0.93, storey.x);
		alight = mix(max(late * step(0.12, luck.x), cleaned), lived_in * (1.0 - 0.7 * city_late), small);
		bulb = mix(vec3(1.0, 0.76, 0.48), vec3(0.62, 0.82, 1.0), step(0.55, storey.y) * 0.8) * (0.8 + 0.2 * luck.y);
	} else {
		// (One of the two may be the bedroom, already dark. Each home goes to bed at its own time.)
		float up_yet = 1.0 - 0.85 * city_late;
		alight = mix(step(home.x, lived_in * 1.2 * up_yet) * step(luck.x, 0.8), lived_in * up_yet, small);
		bulb = mix(vec3(1.0, 0.5, 0.2), vec3(1.0, 0.76, 0.46), home.y);
		bulb = mix(bulb, vec3(0.2, 0.42, 1.0), step(0.91, home.z) * (1.0 - small));
	}
	// The stairs are lit on every floor, all night, one above the other.
	float stairs = step(mod(cell.x + floor(own * 0.5), 11.0), 0.5) * (style > 4.5 ? 0.0 : 1.0) * (1.0 - small);
	alight = max(alight, stairs * 0.45);
	bulb = mix(bulb, vec3(0.86, 0.92, 0.8), stairs);
	// Brightest near the ceiling, where the lamp hangs, and soft through a blind.
	float strength = office ? 0.3 + 0.22 * home.w : 0.14 + 0.62 * home.w * home.w + 0.12 * luck.z;
	strength *= mix((0.65 + 0.6 * up) * (1.0 - 0.5 * covered), 1.0, small);
	shine = bulb * alight * glass * strength * night;
	return glass;
}
