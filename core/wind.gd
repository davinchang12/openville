extends RefCounted
## The wind: one way and one strength for everything that asks. Weather (core/weather.gd) says
## each frame how it blows; palms, flags, leaves and rain are moved by it on the graphics card
## (wind.gdshaderinc has the same two values), sails, waves, light planes, parachutes, golf
## balls and an animal's nose ask here.

const Swell := preload("res://core/swell.gd")

## The pattern of its gusts repeats after so many metres each way (as in wind.gdshaderinc).
const ROUND := 240.0
## How fast the air goes in a storm, a wind of 1 (m/s).
const STORM := 14.0
## What hangs in the air is thrown about, and carried off, from this wind on.
const ROUGH_FROM := 0.4

## Where it blows to, as long as it is hard: 0.3 a breeze, 0.6 fresh, 1 a storm.
static var now := Vector3(-0.27, 0.0, -0.13)
## How far the air has gone (m, within ROUND): the gusts go with it.
static var went := Vector2.ZERO


## The way it blows at an hour (counted from the first day): off the open sea, as the longest
## waves run, a little more from one side or from the other as the days go by.
static func way(hours: float) -> Vector3:
	var turn := deg_to_rad(Swell.WAVES[0][0]) + 0.3 * sin(hours * 0.071 + 1.0) + 0.15 * sin(hours * 0.19 + 4.0) + 0.08 * sin(hours * 0.61)
	return Vector3(cos(turn), 0.0, sin(turn))


static func hard() -> float:
	return now.length()


## How rough the air is for something light in it: 0 on a fair day, 1 in a storm.
static func rough() -> float:
	return clampf((hard() - ROUGH_FROM) * 1.8, 0.0, 1.8)


## What hangs in the air is carried along so fast (m/s): nothing on a fair day.
static func carries() -> Vector3:
	return now * rough() * 5.0


static func blow(to: Vector3, delta: float) -> void:
	now = to
	went += Vector2(to.x, to.z) * STORM * delta
	went = Vector2(fposmod(went.x, ROUND), fposmod(went.y, ROUND))
	RenderingServer.global_shader_parameter_set("wind_now", Vector4(now.x, now.z, went.x, went.y))
