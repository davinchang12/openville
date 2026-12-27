# Races, medals, pastimes and things to find

Five kinds of JSON file, all in `content/regions/<region>/`. Copy the nearest file and
change it: there is no code to write, and whatever you add is counted in the list of
everything there is to do (`core/completion.gd`) from that day on.

`python3 tools/validate_content.py` knows every field on this page. `tests/parts/games.gd`
and `tests/parts/pastimes.gd` then lay out every course, race its rivals round it, and look
for every place: one that is not there fails by name.

## Places

By name, never by coordinates, so that they stay right when the city changes. Whatever a
mission can name (`docs/missions.md`) works here, and so do the parts of the land in
`core/town_places.gd`:

| Place | Is |
|---|---|
| `{"node": [i, j]}` | where two lines of the city's plan cross |
| `{"block": [i, j]}`, `{"kerb": [i, j], "side": 0-3, "along": 0-1}` | the middle of a block; its pavement on that side |
| `{"shore": [i, j], "along": 0-1}` | on a promenade, facing the water |
| `{"gate": n}` | where a road leaves the city |
| `{"round": "Ashby", "angle": 40, "out": 60}` | so many metres outside a village, on that side |
| `{"coast": 140, "inland": 4}` | where the island ends in that direction, so far back from the water |
| `{"yard": "range"}` | one of the region's yards |

Add `"offset": [right, up, out]` or `"turn"` (degrees) to any of them.

## `races/`

| Field | |
|---|---|
| `start`, `hours` | where and between which hours the others wait |
| `fee`, `prize` | what it costs to enter and what the winner gets; second and third get a part |
| `lends` | what you are given if you come without one |
| `laps`, `legs` | each leg says what it is done `by` (`car`, `motorbike`, `bicycle`, `boat`, `foot`, `swim`, `plane`, `helicopter`), which `way` it finds its line (`streets`, `country`, `water`, `straight`, `air`) and the places it goes `through`. A triathlon is three legs |
| `rivals` | one to five. `nerve` (0.5 to 1) is how close to the limit they drive and how seldom they get a bend wrong. Far ahead of you at the wheel they ease off a little (`EASES` in `core/race_hand.gd`) |
| `police` | true: a patrol that sees it minds, and some of the traffic is still out; what strays onto the course is waved through the lights and taken off it out of sight. Without it the course is closed: no traffic comes onto the streets while it lasts |

Over the country the line goes round towns, yards, stunt ramps and railway bridges, and nothing
solid stands within seven metres of it: rails, poles and boards beside the roads it crosses
leave a gap (`keep_off` in `core/roadside.gd`). `tests/parts/games.gd` looks along all of it.

The gates are set along the line by the game. Where the first and the last place are the
same, it is a circuit.

A race in the air has one leg, `"way": "air"`, and works a little differently. The line is one
long bend from place to place and there is a ring at each place but the first, so the places are
the course: `"offset": [right, up, out]` says how high (12 m or more). Leave 100 m and more between
two of them and bends that a plane can fly (70 m across at least, a helicopter 35), and 280 m to
the first ring, because everyone is already flying when it begins. Nobody turns back for a ring:
each one missed is five seconds to wait at the end, for the others too. `tests/parts/air_races.gd`
fails where a wall, a roof or a bridge stands within 8 m of the line.

## `range/`

One course per weapon class: the `weapon` on the bench of its `lane`, how many `plates`
come up, how `far` off at first and at last, how long each `stays`, and what `kinds` they
are (`pop`, `move`, `swing`). A plate is worth 4, 7 or 10; `medals` are in points. Each
medal makes rounds of that class cheaper.

## `pastimes/`

`rules` is one of `darts`, `hoops`, `arms`, `fishing`, `golf`: each is a script,
`core/pastime_<rules>.gd`, and a new one is a new script on `core/pastime.gd`. The file
says where, when, for which `stakes`, and against whom (`rival.skill`, 0 to 1). Fishing
lists its `fish`: how `often` they bite and at which `hours`, their `kilos`, how hard they
`fight` and what a kilo is `worth`.

## `finds/`

At least five `places`. `take` is `pick` (walk up to it; it has a `model`) or `photo` (the
phone's camera; the game paints it). `each` is paid for every one, `reward` for the last.
`notes` are read out one by one, in the order they are found.

## `jumps/`

A ramp: `size` is how wide, long and high, `needs` how many metres count as made. Leave
flat ground beyond it; the game keeps trees and bushes off the run-up and the landing.

## Rewards

`{"money": 500, "skill": {"driving": 80}, "vehicle": "base.muscle", "paint": "red"}`: any of
them. What the way to 100 % is worth is in `region.json`, under `completion`.

## Something new to finish

Any system (`core/systems.gd`) with a `tally()` has a line in the list. Look at the one in
`core/finds.gd`: what it is called, how many are done, of how many, and what that weighs.
