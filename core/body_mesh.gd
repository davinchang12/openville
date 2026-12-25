extends RefCounted
## The skin of a person: one mesh with one surface, built once for everyone dressed the
## same way and bent by a skeleton, so a person is one draw. It is made of tubes, each a
## skin over level rings, with the bend of a joint spread over the rings about it.
##
## A point carries what core/person.gdshader paints it by: where it is on a body standing
## still (UV and UV2.x) and which part of the body it belongs to, with how shaded it is by
## nature (UV2.y: the part + 0.05 to 0.95). Colours are in the person's own
## material, so the same mesh is anybody's.
##
## Measures are meters on a body 1.76 m tall that faces -Z, feet on y = 0.

## The bones, in this order; 0 of a pair is the left (-X). They lie along the body's own
## axes: a limb hangs down, and turning it by a positive angle about X swings it forward.
enum { HIPS, SPINE, HEAD, THIGH_L, THIGH_R, SHIN_L, SHIN_R, FOOT_L, FOOT_R, ARM_L, ARM_R, FORE_L, FORE_R, BONES }
## Two more in each hand: the fingers at the knuckles, and at their middle joints. No pose turns
## them: they close round what is held (Humanoid.close_hands).
enum { FINGERS_L = BONES, FINGERS_R, TIPS_L, TIPS_R, BARE }
## And four for whoever is in a skirt: they go with the thighs and the shins, and pressed
## flat they lay the cloth over a lap.
enum { LAP_L = BARE, LAP_R, DRAPE_L, DRAPE_R, ALL }
const NAMES := ["hips", "spine", "head", "thigh_l", "thigh_r", "shin_l", "shin_r", "foot_l", "foot_r", "arm_l", "arm_r", "forearm_l", "forearm_r", "fingers_l", "fingers_r", "fingertips_l", "fingertips_r", "lap_l", "lap_r", "drape_l", "drape_r"]
const PARENTS := [-1, HIPS, SPINE, HIPS, HIPS, THIGH_L, THIGH_R, SHIN_L, SHIN_R, SPINE, SPINE, ARM_L, ARM_R, FORE_L, FORE_R, FINGERS_L, FINGERS_R, THIGH_L, THIGH_R, SHIN_L, SHIN_R]
const HIP_HEIGHT := 0.92
const THIGH := 0.43
const SHIN := 0.415
const ANKLE := 0.075
## The shoulder and the elbow of a man's right arm.
const SHOULDER := Vector3(0.180, 1.405, 0.002)
const ELBOW := Vector3(0.200, 1.135, 0.0)
## The joints of his right hand.
const KNUCKLES := Vector3(0.1965, 0.802, -0.014)
const FINGER_BEND := Vector3(0.1915, 0.760, -0.016)

## The parts of the body the shader tells apart.
enum { SKIN, FACE, TOP, BOTTOM, HAIR, SHOE, SOLE, CLOTH, DARK, FRAME }

## Points further than these from the eye are not needed: how long an edge may go missing
## (m) before the engine draws the second and the third set of triangles instead of the
## first. On a screen 1280 wide with the game's camera that is about 11 and 32 m away.
const COARSER := [0.024, 0.07]

## Rows of a tube: [y, x, z, half width, depth to the front, depth to the back, place on
## the chain of bones (1.5: half the second, half the third), the last of the three sets
## of triangles that keeps the row, tilt (m up for a meter back), shade, lean (m up for a
## meter outwards)].
const PELVIS := {
	false: [
		[0.846, 0, 0.004, 0.090, 0.062, 0.078, 0.0, 0],
		[0.892, 0, 0.004, 0.148, 0.088, 0.106, 0.0, 2],
		[0.950, 0, 0.004, 0.160, 0.099, 0.115, 0.0, 1],
		[1.004, 0, 0.002, 0.156, 0.106, 0.108, 0.25, 0],
		[1.046, 0, 0.000, 0.151, 0.105, 0.102, 0.45, 2]],
	true: [
		[0.846, 0, 0.004, 0.090, 0.062, 0.080, 0.0, 0],
		[0.892, 0, 0.004, 0.152, 0.086, 0.110, 0.0, 2],
		[0.950, 0, 0.004, 0.166, 0.097, 0.119, 0.0, 1],
		[1.004, 0, 0.002, 0.156, 0.101, 0.109, 0.25, 0],
		[1.046, 0, 0.000, 0.140, 0.098, 0.097, 0.45, 2]],
}
## From the hem up; tucked in, the lowest row is the waist's. The sleeves grow out of its
## sides, between the rows ARMHOLE names.
const TORSO := {
	false: [
		[0.902, 0, 0.002, 0.175, 0.122, 0.138, 0.10, 2],
		[1.000, 0, 0.002, 0.162, 0.117, 0.119, 0.30, 0],
		[1.095, 0, 0.000, 0.152, 0.112, 0.103, 0.70, 1],
		[1.205, 0, 0.000, 0.159, 0.121, 0.111, 1.0, 0],
		[1.318, 0, 0.000, 0.167, 0.128, 0.122, 1.0, 2],
		[1.385, 0, 0.000, 0.168, 0.115, 0.123, 1.0, 1],
		[1.4555, 0, 0.002, 0.150, 0.078, 0.099, 1.0, 2],
		[1.4680, 0, 0.004, 0.109, 0.067, 0.085, 1.0, 0],
		[1.4800, 0, 0.008, 0.080, 0.058, 0.070, 1.0, 2],
		[1.4940, 0, 0.012, 0.061, 0.053, 0.060, 1.2, 0, -0.12]],
	true: [
		[0.902, 0, 0.002, 0.183, 0.119, 0.146, 0.10, 2],
		[1.000, 0, 0.002, 0.165, 0.112, 0.121, 0.30, 0],
		[1.095, 0, 0.000, 0.134, 0.098, 0.094, 0.70, 1],
		[1.195, 0, 0.000, 0.139, 0.111, 0.100, 1.0, 0],
		[1.318, 0, 0.000, 0.148, 0.132, 0.111, 1.0, 2],
		[1.385, 0, 0.000, 0.149, 0.106, 0.113, 1.0, 1],
		[1.4520, 0, 0.002, 0.131, 0.071, 0.089, 1.0, 2],
		[1.4650, 0, 0.004, 0.096, 0.061, 0.077, 1.0, 0],
		[1.4780, 0, 0.008, 0.071, 0.053, 0.064, 1.0, 2],
		[1.4920, 0, 0.012, 0.055, 0.049, 0.056, 1.2, 0, -0.12]],
}
const TROUSERS := [
	[0.055, 0.096, 0.002, 0.054, 0.070, 0.058, 2.45, 2],
	[0.210, 0.095, 0.004, 0.050, 0.053, 0.057, 2.0, 1],
	[0.350, 0.094, 0.004, 0.056, 0.055, 0.066, 2.0, 0],
	[0.440, 0.093, 0.000, 0.057, 0.062, 0.063, 1.8, 1],
	[0.490, 0.093, 0.000, 0.059, 0.067, 0.060, 1.5, 2],
	[0.545, 0.093, 0.000, 0.063, 0.069, 0.064, 1.15, 0],
	[0.700, 0.091, 0.000, 0.076, 0.084, 0.083, 1.0, 1],
	[0.830, 0.090, 0.002, 0.085, 0.096, 0.106, 0.85, 0],
	[0.900, 0.086, 0.004, 0.082, 0.099, 0.115, 0.5, 2]]
## Where a leg goes into the hips: under a hem, or in sight up to the belt.
const LEG_UNDER := [[0.950, 0.078, 0.004, 0.050, 0.070, 0.082, 0.15, 0]]
const LEG_TUCKED := [
	[0.955, 0.085, 0.004, 0.082, 0.105, 0.119, 0.2, 0],
	[1.010, 0.078, 0.002, 0.074, 0.098, 0.099, 0.1, 0]]
const SHORTS := [
	[0.545, 0.095, 0.000, 0.080, 0.086, 0.082, 1.1, 2],
	[0.690, 0.092, 0.000, 0.082, 0.090, 0.090, 1.0, 0],
	[0.830, 0.090, 0.002, 0.086, 0.097, 0.107, 0.85, 1],
	[0.900, 0.086, 0.004, 0.082, 0.099, 0.115, 0.5, 2]]
const BARE_LEG := [
	[0.060, 0.096, 0.004, 0.031, 0.036, 0.040, 2.6, 2],
	[0.110, 0.095, 0.004, 0.032, 0.036, 0.040, 2.1, 0],
	[0.210, 0.095, 0.006, 0.037, 0.038, 0.045, 2.0, 1],
	[0.345, 0.094, 0.008, 0.048, 0.044, 0.060, 2.0, 0],
	[0.440, 0.093, 0.004, 0.046, 0.050, 0.052, 1.8, 1],
	[0.490, 0.093, 0.000, 0.048, 0.056, 0.049, 1.5, 2],
	[0.540, 0.093, 0.000, 0.052, 0.056, 0.053, 1.2, 0],
	[0.640, 0.093, 0.000, 0.061, 0.066, 0.064, 1.0, 1]]
## What a skirt hides of a leg, slim so that it stays hidden at a run.
const LEG_IN_SKIRT := [
	[0.540, 0.095, 0.006, 0.044, 0.046, 0.050, 1.2, 0],
	[0.640, 0.098, 0.008, 0.042, 0.042, 0.050, 1.0, 1]]
const SKIRT := [
	[0.520, 0, 0.004, 0.204, 0.146, 0.150, 1.0, 2],
	[0.660, 0, 0.004, 0.199, 0.138, 0.148, 1.0, 1],
	[0.800, 0, 0.004, 0.189, 0.127, 0.142, 0.85, 0],
	[0.895, 0, 0.004, 0.180, 0.115, 0.135, 0.45, 1],
	[0.965, 0, 0.003, 0.170, 0.106, 0.122, 0.12, 0],
	[1.050, 0, 0.000, 0.132, 0.091, 0.089, 0.2, 2]]
const LONG_SKIRT := [
	[0.105, 0, 0.004, 0.205, 0.160, 0.172, 1.95, 2],
	[0.300, 0, 0.004, 0.200, 0.153, 0.165, 1.85, 0],
	[0.490, 0, 0.004, 0.197, 0.150, 0.160, 1.45, 1],
	[0.660, 0, 0.004, 0.195, 0.143, 0.157, 1.0, 0],
	[0.800, 0, 0.004, 0.187, 0.128, 0.145, 0.85, 1],
	[0.895, 0, 0.004, 0.179, 0.112, 0.134, 0.45, 0],
	[0.965, 0, 0.003, 0.168, 0.104, 0.120, 0.12, 0],
	[1.050, 0, 0.000, 0.132, 0.091, 0.089, 0.2, 2]]
const SOLE_ROWS := [
	[0.000, 0.098, -0.058, 0.043, 0.128, 0.130, 3.0, 1],
	[0.026, 0.098, -0.058, 0.048, 0.136, 0.136, 3.0, 2]]
const SHOE_ROWS := [
	[0.022, 0.098, -0.058, 0.045, 0.131, 0.131, 3.0, 2],
	[0.050, 0.098, -0.054, 0.045, 0.122, 0.126, 3.0, 0],
	[0.080, 0.097, -0.024, 0.041, 0.086, 0.094, 3.0, 1],
	[0.112, 0.096, 0.004, 0.037, 0.050, 0.052, 2.8, 2]]
## Up to where it joins the shirt (rows tilted outwards, by the last number).
const ARMHOLE := [1.300, 1.460]
const SHORT_SLEEVE := [
	[1.222, 0.2015, 0.000, 0.0490, 0.0590, 0.0610, 1.0, 2],
	[1.262, 0.2005, 0.000, 0.0475, 0.0590, 0.0610, 1.0, 0],
	[1.3110, 0.1998, 0.000, 0.0478, 0.058, 0.061, 0.97, 0, 0.0, 1.0, 0.71],
	[1.3405, 0.1965, 0.000, 0.0395, 0.058, 0.061, 0.80, 2, 0.0, 1.0, 1.28],
	[1.3618, 0.1880, 0.000, 0.0260, 0.056, 0.060, 0.55, 0, 0.0, 1.0, 2.38],
	[1.3768, 0.1765, 0.001, 0.0095, 0.053, 0.057, 0.30, 0, 0.0, 1.0, 7.00]]
const LONG_SLEEVE := [
	[0.893, 0.200, -0.004, 0.033, 0.040, 0.038, 2.0, 2],
	[1.050, 0.200, -0.002, 0.046, 0.051, 0.046, 1.97, 1],
	[1.105, 0.200, 0.000, 0.0445, 0.049, 0.047, 1.8, 0],
	[1.135, 0.200, 0.000, 0.0420, 0.046, 0.050, 1.5, 2],
	[1.170, 0.200, 0.000, 0.0445, 0.048, 0.051, 1.2, 0],
	[1.245, 0.200, 0.000, 0.0485, 0.056, 0.058, 1.0, 1],
	[1.3110, 0.1998, 0.000, 0.0478, 0.058, 0.061, 0.97, 0, 0.0, 1.0, 0.71],
	[1.3405, 0.1965, 0.000, 0.0395, 0.058, 0.061, 0.80, 2, 0.0, 1.0, 1.28],
	[1.3618, 0.1880, 0.000, 0.0260, 0.056, 0.060, 0.55, 0, 0.0, 1.0, 2.38],
	[1.3768, 0.1765, 0.001, 0.0095, 0.053, 0.057, 0.30, 0, 0.0, 1.0, 7.00]]
## Where a hand goes on from an arm (the two have a row of points there, in the same places).
const WRIST := 0.888
const BARE_ARM := [
	[WRIST, 0.200, -0.004, 0.0245, 0.0305, 0.0285, 2.0, 2],
	[0.950, 0.200, -0.003, 0.0315, 0.038, 0.034, 2.0, 0],
	[1.045, 0.201, -0.002, 0.0430, 0.048, 0.042, 1.97, 1],
	[1.105, 0.200, 0.000, 0.0395, 0.045, 0.040, 1.8, 0],
	[1.135, 0.200, 0.000, 0.0370, 0.040, 0.043, 1.5, 2],
	[1.170, 0.200, 0.000, 0.0395, 0.043, 0.044, 1.2, 0],
	[1.270, 0.200, 0.000, 0.0450, 0.051, 0.049, 1.0, 1]]
## The palm, from the knuckles to the wrist, the back of the hand outward.
const PALM := [
	[0.798, 0.1960, -0.015, 0.0112, 0.041, 0.038, 2.0, 0],
	[0.844, 0.1975, -0.010, 0.0175, 0.043, 0.037, 2.0, 0],
	[WRIST, 0.2000, -0.004, 0.0245, 0.0305, 0.0285, 2.0, 0]]
## The four fingers, the first one ahead: how far along the hand each is (z), how far down its
## tip, and how thick it is. A little bent, as they hang.
const FINGERS := [[-0.0435, 0.722, 0.0098], [-0.0245, 0.711, 0.0102], [-0.0055, 0.717, 0.0098], [0.0125, 0.735, 0.0086]]
## Out from the palm's edge and across in front of it.
const THUMB := [
	[0.776, 0.1720, -0.0600, 0.0080, 0.0085, 0.0085, 2.35, 0],
	[0.808, 0.1810, -0.0610, 0.0108, 0.0118, 0.0110, 2.15, 0],
	[0.866, 0.1985, -0.0220, 0.0095, 0.0110, 0.0110, 2.0, 0]]
## Points round whatever goes about a head: the outline a player sees most, his own from behind.
const ROUND_HEAD := 24
## A head, from the neck up. Its front has features, so its rows are close together there and
## few behind: [y at the front, half width, how far the front is at each of FACE_AT (mm ahead of
## the ear), how far the back is (mm), tilt (m up for a meter back), place on the chain of
## bones, shade, the last of the three sets of triangles that keeps the row all the way round
## (-1: only the front has it)].
const FACE_AT := [0.0, 9.0, 20.0, 34.0, 52.0, 75.0]
const FACE_ROWS := [
	[1.430, 0.0600, [38.0, 37.0, 33.0, 26.0, 14.0, -3.0], 70.0, 0.0, 1.0, 0.65, 2],
	[1.478, 0.0520, [32.0, 31.0, 28.0, 21.0, 11.0, -4.0], 66.0, 0.05, 1.4, 0.75, -1],
	[1.514, 0.0510, [36.0, 35.0, 32.0, 25.0, 14.0, -3.0], 68.0, 0.30, 1.8, 0.7, 1],
	[1.5300, 0.0500, [73.0, 72.0, 67.0, 54.0, 35.0, 11.0], 72.0, 0.36, 2.0, 0.85, 2],
	[1.5440, 0.0590, [85.5, 85.0, 78.0, 64.0, 44.0, 17.0], 82.0, 0.28, 2.0, 1.0, -1],
	[1.5620, 0.0645, [82.0, 82.0, 77.5, 67.0, 48.5, 20.0], 88.0, 0.17, 2.0, 1.0, -1],
	[1.5785, 0.0675, [90.0, 88.0, 81.0, 69.5, 51.0, 21.5], 92.0, 0.09, 2.0, 1.0, 0],
	[1.5950, 0.0692, [87.5, 86.5, 81.5, 71.5, 53.0, 22.5], 95.0, 0.04, 2.0, 1.0, -1],
	[1.6060, 0.0705, [108.0, 92.5, 83.0, 74.0, 55.0, 23.0], 97.0, 0.0, 2.0, 1.0, 1],
	[1.6240, 0.0725, [101.0, 87.0, 82.0, 75.5, 57.0, 23.5], 98.0, 0.0, 2.0, 1.0, -1],
	[1.6440, 0.0735, [92.0, 85.0, 78.0, 73.0, 57.5, 24.0], 99.0, 0.0, 2.0, 1.0, -1],
	[1.6610, 0.0745, [94.0, 93.0, 90.0, 81.5, 60.0, 25.0], 100.0, 0.0, 2.0, 1.0, 2],
	[1.6880, 0.0748, [92.5, 91.5, 88.0, 79.0, 58.5, 24.0], 101.0, 0.0, 2.0, 1.0, -1],
	[1.7270, 0.0690, [84.5, 83.5, 79.5, 70.5, 51.5, 20.0], 95.0, 0.0, 2.0, 1.0, 2]]
## The crown, for whoever has nothing on it.
const CROWN := [
	[1.7510, 0.0560, [68.0, 67.0, 64.0, 56.5, 41.0, 14.0], 79.0, 0.0, 2.0, 1.0, 1],
	[1.7660, 0.0340, [40.0, 39.5, 37.5, 33.0, 24.0, 9.0], 50.0, 0.0, 2.0, 1.0, 0]]
## How far the wing of a nose is from its middle, for the rows that have one of their own.
const NOSE_WIDE := {1.5950: 0.0120, 1.6060: 0.0158, 1.6240: 0.0118, 1.6440: 0.0100}
const EAR := [
	[1.600, 0.0720, 0.006, 0.005, 0.008, 0.007, 2.0, 0],
	[1.620, 0.0745, 0.010, 0.009, 0.013, 0.014, 2.0, 0, -0.1, 0.8],
	[1.646, 0.0765, 0.014, 0.011, 0.015, 0.018, 2.0, 0, -0.1],
	[1.664, 0.0750, 0.016, 0.006, 0.009, 0.011, 2.0, 0]]

## Hair: what covers the skull, from the hairline (high in front, low behind) up.
## Seven rows on a round crown, so that its outline is one curve.
const HAIR_CAPS := {
	"short": [
		[1.662, 0, 0.006, 0.0770, 0.0930, 0.094, 2.0, 2, -0.62, 0.8],
		[1.694, 0, 0.006, 0.0815, 0.1020, 0.106, 2.0, 2, -0.44],
		[1.722, 0, 0.006, 0.0805, 0.1015, 0.105, 2.0, 0, -0.26],
		[1.745, 0, 0.006, 0.0728, 0.0920, 0.096, 2.0, 2, -0.15],
		[1.764, 0, 0.006, 0.0585, 0.0740, 0.079, 2.0, 0, -0.08],
		[1.778, 0, 0.006, 0.0390, 0.0495, 0.054, 2.0, 1, -0.04],
		[1.785, 0, 0.006, 0.0190, 0.0240, 0.027, 2.0, 0]],
	"crop": [
		[1.664, 0, 0.005, 0.0762, 0.0925, 0.092, 2.0, 2, -0.60, 0.85],
		[1.692, 0, 0.005, 0.0775, 0.0970, 0.101, 2.0, 2, -0.42],
		[1.716, 0, 0.005, 0.0752, 0.0950, 0.099, 2.0, 0, -0.25],
		[1.736, 0, 0.005, 0.0672, 0.0840, 0.089, 2.0, 2, -0.13],
		[1.753, 0, 0.006, 0.0530, 0.0660, 0.072, 2.0, 0, -0.07],
		[1.765, 0, 0.006, 0.0350, 0.0435, 0.049, 2.0, 1, -0.03],
		[1.771, 0, 0.007, 0.0170, 0.0210, 0.025, 2.0, 0]],
	"swept": [
		[1.662, 0, 0.006, 0.0765, 0.0930, 0.093, 2.0, 2, -0.64, 0.8],
		[1.698, 0, 0.005, 0.0800, 0.1050, 0.104, 2.0, 2, -0.50],
		[1.730, 0.002, 0.003, 0.0805, 0.1080, 0.103, 2.0, 0, -0.37],
		[1.755, 0.005, 0.001, 0.0735, 0.1010, 0.093, 2.0, 2, -0.27],
		[1.775, 0.008, 0.000, 0.0595, 0.0830, 0.075, 2.0, 0, -0.20],
		[1.790, 0.011, -0.001, 0.0400, 0.0565, 0.051, 2.0, 1, -0.14],
		[1.798, 0.013, -0.002, 0.0195, 0.0275, 0.025, 2.0, 0, -0.10]],
	"curls": [
		[1.662, 0, 0.007, 0.0780, 0.0930, 0.096, 2.0, 2, -0.60, 0.7],
		[1.694, 0, 0.007, 0.0880, 0.1060, 0.112, 2.0, 2, -0.42, 0.85],
		[1.728, 0, 0.007, 0.0915, 0.1105, 0.114, 2.0, 0, -0.23],
		[1.758, 0, 0.007, 0.0835, 0.1005, 0.104, 2.0, 2, -0.11],
		[1.781, 0, 0.007, 0.0670, 0.0800, 0.084, 2.0, 0, -0.05],
		[1.798, 0, 0.007, 0.0450, 0.0540, 0.057, 2.0, 1],
		[1.806, 0, 0.007, 0.0220, 0.0265, 0.028, 2.0, 0]],
	"gathered": [
		[1.655, 0, 0.006, 0.0775, 0.0935, 0.093, 2.0, 2, -0.66, 0.8],
		[1.690, 0, 0.006, 0.0825, 0.1030, 0.109, 2.0, 2, -0.44],
		[1.722, 0, 0.007, 0.0822, 0.1030, 0.109, 2.0, 0, -0.22],
		[1.748, 0, 0.007, 0.0745, 0.0930, 0.100, 2.0, 2, -0.10],
		[1.767, 0, 0.008, 0.0600, 0.0745, 0.081, 2.0, 0, -0.04],
		[1.782, 0, 0.008, 0.0400, 0.0495, 0.055, 2.0, 1],
		[1.789, 0, 0.009, 0.0195, 0.0240, 0.027, 2.0, 0]],
}
## What hangs or is tied behind, for the longer ones.
const HAIR_FALLS := {
	"bob": [
		[1.522, 0, 0.034, 0.078, 0.040, 0.066, 1.95, 2, 0.12, 0.6],
		[1.555, 0, 0.034, 0.091, 0.056, 0.080, 2.0, 0, 0.0, 0.8],
		[1.620, 0, 0.034, 0.095, 0.062, 0.088, 2.0, 1],
		[1.685, 0, 0.030, 0.092, 0.064, 0.086, 2.0, 0],
		[1.735, 0, 0.022, 0.072, 0.056, 0.072, 2.0, 2]],
	"long": [
		[1.330, 0, 0.112, 0.060, 0.020, 0.022, 1.05, 2, 0.0, 0.7],
		[1.400, 0, 0.104, 0.084, 0.032, 0.034, 1.15, 0, 0.0, 0.8],
		[1.470, 0, 0.078, 0.092, 0.050, 0.050, 1.45, 1, 0.0, 0.85],
		[1.545, 0, 0.046, 0.092, 0.058, 0.074, 1.85, 0, 0.0, 0.85],
		[1.620, 0, 0.034, 0.094, 0.060, 0.088, 2.0, 1],
		[1.685, 0, 0.030, 0.091, 0.064, 0.086, 2.0, 0],
		[1.735, 0, 0.022, 0.072, 0.056, 0.072, 2.0, 2]],
	"tail": [
		[1.425, 0, 0.140, 0.010, 0.010, 0.012, 1.55, 1],
		[1.480, 0, 0.142, 0.026, 0.024, 0.024, 1.75, 0],
		[1.570, 0, 0.140, 0.032, 0.028, 0.030, 1.95, 1],
		[1.640, 0, 0.128, 0.026, 0.026, 0.028, 2.0, 0],
		[1.680, 0, 0.104, 0.018, 0.020, 0.020, 2.0, 1]],
	"bun": [
		[1.668, 0, 0.122, 0.016, 0.016, 0.016, 2.0, 1],
		[1.685, 0, 0.126, 0.034, 0.030, 0.032, 2.0, 0],
		[1.712, 0, 0.124, 0.040, 0.036, 0.038, 2.0, 1],
		[1.740, 0, 0.116, 0.028, 0.028, 0.028, 2.0, 0]],
}
## A headscarf: over the hair, close about the face, under the chin and down over the
## chest and shoulders.
const HIJAB := [
	[1.325, 0, 0.000, 0.160, 0.154, 0.146, 1.0, 2, 0.32, 0.8],
	[1.392, 0, 0.000, 0.178, 0.143, 0.142, 1.0, 0, 0.14, 0.9],
	[1.450, 0, 0.002, 0.147, 0.108, 0.118, 1.15, 1],
	[1.490, 0, 0.006, 0.102, 0.092, 0.104, 1.5, 0, 0.0, 0.85],
	[1.524, 0, 0.006, 0.086, 0.098, 0.100, 1.9, 2, 0.14, 0.8],
	[1.556, 0, 0.008, 0.086, 0.072, 0.106, 2.0, 0, 0.1, 0.8],
	[1.622, 0, 0.010, 0.091, 0.050, 0.114, 2.0, 2],
	[1.690, 0, 0.008, 0.088, 0.076, 0.113, 2.0, 2, -0.1],
	[1.716, 0, 0.006, 0.083, 0.104, 0.106, 2.0, 1, -0.08],
	[1.752, 0, 0.006, 0.066, 0.081, 0.086, 2.0, 2],
	[1.776, 0, 0.006, 0.034, 0.042, 0.046, 2.0, 1]]
## A peaked cap: the band, the wide crown, the peak.
const CAP_BAND := [
	[1.692, 0, 0.004, 0.0850, 0.1060, 0.106, 2.0, 2, -0.12, 0.9],
	[1.732, 0, 0.004, 0.0870, 0.1080, 0.107, 2.0, 1, -0.12]]
const CAP_CROWN := [
	[1.729, 0, 0.004, 0.0880, 0.1090, 0.108, 2.0, 2, -0.12, 0.8],
	[1.757, 0, 0.002, 0.1120, 0.1360, 0.122, 2.0, 0, -0.16],
	[1.772, 0, 0.002, 0.1120, 0.1360, 0.122, 2.0, 1, -0.16],
	[1.782, 0, 0.004, 0.0920, 0.1120, 0.100, 2.0, 0, -0.14]]
const CAP_PEAK := [
	[1.690, 0, -0.070, 0.0720, 0.0880, 0.02, 2.0, 2, 0.34],
	[1.697, 0, -0.070, 0.0740, 0.0920, 0.02, 2.0, 0, 0.34]]
## A strip of hair standing up from the forehead to the neck, over a crop.
const CREST := [
	[1.700, 0, 0.012, 0.0200, 0.1040, 0.112, 2.0, 2, -0.30, 0.8],
	[1.760, 0, 0.012, 0.0190, 0.1040, 0.116, 2.0, 0, -0.14],
	[1.812, 0, 0.014, 0.0130, 0.0920, 0.104, 2.0, 2, -0.06]]
## Hats: tubes of [rows, points round, the part of the body, options].
const HATS := {
	"beanie": [
		[[[1.688, 0, 0.005, 0.0850, 0.1050, 0.107, 2.0, 2, -0.16, 0.85], [1.722, 0, 0.005, 0.0890, 0.1090, 0.112, 2.0, 0, -0.12], [1.756, 0, 0.006, 0.0840, 0.1015, 0.106, 2.0, 2], [1.782, 0, 0.008, 0.0685, 0.0825, 0.088, 2.0, 0], [1.802, 0, 0.009, 0.0450, 0.0540, 0.059, 2.0, 0], [1.813, 0, 0.010, 0.0210, 0.0250, 0.029, 2.0, 1]], ROUND_HEAD, CLOTH, {"high": "round", "smooth": true}],
		[[[1.684, 0, 0.005, 0.0890, 0.1090, 0.111, 2.0, 2, -0.16, 0.8], [1.704, 0, 0.005, 0.0930, 0.1130, 0.115, 2.0, 0, -0.16], [1.722, 0, 0.005, 0.0890, 0.1090, 0.112, 2.0, 2, -0.12, 0.9]], ROUND_HEAD, CLOTH, {"low": "hollow", "smooth": true}]],
	"ball_cap": [
		[[[1.692, 0, 0.004, 0.0850, 0.1050, 0.106, 2.0, 2, -0.10, 0.9], [1.732, 0, 0.004, 0.0880, 0.1080, 0.109, 2.0, 0, -0.08], [1.758, 0, 0.005, 0.0800, 0.0985, 0.099, 2.0, 2], [1.778, 0, 0.005, 0.0630, 0.0775, 0.078, 2.0, 0], [1.792, 0, 0.006, 0.0380, 0.0465, 0.048, 2.0, 0]], ROUND_HEAD, CLOTH, {"high": "round", "smooth": true}],
		[[[1.692, 0, -0.072, 0.0700, 0.1000, 0.03, 2.0, 2, 0.24, 0.6], [1.699, 0, -0.072, 0.0730, 0.1050, 0.03, 2.0, 0, 0.24]], 16, CLOTH, {"low": "round", "high": "round"}]],
	"bucket": [
		[[[1.700, 0, 0.004, 0.0880, 0.1080, 0.109, 2.0, 2, -0.04, 0.85], [1.750, 0, 0.004, 0.0840, 0.1030, 0.104, 2.0, 0], [1.786, 0, 0.004, 0.0760, 0.0930, 0.094, 2.0, 2], [1.794, 0, 0.004, 0.0640, 0.0800, 0.080, 2.0, 0]], ROUND_HEAD, CLOTH, {"high": "round", "smooth": true}],
		[[[1.664, 0, 0.004, 0.1300, 0.1520, 0.152, 2.0, 2, -0.04, 0.95], [1.670, 0, 0.004, 0.1310, 0.1530, 0.153, 2.0, 0, -0.04], [1.706, 0, 0.004, 0.0890, 0.1090, 0.110, 2.0, 2, -0.04, 0.8]], ROUND_HEAD, CLOTH, {"low": "hollow", "smooth": true}]],
	"brim": [
		[[[1.700, 0, 0.004, 0.0890, 0.1090, 0.110, 2.0, 2, -0.04, 0.9], [1.756, 0, 0.004, 0.0850, 0.1050, 0.105, 2.0, 0], [1.802, 0, 0.004, 0.0720, 0.0960, 0.090, 2.0, 2], [1.812, 0, 0.004, 0.0560, 0.0780, 0.072, 2.0, 0]], ROUND_HEAD, CLOTH, {"high": "round", "smooth": true}],
		[[[1.694, 0, 0.004, 0.1480, 0.1680, 0.164, 2.0, 2, -0.06, 0.95], [1.700, 0, 0.004, 0.1500, 0.1700, 0.166, 2.0, 0, -0.06], [1.710, 0, 0.004, 0.0890, 0.1090, 0.110, 2.0, 2, -0.04, 0.75]], ROUND_HEAD, CLOTH, {"low": "hollow", "smooth": true}],
		[[[1.706, 0, 0.004, 0.0900, 0.1105, 0.111, 2.0, 1, -0.04], [1.728, 0, 0.004, 0.0885, 0.1090, 0.109, 2.0, 2, -0.04]], ROUND_HEAD, DARK, {"smooth": true}]],
}
## Glasses: half the width and height of a lens, and how square its corners are (1: round).
const LENSES := {"round": [0.0215, 0.0200, 1.0], "square": [0.0235, 0.0165, 0.5], "sport": [0.0600, 0.0170, 0.7]}
const BELT := [
	[1.008, 0, 0.001, 0.164, 0.115, 0.114, 0.28, 2],
	[1.050, 0, 0.000, 0.162, 0.114, 0.109, 0.45, 1]]
const HOLSTER := [
	[0.870, 0.182, 0.010, 0.014, 0.026, 0.026, 0.1, 0],
	[0.960, 0.184, 0.012, 0.018, 0.036, 0.034, 0.1, 0],
	[1.030, 0.176, 0.012, 0.018, 0.034, 0.034, 0.3, 0]]

const TRUNK := [HIPS, SPINE, HEAD]
const LEG := [[HIPS, THIGH_L, SHIN_L, FOOT_L], [HIPS, THIGH_R, SHIN_R, FOOT_R]]
const ARM := [[SPINE, ARM_L, FORE_L, FINGERS_L, TIPS_L], [SPINE, ARM_R, FORE_R, FINGERS_R, TIPS_R]]

static var _meshes: Dictionary = {}
static var _skins: Dictionary = {}
static var _tubes: Dictionary = {}

# A body being put together, or one tube of it.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _faces: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]


## Where the joints are (m, feet at 0) for a man's or a woman's frame.
static func joints(woman: bool) -> PackedVector3Array:
	var shoulder := 0.161 if woman else SHOULDER.x
	var out := PackedVector3Array()
	out.resize(ALL)
	out[HIPS] = Vector3(0, HIP_HEIGHT, 0)
	out[SPINE] = Vector3(0, 1.06, 0.01)
	out[HEAD] = Vector3(0, 1.5, 0.012)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		out[THIGH_L + i] = Vector3(side * 0.092, HIP_HEIGHT, 0)
		out[SHIN_L + i] = Vector3(side * 0.093, HIP_HEIGHT - THIGH, 0)
		out[FOOT_L + i] = Vector3(side * 0.096, ANKLE, 0)
		out[ARM_L + i] = Vector3(side * shoulder, SHOULDER.y, SHOULDER.z)
		out[FORE_L + i] = Vector3(side * (shoulder + ELBOW.x - SHOULDER.x), ELBOW.y, 0)
		out[FINGERS_L + i] = Vector3(side * (shoulder + KNUCKLES.x - SHOULDER.x), KNUCKLES.y, KNUCKLES.z)
		out[TIPS_L + i] = Vector3(side * (shoulder + FINGER_BEND.x - SHOULDER.x), FINGER_BEND.y, FINGER_BEND.z)
		out[LAP_L + i] = out[THIGH_L + i]
		out[DRAPE_L + i] = out[SHIN_L + i]
	return out


## The mesh of someone dressed like this, built the first time anyone is.
## legs: trousers, shorts, skirt, long_skirt. sleeves: short, long. `tucked`: the top goes
## into the waistband, under a belt with what an officer carries on it. head: a kind of
## HAIR_CAPS, one of HAIR_FALLS, "crest", "shaved", "hijab", or "cap" (peaked, and short hair
## under it). more: "hat" (one of HATS), "glasses" (one of LENSES), "dark" (sunglasses),
## "bare" (nothing on the chest: the top is painted as skin, and ends at the waistband).
static func of(woman: bool, legs: String, sleeves: String, tucked: bool, head: String, more := {}) -> ArrayMesh:
	var key := "%s %s %s %s %s %s" % [woman, legs, sleeves, tucked, head, more]
	if not _meshes.has(key):
		var built := new()
		built._dress(woman, legs, sleeves, tucked, head, more)
		_meshes[key] = built._mesh()
	return _meshes[key]


## The bend of the body for someone of this frame and weight (-1 slight, 1 heavy): the same
## mesh made narrower or wider about its bones. `bones`: ALL for a skirt, BARE otherwise.
static func skin(woman: bool, weight: float, bones: int) -> Skin:
	var step := roundi(clampf(weight, -1.0, 1.0) * 4.0)
	var key := step + (100 if woman else 0) + bones * 1000
	if not _skins.has(key):
		var w := step / 4.0
		var wide := {HIPS: Vector2(0.07, 0.13), SPINE: Vector2(0.08, 0.20), HEAD: Vector2(0.02, 0.03), THIGH_L: Vector2(0.10, 0.11),
				SHIN_L: Vector2(0.06, 0.07), ARM_L: Vector2(0.13, 0.13), FORE_L: Vector2(0.09, 0.09), FINGERS_L: Vector2(0.09, 0.09), TIPS_L: Vector2(0.09, 0.09), FOOT_L: Vector2.ZERO, LAP_L: Vector2(0.10, 0.11), DRAPE_L: Vector2(0.10, 0.11)}
		var at := joints(woman)
		var limb := 0.93 if woman else 1.0
		var made := Skin.new()
		for bone in bones:
			var more: Vector2 = wide.get(bone, wide.get(bone - 1, Vector2.ZERO))
			var size := Vector3(1.0 + more.x * w, 1.0, 1.0 + more.y * w)
			if bone >= ARM_L and bone < BARE:
				size *= Vector3(limb, 1.0, limb)
			elif bone == HEAD:
				size *= 1.05
			made.add_bind(bone, Transform3D(Basis.from_scale(size), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -at[bone]))
		_skins[key] = made
	return _skins[key]


func _dress(woman: bool, legs: String, sleeves: String, tucked: bool, head: String, more: Dictionary) -> void:
	var in_skirt := legs == "skirt" or legs == "long_skirt"
	if in_skirt:
		_tube(SKIRT if legs == "skirt" else LONG_SKIRT, 16, BOTTOM, [], {"low": "hollow", "skirt": true, "smooth": true, "power": 0.9})
	else:
		# (Under a shirt that hangs over it, no further than out of sight.)
		_tube(PELVIS[woman] if tucked or more.has("bare") else PELVIS[woman].slice(0, 4), 16, BOTTOM, TRUNK, {"low": "round", "smooth": true, "power": 0.86})
	for i in 2:
		var limb := {"side": -1.0 if i == 0 else 1.0}
		if legs == "trousers":
			_tube(TROUSERS + (LEG_TUCKED if tucked else LEG_UNDER), 12, BOTTOM, LEG[i], limb.merged({"low": "hollow"}))
		else:
			# (No more of a leg than is seen, and a little way in under the hem.)
			var bare := BARE_LEG.duplicate()
			if legs == "long_skirt":
				bare = bare.slice(0, 4)
			elif legs == "skirt":
				bare = bare.slice(0, 6) + LEG_IN_SKIRT
			elif legs == "shorts":
				bare.remove_at(6)
			_tube(bare, 12, SKIN, LEG[i], limb)
			if legs == "shorts":
				_tube(SHORTS + LEG_UNDER, 12, BOTTOM, LEG[i], limb.merged({"low": "hollow"}))
		_tube(SOLE_ROWS, 12, SOLE, LEG[i], limb.merged({"low": "flat", "power": 0.8}))
		_tube(SHOE_ROWS, 12, SHOE, LEG[i], limb.merged({"high": "round", "power": 0.85}))
		var arm := limb.merged({"in": 0.019 if woman else 0.0})
		if sleeves == "short":
			_tube(BARE_ARM, 8, SKIN, ARM[i], arm)
		_hand(i, 0.019 if woman else 0.0)
	var top: Array = TORSO[woman].duplicate(true)
	if tucked or in_skirt or more.has("bare"):
		top.pop_front()
		top[0] = PELVIS[woman][4].duplicate()
		top[0][0] = 1.03
		for depth in [3, 4, 5]:
			top[0][depth] += 0.010 if in_skirt else 0.005
	_shirt(top, SHORT_SLEEVE if sleeves == "short" else LONG_SLEEVE, 0.019 if woman else 0.0)
	if tucked:
		_tube(BELT, 16, DARK, TRUNK, {"smooth": true, "power": 0.86})
		_tube(HOLSTER, 6, DARK, TRUNK, {"low": "round", "sets": 1})
	_head(woman, head, String(more.get("hat", "")))
	if more.has("glasses"):
		_glasses(LENSES[more["glasses"]], more.get("dark", false))


func _head(woman: bool, head: String, hat: String) -> void:
	_face(woman, head == "shaved" and hat == "", hat != "" or head in ["cap", "hijab"])
	if head == "hijab":
		_tube(HIJAB, ROUND_HEAD, CLOTH, TRUNK, {"low": "hollow", "high": "round", "smooth": true})
		return
	if not head in ["bob", "long"]:
		for side in [-1.0, 1.0]:
			_tube(EAR, 6, SKIN, TRUNK, {"side": side, "high": "round", "sets": 1})
	if head == "cap":
		_tube(HAIR_CAPS["crop"].slice(0, 2), ROUND_HEAD, HAIR, TRUNK, {"smooth": true})
		_tube(CAP_BAND, ROUND_HEAD, DARK, TRUNK, {"smooth": true})
		_tube(CAP_CROWN, ROUND_HEAD, CLOTH, TRUNK, {"high": "round", "smooth": true})
		_tube(CAP_PEAK, 16, DARK, TRUNK, {"low": "round", "high": "round"})
		return
	if hat != "":
		# (Of the hair only what comes out from under it.)
		if head != "shaved":
			_tube(HAIR_CAPS["crop"].slice(0, 2), ROUND_HEAD, HAIR, TRUNK, {"smooth": true})
		for part: Array in HATS[hat]:
			_tube(part[0], part[1], part[2], TRUNK, part[3])
	elif head == "crest":
		_tube(HAIR_CAPS["crop"], ROUND_HEAD, HAIR, TRUNK, {"high": "round", "smooth": true})
		_tube(CREST, 12, HAIR, TRUNK, {"high": "round"})
	elif head != "shaved":
		_tube(HAIR_CAPS.get(head, HAIR_CAPS["gathered"]), ROUND_HEAD, HAIR, TRUNK, {"high": "round", "smooth": true, "bumps": 0.006 if head == "curls" else 0.0})
	if HAIR_FALLS.has(head) and (hat == "" or head != "bun"):
		_tube(HAIR_FALLS[head], 16 if head in ["bob", "long"] else 8, HAIR, TRUNK, {"low": "round", "high": "round"})


## A head without its hair. `bald`: with a crown to it. `covered`: something comes down over the
## forehead.
func _face(woman: bool, bald: bool, covered: bool) -> void:
	var key := hash(["face", woman, bald, covered])
	if not _tubes.has(key):
		var made := new()
		made._head_of(woman, FACE_ROWS.filter(func(row: Array) -> bool: return not covered or row[0] != 1.6880) + (CROWN if bald else []), bald)
		made._smooth()
		_tubes[key] = made
	_join(_tubes[key])


## The points of each row go round from the front by +X, as those of a tube do; behind the ears
## a row that only the front has leaves them out.
func _head_of(woman: bool, rows: Array, bald: bool) -> void:
	const AROUND := 16
	const BEHIND := [105.0, 140.0, 180.0]
	var last := rows.size() - 1
	var grid: Array[PackedInt32Array] = []
	for r in rows.size():
		var row: Array = rows[r]
		var slim := 1.0
		if woman:
			slim = 0.88 if r < 3 else 0.95 if row[0] < 1.59 else 1.0  # (the neck, the jaw)
		var line := PackedInt32Array()
		for i in AROUND:
			var k := mini(i, AROUND - i)
			var side := -1.0 if i > AROUND / 2 else 1.0
			if k >= FACE_AT.size() and int(row[7]) < 0:
				line.append(-1)
				continue
			line.append(_points.size())
			var x: float
			var ahead: float
			if k < FACE_AT.size():
				x = row[1] * sin(deg_to_rad(FACE_AT[k])) * slim
				ahead = row[2][k] * 0.001
				if k == 1:
					x = NOSE_WIDE.get(row[0], x) * (0.92 if woman else 1.0)
				if woman:
					ahead -= {1.6060: 0.0035, 1.6240: 0.003, 1.6610: 0.0015}.get(row[0], 0.0) if k < 3 else 0.0
			else:
				x = row[1] * sin(deg_to_rad(BEHIND[k - FACE_AT.size()])) * slim
				ahead = 0.004 + row[3] * 0.001 * cos(deg_to_rad(BEHIND[k - FACE_AT.size()]))
			if r < 3:
				ahead *= slim
			_point(Vector3(x * side, row[0] + row[4] * (row[2][0] * 0.001 - ahead), -ahead), FACE, row[6], TRUNK, row[5], false)
		grid.append(line)
	for coarse in 3:
		var step := 1 if coarse == 0 else 2
		var rows_kept := range(rows.size()).filter(func(r: int) -> bool: return coarse == 0 or r == 0 or r == last or int(rows[r][7]) >= coarse)
		for i in range(0, AROUND, step):
			var left: Array[int] = []
			var right: Array[int] = []
			for r: int in rows_kept:
				for side: Array in [[left, i], [right, (i + step) % AROUND]]:
					if grid[r][side[1]] >= 0:
						side[0].append(r)
			# Up between the two, whichever of them has the nearer row next.
			var a := 0
			var b := 0
			while a < left.size() - 1 or b < right.size() - 1:
				var one := grid[left[a]][i]
				var two := grid[right[b]][(i + step) % AROUND]
				if b == right.size() - 1 or (a < left.size() - 1 and left[a + 1] <= right[b + 1]):
					a += 1
					_faces[coarse].append_array([one, two, grid[left[a]][i]])
				else:
					b += 1
					_faces[coarse].append_array([two, grid[right[b]][(i + step) % AROUND], one])
	if bald:
		var hub := _points.size()
		_point(Vector3(0, rows[last][0] + 0.007, 0.006), FACE, 1.0, TRUNK, 2.0, false)
		for coarse in 3:
			var step := 1 if coarse == 0 else 2
			for i in range(0, AROUND, step):
				_faces[coarse].append_array([grid[last][i], grid[last][(i + step) % AROUND], hub])


## A palm, four fingers and a thumb. From further off the same points make a mitten, which
## closes as the fingers do.
func _hand(which: int, nearer: float) -> void:
	var key := hash(["hand", which, nearer])
	if not _tubes.has(key):
		var made := new()
		var how := {"side": -1.0 if which == 0 else 1.0, "in": nearer, "low": "blunt", "sets": 1}
		var chain: Array = ARM[which]
		made._draw(PALM, 8, SKIN, chain, how)
		var firsts := PackedInt32Array()
		for finger: Array in FINGERS:
			firsts.append(made._points.size())
			var z: float = finger[0]
			var tip: float = finger[1]
			var thick: float = finger[2]
			made._draw([
				[tip, 0.1835, -0.018 + (z + 0.018) * 0.86, thick * 0.60, thick * 0.66, thick * 0.66, 4.0, 0],
				[lerpf(tip, KNUCKLES.y, 0.52), 0.1912, z * 0.96, thick * 0.92, thick * 0.95, thick * 0.95, 3.5, 0],
				[0.810, 0.1962, z, 0.0108 * sqrt(1.0 - pow((z + 0.015) / 0.042, 2.0)), thick * 1.02, thick * 1.02, 2.4, 0]], 5, SKIN, chain, how)
		made._draw(THUMB, 5, SKIN, chain, how)
		var tips := PackedInt32Array([firsts[0], firsts[1] + 1, firsts[3] + 2, firsts[2] + 4])
		var knuckles := PackedInt32Array([0, 2, 4, 6])
		var wrist := PackedInt32Array([16, 18, 20, 22])
		for coarse in [1, 2]:
			var up: Array = [tips, knuckles, wrist] if coarse == 1 else [tips, wrist]
			made._faces[coarse].append_array([tips[0], tips[2], tips[1], tips[0], tips[3], tips[2]])
			for r in up.size() - 1:
				for i in 4:
					var n := (i + 1) % 4
					made._faces[coarse].append_array([up[r][i], up[r][n], up[r + 1][i], up[r][n], up[r + 1][n], up[r + 1][i]])
		made._smooth()
		made._even_wrist()
		_tubes[key] = made
	_join(_tubes[key])


## Rims, a bridge and the temples, before the eyes; the lenses only where they are dark.
func _glasses(lens: Array, dark: bool) -> void:
	var key := hash(["glasses", lens, dark])
	if not _tubes.has(key):
		var made := new()
		var one: bool = lens[0] > 0.05  # (a single one, right across)
		for side: float in ([0.0] if one else [-1.0, 1.0]):
			var rim := PackedVector3Array()
			for k in 16:
				var turn := TAU * k / 16.0
				var x: float = signf(cos(turn)) * pow(absf(cos(turn)), lens[2]) * lens[0] + side * 0.031
				var y: float = signf(sin(turn)) * pow(absf(sin(turn)), lens[2]) * lens[1] + 1.6440
				rim.append(Vector3(x, y, _before_the_eyes(x)))
			made._wire(rim, 0.0034, FRAME, true)
			if dark:
				made._pane(rim, DARK)
			if side != 0.0:
				var out := side * (0.031 + float(lens[0]))
				made._wire(PackedVector3Array([Vector3(out, 1.650, _before_the_eyes(out)), Vector3(side * 0.0770, 1.650, -0.030), Vector3(side * 0.0790, 1.648, 0.012)]), 0.0034, FRAME, false)
			else:
				for way: float in [-1.0, 1.0]:
					made._wire(PackedVector3Array([Vector3(way * 0.060, 1.648, _before_the_eyes(0.060)), Vector3(way * 0.0775, 1.648, -0.030), Vector3(way * 0.0790, 1.648, 0.012)]), 0.0044, FRAME, false)
		if not one:
			made._wire(PackedVector3Array([Vector3(-0.031 + lens[0], 1.6490, -0.1005), Vector3(0.0, 1.6520, -0.1035), Vector3(0.031 - lens[0], 1.6490, -0.1005)]), 0.0032, FRAME, false)
		_tubes[key] = made
	_join(_tubes[key])


static func _before_the_eyes(x: float) -> float:
	return -0.1020 + 4.6 * x * x


## A wire through some places, square and small.
func _wire(points: PackedVector3Array, thick: float, part: int, closed: bool) -> void:
	var count := points.size()
	var half := thick * 0.5
	for i in (count if closed else count - 1):
		var a := points[i]
		var b := points[(i + 1) % count]
		var along := (b - a).normalized()
		var up := along.cross(Vector3.BACK if absf(along.z) < 0.7 else Vector3.UP).normalized() * half
		var aside := along.cross(up).normalized() * half
		var round_it: Array[Vector3] = [up, aside, -up, -aside]
		for k in 4:
			var out := (round_it[k] + round_it[(k + 1) % 4]).normalized()
			_quad([a + round_it[k], b + round_it[k], b + round_it[(k + 1) % 4], a + round_it[(k + 1) % 4]], out, part)


## A flat pane inside a rim, to be seen from in front.
func _pane(rim: PackedVector3Array, part: int) -> void:
	for i in range(1, rim.size() - 1, 2):
		_quad([rim[0], rim[i], rim[i + 1], rim[mini(i + 2, rim.size() - 1)]], Vector3.FORWARD, part)


## Four corners that go with the head, facing `out` whichever way round they are given.
func _quad(corners: Array[Vector3], out: Vector3, part: int) -> void:
	var first := _points.size()
	for p in corners:
		_point(p, part, 1.0, TRUNK, 2.0, false)
		_normals.append(out)
	var right := (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(out) >= 0.0
	for set_of in 2:
		_faces[set_of].append_array([first, first + 1, first + 2, first, first + 2, first + 3] if right else [first, first + 2, first + 1, first, first + 3, first + 2])


## A skin over rows of `around` points, from the lowest up. `chain`: the bones the rows'
## places are along. options: "side" (-1: the row's x to the left), "in" (m nearer the
## middle), "power" (under 1: squarer), "low" and "high" (how an end is closed: "round",
## "blunt", as it is, "flat", with an edge, or "hollow", an opening with its edge turned in), "sets" (in how many of the
## three sets of triangles it is), "smooth" (eight points round in the others, and no fewer), "bumps"
## (m the points stand out unevenly), "skirt" (hung from the hips and both legs),
## "armholes" (leaves room for the sleeves), "onto" (the points its upper end goes on to).
func _tube(rows: Array, around: int, part: int, chain: Array, options: Dictionary) -> void:
	var key := hash([rows, around, part, chain, options])
	if not _tubes.has(key):
		var made := new()
		made._draw(rows, around, part, chain, options)
		made._smooth()
		if rows == BARE_ARM:
			made._even_wrist()
		_tubes[key] = made
	_join(_tubes[key])


## A shirt: the sleeves share the points round the armholes with the rest, so the shoulder
## is one slope from the neck to the arm, however the arm is held.
func _shirt(rows: Array, sleeve: Array, nearer: float) -> void:
	var key := hash([rows, sleeve, nearer])
	if not _tubes.has(key):
		var made := new()
		made._draw(rows, 16, TOP, TRUNK, {"low": "hollow", "high": "hollow", "smooth": true, "power": 0.86, "armholes": true})
		var low := 0
		while rows[low][0] < ARMHOLE[0]:
			low += 1
		var row := low * 16
		for i in 2:
			# From the front round by +X, as the points of a sleeve go.
			var rim: Array = [[13, 13, 12, 11, 11, 11, 12, 13], [1, 0, 0, 0, 1, 2, 2, 2]] if i == 0 else [[3, 3, 4, 5, 5, 5, 4, 3], [1, 2, 2, 2, 1, 0, 0, 0]]
			var onto := PackedInt32Array()
			for n in 8:
				onto.append(row + rim[1][n] * 16 + rim[0][n])
			made._draw(sleeve, 8, TOP, ARM[i], {"side": -1.0 if i == 0 else 1.0, "in": nearer, "low": "hollow", "onto": onto})
		made._smooth()
		_tubes[key] = made
	_join(_tubes[key])


func _join(tube: RefCounted) -> void:
	var first := _points.size()
	_points.append_array(tube._points)
	_normals.append_array(tube._normals)
	_uv.append_array(tube._uv)
	_uv2.append_array(tube._uv2)
	_bones.append_array(tube._bones)
	_weights.append_array(tube._weights)
	for coarse in _faces.size():
		for corner in tube._faces[coarse]:
			_faces[coarse].append(first + corner)


func _draw(rows: Array, around: int, part: int, chain: Array, options: Dictionary) -> void:
	var side: float = options.get("side", 1.0)
	var nearer: float = options.get("in", 0.0)
	var power: float = options.get("power", 1.0)
	var skirt: bool = options.get("skirt", false)
	var sets: int = options.get("sets", 3)
	var smooth: bool = options.get("smooth", false)
	var bumps: float = options.get("bumps", 0.0)
	var armholes: bool = options.get("armholes", false)
	var onto: PackedInt32Array = options.get("onto", PackedInt32Array())
	var first := _points.size()
	for row: Array in rows:
		var tilt: float = row[8] if row.size() > 8 else 0.0
		var lean: float = row[10] * side if row.size() > 10 else 0.0
		var x := 0.0 if row[1] == 0 else (float(row[1]) - nearer) * side
		for i in around:
			var turn := TAU * i / around
			var s := sin(turn)
			var c := cos(turn)
			if power < 1.0:
				s = signf(s) * pow(absf(s), power)
				c = signf(c) * pow(absf(c), power)
			var bump := bumps * sin(i * 2.4 + _points.size() * 1.7)
			s *= 1.0 + bump / row[3]
			var back: float = -c * (row[4] if c > 0.0 else row[5]) - signf(c) * bump
			_point(Vector3(x + row[3] * s, row[0] + tilt * back + lean * row[3] * s, row[2] + back), part, _shade(row), chain, row[6], skirt)
	var last := rows.size() - 1
	for coarse in sets:
		var kept := PackedInt32Array()
		for r in rows.size():
			if r == 0 or r == last or int(rows[r][7]) >= coarse:
				kept.append(first + r * around)
		var step := _step(coarse, around, smooth)
		for k in kept.size() - 1:
			var up := kept[k + 1] - kept[k]
			# (A sleeve just goes into the shirt in the sets for far off.)
			var open: bool = armholes and coarse == 0 and rows[k][0] > ARMHOLE[0] and rows[k + 1][0] < ARMHOLE[1]
			for i in range(0, around, step):
				if open and i % 8 in [3, 4]:
					continue
				var a := kept[k] + i
				var b := kept[k] + (i + step) % around
				_faces[coarse].append_array([a, b, a + up, b, b + up, a + up])
		for i in range(0, onto.size(), step):
			var a := kept[-1] + i
			var b := kept[-1] + (i + step) % around
			_faces[coarse].append_array([a, b, onto[i], b, onto[(i + step) % around], onto[i]])
	for top: bool in [false, true]:
		var kind: String = options.get("high" if top else "low", "")
		if kind == "":
			continue
		var row: Array = rows[last] if top else rows[0]
		var rim := first + (last * around if top else 0)
		var middle := Vector3.ZERO
		for i in around:
			middle += _points[rim + i] / around
		var out := 1.0 if top else -1.0
		var shade := _shade(row)
		if kind == "blunt":
			for i in range(1, around - 1):
				_faces[0].append_array([rim, rim + i, rim + i + 1] if top else [rim, rim + i + 1, rim + i])
			continue
		if kind == "round":
			# (Over a small last row nearly flat, or the crown has a point.)
			middle.y += out * minf(row[3], minf(row[4], row[5])) * (0.12 if row[3] < 0.025 else 0.28)
		else:
			# (An edge: the row again, with normals of its own.)
			if kind == "hollow":
				shade = 0.25
				middle.y -= out * 0.03
			var edge := rim
			rim = _points.size()
			for i in around:
				_point(_points[edge + i], part, shade, chain, row[6], skirt)
		var hub := _points.size()
		_point(middle, part, shade, chain, row[6], skirt)
		for coarse in sets:
			var step := _step(coarse, around, smooth)
			for i in range(0, around, step):
				var a := rim + i
				var b := rim + (i + step) % around
				_faces[coarse].append_array([a, b, hub] if top else [b, a, hub])


## How many points round a row are skipped in each of the three sets of triangles.
static func _step(coarse: int, around: int, smooth: bool) -> int:
	if coarse == 0:
		return 1
	if smooth:
		return around / 8
	return 2 if coarse == 1 or around <= 8 else around / 4


static func _shade(row: Array) -> float:
	return row[9] if row.size() > 9 else 1.0


func _point(p: Vector3, part: int, shade: float, chain: Array, along: float, skirt: bool) -> void:
	_points.append(p)
	_uv.append(Vector2(p.x, p.y))
	_uv2.append(Vector2(p.z, part + 0.05 + 0.9 * shade))
	if skirt:
		# Hips to thighs to shins, and each side with its own leg.
		var right := smoothstep(-0.09, 0.09, p.x)
		var upper := along if along <= 1.0 else 2.0 - along
		var other := 1.0 - upper
		_bones.append_array([LAP_L, LAP_R, HIPS if along <= 1.0 else DRAPE_L, HIPS if along <= 1.0 else DRAPE_R])
		_weights.append_array([upper * (1.0 - right), upper * right, other * (1.0 - right), other * right])
		return
	var low := mini(int(along), chain.size() - 2)
	var share := clampf(along - low, 0.0, 1.0)
	_bones.append_array([chain[low], chain[low + 1], 0, 0])
	_weights.append_array([1.0 - share, share, 0.0, 0.0])


## A point's normal is out of the triangles that share it, a bigger one counting for more.
func _smooth() -> void:
	_normals.resize(_points.size())
	var faces := _faces[0]
	for at in range(0, faces.size(), 3):
		var a := faces[at]
		var b := faces[at + 1]
		var c := faces[at + 2]
		var out := (_points[c] - _points[a]).cross(_points[b] - _points[a])
		_normals[a] += out
		_normals[b] += out
		_normals[c] += out
	for i in _normals.size():
		# (In the middle of an armhole there are none: that point is for far off only.)
		_normals[i] = _normals[i].normalized() if _normals[i] != Vector3.ZERO else Vector3(signf(_points[i].x), 0, 0)


## No seam where a hand goes on from an arm: the points the two share there face the same way.
func _even_wrist() -> void:
	var there := range(_points.size()).filter(func(i: int) -> bool: return is_equal_approx(_points[i].y, WRIST))
	var middle := Vector3.ZERO
	for i: int in there:
		middle += _points[i] / there.size()
	for i: int in there:
		var out := _points[i] - middle
		_normals[i] = Vector3(out.x * 1.45, 0, out.z).normalized()


func _mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	arrays[Mesh.ARRAY_INDEX] = _faces[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {COARSER[0]: _faces[1], COARSER[1]: _faces[2]})
	return mesh
