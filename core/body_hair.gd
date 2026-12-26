extends RefCounted
## Hair, as it is cut and combed (core/body_mesh.gd puts it on). Close by it is a thin cap over
## the skull and locks on that: each grows out of its place on the head, goes the way it is
## combed, falls as far as it is heavy, keeps off the head and the shoulders, and ends in a
## point, so that no edge of it is a line. Further off it is a cap with the shape of all that,
## and what hangs from it.
##
## A style: "cap" (one of CAPS), "far" (the cap and the fall, one of FALLS, from afar), "lies" (how
## the strands painted on it go: core/person.gdshader `hair`) and "combs", each so many locks combed
## alike:
##   "rows"  where they grow: [how far up from the hairline (0) to the crown (1), from which
##           angle to which round the head (degrees from the front, by the right), how many]
##   "go"    the way they are combed; x is away from the parting ("part": its x, m)
##   "to"    or a place they are all drawn to
##   "base"  how far off the skin they begin (m; under it, and no root shows)
##   "from"  they all begin in one place, and spread
##   "long", "wide", "thick" (m), "drop" (how soon they fall), "lift" (how far off the head)
##   "close" how far aside they get at most (m): what is tied stays together
##   "keeps" how much of the way what stands off further than that lies down again (0.85)
##   "out"   how much they stand up from it, "curl" (m aside, round and round), "every" (how far
##           round in a step), "wild" (how unlike each other), "steps", "loose" (seen from
##           beneath as well), "low" (they come out under a hat)

const Loft := preload("res://core/loft.gd")

## The hips, the back and the head (core/body_mesh.gd).
const TRUNK := [0, 1, 2]

const SKULL := Vector3(0.0, 1.690, 0.005)
const HALF := Vector3(0.0765, 0.084, 0.0975)
const HALF_BACK := 0.098
const TOP := 1.772

## The skin of the head where hair grows: [y, half width, how far the front is, how far the back].
const HEAD := [[1.540, 0.0560, 0.0700, 0.0870], [1.558, 0.0615, 0.0800, 0.0920], [1.595, 0.0676, 0.0850, 0.0990], [1.624, 0.0718, 0.0860, 0.1020], [1.661, 0.0746, 0.0930, 0.1040],
	[1.688, 0.0758, 0.0935, 0.1050], [1.727, 0.0722, 0.0865, 0.1010], [1.751, 0.0600, 0.0700, 0.0860], [1.767, 0.0365, 0.0420, 0.0570], [1.773, 0.0170, 0.0200, 0.0280]]

## What covers the skull from the hairline up, on which it has no edge: how thick it gets in front, on
## the crown, at the sides and behind (m), over how much of a rise (m, "rises"), how uneven it is
## ("rough", m), and where it is parted ("part": its x, m), if it is.
const CAPS := {
	"short": {"thick": [0.013, 0.018, 0.006, 0.010], "rough": 0.0030, "part": -0.036},
	"crop": {"thick": [0.0035, 0.0055, 0.0030, 0.0040], "rough": 0.0},
	"loose": {"thick": [0.015, 0.021, 0.008, 0.012], "rough": 0.0055},
	"swept": {"thick": [0.027, 0.026, 0.006, 0.010], "rough": 0.0030, "rises": 0.034},
	"slick": {"thick": [0.0075, 0.0105, 0.0050, 0.0080], "rough": 0.0008},
	"curls": {"thick": [0.022, 0.028, 0.018, 0.021], "rough": 0.0070},
	"afro": {"thick": [0.043, 0.054, 0.044, 0.043], "rough": 0.0060, "rises": 0.050},
	"gathered": {"thick": [0.0055, 0.0085, 0.0045, 0.0070], "rough": 0.0006},
	"parted": {"thick": [0.0100, 0.0125, 0.0110, 0.0130], "rough": 0.0014, "part": 0.018},
	"full": {"thick": [0.016, 0.023, 0.017, 0.021], "rough": 0.0050, "part": -0.020},
}
## The rows of a cap, from the hairline (0) to the crown (1), and the last of the three sets of
## triangles that keeps each.
const UP := [[0.0, 2], [0.16, 2], [0.32, 0], [0.50, 2], [0.68, 0], [0.85, 1], [1.0, 0]]
## What hangs or is tied behind, from afar.
const FALLS := {
	"bob": [
		[1.532, 0, 0.026, 0.070, 0.046, 0.064, 1.95, 2, 0.10, 0.6],
		[1.562, 0, 0.024, 0.087, 0.064, 0.082, 2.0, 0, 0.0, 0.8],
		[1.630, 0, 0.020, 0.091, 0.066, 0.092, 2.0, 1],
		[1.690, 0, 0.018, 0.088, 0.066, 0.094, 2.0, 0],
		[1.740, 0, 0.012, 0.070, 0.056, 0.082, 2.0, 2]],
	"long": [
		[1.325, 0, 0.124, 0.062, 0.014, 0.018, 1.05, 2, 0.0, 0.7],
		[1.395, 0, 0.116, 0.092, 0.026, 0.028, 1.12, 0, 0.0, 0.8],
		[1.470, 0, 0.080, 0.094, 0.050, 0.044, 1.45, 1, 0.0, 0.85],
		[1.545, 0, 0.040, 0.086, 0.066, 0.068, 1.85, 0, 0.0, 0.85],
		[1.620, 0, 0.024, 0.090, 0.066, 0.088, 2.0, 1],
		[1.690, 0, 0.018, 0.088, 0.066, 0.092, 2.0, 0],
		[1.740, 0, 0.012, 0.070, 0.056, 0.082, 2.0, 2]],
	"tail": [
		[1.440, 0, 0.158, 0.010, 0.010, 0.012, 1.55, 1],
		[1.490, 0, 0.156, 0.024, 0.022, 0.022, 1.75, 0],
		[1.580, 0, 0.152, 0.031, 0.026, 0.028, 1.95, 1],
		[1.655, 0, 0.138, 0.026, 0.026, 0.028, 2.0, 0],
		[1.700, 0, 0.108, 0.018, 0.020, 0.020, 2.0, 1]],
	"bun": [
		[1.678, 0, 0.118, 0.016, 0.016, 0.016, 2.0, 1],
		[1.694, 0, 0.124, 0.034, 0.030, 0.032, 2.0, 0],
		[1.720, 0, 0.124, 0.040, 0.036, 0.038, 2.0, 1],
		[1.748, 0, 0.116, 0.028, 0.028, 0.028, 2.0, 0]],
	"knot": [
		[1.762, 0, 0.050, 0.014, 0.014, 0.014, 2.0, 1],
		[1.778, 0, 0.054, 0.027, 0.026, 0.027, 2.0, 0],
		[1.800, 0, 0.056, 0.030, 0.029, 0.030, 2.0, 1],
		[1.822, 0, 0.054, 0.019, 0.019, 0.019, 2.0, 0]],
	"braid": [
		[1.270, 0, 0.140, 0.006, 0.006, 0.006, 1.0, 1],
		[1.310, 0, 0.142, 0.015, 0.012, 0.012, 1.0, 0],
		[1.420, 0, 0.142, 0.019, 0.015, 0.016, 1.2, 1],
		[1.520, 0, 0.128, 0.022, 0.018, 0.018, 1.7, 0],
		[1.600, 0, 0.108, 0.024, 0.020, 0.020, 2.0, 1]],
	"crest": [
		[1.700, 0, 0.012, 0.0200, 0.1040, 0.112, 2.0, 2, -0.30, 0.8],
		[1.765, 0, 0.012, 0.0190, 0.1050, 0.118, 2.0, 0, -0.14],
		[1.822, 0, 0.014, 0.0110, 0.0920, 0.106, 2.0, 2, -0.06]],
}

const SIDES := {"rows": [[0.02, 62, 298, 17], [0.24, 58, 302, 17]], "go": Vector3(0.0, -1.0, 0.35), "long": 0.040, "wide": 0.030, "thick": 0.004, "lift": 0.0065, "steps": 2, "low": true}
const DRAWN := {"rows": [[0.0, 0, 360, 30], [0.34, 0, 360, 18]], "to": Vector3(0.0, 1.712, 0.110), "long": 0.20, "wide": 0.030, "thick": 0.0045, "base": -0.005, "lift": 0.006, "steps": 5, "low": true}
const DRAWN_UP := {"rows": [[0.0, 0, 360, 28], [0.34, 0, 360, 18]], "to": Vector3(0.0, 1.776, 0.050), "long": 0.19, "wide": 0.030, "thick": 0.0045, "base": -0.005, "lift": 0.006, "steps": 6}
const STYLES := {
	"short": {"cap": "short", "far": ["short", ""], "lies": 0, "combs": [SIDES,
		{"rows": [[0.50, 40, 320, 13], [0.72, 0, 360, 12], [0.92, 0, 360, 7]], "go": Vector3(0.9, 0.0, -0.25), "part": -0.035, "long": 0.062, "wide": 0.032, "thick": 0.007, "lift": 0.010, "wild": 0.25, "steps": 4},
		{"rows": [[0.03, -56, 56, 15], [0.20, -50, 50, 11], [0.38, -46, 46, 8]], "go": Vector3(0.75, 0.75, 0.15), "part": -0.035, "long": 0.058, "wide": 0.021, "thick": 0.007, "lift": 0.012, "wild": 0.45, "steps": 4}]},
	"crop": {"cap": "crop", "far": ["crop", ""], "lies": 0, "combs": []},
	"textured": {"cap": "loose", "far": ["loose", ""], "lies": 0, "combs": [SIDES,
		{"rows": [[0.46, 30, 330, 13], [0.68, 0, 360, 13], [0.90, 0, 360, 8]], "go": Vector3(0.1, 0.25, -0.8), "long": 0.058, "wide": 0.024, "thick": 0.009, "lift": 0.017, "wild": 0.7, "out": 0.25, "keeps": 0.75, "steps": 4},
		{"rows": [[0.14, -58, 58, 13], [0.36, -50, 50, 9]], "go": Vector3(0.25, -0.35, -0.8), "long": 0.052, "wide": 0.023, "thick": 0.008, "lift": 0.014, "drop": 0.22, "wild": 0.5, "steps": 4, "loose": true}]},
	"swept": {"cap": "swept", "far": ["swept", ""], "lies": 1, "combs": [
		{"rows": [[0.02, 62, 298, 15], [0.26, 52, 308, 15]], "go": Vector3(0.0, -0.35, 1.0), "long": 0.058, "wide": 0.030, "thick": 0.005, "lift": 0.004, "steps": 4, "low": true},
		{"rows": [[0.04, -56, 56, 10], [0.28, -50, 50, 9], [0.55, -60, 60, 8], [0.80, -90, 90, 6]], "go": Vector3(0.12, 0.65, 0.8), "long": 0.105, "wide": 0.031, "thick": 0.009, "lift": 0.024, "wild": 0.12, "steps": 6}]},
	"slick": {"cap": "slick", "far": ["slick", ""], "lies": 1, "combs": [
		{"rows": [[0.0, 0, 360, 26], [0.24, 0, 360, 22], [0.50, 0, 360, 16], [0.78, 0, 360, 9]], "go": Vector3(0.0, 0.05, 1.0), "long": 0.088, "wide": 0.031, "thick": 0.004, "lift": 0.006, "wild": 0.06, "steps": 4, "low": true}]},
	"curls": {"cap": "curls", "far": ["curls", ""], "lies": 2, "combs": [
		{"rows": [[0.02, 58, 302, 16]], "go": Vector3(0.0, -1.0, 0.3), "long": 0.040, "wide": 0.020, "thick": 0.009, "lift": 0.006, "curl": 0.006, "every": 1.9, "wild": 0.6, "steps": 5, "low": true},
		{"rows": [[0.08, -56, 56, 10], [0.26, 0, 360, 21], [0.48, 0, 360, 18], [0.70, 0, 360, 13], [0.90, 0, 360, 8]], "go": Vector3(0.3, 0.1, -0.5), "long": 0.062, "wide": 0.024, "thick": 0.013, "lift": 0.024, "out": 0.45, "keeps": 0.8, "curl": 0.009, "every": 1.5, "wild": 1.0, "steps": 6, "loose": true}]},
	"afro": {"cap": "afro", "far": ["afro", ""], "lies": 2, "combs": [
		{"rows": [[0.0, 40, 320, 18], [0.16, 0, 360, 24], [0.34, 0, 360, 24], [0.54, 0, 360, 19], [0.74, 0, 360, 13], [0.92, 0, 360, 8]], "go": Vector3(0.0, 0.2, 0.0), "long": 0.034, "wide": 0.024, "thick": 0.014, "base": 0.034, "lift": 0.046, "keeps": 0.5, "out": 1.2, "curl": 0.007, "every": 2.0, "wild": 1.2, "steps": 3, "loose": true}]},
	"dreads": {"cap": "crop", "far": ["full", "bob"], "lies": 0, "combs": [
		{"rows": [[0.05, 55, 305, 15], [0.24, 0, 360, 17], [0.48, 0, 360, 14], [0.72, 0, 360, 10], [0.92, 0, 360, 6]], "go": Vector3(1.0, 0.1, 0.35), "long": 0.185, "wide": 0.0135, "thick": 0.011, "drop": 0.80, "lift": 0.014, "out": 0.1, "wild": 0.25, "steps": 6, "loose": true, "low": true, "blunt": true}]},
	"crest": {"cap": "crop", "far": ["crop", "crest"], "lies": 0, "combs": [
		{"rows": [[0.06, -9, 9, 4], [0.36, -10, 10, 4], [0.64, -14, 14, 4], [0.92, -40, 40, 4], [0.90, 160, 200, 4], [0.60, 170, 190, 4], [0.30, 172, 188, 4]], "go": Vector3(0.0, 0.8, 0.45), "long": 0.075, "wide": 0.030, "thick": 0.014, "lift": 0.0, "keeps": 0.0, "out": 1.6, "wild": 0.2, "steps": 4, "loose": true}]},
	"thin": {"cap": "", "far": ["", ""], "lies": 0, "combs": [
		{"rows": [[0.02, 66, 294, 20], [0.20, 74, 286, 19], [0.38, 96, 264, 13]], "go": Vector3(0.0, -0.8, 0.7), "long": 0.045, "wide": 0.028, "thick": 0.004, "lift": 0.003, "steps": 3, "low": true}]},
	"knot": {"cap": "gathered", "far": ["gathered", "knot"], "lies": 1, "combs": [DRAWN_UP,
		{"rows": [[0, 0, 360, 9]], "from": Vector3(0.0, 1.796, 0.055), "round": 0.026, "long": 0.05, "wide": 0.024, "thick": 0.009, "steps": 4}]},
	"bob": {"cap": "parted", "far": ["parted", "bob"], "lies": 0, "combs": [
		{"rows": [[0.10, 70, 290, 13], [0.42, 32, 328, 17], [0.70, 0, 360, 15], [0.93, 0, 360, 9]], "go": Vector3(1.0, -0.1, 0.1), "part": 0.022, "long": 0.215, "wide": 0.036, "thick": 0.008, "drop": 0.70, "lift": 0.016, "wild": 0.10, "steps": 6, "loose": true, "low": true}]},
	"pixie": {"cap": "short", "far": ["short", ""], "lies": 0, "combs": [
		{"rows": [[0.0, 58, 302, 17], [0.22, 50, 310, 16]], "go": Vector3(0.0, -1.0, 0.30), "long": 0.056, "wide": 0.028, "thick": 0.005, "lift": 0.004, "wild": 0.2, "steps": 4, "low": true},
		{"rows": [[0.36, -60, 60, 10], [0.60, 0, 360, 13], [0.86, 0, 360, 8]], "go": Vector3(-0.9, -0.1, -0.55), "long": 0.088, "wide": 0.030, "thick": 0.008, "drop": 0.12, "lift": 0.012, "wild": 0.22, "steps": 5, "loose": true}]},
	"long": {"cap": "parted", "far": ["parted", "long"], "lies": 0, "combs": [
		{"rows": [[0.06, 96, 264, 11], [0.32, 66, 294, 15], [0.62, 28, 332, 15]], "go": Vector3(0.8, -0.3, 0.75), "part": 0.018, "long": 0.42, "wide": 0.040, "thick": 0.008, "drop": 0.64, "lift": 0.013, "wild": 0.10, "steps": 7, "loose": true, "low": true},
		{"rows": [[0.42, -44, 44, 8], [0.88, 0, 360, 10]], "go": Vector3(1.0, 0.05, 0.75), "part": 0.018, "long": 0.36, "wide": 0.034, "thick": 0.007, "drop": 0.34, "lift": 0.014, "wild": 0.10, "steps": 7, "loose": true}]},
	"bangs": {"cap": "gathered", "far": ["parted", "long"], "lies": 0, "combs": [
		{"rows": [[0.06, 78, 282, 13], [0.34, 58, 302, 16], [0.70, 0, 360, 16], [0.93, 0, 360, 8]], "go": Vector3(0.9, -0.5, 0.35), "long": 0.36, "wide": 0.040, "thick": 0.008, "drop": 0.48, "lift": 0.012, "wild": 0.08, "steps": 7, "loose": true, "low": true},
		{"rows": [[0.40, -50, 50, 11]], "go": Vector3(0.06, -0.4, -1.0), "long": 0.078, "wide": 0.026, "thick": 0.006, "drop": 0.30, "lift": 0.011, "wild": 0.08, "steps": 4, "loose": true}]},
	"waves": {"cap": "full", "far": ["full", "long"], "lies": 0, "combs": [
		{"rows": [[0.08, 78, 282, 12], [0.34, 52, 308, 15], [0.62, 26, 334, 13]], "go": Vector3(0.9, -0.1, 0.45), "part": -0.02, "long": 0.37, "wide": 0.036, "thick": 0.010, "drop": 0.36, "lift": 0.020, "curl": 0.011, "every": 1.15, "wild": 0.25, "steps": 7, "loose": true, "low": true},
		{"rows": [[0.46, -40, 40, 7], [0.90, 0, 360, 9]], "go": Vector3(1.0, 0.3, 0.45), "part": -0.02, "long": 0.33, "wide": 0.034, "thick": 0.010, "drop": 0.30, "lift": 0.022, "curl": 0.010, "every": 1.15, "wild": 0.25, "steps": 9, "loose": true}]},
	"ringlets": {"cap": "curls", "far": ["afro", "bob"], "lies": 2, "combs": [
		{"rows": [[0.05, 62, 298, 13], [0.26, 30, 330, 16], [0.50, 0, 360, 16], [0.72, 0, 360, 11], [0.92, 0, 360, 7]], "go": Vector3(1.0, 0.0, 0.1), "long": 0.205, "wide": 0.026, "thick": 0.014, "drop": 0.60, "lift": 0.030, "out": 0.2, "curl": 0.010, "every": 1.45, "wild": 0.5, "steps": 7, "loose": true, "low": true}]},
	"braids": {"cap": "crop", "far": ["gathered", "long"], "lies": 1, "combs": [
		{"rows": [[0.05, 62, 298, 14], [0.26, 34, 326, 14], [0.50, 0, 360, 13], [0.72, 0, 360, 9], [0.92, 0, 360, 5]], "go": Vector3(1.0, -0.05, 0.55), "long": 0.40, "wide": 0.0135, "thick": 0.010, "drop": 0.60, "lift": 0.010, "wild": 0.12, "steps": 7, "loose": true, "low": true, "blunt": true}]},
	"tail": {"cap": "gathered", "far": ["gathered", "tail"], "lies": 1, "combs": [DRAWN,
		{"rows": [[0, 0, 360, 11]], "from": Vector3(0.0, 1.712, 0.106), "round": 0.012, "go": Vector3(0.0, 0.25, 1.0), "long": 0.29, "wide": 0.026, "thick": 0.011, "drop": 0.42, "close": 0.045, "wild": 0.14, "steps": 7, "loose": true, "low": true},
		{"rows": [[0.10, 46, 58, 2], [0.10, 302, 314, 2]], "go": Vector3(0.0, -1.0, -0.1), "long": 0.135, "wide": 0.011, "thick": 0.006, "lift": 0.014, "drop": 0.3, "wild": 0.2, "steps": 5, "loose": true, "low": true}]},
	"bun": {"cap": "gathered", "far": ["gathered", "bun"], "lies": 1, "combs": [DRAWN]},
	"plait": {"cap": "gathered", "far": ["gathered", "braid"], "lies": 1, "combs": [
		{"rows": [[0.0, 0, 360, 30], [0.34, 0, 360, 18]], "to": Vector3(0.0, 1.622, 0.104), "long": 0.22, "wide": 0.030, "thick": 0.0045, "base": -0.005, "lift": 0.006, "steps": 6, "low": true}]},
}


## How far up the locks begin, at so many radians round from the front.
static func _edge(round_it: float) -> float:
	var c := cos(round_it)
	var down := 1.660 + (0.056 * c if c > 0.0 else 0.058 * c) + 0.006 * maxf(0.0, sin(2.0 * absf(wrapf(round_it, -PI, PI))))
	return lerpf(down, 1.7235 + 0.009 * exp(-pow((c - 0.80) / 0.075, 2.0)), smoothstep(0.45, 0.70, c))


## How far down the hairline is there (core/person.gdshader draws it: `over_hairline`).
static func _hairline(c: float) -> float:
	var edge := 1.7235
	edge = lerpf(edge, 1.640, smoothstep(0.56, 0.30, c))
	edge = lerpf(edge, 1.676, smoothstep(0.17, 0.03, c))
	edge = lerpf(edge, 1.602, smoothstep(-0.14, -0.46, c))
	return lerpf(edge, 1.562, smoothstep(-0.46, -0.95, c))


static func _narrows(y: float) -> float:
	var up := (y - SKULL.y) / HALF.y
	if up <= 0.0:
		return 1.0 - 0.10 * minf(up * up, 1.2)
	return pow(maxf(0.0, 1.0 - pow(minf(up, 1.0), 2.5)), 0.4)


## A place on the head: how far round, how high, and how far off the skin.
static func _scalp(round_it: float, y: float, off: float) -> Vector3:
	var k := 1
	while k < HEAD.size() - 1 and float(HEAD[k][0]) < y:
		k += 1
	var low: Array = HEAD[k - 1]
	var high: Array = HEAD[k]
	var share := clampf((y - float(low[0])) / (float(high[0]) - float(low[0])), 0.0, 1.0)
	var c := cos(round_it)
	var wide := lerpf(low[1], high[1], share)
	var deep := lerpf(low[2], high[2], share) if c > 0.0 else lerpf(low[3], high[3], share)
	var p := Vector3(sin(round_it) * wide, y, -c * deep)
	return p + _outward(p) * off


## The cap over the skull: `around` points in each of `rows` ([how far up, the sets that keep it]),
## as thick as CAPS has it. `hat`: only what comes out from under one.
## `much`: so much of that, where locks lie on it.
static func _cap(out: RefCounted, kind: String, around: int, rows: Array, hat: bool, much: float, part_of_body: float, options: Dictionary) -> void:
	var how: Dictionary = CAPS[kind]
	var thick: Array = how["thick"]
	var rises: float = how.get("rises", 0.026)
	var rough: float = how["rough"]
	var part: float = how.get("part", 9.0)
	var plain: Array = []
	for row: Array in rows:
		plain.append([1.60 + 0.17 * float(row[0]), 0, 0.005, 0.07, 0.09, 0.09, 2.0, row[1], 0.0, lerpf(0.84, 1.0, minf(1.0, float(row[0]) * 3.0))])
	var first: int = out.tube(plain, around, part_of_body, TRUNK, options.merged({"high": "" if hat else "round"}))
	for i in around:
		var round_it := TAU * i / around
		var c := cos(round_it)
		var edge := _hairline(c) - 0.007
		var from_side := c * c
		var here := lerpf(thick[2], thick[0] if c > 0.0 else thick[3], from_side)
		for r in rows.size():
			var up := float(rows[r][0])
			var y := lerpf(edge, 1.7715, sin(up * PI * 0.5)) if not hat else lerpf(edge, 1.705, up / float(rows[-1][0]))
			var off := lerpf(here, thick[1], smoothstep(1.715, 1.768, y))
			off += rough * (sin(round_it * 5.0 + y * 90.0) * 0.55 + sin(round_it * 11.0 - y * 150.0 + 1.0) * 0.45)
			var p := _scalp(round_it, y, 0.0)
			if part < 1.0 and c > -0.3:
				# (Combed away from there to both sides: a furrow, and more of it on the longer way.)
				var from_part := (p.x - part) * -signf(part)
				off *= 1.0 + 0.24 * clampf(from_part / 0.05, -1.0, 1.0) * smoothstep(1.70, 1.75, y)
				off -= 0.55 * off * exp(-pow(from_part / 0.010, 2.0)) * smoothstep(1.715, 1.745, y)
			off *= smoothstep(-0.002, rises, y - edge)
			off *= much
			out.points[first + r * around + i] = p + _outward(p) * (minf(off, 0.004) if hat else off)
	if not hat:
		# (The point the crown is closed with.)
		var hub: int = out._hubs[1]
		var middle := Vector3.ZERO
		for i in around:
			middle += out.points[first + (rows.size() - 1) * around + i] / around
		out.points[hub] = middle + Vector3(0, 0.0035, 0)


static func _outward(p: Vector3) -> Vector3:
	var off := p - SKULL
	return Vector3(off.x / (HALF.x * HALF.x), maxf(off.y, 0.0) / (HALF.y * HALF.y), off.z / (HALF.z * HALF.z)).normalized()


## Off the head by `lift`, and off the shoulders.
static func _clear_of(p: Vector3, lift: float) -> Vector3:
	var off := p - SKULL
	var x := off.x / (HALF.x + lift)
	var z := off.z / ((HALF.z if off.z < 0.0 else HALF_BACK) + lift)
	var across := sqrt(x * x + z * z)
	if off.y >= 0.0:
		var far := pow(pow(across, 2.5) + pow(off.y / (HALF.y + lift), 2.5), 0.4)
		if far < 1.0 and far > 0.01:
			return SKULL + off / far
	elif p.y > 1.56:
		var slim := _narrows(p.y)
		if across < slim and across > 0.01:
			return Vector3(off.x * slim / across, off.y, off.z * slim / across) + SKULL
	if p.y < 1.56:
		# (The neck, then the slope of the shoulders, the back and the chest.)
		var behind := 1.0 if p.z > 0.0 else -1.0
		var wide := p.x / 0.20
		var high := (p.y - 1.22) / 0.265
		var thick := 0.0
		if high < 1.0 and absf(wide) < 1.0:
			thick = (0.156 if behind > 0.0 else 0.140) * sqrt(maxf(0.0, 1.0 - wide * wide * 0.7 - maxf(0.0, high) * high))
		if absf(p.x) < 0.065:
			thick = maxf(thick, 0.072)
		if p.z * behind < thick + 0.006:
			return Vector3(p.x, p.y, (thick + 0.006) * behind)
	return p


## Hair lies on the head: what has got further off it than `lift` comes back so much of the way.
static func _down_to(p: Vector3, lift: float, much: float) -> Vector3:
	var off := p - SKULL
	var x := off.x / (HALF.x + lift)
	var z := off.z / ((HALF.z if off.z < 0.0 else HALF_BACK) + lift)
	var across := sqrt(x * x + z * z)
	if off.y >= 0.0:
		var far := pow(pow(across, 2.5) + pow(off.y / (HALF.y + lift), 2.5), 0.4)
		return SKULL + off / lerpf(1.0, far, much) if far > 1.0 else p
	if p.y > 1.52:
		var slim := _narrows(p.y) + 0.04
		if across > slim:
			var by := lerpf(1.0, slim / across, much * 0.6)
			return Vector3(off.x * by, off.y, off.z * by) + SKULL
	return p


static func _grown(out: RefCounted, comb: Dictionary, dice: RandomNumberGenerator, part_of_body: float) -> void:
	var from: Variant = comb.get("from")
	for row: Array in comb["rows"]:
		for i in int(row[3]):
			var whole: bool = float(row[2]) - float(row[1]) >= 359.0
			var share := (i + 0.5 + dice.randf_range(-0.22, 0.22)) / float(row[3]) if whole or row[3] > 1 else 0.5
			var round_it := deg_to_rad(lerpf(row[1], row[2], share) + (float(row[0]) * 97.0 if whole else 0.0))
			if from != null:
				_bundle(out, comb, from, round_it, dice, part_of_body)
				continue
			var low := _edge(round_it)
			var y := lerpf(low, TOP, sin(float(row[0]) * PI * 0.5))
			var root := _scalp(round_it, y, comb.get("base", 0.0))
			_lock(out, comb, root, dice, part_of_body)


static func _bundle(out: RefCounted, comb: Dictionary, from: Vector3, round_it: float, dice: RandomNumberGenerator, part_of_body: float) -> void:
	var wide: float = comb["round"]
	var aside := Vector3(sin(round_it), cos(round_it), 0.0) * wide
	if comb.has("go"):
		_lock(out, comb, from + aside, dice, part_of_body, aside * 3.0)
		return
	# (Wound round a knot.)
	var p := from + Vector3(sin(round_it), 0.0, cos(round_it)) * wide
	_lock(out, comb.merged({"go": Vector3(cos(round_it), dice.randf_range(-0.5, 0.5), -sin(round_it)), "lift": -1.0}), p, dice, part_of_body, Vector3.ZERO, from)


static func _lock(out: RefCounted, comb: Dictionary, root: Vector3, dice: RandomNumberGenerator, part_of_body: float, spread := Vector3.ZERO, about: Variant = null) -> void:
	var steps: int = comb.get("steps", 4)
	var long: float = float(comb["long"]) * dice.randf_range(0.86, 1.12)
	var step := long / steps
	var wild: float = comb.get("wild", 0.1)
	var drop: float = comb.get("drop", 0.0)
	var lift: float = comb.get("lift", 0.0)
	var curl: float = comb.get("curl", 0.0)
	var every: float = comb.get("every", 1.5)
	var began := dice.randf_range(0.0, TAU)
	var wide: float = float(comb["wide"]) * dice.randf_range(0.85, 1.15)
	var thick: float = comb["thick"]
	var loose: bool = comb.get("loose", false)
	var blunt: bool = comb.get("blunt", false)
	var close: float = comb.get("close", 0.0)
	var to: Variant = comb.get("to")
	var out_of := _outward(root) if about == null else (root - (about as Vector3)).normalized()
	var way: Vector3
	if to != null:
		way = (to as Vector3) - root
		long = way.length() * 1.12
		step = long / steps
	else:
		way = comb.get("go", Vector3.DOWN)
		if comb.has("part"):
			way.x *= signf(root.x - float(comb["part"]))
	way = way.normalized() + spread + Vector3(dice.randf_range(-1, 1), dice.randf_range(-1, 1), dice.randf_range(-1, 1)) * wild * 0.5
	way = (way - out_of * way.dot(out_of) * 0.9).normalized() + out_of * float(comb.get("out", 0.0))
	way = way.normalized()
	var spine := PackedVector3Array([root])
	var p := root
	for k in steps:
		if to != null:
			way = ((to as Vector3) - p).normalized()
		p += way * step
		if about != null:
			p = (about as Vector3) + (p - (about as Vector3)).normalized() * (root - (about as Vector3)).length()
		else:
			var on := float(k + 1) / steps
			var off := lift * sin(PI * minf(on * 0.8 + 0.12, 1.0))
			if close > 0.0:
				p.x = close * tanh(p.x / close)
			p = _clear_of(_down_to(p, off, comb.get("keeps", 0.85)) if to == null else p, off)
		way = (p - spine[k]).normalized()
		if about != null:
			way = (way + (((about as Vector3) - p).normalized()) * 0.4).normalized()
		way = (way + Vector3.DOWN * drop).normalized()
		spine.append(p)
	var first: int = out.points.size()
	var across := Vector3.RIGHT
	for k in steps + 1:
		var along := (spine[mini(k + 1, steps)] - spine[maxi(k - 1, 0)]).normalized()
		p = spine[k]
		var n := _outward(p) if about == null else (p - (about as Vector3)).normalized()
		if p.y < 1.60 and about == null:
			n = Vector3(p.x * 6.0, 0.0, signf(p.z) * 0.7).normalized()
		n = (n - along * n.dot(along)).normalized()
		across = along.cross(n).normalized()
		var on := float(k) / steps
		if curl > 0.0:
			var turn := began + every * k
			p += (across * cos(turn) + n * (0.6 + 0.6 * sin(turn))) * curl * minf(1.0, on * 3.0)
		var held := Loft.hold(TRUNK, 2.0 if p.y > 1.56 else lerpf(1.0, 2.0, clampf((p.y - 1.40) / 0.16, 0.0, 1.0)))
		var shade := lerpf(0.66, 1.0, minf(1.0, on * 1.6))
		if k == steps and not blunt:
			out.note = 1.0
			out.point(p - n * thick * 0.3, part_of_body, 1.0, held)
			out.normals.append(n)
			break
		var full := wide * (lerpf(0.72, 1.0, minf(1.0, on * 3.0)) * (1.0 if blunt else sqrt(maxf(0.0, 1.0 - pow(on, 2.4)))))
		var high := thick * (0.4 + 0.6 * minf(1.0, on * 3.0)) * (1.0 if blunt else 1.0 - 0.6 * on)
		for edge: float in [-0.5, 0.0, 0.5]:
			out.note = 1.0 + edge * 0.4  # (how far across it that is, for the strands painted on it)
			out.point(p + across * edge * full + n * (high if edge == 0.0 else -high * 0.35), part_of_body, shade * (1.0 if edge == 0.0 else 0.88), held)
			out.normals.append((n + across * edge * 1.5).normalized())
	for k in steps:
		var a := first + k * 3
		if k == steps - 1 and not blunt:
			var tip := a + 3
			out.face(a, tip, a + 1)
			out.face(a + 1, tip, a + 2)
			if loose and p.y < 1.70:
				out.face(a + 2, tip, a)
			break
		for half in 2:
			out.face(a + half, a + 3 + half, a + 1 + half)
			out.face(a + 1 + half, a + 3 + half, a + 4 + half)
		if loose and spine[k + 1].y < 1.66:  # (higher up nobody sees beneath it)
			out.face(a + 2, a + 5, a)
			out.face(a, a + 5, a + 3)


## A plait: three strands' worth of swellings down a line.
static func _plait(out: RefCounted, from: Vector3, long: float, wide: float, part_of_body: float) -> void:
	var rows: Array = []
	var links := 13
	var p := from
	for k in links * 2 + 1:
		var on := float(k) / (links * 2)
		p = _clear_of(Vector3(from.x, from.y - long * on, from.z + 0.012 * sin(on * 3.0)), 0.012)
		var fat := wide * (1.0 if k % 2 == 1 else 0.72) * (1.0 - 0.45 * on)
		var along := 2.0 if p.y > 1.56 else lerpf(1.0, 2.0, clampf((p.y - 1.40) / 0.16, 0.0, 1.0))
		rows.push_front([p.y, 0.0, p.z + 0.004 * (1 if k % 4 < 2 else -1), fat, fat * 0.72, fat * 0.72, along, 0, 0.0, 1.0 if k % 2 == 1 else 0.6, 0.35 * (1 if k % 4 < 2 else -1)])
	out.tube(rows, 8, part_of_body, TRUNK, {"low": "round", "sets": 1})


## How many pieces a head of hair is made in, close by: each is a step for whoever makes it
## bit by bit.
static func pieces(style: String) -> int:
	return 1 + (STYLES[style]["combs"] as Array).size()


## One of them. `hat`: only what comes out from under it.
static func piece(style: String, which: int, hat: bool, part_of_body: float, part_of_scalp: float) -> RefCounted:
	var how: Dictionary = STYLES[style]
	var out := Loft.new()
	out.note = 1.0
	if which == 0:
		if how["cap"] != "":
			# (It is seen where hair is short or drawn tight, and little of it beneath the rest.)
			var seen: bool = style in ["crop", "slick", "tail", "bun", "plait", "knot", "crest", "dreads", "braids"]
			var rows: Array = UP.duplicate()
			if seen:
				for k in range(UP.size() - 1, 0, -1):
					rows.insert(k, [(float(UP[k][0]) + float(UP[k - 1][0])) * 0.5, 0])
			_cap(out, how["cap"], 32 if (how["combs"] as Array).is_empty() else 24, rows.slice(0, 5 if seen else 3) if hat else rows, hat, 1.0 if seen else 0.62, part_of_scalp, {"sets": 1})
		if style == "bun":
			out.tube(Loft.finer(FALLS["bun"]), 14, part_of_body, TRUNK, {"low": "round", "high": "round", "sets": 1})
		elif style == "plait":
			_plait(out, Vector3(0.0, 1.625, 0.106), 0.40, 0.024, part_of_body)
		elif style == "knot" and not hat:
			out.tube(FALLS["knot"], 12, part_of_body, TRUNK, {"low": "round", "high": "round", "sets": 1})
		out.smooth()
		return out
	var comb: Dictionary = how["combs"][which - 1]
	if hat and not comb.get("low", false):
		return out
	if hat and comb.has("rows"):
		comb = comb.merged({"rows": (comb["rows"] as Array).filter(func(row: Array) -> bool: return row[0] < 0.35)}, true)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([style, which])
	_grown(out, comb, dice, part_of_body)
	return out


## All of it, as it is seen from afar.
static func afar(style: String, hat: bool, part_of_body: float, part_of_scalp: float) -> RefCounted:
	var far: Array = STYLES[style]["far"]
	var out := Loft.new()
	if far[0] != "":
		var rows: Array = UP.filter(func(row: Array) -> bool: return row[1] > 0 or row[0] == 1.0)
		_cap(out, far[0], 16, rows.slice(0, 2) if hat else rows, hat, 1.0, part_of_scalp, {"least": 8})
	if far[1] != "" and not (hat and far[1] in ["bun", "knot", "crest"]):
		var first: int = out.tube(FALLS[far[1]], 10 if far[1] in ["bob", "long"] else 6, part_of_body, TRUNK, {"low": "round", "high": "round"})
		if far[1] in ["bob", "long"]:
			_let_fall(out, first)
	out.smooth()
	return out


## What hangs does so in front of the shoulders too, not as far down everywhere.
static func _let_fall(out: RefCounted, first: int) -> void:
	for i in range(first, out.points.size()):
		var p: Vector3 = out.points[i]
		var aside := smoothstep(0.045, 0.085, absf(p.x))
		var low := smoothstep(1.66, 1.56, p.y) * smoothstep(1.34, 1.46, p.y)
		p.z -= 0.034 * aside * low
		if p.y < 1.56:
			p.y += 0.016 * sin(p.x * 95.0 + 1.0) * (1.0 if p.y < 1.40 else 0.4)
		out.points[i] = p


## A beard that stands out: locks down from the jaw and the chin.
static func beard(part_of_body: float) -> RefCounted:
	var out := Loft.new()
	out.note = 1.0
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for row: Array in [[1.570, 0.063, 0.060, 30.0, 76.0, 6], [1.556, 0.060, 0.070, 0.0, 70.0, 7], [1.543, 0.053, 0.074, 0.0, 60.0, 6]]:
		for side: float in [-1.0, 1.0]:
			for i in int(row[5]):
				var turn := deg_to_rad(lerpf(row[3], row[4], (i + 0.35) / float(row[5])))
				var p := Vector3(side * float(row[1]) * sin(turn), row[0], -float(row[2]) * cos(turn) - 0.018 * cos(turn) * cos(turn) - 0.004)
				var n := Vector3(side * sin(turn), -0.15, -cos(turn)).normalized()
				var down := Vector3(-side * 0.25 * sin(turn), -1.0, -0.12 * cos(turn)).normalized()
				var across := down.cross(n).normalized()
				var held := Loft.hold(TRUNK, 2.0)
				var first: int = out.points.size()
				# (Towards the ear it runs out into stubble.)
				var back := smoothstep(0.95, 1.36, turn)
				var long := dice.randf_range(0.018, 0.038) * (1.0 - 0.5 * back)
				for k in 3:
					var on := k / 2.0
					var at := p + down * long * on + n * (0.001 + 0.007 * sin(PI * minf(1.0, on + 0.25)))
					var wide: float = 0.021 * [0.6, 1.0, 0.05][k] * (1.0 - 0.5 * back)
					for edge: float in [-0.5, 0.0, 0.5]:
						out.point(at + across * edge * wide + n * (0.0025 if edge == 0.0 else -0.0015), part_of_body, 0.92, held)
						out.normals.append((n + across * edge).normalized())
				for k in 2:
					for half in 2:
						var a := first + k * 3 + half
						out.face(a, a + 3, a + 1)
						out.face(a + 1, a + 3, a + 4)
	return out
