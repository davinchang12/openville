extends RefCounted
## How a body moves: poses, and a walk and a run worked out once and shared by everyone.
##
## A gait is made from the ground up. A planted foot goes back under the body exactly as
## fast as the body goes forward, rolling from the heel over the ball to the toes; the hips
## are as high as the leg that carries holds them with its knee bent as a real one is (all
## but straight, walking), sway over that foot and turn with the stride, and the shoulders
## and arms go the other way. What comes out
## is a table: for each step of a cycle, how every bone is turned. Setting a person's bones
## is then looking them up.

const Body := preload("res://core/body_mesh.gd")

## Speeds (m/s) a gait is worked out for; between two of them a body does some of each.
const SPEEDS := [0.7, 1.4, 2.0, 2.8, 4.0, 6.0, 8.5]
## Steps of a cycle (two paces) worked out, and kept (the rest are filled in between).
const WORKED := 32
const KEPT := 128
## Standing, a cycle is this long (s): two breaths, and the weight from one leg to the other.
const STANDING_SECONDS := 9.0
## Ways to stay in one place: arms hanging, hands held in front, behind the back, on a
## belt; the back against a wall 0.22 m behind, arms crossed, one sole up on it; crouched;
## on one knee, at work on something low in front; dancing. And on one leg, the other foot
## ahead and turned out: arms hanging, crossed, a hand on the hip, both in the pockets, one of
## them, a hand on the other arm; arms crossed and a hand on the hip on the other leg, and looking at
## a phone held before the belly. Where
## the hands are in some: [the left, the right] (null: that arm hangs) and where the elbows
## point, for a right arm.
enum { LOOSE, FRONT, BEHIND, BELT, LEANING, CROUCHED, KNEELING, DANCING, EASY_LEFT, EASY_RIGHT, CROSSED, ON_HIP, POCKETS, ONE_POCKET, HOLDS_ARM, CROSSED_LEFT, LEFT_ON_HIP, TEXTING }
const HANDS := {
	FRONT: [Vector3(0.012, 0.915, -0.165), Vector3(0.020, 0.940, -0.190), Vector3(1.0, 0.0, 0.5)],
	BEHIND: [Vector3(0.018, 0.960, 0.195), Vector3(0.012, 0.935, 0.215), Vector3(1.0, 0.0, 0.3)],
	BELT: [Vector3(0.118, 1.000, -0.155), Vector3(0.118, 1.000, -0.155), Vector3(0.8, 0.0, 1.0)],
	LEANING: [Vector3(-0.075, 1.150, -0.215), Vector3(-0.095, 1.195, -0.185), Vector3(1.0, -0.8, 0.2)],
	CROSSED: [Vector3(-0.140, 1.165, -0.205), Vector3(-0.150, 1.215, -0.190), Vector3(1.0, -0.8, 0.2)],
	ON_HIP: [null, Vector3(0.212, 1.005, -0.030), Vector3(1.0, 0.0, 0.25)],
	POCKETS: [Vector3(0.152, 0.940, -0.045), Vector3(0.152, 0.940, -0.045), Vector3(1.0, 0.0, 0.9)],
	ONE_POCKET: [Vector3(0.152, 0.940, -0.045), null, Vector3(1.0, 0.0, 0.9)],
	HOLDS_ARM: [null, Vector3(-0.108, 1.095, -0.140), Vector3(1.0, -0.7, 0.3)],
	CROSSED_LEFT: [Vector3(-0.150, 1.215, -0.190), Vector3(-0.140, 1.165, -0.205), Vector3(1.0, -0.8, 0.2)],
	LEFT_ON_HIP: [Vector3(0.212, 1.005, -0.030), null, Vector3(1.0, 0.0, 0.25)],
	TEXTING: [null, Vector3(0.050, 1.170, -0.300), Vector3(0.7, -1.0, 0.2)],
}
## How far a forearm is turned about its own length there, the palm up (degrees), and how the head is
## held (degrees up).
const ROLLED := {TEXTING: 72.0}
const BOWED := {TEXTING: -24.0}
## How far their hands are closed then, round an arm or in a pocket.
const FOLDED := {CROSSED: [0.55, 0.60], HOLDS_ARM: [0.2, 0.65], LEANING: [0.4, 0.4], FRONT: [0.35, 0.45], BEHIND: [0.45, 0.35], BELT: [0.6, 0.6], ON_HIP: [0.2, 0.45], CROSSED_LEFT: [0.60, 0.55], LEFT_ON_HIP: [0.45, 0.2], TEXTING: [0.2, 0.55]}
## The leg that carries most of the weight all the time (-1: the left), in the ways to stand
## that have one. In the others it goes from one to the other.
const CARRIES := {EASY_LEFT: -1.0, EASY_RIGHT: 1.0, CROSSED: 1.0, ON_HIP: 1.0, POCKETS: -1.0, ONE_POCKET: 1.0, HOLDS_ARM: -1.0, CROSSED_LEFT: -1.0, LEFT_ON_HIP: -1.0, TEXTING: 1.0}
## The same thing done with the other arm.
const LIKE := {CROSSED_LEFT: CROSSED, LEFT_ON_HIP: ON_HIP}
## How somebody walks, by who they are: as anybody, heavily (wide, from side to side), as the
## old do (bent, short steps, the arms hardly moving), as if late, with the hips, with the
## shoulders hanging, with all the time in the world, trimly, and with something heavy in the right hand:
## that arm hangs straight down and hardly swings, and they lean away from it. "arms": how far each swings, "late": how far behind the legs they are
## (cycles), "bend" of the elbows, "lean", "head" and "chest" (degrees: on top of the rest),
## "roll" and "turn" of the hips, "bob", "wide": the feet apart (m), "toes" (degrees out),
## "steps": how long one takes, "sway" of the shoulders (degrees), "knees": how much more
## bent they stay, "over": how far they lean to the left (degrees).
enum { ANYHOW, HEAVY, OLD, BRISK, SWAYING, SLOUCHED, STROLLING, TRIM, LADEN }
const MANNERS := [
	{"arms": [1.0, 0.84], "late": 0.030, "sway": 1.0},
	{"arms": [0.75, 0.85], "late": 0.045, "bend": 9.0, "hang": 6.0, "lean": -2.5, "roll": 1.35, "turn": 0.9, "bob": 1.25, "wide": 0.024, "toes": 9.0, "steps": 1.05, "sway": 3.6},
	{"arms": [0.40, 0.28], "late": 0.02, "bend": 17.0, "hang": 2.0, "lean": 7.0, "head": 9.0, "roll": 0.8, "turn": 0.6, "bob": 0.7, "wide": 0.012, "toes": 6.0, "steps": 0.84, "sway": 2.0, "knees": 9.0},
	{"arms": [1.25, 1.15], "late": 0.015, "bend": 17.0, "hang": 1.0, "lean": 3.5, "head": -1.0, "turn": 1.15, "bob": 1.1, "steps": 0.93, "sway": 0.5},
	{"arms": [0.95, 0.70], "late": 0.050, "bend": 4.0, "hang": 4.0, "lean": -1.5, "head": -2.0, "roll": 1.75, "turn": 1.35, "wide": -0.014, "toes": -1.0, "sway": 1.6},
	{"arms": [0.55, 0.80], "late": 0.060, "bend": 2.0, "hang": 5.0, "lean": 1.0, "head": 8.0, "chest": -5.0, "roll": 1.1, "bob": 1.3, "wide": 0.010, "toes": 7.0, "steps": 1.08, "sway": 3.0},
	{"arms": [0.70, 1.05], "late": 0.045, "bend": 3.0, "hang": 2.0, "lean": -2.0, "head": -2.0, "roll": 1.15, "turn": 1.1, "bob": 1.2, "wide": 0.006, "toes": 4.0, "steps": 1.09, "sway": 2.2},
	{"arms": [0.60, 0.50], "late": 0.020, "bend": 13.0, "hang": 1.0, "lean": 1.5, "head": -1.0, "roll": 0.8, "turn": 0.75, "bob": 0.85, "wide": -0.010, "toes": -1.0, "steps": 0.90, "sway": 0.6},
	{"arms": [1.15, 0.14], "late": 0.030, "bend": -4.0, "hang": 3.0, "lean": 1.0, "roll": 1.15, "bob": 0.9, "wide": 0.008, "steps": 0.96, "sway": 0.8, "over": 4.0}]
## From this pace on everybody runs alike (which of SPEEDS).
const ALIKE := 3
## Crouched, the hips are no higher than this (m).
const CROUCH_HIPS := 0.62
## How much of each step a foot of somebody who walks is on the ground.
const ON_THE_GROUND := 0.62
## How far down the forearm the palm is (m from the elbow).
const PALM := 0.34
## And how far in from the middle of the hand the fingers close round something (m).
const GRASP := 0.026

const LEG := Body.THIGH + Body.SHIN
## Along the foot from the ankle (m): the back of the heel, the ball, and the tip of the toes
## with how far that is over the sole (core/body_mesh.gd, SOLE_ROWS).
const HEEL := -0.068
const BALL := 0.14
const TIP := Vector2(0.18, 0.011)

## What the arms do while the legs stand, walk or crouch under them: where the palms are
## and where the elbows point, [the left, the right], x towards the arm's own side, on a
## body standing still (null: that arm does what it would). "chest" and "head", in degrees
## [up, to the left], are kept there however the hips turn; without a "chest" the back goes
## with the stride. "aims": raised and lowered by `Humanoid.aim_pitch`. "seconds": it
## moves, round and round, as `_gesture` says.
const UPPER := {
	"aim_one": {"aims": true, "chest": [-3, 0], "head": [-5, 0],
		"palms": [Vector3(0.012, 1.440, -0.520), Vector3(0.032, 1.465, -0.545)], "elbows": [Vector3(0.9, -1.0, 0.2), Vector3(0.9, -1.0, 0.2)]},
	"aim_two": {"aims": true, "chest": [-5, -30], "head": [-13, -3],
		"palms": [Vector3(-0.088, 1.405, -0.530), Vector3(0.100, 1.400, -0.270)], "elbows": [Vector3(0.5, -1.0, 0.1), Vector3(1.0, -0.8, 0.3)]},
	"aim_throw": {"aims": true, "chest": [4, -24], "head": [-4, 0],
		"palms": [Vector3(0.060, 1.420, -0.500), Vector3(0.300, 1.640, 0.080)], "elbows": [Vector3(0.6, -1.0, 0.1), Vector3(1.0, -0.4, 0.3)]},
	"phone": {"palms": [null, Vector3(0.118, 1.615, -0.020)], "elbows": [null, Vector3(0.5, 0.0, -1.0)]},
	"film": {"chest": [2, 0], "head": [-3, 0],
		"palms": [Vector3(0.080, 1.570, -0.370), Vector3(0.080, 1.570, -0.370)], "elbows": [Vector3(0.8, -1.0, 0.0), Vector3(0.8, -1.0, 0.0)]},
	"hands_up": {"chest": [2, 0], "head": [-4, 0],
		"palms": [Vector3(0.330, 1.690, -0.110), Vector3(0.330, 1.690, -0.110)], "elbows": [Vector3(1.0, -0.6, 0.1), Vector3(1.0, -0.6, 0.1)]},
	# (Taken, core/going_down.gd: the hands on the roof of the car, then behind the back; and whoever
	# puts the cuffs on, and leads by the arm.)
	"against": {"chest": [-14, 0], "head": [-16, 0],
		"palms": [Vector3(0.290, 1.390, -0.500), Vector3(0.290, 1.390, -0.500)], "elbows": [Vector3(1.0, -0.8, 0.1), Vector3(1.0, -0.8, 0.1)]},
	"cuffed": {"chest": [-5, 0], "head": [-15, 0],
		"palms": [Vector3(0.020, 0.965, 0.190), Vector3(0.020, 0.950, 0.215)], "elbows": [Vector3(0.9, -0.2, 0.6), Vector3(0.9, -0.2, 0.6)]},
	"cuffs": {"chest": [-9, 0], "head": [-16, 0],
		"palms": [Vector3(0.090, 1.010, -0.400), Vector3(0.090, 1.010, -0.400)], "elbows": [Vector3(0.8, -1.0, 0.3), Vector3(0.8, -1.0, 0.3)]},
	"holds_arm": {"palms": [Vector3(0.060, 1.190, -0.430), null], "elbows": [Vector3(0.7, -1.0, 0.2), null]},
	"point": {"chest": [0, 12], "head": [0, 0],
		"palms": [null, Vector3(0.110, 1.480, -0.575)], "elbows": [null, Vector3(1.0, -0.7, 0.0)]},
	"helm": {"chest": [2, 0], "head": [-2, 0],
		"palms": [Vector3(0.170, 1.020, -0.400), Vector3(0.170, 1.020, -0.400)], "elbows": [Vector3(0.8, -1.0, 0.2), Vector3(0.8, -1.0, 0.2)]},
	# (Out in the rain: under an umbrella, or something held over the head: core/hand_props.gd.)
	"umbrella": {"palms": [null, Vector3(0.120, 1.250, -0.270)], "elbows": [null, Vector3(0.6, -1.0, 0.2)]},
	"shield": {"chest": [-5, 0], "head": [-6, 0],
		"palms": [Vector3(0.190, 1.775, -0.060), Vector3(0.190, 1.775, -0.060)], "elbows": [Vector3(1.0, -0.3, -0.3), Vector3(1.0, -0.3, -0.3)]},
	"sweep": {"seconds": 1.9},
	"cheer": {"seconds": 2.4},
	"serve": {"seconds": 5.0},
	"play": {"seconds": 1.7},
	"box": {"seconds": 1.1},
	"read": {"chest": [-4, 0], "head": [-20, 0],
		"palms": [Vector3(0.085, 1.175, -0.310), Vector3(0.085, 1.175, -0.310)], "elbows": [Vector3(0.8, -1.0, 0.2), Vector3(0.8, -1.0, 0.2)]},
	# A weapon loaded: a magazine changed with it held in one hand or two, or one round after
	# the other (core/weapon_in_hand.gd).
	"reload_one": {"seconds": 1.4},
	"reload_two": {"seconds": 2.0},
	"reload_rounds": {"seconds": 0.72},
	"choke": {"chest": [5, 0], "head": [-6, 0],
		"palms": [Vector3(0.030, 1.350, -0.300), Vector3(-0.080, 1.430, -0.270)], "elbows": [Vector3(1.0, -0.5, 0.0), Vector3(1.0, -0.2, 0.0)]},
}
## Moments of a gesture worked out; between two of them is some of each.
const GESTURE := 40

## What somebody does for a moment on top of however they stand or walk: out of it, through a few moments
## [how far on (0 to 1), how], and back into it. "right", "left": where that palm is, as in UPPER, and with that which
## hands it needs: with something else to do for one of them it is left out ("roll":
## its forearm turned about its own length, palm up, in degrees; "elbow": where they point); an arm
## nobody speaks of stays as it is. "chest", "head", in degrees [up, to the left, over to the left], are
## on top of what they are anyway. "hands": how far those hands are closed; "feels": what the face shows
## with it (Humanoid.MOODS).
const CLIPS := {
	# (Of whoever has the word.)
	"offers": {"feels": "asking", "seconds": 2.1, "hands": 0.06, "moments": [
		[0.24, {"right": Vector3(0.200, 1.110, -0.330), "left": Vector3(0.205, 1.085, -0.320), "roll": 70, "chest": [-2, 0, 0], "head": [2, 0, 3]}],
		[0.46, {"right": Vector3(0.230, 1.150, -0.345), "left": Vector3(0.225, 1.120, -0.335), "roll": 78, "chest": [-3, 2, 0], "head": [4, 3, 5]}],
		[0.72, {"right": Vector3(0.215, 1.085, -0.335), "left": Vector3(0.215, 1.060, -0.325), "roll": 70, "chest": [-1, 0, 0], "head": [-3, 0, 2]}]]},
	"beats": {"seconds": 2.0, "hands": 0.3, "moments": [
		[0.18, {"right": Vector3(0.130, 1.200, -0.345), "roll": 25, "chest": [0, 3, 0], "head": [2, 2, 0]}],
		[0.30, {"right": Vector3(0.140, 1.110, -0.375), "roll": 25, "chest": [-2, 3, 0], "head": [-5, 2, 0]}],
		[0.42, {"right": Vector3(0.140, 1.195, -0.350), "roll": 25, "chest": [0, 2, 0], "head": [1, 0, 0]}],
		[0.54, {"right": Vector3(0.150, 1.105, -0.380), "roll": 25, "chest": [-3, 2, 0], "head": [-5, 0, 0]}],
		[0.66, {"right": Vector3(0.150, 1.180, -0.355), "roll": 25, "chest": [0, 0, 0], "head": [1, -2, 0]}],
		[0.78, {"right": Vector3(0.160, 1.110, -0.370), "roll": 25, "chest": [-1, 0, 0], "head": [-3, -2, 0]}]]},
	"counts": {"seconds": 2.4, "hands": 0.35, "moments": [
		[0.22, {"left": Vector3(0.030, 1.150, -0.300), "right": Vector3(0.050, 1.235, -0.300), "roll": 40, "head": [-7, 3, 0]}],
		[0.36, {"left": Vector3(0.030, 1.150, -0.300), "right": Vector3(0.010, 1.185, -0.310), "roll": 40, "head": [-10, 3, 0]}],
		[0.50, {"left": Vector3(0.030, 1.150, -0.300), "right": Vector3(0.050, 1.240, -0.300), "roll": 40, "head": [1, 0, 2]}],
		[0.62, {"left": Vector3(0.030, 1.150, -0.300), "right": Vector3(0.000, 1.185, -0.315), "roll": 40, "head": [-8, 0, 0]}],
		[0.80, {"left": Vector3(0.060, 1.130, -0.300), "right": Vector3(0.070, 1.190, -0.310), "roll": 40, "head": [2, 0, 0]}]]},
	"shrugs": {"feels": "doubtful", "seconds": 1.7, "hands": 0.05, "moments": [
		[0.30, {"right": Vector3(0.330, 1.140, -0.215), "left": Vector3(0.330, 1.140, -0.215), "roll": 88, "elbow": Vector3(0.9, -0.8, 0.6), "chest": [3, 0, 0], "head": [-2, 0, 9]}],
		[0.62, {"right": Vector3(0.345, 1.160, -0.215), "left": Vector3(0.345, 1.160, -0.215), "roll": 88, "elbow": Vector3(0.9, -0.8, 0.6), "chest": [3, 0, 0], "head": [3, 4, 10]}]]},
	"to_self": {"feels": "pleased", "seconds": 1.8, "hands": 0.12, "moments": [
		[0.28, {"right": Vector3(0.010, 1.270, -0.175), "elbow": Vector3(1.0, -0.7, 0.0), "chest": [1, 0, 0], "head": [3, 0, -4]}],
		[0.70, {"right": Vector3(0.000, 1.255, -0.175), "elbow": Vector3(1.0, -0.7, 0.0), "chest": [-2, 0, 0], "head": [-4, 0, -3]}]]},
	"sweeps": {"seconds": 1.9, "hands": 0.1, "moments": [
		[0.24, {"right": Vector3(-0.020, 1.180, -0.330), "roll": 15, "chest": [0, 6, 0], "head": [0, 4, 0]}],
		[0.58, {"right": Vector3(0.400, 1.200, -0.290), "roll": 45, "chest": [0, -8, 0], "head": [2, -14, 0]}],
		[0.76, {"right": Vector3(0.390, 1.150, -0.280), "roll": 45, "chest": [0, -6, 0], "head": [0, -4, 0]}]]},
	"chops": {"feels": "firm", "seconds": 1.5, "hands": 0.05, "moments": [
		[0.22, {"right": Vector3(0.090, 1.290, -0.330), "chest": [2, 2, 0], "head": [4, 0, 0]}],
		[0.40, {"right": Vector3(0.105, 1.090, -0.390), "chest": [-5, 0, 0], "head": [-6, 0, 0]}],
		[0.58, {"right": Vector3(0.100, 1.240, -0.350), "chest": [0, 0, 0], "head": [2, 0, 0]}],
		[0.74, {"right": Vector3(0.115, 1.080, -0.390), "chest": [-5, -2, 0], "head": [-6, 0, 0]}]]},
	"asks": {"feels": "asking", "seconds": 1.8, "hands": 0.08, "moments": [
		[0.30, {"right": Vector3(0.230, 1.190, -0.350), "roll": 80, "chest": [-4, 0, 0], "head": [6, 0, -7]}],
		[0.70, {"right": Vector3(0.250, 1.215, -0.350), "roll": 85, "chest": [-5, 0, 0], "head": [8, 0, -10]}]]},
	# (Of those who listen.)
	"nods": {"seconds": 1.3, "moments": [[0.18, {"head": [-9, 0, 0]}], [0.36, {"head": [2, 0, 0]}], [0.54, {"head": [-8, 0, 0]}], [0.72, {"head": [1, 0, 0]}], [0.86, {"head": [-4, 0, 0]}]]},
	"nods_slowly": {"seconds": 1.7, "moments": [[0.35, {"head": [-10, 0, 2], "chest": [-2, 0, 0]}], [0.70, {"head": [3, 0, 2]}]]},
	"tilts": {"feels": "asking", "seconds": 2.6, "moments": [[0.22, {"head": [0, 0, 10], "chest": [-2, 0, 0]}], [0.75, {"head": [-2, 3, 11], "chest": [-3, 0, 0]}]]},
	"shakes": {"feels": "doubtful", "seconds": 1.4, "moments": [[0.16, {"head": [-2, 11, 0]}], [0.36, {"head": [-2, -12, 0]}], [0.56, {"head": [-2, 10, 0]}], [0.78, {"head": [-1, -6, 0]}]]},
	"laughs": {"feels": "pleased", "seconds": 1.6, "moments": [[0.20, {"head": [9, 0, 3], "chest": [4, 0, 0]}], [0.34, {"head": [5, 0, 3], "chest": [-2, 0, 0]}], [0.48, {"head": [9, 0, 2], "chest": [3, 0, 0]}], [0.62, {"head": [4, 0, 0], "chest": [-3, 0, 0]}], [0.80, {"head": [2, 0, 0], "chest": [0, 0, 0]}]]},
	"chin": {"feels": "doubtful", "seconds": 3.4, "hands": 0.7, "moments": [
		[0.20, {"right": Vector3(0.040, 1.465, -0.190), "elbow": Vector3(0.25, -1.0, -0.1), "head": [-3, 0, 4]}],
		[0.80, {"right": Vector3(0.040, 1.465, -0.190), "elbow": Vector3(0.25, -1.0, -0.1), "head": [-5, 3, 5]}]]},
	# (Of whoever waits.)
	"looks_left": {"seconds": 3.0, "moments": [[0.18, {"head": [1, 42, 0], "chest": [0, 9, 0]}], [0.45, {"head": [2, 52, 0], "chest": [0, 14, 0]}], [0.72, {"head": [0, 46, 0], "chest": [0, 11, 0]}]]},
	"looks_right": {"seconds": 2.6, "moments": [[0.20, {"head": [0, -38, 0], "chest": [0, -8, 0]}], [0.70, {"head": [3, -48, 0], "chest": [0, -12, 0]}]]},
	"looks_up": {"seconds": 2.6, "moments": [[0.25, {"head": [15, 10, 0], "chest": [3, 0, 0]}], [0.70, {"head": [18, -8, 0], "chest": [3, 0, 0]}]]},
	"rolls": {"seconds": 2.4, "moments": [[0.22, {"head": [-4, 0, 13], "chest": [3, 0, 2]}], [0.50, {"head": [7, 0, 0], "chest": [6, 0, 0]}], [0.76, {"head": [-4, 0, -12], "chest": [2, 0, -2]}]]},
	"watch": {"seconds": 2.6, "hands": 0.5, "moments": [
		[0.24, {"left": Vector3(0.000, 1.200, -0.260), "elbow": Vector3(1.0, -0.5, 0.0), "head": [-25, 6, 0], "chest": [-2, 0, 0]}],
		[0.70, {"left": Vector3(0.000, 1.215, -0.255), "elbow": Vector3(1.0, -0.5, 0.0), "head": [-27, 6, 0], "chest": [-2, 0, 0]}]]},
	"neck": {"seconds": 2.6, "hands": 0.35, "moments": [
		[0.28, {"right": Vector3(0.085, 1.545, 0.070), "elbow": Vector3(1.0, 0.1, -0.5), "head": [-10, 0, 6], "chest": [1, 0, 0]}],
		[0.50, {"right": Vector3(0.070, 1.520, 0.080), "elbow": Vector3(1.0, 0.1, -0.5), "head": [-12, 6, 8], "chest": [1, 0, 0]}],
		[0.72, {"right": Vector3(0.085, 1.545, 0.070), "elbow": Vector3(1.0, 0.1, -0.5), "head": [-6, 0, 4], "chest": [1, 0, 0]}]]},
	"shades": {"seconds": 3.4, "hands": 0.08, "moments": [
		[0.20, {"right": Vector3(0.050, 1.690, -0.175), "elbow": Vector3(1.0, -0.35, -0.1), "head": [2, 0, 0], "chest": [1, 0, 0]}],
		[0.50, {"right": Vector3(0.050, 1.690, -0.175), "elbow": Vector3(1.0, -0.35, -0.1), "head": [4, 12, 0], "chest": [1, 3, 0]}],
		[0.80, {"right": Vector3(0.050, 1.690, -0.175), "elbow": Vector3(1.0, -0.35, -0.1), "head": [3, -8, 0], "chest": [1, 0, 0]}]]},
	"rubs": {"seconds": 3.6, "hands": 0.45, "moments": [
		[0.16, {"left": Vector3(-0.150, 1.200, -0.180), "right": Vector3(-0.140, 1.250, -0.200), "elbow": Vector3(1.0, -0.8, 0.2), "chest": [-5, 0, 0], "head": [-8, 0, 0]}],
		[0.32, {"left": Vector3(-0.150, 1.270, -0.180), "right": Vector3(-0.140, 1.180, -0.200), "elbow": Vector3(1.0, -0.8, 0.2), "chest": [-6, 2, 0], "head": [-9, 0, 0]}],
		[0.48, {"left": Vector3(-0.150, 1.200, -0.180), "right": Vector3(-0.140, 1.250, -0.200), "elbow": Vector3(1.0, -0.8, 0.2), "chest": [-6, -2, 0], "head": [-9, 0, 0]}],
		[0.64, {"left": Vector3(-0.150, 1.270, -0.180), "right": Vector3(-0.140, 1.180, -0.200), "elbow": Vector3(1.0, -0.8, 0.2), "chest": [-6, 2, 0], "head": [-6, 0, 0]}],
		[0.82, {"left": Vector3(-0.150, 1.210, -0.180), "right": Vector3(-0.140, 1.240, -0.200), "elbow": Vector3(1.0, -0.8, 0.2), "chest": [-3, 0, 0], "head": [0, 0, 0]}]]},
	# (Of anybody, at what happens.)
	"startles": {"feels": "surprised", "seconds": 1.1, "hands": 0.25, "moments": [
		[0.10, {"right": Vector3(0.190, 1.240, -0.270), "left": Vector3(0.190, 1.220, -0.270), "chest": [8, 0, 0], "head": [-9, 0, 0]}],
		[0.45, {"right": Vector3(0.190, 1.180, -0.270), "left": Vector3(0.190, 1.160, -0.270), "chest": [4, 0, 0], "head": [-2, 0, 0]}]]},
	"waves": {"feels": "pleased", "seconds": 1.9, "hands": 0.05, "moments": [
		[0.24, {"right": Vector3(0.270, 1.600, -0.240), "elbow": Vector3(1.0, -0.8, 0.1), "head": [3, 0, 3]}],
		[0.38, {"right": Vector3(0.350, 1.590, -0.230), "elbow": Vector3(1.0, -0.8, 0.1), "head": [3, 0, 3]}],
		[0.52, {"right": Vector3(0.250, 1.605, -0.240), "elbow": Vector3(1.0, -0.8, 0.1), "head": [2, 0, 3]}],
		[0.68, {"right": Vector3(0.340, 1.590, -0.230), "elbow": Vector3(1.0, -0.8, 0.1), "head": [0, 0, 0]}]]},
}
## Which of them go with speaking, and with listening. (The others have a reason: core/up_close.gd.)
const SAYING := ["beats", "offers", "chops", "to_self", "sweeps", "counts", "asks", "shrugs"]
const HEARING := ["nods", "tilts", "nods_slowly", "nods", "shakes", "laughs", "chin", "nods_slowly"]
const CLIP_ROWS := 28


class Gait:
	## KEPT rows of a turn for each bone.
	var turns: Array[Quaternion] = []
	## How far the hips are from where they are at rest, for each row.
	var hips := PackedVector3Array()
	## The ground one cycle covers (m).
	var cycle := 0.0
	## How long one takes where no ground is covered (s).
	var seconds := STANDING_SECONDS
	## Where both feet stay on the ground meanwhile: the ankles (on a body 1.76 m tall), and how far
	## the toes are turned out (radians). (Empty: they do not.)
	var feet: Array[Vector3] = []
	var toes: Array[float] = []


class Upper:
	## For each moment (one, where nothing moves): the chest and the head as they are to the
	## body, then the left arm, the right arm, the left forearm and the right one.
	var rows: Array = []
	var chest := false
	var arms := [false, false]
	var aims := false
	var seconds := 0.0


class Clip:
	## For each of CLIP_ROWS + 1 moments: what is on top of the back and of the head, then how the left arm,
	## the right arm, the left forearm and the right one are, and how much of that they are.
	var rows: Array = []
	var share := PackedFloat32Array()
	var arms := [false, false]
	var seconds := 1.0
	var hands := 0.2
	var feels := ""


static var _clips: Dictionary = {}
static var _uppers: Dictionary = {}
static var _gaits: Dictionary = {}
static var _standing: Dictionary = {}
static var _steady: Dictionary = {}
static var _poses: Dictionary = {}


## What is held in a hand (0 the left, 1 the right) has its middle here, seen from the forearm.
static func grasp(hand: int, in_by := GRASP) -> Vector3:
	return Vector3(in_by if hand == 0 else -in_by, -PALM, 0.0)


## The weight from one leg to the other and back, in one of the ways to stand.
static func standing(way := LOOSE) -> Gait:
	if not _standing.has(way):
		var how := {LEANING: _lean_at, CROUCHED: _crouch_at, KNEELING: _kneel_at, DANCING: _dance_at}
		_standing[way] = _worked_out(how.get(way, _stand_at.bind(way)))
		_standing[way].seconds = {KNEELING: 3.0, DANCING: 2.0}.get(way, STANDING_SECONDS)
		if not how.has(way):
			for i in 2:
				_standing[way].feet.append(_stands_at(i, CARRIES.get(way, 0.0)))
				_standing[way].toes.append(_toes_out(i, CARRIES.get(way, 0.0)))
	return _standing[way]


## The one for the `i`th of SPEEDS, upright or `low` (crouched: nobody runs like that, so the
## fastest are a quick step). Worked out when it is first asked for: all of them at once
## take a phone longer than a picture (core/made_ready.gd does it under the title).
static func gait(i: int, low := false, manner := ANYHOW) -> Gait:
	manner = ANYHOW if low or i >= ALIKE else manner
	var key := i + (SPEEDS.size() if low else 0) + 100 * manner
	if not _gaits.has(key):
		_gaits[key] = _gait(minf(SPEEDS[i], 2.8) if low else SPEEDS[i], low, MANNERS[manner])
	return _gaits[key]


## The one for someone who keeps to a speed, 0.7 m/s or more: made of the two nearest once,
## so that what they do needs only looking up. (Good for a little faster or slower too:
## the ground a cycle covers goes with its strides.)
static func steady(speed: float, low := false, manner := ANYHOW) -> Gait:
	var tenths := roundi(clampf(speed, SPEEDS[0], SPEEDS[-1]) * 10.0)
	if manner != ANYHOW:
		# (Fewer paces of each: there are more of them.)
		tenths = maxi(7, roundi(tenths / 3.0) * 3)
	var key := tenths + (1000 if low else 0) + 10000 * manner
	if not _steady.has(key):
		var i := 1
		while i < SPEEDS.size() - 1 and tenths * 0.1 > SPEEDS[i]:
			i += 1
		var slower := gait(i - 1, low, manner)
		var faster := gait(i, low, manner)
		var share := clampf((tenths * 0.1 - SPEEDS[i - 1]) / (SPEEDS[i] - SPEEDS[i - 1]), 0.0, 1.0)
		var out := Gait.new()
		for n in slower.turns.size():
			out.turns.append(slower.turns[n].slerp(faster.turns[n], share))
		for n in KEPT:
			out.hips.append(slower.hips[n].lerp(faster.hips[n], share))
		out.cycle = lerpf(slower.cycle, faster.cycle, share)
		_steady[key] = out
	return _steady[key]


static func _gait(speed: float, low: bool, manner: Dictionary) -> Gait:
	var g := {"arms": manner["arms"]}
	for key: String in ["late", "bend", "hang", "head", "chest", "wide", "toes", "sway", "knees", "over"]:
		g[key] = manner.get(key, 0.0)
	for key: String in ["roll", "turn", "bob"]:
		g[key] = manner.get(key, 1.0)
	var run := 0.0 if low else smoothstep(2.0, 2.8, speed)
	g["run"] = run
	g["low"] = 1.0 if low else 0.0
	# How long a cycle takes, and how much of it each foot is on the ground.
	var seconds := lerpf(1.036 * sqrt(1.4 / speed), 0.785 - 0.031 * speed, run) * (0.82 if low else 1.0) * float(manner.get("steps", 1.0))
	g["stance"] = lerpf(ON_THE_GROUND, 0.44 - 0.027 * speed, run)
	g["back"] = speed * seconds * g["stance"]
	g["strike"] = deg_to_rad(lerpf(minf(22.0, 14.0 * speed), 15.0, run))
	g["push"] = deg_to_rad(lerpf(minf(68.0, 36.0 + 17.0 * speed), minf(62.0, 22.0 + 10.0 * speed), run))
	g["lift"] = lerpf(0.022, 0.03 + 0.03 * speed, run)
	g["peak"] = lerpf(1.33, 2.1, run)
	g["meet"] = lerpf(0.30, 0.25, run)
	g["lean"] = deg_to_rad(30.0 if low else lerpf(2.0 + float(manner.get("lean", 0.0)), 5.0 + 1.3 * speed, run))
	g["share"] = clampf(speed / 1.4, 0.4, 1.0)
	g["speed"] = speed
	# Where the foot comes down.
	g["front"] = (g["back"] - 0.127) * lerpf(0.41, 0.33 + 0.008 * speed, run)
	# The hips are where the leg that carries wants them, with its knee as a real one is: all but
	# straight as the heel comes down and again with the body over it, giving a little between
	# the two; running, well bent under the weight.
	var middle: float = g["stance"] * 0.5
	g["middle"] = middle
	var over := _hips_over(middle, _long(lerpf(6.0 + float(g["knees"]), 43.0, run)), g)
	var walks := (over - _hips_over(0.0, _long(6.0 + float(g["knees"])), g)) / (1.0 - cos(2.0 * TAU * middle)) * float(g["bob"])
	g["rises"] = lerpf(walks, 0.0015 * speed - 0.035, run)
	g["high"] = CROUCH_HIPS if low else over - float(g["rises"])
	if low:
		g["rises"] = 0.022 * g["share"]
	# And never further from a foot than a leg reaches.
	for n in WORKED * 2:
		var at := n * 0.5 / WORKED
		g["high"] = minf(g["high"], _hips_over(at, LEG * 0.9985, g) - _bob(at, g))
	var out := _worked_out(_go_at.bind(g))
	out.cycle = speed * seconds
	return out


## From the hip to the ankle, with the knee bent so many degrees.
static func _long(knee: float) -> float:
	return sqrt(Body.THIGH * Body.THIGH + Body.SHIN * Body.SHIN + 2.0 * Body.THIGH * Body.SHIN * cos(deg_to_rad(knee)))


## How high the hips are with the left leg this long (m), at a moment of the cycle.
static func _hips_over(at: float, leg: float, g: Dictionary) -> float:
	var foot := _foot(at, g)
	var socket := _hips(at, g) * Vector3(-0.092, 0.0, 0.0)
	var aside := -_apart(g) - _swayed(at, g) - socket.x
	var ahead := foot.x + socket.z
	return foot.y - socket.y + sqrt(maxf(0.05, leg * leg - aside * aside - ahead * ahead))


## How the hips are turned at a moment of the cycle: with the leg that is ahead, and down on
## the side that is carried.
static func _hips(at: float, g: Dictionary) -> Quaternion:
	var yaw := -deg_to_rad(lerpf(7.0 * g["turn"], 8.0, g["run"])) * float(g["share"]) * cos(TAU * at)
	return Quaternion.from_euler(Vector3(-g["lean"] * 0.3, yaw, _hips_roll(at, g)))


static func _hips_roll(at: float, g: Dictionary) -> float:
	return -deg_to_rad(lerpf(4.0 * g["roll"], 3.0, g["run"])) * float(g["share"]) * _carries(at, g)


## 1: the left foot carries, -1: the right one.
static func _carries(at: float, g: Dictionary) -> float:
	return cos(TAU * (at - g["stance"] * 0.5))


## How far the hips are over to the right (m): towards the foot that carries.
static func _swayed(at: float, g: Dictionary) -> float:
	return -lerpf(0.022, 0.008, g["run"]) * _carries(at, g)


## How far each foot is from the middle (m).
static func _apart(g: Dictionary) -> float:
	return lerpf(0.068 + g["wide"], 0.06, g["run"]) + 0.034 * g["low"]


## The height of the hips above their mean: walking they are lowest with both feet down,
## running while a foot is.
static func _bob(at: float, g: Dictionary) -> float:
	return g["rises"] * cos(2.0 * TAU * (at - g["middle"]))


## Where a foot is at a moment of its own cycle, which begins as it comes down: how far the
## ankle is ahead of the hips, how high it is, and how far the toes are up (radians).
## In the air it goes on as it left the ground, comes up behind (the knee folds), and is
## already going back a little as it comes down.
static func _foot(at: float, g: Dictionary) -> Vector3:
	var stance: float = g["stance"]
	if at < stance:
		return _planted(at / stance, g)
	var w := (at - stance) / (1.0 - stance)
	var from := _planted(1.0, g)
	var to := _planted(0.0, g)
	var longer := (1.0 - stance) / stance  # (the air, beside the ground)
	var leaves := (from - _planted(0.98, g)) / 0.02 * longer * 0.28
	var meets := Vector3(-float(g["back"]) * longer * float(g["meet"]), -lerpf(0.12, 0.3, g["run"]), 0.0)
	var w2 := w * w
	var w3 := w2 * w
	var out := from * (2.0 * w3 - 3.0 * w2 + 1.0) + leaves * (w3 - 2.0 * w2 + w) + to * (3.0 * w2 - 2.0 * w3) + meets * (w3 - w2)
	var early: float = g["peak"]
	var top := early / (early + 3.0)
	out.y += g["lift"] * pow(w / top, early) * pow((1.0 - w) / (1.0 - top), 3.0)
	return out


## The same with the foot on the ground, `u` of the way from coming down to going up.
static func _planted(u: float, g: Dictionary) -> Vector3:
	var flat: float = g["front"] - g["back"] * u
	var pitch: float = g["strike"] * (1.0 - smoothstep(0.0, 0.10, u)) - g["push"] * pow(maxf(0.0, u - 0.31) / 0.69, 2.4)
	var over := rolled(pitch)
	return Vector3(flat + over.x, over.y, pitch)


## Where the ankle is (ahead, up) with the toes `pitch` up, on a foot that stays where it is on the ground:
## over the heel while the toes are up; over the ball, then the tip of the toes, while the heel is.
static func rolled(pitch: float) -> Vector2:
	var on_tip := smoothstep(0.20, 0.36, -pitch)
	var pivot := HEEL if pitch > 0.0 else lerpf(BALL, TIP.x, on_tip)
	return Vector2(-pivot, Body.ANKLE - TIP.y * on_tip).rotated(pitch) + Vector2(pivot, 0.0)


static func _go_at(at: float, g: Dictionary) -> Array:
	var run: float = g["run"]
	var share: float = g["share"]
	var turn := cos(TAU * at)  # 1: the left foot is ahead
	var carry := _carries(at, g)
	var hips_yaw := -deg_to_rad(lerpf(7.0 * g["turn"], 8.0, run)) * share * turn
	var hips_roll := _hips_roll(at, g)
	var chest_yaw := deg_to_rad(lerpf(6.0, 11.0, run)) * share * turn
	var hips := _hips(at, g)
	var middle := Vector3(_swayed(at, g), g["high"] + _bob(at, g), 0.0)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion.from_euler(Vector3(-g["lean"] * 0.7 + deg_to_rad(g["chest"]) * (1.0 - run), chest_yaw - hips_yaw, -hips_roll * 1.2 + deg_to_rad(g["sway"]) * (1.0 - run) * share * carry))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(g["lean"] * 0.8 + deg_to_rad(-g["head"] - g["chest"]) * (1.0 - run), -chest_yaw * 0.85, hips_roll * 0.2 - deg_to_rad(g["sway"]) * 0.7 * (1.0 - run) * share * carry))
	if g["over"] != 0.0:
		var over := deg_to_rad(g["over"]) * (1.0 - run)
		out[Body.SPINE] *= Quaternion(Vector3.BACK, over)
		out[Body.HEAD] = Quaternion(Vector3.BACK, -over * 0.8) * out[Body.HEAD]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var foot := _foot(fposmod(at + 0.5 * i, 1.0), g)
		reach(out, i, middle, hips, Vector3(side * _apart(g), foot.y, -foot.x), foot.z, deg_to_rad(6.0 + g["toes"] * (1.0 - run)))
		# (An arm hangs from the shoulder: it comes a little after the leg, and the forearm after that.)
		var late: float = g["late"] * (1.0 - run)
		var after := cos(TAU * (at - late * 2.2)) * side
		var ahead: float = cos(TAU * (at - late)) * side  # 1: this arm is ahead, the other side's leg being
		var swing := deg_to_rad(lerpf(-3.0 + 18.0 * share * ahead * float(g["arms"][i]), -13.0 + (24.0 + 1.5 * g["speed"]) * ahead, run))
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(swing + g["lean"], 0.0, side * deg_to_rad(lerpf(5.0 + g["hang"], 9.0, run))))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(11.0 + g["bend"] + 38.0 * g["low"] + 7.5 * share * float(g["arms"][i]) * (after + 1.0), 90.0 + 5.0 * ahead, run)))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## Where a foot of somebody who stands is (its ankle), and how far its toes are turned out (radians):
## under them, or ahead and to the side when the other one carries. (With the weight on neither they are
## not level: nobody's are.)
static func _stands_at(i: int, carries: float) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	if carries == 0.0:
		return Vector3(side * 0.110, Body.ANKLE, 0.012 - 0.022 * i)
	return Vector3(side * 0.088, Body.ANKLE, 0.018) if side == carries else Vector3(side * 0.138, Body.ANKLE, -0.100)


static func _toes_out(i: int, carries: float) -> float:
	if carries == 0.0:
		return deg_to_rad(5.0 + 13.0 * i)
	return deg_to_rad(6.0 if (i == 0) == (carries < 0.0) else 25.0)


## Standing: both feet stay where they are, the weight goes from one leg to the other and
## back (the hip over the free leg drops and its knee gives), and the chest rises and falls.
## On one of CARRIES it stays, and is only eased a little.
static func _stand_at(at: float, way: int) -> Array:
	var over := clampf(1.5 * sin(TAU * at), -1.0, 1.0)
	over = over * (1.5 - 0.5 * over * over)
	var carries: float = CARRIES.get(way, 0.0)
	# Now and then something to one side, then to the other.
	var looks := 17.0 * (smoothstep(0.20, 0.25, at) - smoothstep(0.39, 0.46, at)) - 13.0 * (smoothstep(0.66, 0.71, at) - smoothstep(0.80, 0.87, at))
	if carries != 0.0:
		over = carries * (1.25 + 0.15 * sin(TAU * at))
	var bowed: float = BOWED.get(way, 0.0)
	if bowed != 0.0:
		looks *= 0.3  # (at what is in their hand)
	var breath := sin(2.0 * TAU * at)
	var hips := Quaternion.from_euler(Vector3(deg_to_rad(1.5), deg_to_rad(5.0) * over, deg_to_rad(5.4) * over))
	var middle := Vector3(0.042 * over, Body.HIP_HEIGHT - 0.004 - 0.006 * absf(over) - 0.002 * absf(carries), -0.008 - 0.026 * absf(carries))  # (over the feet, one of which is ahead)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion.from_euler(Vector3(deg_to_rad(-1.6 + 1.3 * breath), deg_to_rad(-6.0) * over, deg_to_rad(-8.6) * over))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(deg_to_rad(0.6 - 1.1 * breath + bowed), deg_to_rad(5.0 * sin(TAU * at + 0.8) + looks), deg_to_rad(3.4) * over))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		reach(out, i, middle, hips, _stands_at(i, carries), 0.0, _toes_out(i, carries))
		if HANDS.has(way) and HANDS[way][i] != null:
			hold_at(out, i, HANDS[way][i], HANDS[way][2])
			if ROLLED.has(way):
				out[Body.FORE_L + i] *= Quaternion(Vector3.UP, -side * deg_to_rad(ROLLED[way]))
			continue
		# (The arm on the side that drops hangs further out, ahead of the other and more bent: two
		# that hang alike are a dummy's.)
		var free := 0.5 - 0.5 * side * over
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(deg_to_rad(-8.0 + 11.0 * free), side * deg_to_rad(8.0 + 16.0 * free), side * deg_to_rad(4.0 + 4.0 * free + 0.7 * breath)))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(9.0 + 19.0 * free + 1.5 * breath))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## Leaning back on a wall: the shoulders and one sole against it, the other foot out in
## front, the arms crossed.
static func _lean_at(at: float) -> Array:
	var breath := sin(2.0 * TAU * at)
	var hips := Quaternion(Vector3.RIGHT, deg_to_rad(8.0))
	var middle := Vector3(0.0, 0.885, 0.02)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion(Vector3.RIGHT, deg_to_rad(-1.0 + 0.9 * breath))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(deg_to_rad(-9.0 - 0.8 * breath), deg_to_rad(14.0) * sin(TAU * at), 0.0))
	reach(out, 0, middle, hips, Vector3(-0.100, Body.ANKLE, -0.165), 0.0, deg_to_rad(8.0))
	reach(out, 1, middle, hips, Vector3(0.105, 0.40, 0.140), deg_to_rad(-84.0), 0.0)
	for i in 2:
		hold_at(out, i, HANDS[LEANING][i], HANDS[LEANING][2])
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## Crouched and still: one foot ahead, on the ball of the other, the hands before the knees.
static func _crouch_at(at: float) -> Array:
	var breath := sin(2.0 * TAU * at)
	var hips := Quaternion(Vector3.RIGHT, deg_to_rad(-12.0))
	var middle := Vector3(0.0, CROUCH_HIPS - 0.03, 0.05)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion(Vector3.RIGHT, deg_to_rad(-17.0 + breath))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(deg_to_rad(23.0), deg_to_rad(10.0) * sin(TAU * at), 0.0))
	reach(out, 0, middle, hips, Vector3(-0.115, Body.ANKLE, -0.170), 0.0, deg_to_rad(8.0))
	reach(out, 1, middle, hips, Vector3(0.115, _heel_up(25.0), 0.185), deg_to_rad(-25.0), deg_to_rad(12.0))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(deg_to_rad(38.0 - 6.0 * i), side * deg_to_rad(-14.0), side * deg_to_rad(9.0)))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(58.0 + 6.0 * i + 1.5 * breath))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## On the right knee, bent over something low in front, the hands busy at it.
static func _kneel_at(at: float) -> Array:
	var hips := Quaternion(Vector3.RIGHT, deg_to_rad(-9.0))
	var middle := Vector3(0.0, 0.50, 0.05)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion.from_euler(Vector3(deg_to_rad(-24.0 + 2.0 * sin(TAU * at)), deg_to_rad(3.0) * sin(TAU * at), 0.0))
	out[Body.HEAD] = Quaternion(Vector3.RIGHT, deg_to_rad(-6.0 + 3.0 * sin(TAU * at + 1.0)))
	reach(out, 0, middle, hips, Vector3(-0.120, Body.ANKLE, -0.390), 0.0, deg_to_rad(6.0))
	reach(out, 1, middle, hips, Vector3(0.110, 0.115, 0.440), deg_to_rad(-72.0), 0.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var work := sin(3.0 * TAU * at + PI * i)
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(deg_to_rad(52.0 + 5.0 * work), side * deg_to_rad(16.0), side * deg_to_rad(6.0)))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(34.0 - 9.0 * work))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## Dancing on the spot, two beats a second: the knees give on every beat, the hips go from
## side to side, and the arms pump against them.
static func _dance_at(at: float) -> Array:
	var over := sin(2.0 * TAU * at)
	var dip := 0.5 - 0.5 * cos(4.0 * TAU * at)
	var turn := sin(2.0 * TAU * at + 0.7)
	var hips := Quaternion.from_euler(Vector3(deg_to_rad(-3.0), deg_to_rad(12.0) * turn, deg_to_rad(6.0) * over))
	var middle := Vector3(0.050 * over, Body.HIP_HEIGHT - 0.035 - 0.045 * dip, 0.02)
	var out := _rest()
	out[Body.HIPS] = hips
	out[Body.SPINE] = Quaternion.from_euler(Vector3(deg_to_rad(-6.0 * dip), deg_to_rad(-24.0) * turn, deg_to_rad(-11.0) * over))
	out[Body.HEAD] = Quaternion.from_euler(Vector3(deg_to_rad(7.0 - 11.0 * dip), deg_to_rad(12.0) * turn, deg_to_rad(5.0) * over))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		# (The heel of the leg the weight has left comes up.)
		var heel := 28.0 * maxf(0.0, -side * over)
		reach(out, i, middle, hips, Vector3(side * 0.145, _heel_up(heel), 0.0), deg_to_rad(-heel), deg_to_rad(14.0))
		var pump := sin(2.0 * TAU * at + PI * i)
		out[Body.ARM_L + i] = Quaternion.from_euler(Vector3(deg_to_rad(26.0 + 24.0 * pump), side * deg_to_rad(12.0), side * deg_to_rad(20.0 + 6.0 * dip)))
		out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, deg_to_rad(92.0 + 16.0 * pump))
	return [out, middle - Vector3(0, Body.HIP_HEIGHT, 0)]


## How high the ankle is with the toes on the ground and the heel up by so many degrees.
static func _heel_up(degrees: float) -> float:
	return BALL * sin(deg_to_rad(degrees)) + Body.ANKLE * cos(deg_to_rad(degrees))


## One of UPPER, worked out the first time anyone does it.
static func upper(pose: String) -> Upper:
	if not _uppers.has(pose):
		var how: Dictionary = UPPER[pose]
		var out := Upper.new()
		out.aims = how.get("aims", false)
		out.seconds = how.get("seconds", 0.0)
		for n in (GESTURE if out.seconds > 0.0 else 1):
			var moment: Dictionary = _gesture(pose, float(n) / GESTURE) if out.seconds > 0.0 else how
			out.chest = moment.has("chest")
			var bones := _rest()
			var chest := _turned(moment.get("chest", [0, 0]))
			for i in 2:
				if moment["palms"][i] == null:
					continue
				out.arms[i] = true
				# (Where that is to a chest turned like this.)
				var own := Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
				var waist := Vector3(0, 1.06, 0.01)
				var palm: Vector3 = waist + chest.inverse() * ((moment["palms"][i] as Vector3) * own - waist)
				var elbow: Vector3 = chest.inverse() * ((moment["elbows"][i] as Vector3) * own)
				hold_at(bones, i, palm * own, elbow * own)
			var row: Array[Quaternion] = [chest, _turned(moment.get("head", [0, 0])), bones[Body.ARM_L], bones[Body.ARM_R], bones[Body.FORE_L], bones[Body.FORE_R]]
			out.rows.append(row)
		_uppers[pose] = out
	return _uppers[pose]


## One of CLIPS, worked out the first time anyone does it.
static func clip(name_: String) -> Clip:
	if _clips.has(name_):
		return _clips[name_]
	var how: Dictionary = CLIPS[name_]
	var out := Clip.new()
	out.seconds = how["seconds"]
	out.hands = how.get("hands", 0.2)
	out.feels = how.get("feels", "")
	var moments: Array = how["moments"]
	for i in 2:
		out.arms[i] = moments[0][1].has("left" if i == 0 else "right")
	var held: Array = []
	for moment: Array in moments:
		var says: Dictionary = moment[1]
		var bones := _rest()
		for i in 2:
			if not out.arms[i]:
				continue
			hold_at(bones, i, says["left" if i == 0 else "right"], says.get("elbow", Vector3(0.7, -0.7, 0.6)))
			bones[Body.FORE_L + i] *= Quaternion(Vector3.UP, (1.0 if i == 0 else -1.0) * deg_to_rad(says.get("roll", 0.0)))
		held.append([_nodded(says.get("chest", [0, 0, 0])), _nodded(says.get("head", [0, 0, 0])), bones[Body.ARM_L], bones[Body.ARM_R], bones[Body.FORE_L], bones[Body.FORE_R]])
	for n in CLIP_ROWS + 1:
		var at := float(n) / CLIP_ROWS
		var k := 0
		while k < moments.size() - 1 and at > moments[k + 1][0]:
			k += 1
		var next := mini(k + 1, moments.size() - 1)
		var between := 0.0 if next == k else smoothstep(0.0, 1.0, clampf((at - moments[k][0]) / (moments[next][0] - moments[k][0]), 0.0, 1.0))
		var share := smoothstep(0.0, moments[0][0], at) * (1.0 - smoothstep(moments[-1][0], 1.0, at))
		var row: Array[Quaternion] = []
		for part in 6:
			var turn: Quaternion = (held[k][part] as Quaternion).slerp(held[next][part], between)
			row.append(Quaternion.IDENTITY.slerp(turn, share) if part < 2 else turn)
		out.rows.append(row)
		out.share.append(share)
	_clips[name_] = out
	return out


## Degrees up, to the left, and over to the left.
static func _nodded(how: Array) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(how[0]), deg_to_rad(how[1]), deg_to_rad(how[2])))


## Degrees up and to the left.
static func _turned(how: Array) -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(how[1])) * Quaternion(Vector3.RIGHT, deg_to_rad(how[0]))


## A moment (0 to 1) of a gesture, as a line of UPPER says it.
static func _gesture(pose: String, at: float) -> Dictionary:
	if pose == "sweep":
		# The broom goes to and fro before the feet: the upper hand steers, the lower one pulls.
		var over := sin(TAU * at)
		return {"chest": [-13, 9.0 * over], "head": [-24, 4.0 * over],
			"palms": [Vector3(0.050 + 0.070 * over, 0.960 + 0.015 * cos(TAU * at), -0.380), Vector3(0.050 + 0.020 * over, 1.240, -0.265)],
			"elbows": [Vector3(0.8, -0.4, 0.6), Vector3(1.0, -0.4, 0.4)]}
	if pose == "cheer":
		# Clapping over the head, and between two rounds of it the arms thrown up and wide.
		var wide := smoothstep(0.62, 0.70, at) - smoothstep(0.92, 1.0, at)
		var apart := lerpf(0.035 + 0.100 * (0.5 + 0.5 * cos(TAU * at * 6.0)), 0.330 + 0.030 * sin(TAU * at * 4.0), wide)
		var palm := Vector3(apart, 1.800 + 0.060 * wide + 0.015 * sin(TAU * at * 6.0), -0.150)
		return {"chest": [4, 5.0 * sin(TAU * at)], "head": [7, 5.0 * sin(TAU * at)],
			"palms": [palm, palm], "elbows": [Vector3(1.0, -0.2, 0.0), Vector3(1.0, -0.2, 0.0)]}
	if pose == "serve":
		# At a counter: something is put together with both hands, and wiped away round it.
		var turn := TAU * at
		return {"chest": [-7, 5.0 * sin(turn)], "head": [-16, 6.0 * sin(turn + 0.4)],
			"palms": [Vector3(0.110 + 0.020 * sin(turn * 3.0), 1.090, -0.345), Vector3(0.130 + 0.090 * sin(turn), 1.085 + 0.012 * sin(turn * 4.0), -0.370 + 0.050 * cos(turn * 2.0))],
			"elbows": [Vector3(0.8, -0.6, 0.5), Vector3(0.8, -0.6, 0.5)]}
	if pose == "play":
		# One hand on a stick, the other on the buttons.
		var stick := sin(TAU * at * 2.0)
		return {"chest": [-6, 2.0 * stick], "head": [-11, 0],
			"palms": [Vector3(0.120 + 0.025 * stick, 1.075, -0.400), Vector3(0.105, 1.045 + 0.014 * sin(TAU * at * 6.0), -0.405)],
			"elbows": [Vector3(0.7, -0.8, 0.5), Vector3(0.7, -0.8, 0.5)]}
	if pose == "box":
		# Guard up, and a left and a right out of it.
		var one := pow(maxf(0.0, sin(TAU * at)), 3.0)
		var two := pow(maxf(0.0, -sin(TAU * at)), 3.0)
		return {"chest": [-6, 22.0 * (two - one)], "head": [-2, 0],
			"palms": [Vector3(0.085, 1.450, -0.260).lerp(Vector3(0.020, 1.430, -0.600), one), Vector3(0.095, 1.440, -0.240).lerp(Vector3(0.020, 1.420, -0.600), two)],
			"elbows": [Vector3(0.5, -1.0, 0.1), Vector3(0.5, -1.0, 0.1)]}
	# Loading: the right hand has the weapon before the chest, the left goes to the belt and back.
	var away := smoothstep(0.16, 0.42, at) - smoothstep(0.54, 0.82, at)
	var two_handed := pose != "reload_one"
	var grip := Vector3(0.140, 1.225, -0.250) if two_handed else Vector3(0.095, 1.285, -0.330)
	var breech := Vector3(-0.055, 1.235, -0.370) if two_handed else Vector3(-0.075, 1.245, -0.355)
	var belt := Vector3(0.120, 1.020, -0.150) if pose == "reload_rounds" else Vector3(0.200, 0.960, -0.080)
	return {"chest": [-5, -12 if two_handed else -4], "head": [-20, 4],
		"palms": [breech.lerp(belt, away), grip + Vector3(0.0, 0.012 * away, 0.0)],
		"elbows": [Vector3(0.8, -0.9, 0.3), Vector3(0.9, -1.0, 0.3)]}


## Bends arm `i` so that its palm is at `palm` on the resting body (x towards its own side)
## and its elbow points to `elbow`.
static func hold_at(out: Array[Quaternion], i: int, palm: Vector3, elbow: Vector3) -> void:
	var own := Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	var upper := Body.SHOULDER.y - Body.ELBOW.y
	var way := (palm - Body.SHOULDER) * own
	var far := clampf(way.length(), 0.08, upper + PALM - 0.001)
	var bend := PI - acos((upper * upper + PALM * PALM - far * far) / (2.0 * upper * PALM))
	# The same three directions on the arm hanging down and on the arm as it should be:
	# to the palm, to the elbow, and across both.
	var hanging := Vector3(0.0, -upper - PALM * cos(bend), -PALM * sin(bend)).normalized()
	var aim := way.normalized()
	out[Body.ARM_L + i] = Quaternion(_facing(aim, elbow * own) * _facing(hanging, Vector3.BACK).transposed())
	out[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, bend)


static func _facing(aim: Vector3, aside: Vector3) -> Basis:
	var out := (aside - aim * aim.dot(aside)).normalized()
	return Basis(aim, out, aim.cross(out))


## Bends leg `i` so that its ankle is at `ankle`, the toes `pitch` up and `aside` outward.
static func reach(out: Array[Quaternion], i: int, middle: Vector3, hips: Quaternion, ankle: Vector3, pitch: float, aside: float) -> void:
	var side := -1.0 if i == 0 else 1.0
	var way := ankle - (middle + hips * Vector3(side * 0.092, 0.0, 0.0))
	var far := clampf(way.length(), 0.3, LEG - 0.0005)
	var knee := PI - acos(clampf((Body.THIGH * Body.THIGH + Body.SHIN * Body.SHIN - far * far) / (2.0 * Body.THIGH * Body.SHIN), -1.0, 1.0))
	var ahead := acos(clampf((Body.THIGH * Body.THIGH + far * far - Body.SHIN * Body.SHIN) / (2.0 * Body.THIGH * far), -1.0, 1.0))
	var thigh := Quaternion(Vector3.BACK, atan2(way.x, -way.y)) * Quaternion(Vector3.RIGHT, atan2(-way.z, Vector2(way.x, way.y).length()) + ahead)
	var shin := Quaternion(Vector3.RIGHT, -knee)
	out[Body.THIGH_L + i] = hips.inverse() * thigh
	out[Body.SHIN_L + i] = shin
	out[Body.FOOT_L + i] = (thigh * shin).inverse() * Quaternion.from_euler(Vector3(pitch, -side * aside, 0.0))


static func _rest() -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	out.resize(Body.BONES)
	out.fill(Quaternion.IDENTITY)
	return out


## A table out of what `at_moment` says for the moments of a cycle (0 to 1).
static func _worked_out(at_moment: Callable) -> Gait:
	var rows: Array = []
	for n in WORKED:
		rows.append(at_moment.call(float(n) / WORKED))
	var out := Gait.new()
	var between := KEPT / WORKED
	for n in KEPT:
		var one: Array = rows[n / between]
		var two: Array = rows[(n / between + 1) % WORKED]
		var share := float(n % between) / between
		for bone in Body.BONES:
			out.turns.append((one[0][bone] as Quaternion).slerp(two[0][bone], share))
		out.hips.append((one[1] as Vector3).lerp(two[1], share))
	return out


## The poses that are held: how each limb is turned, in degrees as [forward, out to its own
## side], the left one and the right one (the same, where there is one). A third number turns
## it about its own length, the palms down.
const HELD := {
	"sit": {"thigh": [[88, 5]], "shin": [[-88, 0]], "arm": [[17, 6]], "fore": [[44, 0]], "spine": 2},
	# (Sitting with nothing to do, the hands on the thighs: aboard a train or a bus.)
	"aboard": {"thigh": [[88, 5]], "shin": [[-88, 0]], "arm": [[-3, 8]], "fore": [[76, -21, 75]], "spine": 2},
	# (Sitting, a cup or a fork at the mouth.)
	"sip": {"thigh": [[88, 5]], "shin": [[-88, 0]], "arm": [[17, 6], [58, -14]], "fore": [[44, 0], [118, 0]], "spine": 1, "head": 5},
	"drive": {"thigh": [[90, 5]], "shin": [[-32, 0]], "arm": [[34, 5]], "fore": [[42, 0]], "spine": 2},
	# (Nothing holds them up any more but the seat they are in, a car's and an upright one; and sitting
	# with the hands up.)
	"slumped": {"thigh": [[90, 9], [88, 4]], "shin": [[-32, 0]], "arm": [[10, 7], [26, 3]], "fore": [[12, 0], [22, 0]], "spine": -15, "head": -36},
	"slumped_up": {"thigh": [[86, 10], [88, 5]], "shin": [[-86, 0]], "arm": [[8, 9], [24, 5]], "fore": [[10, 0], [26, 0]], "spine": -20, "head": -34},
	"hands_up_sitting": {"thigh": [[88, 5]], "shin": [[-88, 0]], "arm": [[92, 38]], "fore": [[82, 0]], "spine": 2, "head": 3},
	"ride": {"thigh": [[75, 12]], "shin": [[-80, 0]], "foot": [[5, 0]], "arm": [[44, 4]], "fore": [[26, 0]], "spine": -12, "head": 8},
	"down": {"thigh": [[4, 9], [14, 6]], "shin": [[-9, 0], [-34, 0]], "foot": [[-20, 0]], "arm": [[-9, 64], [-7, 38]], "fore": [[6, 0], [12, 0]], "head": 4},
	"prone": {"thigh": [[1, 9], [5, 7]], "shin": [[-4, 0], [-10, 0]], "foot": [[-58, 0]], "arm": [[165, 34], [150, 52]], "fore": [[28, 0], [48, 0]], "head": 12},
	"sunbathe": {"thigh": [[5, 5], [46, 3]], "shin": [[-6, 0], [-86, 0]], "foot": [[-20, 0], [-4, 0]], "arm": [[-5, 16], [156, 26]], "fore": [[12, 0], [118, 0]], "head": 10},
	"thrown": {"thigh": [[34, 12], [-18, 9]], "shin": [[-42, 0], [-26, 0]], "foot": [[-24, 0]], "arm": [[30, 98], [18, 84]], "fore": [[26, 0], [44, 0]], "spine": -6},
}


## Moves that go through a few moments: how far on each is (0 to 1), and how the limbs are
## then, as in HELD, with "hips", how high they are over where the feet are said to be (m).
## "climb" goes round: a cycle is two rungs. (`Humanoid.stage`)
const STAGES := {
	# Hanging from an edge by the hands, 2.1 m over the feet; then up on it: pulled up, pressed
	# up, a knee on it, and standing (core/climbing.gd says how high the feet are at each).
	"mantle": [
		[0.0, {"thigh": [[7, 3], [-5, 3]], "shin": [[-16, 0], [-24, 0]], "foot": [[-35, 0]], "arm": [[150, 3]], "fore": [[4, 0]], "head": 14, "hips": 0.92}],
		[0.35, {"thigh": [[42, 5], [8, 4]], "shin": [[-78, 0], [-34, 0]], "foot": [[-25, 0]], "arm": [[118, 12]], "fore": [[104, 0]], "spine": -8, "head": 10, "hips": 0.92}],
		[0.6, {"thigh": [[18, 4], [70, 8]], "shin": [[-22, 0], [-104, 0]], "foot": [[-20, 0]], "arm": [[34, 16]], "fore": [[18, 0]], "spine": -34, "head": 14, "hips": 0.92}],
		[0.8, {"thigh": [[96, 6], [52, 6]], "shin": [[-112, 0], [-104, 0]], "foot": [[12, 0], [-30, 0]], "arm": [[52, 12]], "fore": [[26, 0]], "spine": -42, "head": 22, "hips": 0.56}],
		[1.0, {"thigh": [[14, 3], [-8, 3]], "shin": [[-22, 0], [-16, 0]], "arm": [[10, 8]], "fore": [[26, 0]], "spine": -6, "hips": 0.90}]],
	# Over something low on one hand, the knees drawn up beside it.
	"vault": [
		[0.0, {"thigh": [[52, 4], [-14, 4]], "shin": [[-62, 0], [-38, 0]], "foot": [[-10, 0], [-35, 0]], "arm": [[72, 4], [48, 8]], "fore": [[16, 0], [30, 0]], "spine": -16, "head": 10, "hips": 0.90}],
		[0.45, {"thigh": [[98, -4], [82, 14]], "shin": [[-100, 0], [-84, 0]], "foot": [[-15, 0]], "arm": [[40, 16], [-28, 40]], "fore": [[4, 0], [34, 0]], "spine": -30, "head": 20, "hips": 0.80}],
		[0.78, {"thigh": [[62, 4], [44, 8]], "shin": [[-34, 0], [-104, 0]], "foot": [[4, 0], [-20, 0]], "arm": [[10, 30], [16, 34]], "fore": [[28, 0]], "spine": -14, "head": 6, "hips": 0.90}],
		[1.0, {"thigh": [[30, 3], [-16, 3]], "shin": [[-40, 0], [-34, 0]], "arm": [[-24, 8], [30, 8]], "fore": [[70, 0]], "spine": -12, "head": 6, "hips": 0.88}]],
	"climb": [
		[0.0, {"thigh": [[30, 7], [82, 9]], "shin": [[-48, 0], [-106, 0]], "foot": [[14, 0], [18, 0]], "arm": [[150, 3], [98, 8]], "fore": [[14, 0], [72, 0]], "head": 12, "hips": 0.82}],
		[0.5, {"thigh": [[82, 9], [30, 7]], "shin": [[-106, 0], [-48, 0]], "foot": [[18, 0], [14, 0]], "arm": [[98, 8], [150, 3]], "fore": [[72, 0], [14, 0]], "head": 12, "hips": 0.82}],
		[1.0, {"thigh": [[30, 7], [82, 9]], "shin": [[-48, 0], [-106, 0]], "foot": [[14, 0], [18, 0]], "arm": [[150, 3], [98, 8]], "fore": [[14, 0], [72, 0]], "head": 12, "hips": 0.82}]],
	# Along the ground on a hip and a hand, one leg out ahead.
	"slide": [
		[0.0, {"thigh": [[42, 4], [78, 16]], "shin": [[-8, 0], [-124, 0]], "foot": [[8, 0], [-10, 0]], "arm": [[34, 34], [-58, 26]], "fore": [[34, 0], [6, 0]], "spine": -12, "head": -20, "hips": 0.24, "tip": 44}]],
	# Falling free, face down: spread out on the air (0), and head first with the arms back (1).
	"skydive": [
		[0.0, {"thigh": [[-14, 24]], "shin": [[-58, 0]], "foot": [[-40, 0]], "arm": [[-14, 104]], "fore": [[26, 0]], "spine": 10, "head": 26, "hips": 0.9, "tip": -84}],
		[1.0, {"thigh": [[-3, 4]], "shin": [[-5, 0]], "foot": [[-55, 0]], "arm": [[-16, 13]], "fore": [[5, 0]], "spine": 0, "head": 14, "hips": 0.9, "tip": -142}]],
	# Hanging from a parachute, the hands up at its toggles (0) and those pulled down (1).
	"canopy": [
		[0.0, {"thigh": [[24, 6], [13, 7]], "shin": [[-22, 0], [-30, 0]], "foot": [[-26, 0]], "arm": [[158, 16]], "fore": [[26, 0]], "head": 4, "hips": 0.92}],
		[1.0, {"thigh": [[46, 6], [38, 7]], "shin": [[-34, 0], [-40, 0]], "foot": [[-6, 0]], "arm": [[22, 22]], "fore": [[58, 0]], "spine": -8, "head": -8, "hips": 0.92}]],
	# In the air: going up (0), and down again with the legs reaching for the ground (1).
	"leap": [
		[0.0, {"thigh": [[64, 3], [-12, 3]], "shin": [[-72, 0], [-36, 0]], "foot": [[-20, 0], [-40, 0]], "arm": [[-22, 14], [58, 10]], "fore": [[58, 0], [70, 0]], "spine": -8, "hips": 0.92}],
		[1.0, {"thigh": [[34, 5], [12, 5]], "shin": [[-44, 0], [-32, 0]], "foot": [[-16, 0], [-26, 0]], "arm": [[26, 44], [12, 48]], "fore": [[42, 0], [46, 0]], "spine": -12, "head": -6, "hips": 0.92}]],
	# On the back on a bench, a bar let down to the chest (0) and pushed up (1).
	"press": [
		[0.0, {"thigh": [[4, 12]], "shin": [[-84, 0]], "arm": [[14, 58]], "fore": [[104, 0]], "head": 4, "hips": 0.58, "tip": 90}],
		[1.0, {"thigh": [[4, 12]], "shin": [[-84, 0]], "arm": [[86, 14]], "fore": [[8, 0]], "head": 4, "hips": 0.58, "tip": 90}]],
	# Up off the back: the knees drawn up, sitting with the hands behind, over onto a foot and the
	# other knee, and up. And off the front: the hands under the shoulders, on hands and knees, a
	# foot forward.
	"rise_back": [
		[0.0, {"thigh": [[42, 8], [14, 9]], "shin": [[-74, 0], [-18, 0]], "arm": [[-10, 40], [18, 30]], "fore": [[34, 0], [58, 0]], "spine": -14, "head": -22, "hips": 0.15, "tip": 80}],
		[0.3, {"thigh": [[92, 8], [60, 10]], "shin": [[-103, 0], [-30, 0]], "foot": [[10, 0], [0, 0]], "arm": [[-38, 22], [-30, 26]], "fore": [[10, 0]], "spine": -30, "head": -12, "hips": 0.17, "tip": 38}],
		[0.43, {"thigh": [[98, 7], [125, 10]], "shin": [[-107, 0], [-138, 0]], "foot": [[-8, 0], [-60, 0]], "arm": [[-20, 16], [-34, 24]], "fore": [[20, 0], [14, 0]], "spine": -34, "head": 4, "hips": 0.455, "tip": 2}],
		[0.53, {"thigh": [[108, 7], [66, 8]], "shin": [[-102, 0], [-136, 0]], "foot": [[-5, 0], [-62, 0]], "arm": [[12, 12], [4, 20]], "fore": [[34, 0], [13, 0]], "spine": -31, "head": 12, "hips": 0.46, "tip": -9}],
		[0.63, {"thigh": [[116, 7], [10, 6]], "shin": [[-96, 0], [-76, 0]], "foot": [[-2, 0], [-64, 0]], "arm": [[44, 6], [42, 14]], "fore": [[48, 0], [12, 0]], "spine": -28, "head": 20, "hips": 0.46, "tip": -21}],
		[0.82, {"thigh": [[68, 6], [-4, 5]], "shin": [[-70, 0], [-77, 0]], "foot": [[12, 0], [28, 0]], "arm": [[26, 12], [10, 14]], "fore": [[44, 0], [30, 0]], "spine": -24, "head": 12, "hips": 0.735, "tip": -12}],
		[1.0, {"thigh": [[4, 3], [-3, 3]], "shin": [[-8, 0], [-6, 0]], "arm": [[4, 6]], "fore": [[14, 0]], "hips": 0.915}]],
	"rise_front": [
		[0.0, {"thigh": [[8, 8], [2, 6]], "shin": [[-22, 0], [-8, 0]], "foot": [[-50, 0]], "arm": [[34, 48]], "fore": [[116, 0]], "spine": 6, "head": 18, "hips": 0.18, "tip": -86}],
		[0.29, {"thigh": [[67, 5], [64, 5]], "shin": [[-92, 0], [-86, 0]], "foot": [[-42, 0]], "arm": [[66, 6]], "fore": [[12, 0]], "head": 26, "hips": 0.47, "tip": -70}],
		[0.43, {"thigh": [[125, 6], [48, 6]], "shin": [[-138, 0], [-80, 0]], "foot": [[-59, 0], [-48, 0]], "arm": [[55, 6], [54, 10]], "fore": [[30, 0], [12, 0]], "spine": -14, "head": 23, "hips": 0.535, "tip": -55}],
		[0.63, {"thigh": [[116, 7], [10, 6]], "shin": [[-96, 0], [-76, 0]], "foot": [[-2, 0], [-64, 0]], "arm": [[44, 6], [42, 14]], "fore": [[48, 0], [12, 0]], "spine": -28, "head": 20, "hips": 0.46, "tip": -21}],
		[0.82, {"thigh": [[68, 6], [-4, 5]], "shin": [[-70, 0], [-77, 0]], "foot": [[12, 0], [28, 0]], "arm": [[26, 12], [10, 14]], "fore": [[44, 0], [30, 0]], "spine": -24, "head": 12, "hips": 0.735, "tip": -12}],
		[1.0, {"thigh": [[4, 3], [-3, 3]], "shin": [[-8, 0], [-6, 0]], "arm": [[4, 6]], "fore": [[14, 0]], "hips": 0.915}]],
	"roll": [
		[0.0, {"thigh": [[116, 7]], "shin": [[-126, 0]], "foot": [[-20, 0]], "arm": [[74, 10]], "fore": [[84, 0]], "spine": -38, "head": -32, "hips": 0.44}]],
}


## A moment of one of STAGES: how the bones are turned, and [the tip (radians), the hips].
static func staged(move: String, share: float, turns: Array[Quaternion]) -> Vector2:
	var moments: Array = STAGES[move]
	var i := 0
	while i < moments.size() - 1 and share > moments[i + 1][0]:
		i += 1
	var j := mini(i + 1, moments.size() - 1)
	var one := _stage(move, i)
	var two := _stage(move, j)
	var between := 0.0 if i == j else smoothstep(0.0, 1.0, (share - moments[i][0]) / (moments[j][0] - moments[i][0]))
	for bone in Body.BONES:
		turns[bone] = one[bone].slerp(two[bone], between)
	var from: Dictionary = moments[i][1]
	var to: Dictionary = moments[j][1]
	return Vector2(deg_to_rad(lerpf(from.get("tip", 0.0), to.get("tip", 0.0), between)), lerpf(from["hips"], to["hips"], between))


static func _stage(move: String, i: int) -> Array[Quaternion]:
	var key := "%s %d" % [move, i]
	if not _poses.has(key):
		_poses[key] = _limbs(STAGES[move][i][1])
	return _poses[key]


## How flat a skirt lies over the thighs, sitting (1: as it hangs).
const LAP := {"slumped": 0.58, "slumped_up": 0.58, "hands_up_sitting": 0.58, "sit": 0.58, "aboard": 0.58, "sip": 0.58, "drive": 0.58, "ride": 0.64, "crouch": 0.75, "kneel": 0.65, "slide": 0.7, "roll": 0.55, "climb": 0.75, "vault": 0.6, "rise_back": 0.7, "rise_front": 0.8}


## How the bones are turned in one of the HELD poses.
static func held(pose: String) -> Array[Quaternion]:
	if not _poses.has(pose):
		_poses[pose] = _limbs(HELD[pose])
	return _poses[pose]


static func _limbs(how: Dictionary) -> Array[Quaternion]:
	var out := _rest()
	out[Body.SPINE] = Quaternion(Vector3.RIGHT, deg_to_rad(how.get("spine", 0)))
	out[Body.HEAD] = Quaternion(Vector3.RIGHT, deg_to_rad(how.get("head", 0)))
	for limb: Array in [["thigh", Body.THIGH_L], ["shin", Body.SHIN_L], ["foot", Body.FOOT_L], ["arm", Body.ARM_L], ["fore", Body.FORE_L]]:
		var two: Array = how.get(limb[0], [[0, 0]])
		for i in 2:
			var turn: Array = two[mini(i, two.size() - 1)]
			var side := -1.0 if i == 0 else 1.0
			out[limb[1] + i] = Quaternion.from_euler(Vector3(deg_to_rad(turn[0]), 0.0, deg_to_rad(turn[1]) * side))
			if turn.size() > 2:
				out[limb[1] + i] *= Quaternion(Vector3.UP, deg_to_rad(turn[2]) * side)
	return out
