extends RefCounted
## The swell: how high the sea stands at a spot, now. A few long waves run across each other,
## the longest from the open sea in the south-east, and their sum is what a hull, a buoy and a
## swimmer ride on. The picture of the sea is lifted by the same waves (swell.gdshaderinc is
## given this very table), so what you see under a boat is what moves it.
##
## The sea's level (core/water.gd `level`) stays what it is: how deep a thing is, whether it is
## wet, where a boat's body stands. The swell comes on top of that, for what is seen and felt.
## It dies out where the ground comes near, so a beach, a river and a swamp lie flat.

## Which way each runs (degrees, 0 = +X, 90 = +Z), from crest to crest (m), half its height in
## fair weather (m).
const WAVES := [[205.0, 27.0, 0.17], [168.0, 17.0, 0.105], [238.0, 11.0, 0.06], [125.0, 7.0, 0.03]]
const G := 9.81
## All of them are back where they began after this long (s), so the clock may start again.
const ROUND := 240.0
## No swell at all in water this deep (m), and all of it from there on.
const SHOALS := Vector2(1.0, 9.0)
## How high the sea goes in times of the table: in a breeze, how much more for the wind over it,
## and at least and at most. It takes about so long to rise and to lie down again (s).
const FAIR := 0.8
const BREEZE := 0.3
const BY_WIND := 2.35
const LEAST := 0.45
const MOST := 3.2
const SLOW := 14.0

static var clock := 0.0
static var strength := FAIR
static var _table := PackedVector4Array()


## How high it goes under a wind as hard as that (core/wind.gd).
static func raised_by(wind: float) -> float:
	return clampf(FAIR + (wind - BREEZE) * BY_WIND, LEAST, MOST)


## Each wave as the shader has it: its way times its wave number (x, z), how fast it goes round
## (1/s), and its height.
static func table() -> PackedVector4Array:
	if _table.is_empty():
		for wave: Array in WAVES:
			var number: float = TAU / wave[1]
			var way := deg_to_rad(wave[0])
			# (As fast as water lets a wave this long run, to the nearest that fits the round.)
			var turns := roundf(sqrt(G * number) * ROUND / TAU)
			_table.append(Vector4(cos(way) * number, sin(way) * number, turns * TAU / ROUND, wave[2]))
	return _table


## What of the swell is left over this much water (0 to 1).
static func share(depth: float) -> float:
	return smoothstep(SHOALS.x, SHOALS.y, depth)


## How far over its level the sea stands at a spot over `depth` m of water, and how it leans
## there: x and z are the slope along each axis, y the height.
static func at(x: float, z: float, depth: float) -> Vector3:
	var much := strength * share(depth)
	var out := Vector3.ZERO
	if much <= 0.0:
		return out
	for wave in table():
		var phase := x * wave.x + z * wave.y - clock * wave.z
		out.y += sin(phase) * wave.w
		var lean := cos(phase) * wave.w
		out.x += lean * wave.x
		out.z += lean * wave.y
	return out * much


## As high as it can stand there.
static func most(depth: float) -> float:
	var sum := 0.0
	for wave: Array in WAVES:
		sum += wave[2]
	return sum * strength * share(depth)
