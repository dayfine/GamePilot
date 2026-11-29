# Sword/Shield movement for the story MVP (draft, 2026-11-29)

How the player is moved in Sword/Shield (SwSh) for the story to the DLC
(`docs/roadmap/swsh-dlc-access.md`, issue #17), what it shares with PLZA and Octopath 0, and what
the first slice leaves out. There is no SwSh code in GamePilot yet, and no SwSh AutoStory C++ on the
fork to port (only its plan, `docs/design/AutoStory-SwSh-Work-Plan.md`, and upstream #1207's timed
segments as route evidence), so this is new code built on PLZA's ported walk.

Sources are marked: **[repo]** read in this repo's code, **[fork plan]** the fork's work plan, and
**[GK]** general knowledge of SwSh that no file here confirms. Every [GK] line is a thing the first
console checkpoints must confirm, not a fact to build on.

## Answers

1. **Same as PLZA at first: a walk is stick legs `[angle, ms]`, the last leg held until a screen
   event.** The plan format, the slice loop, the end events and the reload-and-retry carry over
   unchanged. What does not carry over is everything PLZA uses to know where it faces: the L camera
   recentre, the minimap arrow and the map pin. SwSh shows none of them [GK], so a SwSh leg's angle
   is relative to the screen, a walk is only ever `steer`, and every walk must end on an event.
2. **Yes: SwSh, PLZA and Octopath 0 are one class, a plane walked by a held direction with no tile
   to read.** Make one game-agnostic stick walk in `src/engine`, but by moving PLZA's walk there
   unchanged, not by designing a new layer. It holds the timed push and its end; the pose stays the
   engine's `Zone_pose`. A position reader with a game-supplied map is a second, later piece
   (PLZA's `Map_leg` is its seed) and is not built until SwSh's Wild Area or Octopath 0 needs it.
3. **Both kinds of map exist, but the MVP handles only the regular ones.** Everything to the Wild
   Area Station is towns, routes and the Weald. The Wild Area is touched last and for one short
   walk from a fixed door (the station to Sonia at the Meetup Spot and back) [GK], which stays its
   own feasibility slice. The Isle of Armor and Crown Tundra are not entered: the goal ends on the
   destination menu.

## 1. What PLZA does today [repo]

All under `src/games/pokemon/plza/`.

| Concern | Module | How |
|---|---|---|
| A walk as a plan writes it | `checkpoints/rules/lib/walk_args.mli`, `checkpoints/plan_format/lib/walk_decode.ml` | `legs: [[angle_deg, walk_ms]]`, a `style` (`face_then_walk` or `steer`), `end` (`fade_white`, `fade_black`, `dialog`, `prompt`, `scene`, `talk`, `talk_after_legs`), `earliest_end_ms`, `wait_before_ms`, `heading` |
| Playing it | `actions/walk/lib/walk.ml`, `leg_play.ml`, `last_leg_end.ml`, `free_control_wait.ml` | wait for free control; play all legs but the last; hold the last in slices of up to 250 ms with a screen read after each, until the end shows; the leg's time is the budget (`walk_no_end`, `walk_no_scene`). A walk after which the screen stayed still is played once more |
| Inputs | `actions/walk/lib/walk_inputs.ml` over `core/switch` `Stick_tilt` | angle to a stick tilt; a run is B held, for the walk time over 1.65 |
| Camera | `walk.ml` (`Face_then_walk`) | L recentres the camera behind the player; a short tilt between two L presses turns the player, then the stick is held straight on |
| Heading | `readers/lib/minimap_arrow.ml`, `actions/walk/lib/face_heading.ml` | the minimap's cyan arrow gives a bearing; up to 4 turns until within 4 degrees |
| Position | `readers/lib/map_pin.ml`, `actions/walk/lib/map_leg.ml`, `map_walk.ml`, `wild_zone_one.ml` | Plus opens the full map, the pin is read, a leg is planned as bearing and hold at 7 map px/s, walked, and the pin read again; two corrections, then `leg_off_target` |
| Start check | `readers/lib/minimap.ml`, `minimap_references.ml`, `checkpoints/rules/lib/screen_signature.mli` | the minimap's ring of cells against four recorded references, plus talk prompt, party count and pin-in-zone |
| A lost walk | `series/lib/run_attempts.mli`, `programs/autostory/lib/game_reload.ml` | the walk fails, the attempt fails, the game is closed and the latest autosave loaded, the start signature is checked, and the checkpoint runs again up to its `retries` |

How the 27 walk events in `programs/autostory/plans/` use this: all are timed legs (20 end on an
event, 7 are timed with no end, 4 are `steer`). One also faces a `heading` first (03.13), and the
pin walks are three named actions in Wild Zone 1 (03.09 to 03.12). So PLZA's story so far is open
loop: closed-loop position is used only inside its one open zone. `Plza_rules.Pose` is a
`Zone_pose` and reads no position (`ends_at` and `position` are `None`).

## 2. What carries over to SwSh

**As it is:** the leg list and its JSON; `earliest_end_ms` and `wait_before_ms`; the slice loop and
its verdicts; the end events `fade_white`, `fade_black`, `dialog`, `prompt`, `scene`, `talk`; the
"screen stayed still, play it once more" rule; `Stick_tilt`; the series' reload and retry; a start
signature per checkpoint; the tests (a scripted run with a lost walk, a wire-log replay).

**Changes, and why:**

| PLZA | SwSh | Why |
|---|---|---|
| Angle is relative to where the camera looks, made true by the L recentre | Angle is relative to the screen (0 up, 90 right) | On towns and routes the game owns the camera and the player cannot turn or recentre it [GK]. The stick is still camera-relative, but the camera is a function of where the player stands, so the same push from the same spot goes the same way |
| `face_then_walk` (default) and `steer` | `steer` only; SwSh's plan format refuses `face_then_walk` | No recentre to face with [GK] |
| `heading` from the minimap arrow | Not offered | SwSh draws no minimap or compass on the overworld [GK]. The fork plan lists the heading reading as "if SwSh shows one" |
| Pin walks on the full map | Not in the MVP | Whether the Town Map marks the player finely enough in the Wild Area is unknown [GK]; see section 5 |
| Run: B with the stick, 1.65 | No run button; full tilt already runs [GK]. `Stick_tilt.run` is optional and stays unset | The bike comes later than the MVP path |
| Free control read from the party bar or the controls hint | Needs its own cue | SwSh's overworld has no always-on HUD [GK]. This is the largest reader risk: `Free_control_wait`'s fallback (10 s with nothing busy counts as control) would be every walk's path. The fork plan lists "the control cue" as a reader to find in Gate A |
| Start check by recorded minimap | A recorded frame region per checkpoint start, or the prompt alone | No minimap. Towns and routes do not follow the Switch clock before the Champion [fork plan, citing Bulbapedia], so a fixed-camera frame at a save point should be stable |
| Reload rides the autosave | A manual `save` at each checkpoint end, then close and relaunch | The fork plan asks for manual saves; SwSh's autosave points are not known to line up with checkpoints [GK] |
| `to_starter`, `battle_ahead` | Dropped | PLZA story specifics |

**What screen-relative dead reckoning costs.** Without a heading or position read, error only
grows. Where a route's camera swings as the player moves, a held angle bends with it [GK]. So the
rule from Engine-Boundary 3c applies in full: walks stay short, and each ends on something read. Two
cheap anchors need no new reader:

- **An event** (fade into a door, a prompt, a scripted scene). Most story legs end at one.
- **Geometry.** A leg pushed into a wall or a corner ends at a known place whatever the drift
  before it. Plans should prefer "into the corner, then along the wall" over a diagonal across open
  ground. Collisions are an asset here, as they are in PLZA's `run_to_gate`.

A leg with neither is allowed only between two anchored legs, as the fork plan says.

## 3. One class of games, and where the shared code sits

| | FRLG, BDSP | PLZA | SwSh | Octopath 0 |
|---|---|---|---|---|
| Space | tile grid | plane, free camera | plane, authored camera (regular maps); free camera (open zones) | plane, fixed camera [GK] |
| A move | one tile per step | stick angle and time | the same | a push and a time (D-pad or stick, Engine-Boundary 5) |
| Position read | map and tile, exact | none; a map pin in one zone | none | none; zone name, landmarks (Engine-Boundary 3c) |
| Map data | PokemonSimulation grids, planned by `src/pokemon/navigation/grid` | waypoints in code for one zone | none | `places.json`: pushes from a zone's entry |
| Lost walk | replan from the tile read | reload, retry | reload, retry | re-anchor fragment, retry |

FRLG is the odd one out: the tile read makes every step closed loop and lets a planner own the
route. The other three write the route into the plan as pushes and check it by events. No Octopath
code exists yet (`src/games/` holds only `pokemon/`); its walk in Engine-Boundary 3c (pushes, a
landmark, a timeout) is the same shape as `Walk_args`.

**So yes, one shared stick walk, and in the engine.** Composable-Rules already says the stick walk
"stays PLZA's own action until SwSh needs it, then moves to `src/pokemon/navigation/stick` (or the
engine, if Octopath 0 walks the same way)". It does walk the same way, and nothing in the walk is
about Pokémon, so the engine is its home. A game may not use another game's code (lint), so the move
comes before SwSh's first walk.

What moves, unchanged in behaviour (PLZA's plans print and replay the same):

```
src/engine/stick_walk/lib/        (names no game)
  walk_args        legs, style, until, earliest_end_ms, wait_before_ms   (from Plza_rules.Walk_args)
  walk_screen      the facts a walk judges: free, busy_with, fade, dialog, prompt, still, at_ms
  leg_play         legs as timed; the last leg held in slices              (from Plza_walk.Leg_play)
  last_leg_end     the verdict per slice, the timeout's failure            (from Plza_walk.Last_leg_end)
  free_control_wait
  game_steps: submit, read_screen, face_leg, tilt, log, log_detail
src/engine/plan_format/           walk_decode: the piece's plan format (Composable-Rules "piece")
```

What stays in each game:

- **PLZA:** `Face_heading`, the L recentre (behind `face_leg`), `Map_leg`, `Map_walk`,
  `Wild_zone_one`, `Gate_run`, `Battle_stop`, the run speed-up, `heading` and `to_starter` (PLZA's
  own fields beside the shared args), its readers and how they fill `walk_screen`.
- **SwSh** (`src/games/pokemon/swsh/`, family `pokemon` for the Pokémon rules it takes with its
  first battle): `checkpoints/rules` (`Zone_pose`, `Story | Stick_walk | Pokemon | Swsh`),
  `readers/` (dialog, fades, prompt, the control cue), `actions/walk` (a `face_leg` that does
  nothing, no run), `programs/autostory/plans/`.
- **Octopath 0:** its own readers and landmarks; the same legs.

**Not built now: a position layer.** A pose with coordinates, a heading type and a position reader
over a game-supplied map are worth one shared design only when two games read a position. Today one
does, in one zone. `Map_leg` (a point, a bearing, the next move after a read, corrections) is
already game-agnostic but for its 7 px/s; it moves to `src/engine/stick_walk` with the speed as an
argument on the day a second game reads a point, and not before. The fork plan says the same: "Do
not make a global navigation abstraction before one SwSh route works."

## 4. Regular maps and open zones

| | Regular (towns, routes, the Weald, interiors) | Open (Wild Area, Isle of Armor, Crown Tundra) |
|---|---|---|
| Camera | authored, follows the player, not turnable [GK] | free, right stick turns it [GK] |
| Stick | camera-relative, so fixed per spot | camera-relative, so depends on what turned the camera |
| Camera reset | none, none needed | unknown whether one exists [GK]; the entry door sets it |
| Minimap | none [GK] | none on screen; a map in the menu [GK] |
| Lighting | set by story progress [fork plan] | the Switch clock and weather [fork plan] |
| Wild Pokémon | in tall grass, mostly off the path; none can be fought before the starter [GK] | walk the open ground and chase the player [GK] |
| Collisions | walls and fences: anchors | open ground, few anchors |

The MVP path, in order (`swsh-dlc-access.md`): Postwick and the two houses, Route 1, Wedgehurst
(Gate A); the starter, the Slumbering Weald, the lab, Route 2, Magnolia's house, the train (Gate B);
then the Wild Area Station, Sonia at the Meetup Spot, the train back, the Slowpoke at Wedgehurst
Station and the attendant's menu. All of Gates A and B is regular maps. The open-zone exposure is
the last step: out of the station door, a few seconds to Sonia, and back in [GK].

One hazard found on the way: the daemon's keep-awake for SwSh is a right-stick nudge until checked
(`Console-Control.md`, open question 1). It is harmless on a regular map and turns the camera in an
open zone. The Wild Area slice must run with it off or changed.

## 5. MVP scope

In, in this order:

1. Move PLZA's walk to `src/engine/stick_walk` (move-only; structural, so it waits for its verdict
   like any other).
2. SwSh rules, plan format and the readers Gate A needs, with the control cue first.
3. Gate A's walks as guessed plans from #1207 and the walkthrough, `steer` legs ending on events or
   geometry, revised from console failures (the roadmap's "driven by programs").
4. Gate B the same way, adding wild battles met on a walk (the walk stops on the battle screen and
   the checkpoint goes on at it, as PLZA's `battle_ahead` does).

Waits:

- Any position or heading reader, and a coordinate pose.
- The Wild Area beyond the one walk to Sonia: free camera, camera turns, wandering Pokémon, clock
  lighting, the menu map. Its own feasibility slice (roadmap step 4).
- The Isle of Armor and Crown Tundra, the bike, landmark template matching (only if a Gate A leg has
  neither an event nor geometry to end on).

## 6. Open questions

1. **The control cue.** What on SwSh's overworld says the player can move? If nothing does, is
   "nothing busy for N ms, then the screen moves on a push" acceptable as the walk's start check?
2. **Engine or `src/pokemon/navigation/stick`?** This note picks the engine because Octopath 0 walks
   the same way. If Octopath is further off than SwSh, is the Pokémon folder a better first stop?
3. **PLZA's `heading` and `to_starter`** beside the shared args: fields of a PLZA wrapper record
   (recommended), or optional fields of the shared one that SwSh refuses?
4. **Does the Wild Area need any new movement for the MVP,** or does the door's fixed camera make the
   walk to Sonia an ordinary `steer` walk? One console look answers it, with keep-awake off.
5. **Saves.** A manual `save` event closing every SwSh checkpoint, or the game's autosave where it
   is found to fire at a checkpoint's end?
6. **To confirm on console B before any plan is trusted** (every [GK] above): no camera control on
   regular maps; no L recentre; whether Route 1 before the starter has anything that stops a walk;
   how far a route's camera swings over one leg.
