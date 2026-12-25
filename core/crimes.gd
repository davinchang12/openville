extends RefCounted
## What is a crime, and who minds: one line each.
##   heat      what it adds to the wanted level once the police know (core/wanted.gd)
##   reported  from how far off a bystander who sees it is alarmed: they get clear and
##             phone it in (m). 0: only an officer who sees it minds.
##   heard     from how far off an officer hears it without seeing it (m)
##   words     what a caller says of it and what the radio makes of it ("call_...",
##             which only what is reported needs, and "radio_..." in content/ui/strings.json)
## An officer who sees any of them (Wanted.sees) knows at once.

const TABLE := {
	"assault": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "assault"},
	"assault_cop": {"heat": 2.0, "reported": 20.0, "heard": 0.0, "words": "assault"},
	"carjack": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "car_theft"},
	"carjack_cop": {"heat": 3.0, "reported": 20.0, "heard": 0.0, "words": "car_theft"},
	"car_theft": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "car_theft"},
	"run_over": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "run_over"},
	"run_over_cop": {"heat": 3.0, "reported": 20.0, "heard": 0.0, "words": "run_over"},
	"hit_and_run": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "hit_and_run"},
	# What was somebody's in the street, and is yours now (core/random_events.gd).
	"theft": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "theft"},
	"break_in": {"heat": 1.0, "reported": 20.0, "heard": 0.0, "words": "break_in"},
	"car_alarm": {"heat": 1.0, "reported": 20.0, "heard": 50.0, "words": "break_in"},
	"house_alarm": {"heat": 1.0, "reported": 20.0, "heard": 50.0, "words": "break_in"},
	"robbery": {"heat": 3.0, "reported": 20.0, "heard": 0.0, "words": "robbery"},
	"bank_robbery": {"heat": 10.0, "reported": 20.0, "heard": 60.0, "words": "bank"},
	"damage": {"heat": 0.6, "reported": 20.0, "heard": 0.0, "words": "damage"},
	# Weapons (core/gunplay.gd, core/shots.gd): one held up, a shot fired, someone hit, and
	# someone who does not get up from it.
	"brandish": {"heat": 0.6, "reported": 15.0, "heard": 0.0, "words": "brandish"},
	"gunfire": {"heat": 1.0, "reported": 30.0, "heard": 60.0, "words": "gunfire"},
	# (With something on the muzzle: only from close by.)
	"muffled": {"heat": 1.0, "reported": 10.0, "heard": 10.0, "words": "gunfire"},
	"shooting": {"heat": 2.0, "reported": 30.0, "heard": 0.0, "words": "shooting"},
	"shooting_cop": {"heat": 4.0, "reported": 30.0, "heard": 0.0, "words": "shooting"},
	"killing": {"heat": 3.0, "reported": 30.0, "heard": 0.0, "words": "killing"},
	"killing_cop": {"heat": 6.0, "reported": 30.0, "heard": 0.0, "words": "killing"},
	"explosion": {"heat": 2.0, "reported": 40.0, "heard": 90.0, "words": "explosion"},
	# A protected animal, one out of season, or any at all without a licence (core/hunting.gd).
	"poaching": {"heat": 1.0, "reported": 45.0, "heard": 0.0, "words": "poaching"},
	"speeding": {"heat": 0.6, "reported": 0.0, "heard": 0.0, "words": "driving"},
	"stolen_car": {"heat": 1.0, "reported": 0.0, "heard": 0.0, "words": "stolen_car"},
	# Where you may not be (core/zones.gd): a yard, and a base.
	"trespass": {"heat": 3.0, "reported": 0.0, "heard": 0.0, "words": "trespass"},
	"trespass_base": {"heat": 6.0, "reported": 0.0, "heard": 0.0, "words": "trespass_base"},
	# Taking part in a race through the streets (core/races.gd): now and then for as long as it goes.
	"street_race": {"heat": 0.8, "reported": 22.0, "heard": 45.0, "words": "street_race"},
	# Aboard a train without a ticket or the money for the fine (core/transit.gd).
	"fare_dodging": {"heat": 1.0, "reported": 0.0, "heard": 0.0, "words": "fare_dodging"},
	"red_light": {"heat": 0.6, "reported": 0.0, "heard": 0.0, "words": "driving"},
}
## Driving into a car, a bin or a sign this fast (m/s) is damage; slower, it is a bump.
const RAM_FROM := 6.0
