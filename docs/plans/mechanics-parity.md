# Roadmap: mechanical parity with the genre's benchmark

Where Openville goes after Phase R, measured against Grand Theft Auto V (2013, story
mode), with what Grand Theft Auto VI (2026) changed as a second layer. It continues
`roadmap-a-d.md`: Phase R finishes first, and that file's items 8 to 18 are placed in
the milestones below under their old numbers.

The benchmark is for **rules and systems only**. Nothing from another game enters this
repository: no names, characters, map, missions, brands, art, sound or code (see "Prior
art" in `docs/DESIGN.md`). Numbers quoted from the benchmark are there to show how deep
a system goes, not to be copied.

## 1. What parity means here

A player who knows the benchmark should find, for everything they try to do, a system
that answers it with rules of comparable depth. That is a claim about **systems**, and
it is scored row by row in section 3:

| Score | Meaning |
|---|---|
| 0 | Absent. |
| 1 | Present but shallow: one case, fixed numbers, or no interplay with other systems. |
| 2 | Playable: the benchmark's rules for this system exist, are tested, saved, and work on keyboard, gamepad and touch. |
| 3 | Deep: comparable variety, driven by data, and other systems react to it. |

**Parity is every row at 2 or more, and the ten core rows (marked ●) at 3.** Today the
card reads 141 of 186.

## 2. What it does not mean

Four things the benchmark has that no amount of systems work produces. Each has a
substitute, and none is counted in the score.

| The benchmark has | Why code can't match it | What Openville does instead |
|---|---|---|
| 69 story missions with voiced, motion-captured scenes | Authored by hundreds of people over years | Missions as data (5.1), subtitles and staged cameras, written per region by the community |
| About 260 vehicles and dozens of weapons at launch | Each is modelled and tuned by hand | Classes as data with budgets and a validator; a handful per class to start |
| 17 radio stations of licensed music | Licences | Stations as content folders of CC0 and community music (4.8) |
| A hand-built map of about 75 km², no two streets alike | Art | A generated island (7.5 km² of land today) and regions anyone can add. Row 32 scores whether there are streets enough for a chase, not square kilometers |

Also out of scope, as before: multiplayer, matching the benchmark's graphics, and a
physics-driven character animation system. How far somebody is thrown and what it does
to them stays a simple rule (R5); only the falling body itself is worked out (Track A, A3).

## 3. The scorecard

Benchmark facts are from the references at the end; "today" was `main` at 814b0d2
when the card was drawn up, checked against the code, and each PR since has edited
its row. "To 2" names the milestone that gets the row to playable.
A row scores the **system**, never a count of content: "land vehicles" is at 2 when
classes exist as data with one vehicle in each, not when there are 260 of them.

### On foot

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 1 ● | Moving | walk, sprint, jump, climb, vault, ladders, crouch | walk 4 m/s, run 8, gathered in 0.15 s and leaned into; crouch, a slide out of a run, a roll out of a fall; vault what is low (a car's bonnet too), climb to 2.45 m, hang and go along an edge, ladders, swim and dive; all found by asking the shapes that are there, none marked (7.1 to 7.3). Run, vault, climb, drop, swim, dive and ladder in one go, never still for a quarter of a second (`tests/parts/sea.gd`, `moves.gd`) | 3 | done |
| 2 | Health, stamina, armour | regen only up to 50%, five armour tiers, stamina drains health when spent | health comes back by itself to a half, food and sleep give the rest; armour in five weights takes blows and shots first; energy is stamina (tested in `tests/parts/guns.gd`: "health comes back to a half", "five weights of armour") | 2 | done |
| 3 | Falls and being hit | fall damage, ragdoll, hit by cars | falls hurt by landing speed; cars throw people and you; a rider comes off out of the saddle. How far is a rule (R5); the body goes limp out of the pose it was in and comes to rest over what is there (kerb, steps, slope, wall, a standing car), then gets up from how it lies; a blow that does not fell makes them stagger. The nearest five at a time, two on a weak device, the rest in one piece (`core/limp.gd`, tested in `tests/parts/falls.gd`). Animals fall the same way by what their kind says of its body: legs give, it goes over onto a side, a bird shot in the air tumbles and drops (`core/limp_animal.gd`, `tests/parts/falls_wild.gd`) | 2 | done |
| 4 | Cover | snap, peek, blind fire | one key puts you behind whatever there is, low or high; along it to its end, up or out to aim, blind fire over it, no going round corners (tested in `tests/parts/guns.gd`: "you get down behind a low wall", "only the weapon comes up over it") | 2 | done |
| 5 | Stealth | stealth mode, takedowns, noise | steps heard as far as pace, ground and rain let them; an officer notices you crouched from nearer and later, in the dark later still; a whistle to draw someone; from behind, an arm round the neck and no witness (7.2, `tests/parts/stealth.gd`) | 2 | done |
| 6 | Swimming and diving | dive, about 15 s of breath plus skill, scuba | dive where you look on 15 s of breath, up to 45 with practice; under the surface near, blue, dull to the ear; a wreck with crates, coral and fish off the pier (7.3, `tests/parts/sea.gd`); a tank from the dive shop on the pier gives four minutes and a lamp (7.4: "with it you stay down") | 2 | done |
| 7 | Parachute | steer, brake, land | you leave a plane in the air going as it goes, fall spread out or head first, steer, open it, glide, turn by the toggles, brake, stall when braked too long, flare to land on your feet or be hurt, cut it away, come down in water; from under a seat, a rack or the gun store (8.3; `tests/parts/air.gd`: "a flare takes more than half off the way down", "braked too long it folds and drops") | 2 | done |
| 8 | Cameras | third person at several distances, first person, cinematic, aim | three distances, first person on foot and at the wheel (a dashboard with dials, your hands on the wheel), a cinematic one at the wheel that cuts between four sides, look behind, aim; one key goes through them (4.9, `tests/parts/camera.gd`) | 2 | done |
| 9 | Skills | eight that grow by doing (175 m run = +1% stamina) | seven that grow by doing: stamina, strength, driving, shooting, breath, stealth, flying; quick at first, slower the better you are, saved; what a run costs, how hard a blow is, the grip a driver finds, how wide your shots go, how long a breath and the slow seconds last, how far steps carry (nothing flies yet) (9.1, `tests/parts/skills.gd`) | 2 | done |
| 10 | A special ability | one per protagonist: slowed time on foot or at the wheel, a rage | one for each of the two (9.10): Dita stands her ground, hits harder and feels less; Jun has time slowed to about a third for up to 8 s, on foot or at the wheel, earned by climbs, takedowns, what a dive brings up and driving fast without a scratch (9.2, `tests/parts/skills.gd`) | 2 | done |

### Combat

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 11 | Melee | punch, kick, dodge, counter, weapons | a combo of different blows, dodge and counter, double from behind, a bat and a wrench; hold the aim with empty hands and you square up to one of several, look at another and turn to them, and the blow that ends it is a kick, a throw, a knee or a swing by where everyone stands; people flee or fight back. The blows are not data (tested in `tests/parts/guns.gd`: "the third blow in a row", "out of the way of a blow"; `tests/parts/arms.gd`: "against two you square up") | 2 | done |
| 12 ● | Firearms and aiming | free aim to full lock-on, eight weapon classes | eight classes as data, a launcher the newest, and what is fitted to them changes their numbers by data too; aim over the shoulder or fire from the hip, by hand on a mouse, helped on a pad and by touch, never through a wall; damage by part and distance, spread, kick, holes, shells; up, over and round cover, and on to the next. Others react: a shot is heard as far as the weapon says, through a suppressor by a few; people mind a gun in your hand, witnesses phone, police and gangs answer (tested in `tests/parts/guns.gd`: "weapons of every class", "a shot finds the head", "nor anyone behind a wall"; `tests/parts/arms.gd`: "mind a shot", "carried openly", "from one cover to the next") | 3 | done |
| 13 | Weapon handling | ammo, attachments, a store, everything carried at once | magazines, reloads you see in the hands, five kinds of round; two sidearms and two long guns worn in sight, the rest in a trunk or the locker at home, all in the save; a gun store, and at its bench a sight, a scope, a longer magazine, a suppressor, a light and a grip, from data, seen on the weapon and paid for once; laid down and picked up as it was, yours or theirs (tested in `tests/parts/guns.gd`: "and no more", "a save keeps what you carry"; `tests/parts/arms.gd`: "a scope steadies the aim", "on the weapon in your hand", "held long enough, the drop key") | 3 | done |
| 14 | Armed opponents | shoot back, use cover, chase by car | `core/gunman.gd`: error that grows with distance, speed and hurt, first shots that miss, bursts, cover, one who goes round while another keeps you down, a grenade when you stay behind something, running from yours, giving up with their hands up. Officers fire from three stars, also from the seat beside the driver; a gang you hurt comes after you by car, fires out of it and gets out when you stop (`core/hunters.gd`; which car, and how many are armed, is in the gang's file; a mission can send one: `shake_off`). Tested in `tests/parts/guns.gd`, `tests/parts/chase.gd`, `tests/parts/arms.gd` ("leans out and fires", "it finds you", "the other fires at where you hide", "others run") | 3 | done |
| 15 | Shooting from vehicles | one-handed guns, thrown explosives | whatever one hand can hold (a pistol, a revolver, a submachine gun, a grenade, a petrol bomb, a sticky bomb) out of the window beside you, through the others, all round on two wheels and in a boat, out of the door of a helicopter; steering goes on, the aim is less steady the faster you go, and the camera, the pad and the thumb get more help. Who sits in a car is hit through its glass. Not from the seat beside the driver: you always drive (`tests/parts/arms.gd`: "never through its roof", "your hand is out of the window", "one hand steers", "on two wheels") | 2 | done |
| 16 | Explosives and fire | grenades, sticky bombs, fuel trails that burn | grenades with a fuse, petrol bombs that leave the ground burning, a launcher, charges that stick to a wall or a car until you set them off, a can of petrol that leaves a trail, lit by a shot, a blast or a fire; fire goes on over grass, lights spilt petrol and leaking cars, and burns out; a live grenade is marked, and others run from it; all from data (tested in `tests/parts/guns.gd`: "a grenade goes off", "leaves the ground burning"; `tests/parts/arms.gd`: "one kind stays where it lands", "the fire runs to the other") | 3 | done |
| 17 | Allies | crew who follow, ride along and shoot | people with a part to play (`core/cast_member.gd`): they walk where you walked, get in and out of your car with you, wait where they are told, and those with a gun fire at whoever comes for you; a mission is off if you lose one or let them go down. Two of those you know come along when you ring them up, for as long as you like, until a job begins or they are hurt (`core/company.gd`). In your car they fire out of their own window at whoever comes after you (`tests/parts/missions.gd`: "is shot at by whoever is with you"; `tests/parts/arms.gd`: "whoever rides with you", "rung up, a friend comes") | 2 | done |

### Police

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 18 ● | How a crime is noticed | line of sight, view cones, civilians phone it in | an officer's view cone (120° to 35 m on foot, 200° to 40 m from a patrol car (out of the windscreen and both side windows), shorter at night and in rain or fog) with line of sight, or anyone within 3 m of them: at once; a pedestrian within 20 m with line of sight gets clear, takes out a phone and has told the police after about 10 s, unless you stop them; 14 crimes as a table (`core/crimes.gd`: heat, from how far it is reported and heard), stealing a parked car, ramming, speeding or a red light before a patrol, and hit and run among them; what they tell is what they saw: shirt, on foot or in which vehicle, which way (3.1 to 3.3) | 3 | done |
| 19 ● | What each star sends | cars, then helicopters and roadblocks at 3, tactical teams at 4 | one star: officers on foot; two: another patrol car; three: two of them, a roadblock with a gap and spikes, a helicopter; four: a van with an armoured team; five: an armoured truck, a second helicopter, and people in the street who tell where you are (3.4 to 3.7; `tests/parts/chase.gd`: each star sends another kind) | 3 | done |
| 20 ● | Search and escape | stars flash, cones on the radar, swap car or clothes, respray | out of every cone, officers search round where you were last seen, in a circle that grows 2 m a second from 10 m to 60 m, and give up after 12 to 30 s; stars blink; officers, their cones and the search circle on the minimap; they look for what was seen (shirt; on foot, or the vehicle's kind and colour), know you again after 0.5 to 2 s and only if you fit it; change shirt or vehicle out of their sight and a star goes; a car you took is reported after a minute (3.1, 3.2); a respray nobody saw makes it another car (3.8); from the air a roof, a bridge or a wood hides you. A way out of each of one to four stars is played through in `tests/parts/chase.gd` | 3 | done |
| 21 | Busted and wasted | fees, ammo taken, car impounded | fine per star, hospital fee, the clock moves on, weapons and rounds taken, the car towed to the station and bought back (3.10; `tests/parts/places.gd`). Both are seen: you fall and lie there, or put your hands up, are cuffed and led to the car, for a few seconds that any key ends, on foot, in a vehicle, in water, in the air, indoors and in a mission (`core/going_down.gd`, `tests/parts/going_down.gd`) | 3 | done |
| 22 | Places you may not be | base, airport, prison: stars on entry | a base and a customs yard in region data: fence, gate, a guard who warns, 7 s to turn round, then two or three stars and whoever is stationed there (3.9; `tests/parts/places.gd`); no airport or prison | 2 | done |

### Vehicles

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 23 ● | Handling | mass, traction curve, drive bias, handbrake, gears | velocity as a vector (4.1a): grip per axle on a friction circle, weight on each axle, drive bias, a traction curve past the slip angle, the handbrake (Space, pad A, touch), understeer at speed, the wet road scaling every grip; skid marks; gears, yaw inertia and weight between vehicles (4.1b); thirteen classes with a handling block each, from 14 kg to 11 t (4.2); motorbikes and bicycles that lean, rear up and throw you (4.3). `tests/parts/cars.gd`: four seconds from standing tell six classes apart, a bus moves a scooter and not the other way round, a bend leans the rider | 3 | done |
| 24 | Damage | body flexes, parts fall off, tyres burst, tanks leak | all four (4.5): dents where the blow landed, bumpers, bonnet and doors that come off, tyres that burst and pull to their side, a tank that leaks a trail fire runs along; glass and lamps break; kept in a save (`tests/parts/cars.gd`) | 2 | done |
| 25 | Getting in | carjack, locked cars, broken windows, alarms, drivers who fight | walk up and take it: at the door, the driver pulled out (R6a), who may lock up, hit back, or (an officer) come after you; parked cars locked, a window to break, alarms that officers hear (R6b) | 2 | M0 |
| 26 | Land vehicles | 20 classes: cars, bikes, bicycles, trucks, buses | sixteen on wheels in thirteen classes as data (4.2, 4.3): hatchback, sedan, SUV, coupe, muscle, supercar, pickup, van, truck, bus, scooter, motorbike, bicycle, and a taxi, a minibus and a police car | 2 | done |
| 27 | Boats and submarines | several classes, a submarine | six classes as data (dinghy, motorboat, speedboat, trawler, sailing yacht, jet ski) on a swell that is seen and felt: they heave, pitch and roll by their size, plane, slide in a turn, go aground, take on water and founder; they lie at the marina, the quay and the pier, and others go about by the hour; a submarine at the research barge, with tanks, air, lamps and a depth it should not go beyond (7.4, `tests/parts/sea.gd`: "every hull heaves, pitches and rolls", "the heavier, the longer to come about", "holed, it takes on water", "deeper than it is good for, it leaks") | 2 | done |
| 28 | Aircraft | helicopters and planes with flight controls | a helicopter with a flight model (lift, tilt, drag, inertia, ground effect) from a pad or out of the base, on keyboard, pad and touch; it lands, crashes and sinks (8.1; `tests/parts/flight.gd`); a trainer, a seaplane and a twin that their wings hold up: they stall, glide, bank, are thrown about in a storm and lose an engine to a shot; an airfield to fly them from (8.2; `tests/parts/air.gd`: "each takes off well within the runway", "it stalls and drops", "off the water and under the bridge") | 2 | done |
| 29 | Being a passenger | taxis, trains you can ride | a taxi you wave down, sit in the back of and pay, to the place on your map, or skip the way (4.4; `tests/parts/cars.gd`); a railway of 5.9 km with six stations and its trains, and two bus lines with twelve stops, by the game's clock whether you look or not (7.5, 7.6): get on through a door, sit or stand, look out, get off at any stop, skip to the next, buy a ticket or meet the inspector, save on the way; level crossings shut and drivers wait (`tests/parts/passenger.gd`: "it goes, and takes you along", "it gets to the next stop by itself and opens its doors", "loaded again, you sit where you sat", "a driver waits before the barrier"). No helicopter taxi, no choice of what to look at on the way | 2 | done |
| 30 | In the car | radio wheel, horn, lights, roofs | horn, brake and turn lights, headlight, speedometer, a radio with a dial on one key (4.8), a dashboard to look at (4.9); no roofs | 2 | done |
| 31 | Workshop, garage, impound | upgrades, respray, stored cars | repair at a pump; a workshop that mends and fits parts from a table (4.6), and a dealer who sells cars that stay yours (4.7), where a region has the landmarks `garage` and `dealer`; a paint shop that gives it another colour and other plates while nobody looks, and a pound by the police station that holds the car you were arrested in, for a fee (3.8, 3.9; `tests/parts/chase.gd`, `places.gd`) | 2 | done |

### The world

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 32 ● | Scale | about 75 km², a city of districts | 7.5 km² of land; a city of 389 blocks in seven districts, 0.9 by 1.4 km, about six minutes to cross on foot, built block by block as you come near; seven towns and villages with people in them (`tests/parts/city.gd`: 1.5, 1.6) | 3 | done |
| 33 | Map and route | waypoints, a route drawn on the radar | a place marked on the phone's map, a job's or a fare's goal, and the way there drawn on both maps, by the lanes at the wheel and by the ways on foot (1.7) | 2 | done |
| 34 | Interiors | homes, about 19 shops, bars, cinemas | 38 kinds of rooms as files behind some 570 doors in every district, straight from the street: shops, bars, clubs, cinemas, arcades, a gym, a hotel, a ward, a flat to rent, an office with a lift to its roof; with hours, people who work and sit there, a till to rob, and guests who mind a gun; besides them the bank, your home and homes you break into. One sits, orders, trains, dances, plays, watches a film, sleeps (`tests/parts/indoors.gd`: "one can walk up to everything there is to use in all 38 kinds", "at the sight of a gun", "and at the counter it is a robbery") | 3 | done |
| 35 | Time and weather | 48-minute day, 9 weathers that change grip | 24-minute day, dates, 11 kinds of weather as data (`content/weather.json`) by season and hour, one wind for trees, sea, planes and rain, wet roads that cost grip and dry in patches, and after dark show the lamps, signs, traffic lights and cars that stand there and no others (`tests/parts/night.gd`), windows that go out as it gets late, people and drivers who mind it, a tropical storm a few times a year that shuts shops and floods low streets, a forecast (`tests/parts/weather.gd`) | 3 | done |
| 36 ● | People on the street | talk, film you, phone the police, fight back, flee | about half of a street is busy with something (20 scenarios as data: bench, stall, bus stop, wall, a talk, jogging, the beach, the pier, dancing at night); they film, shout, watch, help, join in or run by temper and distance (10 reaction files), the police learn from the film, and they know you again for minutes (6.1, 6.2; `tests/parts/street_life.gd`) | 3 | done |
| 37 | Drivers | lights, lane changes, road rage, give way to sirens | lanes, lights, turn signals; they keep a gap, go round who stands or crawls, make room for a siren, drive for it when shots fall, come after whoever dents their car, and never stand for ever (6.3; `tests/parts/cars.gd`) | 2 | done |
| 38 | Density by place and hour | 12 two-hour slots per zone | twelve two-hour numbers per district, for people and for cars, and for towns; who and what they are by district; they come out where you do not see it (`tests/parts/city.gd`: 1.6) | 2 | done |
| 39 | Emergency services | ambulance, fire truck | someone rings, an ambulance or a fire truck comes by the lanes, siren on; two get out and treat, carry off or put out (6.4; `tests/parts/street_life.gd`); one of each at a time; two officers to a till somebody else is emptying (`tests/parts/events.gd`) | 2 | done |
| 40 | Gangs and turf | about 10 gangs who defend their ground | 3 gangs as data with colours, turf and rivals: they warn twice, then fight together; a standing with each that your acts move and the save keeps; friends stand up for you (6.7; `tests/parts/street_life.gd`) | 2 | done |
| 41 | Animals | 31 kinds, some attack | 20 kinds as data (`content/**/animals`), each a body of its own with the gaits that fit its legs: they live by place, hour and weather, in herds, feed and rest, run from sight, noise and scent, fly up before you, warn and then attack (boar, alligator, cougar, snake), hunt each other; a dog on a lead at its owner's heel, dogs that bark at who creeps about; drivers brake for them, people run from a dangerous one and rangers fetch it (6.8; `tests/parts/wild.gd`: "come within 14 m and all four run", "stand next to it and it goes for you"). Shot, run over or killed by another they fall limp out of what they were doing. None can be kept, fed or ridden | 2 | done |
| 42 | Under the sea | a sea floor worth exploring | reefs, kelp, sea grass and bare sand by depth and ground, down to a drop-off and 48 m; shoals that part before you, turtles, rays and a whale shark that keep away; two wrecked ships, two sunken flying boats, statues and a diving bell, with 15 things to bring up that the dive shop buys; all of it there only near a diver (7.3, 7.4; `tests/parts/sea.gd`: "in the water things grow all round", "whoever swims into a shoal scares it", "where they pay for it") | 2 | done |

### Things to do

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 43 ● | Missions | checkpoints, retry, replay, medals | a mission is a file (`docs/missions.md`): 20 kinds of step, trains, buses, boats, planes, parachutes and races among them, checkpoints that are also what a save keeps, retry, let go after three failures, staged scenes, medals, replay. Bayport has 38: a story of 13 with two endings, a second one of 7 that the two people you play have between them, and Dita's own of 7. A scripted player finishes and fails every one of them in CI (`tests/parts/missions.gd`, `story.gd`) | 3 | done |
| 44 ● | Heists | board, approach, crew cuts of 4 to 15%, setup errands | two, planned at a board at home, each with two ways in, a crew chosen by skill against cut, errands of their own, eight bags for as long as you dare, the split; failed, they go on from the last checkpoint. The bank: quiet or loud, a box man and a driver. A plane's hold on the apron of the airfield: through the gate with the night shift's soup, the other one drawing the police off, home by bus and train; or by parachute past the watchmen, off in the plane and out of it over the bay, where the other one fishes you out (`tests/parts/missions.gd`, `story.gd`, both ways of both) | 3 | done |
| 45 | Side stories | givers on the map with their own arcs | three with their own people and two or three missions each, and the story of Dita's father's ship, seven missions, by the giver's letter on the map, at their hours; they write when something is up (`tests/parts/missions.gd`, `phone.gd`) | 2 | done |
| 46 | Random events | 57 events of about 32 kinds | 19 kinds as data (`content/**/events`), each a story of stages with three to eight ends by what you do or leave undone: helped, left alone, made worse, taken advantage of; a till robbed by somebody else, a quarrel outside a club, a driver whose car you dented, collectors in a gang's street, a hiker lost in the country, a boat adrift and somebody who films your jump among them. By place, hour and weather, never the same twice running, and a dot only once you could have noticed. What is left of each: people who know you again, a shop that is grateful, shut or will not serve you, a gang and a police that think better or worse of you, word on the phone days later (`tests/parts/events.gd` plays every end) | 3 | done |
| 47 | More than one protagonist | three, switched at will | two, Jun and Dita Pell, each with a look, a home, a car, money, clothes, weapons, skills, stars and a special ability of their own. One key, a pad's button held, a button on glass or the phone takes you over the city to wherever the day of the other one has them; not in a chase, a fight, a race or a job of one, and you are told why. The one you left goes on by the hour and is met in the street; asked, they come along, cover you, wait with the car or drive, and you can change places in the middle of it. Dita has seven missions of her own and the two of them a story together. Five missions are for both, four of them with each at their own end: one drives while the other is on the bus, one races while the other has his hand in a coat, one draws the police off or waits with the boat, one steers by the lamps the other holds up. A save has both, an old one the second at her beginning (9.10, `tests/parts/leads.gd`, `story.gd`). Not three | 2 | done |
| 48 | Completion | collectibles, stunt jumps, a 100% list | fifty radio parts, twenty painted cabinets to photograph, twelve bottles with notes, twelve ramps with a camera beside them; a list on the phone and in the pause menu that every system adds its own line to, and something worth having at 25, 50, 75 and 100 % (9.6, `tests/parts/pastimes.gd`: "with everything done it is a hundred") | 2 | done |
| 49 | Races | street, off-road, sea, air | fourteen from files: streets by car and motorbike, open country, bicycles, boats, on foot, a triathlon, and three in the air by plane, seaplane and helicopter; up to five rivals who drive the course themselves, with nerve, mistakes and slipstream; gates, laps, prizes, records, hours, a patrol that minds. In the air the others fly by the same wings and rotors as you, through rings, and a ring missed costs five seconds (9.3, `tests/parts/games.gd`, `tests/parts/air_races.gd`) | 2 | done |
| 50 | Pastimes | golf, tennis, darts, triathlon, cinema | darts, hoops, arm wrestling, fishing off the pier and off the quay, three holes of golf, each against someone who plays by the same rules, for a stake; the triathlon is a race (9.5, `tests/parts/pastimes.gd`: each is won by a good hand and lost by a bad one) | 2 | done |
| 51 | Schools and ranges | flight school, shooting range | a flying school with seven lessons and medals measured in metres and seconds (8.4; `tests/parts/air.gd`: "can be flown to a medal"); a range out of town with five courses, one for each class of weapon, plates that pop up, slide and swing, three medals each, cheaper rounds for them (9.4, `tests/parts/pastimes.gd`) | 2 | done |
| 52 | Hunting | by photo and trophy | by picture with the phone, graded by size, facing and what it is doing; by rifle with a licence from a ranger's hut, seasons, protected kinds, tags, a price that falls with every shot too many; prints to read, wind that gives you away; poaching is a crime; heads on the hut's wall, a journal on the phone, all in the save (6.9; `tests/parts/wild.gd`: "through the long lens it is a better one", "with it, in June, a deer is yours to shoot"). No bow | 2 | done |

### Money

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 53 | Earning | missions, heists, side jobs | deliveries ($8 and up), taxi fares, missions ($100 to $500), a vault of $24,000 before the cuts, work only an owner gets, tills, a cash van, shares | 2 | done |
| 54 | Robbery | stores, armoured vans | throw a punch or point a gun at a counter and the till empties over six seconds; the clerk gives it up, rings, or has a revolver under there; empty for two days, and that shirt is not served for three; a van on its rounds with an armed guard, once a day (`tests/parts/money.gd`) | 2 | done |
| 55 | Property | 23 properties with weekly income | seven shops for sale by a board on the pavement, each paid back in about eight weeks; two have work of their own (`tests/parts/money.gd`) | 2 | done |
| 56 | Markets | two stock exchanges moved by events | one, of six local companies, seeded by the hour and moved by crimes, weather, fares, property and what the story makes true (`tests/parts/money.gd`) | 2 | done |
| 57 | Shops | weapons, cars, clothes, hair, tattoos | weapons, cars, food, fuel, books that teach, songs; 27 pieces of clothing by part in their colours and prints, tried on before a mirror, at the prices of the district; ten cuts, ten hair colours, four beards; twelve tattoos in four places; the police describe the jacket and hat you wear; saved (`tests/parts/indoors.gd`: "what you do not pay for comes off again", "a drawing stays in your arm", "is what they would tell the police") | 2 | done |
| 58 | Home | save, sleep, wardrobe, garage | a home of your own (R7a): its bed sleeps and saves, its wardrobe has all the clothes you bought, seen on yourself, a car in its garage is kept while cars left in the street go back to their owners; a motel room | 2 | done |

### Around the game

| # | System | Benchmark | Openville today | Now | To 2 |
|---|---|---|---|---|---|
| 59 | Phone | calls, texts, web, camera, quick save | map, work, messages, people to ring up, bank, market, a camera with a zoom that keeps small pictures and that missions ask for, save. No web (`tests/parts/phone.gd`) | 2 | done |
| 60 | Saving | autosave, quick save, several slots | eight slots with where, when and a picture; quick save on F5; an autosave that waits for a safe moment; older saves brought up to date, damaged ones survived (`tests/parts/saves.gd`) | 2 | – |
| 61 | Menus and settings | pause, options, rebinding | title over the living city, a pause that stops everything, picture, volume, language and look settings, every key and pad button movable; by keys, pad and finger (`tests/parts/front.gd`, `tests/web_look.py`) | 2 | – |
| 62 | Radio and music | stations, a way to pick one, news that follows the story | four stations of our own music, on the air whether you listen or not, a dial on one key, hosts who tell what you have been up to; heard from the car beside you, dull under water (4.8, `tests/parts/radio.gd`) | 2 | done |

**Total today: 141 of 186** (62 rows × 3). Zero in 0, one in 0, two in 45, three in 17.

### The ten core rows at 3

| # | Row | What 3 means | Lines |
|---|---|---|---|
| 1 | Moving | climb, vault, ladder, crouch, swim and dive chain without a stop | 7.1 to 7.3 |
| 12 | Firearms and aiming | eight classes and what is fitted to them as data, free and assisted aim, cover, and a street that reacts to all of it | 2.2, 2.5, 2.6, 2.9, 2.13 |
| 18 | How a crime is noticed | sight, cones and phoned-in reports, from a table of crimes | 3.1 to 3.3 |
| 19 | What each star sends | every star adds a kind of unit, not just a number | 3.4 to 3.7 |
| 20 | Search and escape | a shown search you beat by hiding, swapping or respraying | 3.1, 3.2, 3.8 |
| 23 | Handling | classes that feel different, slides, two wheels that lean | 4.1 to 4.3 |
| 32 | Scale | a city of at least four districts, five minutes to cross on foot (1.2 km), streamed without a pause, and towns with people in them | 1.5, 1.6, 0.2d |
| 36 | People on the street | they have something to do and react to what they see | 6.1, 6.2 |
| 43 | Missions | checkpoints, retry, givers, staged scenes, replay | 5.1, 5.3, 5.4, 5.11 |
| 44 | Heists | board, two approaches, a crew with cuts, setup errands | 5.5 to 5.7 |

### Where Openville already goes past the benchmark

Not scored, but worth keeping: fuel and gas stations, a calendar with opening hours,
tickets for running a red light, homes you can break into (the benchmark's story mode
has none), a driving side per region, saves under 1 KB, play in a
browser and on a phone, and every item, vehicle and region as a JSON file anyone can
add.

## 4. Approaches

Three ways to climb the card.

- **A. Breadth first**: take every row to 1 as fast as possible. Quick to show, but
  each feature would be a special case built on today's limits (people who exist only
  on a 3×3 grid, no way to find a route, one scalar for a car's motion), and most would
  be rewritten.
- **B. Foundations first**: replace the limits (navigation, bodies, handling,
  animation, city scale), then build features. Months with nothing new to play, and a
  foundation designed without its first user tends to be wrong.
- **C. One loop at a time, foundations just in time** (chosen): order the work by what
  a player does hour to hour (drive, commit a crime, be chased, escape, spend), take
  one loop to playable before starting the next, and build each foundation as its own
  PR immediately before the first feature that needs it. Every PR still changes
  something you can play, and every foundation has a user to prove it.

## 5. Data shapes first

Nine shapes carry most of the card. Each is named with its first user, because that
is what decides whether the shape is right. The number is the PR that builds it.

| Shape | The one question it answers | First user | Replaces |
|---|---|---|---|
| **Nearby** (0.1 ✅) | who is near this point, or along this line? | witnesses, traffic braking, R5's run-over lookup, a blast, a punch | going through every car and every person, per traffic car per frame. (The glow focus still goes through its list: one asker a step is cheaper that way, measured.) |
| **Ways** (0.2a ✅ on foot, 0.2b ✅ to 0.2e ✅ on wheels) | how do I get from here to there, on foot or on wheels? | an officer going round water (left open by R4) | grid maths that only works on the 3×3 city |
| **Actor** (0.3 ✅: on foot, the clerk, the driver) | what is this person doing, and what may they do next? | the driver R6 pulls out of a car, who then walks away | separate scripts for pedestrian, officer, clerk; a carjacked driver who is deleted with the car |
| **Hit volumes** (2.1 ✅) | what did this ray or blow touch? | a pistol shot | distance checks against people with no body |
| **Description** (3.2 ✅) | what do the police know about who they are after? | losing a star by changing shirt unseen | police who always know where you are once seen |
| **Handling** (4.1a ✅) | which way is this vehicle really moving? | the handbrake | one scalar speed along the nose |
| **Objective** (5.1) | what must happen next, and what ends it? | today's delivery job and taxi fare, moved onto it | two hand-written job scripts |
| **Scenario** (6.1) | what would someone be doing here at this hour? | a bench, a queue, a bus stop | walkers who only walk |
| **Person** (9.10) | what is a protagonist's own, and what is the city's? | leaving one of two and taking up the other | one set of player state that every system takes for granted |

### A person and the world

There are two people to play (`content/regions/<region>/leads/`), and one of them at a
time. `core/leads.gd` is the only place that knows it: every other system goes on holding
the state of "you", and is given somebody else's when you change. What each thing belongs to:

| A person's | The world's |
|---|---|
| where they are, which way they face, the car they sit in | the time, the weather, the day |
| money, energy, health, what is in their hands, the errand they took | every car and thing lying about, and whether a car is reported stolen |
| clothes, hair, ink (`clothes`) | which missions are done, the facts of the story, medals |
| weapons, rounds, armour, kit (`gunplay`), a packed parachute, tank and net | the locker and the trunks |
| what they are good at, their slow seconds (`skills`), their ability | records: races, games, jumps, the range, the flying school, finds |
| rooms rented, books read (`indoors`) | businesses, and the prices of shares |
| shares held (`market`), licence, wrongs and bag (`hunting`) | the book of animals |
| what gangs and shopkeepers hold against them (`gangs`, `robbery`) | the pound, the radio |
| **what the police know**: stars, description, last seen (`wanted`) | which officers and witnesses there are |
| their messages, where they are headed on the map | |

A person who is put aside is one dictionary, in the shape a save already has:

```
{"player": {"pos", "rot", "in"}, "stats": {...}, "job": {...}, "wanted": {...},
 "waypoint": [x, y, z], "systems": {"clothes": {...}, "skills": {...}, ...}, "left": hour}
```

A save keeps the one you play where a save has always had the player, and the other under
`systems.leads`: `{"who": id, "others": {id: that dictionary}}`. A save from before has no
such key: you are the first of the two, and the other is at their beginning. What somebody
saw is an incident with a name on it (`"who"`), so that a call that comes in after you have
changed lands on whoever did it.

Where somebody is who is not being played is a line of their timetable (`day` in their
file) and the hour. They get a body only when you are near enough to see one.

### Choices without screens

Pillar 2 stands: no inventory screens, no button prompts. Every new choice is made in
the world, the way a vendor's goods are cycled today.

| Choice | How it is made |
|---|---|
| Which weapon | the ones you wear are on your body; one key draws the next. The rest lie in an open trunk or locker and glow like any item |
| What to buy in a workshop or gun store | the goods are on the wall or on the car; cycle them as at a vendor, the price is spoken |
| Which radio station | one key turns the dial; the station names itself |
| Heist approach and crew | a board on a wall you walk up to, with cards you move |
| Skipping a ride or a scene | the phone, which is already the game's one screen |
| Touch | six buttons today against about fifteen new verbs: line 1.2 makes the same few buttons mean what the moment offers |

## 6. Milestones

One line is one PR in the usual form: data shape named first, tests, a screenshot, a
perf note, merged when CI is green, and the scorecard row updated in the same PR. A
line marked ◆ is known to be several PRs. A line that turns out too big is split,
never merged half-working. Each milestone ends with one test that plays its whole loop
headless, and a two-minute checklist to play by hand. A phone app ships with the first
thing that needs it, not as a milestone of its own.

### M0 · Real-world logic (Phase R, in progress)

- R5 ✅ `feat(people): hits and injuries`: falls hurt, cars throw people, a rider is
  thrown off; running someone over in front of a witness is a crime.
- 0.1 ✅ `refactor(world): who is near`: a view of a group on a grid, drawn up for
  whoever asks first in a step and shared by everyone who asks after. Traffic, a
  driven car, witnesses, blasts and punches ask it; nothing behaves differently.
- 0.2a ✅ `feat(world): ways on foot`: the streets, the roads between towns, their
  bridges and the pier as one graph for feet, built from what the region already says.
  An officer on foot goes round water by the bridge and comes out along the pier;
  with you in the water they stop at the bank only where no way ends nearer you.
- Ways on wheels, in four steps (it was one line, 0.2b, and too much for one change):
  - 0.2b ✅ `refactor(traffic): lanes as data`: the streets and the roads between towns
    as junctions joined by one-way lanes, built from what the region already says. City
    traffic and the traffic between towns drive the same lanes and plan their way
    along them the same; nothing behaves differently (the cars are where they were,
    to the last digit).
  - 0.2c ✅ `test(perf): what thinking costs`: everyone's own step timed in the frames
    of the game in its window (`tests/thinking.gd`), with today's numbers of cars and
    people and with the numbers at parity. This line was "the car ahead in its lane",
    to halve what a car costs. Measured, a car costs half of what line 0.1 said (that
    was taken headless), and never asking who is ahead takes an eighth off a car's
    step: not built. Section 8 has the numbers.
  - 0.2d ✅ `feat(world): through the gates`: where a road reaches a gate of the city
    the street runs out to meet it, and traffic passes between the city and the country.
    A car is one kind of car, and the lane under its wheels says whether it stops for
    lights or follows the road's surface. The streets never hold more than the region
    asks for: cars change places one for one, a car out through the gate and then a car
    in, so there are as many cars around you as before.
  - 0.2e ✅ `feat(police): a patrol car leaves town`: the lanes say which way is
    shortest to anywhere (`toward`, `metres_to`), and a patrol car on a chase takes
    it: out through the gate and up the road after you, round in the road when you
    are behind it. Where the lanes lead no nearer it stops and the officers go on on
    foot. The chase over, it drives home.

  (People walk in the towns since 1.6, which decides who is where.)
- 0.3 `feat(people): one kind of person`: pedestrian, officer, clerk, driver and
  passenger become roles of one actor, so a driver can get out and walk away. In
  three steps, each of which leaves the game whole:
  - 0.3a ✅ `refactor(people): one script, and a role is data`: pedestrians and
    officers are one script (`core/person.gd`). What someone is, is their role; a
    role says how such a person starts out and what they may do after what
    (`may`, `go`). What people do stays as it was (`tests/people_trace.gd`), but
    for an officer knocked out on a zebra crossing, who no longer finishes it.
  - 0.3b ✅ `feat(people): the clerk is a person`: someone stands behind each till,
    sees what you do, can be hit, and is not there to serve you when they have run.
    They run out at the door and walk back round their block when it is over. (At
    closing time they are gone, as they were: who goes home, and where, is 1.6.)
  - 0.3c ✅ `feat(people): a driver gets out`: every traffic car has a driver and a
    fare is a passenger; take a car and its driver is put out at their door and
    runs off round the block beside them (out of town, as far as there is ground:
    to the edge of the water or of a bridge), the person R6 will have you pull out.
    A fare gets out of the taxi's back door, on the kerb side.
- R6 `feat(vehicles): doors`: pull the driver out (who may fight, flee or lock up);
  locked cars, broken windows, alarms. It comes after 0.3 because it is that shape's
  first user (decision 9). Two steps:
  - R6a ✅ `feat(vehicles): doors`: getting in takes time at the door (opening it,
    pulling out whoever is in the seat), and walking off ends it. Whoever is in the
    seat has a say: a driver who locks up locks the doors, one who hits back gets out
    and comes at you, an officer gets out and comes after you; the car they leave
    stands there like any other.
  - R6b ✅ `feat(vehicles): locks`: a parked car may be locked, and a locked one may
    have an alarm (its data's shares, chosen by where it is parked). Locked, you
    break the driver's window, which is a crime, and reach in for as long as the
    car's security says; the alarm goes off, its hazard lights blink, and officers
    within earshot hear it. A driver locked in can be got at through the window
    while the car stands still. A broken window stays broken until the car is new.
- R7 `feat(buildings): homes`: a home of your own; homes you can break into. Two steps:
  - R7a ✅ `feat(buildings): a home`: one shophouse in Bayport is yours: a garage behind
    a rolling shutter that opens as you come (on foot, or turning in at the wheel) and
    never comes down on a car, and a room behind it with a bed (sleep, which saves) and a
    wardrobe (every shirt you have bought). While you sleep, the cars you took and left
    in the street go back to their owners; the one in your garage is yours.
  - R7b ✅ `feat(buildings): break-ins`: in five blocks of Bayport a shophouse is someone
    else's home, with a front door, a window and a front room. The door is locked: you
    force it, which takes three seconds at the door (got into the way a car is) and is a
    crime for anyone who sees it. When it gives it swings in; a house with a burglar
    alarm (the region's share, half, chosen by where it stands and not by the dice: four
    of Bayport's five) sets it off, its lamp blinking over the door, and officers within
    50 m hear it. On the sideboard inside there is cash; what you
    take stays gone in the save, and a forced door is mended overnight.
- R8 ✅ `feat(world): street life`: more building variety and street props. Each district
  has its own: rounded fronts with neon lines by the beach, glass towers, villas with
  gardens and pools, sheds, cranes and stacks of containers, moored boats, a wheel; and its
  own trees and furniture of the street (`core/city_buildings.gd`, `core/city_pieces.gd`).

Loop test: hit a pedestrian, lose the officer who saw it by crossing a river he has
to go round, pull a driver out of a car.

### M1 · A city worth the name

- 1.1 ✅ `feat(ui): front end`: title, pause, settings (quality, volume, language, keys),
  camera on the right stick, every action reachable on a gamepad. Built as pages of lines
  over the running world (`core/menu.gd`): the title is the city at sundown from the sea,
  with no second scene; Esc, Start or a touch button pause the whole tree. Settings are
  one table (`core/settings.gd`): language at once, picture, four volumes on audio buses,
  look speed and which way is up, the size of the touch buttons. Any action can go on
  another key or button, and two in each other's way say so (`core/input_setup.gd`).
- 1.2 ✅ `feat(ui): controls by context`: on foot, at the wheel and armed, the same few
  buttons mean what the moment offers; on touch they change their icons. A part of the
  game adds its buttons to `touch.buttons`; each goes where it asks or to the nearest
  place that is free, two for one action are one button, and there are at most eight
  (`arrange` in `core/touch_controls.gd`), on a screen 360 dp wide too.
- 1.3 ✅ `feat(save): slots, versions and autosave`: stable keys in place of spawn
  indices, a migration per version, several slots, the wanted level saved. Eight slots,
  and one the game keeps by itself: every minute and a half, and when it goes out of
  sight, but not in a chase, in mid-air or at sea (`core/saving.gd`). A file is written
  whole or not at all, the one before is kept, and what is damaged in it is left out
  (`core/save_file.gd`). At the wheel you stay at the wheel.
- 1.4 ✅ `feat(people): a person is one draw`: a person was fifteen or so meshes on
  pivots; now one skin over a skeleton (`core/body_mesh.gd`), painted in their own
  colours by one shader, with 2,100 to 2,500 triangles close by and about 450 far off.
  Women and men, slight and heavy, in what they were given to wear, always the same
  for the same person. They walk, run, stand and change pose as people do: planted
  feet do not slide, and how a body moves is looked up in tables worked out once
  (`core/body_motion.gd`).
- 1.5 ✅ `feat(city): districts`: Bayport is a planned city, `city.plan` in its region:
  a letter for every block, how wide each street is, a shore road that bends, blocks
  made one, parks and squares (`core/city_plan.gd`). Every address is known from the
  start (`core/city_lots.gd`); a block is built when you come near, a few milliseconds
  of it a frame, and freed behind you (`core/city_stream.gd`), and all beyond stands as
  one silhouette with lit windows (`core/city_far.gd`). It went from 3×3 to 16×26 in
  one step. A save from before finds you, and your cars, on the street beside whatever
  is built there now (`core/old_places.gd`). A district says its name once as you enter.
- 1.6 ✅ `feat(world): population by place and hour`: how many people and cars, and
  which kinds, by district and two-hour slot and by what the device has room for. They
  come out ahead of you where you cannot see it and go again behind you; offices empty at
  night and the strip fills; towns and villages have people (`core/population.gd`).
- 1.7 ✅ `feat(map): a waypoint and a route`: mark a place on the phone's map; the route
  is drawn on the minimap from the graphs of 0.2a and 0.2b to 0.2e. Jobs and fares draw
  theirs. The mark is in the save. (Tested in `tests/parts/route.gd`.)

Loop test: walk from the harbour to a town on the route the map draws, at night and at
noon, and count who you meet.

### M2 · Guns (roadmap item 8, grown up)

- 2.1 ✅ `feat(combat): bodies that can be hit`: head, torso and limbs as capsules on the
  bones a body is drawn with, tyres, windows, tank and bodywork out of a vehicle's own
  model. Worked out for the line that is asked about, so nobody carries bodies about and
  whoever is asleep costs nothing.
- 2.2 ✅ `feat(combat): aiming`: over the shoulder, with a reticle as wide as the shots
  stray; free aim on a mouse, on gamepad and touch drawn towards whoever is near it and
  can be hit from both your eye and the muzzle.
- 2.3 ✅ `feat(combat): pistol, ammunition and the gun store` (item 8): a walk-in shop
  with its goods on the wall, laid out one after another on the counter.
- 2.4 ✅ `feat(combat): what you can carry`: two sidearms and two long guns worn where
  everyone can see them; the rest in a car's trunk or a locker at home (decision 1).
- 2.5 ✅ `feat(combat): weapon classes as data`: melee weapons, pistol, SMG, shotgun,
  rifle, sniper, thrown (a grenade, a petrol bomb); recoil, spread, reload and range in
  JSON, checked by the validator.
- 2.6 ✅ `feat(people): under fire`: a gun held on someone puts their hands up, the others
  run and phone it in, and someone shot goes down and stays down (decision 2). Some of a
  gang and whoever holds up a passer-by are armed, and fight with `core/gunman.gd`.
  Carried openly it is minded before it is up: they back off, run, film or phone
  (`content/base/reactions/gun_out.json`).
- 2.7 ✅ `feat(combat): people who shoot back`: how anyone armed fights, for police,
  gangs and jobs alike (`core/gunman.gd`): they aim, take cover behind what there is,
  go round to your side, press forward and run when hurt.
- 2.8 ✅ `feat(police): armed response`: arrest at gunpoint at one star, fire at three,
  but not on someone who stands still with empty hands. An officer knocked off their feet loses the weapon, and has only their fists after.
  (Body armour for you in five weights: ✅.)
- 2.9 ✅ `feat(combat): cover`: down behind whatever is there, or with your back to a
  wall; along it, up over it or out past its end to aim, blind fire. (The crouch pose
  came with the poses.)
- 2.10 ✅ `feat(combat): shooting from the saddle`: one-handed guns and what is thrown,
  from two wheels, a boat, a helicopter's door and out of a car's windows
  (`core/car_window.gd`: where a seat can point at all, the same for you, officers, gangs
  and friends; `core/drive_by.gd`: you; `core/car_gunner.gd`: everyone else).
- 2.11 ✅ `feat(vehicles): bullets and cars`: tyres burst, a holed tank leaks and the
  trail burns, glass breaks, and whoever sits behind it is hit.
- 2.12 ✅ `feat(combat): fists grown up`: a combo, dodge, counter, a blow from behind,
  and something to swing; squaring up to one of several, and a last blow of its own
  (`core/brawl.gd`).
- 2.13 ✅ `feat(combat): fitted weapons`: attachments as data
  (`content/base/attachments/`), fitted at the gun store's bench (`core/gun_bench.gd`), an
  eighth class that lobs, charges that stick, petrol to pour.
- 2.14 ✅ `feat(combat): who comes after you by car`: a gang you hurt, or a mission
  (`core/hunters.gd`, `core/car_crew.gd`), with the driving of a patrol car on a chase.

Loop test: buy a pistol, be shot at from cover, shoot out a tyre.

### M3 · The chase

The benchmark's signature is police who work by line of sight and a hide-and-seek
phase. This milestone takes rows 18 to 20 to 3.

- 3.1 ✅ `feat(police): cones and the search`: officers see by a cone (`Wanted.SIGHT`:
  half-angle and reach for an officer on foot and for a patrol car's crew; night and
  `Weather.sight()` shorten the reach), plus anyone within 3 m whichever way they face.
  The same rule decides whether an officer saw a crime. Out of every cone the police
  know only where you were last seen: officers on foot go there, then from spot to spot
  in a circle round it that grows the longer you stay unseen (`search_radius`), turning
  to look round at each; patrol cars search round it as before. The minimap draws each
  officer's cone, and out of sight the circle and a marker at its centre.
- 3.2 ✅ `feat(police): a description, not a homing signal`: the police look for what
  was seen (`core/description.gd`: your shirt, on foot or in which vehicle, its
  colour), put together from what each witness told and brought up to date while an
  officer has you in view. An officer who sees you again has to make sure (0.5 s beside
  you, 2 s at the end of their sight, twice that when only half of it fits). Told of a
  car they pass over people on foot more than 40 m from it, and the other way round.
  Change shirt or vehicle out of their sight and after 5 s a star goes; do it in front
  of them and they know the new one. A car you took is reported stolen after a minute
  and then known to every officer. The radio says what they know.
- 3.3 ✅ `feat(crime): crimes as data`: `core/crimes.gd` says for each crime its heat,
  from how far a bystander reports it and an officer hears it. New: stealing a parked
  car, ramming cars and street furniture, speeding and running a red light in front of
  an officer, hit and run. The nearest two who saw it get clear (4 s), then phone (6 s);
  come near and they run on and phone from further off, knock them down and they tell
  nobody. Shoplifting, trespass and gunfire are a line each once there are goods on
  shelves (5.x), zones (3.9) and guns (M2).
- 3.4 ✅ `feat(police): roadblocks`: `core/response.gd` says what each star sends and
  when. Two stars bring another patrol car, three two of them and a roadblock
  (`core/roadblock.gd`): cars across the road, straight on by the lanes from where you
  are really going, with a gap a car fits through on one side and spikes before the
  rest. It goes once you are past it and nobody looks. Patrol cars with you in front of
  them take a place round you, behind, beside and from three stars ahead
  (`core/pursuit.gd`); they do not ram, keep off where people stand, and go no further
  from the lanes than the verge.
- 3.5 ✅ `feat(police): an eye in the sky`: at three stars a helicopter flies in and
  circles you, or the search area with its searchlight at night (`core/spotter.gd`). It
  sees 105 m along the ground; walls, bridges, roofs and tree crowns hide you. It has
  fuel for 80 s, then another comes after a while. It flies by the model of 8.1.
- 3.6 ✅ `feat(police): tactical teams`: at four stars a van with four people in helmets
  and vests, with submachine guns, who take half as much again to put down.
- 3.7 ✅ `feat(police): five stars`: an armoured truck and a second helicopter; officers
  see a quarter further, and people in the street who see you say where you are.
- 3.8 ✅ `feat(vehicles): paint shop`: `core/paint_shop.gd`. Another colour, other plates
  and no dents for $200, unless an officer sees you or the bay: then the shutter stays
  up. The car is no longer the one they look for, nor one that is reported stolen.
- 3.9 ✅ `feat(world): places you may not be`: `world.yards` levels a place beside a
  road, `world.zones` fences it (`core/zones.gd`): a base (three stars, a tactical team,
  a helicopter to get out with) and a customs yard (two stars). The guard warns you at
  the gate, you have 7 s inside, then it counts. An airport apron joined with 8.2.
- 3.10 ✅ `feat(police): what a bust costs`: the car you were in is towed to the kerb by
  the station and is yours again for $150 (`core/impound.gd`); weapons, rounds and
  armour are taken.
- 3.11 ✅ `feat(police): the law off the streets`: a patrol car on the roads between
  towns, an officer in the town you are in, a boat for whoever is wanted at sea.

Loop test: three stars downtown, a roadblock run, a car swap in an alley, clear.

### M4 · Cars worth stealing

- 4.1 ◆ `feat(vehicles): handling`: velocity as a vector with grip per axle; mass,
  drive bias, a traction curve, the handbrake, slides on wet roads; a handling block
  in the vehicle's JSON. Every existing test about speed must still hold.
  - 4.1a ✅ `feat(vehicles): handling`: a vehicle on wheels keeps its speed along the
    nose and now also its slip sideways (`core/vehicle_handling.gd`). Each axle carries
    its share of the weight and has a grip it shares between pushing and holding (a
    friction circle, with traction control, anti-lock brakes and stability control as a
    new car has them): the front decides how sharp it turns at speed (it runs wide past
    that), the rear whether the tail follows. The handbrake locks the rear: the back
    steps out, the car pivots on its front wheels and leaves rubber on the road, and the
    slide is yours to catch. A wet road scales every grip. Straight-line speed is as it
    was, to the hundredth.
  - 4.1b ✅: gears as a list of shares of the top speed, and the engine's note through
    them (`core/vehicle_gears.gd`); weight, so that a bus pushes a scooter aside, for a
    car you drive and one in the traffic alike (`core/vehicle_contact.gd`); a car takes
    up a turn as fast as its `turn_in` lets it. Two vehicles that meet are only ever
    parted along the ground.
- 4.2 ✅ `feat(vehicles): classes as data`: sedan, supercar, muscle, SUV, van, truck and
  bus next to the four there were, each with its own shape, weight, gears and handling.
  Which are on the streets is the region's `traffic.variants`.
- 4.3 ✅ `feat(vehicles): two wheels`: motorbike and bicycle; they lean by speed and turn,
  hold run and the front comes up (too long and you go over), a slide too far throws the
  rider, and pedalling costs energy.
- 4.4 ✅ `feat(vehicles): seats and passengers`: whoever is in a car is drawn in their
  seat; ride a taxi (hail one, or a taxi app; pay on arrival; skip the ride) and a
  bus; shoot from a car's window.
  - 4.4a ✅: drivers and you are drawn in the seat; a taxi to wave down, ride in, pay or
    skip (`core/taxi_ride.gd`). Shooting from the window came with 2.10.
  - 4.4b ✅: buses that go round on lines of their own (`world.buses`, `core/buses.gd`),
    with stops, people who wait and get on, and you aboard by the code of the trains.
- 4.5 ✅ `feat(vehicles): damage you can see`: dents pushed into the car's own mesh where
  it was hit, bumpers, bonnet and doors that come off, burst tyres driven on the rim, a
  holed tank with a trail that burns, broken glass and lamps (`core/vehicle_body.gd`,
  `core/vehicle_wear.gd`, `core/fuel_trail.gd`).
- 4.6 ✅ `feat(vehicles): the workshop`: engine, brakes, tyres and armour as parts in
  `content/base/workshop.json`, fitted by whoever stands at the landmark `garage`.
- 4.7 ◆ `feat(vehicles): yours`: buy one (a dealer app), keep it in a garage, and buy
  it back from the impound after a bust.
  - 4.7a ✅: a dealer at the landmark `dealer` sells what has a `price`; what you bought
    nobody takes back while you sleep (`core/car_trade.gd`).
- 4.8 ✅ `feat(audio): radio`: four stations, a dial, hosts whose lines follow what you
  did. The music is made by `tools/make_radio.py`, eight pieces of 72 to 84 s, and is
  fetched after the start on the web (5 MB that the first download does not have).
- 4.9 ✅ `feat(camera): more ways to look`: first person on foot and at the wheel, a
  cinematic camera, a look behind. The inside of a car is measured from its shell.
- 4.10 `feat(vehicles): work trucks`: a tow truck with a hook; trailers.

Loop test: steal a sports car, slide it round a wet corner on the handbrake, respray
it, park it at home.

### M5 · Jobs with a plan

- 5.1 ✅ `feat(missions): objectives as data`: one list of steps (`core/objective.gd`)
  under the delivery, the taxi fare and every mission. A mission is a JSON file of
  16 kinds of step (`core/mission_steps.gd`), which says places by what they are near.
  Checkpoints, retry, let go after three failures. The validator knows every field.
- 5.2 ✅ `feat(crime): robberies` (item 9): `core/robbery.gd` for the tills and
  `core/cash_van.gd` for the van. How a clerk takes it goes by the shop and the day.
- 5.3 ✅ `feat(missions): people with work for you`: people are files, with a letter for
  the map and their hours. One story of 13 missions with two ways through the middle
  and two endings, and three side stories.
- 5.4 ✅ `feat(missions): staged scenes`: `core/scene_player.gd`: shots, marks, poses,
  walks and lines in the frame of one place, skipped with a press.
- 5.5 ✅ `feat(buildings): interiors as data`: `core/interior.gd` furnishes a hall the
  city leaves behind a facade; the bank is the first, with a vault. Later 28 more kinds,
  entered straight from the street (`core/rooms.gd`, `core/room.gd`), and what one does
  in them (`core/indoors.gd`).
- 5.6 ✅ `feat(people): allies`: people on your side who follow, ride along, wait and
  shoot (`core/cast_member.gd`, with `core/gunman.gd`).
- 5.7 ◆ ✅ `feat(crime): heists` (item 10): BOX 212, from the board in the garage to the
  split. Skill is how long the lock takes and which car waits; a cut is a cut.
- 5.8 ✅ `feat(economy): property`: `core/businesses.gd`, seven shops.
- 5.9 ✅ `feat(economy): the market`: `core/market.gd`. The same hours bring the same
  prices, played through or slept through.
- 5.10 ✅ `feat(phone): calls, messages and a camera`: an app is a script
  (`core/phone_app.gd`).
- 5.11 ✅ `feat(missions): replay and medals`: from the phone, for a tenth of the money.

Loop test: a three-step heist from the board to the split, failed once on purpose and
resumed from its checkpoint.

### M6 · A city that answers back

- 6.1 ✅ `feat(people): something to do`: scenarios as data (`content/**/scenarios`,
  `core/scenarios.gd`): sit, queue, talk, lean, phone, sweep, jog, wait for a bus, dance,
  sunbathe, fish, by place, hour, weather and district. People leave their round for one
  and go back to it; whoever nobody can see is at it already. Some have a dog.
- 6.2 ✅ `feat(people): they noticed`: reactions as data (`content/**/reactions`,
  `core/reactions.gd`): who does what on seeing what, by temper and distance. Three
  seconds of film and the police know what you look like. A bump is answered, a second
  argued about, a third fought over. No line is said again for minutes.
- 6.3 ✅ `feat(traffic): drivers`: every driver keeps a gap by speed, goes round a car that
  stands or crawls when the other side is free, backs off first where there is no room to
  swing out, makes room for a siren, drives for it (or runs) when shots fall, and comes
  after you for a dent if they are the kind (`core/driver_mind.gd`). A queue that waits
  for itself lets one go; one nobody sees is taken off the road. An empty car nobody can
  get round is shouldered over to the side in the end.
- 6.4 ✅ `feat(world): emergency services` (`core/emergency.gd`): an ambulance for the
  hurt, a fire truck for fires, sent for by phone, by the lanes, with a crew who get out.
- 6.5 ✅ `feat(world): random events` (item 12; `content/**/events`,
  `core/random_events.gd`): thirteen kinds to start, with a blue or red dot. Since then
  stories with several ends and something left of each (`core/aftermath.gd`).
- 6.6 `feat(world): events calendar` (item 13): festivals and markets on dates, in
  their season and weather.
- 6.7 ✅ `feat(world): factions` (`content/**/gangs`, `core/gangs.gd`): gangs with turf
  who warn you off and stand up for their own; a standing with each, in the save.
- 6.8 ✅ `feat(world): wildlife` (`core/wildlife.gd`, `animal.gd`, `content/**/animals`):
  twenty kinds, each one skinned mesh and one draw, brought out and taken in where you
  do not see it, as many as the device has room for. `tools/draw_animals.py` draws one
  without the game.
- 6.9 ✅ `feat(life): hunting` (`core/hunting.gd`, `ranger_hut.gd`, `animal_signs.gd`): by
  picture and by rifle, a licence, seasons, tracks, wind, trophies and a journal.
- 6.10 `feat(buildings): more doors open`: bar, cinema, station, on 5.5.

Loop test: a fender-bender event with bystanders filming, an ambulance, and a driver
who gets out to argue.

### M7 · Up, down and under

- 7.1 ✅ `feat(people): climbing`: vault, climb a ledge, hang, ladders (the pier has one).
  Found by rays against the shapes there are, so whatever is built can be climbed.
- 7.2 ✅ `feat(people): stealth`: noise, sight, a takedown from behind.
- 7.3 ✅ `feat(world): under the surface`: diving, breath, and things on the sea floor
  worth going down for.
- 7.4 ✅ `feat(sea): boats that behave`: a swell the water is drawn with and every hull rides;
  six classes and a submarine as data (`"hull"`, `core/boat.gd`), at the marina, the quay and
  the pier (`world.harbour`), and some that go about by the hour; reefs, shoals and wrecks
  (`world.sea_sites`), a net to bring things up in and a dive shop that buys them.
- 7.5 ✅ `feat(world): a railway`: a double track laid by the road network's rules
  (`world.railway`, `core/rail_line.gd`), on viaducts, over and across roads, with stations
  at the city and in five towns and villages. Marlow Springs, too far up, has the bus.
- 7.6 ✅ `feat(world): trains you can ride`: a train is a number on a timetable
  (`core/timetable.gd`) until you are near, then three cars with doors, people and weight
  (`core/railway.gd`, `core/train.gd`); you aboard are `core/transit.gd`.

Loop test: climb onto a roof, drop to a ledge unseen, dive off a pier to a wreck.

### M8 · Air

- 8.1 ✅ `feat(vehicles): helicopters`: `core/helicopter.gd`. One rotor that pushes along
  its mast: lift, tilt, drag that sets the top speed, inertia, a cushion of air near the
  ground, and a rotor that takes 2.6 s to wind up. You fly it from a pad out of town with
  the stick and two more actions (up, down), and can land it, hit a wall or lose it in
  the sea; the spotter of 3.5 flies by the same three controls.
- 8.2 ✅ `feat(vehicles): planes`: `core/plane.gd`. Lift by speed and the angle the wings
  meet the air at, so a take-off run, a stall, a glide and a turn that costs speed all
  follow; hands off, it flies on level. Three classes as data ("plane" in a vehicle), one
  on floats, one with two engines. `core/airfield.gd`: a runway on land levelled out into
  the bay, a clubhouse, a jetty, an unfinished bridge to fly under, a plane that goes over
  by itself; the apron next door with its hangars is a restricted zone (3.9).
- 8.3 ✅ `feat(people): parachute`: `core/parachute.gd`, `core/canopy.gd`. A flare is the
  speed it had turned into lift, not a button.
- 8.4 ✅ `feat(missions): flight school`: `core/flight_school.gd`, `core/lesson_steps.gd`.
  Lessons are data, their steps those of an objective; one number each says the medal. A
  craft broken in one costs the lesson and nothing else.

Loop test: take off, fly under a bridge, jump, land by parachute on the pier.

### M9 · Things to be good at

- 9.1 ✅ `feat(people): skills that grow by doing`: stamina by distance, strength by
  blows landed, driving, flying, shooting, breath.
- 9.2 ✅ `feat(people): a special ability`: time slowed for a few seconds, on foot or at
  the wheel, refilled by playing well.
- 9.3 ✅ `feat(games): races`: `core/races.gd`, eleven files in `content/regions/bayport/races/`
  (docs/games.md). The course is laid from named places by street, over land or over water;
  rivals follow it by their own judgement, not on the lanes. None in the air yet.
- 9.4 ✅ `feat(games): shooting range`: `core/shooting_range.gd`, out of town. Five courses,
  medals per weapon class, and rounds of that class cheaper for each medal.
- 9.5 ◆ ✅ `feat(games): pastimes`: darts, hoops, arm wrestling, fishing and golf, each a
  script on `core/pastime.gd` played with the attack button, the stick and looking about;
  the triathlon (swim, cycle, run) is one of the races.
- 9.6 ✅ `feat(games): things to find`: `core/finds.gd` (three sets, 82 places),
  `core/stunt_jumps.gd` (twelve ramps), and `core/completion.gd`, which sums what every
  system says of itself.
- 9.7 `feat(tools): cheats`.
- 9.8 `feat(tools): director mode`: set the hour, the weather, the density, who you
  are.
- 9.9 `feat(tools): replays`.
- 9.10 ◆ ✅ `feat(leads): a second protagonist`: `core/leads.gd` holds whoever you are not,
  `core/lead_flight.gd` is the way over, `core/lead_ride.gd` being driven by the other.
  Who they are is `content/regions/bayport/leads/` (decision 3).

Loop test: win a race, switch protagonist, find the first one where their day took
them.

### Track A · Models and animation (items 14 and 15)

Runs beside the milestones from M2 on, since it changes how things look and not what
the rules are. Cover (2.9) and climbing (7.1) read far better with it.

- A1 `feat(models): .glb support with polygon budgets` (item 14).
- A2 ◆ `feat(people): character models and animations` (item 15).
- A3 ✅ `feat(people): bodies that fall`: limbs that swing, fold and lie on what is there, in
  place of a stiff figure (`core/limp.gd`: fourteen points and the lengths between them, not
  the engine's ragdolls). The throw itself is still R5's. Animals fall by the same steps and
  joints of their own (`core/limp_animal.gd`).
- A4 ✅ `feat(economy): looks`: clothes by part, hair, beards, tattoos (`core/clothes.gd`,
  chosen before a mirror: `core/dressing.gd`).

### Track C · Community (items 16 to 18)

- C1 `docs: contributing guide and templates` (item 16).
- C2 `feat(tools): OpenStreetMap import` (item 17).
- C3 `feat(save): world export and import` (item 18).
- C4 `docs: writing missions and scenarios`: missions ✅ (`docs/missions.md`), scenarios
  once 6.1 exists.

**Size.** 96 lines here, and the 10 marked ◆ are several PRs each. Phase R so far ran at
about three lines per working session, so this is on the order of 150 PRs. That is an
extrapolation, not a schedule.

## 7. The second layer: what GTA VI changed

Released 19 November 2026. What follows is from press coverage and one full review,
not from playing it, and is marked where thin. Several of its changes point the way
Openville's pillars already do, so where its rule is the better target it is the one
planned above.

| Reported in GTA VI | Here | Where |
|---|---|---|
| Police work from a description built from witnesses, cameras and alarms; changing clothes or car drops leads | planned as the default design | 3.2, 3.3 |
| Limited weapons on the body, the rest in a trunk or locker (the count of two long guns and two pistols is from preview coverage only) | planned; it is pillar 2, "one thing in your hands, visible" | 2.4 |
| Fuel as a resource | already here since Phase B | – |
| Phone apps in place of websites | already the direction | 4.4, 4.7 |
| Car theft gated by the car's security | R6 starts it | R6 |
| Stores and banks robbed without a mission, with cooldowns | stores and a van are here (5.2); the bank only by its mission | 5.2 |
| 15 save slots and an autosave | eight and an autosave | 1.3 |
| Two protagonists who can act together: the partner drives, covers you or waits with the car | done, on top of allies: `core/company.gd`, `core/lead_ride.gd`; one mission so far lets you change over in the middle of it (`"both"`) | 9.10, 5.6 |
| A criminal reputation that changes how people react | stretch | 6.7 |
| Weather that differs by district | stretch; `Weather` is one state today | – |
| About 600,000 pedestrian animations | not matchable; see section 2 | – |

## 8. Budgets

Pillar 5 stays: a MacBook Air M1 at 60 frames a second on High, a browser or a
mid-range phone at 30 on Low. A feature that can't fit degrades on Low (fewer people,
shorter sight) before the platform is dropped. Each PR's perf note is checked against
these, measured alone.

| | Today | Budget at parity |
|---|---|---|
| People awake around you | 24 in the city (40 to 85 % of them out on the three lowest steps), 10 to 12 of them awake where the game starts; each is one draw (1.4), and one more in each shadow map they are in | 60 on High, 30 on Low |
| Vehicles moving around you | 22 (40 to 85 % on the three lowest steps) | 40 on High, 20 on Low |
| Draw calls, the fixed street shots | 1,515 and 2,009 | at most 2,500 |
| The same on a browser's step, `street` and `street_corner` of `tests/look.gd` | 115 and 97 calls, 0.39 and 0.42 million triangles with people and traffic | at most 300 calls and 0.5 million triangles in any street |
| Player's own physics step | about 60 µs on foot | at most 250 µs |
| A driven car's physics step | about 110 µs | at most 400 µs |
| Everyone's thinking, per frame (traffic, people, you) | 0.65 ms, with 22 vehicles and 11 people awake | at most 2.0 ms with 40 and 60 |
| The web build's first download, compressed | 12.3 MB: engine 10.1, the game 2.1, its script 0.07 (42.4 MB unpacked) | at most 14 MB before you can play; radio (4.8) and models (A1) are fetched after that |
| Save file | under 1 KB | under 50 KB |

How much is drawn, and how many are out, follows the device: the steps are the table at
the top of `core/quality.gd`, and the game moves along it by how long its frames take. The
web build is weighed by every run of `Web build` (`tools/weigh_web.py`), as it is and
compressed as a server sends it. The engine is 82 % of it and comes ready made, so what
is ours to keep small is the game's own part. After the first visit nothing is fetched.

**How the times are taken.** In the game in its window, on the machine it is built on
(newer and faster than the MacBook Air M1), alone, with a fixed piece of work, the
yardstick, timed in the same frames. Everyone's thinking is what `tests/thinking.gd`
prints: each car's, each person's and the player's own step, timed inside the game's
frames. The player's step on foot and a driven car's (held at 3 m/s) were taken the
same way, once, by hand for 0.2c: the tool does not drive. How the game is run sets
how fast the machine runs it: the same yardstick takes 82 µs with the frames run back
to back (`--headless --fixed-fps 60`), 180 µs in the window, and 425 µs headless at
the clock's pace, where the process sleeps most of each frame. Until 0.2c the times
here were taken that last way and read twice what a player pays (150 and 200 µs,
1.25 ms). Even in the window the machine runs faster the more the game has to do (the
yardstick is 140 µs with the population at parity), so a time is only compared with
one taken the same way.

The budgets are for the MacBook Air M1, and **nobody has run the tool on one**. By
published single-core scores it is about 1.6 times slower than the machine above, so a
time above counts for about 1.6 times as much against its budget. That is an estimate
twice over: the scores are not this work, and whether an M1 Air also speeds up as the
game gets busier is not known. Whoever has one: `godot --path . -s tests/thinking.gd
-- --cars=26 --road-cars=12 --people=150` prints the thinking line the table needs.

**The thinking budget at parity**, measured in 0.2c by putting that population in (28
cars in the streets, 9 to 12 between towns as they come and go, 150 people of whom 53
to 61 awake): 1.2 ms. A car in the streets costs 21 µs a step, a car between towns 24,
a person awake 5, the player 50; a full 40 and 60 would be about 1.25 ms. Times 1.6
that is at the line for the M1 Air, with nothing to spare. The engine's stepping of
every other node (the other scripts, and its own: sounds, the camera) takes 0.25 ms
more, which is a ceiling on the rest of the scripting and not a count of it.

Line 0.1 gave 40, 60 and 16 µs a head and 2.9 ms at parity, and from that "a car has
to cost half before there are twice as many". Those were headless times, and the
conclusion falls with them. What 0.2c was to build would not have got there either. A
car's step is flat: finding who is in its way is 6 of the 21 µs, and the question about
the cars ahead is under half of that. Measured by taking things out:

| With the population at parity | A car in the streets | Everyone's thinking |
|---|---|---|
| As it is | 21 µs | 1.2 ms |
| No car asks which cars are ahead (the most "the car ahead in its lane" could save) | 18.5 µs | 1.1 ms |
| A car looks ahead (who is in the way, the light, its turn signal) every third step | 15 µs | 1.0 ms |

The last is the lever to pull if a measurement on the M1 Air asks for one: it changes
how traffic drives (a car reacts up to two steps later), so it is not done on an
estimate. 1.6, where the numbers go up, measures with the tool first.

## 9. Decisions taken by default

The work does not wait on these, but each can be overturned before the PR named.

1. **Weapons are carried visibly and limited** (2.4), not all at once in a wheel. It
   follows pillar 2 and is where the genre went.
2. **Someone shot goes down and stays down until nobody is looking**, then is gone;
   an ambulance may come first (6.4). No blood, as the design rules say.
3. **One protagonist until M9**, and from then on two (9.10). A mission belongs to one of
   them (`lead`, the first where it does not say).
4. **Five stars brings the military**, as item 11 says, although the benchmark never
   sends it.
5. **The city grew in one step** (1.5), to 16×26 blocks: once it is streamed, how long it
   is costs next to nothing. Streets bend; none runs across the grid.
6. **Not planned**: strip clubs, sex work and drug dealing as activities. Bars are
   fine.
7. **Multiplayer stays out**, as in `roadmap-a-d.md`.
8. **Order of M3 and M4** can swap: the chase first if crime is the priority, cars
   first if driving feel is.
9. **R6 moves behind three foundation lines** (0.1 to 0.3). Phase R's order was R5,
   R6, R7, R8; building doors on a driver who is deleted with the car would be built
   twice.

## 10. How progress is measured

- The scorecard in section 3 is edited by the PR that moves a row, with the test that
  justifies the new score.
- A milestone is done when its loop test passes in CI and every row it names reads 2.
- The total is the one number: 141 of 186 today (32 when this plan was written). Every row at 2 is 124, and the ten
  core rows at 3 make parity 134 or more.

## References

Benchmark facts were gathered on 2026-12-06 from pages that were read, not from
memory. The main fan wiki and most review sites refused automated reading, so most
come from the independent gta.wiki and Wikipedia; treat a single number as
approximate.

- GTA V overview, editions, radio: https://en.wikipedia.org/wiki/Grand_Theft_Auto_V
- Wanted level: https://gta.wiki/w/Wanted_Level_in_GTA_V
- Skills: https://gta.wiki/w/Skills_in_GTA_V
- Health and armour: https://gta.wiki/w/Health, https://gta.wiki/w/Body_Armor
- Weapons, weapon wheel, stores: https://gta.wiki/w/Weapons_in_GTA_V,
  https://gta.wiki/w/Weapon_Wheel, https://gta.wiki/w/Ammu-Nation_(HD_Universe)
- Cover, drive-by: https://gta.wiki/w/Cover_System, https://gta.wiki/w/Drive-By_Shooting
- Vehicles and handling fields: https://gta.wiki/w/Vehicles_in_GTA_V,
  https://gtamods.com/wiki/Handling.meta
- Vehicle damage: https://www.grandtheftwiki.com/Vehicle_Damage
- Pedestrians, wildlife, gangs: https://gta.wiki/w/Pedestrians, https://gta.wiki/w/Wildlife,
  https://gta.wiki/w/Gangs_in_GTA_V
- Population by time slot: https://red-ita.gitbook.io/learn-more/popcycle.dat
- Missions, heists, crew: https://gta.wiki/w/Missions_in_GTA_V,
  https://gta.wiki/w/Heists_in_GTA_V, https://gta.wiki/w/Heist_Crew_Members_in_GTA_V
- Side missions, random events, completion: https://gta.wiki/w/Strangers_and_Freaks_in_GTA_V,
  https://gta.wiki/w/Random_Events_in_GTA_V, https://gta.wiki/w/100%25_Completion_in_GTA_V
- Properties, robberies, time, weather: https://gta.wiki/w/Properties_in_GTA_V,
  https://gta.wiki/w/Robberies, https://gta.wiki/w/Time, https://gta.wiki/w/Weather
- GTA VI: https://en.wikipedia.org/wiki/Grand_Theft_Auto_VI,
  https://www.thegamer.com/grand-theft-auto-6-review/,
  https://www.gamesradar.com/games/grand-theft-auto/gta-6-wanted-system-goes-up-to-6-stars-and-lets-police-track-your-face-your-clothes-and-your-car/,
  https://www.engadget.com/2322564/gta-6-wanted-level-star-system-details/
