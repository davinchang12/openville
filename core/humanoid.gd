extends Node3D
## A person's body: one mesh (core/body_mesh.gd) bent by a skeleton and painted in their
## own colours, so a person is one draw, and moved by looking up how a body stands, walks
## and runs (core/body_motion.gd). Faces -Z. Going from one pose to another takes a moment.
##
## What they look like besides the colours they are given (their build, hair, shoes, the cut
## of the clothes: core/wardrobe.gd) follows from those colours, their skin and `who` they
## are: the same person looks the same wherever they are met, and nobody's dice are asked.
##
## Whoever is close by has a finer mesh in place of the one from afar (`be_close`,
## core/up_close.gd).

const Body := preload("res://core/body_mesh.gd")
const Motion := preload("res://core/body_motion.gd")
const Screen := preload("res://core/screen.gd")
const Wardrobe := preload("res://core/wardrobe.gd")
const Sheet := preload("res://core/people_sheet.gd")
const Limp := preload("res://core/limp.gd")
const Conversation := preload("res://core/conversation.gd")

var shirt := "blue"
var pants := "denim"
var skin := "skin"
var hair := "hair"
var hijab := false
## How they are made, where a file says so and their clothes do not have to ("woman", "size",
## "weight": content/regions/<region>/leads, or anything else core/wardrobe.gd has of them, for
## someone with a name). What it does not name is as it would be.
var build := {}
## Which of all who are given the same colours they are. (0: as whoever has no number.)
var who := 0
## Where they are met (one of Wardrobe.WEARS), and whether it is a time for a jacket.
var wardrobe := "street"
var warmly := false
## A cap's colour (set before the body is built): they are in uniform. "" for none.
var cap := ""
## Dressed for the beach: shorts and short sleeves (set before the body is built).
var beach := false
## In uniform with a helmet (core/armour.gd) instead of the cap, and long sleeves.
var helmet := false

## What they are doing with their body. Some hold still ("sit", "aboard", "drive" (as in a
## car, the legs out ahead), "ride", "down", "prone", "thrown"), "swim" has a call of its own, and the rest go on in `animate`: "stand", "crouch",
## the ones in STILL, and those of Motion.UPPER, in which only the arms have something to
## do and the legs stand, walk or run under them (`has_pose` knows them all).
var pose := "stand":
	set(value):
		pose = value
		_acts = Motion.UPPER.has(value)
		_on_foot = not Motion.HELD.has(value) and not Motion.STAGES.has(value) and value != "swim"
## (What `animate` asks of it in every picture: only the arms are at something, and it is on its
## feet.)
var _acts := false
var _on_foot := true
## Crouched, whatever the arms do ("crouch" is this with the arms as they hang).
var low := false:
	set(value):
		if value == low:
			return
		low = value
		set_pose(pose)
## What they hold on to in the pose "ride": where its right grip is, seen from their feet (m;
## the left one is across from it). ZERO: nothing.
var grips := Vector3.ZERO
## How far up they aim (radians, down is negative), in the poses that aim.
var aim_pitch := 0.0
## Which way they walk, seen from where they face (radians, to the left; PI is backwards):
## the hips and the legs turn that way and the shoulders stay.
var heading := 0.0
## How far the whole body leans over its feet, forward (negative) and to the left (radians),
## and how far the shoulders have turned ahead of the hips (to the left): starting, stopping
## and turning have weight. For whoever has a speed of their own that changes: the player.
var lean := Vector2.ZERO
var twist := 0.0
## Leans and turns of itself with how it goes, seen close by. (Not you: your weight is
## core/player.gd's.)
var weighs := true
## How fast the legs take up a new speed (m/s each second). (Out of one they come with a last
## step or two, SETTLES.)
var pick_up := PICK_UP
## Whoever has this body (core/person.gd) looks another way from one step to the next: the body
## comes round to it after, stepping, and not all at once. It is then its owner's child, and
## nobody else turns it.
var comes_round := false
## Arms held forward, holding something in front of the chest.
var carrying := false:
	set(value):
		if value == carrying:
			return  # (asked every time the player's stats change: don't redo the pose)
		carrying = value
		set_pose(pose)
## A phone at the right ear.
var phoning := false:
	set(value):
		if value == phoning:
			return
		phoning = value
		set_pose(pose)

## People are small: past this distance they are a pixel or two, so skip drawing them.
const VISIBLE_UP_TO := 160.0
## The poses in which a body stays where it is, but moves (Motion.standing).
const STILL := {"lean": Motion.LEANING, "kneel": Motion.KNEELING, "dance": Motion.DANCING}
## What they feel, whatever they are doing (one of MOODS; "": what their pose says).
var feeling := "":
	set(value):
		if value == feeling:
			return
		feeling = value
		_show_face()
## What is in each hand (the left, the right): how far it is closed round it.
var holding := [0.0, 0.0]
## The head is not drawn: the camera is in it.
var headless := false:
	set(value):
		headless = value
		if _pelvis:
			_pelvis.set_bone_pose_scale(Body.HEAD, Vector3.ONE * (0.001 if value else 1.0))

## The height of the hips in a pose that is not standing (m), and how far the body is
## tipped over (degrees: 90 on the back, -90 on the face).
const LOW := {"slumped": 0.47, "slumped_up": 0.47, "hands_up_sitting": 0.47, "sit": 0.47, "aboard": 0.47, "sip": 0.47, "drive": 0.47, "ride": 0.86, "down": 0.14, "prone": 0.14, "sunbathe": 0.14}
const TIPPED := {"down": 90.0, "prone": -90.0, "sunbathe": 90.0}
## Whoever nothing holds up any more is in one of these, whichever way they really lie (`fall`), and
## gets up off the ground in one of those (`rise`): from the back or from the front.
const FELLED := ["thrown", "down", "prone"]
const RISING := ["rise_back", "rise_front"]
## No faster than this do they push themselves up where a knee is under them (m/s); and the limbs are
## where they are wanted before the trunk is, by so many times.
const LIFTS := 2.4
const LIMBS_FIRST := 1.5
## Seconds from one pose to the next, and up off the ground.
const CHANGE := 0.22
const GET_UP := 0.5
const PICK_UP := 16.0
const STEPPING := [Body.HIPS, Body.THIGH_L, Body.THIGH_R, Body.SHIN_L, Body.SHIN_R, Body.FOOT_L, Body.FOOT_R]
const RUN_IN := ["shorts", "leggings", "slim"]
const SETTLES := 26.0
## How fast somebody goes aside for another (m/s).
const STEPS_ASIDE := 0.42
## How long somebody stands one way before they shift to another (s, from and to), and how long that
## takes; and the same coming to a stop, and setting off.
const STANDS := Vector2(6.0, 16.0)
const SHIFTS := 0.8
const SHIFTING := ["stand", "phone", "talk", "film", "read", "serve", "umbrella", "shield"]
const STOPS := 0.42
const SETS_OFF := 0.3
## Whoever stands nearer to the camera than this (m) moves in every picture (the back, with the arms on it,
## and the head; nearer than the second all of them), beyond that as often as there is another row of the
## table. Nearer than the third their feet are put one after the other where they stop, turn and set off
## (where they only shift: as near as the first). Next to each other (m) no two stand the same way.
const EVERY_PICTURE := 9.0
const EVERY_BONE := 4.5
const FEET_SEEN := 16.0
const BESIDE := 2.2
## A foot that is not where it should be is lifted and put there: how long that takes (s; in a turn as
## little as the second of these), how high it goes (m, and so much more for each metre it covers).
## One that is off by less than CLOSE_BY (m; a radian counts as so many of them) stays.
const LIFTED := Vector2(0.34, 0.20)
const LIFT := Vector2(0.012, 0.10)
const CLOSE_BY := 0.015
## And so far (m) it is over the ground, setting off, besides what the walk lifts it.
const CLEARS := 0.02
const TOES_COUNT := 0.14
## How fast a foot rolls on the ground (radians/s).
const ROLLS := 5.0
## Under somebody who turns, a foot on the ground is wrung no further than this (radians). Whoever is
## carried along by what they stand on (m/s, a train), or is this far (m) from their feet, has them
## under them.
const WRUNG := 0.9
const CARRIED := 1.0
const TOO_FAR := 0.95
## Setting off no faster than this (m/s) a foot on the ground stays where it is until its step is over, and
## so it does slowing down from less than the second.
const UNHURRIED := 2.4
const SLOWS_FROM := 1.3
## Coming round (rad/s): at the most, and the last little of it. Across a street, on the spot, the feet
## step meanwhile as if going this fast (m/s), in quick short steps (so many times as often).
const ROUND := Vector2(4.6, 1.2)
const ON_THE_SPOT := 0.5
const QUICK_STEPS := 2.2
## Coming round more than this they step (radians), first with the foot on that side.
const NEEDS_STEPS := 0.3
## Not moved for so many pictures (at the wheel, asleep), it does not know which way that was.
const UP_TO_DATE := 12
## Further from the eye than the first of these a body moves every second frame, than the
## second every third.
const FAR := [28.0, 50.0]

## A blow that does not fell: how long it is seen (s), of that the part in which it lands, and how
## far the back gives and a shoulder goes with it, the head after, and an arm out (radians).
const JOLTED := 0.55
const LANDS := 0.12
const GIVES := {"bend": 0.5, "turn": 0.8, "nod": 0.6, "arm": 0.65}
const JOLTS := [Body.SPINE, Body.HEAD, Body.ARM_L, Body.ARM_R]
## Come down hard, the knees give: how much shorter the legs are, and how far the back bends (radians).
const BUCKLES := {"sinks": 0.42, "back": 0.5}
const BUCKLED := [Body.SPINE, Body.HEAD, Body.THIGH_L, Body.THIGH_R, Body.SHIN_L, Body.SHIN_R, Body.FOOT_L, Body.FOOT_R, Body.ARM_L, Body.ARM_R]

const PUNCH_OUT := 0.08
const PUNCH_BACK := 0.18
## The blows there are: how each limb is turned at the end of it, and the chest on top of how
## it is held.
const BLOWS := {
	"jab": {Body.ARM_R: Vector3(1.55, 0.1, 0.0), Body.FORE_R: Vector3(0.12, 0.0, 0.0), Body.SPINE: Vector3(0.0, 0.4, 0.0)},
	"cross": {Body.ARM_L: Vector3(1.55, -0.1, 0.0), Body.FORE_L: Vector3(0.12, 0.0, 0.0), Body.SPINE: Vector3(-0.08, -0.5, 0.0)},
	"hook": {Body.ARM_R: Vector3(1.4, 0.5, 0.45), Body.FORE_R: Vector3(1.25, 0.0, 0.0), Body.SPINE: Vector3(-0.1, 0.85, 0.0)},
	"kick": {Body.THIGH_R: Vector3(1.5, 0.0, 0.08), Body.SHIN_R: Vector3(-0.12, 0.0, 0.0), Body.SPINE: Vector3(0.32, 0.1, 0.0),
		Body.ARM_L: Vector3(0.6, 0.0, -0.5), Body.ARM_R: Vector3(-0.3, 0.0, 0.5)},
	"knee": {Body.THIGH_R: Vector3(1.75, 0.0, 0.0), Body.SHIN_R: Vector3(-2.0, 0.0, 0.0), Body.SPINE: Vector3(-0.3, 0.0, 0.0),
		Body.ARM_L: Vector3(1.3, 0.0, -0.1), Body.ARM_R: Vector3(1.3, 0.0, 0.1), Body.FORE_L: Vector3(0.7, 0.0, 0.0), Body.FORE_R: Vector3(0.7, 0.0, 0.0)},
	"throw": {Body.ARM_L: Vector3(1.2, 0.9, 0.0), Body.ARM_R: Vector3(1.2, 1.2, 0.0), Body.FORE_L: Vector3(0.4, 0.0, 0.0), Body.FORE_R: Vector3(0.4, 0.0, 0.0),
		Body.SPINE: Vector3(-0.45, 1.1, 0.0)},
}
## A move that ends a fight is slower than a jab: so many times.
const LAST_BLOWS := {"kick": 2.0, "knee": 1.7, "throw": 2.3}
## What a pose has them hold: a broom from hand to hand, its handle along -Z from the
## upper one, and a phone held up on its side.
const BROOM := {"parts": [
	{"type": "cylinder", "size": [0.026, 1.42, 0.026], "rot": [90, 0, 0], "offset": [0, 0, -0.55], "color": "wood", "material": "wood"},
	{"type": "rounded", "size": [0.30, 0.045, 0.06], "radius": 0.02, "offset": [0, 0, -1.27], "color": "dark", "material": "plastic"},
	{"type": "rounded", "size": [0.29, 0.035, 0.12], "radius": 0.012, "offset": [0, 0, -1.35], "color": "mustard", "material": "plastic"}]}
const HOLDING := [Vector3(0.21, 0.0, -0.10), Vector3(1.06, 0.0, 0.0)]

## What a face shows, as core/person.gdshader's `mood` has it: the corners of the mouth (up is
## positive), the inner ends of the brows (up), the lids (wider), the mouth open.
const MOODS := {
	"calm": Vector4.ZERO,
	"pleased": Vector4(1.0, 0.15, -0.3, 0.0),
	"angry": Vector4(-0.6, -1.0, -0.2, 0.0),
	"afraid": Vector4(-0.45, 1.0, 1.0, 0.4),
	"in_pain": Vector4(-0.85, -0.55, -1.5, 0.18),
	"tired": Vector4(-0.3, 0.2, -1.0, 0.0),
	"sad": Vector4(-0.75, 0.9, -0.5, 0.0),
	"surprised": Vector4(0.05, 0.75, 1.1, 0.3),
	"doubtful": Vector4(-0.4, 0.5, -0.25, 0.0),
	"asking": Vector4(0.1, 0.65, 0.5, 0.0),
	"firm": Vector4(-0.25, -0.65, -0.1, 0.0),
}
## How fast one goes over into another, seen close by (of a whole one a second).
const FEELS_IN := 5.0
## What someone feels who holds themselves like this. (Poses that are not here say nothing.)
const FELT := {"hands_up": "afraid", "thrown": "afraid", "cheer": "pleased", "dance": "pleased", "box": "angry", "choke": "angry", "holds_arm": "in_pain", "slumped": "tired", "slumped_up": "tired", "cuffed": "sad", "against": "sad",
	"aim_one": "angry", "aim_two": "angry", "aim_throw": "angry"}
## Their eyes are shut.
const OUT := ["down", "prone", "sunbathe"]
## Between one gesture and the next of whoever speaks (s, from and to).
const BETWEEN := Vector2(0.5, 2.2)
## Those who talk so near to each other (m) are in one talk.
const IN_EARSHOT := 2.4
## Beyond this (m) nobody sees what somebody's hands say.
const GESTURES_SEEN := 32.0
## The bones that Motion.Clip has, in its order.
const OF_CLIPS := [Body.SPINE, Body.HEAD, Body.ARM_L, Body.ARM_R, Body.FORE_L, Body.FORE_R]
## How far each hand is closed in a pose, from 0 (it hangs) to 1 (a fist): [the left, the right].
const CLOSED := {"drive": [0.8, 0.8], "ride": [0.85, 0.85], "sit": [0.15, 0.15], "sip": [0.2, 0.6], "aim_one": [0.7, 0.9], "aim_two": [0.7, 0.9], "aim_throw": [0.2, 0.75],
	"phone": [0.1, 0.5], "film": [0.45, 0.45], "sweep": [0.9, 0.9], "box": [1.0, 1.0], "helm": [0.85, 0.85], "play": [0.8, 0.3], "choke": [0.6, 0.7],
	"read": [0.4, 0.4], "serve": [0.3, 0.4], "reload_one": [0.5, 0.9], "reload_two": [0.5, 0.9], "reload_rounds": [0.5, 0.9], "climb": [0.8, 0.8], "point": [0.1, 0.3]}
const FIST := [1.0, 1.0]
## Riding, this is where a closed hand has the grip (m, seen from the forearm, x: to the palm),
## the elbows point this way (x: outward), and whose arms are too short for it (m) leans
## forward, so far at most (steps of LEANS radians).
const IN_FIST := Vector3(0.038, -0.322, -0.012)
const ELBOWS_OUT := Vector3(0.8, -0.85, 0.1)
const ARM := 0.56
const LEANS := 0.05
const MOST_LEANS := 9
## How far the knuckles and the middle joints turn for a fist (radians).
const FOLDS := Vector2(1.25, 1.6)
## From this pace on the hands are half closed (m/s).
const RUNS := 3.2
## How far a head turns after whoever it looks at (radians: aside, up and down), how fast, and
## how much further the eyes go.
const TURNS := Vector2(1.05, 0.4)
const TURN_SPEED := 5.0
const EYES_GO := 0.5
## Looked at from further off than this nobody sees where the eyes go (m).
const EYE_TO_EYE := 14.0

## The skeleton, hung at the hips: tipping it tips the whole body over.
var _pelvis: Skeleton3D
var _mesh: MeshInstance3D
## Taller or shorter than 1.76 m.
var _size := 1.0
var _born := -1
## Where in a cycle they are, walking and standing (0 to 1), and how fast the legs go.
var _phase := 0.0
var _idle := 0.0
var _pace := 0.0
## The gait of whoever keeps to a speed, and that speed.
var _gait: Motion.Gait
var _gait_for := 0.0
## How they walk (one of Motion.MANNERS).
var _manner := Motion.ANYHOW
## What they have in the right hand is heavy (core/hand_props.gd).
var laden := false:
	set(value):
		laden = value
		_gait_for = -1.0
## How they stand.
var _stand: Motion.Gait
var _way := Motion.LOOSE
## The ways they have of standing, which of them it is, how much longer yet (s), and a number of their
## own that is another each time.
var _ways: Array[int] = []
var _which := 0
var _stands_for := 0.0
var _knows_beside := false
var _beat := 0.0
## How fast they breathe, beside others.
var _slowly := 1.0
## Which row of which table the bones are as (-1: of none).
var _row := -1
var _row_of: Motion.Gait
## How far off the camera is (m), and whether the bones go over to the next way to stand (not by `_process`,
## as from pose to pose: `animate` takes them there).
var _far_off := 0.0
var _eases := false
## Their feet stand where they stood and are put where they should be one after the other. Where in the
## world each ankle is with the sole level (y: how high, on a body 1.76 m tall, Body.ANKLE on the ground),
## which way its toes point, and how far up they are (radians); which foot is in the air (-1: none), how far
## that is on its way, and out of what.
var _steps := false
var _stood: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _toes: Array[float] = [0.0, 0.0]
var _tips: Array[float] = [0.0, 0.0]
var _lifts := -1
var _lift := 0.0
var _lift_from := Vector3.ZERO
var _lift_toes := 0.0
var _lift_tip := 0.0
var _was_at := Vector3.ZERO
var _legs: Array[Quaternion] = []
## They set off or slow down, and each foot that is on the ground stays there until its step is over: how far
## it is from there to where the walk has it (0 to 1, -1: on the ground), where in its step it left (0 to
## 1), and how far off the walk it was then (m; radians: the way the toes point, how far up they are).
## And how long the last step of theirs took (s).
var _treads := false
var _gone: Array[float] = [-1.0, -1.0]
var _left_at: Array[float] = [0.0, 0.0]
var _off_by: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _off_turn: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _took := 0.0
var _keeps_pace := false
## Frames let go by between two moves, and the time in them.
var _every := 1
var _frame := 0
var _since := 0.0
var _posed_in := -1  # picture
var _moved_in := -9  # the last one in which somebody moved them
var _look := 0.0
## Going from one pose to another: how far (1: there), out of what, into what.
var _blend := 1.0
var _change := CHANGE
var _from: Array[Quaternion] = []
var _to: Array[Quaternion] = []
var _hips_from := Vector3.ZERO
var _hips_to := Vector3.ZERO
var _lie_from := Vector2.ZERO  # tip (radians) and height of the skeleton
var _lie_to := Vector2.ZERO
## How flat the lap of a skirt is, out of what and into what.
var _skirt := false
var _lap_from := 1.0
var _lap_to := 1.0
var _punch := 0.0
var _blow := "jab"
var _slower := 1.0
var _phone: BoneAttachment3D
var _broom: Node3D
## Whom they stand and talk with (null: with nobody).
var talk: Conversation
## How far beside their way they are to go (m), for how much longer (s), and how far they are.
var _room := 0.0
var _room_for := 0.0
var _beside := 0.0
## What there is to do for whoever waits here (of Motion.CLIPS). When they do another, and look after
## another fine car (s, by the clock of core/attention.gd), and which noise they started at last.
var waits: Array = []
var next_act := 0.0
var next_car := 0.0
var starts_at := Vector3.INF
## What they do for a moment on top of how they hold themselves (Motion.CLIPS; null: nothing), how far on it
## is (0 to 1), and how long until whoever speaks does the next (s).
var _clip: Motion.Clip
var _clip_at := 0.0
var _clip_in := 0.0
var _camera_phone: BoneAttachment3D
## Where in a gesture they are (0 to 1), and how far the hips have turned to `heading`.
var _moment := 0.0
var _aside := 0.0
var _leant := false
## How far the body has tipped from treading water (0, upright) to a crawl (1, lying
## along the surface).
var _stroke := 0.0

## What the face shows at rest, and what is shown now.
var _own_calm := Vector4.ZERO
var _shown := Vector4(9.0, 0.0, 0.0, 0.0)
var _eyes := Vector4(9.0, 0.0, 0.0, 0.0)
var _to_show := Vector4.ZERO
## What they feel for a moment, and for how much longer (s).
var _passing := ""
var _passes_in := 0.0
## What their hands do first when they speak ("": anything).
var _says_first := ""
var _speaks_for := 0.0  # s more
var _closed := [0.0, 0.0]
var _runs := false
## Whoever they look at, for how long yet (s), how far the head has turned to them (aside, up), and
## how it was held before that and after.
var _watched: Node3D
var _watches_for := 0.0
var _turned := Vector2.ZERO
var _head_was := Quaternion.IDENTITY
var _head_is := Quaternion.IDENTITY

## What colour everything about them is.
var _paint: ShaderMaterial
## How they look by who they are, what `dress` has put over that, and the two together.
var _by_nature := {}
var _dressed := {}
var _how := {}
## Whether they are drawn as somebody close by, and what is still being made of that.
var _close := false
var _nearer: Body.Near
## How far the body has yet to come round (radians), and which way its owner looked last.
var _behind := 0.0
var _owner_faced := NAN
## The speed they were last given.
var _asked := 0.0
## Falling (null: not), how fast whoever they are goes meanwhile, and how often they have.
var _limp: Limp
var _led := Vector3.ZERO
var _falls := 0
## The skeleton lies as it fell, not as a pose tips it, and how it did when the next pose began.
var _loose := false
var _loose_from := Transform3D.IDENTITY
var _loose_to: Array[Quaternion] = []
## Hit without falling, or come down hard: for how long yet (s), which bones it turns, how far each at
## the most, and how those were before that and after; and whether the hips come down with it.
var _jolt := 0.0
var _jolts := []
var _sinks := false
var _hips_was := Vector3.ZERO
var _hips_is := Vector3.ZERO
var _jolt_to: Array[Quaternion] = []
var _jolt_was: Array[Quaternion] = []
var _jolt_is: Array[Quaternion] = []
## Getting up: in how long (s), and how far they are.
var _rises_in := 0.0
var _risen := 1.0
var _rises_from := 0.0  # m: as low as the lowest of them lay
var _lifted := 0.0  # m
## Which way they faced and how fast they went a moment ago, and the push of a start or a stop.
var _faced := NAN
var _went := 0.0
var _push := 0.0


func configure(p_shirt: String, p_pants: String, p_skin: String, p_hijab := false) -> void:
	shirt = p_shirt
	pants = p_pants
	skin = p_skin
	hijab = p_hijab


## The rest of what is known of how somebody looks, beside their colours: which one they are
## ("who"), where they are met ("wardrobe", "warmly") and how a file has them ("build").
func take_look(look: Dictionary) -> void:
	who = int(look.get("who", 0))
	wardrobe = String(look.get("wardrobe", "street"))
	warmly = bool(look.get("warmly", false))
	build = look.get("build", {})


## Changes the shirt colour of a built humanoid (new clothes).
func set_shirt(color_name: String) -> void:
	shirt = color_name
	if _mesh:
		_paint.set_shader_parameter(&"top_color", Content.color(shirt))


## Dressed piece by piece, and with other hair than their own: whoever chooses what they wear
## (you, core/clothes.gd). Whatever is not named stays as it follows from who they are. All that
## core/wardrobe.gd has, and "pattern": a print, "inked": Vector4, "motifs": the sheet of
## tattoos.
func dress(how: Dictionary) -> void:
	_dressed = how
	if _pelvis:
		_put_on()


func _put_on() -> void:
	_how = _by_nature.merged(_dressed, true)
	_how["colors"] = (_by_nature["colors"] as Dictionary).merged(_dressed.get("colors", {}), true)
	var woman: bool = _how["woman"]
	var hangs := Body.hangs(_how["legs"])
	if hangs and _pelvis.get_bone_count() < Body.ALL:
		for bone in range(Body.BARE, Body.ALL):
			_add_bone(bone, Body.joints(woman), 0.0)
	_skirt = hangs
	for bone in range(Body.BARE, _pelvis.get_bone_count()):
		_pelvis.set_bone_pose_scale(bone, Vector3(1.0, 1.0, _lap_to))
	_nearer = null
	_show_mesh()
	_mesh.skin = Body.skin(woman, _how["weight"], _pelvis.get_bone_count(), _how["broad"], _how["skull"])
	if _paint == null:
		if _dressed.is_empty():
			_paint = ShaderMaterial.new()
			_paint.shader = preload("res://core/person.gdshader")
		else:
			_paint = Materials.dressed_material()
			_paint.set_meta(&"dressed", true)
		_mesh.material_override = _paint
	elif not _dressed.is_empty() and not _paint.has_meta(&"dressed"):
		_paint = Materials.dressed_material()
		_paint.set_meta(&"dressed", true)
		_mesh.material_override = _paint
	var top: Dictionary = Body.TOPS[_how["top"]]
	var bald: bool = _how["head"] in ["shaved", "thin", "hijab"]
	_paint.set_shader_parameter(&"looks", Vector4(_how["style"], _how["beard"], 1.0 if woman else 0.25, _how["clipped"]))
	_paint.set_shader_parameter(&"hairline", 0.0 if bald else 1.0)
	_paint.set_shader_parameter(&"hair", Vector4(Body.Hair.STYLES.get(_how["head"], {}).get("lies", 0.0), 1.0 if _how["head"] == "thin" else float(_how.get("temples", 0.0)), 1.0, 1.0 if _how["head"] == "hijab" else 0.0))
	_paint.set_shader_parameter(&"cloth", Vector4(Body.folds(_how["top"]), Body.FOLDS_BELOW.get(_how["legs"], 1.0), Body.STUFF.get(_how["top"], 0), Body.STUFF.get(_how["legs"], 0)))
	_paint.set_shader_parameter(&"sheet", Sheet.texture())
	var figure: Vector4 = _how["figure"]
	_paint.set_shader_parameter(&"figure", Vector4(figure.x, figure.y, figure.z, 1.0 if hangs else 0.0))
	_paint.set_shader_parameter(&"cut", Vector4(top["hem"], Body.SLEEVES[top["sleeves"]][0][0], 0.085 if top["collar"] == "" and top["style"] == 0 and _how["head"] != "hijab" else 0.0, 1.0 if top.get("open", false) else 0.0))
	var colors: Dictionary = _how["colors"]
	for color: String in colors:
		if color != "frame_color" or not _dressed.is_empty():
			_paint.set_shader_parameter(color, colors[color])
	if not _dressed.is_empty():
		_paint.set_shader_parameter(&"pattern", float(_dressed.get("pattern", 0)))
		_paint.set_shader_parameter(&"inked", _dressed.get("inked", Vector4.ZERO))
		_paint.set_shader_parameter(&"motifs", _dressed.get("motifs"))
	_shown.x = 9.0  # (told again: it may be another material)
	_eyes.x = 9.0
	_make_face()


## The mesh of somebody who will be needed (their `build` and what `dress` takes), made now
## and kept: it is a lot of work for the middle of a game.
static func make_ready(p_build: Dictionary, how: Dictionary) -> void:
	if p_build.has("woman"):
		var all := how.merged(p_build)
		Body.of(all)
		Body.near(all)


# --- Close by ------------------------------------------------------------------------------------

func _show_mesh() -> void:
	_mesh.mesh = Body.near(_how) if _close else Body.of(_how)


## Drawn as somebody close by, or from afar, from now on. (All of it is made at once.)
func be_close(on: bool) -> void:
	if on == _close:
		return
	_close = on
	_nearer = null
	if not on and weighs:
		lean = Vector2.ZERO
		twist = 0.0
		_faced = NAN
	if _mesh:
		_show_mesh()


## Nothing they do has their eyes: they may look at whoever is about.
func idles() -> bool:
	return pose in ["stand", "sit", "sip", "lean"] and _watched == null and not speaking()


## Walks or runs.
func goes() -> bool:
	return _pace > 0.0


func is_close() -> bool:
	return _close


## The next piece of what they are close by. True: they are drawn so now.
func come_closer() -> bool:
	if _close or _mesh == null:
		return true
	if _nearer == null:
		_nearer = Body.begin(_how)
	if not Body.go_on(_nearer):
		return false
	_mesh.mesh = _nearer.mesh
	_nearer = null
	_close = true
	return true


## Somebody else in the same place: their skin and their build, in the skeleton that is there,
## so that whatever hangs on it (a weapon, a lamp) stays. Their clothes come with `dress`.
## `dressed`: as before until then; otherwise `dress` follows at once.
func become(p_shirt: String, p_pants: String, p_skin: String, p_build := {}, dressed := true) -> void:
	configure(p_shirt, p_pants, p_skin)
	build = p_build
	if _pelvis == null:
		return
	_by_nature = Wardrobe.of(self)
	_size = _by_nature["size"]
	var joints := Body.joints(_by_nature["woman"])
	for bone in _pelvis.get_bone_count():
		_seat_bone(bone, joints, _by_nature["weight"])
	_pelvis.scale = Vector3.ONE * _size
	_paint.set_shader_parameter(&"skin_color", Content.color(skin))
	if dressed:
		dress(_dressed)
	else:
		_make_face()
	set_pose(pose)
	settle()


func _add_bone(bone: int, joints: PackedVector3Array, weight: float) -> void:
	var parent: int = Body.PARENTS[bone]
	_pelvis.add_bone(Body.NAMES[bone])
	if parent >= 0:
		_pelvis.set_bone_parent(bone, parent)
	_seat_bone(bone, joints, weight)


func _seat_bone(bone: int, joints: PackedVector3Array, weight: float) -> void:
	var parent: int = Body.PARENTS[bone]
	var at := joints[bone] - (joints[parent] if parent >= 0 else joints[Body.HIPS])
	if bone == Body.ARM_L or bone == Body.ARM_R:
		at.x *= 1.0 + 0.06 * weight + 0.05 * float(_by_nature.get("broad", 0.0))
	_pelvis.set_bone_rest(bone, Transform3D(Basis.IDENTITY, at))
	_pelvis.set_bone_pose_position(bone, at)


## One of `count`, the person's own for each `what`: always the same one.
func _own(what: int, count: int) -> int:
	var h := ("%s %s %s %s %s" % [shirt, pants, skin, hijab, cap] + (" %d" % who if who != 0 else "")).hash() + what * 0x9e3779b1
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff
	return ((h ^ (h >> 16)) & 0x7fffffff) % count


func _ready() -> void:
	_born = Engine.get_process_frames()
	_by_nature = Wardrobe.of(self)
	var uniform := cap != ""
	var weight: float = _by_nature["weight"]
	_size = _by_nature["size"]
	_idle = _own(4, 97) / 97.0
	_phase = _own(5, 97) / 97.0
	_moment = _own(14, 97) / 97.0
	_beat = _own(36, 97) / 97.0
	_slowly = 0.8 + 0.4 * _own(37, 97) / 97.0
	_stands_for = STANDS.y * _own(38, 97) / 97.0
	_skirt = Body.hangs(_dressed.get("legs", _by_nature["legs"]))
	var ways: Array[int] = [Motion.LOOSE, Motion.EASY_RIGHT, Motion.FRONT, Motion.EASY_LEFT, Motion.ONE_POCKET, Motion.BEHIND, Motion.CROSSED, Motion.EASY_RIGHT, Motion.ON_HIP, Motion.POCKETS, Motion.HOLDS_ARM, Motion.ONE_POCKET]
	var more: Array[int] = [Motion.TEXTING, Motion.EASY_LEFT, Motion.CROSSED_LEFT, Motion.TEXTING]
	if uniform:
		ways = [Motion.BELT, Motion.BELT, Motion.BEHIND, Motion.EASY_RIGHT]
		more = []
	elif _dressed.is_empty() and Body.hangs(_by_nature["legs"]) or _by_nature["top"] == "bare":
		ways = [Motion.LOOSE, Motion.EASY_RIGHT, Motion.FRONT, Motion.EASY_LEFT, Motion.HOLDS_ARM, Motion.ON_HIP, Motion.CROSSED]  # (no pockets)
		more = [Motion.LEFT_ON_HIP, Motion.TEXTING, Motion.CROSSED_LEFT]
	elif not _dressed.is_empty():
		ways = [Motion.EASY_LEFT, Motion.EASY_RIGHT]  # (you: the hands stay free for whatever comes next)
		more = []
	_way = ways[_own(13, ways.size())]
	# (Two more are theirs. A phone in the hand is nobody's first: it is another draw, for those who are near.)
	_ways.append(_way)
	ways.append_array(more)
	var from := _own(39, ways.size())
	for k in ways.size():
		var next := ways[(from + k) % ways.size()]
		if _ways.size() < 3 and not _ways.has(next):
			_ways.append(next)
	_choose_stand()
	if _dressed.is_empty():
		_manner = _way_of_walking()

	_pelvis = Skeleton3D.new()
	# (Its bones are put here. Left to itself it goes through all of them again in every picture,
	# whether one has moved or not, for modifiers nobody has.)
	_pelvis.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var joints := Body.joints(_by_nature["woman"])
	var bones := Body.ALL if _skirt else Body.BARE
	for bone in bones:
		_add_bone(bone, joints, weight)
	_pelvis.scale = Vector3.ONE * _size
	add_child(_pelvis)

	_mesh = MeshInstance3D.new()
	_mesh.visibility_range_end = VISIBLE_UP_TO
	# (Room for any pose, given once: worked out from the bones it would be every frame.)
	_mesh.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 2.0))
	_pelvis.add_child(_mesh)
	_mesh.skeleton = NodePath("..")
	_put_on()
	add_to_group(&"bodies")

	set_process(false)
	set_pose(pose)


## Goes so far (m, to the right) beside their way for so long (s), for somebody who comes towards them.
func make_room(aside: float, seconds: float) -> void:
	_room = aside
	_room_for = seconds


func makes_room() -> bool:
	return _room_for > 0.0


func _step_aside(delta: float) -> void:
	_room_for -= delta
	_beside = move_toward(_beside, _room if _room_for > 0.0 else 0.0, STEPS_ASIDE * delta)
	position.x = _beside


## How somebody like this walks: by their years, how heavy they are and what they have on, and then each
## as it falls.
func _way_of_walking() -> int:
	if _by_nature["age"] > 0.72:
		return Motion.OLD
	if weight > 0.6:
		return Motion.HEAVY
	if uniform:
		return Motion.ANYHOW
	var top: String = _by_nature["top"]
	if top in ["blazer", "smart"]:
		return [Motion.TRIM, Motion.BRISK, Motion.TRIM, Motion.ANYHOW, Motion.STROLLING, Motion.BRISK][_own(32, 6)]
	if wardrobe == "beach":
		return [Motion.STROLLING, Motion.SLOUCHED, Motion.SWAYING if _by_nature["woman"] else Motion.STROLLING, Motion.ANYHOW, Motion.STROLLING, Motion.SLOUCHED][_own(32, 6)]
	return [Motion.ANYHOW, Motion.BRISK, Motion.SWAYING if _by_nature["woman"] else Motion.SLOUCHED, Motion.SLOUCHED if wardrobe == "night" else Motion.BRISK, Motion.STROLLING, Motion.TRIM][_own(32, 6)]


# --- The face ----------------------------------------------------------------------------------

## Whose face it is: the jaw, the nose, the eyes and how old they are (`features` in
## core/person.gdshader). Somebody who is built by a file has theirs whatever they wear.
func _make_face() -> void:
	var dice: Array[float] = []
	for k in 4:
		dice.append((hash([skin, build, k]) % 9 if not build.is_empty() else _own(15 + k if k < 3 else 19, 9)) / 4.0 - 1.0)
	_paint.set_shader_parameter(&"features", Vector4(dice[0], dice[1], dice[2], _by_nature["age"]))
	_own_calm = Vector4(0.25 + 0.25 * dice[3], 0.12 * dice[0], 0.0, 0.0)
	_show_face()


## `mood`: one of MOODS, for as long as nothing else is said of it.
func show_mood(mood: String) -> void:
	feeling = mood


## The same for so long (s), where nothing else is said of it.
func feel(mood: String, seconds: float) -> void:
	_passing = mood
	_passes_in = seconds
	_show_face()
	set_process(true)


## Speaks for so long (s), to `whom` if there is somebody: the mouth moves, the hands go with it, and the
## two look at each other. `text`: what they say, for how it ends.
func speak(seconds: float, whom: Node3D = null, text := "") -> void:
	_speaks_for = seconds
	_says_first = "asks" if text.ends_with("?") else "chops" if text.ends_with("!") else ""
	_clip_in = minf(_clip_in, 0.3)
	_show_face()
	set_process(true)
	if whom:
		watch(whom, seconds + 1.0)


## Whoever is next to them and in a talk too, they talk with.
func _find_company() -> void:
	if not is_inside_tree():
		return
	var here := get_global_position()
	var with: Array[Node3D] = [self]
	for one: Node3D in get_tree().get_nodes_in_group(&"bodies"):
		if one != self and one.pose == "talk" and here.distance_squared_to(one.get_global_position()) < IN_EARSHOT * IN_EARSHOT:
			with.append(one)
			talk = one.talk if talk == null else talk
	if with.size() < 2:
		return
	if talk == null:
		talk = Conversation.new()
	for one in with:
		if one.talk == null or one == self:
			one.talk = talk
			talk.join(one)
			one._show_face()


func _stop_talking() -> void:
	if talk:
		talk.leave(self)
		talk = null


func _exit_tree() -> void:
	_stop_talking()


## Shows whoever speaks that they listen.
func hear() -> void:
	gesture(Motion.HEARING[_one_of(Motion.HEARING.size())])


## One of so many, another each time. (Nobody's dice are thrown for it.)
func _one_of(count: int) -> int:
	_beat = fmod(_beat + 0.381966, 1.0)
	return int(_beat * count)


## Does one of Motion.CLIPS once. Not if a hand it needs has something else to do, nor while they do
## another, are off their feet or too far away for anybody to see it.
func gesture(name_: String) -> bool:
	if _clip != null or _pelvis == null or not _on_foot or low or _far_off > GESTURES_SEEN or _limp or _loose or _punch > 0.0 or _pace > UNHURRIED or not (pose in ["stand", "talk", "phone"]):
		return false
	var clip := Motion.clip(name_)
	for i in 2:
		if clip.arms[i] and not _hand_is_free(i):
			return false
	_clip = clip
	_clip_at = 0.0
	if clip.feels != "":
		feel(clip.feels, clip.seconds + 0.4)
	close_hands()
	return true


## This hand (0 the left, 1 the right) holds nothing, and nothing else has it move.
func _hand_is_free(i: int) -> bool:
	if carrying or holding[i] > 0.0:
		return false
	return i == 0 or not (phoning or pose == "phone" or (pose == "stand" and _way == Motion.TEXTING))


## The hands of whoever has the word go on moving to it, with a rest in between.
func _go_on_talking(delta: float) -> void:
	_clip_in -= delta
	if _clip_in <= 0.0 and _clip == null:
		if pose == "talk" and talk == null:
			_find_company()
		_clip_in = lerpf(BETWEEN.x, BETWEEN.y, _beat)
		var says: String = Motion.SAYING[_one_of(Motion.SAYING.size())] if _says_first == "" else _says_first
		_says_first = ""
		if gesture(says):
			_clip_in += _clip.seconds


## A step of it, on top of how `base` has the bones (from this place of it on; -1: as the skeleton has them
## just now): told to the skeleton (`now`) or to `_to`.
func _gesticulate(base: Array[Quaternion], from: int, delta: float, now: bool) -> void:
	_clip_at += delta / _clip.seconds
	if _clip_at >= 1.0 or ((carrying or phoning) and (_clip.arms[0] or _clip.arms[1])):
		_clip = null
		_row = -1
		close_hands()
		return
	var at := _clip_at * Motion.CLIP_ROWS
	var one: Array[Quaternion] = _clip.rows[int(at)]
	var two: Array[Quaternion] = _clip.rows[int(at) + 1]
	var part := at - int(at)
	var share := lerpf(_clip.share[int(at)], _clip.share[int(at) + 1], part)
	for k in OF_CLIPS.size():
		if k > 1 and not _clip.arms[k % 2]:
			continue
		var bone: int = OF_CLIPS[k]
		var turn := one[k].slerp(two[k], part)
		var under := base[from + bone] if from >= 0 else _pelvis.get_bone_pose_rotation(bone)
		turn = under * turn if k < 2 else under.slerp(turn, share)
		if now:
			_pelvis.set_bone_pose_rotation(bone, turn)
		else:
			_to[bone] = turn


func speaking() -> bool:
	return _speaks_for > 0.0


## Looks at someone for so long (s): the head goes after them as far as it turns, the eyes a
## little further.
func watch(whom: Node3D, seconds: float) -> void:
	if whom == self or whom == get_parent():
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera and camera.global_position.distance_to(global_position) > EYE_TO_EYE:
		return
	_watched = whom
	_watches_for = seconds
	set_process(true)


## Whom they look at (null: nobody).
func watches() -> Node3D:
	return _watched if is_instance_valid(_watched) else null


## Only what has changed is told to the graphics card.
func _show_face() -> void:
	if _paint == null:
		return
	var mood: String = feeling if feeling != "" else _passing if _passing != "" else FELT.get(pose, "calm")
	var now: Vector4 = MOODS[mood] + (_own_calm if mood == "calm" else Vector4.ZERO)
	_to_show = now
	if now != _shown:
		if _close and _shown.x < 9.0 and is_inside_tree():
			set_process(true)  # (it comes over the face)
		else:
			_shown = now
			_paint.set_shader_parameter(&"mood", now)
	var talks := 1.0 if speaking() else 0.6 if phoning or pose == "phone" or (pose == "talk" and talk == null and _watched == null) else 0.0
	var way := (_turned / TURNS).clampf(-1.0, 1.0) if _watched else Vector2.ZERO
	var eyes := Vector4(snappedf(way.x, 0.25), snappedf(way.y, 0.25), talks, 1.0 if pose in OUT else 0.0)
	if eyes != _eyes:
		_eyes = eyes
		_paint.set_shader_parameter(&"eyes", eyes)


## The head after whoever they look at. What the pose has it do goes on under that, whether
## something moves the body this frame or not.
func _turn_head(delta: float) -> void:
	var now := _pelvis.get_bone_pose_rotation(Body.HEAD)
	if not now.is_equal_approx(_head_is):
		_head_was = now
	var to := Vector2.ZERO
	_watches_for -= delta
	if is_instance_valid(_watched) and _watches_for > 0.0 and _watched.is_inside_tree():
		var head: Vector3 = _pelvis.global_transform * _pelvis.get_bone_global_pose(Body.HEAD).origin
		var way := global_basis.orthonormalized().inverse() * (_watched.global_position + Vector3.UP * 1.55 - head)
		# (Not over the shoulder: whoever is behind them they only hear.)
		if way.z < absf(way.x):
			to = Vector2(clampf(atan2(-way.x, -way.z), -TURNS.x, TURNS.x), clampf(atan2(way.y, Vector2(way.x, way.z).length()), -TURNS.y, TURNS.y))
	else:
		_watched = null
	_turned = _turned.move_toward(to, TURN_SPEED * delta * maxf(0.12, _turned.distance_to(to)))
	if _watched == null and _turned.length() < 0.01:
		_turned = Vector2.ZERO
		_head_is = _head_was
	else:
		_head_is = Quaternion(Vector3.UP, _turned.x) * Quaternion(Vector3.RIGHT, _turned.y) * _head_was
	_pelvis.set_bone_pose_rotation(Body.HEAD, _head_is)


# --- The hands ---------------------------------------------------------------------------------

## Something is in this hand (0 the left, 1 the right), and it is closed round it so far (0:
## nothing is).
func grip(hand: int, closed: float) -> void:
	holding[hand] = closed
	if closed > 0.0 and _clip and _clip.arms[hand]:
		_clip = null
	_choose_stand()
	if _pelvis:
		_take_in_hand()
	close_hands()


## Their own way to stand, unless its hands are where they cannot be with something in them.
func _choose_stand() -> void:
	var busy: bool = holding[0] > 0.0 or holding[1] > 0.0
	_stand = Motion.standing(_hands_free() if busy and Motion.HANDS.has(_way) else _way)


## On the same leg, with the hands at nothing.
func _hands_free() -> int:
	return Motion.EASY_RIGHT if float(Motion.CARRIES.get(_way, -1.0)) > 0.0 else Motion.EASY_LEFT


## The hands as the pose has them, or round what is in them.
func close_hands(fists := false) -> void:
	if _pelvis == null:
		return
	var so: Array = FIST if fists else CLOSED.get(pose, [0.0, 0.0])
	for i in 2:
		# (A hand that does nothing is a little bent.)
		var idle: float = Motion.FOLDED.get(_way, [0.2, 0.2])[i] if pose in ["stand", "talk"] and holding == [0.0, 0.0] else 0.2 if so[i] == 0.0 else 0.0
		if _clip and _clip.arms[i]:
			idle = _clip.hands
		var closed := maxf(maxf(so[i], maxf(holding[i], idle)), 0.5 if phoning and i == 1 else 0.35 if carrying else 0.75 if feeling == "angry" else 0.6 if _runs else 0.0)
		if closed == _closed[i]:
			continue
		_closed[i] = closed
		var side := 1.0 if i == 0 else -1.0
		_pelvis.set_bone_pose_rotation(Body.FINGERS_L + i, Quaternion(Vector3.BACK, side * FOLDS.x * closed))
		_pelvis.set_bone_pose_rotation(Body.TIPS_L + i, Quaternion(Vector3.BACK, side * FOLDS.y * closed))


static func has_pose(p_pose: String) -> bool:
	return Motion.HELD.has(p_pose) or Motion.UPPER.has(p_pose) or STILL.has(p_pose) or Motion.STAGES.has(p_pose) or p_pose in ["stand", "talk", "crouch", "swim"]


## Someone whose legs `animate` moves: not lying, sitting or swimming.
func on_their_feet() -> bool:
	return _on_foot


## A moment (0 to 1) of a move in Motion.STAGES, pose "vault", "mantle", "climb"... Call it
## as the move goes on, instead of animate().
func stage(share: float) -> void:
	if _pelvis == null or not Motion.STAGES.has(pose):
		return
	_stage_at(share)
	_show()


func _stage_at(share: float) -> void:
	if _to.size() != Body.BONES:
		_to.resize(Body.BONES)
	_hips_to = Vector3.ZERO
	var lie := Motion.staged(pose, share, _to)
	# (A roll goes over the head once.)
	_lie_to = Vector2(lie.x - (TAU * share if pose == "roll" and share < 1.0 else 0.0), lie.y * _size)


## How they are with their legs at rest.
func _at_rest() -> Motion.Gait:
	if STILL.has(pose):
		return Motion.standing(STILL[pose])
	if low or pose == "crouch":
		return Motion.standing(Motion.CROUCHED)
	# (One arm up, the other neither holds on to it nor stays folded.)
	return Motion.standing(_hands_free()) if ((phoning or Motion.UPPER.has(pose)) and Motion.HANDS.has(_way)) or (pose == "talk" and _way == Motion.TEXTING) else _stand


func set_pose(p_pose: String) -> void:
	if _pelvis and p_pose in FELLED and (_limp or (_loose and pose in FELLED)):
		pose = p_pose  # (they lie as they fell)
		_take_in_hand()
		_show_face()
		return
	_limp = null
	# (Raising the arms or getting low, they walk on: the legs keep their step.)
	var walks_on := on_their_feet() and pose != p_pose
	var stood := walks_on and _pace == 0.0 and not _loose
	pose = p_pose
	if _pelvis == null:
		return
	if stood and _on_foot and _far_off < FEET_SEEN and not _at_rest().feet.is_empty():
		_keep_feet()
	else:
		_let_go()
	_clip = null
	waits = []
	if pose != "talk":
		_stop_talking()
	if comes_round:
		_come_round(0.0)
	_go_from_here()
	_eases = false
	if _loose:
		_loose_from = _pelvis.transform
		_loose_to = _from.duplicate()
	else:
		_pelvis.rotation = Vector3(_pelvis.rotation.x, 0.0, 0.0)
		_pelvis.position = Vector3(0.0, _pelvis.position.y, 0.0)
	_leant = false
	_lie_from = Vector2(_pelvis.rotation.x, _pelvis.position.y)
	_lap_from = _lap_to
	_lap_to = Motion.LAP.get("crouch" if low else pose, 1.0)
	_lie_to = Vector2(deg_to_rad(TIPPED.get(pose, 0.0)), LOW.get(pose, Body.HIP_HEIGHT * _size))
	if Motion.HELD.has(pose):
		_to = _held()
		_hips_to = Vector3.ZERO
	elif Motion.STAGES.has(pose):
		_stage_at(0.0)
	else:
		var at := int(_idle * Motion.KEPT)
		var still := _at_rest()
		_to = still.turns.slice(at * Body.BONES, (at + 1) * Body.BONES)
		_hips_to = still.hips[at]
	_take_in_hand()
	_hold()
	close_hands()
	_show_face()
	_punch = 0.0
	if not walks_on or not on_their_feet():
		_pace = 0.0
	_stroke = 0.0  # upright, treading water, until swim() says otherwise
	_blend = 0.0
	var lay := _loose_from.basis.y.y < 0.5 * _size if _loose else absf(_lie_from.x) > 1.0
	_change = GET_UP if lay and _lie_to.x == 0.0 else CHANGE
	if Engine.get_process_frames() == _born:
		settle()
	else:
		set_process(true)


## Astride this vehicle, or on its saddle, with both hands on its grips if it has any.
func ride(def: Dictionary) -> void:
	grips = Content.vec3(def["grips"]) - Content.vec3(def.get("seat", [0, 0, 0])) if def.has("grips") else Vector3.ZERO
	set_pose("ride")


## As whoever drives this holds themselves.
func drive(vehicle: Node3D) -> void:
	if vehicle.sitting() == "ride":
		ride(vehicle.def)
	else:
		set_pose(vehicle.sitting())


## How the bones are turned in a pose that is held.
func _held() -> Array[Quaternion]:
	var out := Motion.held(pose).duplicate()
	if pose != "ride" or grips == Vector3.ZERO:
		return out
	for step in MOST_LEANS:
		if _to_grip(out, 1).length() < ARM:
			break
		out[Body.SPINE] = Quaternion(Vector3.RIGHT, -LEANS) * out[Body.SPINE]
		out[Body.HEAD] = Quaternion(Vector3.RIGHT, LEANS) * out[Body.HEAD]
	for i in 2:
		_grip(out, i)
	return out


## (The palm is put where the grip should be, then moved by as much as the grip is off.)
func _grip(out: Array[Quaternion], i: int) -> void:
	var own := Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	var way := _to_grip(out, i)
	var palm := way
	for again in 3:
		Motion.hold_at(out, i, palm + Body.SHOULDER, ELBOWS_OUT)
		var held := out[Body.ARM_L + i] * (_pelvis.get_bone_rest(Body.FORE_L + i).origin + out[Body.FORE_L + i] * (IN_FIST * Vector3(-own.x, 1.0, 1.0)))
		palm += way - held * own


## From shoulder `i` to its grip, as the chest is turned (x: outward).
func _to_grip(out: Array[Quaternion], i: int) -> Vector3:
	var own := Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	var hips := Transform3D(Basis.from_scale(Vector3.ONE * _size), Vector3(0.0, LOW["ride"], 0.0))
	var chest := hips * Transform3D(Basis(out[Body.SPINE]), _pelvis.get_bone_rest(Body.SPINE).origin)
	return (chest.affine_inverse() * (grips * own) - _pelvis.get_bone_rest(Body.ARM_L + i).origin) * own


## At once in the pose they were going into.
func settle() -> void:
	_let_go()
	_eases = false
	if (_limp or _loose) and pose in FELLED:
		_lie_as_posed()
	_blend = 1.0
	if comes_round:
		_look_that_way()
	_show()


## The arms as the pose has them, a hand at the ear, or both round something held in front
## of the chest.
func _hold() -> void:
	if Motion.UPPER.has(pose):
		_raise(Motion.upper(pose))
	elif phoning:
		_raise(Motion.upper("phone"))
	if not carrying:
		return
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		for part in 2:
			var turn: Vector3 = HOLDING[part]
			_to[Body.ARM_L + part * 2 + i] = Quaternion.from_euler(Vector3(turn.x, 0.0, turn.z * side))


func _raise(how: Motion.Upper) -> void:
	var at := _moment * how.rows.size()
	var one: Array[Quaternion] = how.rows[int(at) % how.rows.size()]
	var two: Array[Quaternion] = how.rows[(int(at) + 1) % how.rows.size()]
	var share := at - floorf(at)
	var up := aim_pitch if how.aims else 0.0
	var chest := _to[Body.HIPS] * _to[Body.SPINE]
	if how.chest:
		# The back takes some of the way up or down, the arms the rest.
		chest = Quaternion(Vector3.RIGHT, up * 0.3) * one[0].slerp(two[0], share)
		_to[Body.SPINE] = _to[Body.HIPS].inverse() * chest
		_to[Body.HEAD] = chest.inverse() * Quaternion(Vector3.RIGHT, up * 0.8) * one[1].slerp(two[1], share)
	var lift := Quaternion(chest.inverse() * Vector3.RIGHT, up * 0.7)
	for i in 2:
		if how.arms[i]:
			_to[Body.ARM_L + i] = lift * one[2 + i].slerp(two[2 + i], share)
			_to[Body.FORE_L + i] = one[4 + i].slerp(two[4 + i], share)


## Shows what the pose has them hold, made the first time.
func _take_in_hand() -> void:
	var calls := phoning or pose == "phone" or (pose == "stand" and _way == Motion.TEXTING and not low and not carrying and holding == [0.0, 0.0])
	if calls and _phone == null:
		_phone = _telephone()
	if _phone:
		_phone.visible = calls
	if pose == "film" and _camera_phone == null:
		_camera_phone = BoneAttachment3D.new()
		_camera_phone.bone_name = Body.NAMES[Body.SPINE]
		_pelvis.add_child(_camera_phone)
		# (Between the palms as Motion.UPPER has them, seen from the waist.)
		_camera_phone.add_child(_phone_mesh(Transform3D(Basis.from_scale(Vector3(0.15, 0.072, 0.011)), Vector3(0.0, 0.525, -0.395))))
	if _camera_phone:
		_camera_phone.visible = pose == "film"
	if pose == "sweep" and _broom == null:
		_broom = Content.build_model(BROOM)
		_pelvis.add_child(_broom)
	if _broom:
		_broom.visible = pose == "sweep"


func _place_broom() -> void:
	if pose != "sweep":
		return
	var upper := _pelvis.get_bone_global_pose(Body.FORE_R) * Motion.grasp(1)
	var lower := _pelvis.get_bone_global_pose(Body.FORE_L) * Motion.grasp(0)
	_broom.transform = Transform3D(Basis.looking_at(lower - upper, Vector3.FORWARD), upper)


func _phone_mesh(at: Transform3D) -> MeshInstance3D:
	var phone := MeshInstance3D.new()
	phone.mesh = Content.unit_mesh("box")
	phone.material_override = Content.material("dark", "plastic")
	phone.transform = at
	phone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	phone.visibility_range_end = 40.0
	return phone


## In the palm of the right hand.
func _telephone() -> BoneAttachment3D:
	var hand := BoneAttachment3D.new()
	hand.bone_name = Body.NAMES[Body.FORE_R]
	_pelvis.add_child(hand)
	hand.add_child(_phone_mesh(Transform3D(Basis.from_scale(Vector3(0.011, 0.15, 0.072)), Vector3(-0.028, -Motion.PALM - 0.01, -0.012))))
	return hand


## Puts the bones where they are wanted, or as far on the way there as they have come.
func _show() -> void:
	_put_bones()
	_row = -1
	if _steps:
		_set_feet()


func _put_bones() -> void:
	if _eases:
		var part := smoothstep(0.0, 1.0, _blend)
		# (What the arms are at does not wait for that: a gun is where it is aimed.)
		var at_it := _acts or carrying
		for bone in Body.BONES:
			_pelvis.set_bone_pose_rotation(bone, _to[bone] if at_it and not STEPPING.has(bone) else _from[bone].slerp(_to[bone], part))
		_pelvis.set_bone_pose_position(Body.HIPS, _hips_from.lerp(_hips_to, part))
		return
	if _blend >= 1.0:
		for bone in Body.BONES:
			_pelvis.set_bone_pose_rotation(bone, _to[bone])
		_pelvis.set_bone_pose_position(Body.HIPS, _hips_to)
		if _loose:
			_loose = false
			_pelvis.transform = _as_posed()
		if not _leant:
			_pelvis.rotation.x = _lie_to.x
			_pelvis.position.y = _lie_to.y
		_lay_lap(_lap_to)
		_lap_from = _lap_to
		_place_broom()
		return
	var share := smoothstep(0.0, 1.0, _blend)
	var limbs := smoothstep(0.0, 1.0, minf(1.0, _blend * LIMBS_FIRST)) if _loose else share
	for bone in Body.BONES:
		var to := _to[bone]
		if _loose:
			# (An arm that lay over the head has half a turn to go, to where that changes meanwhile:
			# all the way round the side it began on, not now one and now the other.)
			if to.dot(_loose_to[bone]) < 0.0:
				to = -to
			_loose_to[bone] = to
			_pelvis.set_bone_pose_rotation(bone, _from[bone].slerpni(to, limbs))
		else:
			_pelvis.set_bone_pose_rotation(bone, _from[bone].slerp(to, limbs))
	_pelvis.set_bone_pose_position(Body.HIPS, _hips_from.lerp(_hips_to, share))
	if _loose:
		_pelvis.transform = _loose_from.interpolate_with(_as_posed(), share)
	else:
		_pelvis.rotation.x = lerpf(_lie_from.x, _lie_to.x, share)
		_pelvis.position.y = lerpf(_lie_from.y, _lie_to.y, share)
	_lay_lap(lerpf(_lap_from, _lap_to, share))
	_place_broom()


func _lay_lap(flat: float) -> void:
	if _skirt and _lap_from != _lap_to:
		for bone in range(Body.LAP_L, Body.ALL):
			_pelvis.set_bone_pose_scale(bone, Vector3(1.0, 1.0, flat))


## Only while a pose changes, a punch is thrown, somebody falls or gets up, or they speak or look at
## someone.
func _process(delta: float) -> void:
	if _limp:
		_fall_on(delta)
		return
	if _risen < 1.0:
		_rise_on(delta)
	elif _blend < 1.0 and not _eases:
		_blend = minf(1.0, _blend + delta / _change)
		_show()
	if _behind != 0.0 and not on_their_feet():
		_come_round(delta)  # (sitting down, say)
	if _punch > 0.0:
		_punch = maxf(0.0, _punch - delta / _slower)
		var out := minf(1.0, (PUNCH_OUT + PUNCH_BACK - _punch) / PUNCH_OUT) if _punch > PUNCH_BACK else _punch / PUNCH_BACK
		var ends: Dictionary = BLOWS[_blow]
		for bone: int in ends:
			var turned := Quaternion.from_euler(ends[bone])
			_pelvis.set_bone_pose_rotation(bone, _to[bone] * Quaternion.IDENTITY.slerp(turned, out) if bone == Body.SPINE else _to[bone].slerp(turned, out))
	if _jolt > 0.0:
		_jolt_on(delta)
	if speaking():
		_speaks_for -= delta
		if not speaking():
			_show_face()
	if _passing != "":
		_passes_in -= delta
		if _passes_in <= 0.0:
			_passing = ""
			_show_face()
	if _shown != _to_show:
		var way := _to_show - _shown
		var step := FEELS_IN * delta * maxf(1.0, way.length())
		_shown = _to_show if way.length() <= step else _shown + way * (step / way.length())
		_paint.set_shader_parameter(&"mood", _shown)
	if _watched or _turned != Vector2.ZERO:
		_turn_head(delta)
		_show_face()
	if (_blend >= 1.0 or _eases) and _risen >= 1.0 and _jolt <= 0.0 and _punch <= 0.0 and not speaking() and _passing == "" and _shown == _to_show and _watched == null and _turned == Vector2.ZERO and (_behind == 0.0 or on_their_feet()):
		set_process(false)


## A blow: a quick jab with the right arm, or another of BLOWS.
func punch(blow := "jab") -> void:
	if _pelvis == null:
		return
	if _blend >= 1.0:
		for bone in Body.BONES:
			_to[bone] = _pelvis.get_bone_pose_rotation(bone)
	_punch = PUNCH_OUT + PUNCH_BACK
	_blow = blow if BLOWS.has(blow) else "jab"
	_slower = LAST_BLOWS.get(_blow, 1.0)
	close_hands(true)
	set_process(true)


## Sitting, one hand (0 the left, 1 the right) held out to `palm` (in the world) and the
## shoulders and the head turned after `way`: out of a car's window, over the side of a boat.
## Each step for as long as it is held there; `rest_arms` takes it back.
func stretch(arm: int, palm: Vector3, way: Vector3) -> void:
	if _pelvis == null or not Motion.HELD.has(pose):
		return
	var sits := _held()
	var ahead := _pelvis.global_basis.orthonormalized().inverse() * way
	var turn := clampf(atan2(-ahead.x, -ahead.z), -1.5, 1.5)
	_to = sits.duplicate()
	_to[Body.SPINE] = Quaternion(Vector3.UP, turn * 0.42) * sits[Body.SPINE]
	_to[Body.HEAD] = Quaternion(Vector3.UP, turn * 0.5) * Quaternion(Vector3.RIGHT, clampf(asin(clampf(ahead.y, -1.0, 1.0)), -0.5, 0.5)) * sits[Body.HEAD]
	_pelvis.set_bone_pose_rotation(Body.SPINE, _to[Body.SPINE])
	var chest := _pelvis.global_transform * _pelvis.get_bone_global_pose(Body.SPINE)
	var own := Vector3(-1.0 if arm == 0 else 1.0, 1.0, 1.0)
	var at := chest.affine_inverse() * palm + Body.joints(false)[Body.SPINE]
	Motion.hold_at(_to, arm, at * own, Vector3(0.7, -1.0, 0.3) * own)
	if pose == "ride" and grips != Vector3.ZERO:
		_grip(_to, 1 - arm)
	if _blend >= 1.0:
		_show()


## The arms back to where the pose has them.
func rest_arms() -> void:
	if Motion.HELD.has(pose):
		set_pose(pose)


## speed in m/s. Call every frame.
func animate(speed: float, delta: float) -> void:
	if _pelvis == null or not _on_foot:
		return
	var moved := _moved_in
	_moved_in = Engine.get_process_frames()
	_since += delta
	_frame += 1
	if _frame % _every != 0 or (Screen.sparing and _may_wait()):
		return
	_posed_in = _moved_in
	delta = _since
	_since = 0.0
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		_far_off = camera.get_global_position().distance_to(get_global_position()) if camera else 0.0
		_every = 1 if _far_off < FAR[0] else (2 if _far_off < FAR[1] else 3)
		if not _knows_beside and _pace == 0.0 and speed == 0.0 and _far_off < FEET_SEEN:
			_knows_beside = true
			if _somebody_stands(_way):
				_stands_for = 0.0
	if comes_round and (_behind != 0.0 or get_parent_node_3d().rotation.y != _owner_faced):
		if _every == 1 and _moved_in - moved < UP_TO_DATE:
			_come_round(delta)
		else:
			_look_that_way()
	if _room_for > 0.0 or _beside != 0.0:
		_step_aside(delta)
	if talk:
		talk.go_on(self, delta)
	if speaking() or (pose == "talk" and talk == null and _watched == null):
		_go_on_talking(delta)
	if _row >= 0 and speed == 0.0 and _pace == 0.0 and _behind == 0.0 and _clip == null and not _steps and not _leant and _jolt <= 0.0:
		# (As they were a moment ago, to the next row of their table.)
		var on := _idle + delta / (_row_of.seconds * _slowly)
		if int(on * Motion.KEPT) == _row:
			_idle = on
			_stands_for -= delta
			if _far_off < EVERY_PICTURE:
				_between_rows()
			return
	if _close and weighs:
		_carry_weight(speed, delta)
	var keeps_on := speed == _asked
	_asked = speed
	if _eases:
		_blend = minf(1.0, _blend + delta / _change)
		_eases = _blend < 1.0
	var steps := false
	if _pace != speed or _treads or (speed == 0.0 and _behind != 0.0):
		steps = _change_pace(speed, keeps_on, delta)
	if _leant or lean != Vector2.ZERO:
		_lean_over()
	var way := 1.0
	if heading != 0.0 or _aside != 0.0:
		# Backwards the legs go through their steps the other way round.
		var back := absf(heading) > PI * 0.5 + 0.1
		var aside := (heading - signf(heading) * PI if back else heading) if speed > 0.0 else 0.0
		_aside = move_toward(_aside, aside, delta * 9.0)
		way = -1.0 if back else 1.0
	if _acts and Motion.upper(pose).seconds > 0.0:
		_moment = fmod(_moment + delta / Motion.upper(pose).seconds, 1.0)
	var free := (_blend >= 1.0 and not _treads) and _punch <= 0.0 and not carrying and not phoning and not _acts and _aside == 0.0 and twist == 0.0
	var crouched := low or pose == "crouch"
	var manner := Motion.LADEN if laden else _manner

	# Keeping to a speed, as nearly everyone does nearly always: one table.
	var one: Motion.Gait
	var two: Motion.Gait
	var at := 0
	var step := 0
	var share := 0.0
	if keeps_on and _pace == speed and speed >= Motion.SPEEDS[0]:
		var key := speed + (100.0 if crouched else 0.0)
		if _gait_for != key:
			_gait = Motion.steady(speed, crouched, manner)
			_gait_for = key
		_phase = fposmod(_phase + way * speed * delta / (_gait.cycle * _size), 1.0)
		step = int(_phase * Motion.KEPT)
		if free:
			_row = -1
			var turns := _gait.turns
			var row := step * Body.BONES
			for bone in Body.BONES:
				_pelvis.set_bone_pose_rotation(bone, turns[row + bone])
			_pelvis.set_bone_pose_position(Body.HIPS, _gait.hips[step])
			if _close:
				_plant(_gait)
			if _clip:
				_gesticulate(turns, row, delta, true)
			return
		one = _gait
		two = _gait
		at = step
	else:
		# Between two: standing and the slowest walk, or two speeds.
		one = _at_rest()
		two = one
		_idle = fmod(_idle + delta / (one.seconds * _slowly), 1.0)
		at = int(_idle * Motion.KEPT)
		step = at
		if _pace == 0.0 and _blend >= 1.0 and not low and pose in SHIFTING:
			_stands_for -= delta
			if _stands_for <= 0.0 and _clip == null:
				_shift()
				one = _at_rest()
				two = one
				free = free and _blend >= 1.0
		if _steps and not _treads:
			_step_on(one, delta)
		if _pace > 0.01:
			var i := 0
			while i < Motion.SPEEDS.size() - 1 and _pace > Motion.SPEEDS[i]:
				i += 1
			two = Motion.gait(i, crouched, manner)
			var cycle := two.cycle
			if i == 0:
				share = _pace / Motion.SPEEDS[0]
				cycle *= share
			else:
				one = Motion.gait(i - 1, crouched, manner)
				share = minf(1.0, (_pace - Motion.SPEEDS[i - 1]) / (Motion.SPEEDS[i] - Motion.SPEEDS[i - 1]))
				cycle = lerpf(one.cycle, cycle, share)
			_phase = fposmod(_phase + way * _pace * delta * (QUICK_STEPS if steps else 1.0) / (cycle * _size), 1.0)
			step = int(_phase * Motion.KEPT)
			if i > 0:
				at = step
	if free and share == 0.0:
		_hold_still(one, at)
		if _clip:
			_gesticulate(one.turns, -1 if _far_off < EVERY_PICTURE else at * Body.BONES, delta, true)
		return
	_hips_to = one.hips[at].lerp(two.hips[step], share)
	var from := at * Body.BONES
	var to := step * Body.BONES
	var slower := one.turns
	var faster := two.turns
	if share == 0.0:
		_to = slower.slice(from, from + Body.BONES)
	else:
		for bone in Body.BONES:
			_to[bone] = slower[from + bone].slerp(faster[to + bone], share)
	if (_close or _treads) and _pace > 0.01:
		# (Between two rows, as `_plant` has it.)
		var next := (step + 1) % Motion.KEPT
		var part := _phase * Motion.KEPT - step
		var walks := at == step
		var then := next * Body.BONES
		for bone: int in STEPPING:
			var turn := slower[from + bone].slerp(slower[then + bone], part) if walks else slower[from + bone]
			_to[bone] = turn.slerp(faster[to + bone].slerp(faster[then + bone], part), share) if share > 0.0 else turn
		_hips_to = (one.hips[at].lerp(one.hips[next], part) if walks else one.hips[at]).lerp(two.hips[step].lerp(two.hips[next], part), share)
	if _aside != 0.0:
		# The hips go most of the way round to it, the back brings the shoulders home.
		var turn := Quaternion(Vector3.UP, _aside * 0.8)
		var chest := _to[Body.HIPS] * _to[Body.SPINE]
		_to[Body.HIPS] = turn * _to[Body.HIPS]
		_hips_to = turn * _hips_to
		_to[Body.SPINE] = _to[Body.HIPS].inverse() * chest
	if twist != 0.0:
		_to[Body.SPINE] = _to[Body.SPINE] * Quaternion(Vector3.UP, twist * 0.55)
		_to[Body.HEAD] = _to[Body.HEAD] * Quaternion(Vector3.UP, twist * 0.45)
	_hold()
	if _clip:
		_gesticulate(_to, 0, delta, false)
	_show()
	if _acts and _pace == 0.0 and _blend >= 1.0 and _far_off > EVERY_PICTURE and not carrying and not phoning and twist == 0.0 and Motion.upper(pose).seconds == 0.0 and not Motion.upper(pose).aims:
		# (On the phone, say: from here on so are they as they stand, until there is another row.)
		_row = at
		_row_of = one


## Coming to go as fast as they are asked to. Coming round where they stand, they step: from near one foot
## after the other is put where it should be, and so they stop. True: they step where they are, from afar.
func _change_pace(speed: float, keeps_on: bool, delta: float) -> bool:
	_took = delta
	_keeps_pace = keeps_on and _pace == speed
	var goes := speed
	var steps := false
	if speed == 0.0:
		steps = _behind != 0.0 and absf(_behind) > NEEDS_STEPS
		if (_pace > 0.0 or steps) and (not _steps or _treads) and _minds_feet():
			_keep_feet()
			if _pace > 0.0:
				_pace = 0.0
				_ease_into(STOPS)
				_stands_for = maxf(_stands_for, 1.5)
				_knows_beside = false
		steps = steps and not _steps
	elif _pace == 0.0:
		_set_off(speed)
	elif speed < _pace and speed < SLOWS_FROM and not _treads and _minds_feet():
		_tread()
	if steps:
		goes = ON_THE_SPOT
		if _pace == 0.0:
			_phase = 0.6 if _behind < 0.0 else 0.1
	if _pace != goes:
		_pace = move_toward(_pace, goes, (pick_up if goes > _pace else minf(pick_up, SETTLES)) * delta)
	if (_pace > RUNS) != _runs:
		_runs = not _runs
		close_hands()
	return steps


## As a row of a table has whoever stands. (Those last for several pictures: only a new one is told to the
## skeleton.)
func _hold_still(still: Motion.Gait, at: int) -> void:
	var turns := still.turns
	var row := at * Body.BONES
	if _far_off < EVERY_BONE:
		var next := (at + 1) % Motion.KEPT
		var part := _idle * Motion.KEPT - at
		var then := next * Body.BONES
		for bone in Body.BONES:
			_pelvis.set_bone_pose_rotation(bone, turns[row + bone].slerp(turns[then + bone], part))
		_pelvis.set_bone_pose_position(Body.HIPS, still.hips[at].lerp(still.hips[next], part))
		_row = -1
	else:
		if at != _row or still != _row_of or _steps or _jolt > 0.0:
			_row = at
			_row_of = still
			for bone in Body.BONES:
				_pelvis.set_bone_pose_rotation(bone, turns[row + bone])
			_pelvis.set_bone_pose_position(Body.HIPS, still.hips[at])
		if _far_off < EVERY_PICTURE:
			_between_rows()
	if _steps:
		_set_feet()


## Up close the back and the head go from one row to the next.
func _between_rows() -> void:
	var turns := _row_of.turns
	var row := _row * Body.BONES
	var next := (_row + 1) % Motion.KEPT * Body.BONES
	var part := _idle * Motion.KEPT - _row
	_pelvis.set_bone_pose_rotation(Body.SPINE, turns[row + Body.SPINE].slerp(turns[next + Body.SPINE], part))
	_pelvis.set_bone_pose_rotation(Body.HEAD, turns[row + Body.HEAD].slerp(turns[next + Body.HEAD], part))


# --- The feet of whoever stands, stops and sets off ----------------------------------------------

## From here on the bones go from how they are now.
func _go_from_here() -> void:
	_from.clear()
	for bone in Body.BONES:
		_from.append(_pelvis.get_bone_pose_rotation(bone))
	if _turned != Vector2.ZERO and _from[Body.HEAD].is_equal_approx(_head_is):
		_from[Body.HEAD] = _head_was  # (`_turn_head` puts the rest on top of it)
	_hips_from = _pelvis.get_bone_pose_position(Body.HIPS)


## To how `animate` will have them, in so many seconds. (Out of another pose they are on their way there.)
func _ease_into(seconds: float) -> void:
	if _blend < 1.0 and not _eases:
		return
	_go_from_here()
	_blend = 0.0
	_change = seconds
	_eases = true


## Another of their ways to stand: the weight goes over, the hands do something else, and the feet follow.
func _shift() -> void:
	_beat = fmod(_beat + 0.381966, 1.0)
	_stands_for = lerpf(STANDS.x, STANDS.y, _beat)
	if _every > 1:
		return
	for k in _ways.size():
		_which = (_which + 1) % _ways.size()
		var next := _ways[_which]
		if next != _way and not (next == Motion.TEXTING and _far_off > FEET_SEEN) and not _somebody_stands(next):
			break
	if _ways[_which] == _way:
		return
	_way = _ways[_which]
	_choose_stand()
	if _far_off < EVERY_PICTURE and _minds_feet():
		_keep_feet()
	_ease_into(SHIFTS)
	_take_in_hand()
	close_hands()


## Does anybody next to them stand like that?
func _somebody_stands(way: int) -> bool:
	if not is_inside_tree():
		return false
	way = Motion.LIKE.get(way, way)
	var here := get_global_position()
	for one: Node3D in get_tree().get_nodes_in_group(&"bodies"):
		if one != self and Motion.LIKE.get(one._way, one._way) == way and one._pace == 0.0 and one.pose in SHIFTING and here.distance_squared_to(one.get_global_position()) < BESIDE * BESIDE:
			return true
	return false


## Near enough for anybody to see where they put their feet, and on them.
func _minds_feet() -> bool:
	return _far_off < FEET_SEEN and not _loose and heading == 0.0 and _aside == 0.0 and is_inside_tree() and not _at_rest().feet.is_empty()


## Their feet stay on the ground where they are, from now on until each has been put elsewhere.
func _keep_feet() -> void:
	if _pelvis == null or not is_inside_tree():
		return
	var here := global_transform
	for i in 2:
		var at := foot(i)
		var ahead := -at.basis.z.normalized()
		_tips[i] = asin(clampf(ahead.y, -1.0, 1.0))
		ahead = (here.basis * Vector3(ahead.x, 0.0, ahead.z)).normalized()
		var over := Motion.rolled(_tips[i])
		_stood[i] = here * at.origin - ahead * over.x * _size
		_stood[i].y = maxf(Body.ANKLE, Body.ANKLE + at.origin.y / _size - over.y)
		_toes[i] = atan2(-ahead.x, -ahead.z)
	_was_at = here.origin
	_lifts = -1
	_treads = false
	_steps = true


## The feet are where the pose and the walk have them again.
func _let_go() -> void:
	_steps = false
	_treads = false


## The leg first that nothing rests on.
func _set_off(speed: float) -> void:
	var first := 1 if Motion.CARRIES.get(_way, 1.0 if _beat < 0.5 else -1.0) < 0.0 else 0
	if _steps and _lifts >= 0:
		first = _lifts
	# (Its step on the ground is all but over, the other's a third.)
	_phase = fposmod(Motion.ON_THE_GROUND + 0.01 + 0.10 * _beat - 0.5 * first, 1.0)
	if speed > UNHURRIED or not _minds_feet():
		_let_go()
		return
	var were := _steps
	_tread(not were)
	_gone[0] = -1.0
	_gone[1] = -1.0
	_ease_into(SETS_OFF)


## From here on a foot of theirs that is on the ground stays there until its step is over.
func _tread(from_here := true) -> void:
	if from_here:
		_keep_feet()
		# (Whoever has this body has gone on already since the bones were set.)
		for i in 2:
			_stood[i] += global_basis.z.normalized() * _pace * _took
	_treads = true
	for i in 2:
		_gone[i] = -1.0 if fposmod(_phase + 0.5 * i, 1.0) < Motion.ON_THE_GROUND else 1.0


## Where a foot of somebody who stands so should be, in the world.
func _should_stand(still: Motion.Gait, i: int, here: Transform3D) -> Vector3:
	var out := here * (still.feet[i] * _size)
	out.y = Body.ANKLE
	return out


func _step_on(still: Motion.Gait, delta: float) -> void:
	var here := global_transform
	if still.feet.is_empty() or here.origin.distance_to(_was_at) > CARRIED * delta + 0.01:
		_let_go()
		return
	_was_at = here.origin
	var faces := here.basis.get_euler().y
	if _lifts < 0:
		var most := CLOSE_BY
		var left := 0.0
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var to := _should_stand(still, i, here)
			var off := Vector2(to.x - _stood[i].x, to.z - _stood[i].z).length()
			off += absf(wrapf(faces - side * still.toes[i] - _toes[i], -PI, PI)) * TOES_COUNT
			left = maxf(left, off + absf(_tips[i]))
			if _stood[i].y > Body.ANKLE + 0.01:
				off += 1.0  # (in the air as it is)
			elif off > CLOSE_BY and Motion.CARRIES.get(_way, 0.0) == side:
				off += 0.05  # (it will carry: until then the other does)
			if off > most:
				most = off
				_lifts = i
		if _lifts < 0:
			# (What little is left, without anybody seeing it.)
			for i in 2:
				_stood[i] = _stood[i].move_toward(_should_stand(still, i, here), 0.05 * delta)
				var toes := faces - (-1.0 if i == 0 else 1.0) * still.toes[i]
				_toes[i] = toes + move_toward(wrapf(_toes[i] - toes, -PI, PI), 0.0, 0.4 * delta)
				_tips[i] = move_toward(_tips[i], 0.0, ROLLS * delta)
			_steps = left > 0.001 or _blend < 1.0 or _behind != 0.0
			return
		_lift = 0.0
		_lift_from = _stood[_lifts]
		_lift_toes = _toes[_lifts]
		_lift_tip = _tips[_lifts]
	var to := _should_stand(still, _lifts, here)
	var toes := faces - (-1.0 if _lifts == 0 else 1.0) * still.toes[_lifts]
	var far := Vector2(to.x - _lift_from.x, to.z - _lift_from.z).length()
	_lift = minf(1.0, _lift + delta / lerpf(LIFTED.x, LIFTED.y, clampf(absf(_behind), 0.0, 1.0)))
	var share := smoothstep(0.0, 1.0, _lift)
	var up := sin(PI * _lift)
	_stood[_lifts] = _lift_from.lerp(to, share) + Vector3(0.0, up * (LIFT.x + LIFT.y * far), 0.0)
	_toes[_lifts] = lerp_angle(_lift_toes, toes, share)
	_tips[_lifts] = lerpf(_lift_tip, 0.0, share) - up * minf(0.30, 0.08 + far)
	var other := 1 - _lifts
	_tips[other] = move_toward(_tips[other], 0.0, ROLLS * delta)
	var wrung := wrapf(_toes[other] - faces, -PI, PI)
	if absf(wrung) > WRUNG:
		_toes[other] = faces + signf(wrung) * WRUNG
	if _lift >= 1.0:
		_lifts = -1


## The legs to where the feet are, from wherever the hips have come to: no higher than the legs are
## long, and a little over the foot that is down while the other is in the air.
func _set_feet() -> void:
	if _legs.is_empty():
		_legs.resize(Body.BONES)
	var here := global_transform
	if _treads:
		_go_over(here)
	var hips := _pelvis.get_bone_pose_rotation(Body.HIPS)
	var middle := _pelvis.get_bone_pose_position(Body.HIPS) + Vector3(0.0, Body.HIP_HEIGHT, 0.0)
	if _lifts >= 0 and not _treads:
		middle.x += (0.016 if _lifts == 0 else -0.016) * sin(PI * _lift)
	var there := here.affine_inverse()
	var faces := here.basis.get_euler().y
	var inside := _pelvis.transform.affine_inverse()
	var ankles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var sinks := 0.0
	for i in 2:
		var over := Motion.rolled(_tips[i])
		var at := there * (_stood[i] + Vector3(-sin(_toes[i]), 0.0, -cos(_toes[i])) * over.x * _size)
		at.y = (_stood[i].y + over.y - Body.ANKLE) * _size
		ankles[i] = inside * at + Vector3(0.0, Body.HIP_HEIGHT, 0.0)
		var socket := middle + hips * Vector3(-0.092 if i == 0 else 0.092, 0.0, 0.0)
		var off := Vector2(ankles[i].x - socket.x, ankles[i].z - socket.z).length_squared()
		if off > TOO_FAR * TOO_FAR:
			_let_go()  # (put somewhere else since)
			return
		# (Less for one that leaves the ground.)
		var rests := clampf(1.0 - (_stood[i].y - Body.ANKLE) / 0.03, 0.0, 1.0)
		sinks = maxf(sinks, (socket.y - ankles[i].y - sqrt(maxf(0.09, Motion.LEG * Motion.LEG * 0.997 - off))) * rests)
	middle.y -= sinks
	_pelvis.set_bone_pose_position(Body.HIPS, middle - Vector3(0.0, Body.HIP_HEIGHT, 0.0))
	for i in 2:
		Motion.reach(_legs, i, middle, hips, ankles[i], _tips[i], (1.0 if i == 0 else -1.0) * wrapf(_toes[i] - faces, -PI, PI))
		_pelvis.set_bone_pose_rotation(Body.THIGH_L + i, _legs[Body.THIGH_L + i])
		_pelvis.set_bone_pose_rotation(Body.SHIN_L + i, _legs[Body.SHIN_L + i])
		_pelvis.set_bone_pose_rotation(Body.FOOT_L + i, _legs[Body.FOOT_L + i])


## Setting off and slowing down: whichever foot is on the ground stays there and only rolls over, as the walk
## has it do; whichever is in the air is on its way from there to where the walk has it, and is there when
## it comes down.
func _go_over(here: Transform3D) -> void:
	var all := true
	for i in 2:
		var at := foot(i)
		var ahead := -at.basis.z.normalized()
		var tip := asin(clampf(ahead.y, -1.0, 1.0))
		var on := fposmod(_phase + 0.5 * i, 1.0)
		var down := on < Motion.ON_THE_GROUND and _pace < UNHURRIED + 0.4
		if _gone[i] >= 1.0 and down and not _keeps_pace:
			_gone[i] = -1.0
		if _gone[i] < 0.0 and down:
			_tips[i] = move_toward(_tips[i], tip, ROLLS * _took)
			_stood[i].y = move_toward(_stood[i].y, Body.ANKLE, 0.4 * _took)
			all = false
			continue
		ahead = (here.basis * Vector3(ahead.x, 0.0, ahead.z)).normalized()
		var over := Motion.rolled(tip)
		var to := here * at.origin - ahead * over.x * _size
		to.y = maxf(Body.ANKLE, Body.ANKLE + at.origin.y / _size - over.y)
		var points := atan2(-ahead.x, -ahead.z)
		if _gone[i] < 0.0:
			_gone[i] = 0.0
			_left_at[i] = maxf(on, Motion.ON_THE_GROUND)
			_off_by[i] = _stood[i] - to
			_off_turn[i] = Vector2(wrapf(_toes[i] - points, -PI, PI), _tips[i] - tip)
		if _gone[i] < 1.0:
			_gone[i] = 1.0 if down else smoothstep(0.0, 1.0, (on - _left_at[i]) / maxf(0.05, 0.97 - _left_at[i]))
			var left := 1.0 - _gone[i]
			to += _off_by[i] * left
			to.y += CLEARS * sin(PI * _gone[i])
			points += _off_turn[i].x * left
			tip += _off_turn[i].y * left
		all = all and _gone[i] >= 1.0
		_stood[i] = to
		_toes[i] = points
		_tips[i] = tip
	if all and _keeps_pace:
		_let_go()


## Between two rows of its table a foot on the ground goes back and forth by up to a centimetre or
## three: up close the legs are as they are just now.
func _plant(gait: Motion.Gait) -> void:
	var turns := gait.turns
	var at := _phase * Motion.KEPT
	var row := int(at) * Body.BONES
	var next := (int(at) + 1) % Motion.KEPT * Body.BONES
	for bone: int in STEPPING:
		_pelvis.set_bone_pose_rotation(bone, turns[row + bone].slerp(turns[next + bone], at - int(at)))
	_pelvis.set_bone_pose_position(Body.HIPS, gait.hips[int(at)].lerp(gait.hips[(int(at) + 1) % Motion.KEPT], at - int(at)))


## After whoever has this body, which way they look now. Aiming and falling do not wait.
func _come_round(delta: float) -> void:
	var faces: float = get_parent_node_3d().rotation.y
	var lost := delta == 0.0 and Engine.get_process_frames() - _moved_in >= UP_TO_DATE
	if lost or is_nan(_owner_faced) or pose.begins_with("aim") or pose in ["thrown", "down", "prone"]:
		_look_that_way()
		return
	if faces != _owner_faced:
		_behind = wrapf(_behind + _owner_faced - faces, -PI, PI)
		_owner_faced = faces
	elif _behind == 0.0:
		return
	_behind = move_toward(_behind, 0.0, clampf(absf(_behind) * 12.0, ROUND.y, ROUND.x) * delta)
	rotation.y = _behind


func _look_that_way() -> void:
	_owner_faced = get_parent_node_3d().rotation.y
	if _behind != 0.0:
		_behind = 0.0
		rotation.y = 0.0


## Are they in anything to go running in? (No skirt, nor a suit.)
func can_run_in_that() -> bool:
	return _by_nature.get("legs", "") in RUN_IN and not _by_nature.get("top", "") in ["blazer", "smart"]


## Whom nothing else moves (at a till, on a bench) breathes all the same while they are seen
## close by, and shifts their weight (core/up_close.gd).
func breathe(delta: float) -> void:
	if _pelvis == null or not _close or is_processing() or Engine.get_process_frames() - _moved_in < 3:
		return
	if on_their_feet():
		var were := _moved_in
		animate(0.0, delta)
		_moved_in = were
	elif pose in ["sit", "aboard", "sip", "sunbathe"]:
		_idle = fmod(_idle + delta / Motion.STANDING_SECONDS, 1.0)
		_pelvis.set_bone_pose_rotation(Body.SPINE, _to[Body.SPINE] * Quaternion(Vector3.RIGHT, 0.016 * sin(2.0 * TAU * _idle)))


## Into a turn with the shoulders first, forward into the first step, back on the heels to stop.
func _carry_weight(speed: float, delta: float) -> void:
	var faces := global_rotation.y
	var rate := 0.0 if is_nan(_faced) else clampf(wrapf(faces - _faced, -PI, PI) / delta, -5.0, 5.0)
	_faced = faces
	_push = clampf(_push * exp(-delta * 5.0) + (_went - speed) * 0.075, -0.13, 0.11)
	_went = speed
	var to := Vector2(_push, clampf(rate * speed * 0.030, -0.13, 0.13))
	lean = lean.move_toward(to, delta * 0.9)
	if to.length() < 0.004 and lean.length() < 0.004:
		lean = Vector2.ZERO
	twist = move_toward(twist, clampf(rate * 0.15, -0.45, 0.45), delta * 2.2)


## Posed for this picture already (you take several steps in one), or out of it: the time goes
## by all the same, and the first pose after it is the one there would be. Not with something
## in the hands: a gun is fired from where the hand is.
func _may_wait() -> bool:
	return _posed_in == Engine.get_process_frames() or (not carrying and not _acts and Screen.misses(self))


## Tips the body over about its feet by `lean`. (Not while it is still getting up.)
func _lean_over() -> void:
	if (_blend < 1.0 and not _eases) or (lean == Vector2.ZERO and not _leant):
		return
	_leant = lean != Vector2.ZERO
	var over := Basis.from_euler(Vector3(lean.x, 0.0, lean.y))
	_pelvis.rotation = Vector3(lean.x, 0.0, lean.y)
	_pelvis.position = over * Vector3(0.0, Body.HIP_HEIGHT * _size, 0.0)


## Where a foot is (its ankle; toes to -Z, the sole `Body.ANKLE` below), seen from this
## node: 0 the left, 1 the right.
func foot(which: int) -> Transform3D:
	return _pelvis.transform * _pelvis.get_bone_global_pose(Body.FOOT_L + which)


# --- Off their feet --------------------------------------------------------------------------

## Nothing holds them up from here on: going at `going` (m/s), they fall out of the pose they are in
## and come to lie on what is there (core/limp.gd). `how`: one of Limp.HOW. `lands_in`: when whoever
## has this body is down (s; 0: it goes where they go, see `lead`). `yours`: it is you. False: too
## far off, or too many are falling as it is, and the pose alone has to show it.
func fall(going: Vector3, how: StringName, lands_in := 0.0, yours := false) -> bool:
	if _pelvis == null or not is_inside_tree():
		return false
	var eye := _eye()
	if _limp or not Limp.room_for(get_global_position(), eye, yours):
		return _limp != null
	_falls += 1
	_let_go()
	_eases = false
	_clip = null
	_stop_talking()
	_limp = Limp.new()
	_limp.begin(_pelvis, _size, going, how, fposmod(_own(41, 1000) / 1000.0 + _falls * 0.382, 1.0), eye, yours, lands_in)
	_loose = true
	_led = going
	_blend = 1.0
	_risen = 1.0
	_jolt = 0.0
	_punch = 0.0
	_watched = null
	_turned = Vector2.ZERO
	_leant = false
	lean = Vector2.ZERO
	twist = 0.0
	heading = 0.0
	_aside = 0.0
	set_process(true)
	return true


## How fast whoever is falling goes now (m/s).
func lead(going: Vector3) -> void:
	_led = going


func is_limp() -> bool:
	return _limp != null


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.get_global_position() if camera else get_global_position()


func _fall_on(delta: float) -> void:
	if _limp.rests:
		if _limp.holds():
			return
		_limp.wake()  # (what they lay on has driven off)
	_limp.go_on(delta, get_global_position(), _led, _eye())
	_limp.bend(_pelvis)
	if _skirt:
		var drawn_up := 0.0
		for i in 2:
			drawn_up += maxf(0.0, -(_pelvis.get_bone_pose_rotation(Body.THIGH_L + i) * Vector3.DOWN).z) * 0.5
		_lap_from = 1.0
		_lap_to = lerpf(1.0, 0.58, minf(1.0, drawn_up))
		for bone in range(Body.LAP_L, Body.ALL):
			_pelvis.set_bone_pose_scale(bone, Vector3(1.0, 1.0, _lap_to))
	if _limp.thud > 1.5:
		Audio.play_at("sounds/thud.wav", _pelvis.get_global_position(), clampf(-20.0 + _limp.thud * 1.6, -18.0, -8.0), 0.8 + 0.15 * fposmod(_falls * 0.382, 1.0))
	_limp.thud = 0.0
	if _limp.gives_way:
		_lie_as_posed()
	elif _limp.rests:
		_lead_after_the_body()
		if _limp.on_car == null:
			_limp = null


## No more of falling: as the pose has them, in a moment.
func _lie_as_posed() -> void:
	var lies := pose
	_limp = null
	pose = "stand"
	set_pose(lies)


## Whoever has this body now faces as "down" has it, the head behind them, however the body has come
## to lie: others go round it and kneel beside it by that.
func _lead_after_the_body() -> void:
	var along := _limp.lies_along()
	if comes_round and along != Vector3.ZERO:
		_turn_under(atan2(along.x, along.z))


## The owner turned, and the body left as it lies.
func _turn_under(yaw: float) -> void:
	var lies := _pelvis.global_transform
	if comes_round:
		get_parent_node_3d().rotation.y = yaw
		_look_that_way()
	else:
		rotation.y = yaw
	_pelvis.global_transform = lies


func _as_posed() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, _lie_to.x) * Basis.from_scale(Vector3.ONE * _size), Vector3(0.0, _lie_to.y, 0.0))


## Up off the ground in so long (s), from however they lie: off the back by sitting up, off the
## front on hands and knees, then a foot under them. They end up facing the way that brings them.
## Whatever pose comes after it goes on from there.
func rise(seconds: float) -> void:
	if _pelvis == null or pose in RISING or (Screen.sparing and not _loose):
		return  # (one that fell in one piece on a weak device gets up in one, once they stand)
	_limp = null
	var lies := _pelvis.global_transform.basis.orthonormalized()
	var on_back := lies.z.y < 0.0
	var faces := Vector3.UP.cross(lies.x) + (-lies.y if on_back else lies.y)
	faces.y = 0.0
	if faces.length() > 0.1:
		_turn_under(atan2(-faces.x, -faces.z))
	_loose = true
	set_pose(RISING[0] if on_back else RISING[1])
	_change = seconds * 0.6
	_lifted = 0.0
	_rises_in = seconds
	_risen = 0.0
	_rises_from = minf(_lowest(), 0.0)


func _rise_on(delta: float) -> void:
	_risen = minf(1.0, _risen + delta / _rises_in)
	if not pose in RISING:
		_risen = 1.0  # (on into something else, from the next picture)
		return
	_stage_at(_risen)
	_blend = minf(1.0, _blend + delta / _change)
	_show()
	# (Between how they lay and how one sits up a hand or a knee would go through the ground.)
	_lifted = move_toward(_lifted, maxf(0.0, lerpf(_rises_from, 0.0, _risen) - _lowest()), LIFTS * delta)
	_pelvis.position.y += _lifted


## How high the lowest of the hands, knees and feet is over the ground they stand on (m), less how
## thick it is.
func _lowest() -> float:
	var least := INF
	for i in 2:
		least = minf(least, (_pelvis.transform * _pelvis.get_bone_global_pose(Body.SHIN_L + i).origin).y - 0.05)
		least = minf(least, (_pelvis.transform * _pelvis.get_bone_global_pose(Body.FOOT_L + i).origin).y - Body.ANKLE + 0.02)
		least = minf(least, (_pelvis.transform * (_pelvis.get_bone_global_pose(Body.FORE_L + i) * Vector3(0.0, -0.34, 0.0))).y - 0.02)
	return least


## Hit, and on their feet: the back gives the way of the blow, `way`, the shoulder on that side goes
## with it (`side`: -1 the left, 1 the right) and the head comes after. `hard`: 0 to 1.
func jolt(way: Vector3, hard: float, side: float) -> void:
	if _pelvis == null or _limp or _loose or not is_inside_tree():
		return
	var to := global_basis.orthonormalized().inverse() * way
	to = Vector3(to.x, 0.0, to.z).normalized()
	if to == Vector3.ZERO:
		return
	var bend := Quaternion(Vector3.UP.cross(to), float(GIVES["bend"]) * hard)
	var turn := Quaternion(Vector3.UP, -signf(side) * to.z * float(GIVES["turn"]) * hard)
	var arm := float(GIVES["arm"]) * hard
	_give_way(JOLTS, false, [turn * bend, Quaternion(Vector3.UP.cross(to), float(GIVES["nod"]) * hard),
		Quaternion.from_euler(Vector3(-to.z * arm, 0.0, -arm * (1.0 if side < 0.0 else 0.4))),
		Quaternion.from_euler(Vector3(-to.z * arm, 0.0, arm * (1.0 if side > 0.0 else 0.4)))])


## Come down on their feet hard (0 to 1): the knees give, and take them up again.
func buckle(hard: float) -> void:
	if _pelvis == null or _limp or _loose or not _on_foot:
		return
	var back := float(BUCKLES["back"]) * hard
	var to: Array[Quaternion] = [Quaternion(Vector3.RIGHT, -back), Quaternion(Vector3.RIGHT, back * 0.6)]
	to.resize(8)
	for i in 2:
		# (Both hips come as far down, whichever leg they stood on; and each leg folds the way its own
		# knee points, or the feet would slide apart.)
		var hangs := _pelvis.get_bone_pose_rotation(Body.THIGH_L + i)
		var bent := _pelvis.get_bone_pose_rotation(Body.SHIN_L + i).get_angle()
		var bends := 2.0 * acos(clampf(cos(bent * 0.5) - float(BUCKLES["sinks"]) * hard, 0.3, 1.0)) - bent
		to[2 + i] = hangs * Quaternion(Vector3.RIGHT, bends * 0.5) * hangs.inverse()
		to[4 + i] = Quaternion(Vector3.RIGHT, -bends)
		to[6 + i] = Quaternion(Vector3.RIGHT, bends * 0.5)
	to.append(Quaternion.from_euler(Vector3(back, 0.0, -back)))
	to.append(Quaternion.from_euler(Vector3(back, 0.0, back)))
	_give_way(BUCKLED, true, to)


func _give_way(bones: Array, sinks: bool, to: Array[Quaternion]) -> void:
	if _jolt > 0.0:
		_jolt = 0.0001
		_jolt_on(1.0)  # (the one before is over)
	_jolt_to = to
	_jolts = bones
	_sinks = sinks
	if sinks:
		_let_go()
	_jolt_was.clear()
	for bone: int in _jolts:
		_jolt_was.append(_pelvis.get_bone_pose_rotation(bone))
	_jolt_is = _jolt_was.duplicate()
	_hips_was = _pelvis.get_bone_pose_position(Body.HIPS)
	_hips_is = _hips_was
	_jolt = JOLTED
	set_process(true)


## On top of whatever moves them meanwhile (as `_turn_head` does; whoever looks at someone has their
## head for that).
func _jolt_on(delta: float) -> void:
	_jolt = maxf(0.0, _jolt - delta)
	var gone := 1.0 - _jolt / JOLTED
	var share := smoothstep(0.0, LANDS, gone) * (1.0 - smoothstep(LANDS, 1.0, gone))
	for k in _jolts.size():
		var bone: int = _jolts[k]
		if bone == Body.HEAD and (_watched or _turned != Vector2.ZERO):
			continue
		var now := _pelvis.get_bone_pose_rotation(bone)
		if not now.is_equal_approx(_jolt_is[k]):
			_jolt_was[k] = now
		_jolt_is[k] = Quaternion.IDENTITY.slerp(_jolt_to[k], share) * _jolt_was[k]
		_pelvis.set_bone_pose_rotation(bone, _jolt_is[k])
	if _sinks:
		var hips := _pelvis.get_bone_pose_position(Body.HIPS)
		if not hips.is_equal_approx(_hips_is):
			_hips_was = hips
		_hips_is = _hips_was + Vector3.DOWN * maxf(0.0, minf(_shorter(0), _shorter(1)))
		_pelvis.set_bone_pose_position(Body.HIPS, _hips_is)


## How much nearer a foot is to its hip than it was before the knees gave (m, upwards).
func _shorter(i: int) -> float:
	var shin := _pelvis.get_bone_rest(Body.SHIN_L + i).origin
	var foot := _pelvis.get_bone_rest(Body.FOOT_L + i).origin
	return (_jolt_is[2 + i] * (shin + _jolt_is[4 + i] * foot) - _jolt_was[2 + i] * (shin + _jolt_was[4 + i] * foot)).y


## In the air after a blow, pose "thrown", for whom nothing better is worked out (`fall`): `share`
## goes from 0 (still upright) to 1 (lying along the ground, as "prone" or "down" will have it when
## they land). Face down when thrown the way they face, on the back otherwise.
func tumble(share: float, face_down: bool) -> void:
	if pose != "thrown" or _pelvis == null or _limp or _loose:
		return
	_lie(deg_to_rad(-90.0 if face_down else 90.0) * share, lerpf(Body.HIP_HEIGHT * _size, LOW["down"], share))


## Tips the body over, now and not over a moment.
func _lie(tip: float, height: float) -> void:
	_lie_to = Vector2(tip, height)
	_lie_from = _lie_to
	_pelvis.rotation.x = tip
	_pelvis.position.y = height


## In the water, pose "swim": the feet (this node's origin) hang `float_depth` under the
## surface. Standing still you tread water, upright with the shoulders out; moving, the
## body lies along the surface and crawls. Holding something, you stay upright and kick.
## speed in m/s. Call every frame instead of animate().
func swim(speed: float, delta: float, float_depth := 1.35) -> void:
	if pose != "swim" or _pelvis == null:
		return
	var crawl := speed > 0.3 and not carrying
	_stroke = move_toward(_stroke, 1.0 if crawl else 0.0, delta * 2.5)
	_idle = fposmod(_idle + delta * (2.5 + speed * 1.2) / TAU, 1.0)
	var turn := _idle * TAU
	# Lying down, head forward: the back is awash and the face clear of the water.
	_lie(deg_to_rad(-72.0) * _stroke, lerpf(Body.HIP_HEIGHT * _size, float_depth - 0.05, _stroke))
	_hips_to = Vector3.ZERO
	_to[Body.HIPS] = Quaternion.IDENTITY
	var roll := 0.3 * _stroke * sin(turn)
	_to[Body.SPINE] = Quaternion.from_euler(Vector3(0.1 * _stroke, roll, 0.0))
	_to[Body.HEAD] = Quaternion.from_euler(Vector3(0.7 * _stroke, -roll, 0.0))
	for i in 2:
		var beat := sin(turn * (2.0 if crawl else 1.0) + PI * i)
		_to[Body.THIGH_L + i] = Quaternion(Vector3.RIGHT, beat * 0.3 + 0.12 * (1.0 - _stroke))
		_to[Body.SHIN_L + i] = Quaternion(Vector3.RIGHT, -maxf(0.0, beat) * 0.5 - 0.3 * (1.0 - _stroke))
		_to[Body.FOOT_L + i] = Quaternion(Vector3.RIGHT, -0.9 * _stroke - 0.3)
		var out := -1.0 if i == 0 else 1.0
		# Treading: arms out to the sides, sculling. Crawling: each arm in turn goes up
		# over the back, elbow high, forward, and pulls down through the water.
		var tread := Quaternion.from_euler(Vector3(deg_to_rad(25) + sin(turn + PI * i) * 0.3, 0, out * deg_to_rad(55)))
		var over := Quaternion.from_euler(Vector3(-(turn + PI * i), 0, out * 0.15))
		_to[Body.ARM_L + i] = tread.slerp(over, _stroke)
		_to[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, lerpf(0.5, 0.2 + 1.2 * maxf(0.0, sin(turn + PI * i)), _stroke))
	_hold()
	_show()


## Under water, pose "swim": along `up` (radians, the way they are going, up is positive), the
## legs kicking and the arms reaching ahead and drawing back; still, they hang in the water
## and scull. speed in m/s. Call every frame instead of animate().
func swim_under(speed: float, delta: float, up: float) -> void:
	if pose != "swim" or _pelvis == null:
		return
	_stroke = move_toward(_stroke, 1.0 if speed > 0.3 else 0.0, delta * 2.5)
	_idle = fposmod(_idle + delta * (1.6 + speed * 1.1) / TAU, 1.0)
	var turn := _idle * TAU
	_lie(lerpf(deg_to_rad(-14.0), deg_to_rad(-88.0) + up, _stroke), 0.95)
	_hips_to = Vector3.ZERO
	_to[Body.HIPS] = Quaternion.IDENTITY
	_to[Body.SPINE] = Quaternion.from_euler(Vector3(0.06 * sin(turn), 0.0, 0.0))
	_to[Body.HEAD] = Quaternion.from_euler(Vector3(lerpf(0.1, 0.75, _stroke), 0.0, 0.0))
	# A stroke: out from ahead of the head (0), round and down to the hips, and up again
	# close under the chest.
	var draw := smoothstep(0.0, 0.55, _idle) - smoothstep(0.62, 1.0, _idle)
	var wide := sin(PI * clampf(_idle / 0.55, 0.0, 1.0))
	for i in 2:
		var out := -1.0 if i == 0 else 1.0
		var beat := sin(turn * 3.0 + PI * i)
		_to[Body.THIGH_L + i] = Quaternion(Vector3.RIGHT, beat * 0.24 + 0.25 * (1.0 - _stroke))
		_to[Body.SHIN_L + i] = Quaternion(Vector3.RIGHT, -0.22 - maxf(0.0, beat) * 0.35 - 0.35 * (1.0 - _stroke))
		_to[Body.FOOT_L + i] = Quaternion(Vector3.RIGHT, -0.95)
		var scull := Quaternion.from_euler(Vector3(deg_to_rad(35.0) + sin(turn + PI * i) * 0.35, 0.0, out * deg_to_rad(52.0)))
		var pull := Quaternion.from_euler(Vector3(lerpf(deg_to_rad(168.0), deg_to_rad(18.0), draw), 0.0, out * (0.08 + wide * 0.75)))
		_to[Body.ARM_L + i] = scull.slerp(pull, _stroke)
		_to[Body.FORE_L + i] = Quaternion(Vector3.RIGHT, lerpf(0.6, 0.12 + 1.3 * maxf(0.0, sin(TAU * (_idle - 0.55))), _stroke))
	_hold()
	_show()
