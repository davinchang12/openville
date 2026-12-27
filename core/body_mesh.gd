extends RefCounted
## The skin of a person: one mesh with one surface, bent by a skeleton, so a person is one draw.
## It is put together out of pieces that are made once and kept: the legs in what they wear, the
## top with its collar, hands, a head (core/body_head.gd) and its hair (core/body_hair.gd).
##
## There are two of everybody. From a few steps away and on it is `of`, a body light enough for
## a street full of them, with its own sets of triangles for further off. Whoever comes closer
## than that is drawn as `Near` makes them: more than twice as fine, with fingers, collars,
## lapels and locks of hair, made piece by piece while they walk up to you.
##
## A point carries what core/person.gdshader paints it by: where it is on a body standing still
## (CUSTOM0), which part of the body it belongs to, with how shaded it is by nature (UV.x: the
## part + 0.05 to 0.95), and which of the two bodies this is (UV.y: 0 from afar, 1 near, 2 what
## is worn under something open). Colours are in the person's own material, so the same mesh is
## anybody's.
##
## Measures are meters on a body 1.76 m tall that faces -Z, feet on y = 0.

const Loft := preload("res://core/loft.gd")
const Head := preload("res://core/body_head.gd")
const Hair := preload("res://core/body_hair.gd")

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
enum { SKIN, FACE, TOP, BOTTOM, HAIR, SHOE, SOLE, CLOTH, DARK, FRAME, SCALP, SLEEVE }

## How long an edge may go missing (m) before the engine draws the second and the third set of
## triangles instead of the first. On a screen 1280 wide with the game's camera that is about
## 11 and 28 m away.
const COARSER := [0.024, 0.060]

## Rows of a tube are as core/loft.gd has them; the place on the chain of bones is along TRUNK, a
## LEG or an ARM.
const PELVIS := {
	false: [
		[0.846, 0, 0.004, 0.090, 0.062, 0.078, 0.0, 0],
		[0.892, 0, 0.004, 0.148, 0.088, 0.110, 0.0, 2],
		[0.950, 0, 0.004, 0.160, 0.098, 0.117, 0.0, 1],
		[1.004, 0, 0.002, 0.153, 0.103, 0.105, 0.25, 0],
		[1.046, 0, 0.000, 0.146, 0.102, 0.096, 0.45, 2]],
	true: [
		[0.846, 0, 0.004, 0.092, 0.062, 0.082, 0.0, 0],
		[0.892, 0, 0.004, 0.156, 0.086, 0.118, 0.0, 2],
		[0.950, 0, 0.004, 0.169, 0.095, 0.124, 0.0, 1],
		[1.004, 0, 0.002, 0.155, 0.097, 0.108, 0.25, 0],
		[1.046, 0, 0.000, 0.134, 0.092, 0.092, 0.45, 2]],
}
## A trunk, close to the skin, from the hem of a shirt up to the root of the neck; the shoulders
## go up into the neck in one slope. What is worn stands off it by its "ease". The sleeves grow
## out of its sides, over the three rows from ARMHOLE on.
const TRUNKS := {
	false: [
		[0.902, 0, 0.002, 0.166, 0.106, 0.126, 0.10, 2],
		[1.000, 0, 0.002, 0.157, 0.110, 0.110, 0.30, 0],
		[1.095, 0, 0.000, 0.146, 0.107, 0.095, 0.70, 1],
		[1.205, 0, -0.002, 0.154, 0.116, 0.107, 1.0, 0],
		[1.318, 0, -0.002, 0.166, 0.123, 0.123, 1.0, 2],
		[1.385, 0, 0.000, 0.168, 0.110, 0.126, 1.0, 1],
		[1.4520, 0, 0.002, 0.148, 0.080, 0.104, 1.0, 2],
		[1.4725, 0, 0.004, 0.112, 0.066, 0.088, 1.0, 0, 0.10],
		[1.4895, 0, 0.007, 0.084, 0.0575, 0.076, 1.0, 2, 0.22],
		[1.5035, 0, 0.010, 0.0665, 0.0555, 0.0665, 1.12, 0, 0.38]],
	true: [
		[0.902, 0, 0.002, 0.174, 0.103, 0.134, 0.10, 2],
		[1.000, 0, 0.002, 0.157, 0.101, 0.112, 0.30, 0],
		[1.095, 0, 0.000, 0.123, 0.089, 0.084, 0.70, 1],
		[1.195, 0, 0.000, 0.131, 0.099, 0.096, 1.0, 0],
		[1.318, 0, 0.000, 0.146, 0.107, 0.110, 1.0, 2],
		[1.385, 0, 0.000, 0.149, 0.098, 0.114, 1.0, 1],
		[1.4500, 0, 0.002, 0.129, 0.071, 0.094, 1.0, 2],
		[1.4695, 0, 0.004, 0.097, 0.060, 0.080, 1.0, 0, 0.10],
		[1.4855, 0, 0.007, 0.073, 0.0525, 0.069, 1.0, 2, 0.22],
		[1.4985, 0, 0.010, 0.0585, 0.0500, 0.0605, 1.12, 0, 0.38]],
}
const ARMHOLE := 4
## What is worn below -> how deep it folds, against a pair of jeans.
const FOLDS_BELOW := {"slim": 0.8, "leggings": 0.3, "wide": 1.25, "cargo": 1.2, "shorts": 0.8}
const SQUARE := 0.86
## Where "ease" is measured: the hem, the waist, the chest, the armpits, the shoulders.
const EASED_AT := [0.902, 1.095, 1.318, 1.385, 1.452]

## What is worn on top. "style": how it is painted (`looks` in core/person.gdshader), "sleeves"
## (one of SLEEVES), "ease": how far it stands off the body at the hem, the waist and the chest
## (m), "hem": how high it ends, "collar", "tucked" (into the waistband), "open" (down the
## front, over a T-shirt), "as": it has the shape of that one, and only the paint is another.
const TOPS := {
	"tee": {"style": 0, "sleeves": "short", "ease": [0.016, 0.022, 0.009], "hem": 0.892, "collar": "crew"},
	"fitted": {"style": 0, "sleeves": "cap", "ease": [0.008, 0.005, 0.002], "hem": 0.915, "collar": "crew"},
	"boxy": {"style": 0, "sleeves": "wide", "ease": [0.026, 0.040, 0.018], "hem": 0.880, "collar": "crew"},
	"striped": {"style": 4, "sleeves": "short", "ease": [0.016, 0.022, 0.009], "hem": 0.892, "collar": "crew", "as": "tee"},
	"raglan": {"style": 8, "sleeves": "short", "ease": [0.016, 0.022, 0.009], "hem": 0.892, "collar": "crew", "as": "tee"},
	"printed": {"style": 16, "sleeves": "short", "ease": [0.020, 0.028, 0.012], "hem": 0.888, "collar": "crew"},
	"long_tee": {"style": 14, "sleeves": "long", "ease": [0.012, 0.016, 0.007], "hem": 0.895, "collar": "crew"},
	"tank": {"style": 9, "sleeves": "none", "ease": [0.012, 0.014, 0.002], "hem": 0.900, "collar": ""},
	"polo": {"style": 11, "sleeves": "short", "ease": [0.015, 0.020, 0.008], "hem": 0.895, "collar": "shirt"},
	"shirt": {"style": 1, "sleeves": "short", "ease": [0.018, 0.024, 0.010], "hem": 0.880, "collar": "shirt"},
	"long_shirt": {"style": 1, "sleeves": "long", "ease": [0.014, 0.018, 0.009], "hem": 0.880, "collar": "shirt"},
	"rolled": {"style": 1, "sleeves": "rolled", "ease": [0.018, 0.024, 0.010], "hem": 0.880, "collar": "shirt"},
	"smart": {"style": 1, "sleeves": "long", "ease": [0.006, 0.014, 0.008], "hem": 0.0, "collar": "shirt", "tucked": true},
	"batik": {"style": 19, "sleeves": "short", "ease": [0.018, 0.024, 0.010], "hem": 0.880, "collar": "shirt", "as": "shirt"},
	"batik_long": {"style": 19, "sleeves": "long", "ease": [0.014, 0.018, 0.009], "hem": 0.880, "collar": "shirt", "as": "long_shirt"},
	"batik_blouse": {"style": 19, "sleeves": "long", "ease": [0.010, 0.020, 0.006], "hem": 0.0, "collar": "shirt", "tucked": true, "as": "blouse"},
	"koko": {"style": 20, "sleeves": "long", "ease": [0.012, 0.016, 0.007], "hem": 0.895, "collar": "band", "as": "long_tee"},
	"dungarees": {"style": 23, "sleeves": "long", "ease": [0.006, 0.014, 0.008], "hem": 0.0, "collar": "shirt", "tucked": true, "as": "smart"},
	"plaid": {"style": 17, "sleeves": "rolled", "ease": [0.020, 0.028, 0.012], "hem": 0.876, "collar": "shirt"},
	"palm": {"style": 7, "sleeves": "wide", "ease": [0.028, 0.040, 0.016], "hem": 0.880, "collar": "camp"},
	"blouse": {"style": 1, "sleeves": "long", "ease": [0.010, 0.020, 0.006], "hem": 0.0, "collar": "shirt", "tucked": true},
	"sweater": {"style": 14, "sleeves": "thick", "ease": [0.012, 0.026, 0.013], "hem": 0.900, "collar": "roll", "gathered": true},
	"ride_jacket": {"style": 21, "sleeves": "thick", "ease": [0.012, 0.026, 0.013], "hem": 0.900, "collar": "roll", "gathered": true, "as": "sweater"},
	"hoodie": {"style": 10, "sleeves": "thick", "ease": [0.018, 0.036, 0.018], "hem": 0.895, "collar": "hood", "gathered": true},
	"jacket": {"style": 2, "sleeves": "thick", "ease": [0.014, 0.030, 0.017], "hem": 0.930, "collar": "crew_open", "open": true, "gathered": true},
	"denim_jacket": {"style": 18, "sleeves": "thick", "ease": [0.012, 0.026, 0.016], "hem": 0.935, "collar": "shirt_open", "open": true},
	"blazer": {"style": 2, "sleeves": "long", "ease": [0.024, 0.022, 0.018], "hem": 0.845, "collar": "lapel", "open": true},
	"suit": {"style": 22, "sleeves": "long", "ease": [0.024, 0.022, 0.018], "hem": 0.845, "collar": "lapel", "open": true, "as": "blazer"},
	"open_shirt": {"style": 17, "sleeves": "rolled", "ease": [0.030, 0.036, 0.016], "hem": 0.872, "collar": "shirt_open", "open": true},
	"work_vest": {"style": 12, "sleeves": "short", "ease": [0.020, 0.030, 0.016], "hem": 0.890, "collar": "crew"},
	"dress": {"style": 0, "sleeves": "cap", "ease": [0.004, 0.004, 0.002], "hem": 0.0, "collar": "", "tucked": true},
	"sun_dress": {"style": 9, "sleeves": "none", "ease": [0.004, 0.004, 0.002], "hem": 0.0, "collar": "", "tucked": true},
	"tunic": {"style": 0, "sleeves": "long", "ease": [0.012, 0.020, 0.010], "hem": 0.0, "collar": "", "tucked": true},
	"uniform": {"style": 3, "sleeves": "short", "ease": [0.006, 0.012, 0.010], "hem": 0.0, "collar": "shirt", "tucked": true},
	"uniform_long": {"style": 3, "sleeves": "long", "ease": [0.006, 0.014, 0.008], "hem": 0.0, "collar": "shirt", "tucked": true, "as": "smart"},
	"scrubs": {"style": 5, "sleeves": "wide", "ease": [0.018, 0.026, 0.012], "hem": 0.895, "collar": ""},
	"coat": {"style": 6, "sleeves": "thick", "ease": [0.034, 0.044, 0.028], "hem": 0.860, "collar": "roll"},
	"bare": {"style": 13, "sleeves": "none", "ease": [0.0, 0.0, 0.0], "hem": 0.0, "collar": "", "tucked": true},
}

const TROUSERS := [
	[0.052, 0.096, 0.002, 0.053, 0.068, 0.058, 2.45, 2],
	[0.210, 0.095, 0.004, 0.049, 0.052, 0.057, 2.0, 1],
	[0.350, 0.094, 0.005, 0.055, 0.053, 0.067, 2.0, 0],
	[0.440, 0.093, 0.000, 0.056, 0.061, 0.061, 1.8, 1],
	[0.490, 0.093, 0.000, 0.058, 0.066, 0.058, 1.5, 2],
	[0.545, 0.093, 0.000, 0.062, 0.069, 0.063, 1.15, 0],
	[0.700, 0.091, 0.000, 0.076, 0.085, 0.084, 1.0, 1],
	[0.830, 0.090, 0.002, 0.086, 0.096, 0.108, 0.85, 0],
	[0.900, 0.086, 0.004, 0.082, 0.098, 0.119, 0.5, 2]]
## How else trousers are cut: how much wider (m) at the ankle, the calf, the knee and the thigh.
const LEG_CUTS := {"trousers": [0.0, 0.0, 0.0, 0.0], "slim": [-0.013, -0.009, -0.008, -0.004], "wide": [0.022, 0.018, 0.012, 0.005], "cargo": [0.004, 0.012, 0.010, 0.006], "tunic": [-0.006, -0.004, -0.003, 0.0], "leggings": [-0.019, -0.012, -0.011, -0.007]}
const CUT_AT := [0.052, 0.300, 0.490, 0.700]
## Where a leg goes into the hips: under a hem, or in sight up to the belt.
const LEG_UNDER := [[0.950, 0.078, 0.004, 0.050, 0.070, 0.082, 0.15, 0]]
const LEG_TUCKED := [
	[0.955, 0.085, 0.004, 0.082, 0.104, 0.121, 0.2, 0],
	[1.010, 0.078, 0.002, 0.072, 0.096, 0.097, 0.1, 0]]
const SHORTS := [
	[0.535, 0.097, 0.000, 0.090, 0.095, 0.090, 1.1, 2],
	[0.690, 0.093, 0.000, 0.087, 0.094, 0.094, 1.0, 0],
	[0.830, 0.090, 0.002, 0.088, 0.098, 0.110, 0.85, 1],
	[0.900, 0.086, 0.004, 0.083, 0.099, 0.119, 0.5, 2]]
const BARE_LEG := [
	[0.060, 0.096, 0.004, 0.031, 0.036, 0.040, 2.6, 2],
	[0.110, 0.095, 0.004, 0.031, 0.035, 0.040, 2.1, 0],
	[0.210, 0.095, 0.007, 0.037, 0.037, 0.046, 2.0, 1],
	[0.345, 0.094, 0.010, 0.049, 0.043, 0.063, 2.0, 0],
	[0.440, 0.093, 0.004, 0.045, 0.049, 0.050, 1.8, 1],
	[0.490, 0.093, 0.000, 0.048, 0.057, 0.047, 1.5, 2],
	[0.540, 0.093, 0.000, 0.052, 0.057, 0.053, 1.2, 0],
	[0.640, 0.093, 0.000, 0.062, 0.067, 0.066, 1.0, 1]]
## What a skirt hides of a leg, slim so that it stays hidden at a run.
const LEG_IN_SKIRT := [
	[0.540, 0.095, 0.006, 0.044, 0.046, 0.050, 1.2, 0],
	[0.640, 0.098, 0.008, 0.042, 0.042, 0.050, 1.0, 1]]
const SKIRTS := {
	"skirt": [
		[0.515, 0, 0.004, 0.210, 0.158, 0.166, 1.0, 2],
		[0.660, 0, 0.004, 0.202, 0.146, 0.157, 1.0, 1],
		[0.800, 0, 0.004, 0.191, 0.130, 0.147, 0.85, 0],
		[0.895, 0, 0.004, 0.182, 0.115, 0.139, 0.45, 1],
		[0.965, 0, 0.003, 0.170, 0.103, 0.124, 0.12, 0],
		[1.050, 0, 0.000, 0.129, 0.089, 0.088, 0.2, 2]],
	"long_skirt": [
		[0.100, 0, 0.004, 0.222, 0.176, 0.188, 1.95, 2],
		[0.300, 0, 0.004, 0.209, 0.162, 0.174, 1.85, 0],
		[0.490, 0, 0.004, 0.201, 0.153, 0.164, 1.45, 1],
		[0.660, 0, 0.004, 0.196, 0.144, 0.158, 1.0, 0],
		[0.800, 0, 0.004, 0.188, 0.128, 0.147, 0.85, 1],
		[0.895, 0, 0.004, 0.180, 0.112, 0.138, 0.45, 0],
		[0.965, 0, 0.003, 0.168, 0.102, 0.122, 0.12, 0],
		[1.050, 0, 0.000, 0.129, 0.089, 0.088, 0.2, 2]],
	# (The lower part of something long, over trousers.)
	"tunic": [
		[0.690, 0, 0.004, 0.204, 0.142, 0.156, 1.0, 2],
		[0.800, 0, 0.004, 0.194, 0.131, 0.149, 0.85, 1],
		[0.895, 0, 0.004, 0.184, 0.118, 0.142, 0.45, 0],
		[0.965, 0, 0.003, 0.174, 0.110, 0.128, 0.12, 1],
		[1.050, 0, 0.000, 0.141, 0.100, 0.098, 0.2, 2]],
}
const SOLE_ROWS := [
	[0.000, 0.098, -0.056, 0.042, 0.128, 0.128, 3.0, 1],
	[0.014, 0.098, -0.056, 0.047, 0.137, 0.135, 3.0, 0],
	[0.030, 0.098, -0.056, 0.047, 0.137, 0.135, 3.0, 2]]
const SHOE_ROWS := [
	[0.026, 0.098, -0.056, 0.0445, 0.132, 0.131, 3.0, 2],
	[0.052, 0.098, -0.052, 0.0445, 0.121, 0.127, 3.0, 0],
	[0.080, 0.097, -0.022, 0.0410, 0.088, 0.096, 3.0, 1],
	[0.108, 0.096, 0.006, 0.0375, 0.050, 0.056, 2.8, 2]]
## Up to where they join the shirt (rows leaning outwards, by the last number).
const INTO_SHIRT := [
	[1.3110, 0.1998, 0.000, 0.0478, 0.058, 0.061, 0.97, 0, 0.0, 1.0, 0.71],
	[1.3405, 0.1965, 0.000, 0.0395, 0.058, 0.061, 0.80, 2, 0.0, 1.0, 1.28],
	[1.3618, 0.1880, 0.000, 0.0260, 0.056, 0.060, 0.55, 0, 0.0, 1.0, 2.38],
	[1.3768, 0.1765, 0.001, 0.0095, 0.053, 0.057, 0.30, 0, 0.0, 1.0, 7.00]]
const SLEEVES := {
	"short": [
		[1.212, 0.2020, 0.000, 0.0555, 0.0660, 0.0680, 1.0, 2],
		[1.262, 0.2008, 0.000, 0.0505, 0.0612, 0.0632, 1.0, 0]],
	"cap": [
		[1.262, 0.2010, 0.000, 0.0500, 0.0590, 0.0605, 1.0, 2],
		[1.285, 0.2005, 0.000, 0.0480, 0.0578, 0.0598, 1.0, 0]],
	"wide": [
		[1.170, 0.2060, 0.000, 0.0660, 0.0760, 0.0780, 1.15, 2],
		[1.250, 0.2025, 0.000, 0.0560, 0.0670, 0.0690, 1.0, 0]],
	"none": [
		[1.170, 0.2000, 0.000, 0.0395, 0.0430, 0.0440, 1.2, 2],
		[1.240, 0.2000, 0.000, 0.0445, 0.0500, 0.0500, 1.0, 0]],
	"rolled": [
		[1.075, 0.2005, 0.000, 0.0490, 0.0540, 0.0510, 1.92, 2],
		[1.105, 0.2005, 0.000, 0.0500, 0.0550, 0.0530, 1.8, 0],
		[1.135, 0.2000, 0.000, 0.0465, 0.0510, 0.0545, 1.5, 2],
		[1.170, 0.2000, 0.000, 0.0475, 0.0510, 0.0540, 1.2, 0],
		[1.245, 0.2000, 0.000, 0.0495, 0.0575, 0.0595, 1.0, 1]],
	"long": [
		[0.893, 0.200, -0.004, 0.0325, 0.0395, 0.0375, 2.0, 2],
		[1.050, 0.200, -0.002, 0.0455, 0.0505, 0.0455, 1.97, 1],
		[1.105, 0.200, 0.000, 0.0445, 0.049, 0.047, 1.8, 0],
		[1.135, 0.200, 0.000, 0.0420, 0.046, 0.050, 1.5, 2],
		[1.170, 0.200, 0.000, 0.0445, 0.048, 0.051, 1.2, 0],
		[1.245, 0.200, 0.000, 0.0485, 0.056, 0.058, 1.0, 1]],
	"thick": [
		[0.890, 0.200, -0.004, 0.0330, 0.0400, 0.0380, 2.0, 2],
		[0.930, 0.200, -0.004, 0.0430, 0.0500, 0.0470, 2.0, 0],
		[1.050, 0.200, -0.002, 0.0480, 0.0535, 0.0490, 1.97, 1],
		[1.105, 0.200, 0.000, 0.0475, 0.0525, 0.0510, 1.8, 0],
		[1.135, 0.200, 0.000, 0.0450, 0.0495, 0.0545, 1.5, 2],
		[1.170, 0.200, 0.000, 0.0470, 0.0515, 0.0550, 1.2, 0],
		[1.245, 0.200, 0.000, 0.0505, 0.0585, 0.0605, 1.0, 1]],
}
## Whose arm is seen below the sleeve, up to where (rows of BARE_ARM from the wrist).
const SEEN_ARM := {"short": 7, "cap": 7, "wide": 7, "none": 6, "rolled": 4}
## Where a hand goes on from an arm (the two have a row of points there, in the same places).
const WRIST := 0.888
const BARE_ARM := [
	[WRIST, 0.200, -0.004, 0.0240, 0.0300, 0.0280, 2.0, 2],
	[0.950, 0.200, -0.003, 0.0305, 0.037, 0.033, 2.0, 0],
	[1.045, 0.201, -0.002, 0.0425, 0.047, 0.041, 1.97, 1],
	[1.105, 0.200, 0.000, 0.0390, 0.044, 0.039, 1.8, 0],
	[1.135, 0.200, 0.000, 0.0365, 0.039, 0.042, 1.5, 2],
	[1.170, 0.200, 0.000, 0.0390, 0.042, 0.043, 1.2, 0],
	[1.270, 0.200, 0.000, 0.0445, 0.050, 0.048, 1.0, 1]]
## The palm, from the knuckles to the wrist, the back of the hand outward.
const PALM := [
	[0.800, 0.1955, -0.015, 0.0118, 0.0405, 0.0365, 2.0, 0],
	[0.844, 0.1972, -0.010, 0.0172, 0.0420, 0.0365, 2.0, 0],
	[WRIST, 0.2000, -0.004, 0.0240, 0.0300, 0.0280, 2.0, 0]]
## The four fingers, the first one ahead: how far along the hand each is (z), how far down its
## tip, how thick it is, and how far it is bent as it hangs (m in from the back of the hand).
const FINGERS := [[-0.0430, 0.729, 0.0098, 0.018], [-0.0240, 0.720, 0.0103, 0.023], [-0.0052, 0.727, 0.0098, 0.028], [0.0125, 0.744, 0.0086, 0.030]]
## Out from the palm's edge and across in front of it.
const THUMB := [
	[0.782, 0.1690, -0.0545, 0.0072, 0.0078, 0.0078, 2.35, 0],
	[0.800, 0.1740, -0.0595, 0.0098, 0.0104, 0.0100, 2.25, 0],
	[0.826, 0.1840, -0.0560, 0.0110, 0.0124, 0.0118, 2.10, 0],
	[0.866, 0.1985, -0.0220, 0.0095, 0.0110, 0.0110, 2.0, 0]]
const BELT := [
	[1.008, 0, 0.001, 0.163, 0.113, 0.114, 0.28, 2],
	[1.050, 0, 0.000, 0.159, 0.112, 0.106, 0.45, 1]]
const HOLSTER := [
	[0.870, 0.182, 0.010, 0.014, 0.026, 0.026, 0.1, 0],
	[0.960, 0.184, 0.012, 0.018, 0.036, 0.034, 0.1, 0],
	[1.030, 0.176, 0.012, 0.018, 0.034, 0.034, 0.3, 0]]

const TRUNK := [HIPS, SPINE, HEAD]
const LEG := [[HIPS, THIGH_L, SHIN_L, FOOT_L], [HIPS, THIGH_R, SHIN_R, FOOT_R]]
const ARM := [[SPINE, ARM_L, FORE_L, FINGERS_L, TIPS_L], [SPINE, ARM_R, FORE_R, FINGERS_R, TIPS_R]]
const LAP := [HIPS, LAP_L, LAP_R, DRAPE_L, DRAPE_R]
## A woman's arms are nearer to her middle by this much (m).
const NARROWER := 0.019
const PLAIN := {"woman": false, "legs": "trousers", "top": "tee", "head": "short"}

static var _meshes: Dictionary = {}
static var _skins: Dictionary = {}
static var _pieces: Dictionary = {}


## Where the joints are (m, feet at 0) for a man's or a woman's frame.
static func joints(woman: bool) -> PackedVector3Array:
	var shoulder := SHOULDER.x - NARROWER if woman else SHOULDER.x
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


## Whether what they wear hangs from the hips and both legs: they have the bones for it, then.
static func hangs(legs: String) -> bool:
	return SKIRTS.has(legs)


## What tops and legs are made of (core/person.gdshader `cloth`); what is not here is smooth.
const STUFF := {"denim_jacket": 1, "blazer": 1, "suit": 1, "batik": 3, "batik_long": 3, "batik_blouse": 3, "koko": 3, "dungarees": 1, "coat": 1, "sweater": 2, "polo": 2, "shirt": 3, "long_shirt": 3, "rolled": 3, "smart": 3, "plaid": 3, "palm": 3, "blouse": 3, "open_shirt": 3, "uniform": 3, "uniform_long": 3, "jacket": 4,
	"trousers": 1, "slim": 1, "wide": 1, "cargo": 1, "shorts": 1, "skirt": 3, "long_skirt": 3}


## How deep a top folds: the more the further it stands off the body, and a thick one less.
static func folds(top: String) -> float:
	var how: Dictionary = TOPS[top]
	if how["style"] == 13:
		return 0.0
	return clampf(0.45 + float(how["ease"][1]) * 28.0, 0.4, 1.25) * (0.75 if how["sleeves"] == "thick" else 1.0)


# --- Put together ------------------------------------------------------------------------------

## The mesh of someone dressed like this, as they are from a few steps away on, built the first
## time anyone is. how:
##   "woman"
##   "legs"   trousers, slim, wide, cargo, leggings, shorts, skirt, long_skirt, tunic
##   "top"    one of TOPS
##   "head"   their hair (core/body_hair.gd STYLES), "shaved" or "hijab"
##   "hat"    one of core/body_head.gd HATS: hair only comes out from under it
##   "glasses" one of its LENSES, "dark": sunglasses
##   "belt"   an officer's, with what is carried on it
##   "sandals"
##   "bag"    one of BAGS
##   "beard" (over 0.85 it stands out), "face" (which of its CASTS): only seen close by
static func of(how: Dictionary) -> ArrayMesh:
	var key := _key(how, false)
	if not _meshes.has(key):
		var whole := Loft.new()
		for one: Array in _list(how, false):
			whole.add(_piece(one))
		_meshes[key] = whole.mesh(COARSER)
		_far.append(key)
		if _far.size() > FAR_KEPT:
			_meshes.erase(_far.pop_front())
	return _meshes[key]


static func _shape(top: String) -> String:
	return TOPS[top].get("as", top)


static func _key(how: Dictionary, near: bool) -> String:
	var out := "near" if near else "far"
	for part: String in ["woman", "legs", "top", "head", "hat", "sandals", "bag"]:
		out += " %s" % (how.get(part, "") if part != "top" else _shape(how["top"]))
	if how.get("glasses", "") != "":
		out += " %s %s" % [how["glasses"], how.get("dark", false)]
	if how.get("belt", false):
		out += " belt"
	if near:
		out += " %s %d" % [float(how.get("beard", 0.0)) > 0.85, int(how.get("face", 0)) % (Head.CASTS[how["woman"]] as Array).size()]
	return out


## What a body dressed like this is made of: [a function here, what it is asked for].
static func _list(how: Dictionary, near: bool) -> Array:
	var woman: bool = how["woman"]
	var legs: String = how["legs"]
	var top := _shape(how["top"])
	var head: String = how["head"]
	var hat := String(how.get("hat", ""))
	var tucked: bool = TOPS[top].get("tucked", false) or hangs(legs)
	var belt: bool = how.get("belt", false)
	var out := [
		["_legs", woman, legs, tucked, near],
		["_feet", bool(how.get("sandals", false)), near],
		["_arms", woman, String(TOPS[top]["sleeves"]), near],
		["_hands", woman, near],
		["_top", woman, top, tucked, near],
		["_face", woman, int(how.get("face", 0)) % (Head.CASTS[woman] as Array).size() if near else 0, head in ["shaved", "thin"] and hat == "", hat != "" or head == "hijab", near]]
	if belt:
		out.append(["_belt", near])
	if how.get("bag", "") != "":
		out.append(["_bag", woman, top, String(how["bag"]), near])
	var collar: String = TOPS[how["top"]]["collar"]
	if near and collar != "" and head != "hijab":
		out.append(["_collar", woman, top, collar])
	if head == "hijab":
		out.append(["_scarf", near])
	else:
		if near or not head in ["bob", "long", "waves", "bangs", "ringlets", "braids"]:
			out.append(["_ears", near])
		if head != "shaved":
			out.append_array(Hair.pieces(head, hat != "", near))
	if hat != "":
		out.append(["_hat", hat, near])
	if near and float(how.get("beard", 0.0)) > 0.85:
		out.append(["_beard"])
	if how.get("glasses", "") != "":
		out.append(["_glasses", String(how["glasses"]), bool(how.get("dark", false)), near])
	# (What is outermost is drawn first: what it hides is not painted then.)
	out.reverse()
	return out


static func _piece(one: Array) -> RefCounted:
	var key := str(one)
	if not _pieces.has(key):
		_pieces[key] = _make(one)
		if _pieces[key].note > 0.0:
			_fine.append(key)
			if _fine.size() > PIECES_KEPT:
				_pieces.erase(_fine.pop_front())
	return _pieces[key]


static func _make(one: Array) -> RefCounted:
	match one[0]:
		"_legs":
			return _legs(one[1], one[2], one[3], one[4])
		"_feet":
			return _feet(one[1], one[2])
		"_arms":
			return _arms(one[1], one[2], one[3])
		"_hands":
			return _hands(one[1], one[2])
		"_top":
			return _top(one[1], one[2], one[3], one[4])
		"_face":
			return Head.face(one[1], one[2], one[3], one[4], one[5], FACE)
		"_belt":
			return _belt(one[1])
		"_bag":
			return _bag(one[1], one[2], one[3], one[4])
		"_collar":
			return _collar(one[1], one[2], one[3])
		"_scarf":
			return Head.scarf(one[1], CLOTH)
		"_ears":
			return Head.ears(one[1], SKIN)
		"_locks":
			return Hair.piece(one[1], one[2], one[3], one[4], HAIR)
		"_cap":
			return Hair.cap(one[1], one[2], one[3], one[4], SCALP)
		"_fall":
			return Hair.fall(one[1], HAIR)
		"_hat":
			return Head.hat(one[1], one[2], CLOTH, DARK)
		"_beard":
			return Hair.beard(HAIR)
	return Head.glasses(one[1], one[2], one[3], FRAME, DARK)


## Somebody seen close by, made a piece at a time (`begin`, `go_on`).
class Near:
	var mesh: ArrayMesh
	var key: String
	var left: Array
	var whole := Loft.new()


static func begin(how: Dictionary) -> Near:
	var out := Near.new()
	out.key = _key(how, true)
	out.mesh = _meshes.get(out.key)
	if out.mesh == null:
		out.left = _list(how, true)
	return out


## The next piece of them. True: that was all, and `mesh` is there.
static func go_on(one: Near) -> bool:
	if one.mesh:
		return true
	# (What is kept from before takes no time: go on to one that does.)
	while not one.left.is_empty():
		var piece: Array = one.left.pop_front()
		var had: bool = _pieces.has(str(piece))
		one.whole.add(_piece(piece))
		if not had and not one.left.is_empty():
			return false
	one.mesh = one.whole.mesh([])
	_meshes[one.key] = one.mesh
	_near.append(one.key)
	while _near.size() > NEAR_KEPT:
		_meshes.erase(_near.pop_front())
	return true


## So many bodies are kept for whoever is dressed as one was, and so many pieces of those close
## by. (Who is wearing one keeps it too.)
const NEAR_KEPT := 24
const FAR_KEPT := 160
const PIECES_KEPT := 140
static var _near: Array[String] = []
static var _far: Array[String] = []
static var _fine: Array[String] = []


## All of them there, now: for a picture, a mirror, a test.
static func near(how: Dictionary) -> ArrayMesh:
	var one := begin(how)
	while not go_on(one):
		pass
	return one.mesh


## Pieces that are needed again and again, made while there is time (core/made_ready.gd), until
## `until` (µs): all that people have from afar, and what everybody has close by. True: they are
## all there.
static func make_next(until: int) -> bool:
	if not _listed:
		_listed = true
		var seen := {}
		for woman: bool in [false, true]:
			var how := {"woman": woman, "legs": "trousers", "top": "tee", "head": "short"}
			var some: Array[Dictionary] = []
			for top: String in TOPS:
				some.append(how.merged({"top": top}, true))
			for legs: String in LEG_CUTS.keys() + ["shorts"] + SKIRTS.keys():
				some.append(how.merged({"legs": legs}, true))
			for head: String in Hair.STYLES.keys() + ["shaved", "hijab"]:
				some.append(how.merged({"head": head}, true))
			for hat: String in Head.HATS:
				some.append(how.merged({"hat": hat}, true))
			for one in some:
				for piece: Array in _list(one, false):
					seen[str(piece)] = piece
			for legs: String in ["trousers", "slim", "shorts"]:
				seen[str(["_legs", woman, legs, false, true])] = ["_legs", woman, legs, false, true]
			seen[str(["_feet", false, true])] = ["_feet", false, true]
			seen[str(["_hands", woman, true])] = ["_hands", woman, true]
			for k in (Head.CASTS[woman] as Array).size():
				var face := ["_face", woman, k, false, false, true]
				seen[str(face)] = face
		_to_make = seen.values()
	while not _to_make.is_empty() and Time.get_ticks_usec() < until:
		_piece(_to_make.pop_front())
	return _to_make.is_empty()


static var _to_make: Array = []
static var _listed := false


# --- The bend ------------------------------------------------------------------------------------

## The bend of the body for someone of this frame and weight (-1 slight, 1 heavy), so broad in the
## shoulders (-1 to 1) and with a head of this shape (wider, longer to the back: -1 to 1): the
## same mesh made narrower or wider about its bones. `bones`: ALL for a skirt, BARE otherwise.
static func skin(woman: bool, weight: float, bones: int, broad := 0.0, head := Vector2.ZERO) -> Skin:
	var key := "%s %d %d %d %d %d" % [woman, bones, roundi(clampf(weight, -1.0, 1.0) * 6.0), roundi(clampf(broad, -1.0, 1.0) * 4.0), roundi(head.x * 3.0), roundi(head.y * 3.0)]
	if not _skins.has(key):
		var w := roundi(clampf(weight, -1.0, 1.0) * 6.0) / 6.0
		var b := roundi(clampf(broad, -1.0, 1.0) * 4.0) / 4.0
		var wide := {HIPS: Vector2(0.09, 0.13), SPINE: Vector2(0.08, 0.17), HEAD: Vector2(0.02, 0.02), THIGH_L: Vector2(0.14, 0.14),
				SHIN_L: Vector2(0.09, 0.10), ARM_L: Vector2(0.17, 0.17), FORE_L: Vector2(0.11, 0.11), FINGERS_L: Vector2(0.09, 0.09), TIPS_L: Vector2(0.09, 0.09), FOOT_L: Vector2.ZERO, LAP_L: Vector2(0.12, 0.12), DRAPE_L: Vector2(0.10, 0.11)}
		var at := joints(woman)
		var limb := 0.90 if woman else 1.0
		var made := Skin.new()
		for bone in bones:
			var more: Vector2 = wide.get(bone, wide.get(bone - 1, Vector2.ZERO))
			var size := Vector3(1.0 + more.x * w, 1.0, 1.0 + more.y * w)
			if bone >= ARM_L and bone < BARE:
				size *= Vector3(limb, 1.0, limb) * Vector3(1.0 + 0.08 * b, 1.0, 1.0 + 0.08 * b)
			elif bone == SPINE:
				size.x *= 1.0 + 0.05 * b
			elif bone == HEAD:
				size = Vector3(1.075 + 0.035 * head.x, 1.07, 1.06 + 0.03 * head.y)
			made.add_bind(bone, Transform3D(Basis.from_scale(size), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -at[bone]))
		_skins[key] = made
	return _skins[key]


# --- The pieces ------------------------------------------------------------------------------------

static func _begun(near: bool) -> Loft:
	var out := Loft.new()
	out.note = 1.0 if near else 0.0
	return out


## What stands between the numbers of `sizes`, each at one of `at`.
static func _along(y: float, at: Array, sizes: Array) -> float:
	for k in range(1, at.size()):
		if y <= at[k]:
			return lerpf(sizes[k - 1], sizes[k], clampf((y - float(at[k - 1])) / (float(at[k]) - float(at[k - 1])), 0.0, 1.0))
	return sizes[-1]


static func _legs(woman: bool, legs: String, tucked: bool, near: bool) -> Loft:
	var out := _begun(near)
	var skirt := legs == "skirt" or legs == "long_skirt"
	# (No finer than it is seen to be: under a shirt there is nothing of it to be seen.)
	var fine := near and tucked and legs != "tunic"
	var seat: Array[Vector2i] = []  # (from which point to which it has something of it)
	if hangs(legs):
		var rows: Array = SKIRTS[legs]
		out.tube(Loft.finer(rows) if near else rows, 32 if near else 16, TOP if legs == "tunic" else BOTTOM, [], {"low": "hollow" if near else "", "lap": LAP, "least": 8, "power": 0.92})
		if near:
			_flutes(out, rows[0][0], 0.055 if legs == "skirt" else 0.040 if legs == "tunic" else 0.030)
	if not skirt:
		# (Under a shirt that hangs over it, no further than out of sight.)
		var hips: Array = PELVIS[woman].duplicate(true) if tucked and legs != "tunic" else (PELVIS[woman] as Array).slice(0, 3 if legs == "tunic" else 4).duplicate(true)
		if not tucked or legs == "tunic":
			for row: Array in hips:
				for k in [3, 4, 5]:
					row[k] *= 0.955
		var first := out.points.size()
		out.tube(Loft.finer(hips) if fine else hips, 24 if fine else 16 if near else 12, BOTTOM, TRUNK, {"low": "round", "least": 6, "power": SQUARE})
		seat.append(Vector2i(first, out.points.size()))
	for i in 2:
		var limb := {"side": -1.0 if i == 0 else 1.0}
		if LEG_CUTS.has(legs):
			var rows: Array = []
			for given: Array in TROUSERS:
				var more := _along(given[0], CUT_AT, LEG_CUTS[legs]) if given[0] < 0.70 else float(LEG_CUTS[legs][3]) * clampf((0.90 - float(given[0])) / 0.2, 0.0, 1.0)
				rows.append([given[0], given[1], given[2], given[3] + more, given[4] + more, given[5] + more, given[6], given[7]])
			if not near:
				rows = Loft.fewer(rows)
				if legs in ["slim", "leggings"]:
					rows[0][0] = 0.096  # (over the shoe, and not into it)
			else:
				# (A thigh is a plain shape: nothing between its rows.)
				rows = Loft.finer(rows).filter(func(row: Array) -> bool: return row[0] < 0.55 or int(row[7]) > 0 or is_equal_approx(row[0], 0.830))
				if legs != "leggings":
					# (They break over the shoe.)
					for ring: Array in [[0.080, 0.0045], [0.105, -0.003], [0.132, 0.0035], [0.162, -0.002]]:
						var row: Array = Loft.full(TROUSERS[0]).duplicate()
						var on := (float(ring[0]) - 0.052) / 0.158
						for k in [3, 4, 5]:
							row[k] = lerpf(TROUSERS[0][k], TROUSERS[1][k], on) + _along(ring[0], CUT_AT, LEG_CUTS[legs]) + float(ring[1])
						row[0] = ring[0]
						row[2] = lerpf(TROUSERS[0][2], TROUSERS[1][2], on)
						row[6] = lerpf(2.45, 2.0, minf(1.0, on * 1.4))
						row[8] = 0.10 * signf(ring[1])
						rows.append(row)
					rows = rows.filter(func(row: Array) -> bool: return not (row[0] > 0.10 and row[0] < 0.17 and row[7] == 0 and absf(float(row[8])) < 0.05))
					rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
				if legs in ["slim", "leggings"]:
					rows = rows.filter(func(row: Array) -> bool: return row[0] == 0.052 or row[0] > 0.12)
					rows[0][0] = 0.096
			var up: Array = LEG_TUCKED if tucked and legs != "tunic" else LEG_UNDER
			var first := out.points.size()
			out.tube(rows + up, 13 if near else 8, BOTTOM, LEG[i], limb.merged({"low": "hollow"}))
			seat.append(Vector2i(first + 13 * (rows.size() - 3), first + 13 * (rows.size() + up.size())))
			if legs == "cargo":
				out.swell(first, Vector3(0.178, 0.660, 0.004), Vector3(0.030, 0.075, 0.060), Vector3(0.016, 0, 0))
		else:
			# (No more of a leg than is seen, and a little way in under the hem.)
			var bare := BARE_LEG.duplicate()
			if legs == "long_skirt":
				bare = bare.slice(0, 4)
			elif legs == "skirt":
				bare = bare.slice(0, 6) + LEG_IN_SKIRT
			out.tube(Loft.finer(bare) if near else Loft.fewer(bare), 12 if near else 8, SKIN, LEG[i], limb)
			if legs == "shorts":
				var cloth: Array = SHORTS + LEG_UNDER
				out.tube(Loft.finer(cloth) if near else cloth, 16 if near else 10, BOTTOM, LEG[i], limb.merged({"low": "hollow"}))
	if not skirt:
		out.swell(0, Vector3(0.075, 0.905, 0.105), Vector3(0.060, 0.070, 0.060), Vector3(0, 0, 0.010 if woman else 0.006))
	out.smooth()
	if near and not skirt and legs != "tunic":
		# (One seat, and not two legs put into something: there the light goes over them as over one.)
		for some in seat:
			for i in range(some.x, some.y):
				var p := out.points[i]
				var share := 0.8 * smoothstep(0.80, 0.90, p.y) * smoothstep(1.03, 0.97, p.y)
				out.normals[i] = out.normals[i].lerp(Vector3(p.x / 0.0290, 0.0, p.z / 0.0135).normalized(), share).normalized()
	return out


## A hem that hangs in flutes: the lower, the deeper.
static func _flutes(out: Loft, hem: float, deep: float) -> void:
	for i in out.points.size():
		var p := out.points[i]
		var low := clampf((0.93 - p.y) / maxf(0.93 - hem, 0.01), 0.0, 1.0)
		if low > 0.0:
			var round_it := atan2(p.x, -p.z)
			var wave := sin(round_it * 9.0 + 0.7 * sin(round_it * 2.0)) * low * low
			var by := 1.0 + deep * wave
			out.points[i] = Vector3(p.x * by, p.y, p.z * by)


static func _feet(sandals: bool, near: bool) -> Loft:
	var out := _begun(near)
	for i in 2:
		var limb := {"side": -1.0 if i == 0 else 1.0, "power": 0.86}
		var first := out.points.size()
		out.tube((SOLE_ROWS if near else [SOLE_ROWS[0], SOLE_ROWS[2]]) if not sandals or not near else SOLE_ROWS.slice(0, 2), 14 if near else 8, SOLE, LEG[i], limb.merged({"low": "flat" if near else "", "high": "flat" if sandals and near else "", "sets": 2}))
		if sandals and near:
			var foot: Array = []
			for row: Array in SHOE_ROWS:
				foot.append([row[0] - 0.010, row[1], row[2] - 0.002, row[3] * 0.88, row[4] * 0.92, row[5] * 0.92, row[6], row[7]])
			out.tube(Loft.finer(foot), 16, SKIN, LEG[i], limb.merged({"high": "round"}))
			for strap: Array in [[-0.115, 0.0425, 0.046, 0.022], [-0.060, 0.0425, 0.066, 0.018]]:
				var over: Array[PackedVector3Array] = []
				for edge: float in [-0.5, 0.5]:
					var line := PackedVector3Array()
					for k in 7:
						var turn := lerpf(-1.55, 1.55, k / 6.0)
						line.append(Vector3(limb["side"] * 0.098 - sin(turn) * strap[1], 0.016 + cos(turn) * strap[2], strap[0] + edge * strap[3]))
					over.append(line)
				out.sheet(over, DARK, 0.9, Loft.hold(LEG[i], 3.0), true)
		else:
			out.tube(Loft.finer(SHOE_ROWS) if near else Loft.fewer(SHOE_ROWS), 14 if near else 8, SKIN if sandals else SHOE, LEG[i], limb.merged({"high": "round"}))
		# A foot is widest at the ball, narrow at the heel, and its toes come up a little.
		for n in range(first, out.points.size()):
			var p := out.points[n]
			var on := clampf((p.z + 0.056) / 0.135, -1.0, 1.0)  # (-1: the toes)
			var middle: float = limb["side"] * (0.098 - 0.006 * on)
			p.x = middle + (p.x - limb["side"] * 0.098) * (1.02 - 0.13 * smoothstep(-0.1, 0.8, on) - 0.10 * smoothstep(-0.55, -1.0, on))
			p.y += 0.012 * smoothstep(-0.55, -1.0, on)
			out.points[n] = p
	out.smooth()
	return out


## The arms that are seen below the sleeves, for nobody whose sleeves go down to the wrist.
static func _arms(woman: bool, sleeves: String, near: bool) -> Loft:
	var out := _begun(near)
	if not SEEN_ARM.has(sleeves):
		return out
	var rows: Array = BARE_ARM.slice(0, SEEN_ARM[sleeves])
	for i in 2:
		out.tube(rows if near else Loft.fewer(rows), 10 if near else 8, SKIN, ARM[i], {"side": -1.0 if i == 0 else 1.0, "in": NARROWER if woman else 0.0})
	out.smooth()
	_even_wrists(out)
	return out


## Palms, four fingers and a thumb. From further off a mitten, which closes as the fingers do.
static func _hands(woman: bool, near: bool) -> Loft:
	var right := _begun(near)
	var how := {"in": NARROWER if woman else 0.0}
	var chain: Array = ARM[1]
	if near:
		right.tube(Loft.finer(PALM), 10, SKIN, chain, how.merged({"low": "round", "sets": 1}))
		right.swell(0, Vector3(0.1830 - float(how["in"]), 0.852, -0.036), Vector3(0.018, 0.030, 0.018), Vector3(-0.006, 0, -0.003), false)
		for finger: Array in FINGERS:
			var z: float = finger[0]
			var tip: float = finger[1]
			var thick: float = finger[2] * (0.9 if woman else 1.0)
			var bent: float = finger[3]
			var rows: Array = []
			for k: Array in [[1.0, 0.62, 1.0, 4.0], [0.90, 0.90, 0.84, 4.0], [0.60, 0.96, 0.44, 3.9], [0.42, 1.00, 0.22, 3.1], [0.0, 1.08, 0.0, 2.4]]:
				var along: float = k[0]
				rows.append([lerpf(0.808, tip, along), 0.1960 - bent * float(k[2]), lerpf(z, -0.018 + (z + 0.018) * 0.84, along), thick * float(k[1]) * 0.95, thick * float(k[1]), thick * float(k[1]), k[3], 0])
			right.tube(rows, 5, SKIN, chain, how.merged({"low": "round", "sets": 1}))
		right.tube(Loft.finer(THUMB), 6, SKIN, chain, how.merged({"low": "round", "sets": 1}))
	else:
		right.tube([
			[0.722, 0.1760, -0.0170, 0.0080, 0.0230, 0.0210, 4.0, 1],
			[0.785, 0.1920, -0.0155, 0.0115, 0.0385, 0.0345, 3.0, 0],
			PALM[2]], 8, SKIN, chain, how.merged({"low": "round"}))
		right.tube([THUMB[0], THUMB[2], THUMB[3]], 4, SKIN, chain, how.merged({"low": "round", "sets": 1}))
	right.smooth()
	_even_wrists(right)
	var out := Loft.new()
	out.add(right.mirrored())
	out.add(right)
	return out


## No seam where a hand goes on from an arm: the points the two have there face the same way.
static func _even_wrists(out: Loft) -> void:
	for side: float in [-1.0, 1.0]:
		var there: Array[int] = []
		var middle := Vector3.ZERO
		for i in out.points.size():
			if is_equal_approx(out.points[i].y, WRIST) and out.points[i].x * side > 0.0:
				there.append(i)
				middle += out.points[i]
		for i in there:
			var way := out.points[i] - middle / there.size()
			out.normals[i] = Vector3(way.x * 1.45, 0, way.z).normalized()


## The rows of something worn on top: the trunk, and what it stands off it.
static func _worn(woman: bool, top: String, tucked: bool, under := false) -> Array:
	var how: Dictionary = TOPS[top]
	var rows: Array = TRUNKS[woman].duplicate(true)
	var ease: Array = how["ease"] if not under else [0.009, 0.008, 0.002]
	var sizes := [ease[0], ease[1], ease[2], float(ease[2]) * 0.8, float(ease[2]) * 0.45]
	for row: Array in rows:
		var more := _along(row[0], EASED_AT, sizes)
		if float(row[0]) > 1.46:
			more = float(ease[2]) * 0.25
		for k in [3, 4, 5]:
			row[k] += more
		if under and float(row[0]) > 1.44:
			# (Inside the collar of what is open over it: only its front is seen.)
			row[3] -= 0.005
			row[5] -= 0.008
	if how["collar"] == "" and not under:
		# (It ends where the neck begins, and there is no edge to be seen between the two.)
		rows[-1] = [1.5050 if not woman else 1.5000, 0, 0.004, 0.0555 if not woman else 0.0475, 0.0385 if not woman else 0.0340, 0.0675 if not woman else 0.0605, 1.12, 0, 0.26]
	if tucked:
		rows.pop_front()
		rows[0] = PELVIS[woman][4].duplicate()
		rows[0][0] = 1.034
		for k in [3, 4, 5]:
			rows[0][k] -= 0.006  # (into what is worn below)
		return rows
	var hem: float = how["hem"] if not under else 0.905
	var on := (hem - 0.902) / 0.098
	for k in [3, 4, 5]:
		rows[0][k] = lerpf(rows[0][k], rows[1][k], maxf(on, 0.0))
	rows[0][0] = hem
	if how.get("gathered", false) and not under:
		# (It blouses over a band.)
		var band: Array = rows[0].duplicate()
		for k in [3, 4, 5]:
			band[k] -= 0.002
			rows[0][k] += 0.010
		rows[0][0] = hem + 0.045
		rows[0][7] = 0
		rows.push_front(band)
	return rows


static func _top(woman: bool, top: String, tucked: bool, near: bool) -> Loft:
	var how: Dictionary = TOPS[top]
	var out := _begun(near)
	var rows := _worn(woman, top, tucked)
	if not near:
		rows = Loft.fewer(rows)
	var low := 0
	while float(rows[low][0]) < 1.30:
		low += 1
	var fine := 2 if near else 1
	var around := 16 * fine
	if near:
		# (The slope into the neck has rows enough.)
		rows = Loft.finer(rows).filter(func(row: Array) -> bool: return row[0] < 1.475 or int(row[7]) > 0 or row[0] == rows[-1][0])
		low *= 2
	var open: bool = how.get("open", false) and near
	var steps := 2 * fine  # rows of the armhole
	var side_open: Array = []
	for i in 2:
		var at := around / 4 * (1 if i == 1 else 3)
		for k in range(-fine, fine):
			side_open.append(at + k)
	var first := out.tube(rows, around, TOP, TRUNK, {"low": "hollow", "high": "hollow" if near else "", "least": 8, "power": SQUARE, "open": [low, low + steps, side_open]})
	var snug := clampf(1.0 - float(how["ease"][2]) * 28.0, 0.25, 1.0)
	if woman:
		out.swell(first, Vector3(0.064, 1.292, -0.105), Vector3(0.052, 0.050, 0.060), Vector3(0.004, 0.0, -0.026 - 0.004 * snug))
	else:
		out.swell(first, Vector3(0.072, 1.325, -0.115), Vector3(0.056, 0.048, 0.050), Vector3(0, 0, -0.009 * snug))
	out.swell(first, Vector3(0.078, 1.355, 0.120), Vector3(0.050, 0.060, 0.050), Vector3(0, 0, 0.007 * snug))
	out.swell(first, Vector3(0.0, 1.220, 0.105), Vector3(0.020, 0.140, 0.050), Vector3(0, 0, -0.007 * snug), false)
	var sleeve: Array = SLEEVES[how["sleeves"]] + INTO_SHIRT if near else Loft.fewer(SLEEVES[how["sleeves"]]) + [INTO_SHIRT[0], INTO_SHIRT[1], INTO_SHIRT[3]]
	var bigger := maxf(0.0, float(how["ease"][2]) - 0.008)
	var worn: Array = []
	for given: Array in sleeve:
		var row := Loft.full(given).duplicate()
		var more := bigger * clampf((float(row[0]) - 1.16) / 0.15, 0.0, 1.0)
		var up: float = float(row[10]) * float(row[3])
		for k in [3, 4, 5]:
			row[k] += more
		row[10] = up / float(row[3])
		worn.append(row)
	for i in 2:
		# Round the armhole from the front by +X, as the points of a sleeve go.
		var at := around / 4 * (1 if i == 1 else 3)
		var ahead := -1 if i == 1 else 1  # (which way round the trunk is towards the front)
		var rim := PackedInt32Array()
		var ring: Array[Vector2i] = []
		for k in range(steps / 2, steps + 1):
			ring.append(Vector2i(fine * ahead, k))
		for k in range(fine - 1, -fine - 1, -1):
			ring.append(Vector2i(k * ahead, steps))
		for k in range(steps - 1, -1, -1):
			ring.append(Vector2i(-fine * ahead, k))
		for k in range(-fine + 1, fine + 1):
			ring.append(Vector2i(k * ahead, 0))
		for k in range(1, steps / 2):
			ring.append(Vector2i(fine * ahead, k))
		if i == 0:
			# (The left one's inside is to +X: the other way about.)
			ring.reverse()
			ring.push_front(ring.pop_back())
		for one in ring:
			rim.append(first + (low + one.y) * around + posmod(at + one.x, around))
		# (A sleeve is painted as one, and where there is none it is skin on the shoulder too: from here
		# on nothing of the trunk's.)
		var part := SKIN if how["sleeves"] == "none" else SLEEVE
		for k in rim.size():
			var n := rim[k]
			rim[k] = out.point(out.points[n], part, 1.0, [out.bones.slice(n * 4, n * 4 + 4), out.weights.slice(n * 4, n * 4 + 4)])
		var many := 8 * fine
		var began := out.tube(worn, many, part, ARM[i], {"side": -1.0 if i == 0 else 1.0, "in": NARROWER if woman else 0.0, "low": "hollow"})
		var last := began + (worn.size() - 1) * many
		for k in many:
			var n := (k + 1) % many
			out.face(last + k, last + n, rim[k])
			out.face(last + n, rim[n], rim[k])
	if near and how["collar"] in ["shirt", "camp"]:
		# (Open at the neck, it goes in to the throat there, and there is no pit between the two.)
		for n in range(first, first + rows.size() * around):
			var p := out.points[n]
			if p.y > 1.445 and p.z < 0.0 and absf(p.x) < 0.058:
				# (Behind the skin of the neck, which is round.)
				# Only as wide as it is open there: beside that, under the points of the collar, the
				# cloth comes up before the neck.
				var throat := minf(0.0, 10.5 * p.x * p.x - 0.028)
				var wide: float = minf((p.y - 1.385) * 0.55 if how["collar"] == "camp" else (p.y - 1.412) * 0.95, 0.048 - 0.004 * float(woman))
				p.z = lerpf(p.z, maxf(p.z, lerpf(throat, -0.076, smoothstep(1.472, 1.446, p.y))), smoothstep(wide + 0.014, wide - 0.002, absf(p.x)))
				out.points[n] = p
	if open:
		_opened(out, first, rows.size(), around, how["collar"] == "lapel")
	if near and not tucked and not how.get("gathered", false):
		_loose(out, first, rows.size() * around, float(how["ease"][0]))
	if open:
		out.note = 2.0
		var beneath := _worn(woman, "tee", false, true)
		var back: Array = range(6, 26)
		out.tube(beneath, 32, TOP, TRUNK, {"power": SQUARE, "sets": 1, "open": [0, beneath.size(), back]})
	out.smooth()
	return out


## Something open down the front: no front to it, and its two edges turned in.
static func _opened(out: Loft, first: int, rows: int, around: int, buttoned: bool) -> void:
	var kept := PackedVector3Array()
	for one in out.sets[0]:
		var middle := false
		if int(one.x) < first + rows * around:
			for corner in [int(one.x) - first, int(one.y) - first, int(one.z) - first]:
				middle = middle or (corner >= 0 and corner < rows * around and corner % around == 0)
		if not middle:
			kept.append(one)
	out.sets[0] = kept
	for side: int in [1, around - 1]:
		var edge := PackedVector3Array()
		var turned := PackedVector3Array()
		for r in rows:
			var p := out.points[first + r * around + side]
			# (Wider apart from the chest down.)
			p.x *= lerpf(1.55, 1.0, smoothstep(1.02, 1.42, p.y)) if not buttoned else 0.30 + (2.2 * (1.115 - p.y) if p.y < 1.115 else 2.6 * (p.y - 1.115))
			if buttoned and p.y > 1.445:
				# (And from the collarbones on it goes apart to the ends of the collar.)
				p.x *= 1.0 + 14.0 * (p.y - 1.445)
				p.z += 0.22 * (p.y - 1.445)
			p.z -= 0.004
			out.points[first + r * around + side] = p
			edge.append(p)
			turned.append(p + Vector3(signf(p.x) * 0.030, 0.0, 0.012))
		var lines: Array[PackedVector3Array] = []
		for r in rows:
			lines.append(PackedVector3Array([edge[r], turned[r]] if side == around - 1 else [turned[r], edge[r]]))
		var held := Loft.hold(TRUNK, 1.0)
		var at := out.sheet(lines, TOP, 0.55, held)
		for r in rows:
			for k in 2:
				for b in 4:
					out.bones[(at + r * 2 + k) * 4 + b] = out.bones[(first + r * around + side) * 4 + b]
					out.weights[(at + r * 2 + k) * 4 + b] = out.weights[(first + r * around + side) * 4 + b]


## A shirt that hangs: it falls in a few folds from the chest, deeper towards the hem.
static func _loose(out: Loft, first: int, many: int, ease: float) -> void:
	for i in range(first, first + many):
		var p := out.points[i]
		var low := smoothstep(1.24, 0.90, p.y)
		if low > 0.0:
			var round_it := atan2(p.x, -p.z)
			var fold := sin(round_it * 7.0 + 1.3 + p.y * 9.0) * 0.6 + sin(round_it * 11.0 - p.y * 14.0) * 0.4
			out.points[i] = p + Vector3(sin(round_it), 0.0, -cos(round_it)) * fold * low * minf(0.0055, ease * 0.32)


static func _belt(near: bool) -> Loft:
	var out := _begun(near)
	out.tube(BELT, 28 if near else 12, DARK, TRUNK, {"least": 6, "power": SQUARE, "high": "hollow", "low": "hollow" if near else ""})
	out.tube(HOLSTER, 8 if near else 6, DARK, TRUNK, {"low": "round", "sets": 1})
	if near:
		for pouch: Array in [[-0.125, -0.085, 0.030], [0.120, -0.090, 0.026], [-0.178, 0.0, 0.024]]:
			out.tube([[0.988, pouch[0], pouch[1], pouch[2], 0.018, 0.018, 0.2, 0], [1.045, pouch[0], pouch[1], pouch[2], 0.018, 0.018, 0.4, 0]], 8, DARK, TRUNK, {"low": "flat", "high": "flat", "power": 0.5, "sets": 1})
	out.smooth()
	return out


# --- Bags -----------------------------------------------------------------------------------------

## What is carried on the back: a tube, and the way its straps go over the right shoulder ("both":
## and the left): [x, y, which side: 1 in front, 0 over the shoulder, -1 behind, true: there it goes
## round the side, under the arm].
const BAGS := {
	"pack": {"rows": [
			[1.060, 0, 0.128, 0.105, 0.030, 0.060, 1.0, 2],
			[1.120, 0, 0.128, 0.128, 0.030, 0.092, 1.0, 0],
			[1.260, 0, 0.126, 0.130, 0.030, 0.098, 1.0, 1],
			[1.370, 0, 0.120, 0.118, 0.030, 0.080, 1.0, 0],
			[1.420, 0, 0.114, 0.085, 0.025, 0.045, 1.0, 2]],
		"both": true, "wide": 0.021, "slant": 0.0, "way": [[0.112, 1.105, -1, true], [0.150, 1.120, -1, true], [0.160, 1.150, 1, true], [0.134, 1.235, 1], [0.101, 1.385, 1], [0.098, 1.440, 1], [0.098, 1.483, 0], [0.092, 1.435, -1], [0.085, 1.385, -1]]},
	"sling": {"rows": [
			[1.135, 0.020, 0.124, 0.098, 0.015, 0.030, 1.0, 2, 0.0, 1.0, 0.25],
			[1.200, 0.020, 0.124, 0.106, 0.015, 0.042, 1.0, 0, 0.0, 1.0, 0.25],
			[1.275, 0.020, 0.122, 0.094, 0.015, 0.032, 1.0, 2, 0.0, 1.0, 0.25]],
		"both": false, "wide": 0.015, "slant": 0.6, "way": [[-0.142, 1.080, 1], [-0.060, 1.190, 1], [0.025, 1.305, 1], [0.090, 1.410, 1], [0.105, 1.480, 0], [0.095, 1.400, -1], [0.045, 1.290, -1], [-0.075, 1.160, -1], [-0.142, 1.080, -1]]},
}


## A place on a top, `x` from the middle and `y` up, in front or behind, `off` it (m).
static func _on_top(rows: Array, x: float, y: float, ahead: bool, off: float) -> Vector3:
	var at := 0
	while at < rows.size() - 2 and float(rows[at + 1][0]) < y:
		at += 1
	var share := clampf((y - float(rows[at][0])) / (float(rows[at + 1][0]) - float(rows[at][0])), 0.0, 1.0)
	var deep := 4 if ahead else 5
	# (On somebody narrow it goes round the side, and not past it.)
	var wide := lerpf(rows[at][3], rows[at + 1][3], share)
	if absf(x) > wide * 0.80:
		x = signf(x) * minf(wide * 0.80 + (absf(x) - wide * 0.80) * 0.35, wide * 0.97)
	var s := pow(absf(x) / wide, 1.0 / SQUARE)
	var out := lerpf(rows[at][deep], rows[at + 1][deep], share) * pow(sqrt(1.0 - s * s), SQUARE) + off
	return Vector3(x, y, lerpf(rows[at][2], rows[at + 1][2], share) - (out if ahead else -out))


## How far a chest stands out of the rows of a trunk there (m; `_top` swells it).
static func _chest(woman: bool, x: float, y: float) -> float:
	var off := Vector2((absf(x) - 0.066) / 0.054, (y - (1.292 if woman else 1.325)) / 0.050)
	return (0.028 if woman else 0.008) * exp(-off.length_squared())


static func _bag(woman: bool, top: String, which: String, near: bool) -> Loft:
	var out := _begun(near)
	var bag: Dictionary = BAGS[which]
	var rows: Array = bag["rows"]
	out.tube(Loft.finer(rows) if near else Loft.fewer(rows), 16 if near else 8, SHOE, TRUNK, {"low": "round", "high": "round", "power": 0.62, "least": 6})
	if near:
		# (A pocket on it.)
		var front: Array = rows[0]
		var z: float = float(front[2]) + float(rows[1][5]) - 0.004
		out.tube([[float(front[0]) + 0.030, front[1], z, float(front[3]) * 0.72, 0.01, 0.012, 1.0, 0], [float(front[0]) + 0.055, front[1], z, float(front[3]) * 0.78, 0.01, 0.024, 1.0, 0], [float(front[0]) + 0.125, front[1], z, float(front[3]) * 0.74, 0.01, 0.016, 1.0, 0]],
				12, SHOE, TRUNK, {"low": "round", "high": "round", "power": 0.6, "sets": 1})
	var on := _worn(woman, top, TOPS[top].get("tucked", false))
	var way: Array = bag["way"]
	if near:
		# (Half-way places too: it lies close, and what is round comes through a long straight piece.)
		var closer: Array = [way[0]]
		for k in range(1, way.size()):
			if way[k][2] == way[k - 1][2] and way[k].size() < 4 and way[k - 1].size() < 4:
				closer.append([(float(way[k][0]) + float(way[k - 1][0])) * 0.5, (float(way[k][1]) + float(way[k - 1][1])) * 0.5, way[k][2]])
			closer.append(way[k])
		way = closer
	else:
		way = way.filter(func(p: Array) -> bool: return way.find(p) % 2 == 0)
	var across := Vector2(1.0, float(bag["slant"]) * -1.0).normalized() * float(bag["wide"])
	var held := Loft.hold(TRUNK, 1.0)
	for side: float in ([1.0, -1.0] if bag["both"] else [1.0]):
		var lines: Array[PackedVector3Array] = []
		for p: Array in way:
			var line := PackedVector3Array()
			var wide := across if p.size() < 4 else Vector2(0.0, float(bag["wide"]) * side)
			for edge: float in [-1.0, 1.0]:
				var x: float = float(p[0]) * side + wide.x * edge
				var y: float = float(p[1]) + wide.y * edge
				line.append(Vector3(x, float(p[1]) - 0.10 * absf(edge * wide.x), 0.004) if p[2] == 0 else _on_top(on, x, y, p[2] == 1, (0.010 if near else 0.021) + (_chest(woman, x, y) if p[2] == 1 else 0.0)))
			lines.append(line)
		var first := out.sets[0].size()
		out.sheet(lines, SHOE, 0.95, held)
		if not near:
			out.sets[1].append_array(out.sets[0].slice(first))
	out.smooth()
	return out


# --- Collars ---------------------------------------------------------------------------------------

## A place round the neck of something worn: `round_it` from the front by +X, so many times as
## wide as the opening, `up` of it (m).
static func _at_neck(row: Array, round_it: float, wide: float, up: float) -> Vector3:
	var c := cos(round_it)
	var back: float = -c * (float(row[4]) if c > 0.0 else float(row[5])) * wide
	return Vector3(sin(round_it) * float(row[3]) * wide, float(row[0]) + float(row[8]) * back + up, float(row[2]) + back)


static func _collar(woman: bool, top: String, kind: String) -> Loft:
	var out := _begun(true)
	out.note = 1.25  # (by which person.gdshader knows it: nothing of it is open)
	var rows := _worn(woman, top, TOPS[top].get("tucked", false))
	var neck: Array = rows[-1]
	var chest: Array = rows[-3]
	var held := Loft.hold(TRUNK, 1.12)
	match kind:
		"crew", "crew_open", "roll", "hood", "band":
			var open := 0.30 if kind == "crew_open" else 0.0
			var high: float = {"crew": 0.010, "crew_open": 0.030, "roll": 0.040, "hood": 0.012, "band": 0.024}[kind]
			var fat := 0.0035 if kind in ["crew", "band"] else 0.007
			var lines: Array[PackedVector3Array] = []
			for k in [0, 1, 3, 4, 5]:
				var line := PackedVector3Array()
				for i in 27:
					var turn := lerpf(open, TAU - open, i / 26.0)
					# Out of the shirt, up, over, and down inside.
					var wide: float = 1.0 + [0.02, 0.05, 0.04, -0.01, -0.05, -0.06][k] + fat * [4.0, 9.0, 8.0, 3.0, -2.0, -3.0][k]
					line.append(_at_neck(neck, turn, wide, high * [-0.35, 0.25, 0.80, 1.0, 0.7, -0.4][k]))
				lines.append(line)
			out.sheet(lines, TOP, 0.90, held)
			if kind == "hood":
				_hood(out, neck)
		"shirt", "shirt_open", "camp", "lapel":
			_folded(out, neck, kind)
			if kind in ["lapel", "camp"]:
				_lapels(out, rows, kind == "lapel")
	out.smooth()
	return out


## A collar that stands up at the neck and is folded down over the shoulders, its two points in
## front.
static func _folded(out: Loft, neck: Array, kind: String) -> void:
	var gap: float = {"shirt": 0.50, "shirt_open": 0.42, "camp": 0.50, "lapel": 0.62}[kind]
	var stands := 0.024 if kind != "camp" else 0.014
	var lines: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var many := 24
	for i in many + 1:
		# (From the left round the back to the right, so that its outside is outside.)
		var turn := TAU - lerpf(gap, TAU - gap, float(i) / many)
		var to_front := absf(wrapf(turn, -PI, PI))
		var tip := smoothstep(1.25, 0.30, to_front) if kind != "lapel" else 0.35 * smoothstep(1.4, 0.7, to_front)
		var side := signf(wrapf(turn, -PI, PI))
		# (In front it lies against the neck.)
		var close := Vector3(0, 0, 0.011) * smoothstep(1.05, 0.55, to_front)
		lines[0].append(_at_neck(neck, turn, 0.95, lerpf(-0.006, -0.022, tip)) + close)
		lines[1].append(_at_neck(neck, turn, 0.93, stands * lerpf(1.0, 0.75, tip)) + close)
		lines[2].append(_at_neck(neck, turn, 1.03, stands * lerpf(1.10, 0.82, tip)) + close * 0.6)
		lines[3].append(_at_neck(neck, turn, 1.24, lerpf(-0.002, -0.006, tip)) + Vector3(side * 0.010, -0.004, -0.008) * tip)
		lines[4].append(_at_neck(neck, turn, 1.34, lerpf(-0.012, -0.030, tip)) + Vector3(side * 0.024, -0.012, -0.019) * tip)
		if kind != "lapel" and (i == 0 or i == many):
			# (There it is sewn together: what stands comes out to what is folded down, and nobody
			# looks in between the two. Not as far as the edge, or the one comes through the other.)
			var inside := Vector3(-side * 0.0015, 0.0, 0.002)
			lines[0][i] = lines[3][i] + inside
			lines[1][i] = lines[2][i] + inside
	out.sheet(lines, TOP, 0.98, Loft.hold(TRUNK, 1.06), true)


## The front of a jacket turned back on itself over the chest, or of a shirt worn open at the
## neck.
static func _lapels(out: Loft, rows: Array, long: bool) -> void:
	var low := 1.150 if long else 1.360
	var high := 1.462
	var front := Loft.finer(rows)
	for side: float in [-1.0, 1.0]:
		var lines: Array[PackedVector3Array] = []
		for k in 8:
			var on := k / 7.0
			var y := lerpf(low, high, on)
			var at := 0
			while at < front.size() - 2 and float(front[at + 1][0]) < y:
				at += 1
			var share := clampf((y - float(front[at][0])) / (float(front[at + 1][0]) - float(front[at][0])), 0.0, 1.0)
			var wide := lerpf(front[at][3], front[at + 1][3], share)
			var deep := lerpf(front[at][4], front[at + 1][4], share)
			var z := lerpf(front[at][2], front[at + 1][2], share)
			# (Narrow where it begins, widest under the notch.)
			var inner := lerpf(0.034, 0.042 if long else 0.022, on)
			var width := (0.058 if long else 0.040) * smoothstep(0.0, 0.70, on) * (1.0 if on < 0.90 else 0.62) + 0.004
			var line := PackedVector3Array()
			for n in 3:
				var x := inner + width * n / 2.0
				var s := pow(clampf(x / wide, 0.0, 0.98), 1.0 / SQUARE)
				var ahead := deep * pow(sqrt(1.0 - s * s), SQUARE)
				line.append(Vector3(x * side, y, z - ahead - [0.007, 0.012, 0.005][n]))
			if side < 0.0:
				line.reverse()
			lines.append(line)
		out.sheet(lines, TOP, 1.0, Loft.hold(TRUNK, 1.0), true)


## A hood that lies on the shoulders behind the neck.
static func _hood(out: Loft, neck: Array) -> void:
	var lines: Array[PackedVector3Array] = []
	var many := 20
	for k in 9:
		var over := lerpf(-0.9, PI + 0.7, k / 8.0)
		var line := PackedVector3Array()
		for i in many + 1:
			var turn := lerpf(0.55, TAU - 0.55, float(i) / many)
			var behind := smoothstep(0.5, 2.6, absf(wrapf(turn, -PI, PI)))
			var fat := lerpf(0.012, 0.036, behind)
			var middle := _at_neck(neck, turn, 1.16 + 0.24 * behind, lerpf(0.002, 0.006, behind))
			var way := Vector3(sin(turn), 0.0, -cos(turn))
			line.append(middle + way * cos(over) * fat * 1.15 + Vector3.UP * sin(over) * fat * lerpf(1.0, 0.85, behind) + Vector3(0, 0.004 * sin(turn * 6.0) * behind, 0))
		lines.append(line)
	out.sheet(lines, TOP, 0.96, Loft.hold(TRUNK, 1.04))
