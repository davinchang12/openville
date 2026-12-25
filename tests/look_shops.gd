extends RefCounted
## Pictures of the walk-in shops with a counter (the region's "city.shops"), for tests/look.gd:
## one of each kind from just inside its door, and a market as one comes by it.

## Picture -> [the shop, the hour, where the camera stands and looks at in the shop's own space].
const VIEWS := {
	"market": ["24H MARKET", 13.0, [1.5, 1.75, 0.6], [-0.6, 0.95, 4.6]],
	"market_dock": ["DOCKSIDE MARKET", 9.0, [1.5, 1.75, 0.6], [-0.6, 0.95, 4.6]],
	"deli": ["CORNER DELI", 13.0, [-1.4, 1.75, 0.6], [0.5, 1.0, 4.6]],
	"pizza": ["PIZZA SLICE", 20.0, [1.5, 1.75, 0.6], [-0.7, 0.95, 4.6]],
	"pharmacy": ["PHARMACY", 13.0, [1.5, 1.75, 0.6], [-0.6, 0.95, 4.6]],
	"thrift": ["THRIFT STORE", 13.0, [1.5, 1.75, 0.6], [-0.6, 0.95, 4.6]],
	"records": ["SECOND SPIN", 13.0, [-1.4, 1.75, 0.6], [0.5, 1.0, 4.6]],
	"motel": ["MOTEL", 22.0, [1.5, 1.75, 0.6], [-0.6, 0.95, 4.6]],
	"hotel": ["HOTEL LANTERN", 20.0, [-1.4, 1.75, 0.6], [0.5, 1.0, 4.6]],
	"guns": ["KILN YARD ARMS", 13.0, [1.5, 1.75, 0.6], [-0.6, 1.1, 4.6]],
	"guns_side": ["KILN YARD ARMS", 13.0, [-1.2, 1.75, 1.0], [2.4, 0.95, 3.4]],
	"front": ["24H MARKET", 13.0, [1.5, 1.7, -7.0], [0.0, 1.4, 1.0]],
	"front_night": ["24H MARKET", 21.5, [1.5, 1.7, -7.0], [0.0, 1.4, 1.0]],
}


func run(look: Node) -> void:
	var main: Node = look._main
	for kind: String in VIEWS:
		var view: Array = VIEWS[kind]
		var shot := "shop_" + kind
		var here: Array = main.shop_counters.filter(func(one: Dictionary) -> bool: return one["shop"] == view[0])
		if here.is_empty():
			look._not_drawn(shot, "no shop is called %s" % view[0])
			continue
		main.day_night.set_time(view[1])
		main.update_shops()
		var facade := front(here[0])
		main.player.global_position = facade * Vector3(0, 0.1, -9.0)
		await look._shot(shot, facade * _point(view[2]), facade * _point(view[3]), 72.0 if view[2][2] > 0.0 else 60.0)


## Where a shop's front is: its way out ends 0.4 m before the door (StreetKit.shop_way).
static func front(counter: Dictionary) -> Transform3D:
	var basis := Basis(Vector3.UP, float(counter["yaw"]))
	return Transform3D(basis, counter["way"][-1] + basis.z * 0.4)


func _point(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])
