// Sprays of leaves (core/leaves.gd): two triangles in one point, until the graphics card draws
// them out before the eye. For the crowns of the country (plants.gd) and of the streets
// (surface.gdshader).

uniform sampler2D leaves : filter_linear_mipmap, repeat_enable;  // r how light, g whether there is any

// How far a vertex of a spray goes from the spray's middle (m, in the world). `uv`: as the sheet has it,
// `half_wide`: how far the spray reaches, `luck`: 0 to 1, its own, `out_to`: which way is out of the crown.
vec3 drawn_out(vec2 uv, float half_wide, float luck, vec3 middle, vec3 out_to, vec3 eye) {
	vec2 corner = vec2(fract(uv.x * 8.0) < 0.5 ? -1.0 : 1.0, uv.y < 0.25 ? 1.0 : -1.0);
	corner.x *= fract(luck * 7.0) < 0.5 ? -1.0 : 1.0;
	vec3 way = middle - eye;
	float off = length(way);
	way /= max(off, 0.01);
	// Its tips point out of the crown, as far as that can be seen from here; no two hang alike.
	vec3 up = out_to + vec3(0.0, 0.3, 0.0);
	up = normalize(up - way * dot(up, way) + vec3(0.001));
	vec3 right = cross(way, up);
	float turn = (luck - 0.5) * 1.3;
	corner = vec2(corner.x * cos(turn) - corner.y * sin(turn), corner.x * sin(turn) + corner.y * cos(turn));
	// (On the far side of the crown it is behind the core; right before the eye it would be a wall.)
	return (right * corner.x + up * corner.y) * half_wide * (1.0 - smoothstep(0.05, 0.32, dot(out_to, way))) * smoothstep(0.3, 1.4, off);
}

// Where a leaf ends. Further off a picture's edges run together, and a tree would be thinner there.
float cut_at(float off) {
	return mix(0.48, 0.27, smoothstep(8.0, 60.0, off));
}

// The leaves' own light and shade: cooler down between them, warmer at the tips.
vec3 leaf_light(float tone) {
	return mix(vec3(0.38, 0.47, 0.52), vec3(1.62, 1.5, 1.25), tone);
}
