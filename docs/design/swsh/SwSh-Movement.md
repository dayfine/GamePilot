# Sword/Shield movement for the story MVP (draft 2, 2026-11-29)

How the player is moved in Sword/Shield (SwSh) for the story to the DLC
(`docs/roadmap/swsh-dlc-access.md`, issue #17), what it shares with PLZA and Octopath 0, and what
the first slice leaves out. There is no SwSh code in GamePilot yet, and no SwSh AutoStory C++ on the
fork to port (only its plan, `docs/design/AutoStory-SwSh-Work-Plan.md`), so this is new code built
on PLZA's ported walk.

Sources are marked: **[repo]** read in this repo's code or its submodules, **[fork plan]** the
fork's work plan, **[web]** a page fetched for this note (linked in section 2 or beside the claim;
Bulbapedia refused the fetch, so its pages were read from the Internet Archive's copies), and
**[GK]** general knowledge of SwSh that nothing here confirms. Every [GK] line is on the list of
console checks in section 11, and nothing is built on one before it is checked.

Draft 2 follows the user's review of draft 1: prior implementations (2), physics per game (4), the
nav, control and physics layers (5), the home argued from them (6), the free-control cue (7), the
Wild Area by warp (8) and saving (9).

## Answers

1. **Same as PLZA at first: a walk is stick legs `[angle, ms]`, the last leg held until a screen
   event.** Every prior SwSh story program moves this way (section 2). The plan format, the slice
   loop, the end events and the reload-and-retry carry over. What does not is what PLZA uses to know
   where it faces: the L camera recentre, the minimap arrow and the map pin. A SwSh leg's angle is
   relative to the screen, a walk is only ever `steer`, and every walk ends on an event or a wall.
2. **Yes: SwSh, PLZA and Octopath 0 are one class, a plane walked by a held direction with no tile
   to read.** The design is three layers: nav (the route), control (what is sent) and physics (how
   the game answers). Control and a small physics record are shared and name nothing of Pokémon, so
   they sit in `src/engine/stick_walk`, made by moving PLZA's walk there unchanged. Nav shares only
   what the engine already has (places, fragments, zone poses); each game supplies its route and its
   measured physics.
3. **Regular maps only. The Wild Area is not navigated.** The story to the DLC touches only the
   Meetup Spot, a fenced corner with no wild Pokémon, where the train arrives and Sonia stands. If
   the story goes on to Motostoke later, the crossing is a warp: black out, and the Meetup Spot's
   nurse escorts the player to the foot of Motostoke's stairs (section 8). The Isle of Armor and
   Crown Tundra are not entered.

## 1. What PLZA does today [repo]

All under `src/games/pokemon/plza/`.

| Concern | Module | How |
|---|---|---|
| A walk as a plan writes it | `checkpoints/rules/lib/walk_args.mli`, `checkpoints/plan_format/lib/walk_decode.ml` | `legs: [[angle_deg, walk_ms]]`, a `style` (`face_then_walk` or `steer`), `end` (`fade_white`, `fade_black`, `dialog`, `prompt`, `scene`, `talk`, `talk_after_legs`), `earliest_end_ms`, `wait_before_ms`, `heading` |
| A route of map points as a plan writes it | `src/engine/plan_format/lib/waypoint_route_decode.mli`; PLZA's `catch_in_zone` args (`programs/autostory/lib/catch_in_zone_args.mli`) | `route: [{name, to: [x, y], radius}]` and `by` (a move method, `walk` by default) beside it, as `legs` are timed legs ([Waypoint-Movement.md](/docs/design/Waypoint-Movement.md), "How a plan writes a route") |
| Playing it | `actions/walk/lib/walk.ml`, `leg_play.ml`, `last_leg_end.ml`, `free_control_wait.ml` | wait for free control; play all legs but the last; hold the last in slices of up to 250 ms with a screen read after each, until the end shows; the leg's time is the budget (`walk_no_end`, `walk_no_scene`). A walk after which the screen stayed still is played once more |
| Inputs | `actions/walk/lib/walk_inputs.ml` over `core/switch` `Stick_tilt` | angle to a stick tilt; a run is B held, for the walk time over 1.65 |
| Camera | `walk.ml` (`Face_then_walk`) | L recentres the camera behind the player; a short tilt between two L presses turns the player, then the stick is held straight on |
| Heading | `readers/lib/minimap_arrow.ml`, `actions/walk/lib/face_heading.ml` | the minimap's cyan arrow gives a bearing; up to 4 turns until within 4 degrees |
| Position | `readers/lib/map_pin.ml`, `actions/walk/lib/map_leg.ml`, `map_walk.ml`, `wild_zone_one.ml` | Plus opens the full map, the pin is read, a leg is planned as bearing and hold at 7 map px/s, walked, and the pin read again; two corrections, then `leg_off_target` |
| Start check | `readers/lib/minimap.ml`, `minimap_references.ml`, `checkpoints/rules/lib/screen_signature.mli` | the minimap's ring of cells against four recorded references, plus talk prompt, party count and pin-in-zone |
| A lost walk | `series/lib/run_attempts.mli`, `programs/autostory/lib/game_reload.ml` | the walk fails, the attempt fails, the game is closed and the latest autosave loaded, the start signature is checked, and the checkpoint runs again up to its `retries` |

Of the 27 walk events in `programs/autostory/plans/`, all are timed legs (20 end on an event, 7 are
timed with no end, 4 are `steer`). One also faces a `heading` first (03.13), and the pin walks are
three named actions in Wild Zone 1 (03.09 to 03.12). So PLZA's story so far is open loop, with
closed-loop position only inside its one open zone. `Plza_rules.Pose` is a `Zone_pose` and reads no
position.

## 2. Prior implementations

| | Moves the player by | Knows where it is by | Recovers by |
|---|---|---|---|
| **A. Upstream SwSh programs** (PA/CC main; `third_party/Arduino-Source/.../PokemonSwSh` [repo], [wiki](https://pokemonautomation.github.io/Programs/PokemonSwSh/ShinyHuntAutonomous-Overworld.html) [web]). No story program. `ShinyHuntAutonomous-Overworld` is the only one that steers | A measured table, `OverworldTrajectory.cpp`: a mark's offset on the screen from the player (tenths of the frame) gives a stick vector and a hold in 8 ms ticks, interpolated between cells. Needs the camera zoomed out and no bike. Fixed circles and lines between targets (`OverworldMovement.cpp`) | Nothing absolute. `OverworldTargetTracker` finds "!" and "?" marks on the frame; every move is relative to one | "Maximum Move Duration" bounds each move so it does not "wander too far from the grassy area"; a watchdog resets the game to the last save after too long with no encounter |
| **B. Upstream draft PR [#1207](https://github.com/PokemonAutomation/Arduino-Source/pull/1207)** (NympheaR, open, April 2026; source read at its head). New game to the first Wild Area in 7 segments | 64 left-stick holds, 100 ms to 16 s, as written. `overworld_navigation(x, y, seconds)` holds one direction up to 15 s while mashing B, and on a black or white screen fights or catches, then holds again until a hold passes with no battle | Nothing. Its detectors are the black and white screen and the battle menu | Nothing: no retry, no check. It saves by hand at each segment's end (X, R, ZL). In the Wild Area it deposits the party, puts a status move first, walks 7 s toward an Onix, whistles until attacked and faints: "faint and teleport to the other side of the wild area" |
| **C. Midorikawasemi's Arduino story** ([overview](https://kokenikki.blogspot.com/2021/11/poke13.html), [design post](https://kokenikki.blogspot.com/2021/02/swshstory00.html), [details](https://kokenikki.blogspot.com/2021/11/poke13alpha.html) [web]); the user's example, [るのぐ's post-game run](https://note.com/ru_no_gu/n/nc22ae8b91059) [web], reuses its movement code. Arduino Leonardo alone, no capture card; new game to the Hall of Fame in about 7 h | `tiltJoystick(x, y, 0, 0, ms)` and `runStraightWithA(...)`: one direction held with A or B mashed "until hitting a wall", then a turn; each stretch ends at a wall or a trainer. Fixed waits with wide margins | Nothing; no picture. Drift is cancelled by walls, and in towns by flying to the Pokémon Center's door first | Nothing in the program: a person plays to a clean point and comments out the functions already run. Crosses the Wild Area by blackout (a Self-Destruct Pokémon first in the party) and by Flying Taxi. Reported stops: Route 8's ladders, the first gym's Wooloo |
| **D. Fork work plan** [fork plan]. Design only | PLZA's walk: recorded turns, timed slices, an endpoint event | A heading "if SwSh shows one"; named poses; landmarks only where no event exists | `lost` when the endpoint does not show in the leg's bound; reload and retry |
| **E. PLZA here** [repo], section 1 | Timed legs after a camera recentre | Events; a minimap heading once; the map pin in one zone | Reload the autosave, check the start, retry |

What they agree on:

- **Everyone moves by timed stick holds.** Nobody reads a position in SwSh. A is the only one with a
  measured model, and it is in screen space, valid for one camera.
- **The ones that run for hours cancel drift with walls and warps**, not with readers: push until
  the wall, fly to a known door, black out to a known nurse. C runs to the Hall of Fame blind this
  way. B's 15 s holds with nothing checked are what the fork plan says not to port.
- **Nobody walks across the Wild Area.** B and C both black out to cross it; A stays in one patch of
  grass under a watchdog.
- **None retries.** The checkpoint, its start check and the reload are what GamePilot adds.

## 3. What carries over from PLZA to SwSh

**As it is:** the leg list and its JSON; `earliest_end_ms` and `wait_before_ms`; the slice loop and
its verdicts; the end events `fade_white`, `fade_black`, `dialog`, `prompt`, `scene`, `talk`; the
"screen stayed still, play it once more" rule; `Stick_tilt`; the series' reload and retry; a start
signature per checkpoint; the tests (a scripted run with a lost walk, a wire-log replay).

**Changes, and why:**

| PLZA | SwSh | Why |
|---|---|---|
| Angle is relative to where the camera looks, made true by the L recentre | Angle is relative to the screen (0 up, 90 right) | On towns and routes the game owns the camera [GK]. B and C both write screen directions |
| `face_then_walk` (default) and `steer` | `steer` only; SwSh's plan format refuses `face_then_walk` | No recentre to face with [GK] |
| `heading` from the minimap arrow | Not offered | SwSh draws no minimap on the overworld [GK]; none of A to C reads one |
| Pin walks on the full map | Not offered | No position read; the Wild Area is not walked (section 8) |
| Run: B with the stick, 1.65 | No run button; full tilt runs [GK] | The bike comes after the MVP path |
| Free control read from the party bar or the controls hint | The menu as the cue (section 7) | SwSh's overworld has no always-on HUD [GK] |
| Start check by recorded minimap | A recorded region of the frame at the save point | Towns and routes do not follow the Switch clock before the Champion [fork plan] |
| Reload rides the autosave | Autosave off, a `save` event ending each checkpoint (section 9) | SwSh's autosave fires inside checkpoints |
| `to_starter`, `battle_ahead` | Dropped; a wild battle met on a walk stops it | PLZA story specifics |

**The plan-writing rule, from C:** a leg ends against something. An event (a door's fade, a prompt,
a scene) or geometry (a wall, a corner, a fence). "Into the corner, then along the wall" beats a
diagonal across open ground. A leg with neither is allowed only between two legs that have one.

## 4. Physics: how each game answers a push

What a walk needs to know about a game, what is known, and where it is written down.

| | FRLG, BDSP | PLZA | SwSh | Octopath 0 |
|---|---|---|---|---|
| Direction is relative to | the world (D-pad north is north) | the camera, which L puts behind the player | the screen; the camera is the game's and moves with the player [GK] | the screen, fixed camera [GK] |
| Distance for time | exact: ms per tile, per axis and gait (`Move_mechanics.gait`) [repo] | 7 map px/s walking (stick alone), the median of 35 legs (`Map_leg`); a run covers 1.65 times a walk (`Walk_inputs`) [repo] | not measured. The one datum is A's table, in screen space for the zoomed-out Wild Area camera: 0.4 of the frame straight up takes 3.2 s, 0.3 straight down 0.6 s [repo], so screen distance per ms is not a constant | not measured |
| Turning | a tap turns in place before a step (`step_tap`) [repo] | a 150 ms tilt turns within 2 degrees; a 5 degree turn overshoots to 10 (`Face_heading`) [repo] | not measured | not measured |
| Gaits | walk, run, bicycle, each its own `gait` [repo] | walk, run (B) | run at full tilt, walk at a light tilt; bike later [GK] | walk, run [GK] |
| A wall | stops the step; the tile does not change | head on, the screen stays still (`Walk`); a run 20 degrees off a gate ended on a pillar (`Wild_zone_one`) [repo]. Slide not measured | slide or stop: not measured. C's whole method assumes pushing into a wall is safe and ends at it | not measured |
| Start and stop lag | in the tap's hold and release | the feed ran 0.4 s behind the game (`Face_heading`) [repo] | not measured | not measured |

FRLG already has the pattern: `Move_mechanics` is "how each game moves the player for a press, as
measured on the console: one entry per game, read by that game's walker and by its sim". The stick
games get the same, a record per game, pure, with each number's measurement in its doc comment:

```ocaml
(* src/engine/stick_walk/lib/stick_motion.mli: the type; each game gives a value *)
type frame = Camera | Screen | World       (* what a stick angle is relative to *)
type wall = Stops | Slides                 (* what an oblique push into a wall does *)
type t = {
  frame : frame;
  run : Stick_tilt.run option;             (* the button and speed-up; None: full tilt runs *)
  turn_settle_ms : int;                    (* after a change of direction, before distance counts *)
  wall : wall;
  speed : float option;                    (* map units per s at full tilt; None: no map, legs are times *)
}
```

Who reads it: control (the run's time, the wait after a turn, whether a facing step exists), a
planner where there is a map (`Map_leg`'s hold is distance over `speed`), and later a fake console
for tests that walks a leg and stops it at a wall, as FRLG's sim does.

How a game measures it, as programs' runs and not by hand, each between two anchors:

1. **Speed and repeatability.** One leg from a wall to the facing wall of a room, ended by the
   still screen, ten times: the mean is the room's width in ms, the spread is how long a leg may be
   before it needs an anchor.
2. **Wall.** A 45 degree push into a wall for a fixed time, then a straight leg to a door: the fade
   shows if the player slid.
3. **Turn.** Two legs at right angles into a corner, with and without a pause between them.
4. **Frame.** The same leg from the same save, twice: the same end means the camera is a function
   of the place.

For SwSh's MVP only `frame`, `run`, `turn_settle_ms` and `wall` are filled; `speed` stays `None`
because there is no map unit to measure in, and a leg's `ms` in the plan is the measurement.

## 5. Three layers

| Layer | What it is | Shared | Each game supplies |
|---|---|---|---|
| **Nav**: where to go and the route | a checkpoint's start and end, the places between, the order of legs | the engine's `Zone_pose`, places and fragments (`engine/expand`), start and end checks; for tile games, the grid planner (`src/pokemon/navigation/grid`) | FRLG, BDSP: PokemonSimulation grids, planned. PLZA, SwSh, Octopath 0: the route written into the plan as legs between anchors; PLZA's waypoints for its one zone; SwSh's warps (section 8) |
| **Control**: what is sent and scripted | stick legs, buttons, timings; the wait for free control; the last leg in slices; what ends a walk; `walk_no_end` | `core/switch` `Stick_tilt`; `engine/stick_walk`: `Walk_args`, `Leg_play`, `Last_leg_end`, `Free_control_wait`, `Walk_screen` (the facts a walk judges), `Walk_decode` | its readers filling `Walk_screen`; `face_leg` (PLZA: the L recentre and `Face_heading`; SwSh: nothing); `confirm_control` (PLZA: the party bar; SwSh: the menu, section 7); its own fields beside the shared args (PLZA's `heading`, `to_starter`) |
| **Physics**: the game's answer to control | displacement, heading, walls | the `Stick_motion` type and the arithmetic over it (a hold for a distance); for tile games `Move_mechanics` | its `Stick_motion` value, measured; a heading or position reader where the game shows one (PLZA only, today) |

Control never asks where the player is: it sends, and judges the screen. Nav never sends. Physics is
the only place a number about the game's response lives, so a plan's leg time is the one thing that
changes when a measurement does.

Tile games do not use the stick layers at all: their control is the grid walker and their physics
`Move_mechanics`. The three layers are the same idea in both families, with no shared code between
them.

## 6. Where it lives

From sections 4 and 5, what control and physics mention: stick angles, milliseconds, a camera, a
wall, a fade, a prompt, a button to run. No party, type, ball or tile. Octopath 0 would give a
`Stick_motion` (`Screen`, its run button, its wall), its readers and its landmarks, and write its
legs in the same args: Engine-Boundary 3c's walk (pushes, a landmark, a timeout) is this shape. It
needs nothing of Pokémon to walk.

`src/pokemon` cannot be the home: the lint lets only the Pokémon family use it
(`dev/lint/ocaml_lint.conf`), and Octopath 0 is not in the family. `src/core` is the effects and the
hardware, and already holds the hardware part (`Stick_tilt`). The walk itself decodes from a plan
and fails with an `Engine_run.Failure.cause`, so it is engine code. Composable-Rules foresaw this:
the stick walk moves "to `src/pokemon/navigation/stick` (or the engine, if Octopath 0 walks the same
way)". It does.

```
src/core/switch/                 Stick_tilt                                   (there today)
src/engine/stick_walk/lib/       walk_args, walk_screen, leg_play, last_leg_end,
                                 free_control_wait, stick_motion              (moved from PLZA; names no game)
                                 map_leg, move_physics, move_method           (there now: Waypoint-Movement.md)
src/engine/plan_format/          walk_decode
src/pokemon/navigation/grid/     the tile planner and Move_mechanics          (stays; tile games only)
src/games/pokemon/plza/          Face_heading, Map_leg, Map_walk, Wild_zone_one, Gate_run, readers, its motion
src/games/pokemon/swsh/          rules (Zone_pose; Story | Stick_walk | Pokemon | Swsh), readers,
                                 menu_control, its motion, programs/autostory/plans
```

`Map_leg` (a point, a bearing, the next move after a read) is nav over physics and named no game
but for its 7 px/s. It has moved to the engine as `Stick_walk.Map_leg`, its speed and thresholds
from a `Stick_walk.Move_physics` record, for SV's map reader: see
[Waypoint-Movement.md](/docs/design/Waypoint-Movement.md) for waypoints and move methods.

## 7. The free-control cue

The walk must not start while a scene still holds the player, and SwSh shows no sign of control.

| Option | For | Against |
|---|---|---|
| **(a) Push, then see if the frame moved** | No reader. PLZA's walk already replays a leg after a still screen [repo] | It moves the player before the walk, so the walk starts off its mark. A moving frame does not prove control: a scene pans, people idle, grass sways. Only "nothing moved" is evidence, and only of no control |
| **(b) A known screen state per scene** | Costs no input. The plans already end each scene on something read (`scene_through_prompt`, `end_on_black_fade`) [repo] | Says the scene is over, not that control is back: PLZA measured about 7 s between the two with nothing to read (`Free_control_wait`) [repo]. Needs each scene known |
| **(c) Open the menu; the menu showing is control** | A positive proof, with no displacement. X opens the menu only when the player can act [GK]. Upstream has the reader, `PokemonSwSh_MainMenuDetector` [repo], and the fork's FRLG story "proves the overworld by opening the Start menu" (`scene_readings.mli`) [repo] | About 2 s a check (open, read, B, read closed). X in a battle is not the menu [GK], so a battle must be ruled out first. Before the bag (the first minutes of 00.00) there may be no menu [GK] |

**Recommendation: (b) then (c), with (a) kept as the watchdog it already is.**

1. Wait until nothing is busy on two reads: no text box, no fade, no battle (b).
2. Press X. The menu on screen: B, the menu gone on a read, control is free (c). No menu within its
   open delay: not free yet; back to 1, up to the timeout.
3. During the walk, a still screen after a push replays the leg once, then fails (a).

Step 2 runs only for a walk that follows a scene, a talk or a reload. A walk that follows a walk
skips it. For the minutes before the menu exists, the walk falls back to PLZA's rule (10 s with
nothing busy counts as control), named in the plan as that checkpoint's exception.

## 8. The Wild Area: not navigated

What the pages say [web]:

- The train from Wedgehurst stops at the Wild Area Station, which is inside the Meetup Spot. "The
  Meetup Spot is a roughly rectangular subarea. To the east is the Wild Area Station and the
  station's entrance, and to the north is a low fence with a wide gap leading to the main part of
  the Wild Area. This subarea has no grass and no wild Pokémon. At the northeast is an NPC who
  offers to heal the player's team." The Pokémon Box Link is "from Sonia, at the fence near the
  entrance to Rolling Fields". ([Bulbapedia, Meetup Spot](https://bulbapedia.bulbagarden.net/wiki/Meetup_Spot),
  read from the Internet Archive's copy)
- "If the player blacks out in the Wild Area, they will be healed by the Meetup Spot NPC even if
  this is not the last place where they healed their Pokémon. She will then offer to escort the
  player directly to the entrance of Motostoke (at any time) or Hammerlocke (after getting the Fire
  Badge), warping them directly to the base of the stairs if the offer is accepted. After warping,
  the player will be facing south towards the Wild Area, away from the Motostoke/Hammerlocke
  entrance." (the same page)

**For the DLC goal no trick is needed.** The player never leaves the Meetup Spot: out of the
station's door (east side), to the north fence, along it to Sonia, back to the door, the train to
Wedgehurst. It is a fenced rectangle with no wild Pokémon, so the walk is two or three `steer` legs
that end on the fence and on Sonia's prompt, like any town. The one rule: no leg points at the gap.

**Where the story does need the far side (Motostoke, after the MVP), the warp is the route:**

1. After the Box Link (the boxes open anywhere), leave one weak Pokémon in the party, with a move
   that does no damage first. B does this through the menu; C uses Self-Destruct.
2. One leg through the gap into Rolling Fields, then whistle (the left stick's click) until a wild
   Pokémon attacks, as B does. Lose the battle.
3. The game puts the player at the Meetup Spot's nurse, healed. Answer yes to her escort: the player
   stands at the foot of Motostoke's stairs, facing south.
4. One leg up the stairs (down the screen is toward the Wild Area, so the push is away from it),
   ending on Motostoke's fade.

So the trick does not find a spot in the Wild Area: it replaces the whole crossing with two fixed
places, the nurse and the stairs, whatever happened in between. The same blackout is the recovery
for anything that strays through the gap. Everything else in the Wild Area, the Isle of Armor and
Crown Tundra is out of scope: no free camera, no wandering Pokémon, no clock lighting to handle.

One hazard stays: the daemon's keep-awake for SwSh is a right-stick nudge until checked
(`Console-Control.md`, open question 1), and the right stick turns the camera in the Wild Area [GK].
The Meetup Spot checkpoint runs with it off.

## 9. Saving

What is known:

- SwSh has an autosave that can be turned off: "a toggleable autosave feature was introduced in
  Pokémon Sword and Shield" ([Bulbapedia, Save](https://bulbapedia.bulbagarden.net/wiki/Save))
  [web]. Its option reads "Autosave: The game autosaves when leaving or entering a building or
  area, or at the end of a battle. [citation needed]", On or Off
  ([Bulbapedia, Options](https://bulbapedia.bulbagarden.net/wiki/Options)) [web]. Bulbapedia itself
  marks the triggers unsourced. A "Now saving…" line shows at the top right
  ([Dexerto](https://www.dexerto.com/pokemon/pokemon-sword-and-shield-autosave-feature-1006751))
  [web]. It is on in a new game, by press reports not fetched here [GK].
- Upstream's SwSh programs ask for "Auto-Save: Off"
  ([Autonomous Ball Thrower](https://pokemonautomation.github.io/Programs/PokemonSwSh/AutonomousBallThrower.html))
  [web], and B saves by hand at each segment's end.

The plan:

1. **Autosave off, for the whole run.** With it on, every door and every battle inside a checkpoint
   saves, so a failed attempt reloads to wherever the lost walk last crossed a door, not to the
   checkpoint's start, and the start check fails for good. PLZA can ride its autosave because its
   checkpoints were cut at the autosave points; SwSh's fall too often for that.
2. **Checkpoint 00.00 is short and ends on the first save.** The options menu is reachable only once
   the player has control. Until a save exists, a failed attempt is a new game and the user types
   the name again. So 00.00 is: the introduction to first control, `set_options` (text speed fast,
   autosave off; a named action as PLZA's `set_text_speed_fast`), `save`. Nothing else.
3. **Every checkpoint ends with the engine's `save` event**, from the menu, confirmed by the save
   dialog's readers. The next checkpoint's start signature is read on that spot.
4. **Reload** is close the game from HOME and start it again (`Switch.Game_entry`, as PLZA's
   `Game_reload` [repo]), through SwSh's title to the overworld, then the start check.
5. A blackout is not a reload: it keeps what happened. It is used only as section 8 uses it.

## 10. MVP scope

In, in this order:

1. Move PLZA's walk to `src/engine/stick_walk` (move-only; PLZA's plans print and replay the same).
2. `Stick_motion`, with PLZA's value replacing its `walk_only` and speed-up arguments, and
   `confirm_control` as a game step.
3. SwSh rules, plan format, readers (text box, fades, prompt, the menu, the save dialog), reload.
4. 00.00 as section 9 has it, then the motion measurements of section 4 as their own short runs.
5. Gate A's walks as guessed plans from B's inputs and the walkthrough, revised from console
   failures (the roadmap's "driven by programs"); then Gate B, with wild battles met on a walk.
6. The Meetup Spot checkpoint, the Slowpoke and the attendant's menu.

Waits: any position or heading reader and a coordinate pose for SwSh (`Map_leg` is in the engine,
[Waypoint-Movement.md](/docs/design/Waypoint-Movement.md)); the blackout
crossing to Motostoke; the bike; landmark template matching; everything else in the Wild Area.

## 11. Open questions

1. **`Stick_motion` now or later?** Step 2 above adds it with two users (PLZA, SwSh). The
   alternative keeps PLZA's arguments as they are and gives SwSh its own until Octopath 0 arrives.
2. **PLZA's `heading` and `to_starter`** beside the shared args: fields of a PLZA wrapper record
   (recommended), or optional fields of the shared one that SwSh refuses?
3. **The blackout crossing**: write it down now as a fragment (`cross_wild_area`) so it is ready, or
   only when a program past the DLC goal needs Motostoke?

**Deferred until tested on the console** (no answer is assumed; each is a short run on console B,
and each [GK] above is one of them):

- Regular maps: the player cannot turn the camera; no L recentre; the same leg from the same save
  ends in the same place; how far a route's camera swings over one leg.
- Whether full tilt runs and nothing else changes the pace before the bike.
- Section 4's four measurements, wall slide above all.
- X opens the menu exactly when the player has control, and does nothing in a scene; from which
  point of 00.00 the menu exists.
- Autosave is on in a new game, where its option sits, and when "Now saving…" shows with it on.
- Whether Route 1 before the starter has anything that stops a walk.
- The Meetup Spot: the camera on leaving the station; whether Sonia's scene starts by itself; where
  exactly the blackout sets the player down; whether the nurse offers the escort when simply talked
  to, which would make the lost battle unnecessary.
