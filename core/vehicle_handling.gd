extends RefCounted
## Handling: which way a vehicle is really moving.
##
## The vehicle keeps `speed` along its nose, as it always has. Handling adds the other
## half of its motion, `slip`: how fast it is going sideways (m/s, + to its right). The
## two together are its velocity, and the angle between that and the nose is the slide.
##
## Each axle carries its share of the weight (`weight_front`, the rest on the rear) and has
## a grip (in g of that weight, on a dry road) that its tyres share between pushing the
## car along and holding it sideways (a friction circle):
##   front   how sharp the car can turn at speed. Asked for more, the nose runs wide
##           (understeer): the turn is what the front tyres can hold, not what you steer.
##   rear    whether the tail follows the nose. When the car turns, its momentum carries
##           on the old way; the rear tyres pull the motion round after the nose, up to
##           their grip. What they can't pull round is the slide.
## Past `peak_slip` the rear tyres are sliding, and a sliding tyre grips less (`slide_grip`
## of its peak): a slide, once started, holds until you catch it, by steering into it or
## easing off. While the rear slides the car pivots on its front wheels, turning as far as
## you steer: the back steps out.
##
## What the rear tyres have left for holding on shrinks when they are also pushing (drive
## at the rear, `drive_rear`), braking (the load goes to the front), or locked by the
## handbrake (`handbrake_grip` of their grip, and they drag). A wet road scales every
## grip by Weather.grip(), but not the engine: the same push takes more of what is left.
## Pushing or braking never takes more than ASSIST of an axle's grip (traction control and
## anti-lock brakes, as every car on the road has now): what is left keeps it steerable,
## and on a wet road the pull is what the driven tyres can give, not what the engine has.
## Grip is lateral only while the wheels touch the ground.
##
## A car does not turn the moment the wheel does: its weight has to be swung round. `yaw` is
## how fast it is turning, and goes after what the front tyres ask by `turn_in` (a kart's
## snaps, a bus's takes its time). A blow on a corner of it adds `spin`, which nobody
## steers, until the tyres have stopped it.
##
## STABILITY: off the throttle the tail never lets go on its own. Braking or lifting off
## moves the load forward, and the bare rule would spin a car on the brakes in every fast
## corner; stability control (on every new car) brakes single wheels to keep the rear
## holding what the front holds. A slide comes from the handbrake, or from power at
## driven rear wheels, and once started it is yours to catch.

const G := 9.8
## How much load moves from one axle to the other per g of braking or acceleration (the
## centre of mass's height over the wheelbase, for a car about 0.5 m over 2.5 m).
const TRANSFER := 0.2
## The share of braking done by the rear wheels.
const REAR_BRAKES := 0.3
## Below this a car turns the way it is steered at any grip (it is barely moving).
const CRAWL := 4.0
## The most of an axle's grip that pushing or braking may take (see above).
const ASSIST := 0.8
## The nose comes straight again this much faster than it turns in (the wheels centre
## themselves), and the tyres take this much off a spin (rad/s²).
const STRAIGHTENS := 1.6
const SPIN_STOPS := 6.0
## A burst tyre keeps this share of its grip: the rim on the road.
const BURST_GRIP := 0.4

## The data: what the vehicle's JSON says under "handling", with these defaults.
var grip_front := 1.4
var grip_rear := 1.4
var peak_slip := deg_to_rad(8.0)
var slide_grip := 0.7
var drive_rear := 0.0
var weight_front := 0.5
var handbrake_grip := 0.25
var turn_in := 16.0
## How much the body leans on its springs: 1 a family car, 0.4 a sports car, 1.6 a van.
var soft := 1.0

## The state.
var slip := 0.0
## What the front tyres held sideways this step (m/s²; 0 while the rear slides).
var _front_hold := 0.0
## The rear tyres are past their peak (sliding): the car pivots on its front wheels.
var sliding := false
## The handbrake is pulled (by the driver, each step).
var handbrake := false
## How fast it turns (rad/s, + to the left): what it is steered to, and what a blow left it.
var yaw := 0.0
var spin := 0.0
## The share of each axle's grip its tyres still have (see `burst`).
var front_tyres := 1.0
var rear_tyres := 1.0


func setup(def: Dictionary) -> void:
	var data: Dictionary = def.get("handling", {})
	grip_front = float(data.get("grip_front", grip_front))
	grip_rear = float(data.get("grip_rear", grip_rear))
	peak_slip = deg_to_rad(float(data.get("peak_slip", rad_to_deg(peak_slip))))
	slide_grip = float(data.get("slide_grip", slide_grip))
	drive_rear = float(data.get("drive_rear", drive_rear))
	weight_front = clampf(float(data.get("weight_front", weight_front)), 0.2, 0.8)
	handbrake_grip = float(data.get("handbrake_grip", handbrake_grip))
	turn_in = float(data.get("turn_in", turn_in))
	soft = float(data.get("soft", soft))


## How many tyres of each axle are burst, of how many it has.
func burst(front: int, front_of: int, rear: int, rear_of: int) -> void:
	front_tyres = 1.0 - (1.0 - BURST_GRIP) * front / maxf(front_of, 1.0)
	rear_tyres = 1.0 - (1.0 - BURST_GRIP) * rear / maxf(rear_of, 1.0)


## The slide: the angle between where the nose points and where the car goes (radians).
func angle(speed: float) -> float:
	if absf(slip) < 0.01:
		return 0.0
	return atan2(absf(slip), absf(speed))


## What an axle can still hold sideways (m/s²), with `along` m/s² of the car's own
## acceleration on it (drive or braking, its own share of it over its share of the
## weight) and `load` its load against standing still (1: as at rest).
static func _sideways(grip: float, load: float, along: float) -> float:
	var whole := grip * G * maxf(load, 0.0)
	var used := minf(absf(along), whole * ASSIST)
	return sqrt(whole * whole - used * used)


## The front axle's load against standing still, at `pull` m/s² (braking loads it).
func _front_load(pull: float) -> float:
	return 1.0 - TRANSFER * pull / (G * weight_front)


func _rear_load(pull: float) -> float:
	return 1.0 + TRANSFER * pull / (G * (1.0 - weight_front))


## The most the driven wheels can speed the car up by (m/s²) on a road of `road` grip,
## when the engine would give `engine`.
func most_pull(engine: float, road: float) -> float:
	var most := engine
	if drive_rear > 0.0:
		most = minf(most, ASSIST * grip_rear * rear_tyres * G * road * _rear_load(engine) * (1.0 - weight_front) / drive_rear)
	if drive_rear < 1.0:
		most = minf(most, ASSIST * grip_front * front_tyres * G * road * maxf(_front_load(engine), 0.0) * weight_front / (1.0 - drive_rear))
	return maxf(most, 0.0)  # (an engine strong enough to lift the front wheels pulls nothing, never backwards)


## The yaw rate the car gets (rad/s, + to the left) when the steering asks for `asked`,
## at `speed`, on a road of `road` grip, with `pull` m/s² of acceleration this step
## (+ speeding up, - slowing down). The front axle decides it; a sliding rear lets the
## nose go.
func yaw_rate(asked: float, speed: float, road: float, pull: float) -> float:
	var moving := absf(speed)
	_front_hold = 0.0
	if sliding or moving < CRAWL:
		return asked
	var share := (1.0 - drive_rear) if pull > 0.0 else (1.0 - REAR_BRAKES)
	_front_hold = _sideways(grip_front * front_tyres * road, _front_load(pull), pull * share / weight_front)
	var most := _front_hold / moving
	return clampf(asked, -most, most)


## One step of the turning, after what the front asks for (`yaw_rate`). Returns how fast it
## turns now, a blow's spin included. In the air it goes on turning as it was.
func swing(asked: float, speed: float, on_ground: bool, delta: float) -> float:
	if on_ground:
		var rate := turn_in * (STRAIGHTENS if absf(asked) < absf(yaw) or asked * yaw < 0.0 else 1.0)
		yaw = asked if absf(speed) < CRAWL else move_toward(yaw, asked, rate * delta)
		spin = move_toward(spin, 0.0, SPIN_STOPS * delta)
	return yaw + spin


## One step of the motion sideways. The car turned by `yaw_rate` × delta: its momentum
## did not, so part of `speed` now points sideways. The rear tyres pull it round, up to
## what they can hold. Returns the new speed along the nose.
func step(speed: float, yaw_rate: float, road: float, pull: float, on_ground: bool, delta: float) -> float:
	var turn := yaw_rate * delta
	var c := cos(turn)
	var s := sin(turn)
	var along := speed * c - slip * s
	var aside := slip * c + speed * s
	if not on_ground:
		slip = aside
		return along
	var share := drive_rear if pull > 0.0 else REAR_BRAKES
	var hold := _sideways(grip_rear * rear_tyres * road, _rear_load(pull), pull * share / (1.0 - weight_front))
	if handbrake:
		hold = grip_rear * rear_tyres * road * G * handbrake_grip
	elif sliding:
		hold *= slide_grip
	if not handbrake and pull <= 0.0:
		hold = maxf(hold, _front_hold)  # (stability control: see STABILITY above)
	var pulled := hold * delta
	if absf(aside) <= pulled and not handbrake:
		# The tyres hold. Gripping in a curve, the motion turns with the nose and keeps its
		# pace (a pull across the way you go does no work, as with a ball on a string).
		# Ending a slide, the speed it had sideways is gone.
		var gripping := slip == 0.0
		slip = 0.0
		sliding = false
		return signf(along) * sqrt(along * along + aside * aside) if gripping else along
	# They slide: what they take off sideways is lost, as sliding rubber loses it.
	slip = move_toward(aside, 0.0, pulled)
	sliding = atan2(absf(slip), maxf(absf(along), 0.1)) > peak_slip
	return along


## Locked rear wheels drag the car down (m/s²): the weight on them, sliding.
func handbrake_drag(road: float) -> float:
	return grip_rear * road * G * slide_grip * (1.0 - weight_front)


## Forget any slide: the vehicle was put somewhere by hand, or stopped dead.
func reset(turned := true) -> void:
	slip = 0.0
	sliding = false
	_front_hold = 0.0
	if turned:
		yaw = 0.0
	spin = 0.0
