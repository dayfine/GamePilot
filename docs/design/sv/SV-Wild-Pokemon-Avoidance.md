# SV: walking past wild Pokémon without a battle (draft, 2026-12-15)

Status: **design, partly built**. Written after two days of Area Zero runs (plans 20.03-20.06) on
the user's direction: detect the wild Pokémon and steer around them, stay moving, treat the "!" as
the sign that one is coming for us, and evaluate the whole thing "as a self-driving car". The work
tracks and their state are in [the roadmap page](../../roadmap/sv-wild-pokemon-avoidance.md); this
page is the design they follow.

## 1. Problem

Area Zero's crater floor is open grass with herds on it, the minimap is a frozen picture and its N
does not turn, so a walk there has neither a position nor a heading from the HUD. A leg is a
recorded stick sequence or a heading pinned on a landmark. A wild battle breaks both: after it the
camera faces a new way, the player has been pushed, and the rest of the leg plays from the wrong
place.

Measured so far:

- A plain replay of a hand drive through the meadow met a battle in about 7 of 8 console runs.
- `"wild": "flee_and_go"` gets out of a battle in about 8.6 s and resumes the sticks in the same
  second, but the heading is lost: on plan 20.04's ledge legs 3 of 12 runs ended with a drop from
  the wrong spot after a battle.
- The user drives the same route by hand in 137 s with no battle (drive 4), by passing the herd
  wide before reaching it, nudging away from single Pokémon and turning away on a "!".

So the goal is the user's behaviour: **see them, pass wide, react to a "!", never stop**, and
when a battle still happens, come out of it knowing where to go.

Not goals: a trained object detector (the fork uses one here; the user ruled it out, readers are
written by hand), riding (the story takes the ride away in Area Zero), and catching or fighting
for experience.

## 2. What the game does

Known from frames and probes on console A:

- **Alert mark.** A wild Pokémon that has noticed the player shows a pink-red "!" above its head
  for about 0.7 s (plain, or inside a white burst), then runs at the player. It is a HUD glyph: the
  same colour in sun, shade and against rock (OpenCV HSV hue 168-178, S about 136, V about 221,
  white outline), 14x65 to 26x110 pixels at 1080p. Drive 4 holds 4 of them, all Girafarig.
- **Who attacks.** Girafarig herds are the main cause on the meadow and are aggressive once they
  see the player; sight seems to depend on their facing (not measured). Corviknight and Braviary
  dive from the air. Standing still draws battles: both attacks on the ledge during a standing
  camera step came within seconds.
- **Camera.** The right stick up for 1.5 s stops at a fixed top pitch, a map-like view of about
  4 s of running ahead. 300 ms down from there is the walking pitch (player's feet at row 444 of
  540), 400 ms the far view with the horizon. The whole range is about 0.8 s of stick.
- **Sticks.** The left stick is camera-relative and a sideways stick turns the player and the
  camera together, so there is no strafe: every sidestep is a turn, a run and a turn back.
- **Battles.** The battle menu has no timer and shows the overworld behind it, so a look-around is
  free there. After a flee the camera heading is new.
- **Companions.** Three story characters walk with the player and read as Pokémon-sized things
  within about 1 s of running around the player.
- **Falls.** Falling off the map warps the player to where the group stands, with a dialog.

Not known, to be fitted from clips (section 5): each species' sight range and cone, the delay from
sight to "!", chase speed and how far it chases, and whether a flyer shows any sign before it dives.

## 3. Decisions

1. **Hand-written readers, several sources.** No single test finds every Pokémon. Colour blobs
   find the herd far away, a ground grid finds anything standing on grass nearby whatever its
   colour, the alert mark says which one is coming, and tracking over frames separates a Pokémon
   (moves against the ground) from a rock and drops one-frame false hits.
2. **Two ranges.** Within about 4 s of running a thing is placed on the ground (the camera fit is
   solid there). Beyond that only its bearing is used: distance from the screen row is off by up to
   2x past 5 s.
3. **Plan 3 s, decide again every tick.** Probes run in the daemon on every frame (60 per second);
   the walk re-decides its turn about every 100 ms. Far Pokémon only pick the side to pass on.
4. **Never stop to look.** Camera changes happen inside a running leg, and a read waits out the
   plan's own camera swings. A leg has no standing step after its first seconds.
5. **A leg seeks a goal, it does not replay time.** A detour is self-cancelling only if the leg
   knows where it is going: a landmark's bearing (`follow`), a pinned heading, or a line whose
   clock advances with progress along it. A timed replay can dodge and come back over a second or
   two; it cannot pass a herd wide.
6. **"!" means run away from it.** The mark's screen position is the bearing to leave; this
   reaction overrides the lane until the mark's owner is out of view or behind.
7. **A battle is survivable.** Run at once (`flee_and_go`), choose the heading while the battle
   menu is still up, and go. Every checkpoint keeps a verifiable end and, where the map offers
   one, a reset (the fall's warp).
8. **One planner, three places.** The planner is a pure OCaml function from observations to a
   turn. The console walk, the replay of recorded clips and the simulator all call that same
   function. (Today the simulator has its own Python planner and the best rule in it was never
   ported; that gap is what this decision closes.)

## 4. The loop

```
frame -> probes (daemon) -> readers (sightings) -> tracks -> world model
      -> planner (turn, camera) -> sticks -> next frame
```

| Stage | What it is | Where it lives | State |
|---|---|---|---|
| Probes | `core.find@1` with HSV ranges and each blob's ring share of a second colour | `daemon/` | merged (#1706) |
| Herd reader | orange-yellow blobs ringed by grass, feet on grass | `Sv_readers.Meadow_pokemon` | draft (#1707) |
| Ground grid | top pitch, cells of grass or not grass ahead | `Sv_readers.Ground_ahead` | on `az-console` |
| Alert mark | pink-red bar and dot with a white ring | `Sv_readers.Alert_mark` | offline prototype |
| Other colour classes | dark, pale, pink, lilac; shade | the herd reader, extended | offline only |
| Flyers | dark shape against cliff or sky, or its shadow | new | not started |
| Tracks | sightings joined across frames, with velocity | new, pure OCaml | offline only |
| World model | player-centred, units of running seconds; companions masked | new, pure OCaml | camera fit offline |
| Planner | lane, dodge, alert reaction, back to the line | `Pokemon_dodge`, `Ground_lanes` today | partly built |
| Sticks | turns in steps, leg clock by progress, no stop | `Dodge_sticks` | WIP (#1708) |

### Sensing

- **Near, any colour:** the ground grid at the top pitch. It does not know a Pokémon from a rock,
  and does not need to.
- **Far, by class:** colour blobs with the ring test. Today one class (the herd); pale and
  low-saturation Pokémon cannot be told from rock, water or sky by colour alone, so they are left
  to the near grid and to tracking.
- **Alert mark:** searched over the whole frame except the player's own place (the red backpack
  is the one false hit seen, with a weak white ring). A mark counts on two frames in a row.
- **Camera policy.** The top pitch shows the near ground and hides the herd; the far view shows
  the herd and hides the ground. Proposed: run at a middle pitch (about 200 ms down from the top)
  that keeps both in frame, and take the top pitch only where a leg hugs a rim. To be measured,
  not assumed.
- **Motion.** The daemon's `core.motion_flow@1` is a coarse grid and meadow grass has little
  texture; an offline try was too weak. Motion enters through tracks (a blob's own movement), not
  through pixel flow.

### World model and prediction

- Screen row to seconds of running ahead, per camera pitch (fitted offline: at the walking pitch
  row 300 is 1.3 s, 250 is 2.3 s, 220 is 3.1 s, 200 is 4.0 s, of 540).
- A sighting is remembered for about 3 s in the leg line's frame, so a Pokémon that leaves the
  view while we pass it still shapes the lane.
- Each track carries a state: unaware, alerted (mark seen), chasing, left behind. Prediction is a
  position 1 s and 2 s ahead: where it stands if unaware, a straight run at the player at the
  species' chase speed if alerted.

### Planning

In priority order, each a term of one planner:

1. **Hazard.** Never turn toward a declared rim or drop (`rim`).
2. **Alert.** A mark in view: head away from its bearing, keep running.
3. **Near dodge.** The way ahead is not grass within about 2 s: the smallest turn whose way is
   clear, on the side already held.
4. **Lane.** Sightings ahead: choose a side offset that passes them wide, from first sight.
5. **Goal.** Otherwise turn back toward the goal or the line.

In the simulator (Pokémon numbers guessed) a plain replay met a battle in 81-99% of runs, late
dodges alone in 42-76%, the lane rule on a timed line in 23-45%, and lane choice with a goal and
velocity estimates in 4-20%. Only the last is good enough, which is why decision 5 stands.

### Recovery

`flee_and_go` exists. To build: while the battle menu is up, level the camera, find the leg's
goal landmark (Station 1's huts are read by their stripe colour today), set the heading from it,
then Run and hold the stick from the first overworld frame.

## 5. How it is evaluated

The unit is a **5 s clip**: frames at 10 per second, the controller inputs, and labels. A clip is
small enough to label by eye, to replay in CI and to hand to the simulator as a starting scene.

| Layer | Question | Measures |
|---|---|---|
| Perception | Do we see every Pokémon? | recall by class and by distance band (under 1 s, 1-3 s, over 3 s), false sightings per frame, seconds of warning before the closest approach, alert marks found per event |
| Prediction | Where will each be in 1-2 s? | position error against later frames, alerts called or missed, fitted sight range, cone and chase speed per species |
| Planning | Is the route good? | minimum clearance to each predicted path, detour cost, agreement with the side the user took in the same clip |
| Control | Was the route driven? | commanded against achieved offset, back on the line at the leg's end, delay from decision to stick |
| Reaction | Fast enough on a surprise? | first frame visible to stick change, with Pokémon injected from the blind side in the simulator |
| Outcome | Did the leg work? | battle rate, time against the hand drive (target 1.5x), end pose, falls, with avoidance on and off |

Three ways to run it, cheapest first: **replay** of recorded clips through the readers and the
planner (also a CI test for a few clips), the **simulator** with agents fitted from clips, and a
**console A/B** of N runs with the feature on and off on one leg.

Every battle in a console run gets one **cause**: never in view; in view with no avoidance on; in
view but not reported; reported but not turned from; turned from too late or chased down; attacked
while standing; cannot tell. The cause names the layer to fix.

Proposed targets (to confirm once a baseline exists): a ground Pokémon within 3 s reported in 95%
of labelled frames; every alert event found, none invented over a full drive; a battle in at most
2 of 10 runs of a leg; three passes in a row from a fresh save on each game; time within 1.5x of
the hand drive.

### Validators

Each metric with a bar is a validator: a check that fails when a change drops under the bar. CI
runs the ones whose data is checked in; the others run offline from a run folder and print the
same numbers. A bar moves only up, with today's value and the commit that reached it.

| Layer | Metric | Bar | Today (2026-12-15) | Validator |
|---|---|---|---|---|
| Perception | herd-coloured Pokémon seen, under 1 s | 90% | 95% (19/20) | CI: `test_meadow_pokemon_perception` (160 labelled frames of drive 4) |
| Perception | same, 1-3 s | 80% | 83% (58/70) | CI: same |
| Perception | same, over 3 s | 55% | 60% (116/194) | CI: same |
| Perception | false sightings in the 160 frames | at most 3 | 1 | CI: same |
| Perception | other colours (pale, flying, red-orange) seen | none yet | 0% | not gated until a reader exists |
| Planning | turns asked on a leg with only friends in view | 0 | 0 of 135 frames | offline replay of a run's frames (`perception_eval replay`) |
| Planning + control | simulator passes, Girafarig dead ahead, charge 0.8x | 95% | 50/50 | CI: `test_meadow_sim_bars` (plan 99.32, the Station 1 to 2 scenes) |
| Planning + control | simulator passes, herd of three, charge 0.8x | 95% | 50/50 | same |
| Planning + control | simulator passes, one walking beside the route | 85% | 48/50 | same |
| Planning + control | simulator passes, all but the flyer | 85% | 48/50 | same |
| Planning + control | simulator passes and turns, friends only | 100%, at most 0.5 turns a run | 50/50, 0.0 | same |
| Planning + control | without avoidance, dead ahead and herd still fail | 90% fail | 50/50 fail | same: the simulator still makes the battles |
| Planning + control | simulator passes, charge 1.3x (measured on run c) | to set | ahead 0/50, herd 0/50 | same, printed only until steering handles it |
| Outcome | battles per moving leg, console | at most 2 in 10 runs | not measured with avoidance on | run log, every battle tagged with its cause |

What the recordings lack today: runs save about one frame per second and the alert mark lasts
0.7 s, so most alerts in runs were never recorded. A run needs to keep the last few seconds at
10 frames per second, with the reader values, and write them out on a battle, an alert or a fall.

### What the evaluation adds next

Run 99.32 with the disc planner (2026-12-15) logged PASS while it ended wedged in a rock corner by
the cliff, and the simulator scored it well because its sightings are exact. Both hide the failures
seen on the console. The evaluation changes so that a number cannot look better than the run was:

- **A leg passes on where it ends, not on its clock.** Every route leg names its waypoint frame
  (from the hand drive); the run's last frame of the leg is scored against it (far-band yaw
  difference and landmark positions) and a wedge (no ground motion for 1 s) fails the leg. A run
  that logs PASS but misses its waypoint is a fail in every table.
- **Sensors in the simulator are as bad as the real ones.** Range error grows with the square of
  distance (a 10 pixel feet error is 0.4 s at 8 s), sightings drop out, false blobs appear, and
  readings arrive a frame late. Each scene runs with and without this noise; bars are on the noisy
  run.
- **Scenario families, not single scenes.** Pinch (two standing, a gap), wall (no gap), crossing
  walker, head-on walker, chaser from the side and from behind, slab or rock beside the line, slope,
  and teleport (the player moved 1-3 s mid-leg, as a battle does). Each family is swept over its
  parameters and seeds.
- **Metrics beyond pass rate**, all in the simulator summary and in the console run report:
  minimum clearance (5th percentile), time to goal against the straight line (target 1.5x), degrees
  turned and side switches per run, distance of the nearest Pokémon at the first turn, stops,
  wedges, distance from the waypoint at the leg's end.
- **Closed loop gates, open loop warns.** The simulator runs the real planner in closed loop and
  carries the bars. Replay of recorded sightings through the tracker and planner is a smoke test:
  it flags a turn with the nearest track beyond 4 s, or a side opposite to the user's in the same
  clip, but carries no bar.
- **Every console run is graded by a script, not by eye.** One command takes a run folder and
  prints battles with their cause, wedges, falls, turns, and the leg-end score above, and writes a
  small sheet of the leg ends beside their waypoint frames.

## 6. Next features (2026-12-15)

From the console runs of plan 99.32 and a review of how robot and driving stacks navigate with
simple sensing. In build order; each is proved in the simulator (with sensor noise) and on replayed
frames before it runs on the console.

| # | Feature | Why | Proof before the console |
|---|---|---|---|
| 1 | Track filter: a constant-velocity filter per track, noise growing with distance squared, a gate that widens with range; speed believed only above its own error | Far Pokémon get speeds from two noisy points and look like they walk at us: the early swerves | noisy scenes: degrees turned per run and nearest range at the first turn drop, passes hold |
| 2 | Act on the closest approach: margin = contact + safety + k times the position error there; beyond about 2.5 s to contact, at most a 10 degree bias | No full detour for a Pokémon that cannot reach us soon | same |
| 3 | Yaw compass and stall detector: a daemon probe matching the far band (no parallax) between frames, and the ground patch for moving or not | Turn rate is the biggest dead-reckoning error; a wedge is only found when the leg times out | replayed drives: compass yaw against landmark yaw within 2 degrees; real wedge logs trip within 1 s |
| 4 | Terrain as obstacles: ground-grid cells that are not grass (rock, slab, rim) enter the disc planner | Run 99.32 detoured from a Pokémon into a rock corner | slab and rock scenes pass; no turn toward a rim |
| 5 | Recovery ladder: back up and turn from the hazard side; jump or strafe; stop and look around to re-locate; fly or reload | Wedged runs end there today | wedge scenes and real wedge logs recover |
| 6 | Speed in the plan: run, walk or stop, waiting at most 3 s; choose a gap and hold it | Pokémon on both sides leave no good heading at full speed | pinch and wall scenes pass |
| 7 | Position fix on the area plane: a particle filter fed by stick time, the compass and landmark bearings | Legs end 2-3 s short or off the line; nothing corrects the pose | teleport scenes reach the goal; leg-end score on replayed runs |
| 8 | Route graph and pure pursuit: steer at a point ahead on the route from the estimated pose; after a battle, re-locate and re-plan | Timed legs replay the wrong rows once displaced | teleport and battle-displacement scenes |
| 9 | Track intent: patrolling, noticed, charging; a charger predicted as a pursuer; outrun a slower one, sidestep a faster one late | Charges after "!" are the battles left once sighting works | chaser scenes split by speed ratio |
| 10 | Distance from feet row and box height combined by their errors; camera self-calibrated from standing tracks against our own motion | One range cue, fitted once, biased on slopes | range residual on logged tracks we ran at |

### Iteration plan: simulator and console

The console is the scarce resource (one program at a time, minutes per run, battles cost a reload)
and the only source of truth; the simulator is cheap and wrong in ways the console shows. Each
feature goes through the same five steps, and the console is used for two different jobs: to
collect data the simulator lacks, and to verify a feature the simulator already passes.

| Step | Where | What | Gate to the next step |
|---|---|---|---|
| 1. Fail, then pass | simulator, noisy sensors | a scene family that fails today, then passes with the feature; unit tests | its bars pass; no other bar drops |
| 2. Replay | recorded frames, open loop | the readers, tracker and planner over the runs and drives on disk | friends-only stretches ask 0 turns; no turn with the nearest track beyond 4 s; differences from the hand drive listed |
| 3. Smoke | console, 1 run of the leg | the feature on, no save, graded by the run grader | no crash, no false stop, the grader's leg-end score readable |
| 4. Verify | console, 5 runs on and 5 off (A/B) | the leg from Station 1, graded | the outcome bars: battles at most 2 in 10, leg ends at its waypoint, no wedge, no fall |
| 5. Fold back | offline | every miss of step 3 or 4 becomes a clip; its scene, or a fitted number, goes into the simulator | the simulator reproduces the miss before the fix is tried |

**Data runs** (console, separate from verification, avoidance off where the point is to watch the
Pokémon): kept at 10 frames a second, cut into clips, and fitted into the simulator.

| Data | Run | Feeds |
|---|---|---|
| Notice range and cone, alert delay, charge speed per species | walk past a standing Girafarig at set distances and angles, flee each battle | the simulator's Pokémon (W3), the standing margin (N8) |
| Range error against distance | run straight at a standing Pokémon; box growth against stick time | sensor noise (E10), range fusion (W8) |
| Yaw and stall truth | standing camera turns; a held stick into a rock | compass and stall detector (W6) |
| Terrain | the slab, rim and rock corner at the walking pitch | terrain obstacles (N9), wedge scenes |
| Displacement | where a battle on each leg leaves the player | teleport scenes (E11), position fix (W7) |

**Cadence.** Simulator and replay work never waits for the console. The console runs in blocks:
a data block when the simulator needs a number it does not have, and a verification block once two
or three features have passed steps 1 and 2. A block starts with the run grader on the last block's
runs, so each console hour starts from a measured baseline. Only one program drives the console;
every run is a test run without a save, Scarlet first.

**Order for the features of this section.** Block A (data): notice and charge, range error, wedge
frames. Then features 1, 2 and 4 through steps 1-2, with 3 and 5 built in parallel; block B
(verify) on the route from Station 1 to the rock spot. Then 6, 7 and 8 through steps 1-2; block C
(verify) on the whole route to Station 2.

## 7. Open questions

- The fitted numbers per species (sight, cone, chase speed): the simulator's results rank planners
  but do not predict console rates until these come from clips.
- The middle camera pitch: whether one pitch serves both ranges, or the walk must glance.
- Flyers: whether anything on screen announces a dive in time to act.
- Whether the near grid and the colour reader can share one camera pitch without the companions
  filling the near cells.
- How much of this carries to other open SV areas (the isolated shiny hunts and the Snacksworth
  routes ride, which changes speed and camera).
