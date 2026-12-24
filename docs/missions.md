# Writing a mission

A mission is one JSON file: who gives it, who and what it brings into the world, and a
list of steps. There is no code to write. This page also covers the files a story needs
around it: people, businesses, companies and rooms.

Check your work with `python3 tools/validate_content.py`. It knows every field on this
page, and names the file, the step and the field that is wrong. `tests/parts/missions.gd`
then plays every mission to its end, fails it in every way its steps allow, and saves and
loads it at each checkpoint: a file that passes both can be finished.

Every name, place, person and plot must be your own invention (see "Prior art" in
`DESIGN.md`).

## The smallest one

`content/regions/bayport/missions/night_swim.json`:

```json
{
  "id": "bayport.night_swim",
  "title": {"en": "Night Swim", "id": "Renang Malam"},
  "giver": "bayport.ruben",
  "order": 60,
  "after": ["bayport.night_shift"],
  "pay": 120,
  "call": {"en": "I left my keys on the pier. Bring a towel.", "id": "Kunciku ketinggalan di dermaga. Bawa handuk."},
  "steps": [
    {"do": "talk", "checkpoint": true, "lines": [
      {"ruben": {"en": "End of the pier. Mind the gulls.", "id": "Ujung dermaga. Awas camar."}}]},
    {"do": "take", "thing": "keys", "at": {"pier": "end"},
     "model": {"parts": [{"type": "sphere", "size": [0.1, 0.03, 0.1], "color": "gold", "material": "metal"}]},
     "task": {"en": "Find the keys", "id": "Cari kuncinya"}}
  ],
  "license": "CC-BY-4.0", "author": "your-name"
}
```

Everything the player reads needs `en` and `id`.

## The file

| Field | What it is |
|---|---|
| `title`, `giver` | its name; whose work it is (an id in `people/`) |
| `order` | where it stands among the others, small first |
| `after`, `after_any` | missions that must all be done, or one of them |
| `if` | what must be so: `"name"`, `"!name"`, `"name=value"`, or a list of them |
| `starts` | `"giver"` (face to face, the default), `"board"` (at the plan board at home) or `"phone"` |
| `at`, `hours` | where the giver waits and when, if not as in their own file |
| `call` | what they write when it comes up |
| `pay` | dollars when it is done |
| `sets` | what is so from then on: `{"story_over": true}` |
| `skipped` | what is so if the player lets it go. Needed when a step has a choice |
| `repeat_days` | it comes round again after so many days |
| `extras` | goals for a medal: all of them gold, half silver, fewer bronze |
| `lead` | whose story it is, of those one can play (an id in `leads/`). Without it: the first one's |
| `both` | `true`: the other one has a part in the `cast`, and you may change over in the middle of it. No scenes in one of these |
| `crew` | facts that name people who take their `cut` of the loot |
| `cast`, `cars`, `scenes` | see below |

`extras` are `{"kind": "under", "seconds": 240}`, `{"kind": "unhurt"}`,
`{"kind": "whole_car"}` (no dents) and `{"kind": "unseen"}` (never wanted).

## Places

A place says what it is near, never its coordinates, so a mission still works after the
city has grown.

| Place | Where |
|---|---|
| `{"shop": "BAKERY"}` | the pavement in front of it. `"nth": 1` for the next of that name |
| `{"counter": "CORNER DELI"}` | inside a walk-in shop, where you stand to buy |
| `{"landmark": "hospital"}` | in front of it |
| `{"town": "Ashby"}` | at a door in that town. `"nth"` for another one |
| `{"pier": "start"}`, `{"pier": "end"}` | the pier |
| `{"home": "front"}`, `"garage"`, `"room"` | the player's home |
| `{"hall": "bank", "spot": "counter"}` | a place in a furnished room |
| `{"who": "teo"}`, `{"car": "van"}` | wherever they are now |

With any of them: `"offset": [right, up, out]` in metres, as you see it with your back to
the thing; `"turn"` in degrees; `"road": true` for the nearest kerb, facing the way the
traffic goes. Cars need `"road": true`.

## Cast and cars

```json
"cast": {
  "teo": {"who": "bayport.teo", "at": {"shop": "BIKE SHOP"}},
  "one": {"who": "bayport.guard", "at": {"shop": "ARCADE"}, "side": "foe", "health": 60, "later": true}
},
"cars": {
  "van": {"vehicle": "base.pickup", "at": {"shop": "ARCADE", "road": true}, "paint": "navy"}
}
```

`later` keeps them out of the world until a step says `"enter": ["one"]`. `who` can be a
fact, `"=wheels"`: whoever the player chose for that. Other fields of the cast: `along`
(follows from the start), `pose`, `look`, `gives_up_at` (runs at that health instead of
going down), `gun` (a weapon of `content/base/weapons`: a foe fires it at you, a friend who
follows you at whichever foe has come for you; without one they fight with their fists).
Of cars: `driven` (somebody is at the wheel and it is not for taking),
`pace`, `health`.

## Steps

Each has `do`, and a `task`: the line that says what to do now.

| `do` | Done when | Fields |
|---|---|---|
| `go` | you are there | `to`, `within`, `by` (`foot`, `wheels`), `passing` (no need to stop) |
| `get_in` | you are in that car | `car` |
| `get_vehicle` | you are in one of those | `kinds`, `as` (what it is called from then on) |
| `take` | you have picked it up | `thing`, `at`, `model` (goes in a pocket) or `item` (in the hands), `crime` |
| `bring` | it is there | `to`, and `item`, `who` or `car` |
| `follow` | they are where they were going | `who` or `car`, `to`, `near` (noticed), `far` (lost), `pace` |
| `lose_police` | nobody is after you | `crime`: the alarm that starts it |
| `shake_off` | whoever came after you by car has lost you, or drives no more | `cars` (how many), `vehicle`, `gang` (whose: a file of `gangs/`) |
| `reach_before` | you are there in time | `to`, and `seconds`, `pace` (m/s you would have to average) or `rival` |
| `protect` | the foes are beaten or the time is up | `who`, `foes`, `seconds` |
| `knock_out` | they are down or have run | `who` (a list), `ready` (they come at you) |
| `wait` | the time is up | `seconds`, `at`, `skill` (who is good at it), `until` (an hour: the clock jumps) |
| `talk` | it has been said | `who`, `lines`, `by_phone` |
| `photograph` | it is in a picture from the phone | `who`, `car` or `of`, `near`, `from` |
| `choose` | an answer was picked | `question`, `options`: `text`, `detail`, `set`, `pay`, `if` |
| `scene` | it is over | `scene` |
| `loot` | it is empty, or you left with some | `at`, `each`, `seconds`, `bags` |

Any step can also have:

- `checkpoint`: trying again, and loading a save, come back here. The first step needs one.
- `if`: passed over when it is not so.
- `say`: lines spoken while it goes on.
- `enter`, `leave`: who and what comes into the world, or goes.
- `orders`: `{"linus": "follow"}`, `"stand"`, `"fight"`, `"run"`, or a place to go to.
- `with`: who has to be with you. They follow. Lost or knocked down, it is over.
- `time`: the hour it is now.
- `alarm`: a crime from `core/crimes.gd` the police hear of at once.
- `open`: a door of a room, `"bank.vault"`. It is shut again when the mission ends.
- `fails`: `{"down": ["teo"], "wrecked": ["van"], "police": true}`.

It always fails when the player is knocked out or arrested. After three failures the
player may let it go: the story then goes on, without its money or a medal.

Put a checkpoint after anything that takes more than a minute, and before anything that
is likely to go wrong.

Whoever is in the `cast` and can be played themselves (`"who": "bayport.jun"`) looks as the
player dressed them, and carries what they own.

## Scenes

```json
"scenes": {"offer": {
  "at": {"shop": "NOODLE BAR"},
  "shots": [
    {"from": [2.4, 1.6, 3.0], "look": [0, 1.4, 0.4], "to": [1.6, 1.6, 2.6], "seconds": 4, "fov": 40,
     "marks": {"you": {"at": [0.6, 0, 1.4], "turn": 180}, "ines": {"at": [0, 0, 0.3], "pose": "talk"}},
     "lines": [{"ines": {"en": "You are early.", "id": "Kamu kepagian."}}]}
  ]}}
```

All points are `[right, up, out]` from `at`. `to` and `look_to` are where the camera has
moved by the end of the shot. A shot lasts `seconds`, and longer while someone is still
talking. `marks` say where people stand, how they are turned, their `pose` and where they
`walk`. The player can skip a scene; everyone is then on their last marks. Keep one short:
three or four shots, a line or two each.

## People, businesses, companies and rooms

All in `content/regions/<region>/`. Copy the nearest file.

- **`people/`**: `name`, `look`, `about`; for whoever gives work, `letter` (their sign on
  the map), `at`, `hours` and `hello` (what they say when rung up); for a crew, `skills`
  (`{"box": 4}`, 1 to 5) and `cut` (their share of the loot); for a friend who comes along
  when asked on the phone, `along` (`{"weapon": "base.pistol"}`).
- **`leads/`**: those one can play, beside a file of the same name in `people/`. `order`
  (1 is who the game begins with), `ability` (`slow` or `steel`), `build` (`woman`, `size`,
  `weight`), `wears`, `hair`, `money`, `weapons`, `rounds`, `skills`, `flat` (the sign of a
  house whose room is theirs), `home` and `car`. `day` is their timetable: each line is so
  `from` an hour until the next one, `at` a place, with a `pose`, what it `does` in words for
  the phone, and what the person `says` when met there. `"inside": true` is behind a door;
  `"to"` makes it a drive from `at` to there. Places are lists: the first that there is.
- **`businesses/`**: `shop` (the name over its door), `price`, `weekly`, `about`. Buying
  one makes `own_<file name>` so: a mission with `"if": "own_arcade"` is work for its
  owner. Bayport's pay for themselves in about eight weeks; a week is not quite three
  hours of play.
- **`companies/`**: `name`, `code`, `price`, `swing` (its luck in an hour, 0.01 is 1%) and
  `moved_by`: what happens in the world and by how much. That can be a crime, a kind of
  weather, `fare`, `cash_van`, `business`, or a fact (`"ending=published": -0.6`), which
  moves it for good.
- **`interiors/`**: a room between the walls the city gives it (a landmark with
  `"interior"`). Points are `[x, y, depth]` from the front; `"back": true` measures from
  the back wall, `"side"` and `"offset"` from a side wall, so the file fits a room of
  another size. `spots` are the places missions know by name.
