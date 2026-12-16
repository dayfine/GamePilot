# Waypoint movement (draft 1, 2026-12-01)

How a program moves the player from one map point to the next through waypoints, by any of a game's
move methods, instead of writing each leg as a heading and a time. It extends
[SwSh-Movement.md](swsh/SwSh-Movement.md), whose three layers it keeps: nav is the route, control is what
is sent, physics is how the game answers.

## What there is today

PLZA's Wild Zone 1 already walks this way: open the full map, read the player's pin, face the
bearing to the next waypoint, hold the stick for the distance at 7 map px/s, read the pin again,
correct up to twice (`Map_walk`, over the planner `Map_leg`). Every other stick walk, in PLZA, SwSh
and SV, is a list of `(heading, ms)` legs written by hand.

The planner is moved to `src/engine/stick_walk` as `Stick_walk.Map_leg`, unchanged except that
PLZA's fixed speed and thresholds now come from a physics record. PLZA's `Map_leg` is that planner
at PLZA's walk physics (7.0 px/s, there within 6, two corrections), so its walks and replays do not
change.

The map points of those walks are plan data: 03.10's and 03.11's `catch_in_zone` hold their routes
to the catch spots (the road entry then the 100 spot; the 80 spot) as a `route` (below). Wild Zone
1's way out (`run_out_of_zone_1`) stays in code: its points are chosen from the pin read (the gate
alone when the player is on its line, else the run-up first), and it is run with B held at walk
physics, not a measured run. Taunie's rocks stay in code too, as the start check's point, not a
walk's.

## How a plan writes a route

A route sits in an event's args where `legs` would, read by the engine's
`Engine_plan_format.Waypoint_route_decode`:

```json
"by": "walk",
"route": [
  {"name": "the road entry", "to": [456, 231]},
  {"name": "the 100 spot", "to": [442, 227], "radius": 12}
]
```

- `route`: one or more waypoints, walked in order. Each has a `name` (in logs and failures), `to`,
  the map point `[x, y]` in the game's map units (whole or decimal), and an optional stop `radius`
  (0 when left out: only the physics' `arrive_within`). A game may read fields of its own (SV:
  `confirm`, `steady` and `aim`, below); any other field is an error.
- `by`: the move method of the whole route, `walk` (when left out), `run`, `ride`, `ride_dash`,
  `glide` or `fly`. The decoder reads any of them; a game refuses those it has no physics for
  (PLZA walks a route by `walk` alone until its run's speed is measured).
- The route decodes to a `Stick_walk.Map_leg.waypoint list` and a `Stick_walk.Move_method.t`; the
  event's other args are the action's own (PLZA's `catch_in_zone` keys one route per catch:
  `fourth_species`, `fifth_species`).

## The nav interface

A route is a list of waypoints, each a map point (x, y) in the game's map units with a name and a
stop radius, walked by one move method:

- **Go to a point**: read the position; within the physics' `arrive_within`, or within the stop
  radius without falling short along the last leg's way, it is there. Otherwise plan a move, make
  it, read again.
- **A move method** is `Walk`, `Run`, `Ride`, `Ride_dash`, `Glide` (a glide or a hover) or `Fly`
  (`Stick_walk.Move_method`). A game offers only the methods it has.
- The verdicts are the planner's: `Arrived`, `Walk { heading; hold_ms; correction }`, `Read_again`
  (no position this time), `Off_target` (still off after the corrections), `Pin_not_read` (no
  position twice). The game's walker turns the last two into its failure causes.

Nav never sends inputs and names no game. The game supplies the position reader, the map, the
waypoints and a physics value for each method it uses.

## Physics, per game and method

`Stick_walk.Move_physics.t` is what the planner reads:

| Field | What it is | PLZA walk |
|---|---|---|
| `speed` | map units a second with the stick held; a hold is distance over speed | 7.0 (median of 35 legs 6.9, long ones 7.0) |
| `arrive_within` | a read this close is there: the reader's precision | 6 |
| `corrections` | walks after the first before `Off_target`: how far the game drifts | 2 |

Each number is measured on the console per game and method, and its measurement is written beside
the value, as FRLG's `Move_mechanics` does for tile games. Speed is measured as SwSh-Movement
section 4 says: one leg between two anchors, ten times, distance over time.

Beside these, each method has an input recipe and turning quirks that the game's control layer
keeps: PLZA's run is B held with the stick, its hold the walk time over 1.65 (`Walk_inputs`); its
face is the L recentre then `Face_heading` (a 150 ms tilt turns within 2 degrees; 5 degrees
overshoots to 10). These join the record when control moves to the engine (SwSh-Movement's
`Stick_motion`), not before: the planner does not read them.

## Ground methods share one loop

Walk, run, ride and ride dash are the same loop with a different physics value: bearing to the
waypoint, face it, hold for distance over speed, re-read, correct. Only the speed (and, in control,
the button held) changes. A run that PLZA plans today at walk speed and sends with B, its hold
divided by 1.65, becomes a `Run` physics of 11.55 px/s once that is measured, not computed.

Glide (or hover) is stick-steered too, so it uses the same loop with its own physics record: its
speed through the air, and a radius wide enough for a landing that is not a stop. Where a glide
also descends, its range is a limit the route respects, not something the planner computes.

## Fly is a different kind

Fly is not steered: the program opens the fly map and picks a destination, and the game puts the
player there. It shares the nav interface (a waypoint, and a position read after to confirm
arrival) but plans no leg and holds no stick. `Move_method.steering` says which kind a method is:
`Stick` for every method but `Fly`, which is `Fly_map`. Its implementation, a game's fly-map cursor
and destination list, comes with the first program that flies.

## How SV plugs in

- **Position**: SV's full map is north-up and pans to keep the player in its centre. So the
  position is where the visible map sits in a stitched reference of the whole map at one zoom: match
  the frame against the reference, and the player is the match's offset plus the centre. That
  reader is being built in its own PR; its output is a `Stick_walk.Map_leg.point` in the
  reference's pixels.
- **Heading**: when the minimap's N reads, a planned `Walk { heading; hold_ms }` points the left
  stick at `heading - camera` clockwise of the camera's forward (`Camera_stick`) without turning
  the camera; when N does not read, it falls back to `Camera_turn.face ~heading_deg:heading` then
  the stick held straight forward (`stick_deg = 0`). Step-asides (`Sidestep`, `Restart_step`) and
  long dashes (`Long_dash`) steer the same way.
- **Physics**: SV's walk, run and ride speeds in reference pixels a second, measured between two
  readable points.
- **Stated start**: an SV route may set `"start": [x, y]`, its checkpoint's save spot. Before it
  moves, the walk wants two agreeing minimap reads within 30 px of it, else one map check, else it
  fails `off_start`. Where the position cannot be read at the start (icons over the minimap, a cave
  roof), `"start_unread": true` beside the start skips that first read: the walk aims its first
  move from the stated start, and its later reads or a confirm waypoint prove the place.
- **Confirm waypoints**: an SV waypoint may set `"confirm": true` for a high-risk spot, such as the
  foot of a ramp under a cliff (`Confirm_arrival`). Each hold into it goes at most 2000 ms, then
  reads. The walk never arrives there on an estimate. An arrival on a trusted read stands on two
  more agreeing minimap reads inside the radius, without opening the map. Otherwise (an estimate,
  no pair, a pair outside the radius) it takes a map check within 60 px of the pin and goes on
  from its read; if the map doesn't read, two agreeing minimap reads stand instead. After three
  rounds with neither, the walk fails `waypoint_unconfirmed`.
- **Dash on long moves**: a ride's route may set `"dash_from_px": N` (minimap px; left out, every
  move rides). A move of N px or more dashes (`Long_dash`): the stick forward 400 ms, then the left
  stick clicked and held with it, as the fork charges Orthworm (PokemonSV_AutoStory_Segment_24.cpp).
  Its hold is the same distance at the dash's speed (20 px/s, a guess until measured); shorter
  moves ride. Choosing which moves dash is GamePilot's own, because the fork's walks never
  dash. The game drops the dash when the stick is let go (the fork clicks again after every stop),
  so every dashing hold clicks again, including one after a battle. It needs the Dash ability
  (`Ability_gate`).
- **Stated ride speed**: a route by `ride` may set `"ride_speed": N` (minimap px per second; left
  out, a ride's usual speed from **Physics**). Every hold of the route that is sized from a
  distance then goes at N px/s, and so does its reckoning: the steered runs, the held walks (to a
  first point with no read, onto a run's last point, after a lost ride) and the aim holds, one
  point's or a run's. A steady stretch keeps its own speed. It is for ground where the mount is
  slower or faster than usual and a hold is sized from a distance alone, as an aim point's is. A
  dash goes at its own speed, so the field is refused by `dash` and beside `dash_from_px`, as it
  is on foot and on a walk with no route.

- **Steady stretches**: on a ride, an SV waypoint may set `"steady": true` when the leg into it
  runs along a narrow stretch, such as a ridge over the sea, where minimap and map reads jump
  25 to 100 px and a long hold from a bad one rides into the water (`Steady_ride`). A run of
  steady waypoints is not steered: the ride stands and reads until two reads agree, each near the
  route's line, not in the sea by the map's reference (`Map_ground` decides land or sea), and no
  farther from the last fix than the holds since could carry the ride plus 10 px (a read
  farther than that is a misread, even on the line); a map check counts as one read and is
  refused the same way. From that fix it aims a short step
  ahead on the line, never past the next point, and holds the left stick at a reduced tilt,
  pointed at the target relative to the camera's heading, as a player would: the camera stays
  put, and turns toward the target only when the minimap's N does not read. A steady point is
  passed within its own small radius. A hold whose fix lies where it began was blocked (a
  signpost, a rock): the ride steps aside, left and right in turn, and fails `steady_blocked`
  after a few blocked holds in a row. When no two reads agree after a hold, it takes up to three
  short blind steps from the reckoned position, each of at most 10 px, reading after each; only
  then does it fail `steady_no_fix`. The first fix, and the fix after a wild battle, take no
  blind step: they fail `steady_no_fix` at once. Holds are sized at the ride's speed at the
  reduced tilt, the median measured, and cover at most 15 px each.

- **Aim waypoints**: on a ride, an SV waypoint may set `"aim": true` where position reads cannot
  steer the leg into it, such as a cave, whose minimap shows the ground above. The leg is one
  straight hold from the last known position (the walk's `start`, or the last confirmed point),
  sized by the ride's speed, with no read during it and no correction after it. An aim point with
  `"confirm": true` is checked once the hold ends by a map check, never the minimap, searched
  from the leg's start to its pin (then 120 px around the start). A read within the point's
  radius (12 px at least) of the pin arrives, and the next leg aims from it. A read farther off
  aims at the pin again from the read; one under 4 px from the hold's start is a ride held
  against a rock, which first backs 20 px toward the point before. After 16 such holds again
  (wild battles count too) the walk fails `aim_not_reached`. A confirm the map does not read is
  taken at the hold's reckoned end, except the route's last, which fails `aim_end_unread`.
  Without a confirm the next leg aims from the pin itself, so a run of aim points drifts until
  one is confirmed. Two or more aim points in a row, up to the first confirm one, are ridden in
  one hold: the camera faces the first leg and the stick turns at each pin, with no stop between
  them, and a hold that is cut resumes at the leg it was cut on. A wild battle that cuts the
  hold is fought, the map is read along the leg (the minimap is not trusted there), and the ride
  aims at the same point from that read. A leg's tries are counted afresh from each aim point
  reached at the end of a hold; a run that is cut keeps counting across the points it passed,
  until a hold of it ends at a point. Aim is refused off a ride (`check_aim`).

## The fallback

Where no map is readable (inside buildings, in scenes, or in a game whose map has no reader yet,
as SwSh's today), a leg stays `(heading_deg, ms)` as written in the plan: SV's `Walk_and_talk` legs, PLZA's
timed legs, SwSh's screen legs. Waypoint legs and timed legs can sit in one route; a timed leg
followed by a read point is how a route gets back onto the map.

## Open questions

1. Whether `corrections` belongs to physics (how far the game drifts) or to the waypoint (how
   precise this stop needs to be). Kept in physics for now, as PLZA has one value for all.
2. Whether a waypoint should name its method, or the route one method for all its waypoints.
   The plan format has one `by` per route for now; a waypoint's own method would be a field
   beside its `to`.
3. The `Glide` physics' shape once a game with a glide is measured.
