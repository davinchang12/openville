extends RefCounted
## Being hit: one rule for how much a blow hurts, whoever takes it.
##
## A blow is a closing speed (m/s): how fast a body and what it met came together. A fall
## is the speed you land at; a car that runs into someone is the car's speed toward them;
## a rider thrown off is the speed the scooter hit at. Harm and the throw derive from it.
##
## Anyone something moving can run into answers one call:
##     struck(velocity: Vector3, by: Node)
## `velocity` is that of what hit them, relative to them (m/s); `by` is who is to blame
## (the driver) or null. A pedestrian or an officer is hurt and thrown (state "thrown"
## while in the air and lying where they land, then up again or "down"); the player is
## hurt and tumbles. The player also answers `throw(velocity)`: leave whatever you ride
## and fly with this velocity, with no harm of its own.

## Landing on your feet. Gravity here is 20 m/s², so a drop of h meters lands at
## sqrt(40 h): 3 m is 11 m/s and free, 6 m is 15.5 m/s and 40 health, 12 m is 21.9 m/s
## and 98.
const LANDING_FREE := 11.0
const LANDING_HARM := 9.0  # health per m/s above that

## Hit by something, or hitting something with no shell around you. Health per m/s is
## what a vehicle loses in a crash (`Vehicle.CRASH_DAMAGE`): at 8 m/s (29 km/h) 25,
## at 14 m/s (50 km/h) 55, at 23 m/s a pedestrian's whole 100.
const HIT_FREE := 3.0
const HIT_HARM := 5.0

## A blow that hurts also takes you off your feet. Something heavy that runs into a body
## sends it on a little faster than itself (between carried along, 1.0, and bounced off,
## 2.0): the body lands ahead of the car. At 0.7, as first written, the car drove on
## through the body in the air.
const TOSS_SHARE := 1.1  # of the blow's speed along the ground that the body leaves with
const TOSS_LIFT := 0.3   # of it that goes upward
const TOSS_LIFT_MOST := 6.0  # m/s: 0.9 m into the air, however hard the blow
## Thrown off what you ride you keep most of the speed you had, and no more.
const PITCH_SHARE := 0.8


static func landing(speed: float) -> float:
	return maxf(0.0, speed - LANDING_FREE) * LANDING_HARM


static func hit(speed: float) -> float:
	return maxf(0.0, speed - HIT_FREE) * HIT_HARM


## The velocity a body leaves with when something moving at `velocity` runs into it.
static func toss(velocity: Vector3) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var out := flat * TOSS_SHARE
	out.y = minf(flat.length() * TOSS_LIFT, TOSS_LIFT_MOST)
	return out


## The velocity a rider leaves with when what they rode at `velocity` stops under them.
static func pitch(velocity: Vector3) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var out := flat * PITCH_SHARE
	out.y = minf(flat.length() * TOSS_LIFT, TOSS_LIFT_MOST)
	return out
