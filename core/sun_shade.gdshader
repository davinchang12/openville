shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 1;
// The shade something throws on level ground in the sun (core/sun_shade.gd): all of it laid
// flat, each point as far along as it is high. A layer of the shade's color goes over what is
// there, once however many things throw theirs on it (the stencil). (Not blend_mul: with glow
// on, the Compatibility renderer keeps the picture at a fraction of its brightness and what
// is multiplied by that comes out black.)

global uniform vec4 sun_slant;  // xz: m along the ground for each m up; w: how strong

uniform float lift = 0.18;  // m over the thing's own origin: over a pavement and its grass, under the floor of a shop
uniform float foot = 0.15;  // where it stands on

varying float off;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 base = MODEL_MATRIX[3].xyz;
	at.xz += sun_slant.xz * clamp(VERTEX.y * length(MODEL_MATRIX[1].xyz) - foot, 0.0, 34.0);
	// (On a slope the thing's own axes lean with it: the ground is where they are level.)
	vec3 up = normalize(cross(MODEL_MATRIX[2].xyz, MODEL_MATRIX[0].xyz));
	at.y = base.y + lift - dot(up.xz, at.xz - base.xz) / max(up.y, 0.3);
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	off = length(seen.xyz);
	// (Far off a hand nearer than it is: depth is coarse there. Not near, or it would lie on
	// the floors of the shops.)
	seen.xyz *= 1.0 - smoothstep(30.0, 60.0, off) * 0.12 / max(off, 1.0);
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	float strength = sun_slant.w * (1.0 - smoothstep(85.0, 125.0, off));
	ALBEDO = vec3(0.10, 0.13, 0.22);
	ALPHA = strength * 0.5;
}
