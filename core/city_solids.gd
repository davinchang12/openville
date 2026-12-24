extends RefCounted
## What you can bump into on one block of a streamed city (the ground itself is
## core/city_stream.gd's), a house at a time: step() until it says it is done. What it looks
## like is core/city_block.gd's, which has the same houses built by the same hands.

const CityLots := preload("res://core/city_lots.gd")
const CityBlock := preload("res://core/city_block.gd")
const StreetKit := preload("res://core/street_kit.gd")
const Pieces := preload("res://core/city_pieces.gd")

## Posts in one step.
const FEW := 6

var block: Dictionary
## What has been made so far: in the world once it is done.
var body := StaticBody3D.new()

var _kit: StreetKit
var _lots: Array
var _pieces: Array
var _posts: Array[Array] = []  # [where it stands, how thick and how tall]


func _init(lots: CityLots, p_block: Dictionary, ground_at: Callable) -> void:
	block = p_block
	body.name = "Solids"
	_kit = CityBlock.kit_for(lots, block, null, body, null, ground_at)
	_kit.with_looks = false
	_lots = block["lots"].duplicate()
	_pieces = block["pieces"].duplicate()
	for one: Array in block["trees"]:
		_posts.append([StreetKit.at(one[0]), Vector3(0.4, 3.0, 0.4)])
	for one: Array in block["lamps"]:
		_posts.append([StreetKit.at(one[0]), Vector3(0.3, 6.4, 0.3)])
	for one: Transform3D in CityBlock.signals(lots.plan, block["at"]).values():
		_posts.append([one, Vector3(0.2, 3.2, 0.2)])
	for strip: Array in CityBlock.medians(lots.plan, block["at"]):
		var count := CityBlock.palms(strip)
		for n in count:
			_posts.append([StreetKit.at(strip[0].lerp(strip[1], (n + 0.5) / count) + Vector3(0, 0.1, 0)), Vector3(0.4, 3.0, 0.4)])


## The next bit of it. True once there is no more.
func step() -> bool:
	if not _lots.is_empty():
		CityBlock.put_lot(_kit, _lots.pop_back())
	elif not _pieces.is_empty():
		Pieces.build(_kit, _pieces.pop_back())
	else:
		for k in mini(FEW, _posts.size()):
			var post: Array = _posts.pop_back()
			var size: Vector3 = post[1]
			_kit.push(post[0])
			_kit.solid(size, Vector3(0, size.y * 0.5, 0))
			_kit.pop()
	return _lots.is_empty() and _pieces.is_empty() and _posts.is_empty()
