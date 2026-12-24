// The walls of big buildings, and of every building far away: a wall whose windows are
// drawn here and not built, so a tower of forty floors is a handful of triangles and a
// block a kilometre off still has its lights on at night.
//
// UV counts windows along a wall and floors up it, so a whole number of them fits whatever
// the wall's size; `blur` is fwidth(UV). `style` and `own` come out of the wall's code (see
// MeshBatcher.put_face()): how its windows look, and its own dice.
//   0 plain   1 a window to each room   2 glass from floor to floor   3 a band of glass
//   4 tall windows between piers   5 corrugated, small windows high up   6 it shines itself
//   7 a flat roof (facade.gdshader has it: only from afar)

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

/** Turns `color` (light) into the wall with its windows. How much of it is glass comes back. */
float facade_look(vec2 uv, vec2 blur, float style, float own, float night, inout vec3 color, out vec3 shine) {
	shine = vec3(0.0);
	if (style > 5.5) {
		shine = color * (0.15 + night * 1.6);
		return 0.0;
	}
	if (style < 0.5) {
		return 0.0;
	}
	vec2 cell = floor(uv);
	vec2 at = uv - cell;
	blur = max(blur, vec2(0.0001));
	vec2 low = vec2(0.24, 0.26);
	vec2 high = vec2(0.76, 0.76);
	float lived_in = 0.42;
	bool office = style > 1.5 && style < 2.5;
	vec3 pale = vec3(0.09, 0.15, 0.2);
	if (style > 4.5) {
		low = vec2(0.2, 0.62);
		high = vec2(0.8, 0.82);
		lived_in = 0.12;
		color *= 0.93 + 0.07 * sin(uv.x * 44.0) * clamp(1.5 - blur.x * 30.0, 0.0, 1.0);
	} else if (style > 3.5) {
		low = vec2(0.17, 0.1);
		high = vec2(0.83, 0.9);
		lived_in = 0.34;
	} else if (style > 2.5) {
		low = vec2(-1.0, 0.3);
		high = vec2(2.0, 0.84);
	} else if (office) {
		low = vec2(0.03, 0.05);
		high = vec2(0.97, 0.97);
		lived_in = 0.3;
		pale = color * 0.45;
	}
	// (Smaller than a pixel, windows are as dark a wall as their share of it.)
	vec2 size = min(high, vec2(1.0)) - max(low, vec2(0.0));
	float small = smoothstep(0.45, 1.1, max(blur.x, blur.y));
	float glass = mix(facade_pane(at, low, high, blur), size.x * size.y, small);
	if (cell.y < 0.0) {
		glass = 0.0;
	}
	vec4 luck = facade_dice(vec3(cell, own + 3.0));
	vec4 more = facade_dice(vec3(cell.yx, own + 19.0));
	vec4 storey = facade_dice(vec3(cell.y, own, 7.0));
	float up = clamp((at.y - low.y) / (high.y - low.y), 0.0, 1.0);
	// By day the glass has the sky in it: paler toward the top of each pane. Half of the rooms
	// have their blind down, some further than others.
	float blind = max(more.y * 1.3 - 0.65, 0.0) * (office ? 0.6 : 1.0);
	float covered = smoothstep(1.0 - blind, 1.03 - blind, up) * step(0.01, blind) * (1.0 - small);
	vec3 sky = pale * (0.75 + 0.5 * luck.w * (1.0 - small)) + vec3(0.05, 0.07, 0.09) * at.y;
	sky = mix(sky, vec3(0.36, 0.34, 0.3) * (0.7 + 0.3 * more.z), covered * 0.75);
	// A sill's shade at the head of a deep window.
	sky *= 1.0 - 0.45 * smoothstep(0.86, 1.0, up) * (1.0 - small) * (office ? 0.0 : 1.0);
	color = mix(color, sky, glass);
	// By night some rooms are lit, whole floors of an office together: most by a warm lamp,
	// an office by a cool one, and here and there somebody only has the television on.
	float share = lived_in * (office ? 0.3 + 1.3 * storey.x : 1.0);
	float alight = mix(step(luck.x, share), share, small);
	vec3 bulb = mix(vec3(1.0, 0.5, 0.2), vec3(1.0, 0.76, 0.46), luck.y);
	if (office) {
		bulb = mix(vec3(1.0, 0.74, 0.46), vec3(0.6, 0.82, 1.0), step(0.6, storey.y) * 0.8);
	} else {
		bulb = mix(bulb, vec3(0.2, 0.42, 1.0), step(0.91, more.x) * (1.0 - small));
	}
	// Brightest near the ceiling, where the lamp hangs, and soft through a blind.
	float strength = 0.12 + 0.75 * luck.z * luck.z;
	strength *= mix((0.65 + 0.6 * up) * (1.0 - 0.5 * covered), 1.0, small);
	shine = bulb * alight * glass * strength * night;
	return glass;
}
