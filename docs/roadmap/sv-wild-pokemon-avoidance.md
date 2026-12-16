# I. SV: walking past wild Pokémon without a battle

Goal: an SV walk on foot through open ground with wild Pokémon on it (first Area Zero's crater
floor, AutoStory plans 20.03 onward) that sees them, passes them wide, runs from a "!", never
stops, and comes out of a battle that still happens knowing where to go. Issue
[#1719](https://github.com/dayfine/GamePilot/issues/1719). Design:
[SV-Wild-Pokemon-Avoidance.md](../design/sv/SV-Wild-Pokemon-Avoidance.md).

## Source plan

None on the fork. There the Area Zero checkpoints walk landmark to landmark with a trained object
detector and fight every battle (`PokemonSV_AutoStory_Segment_35.cpp`, checkpoint 94); the user
ruled the detector out for GamePilot, so the readers here are written by hand. The route and its
landmarks come from the user's recorded hand drives of 2026-12-14 (drive 4: start to Research
Station 1 in 137 s with no battle).

## Where it stands (2026-12-15)

Both games are saved inside Research Station 1, reached by program. Plan 20.04 (river rocks to the
station) steers by a ground grid and passed 7 of 8 runs, then lost 3 of 12 to a battle on the
ledge. Plan 20.03 (through the herd's meadow) has no avoidance and meets a battle in most runs.
Nothing reads the "!" on console yet. No planned console comparison of avoidance on against off
exists; the recorded runs give a first, rough one (below).

## Work tracks

State: **merged**, **draft** (a PR, held), **branch** (on `az-console`, no PR), **offline**
(scripts and data only), **now** (being built), **todo**.

### E. Evaluation

| # | Item | Proof it is done | State |
|---|---|---|---|
| E1 | Clip set: five-second clips from drive 4, with hand-checked Pokémon labels | `clips.json`, `labels.json`, a second look at a sample | done 2026-12-15: 16 clips, 160 label frames, 402 Pokémon boxes (239 added by eye); 7 clips' labels not yet checked a second time |
| E2 | Perception score for the herd reader and the ground grid | one command prints recall by class and distance, false sightings, warning time | done 2026-12-15 on the real reader code (below) |
| E3 | A cause for every battle in the recorded 20.x runs | table of battles by cause, plan and leg | done 2026-12-15 (54 battles, below) |
| E4 | Run recording: frames at 10 per second from 10 s before contact to 3 s after the menu and 6 s after a flee; every reader reading and the turn chosen on avoidance legs; every stick submit; the plan as run with its args; a contact line on every step; the attacker's name | a battle's cause is decidable from the run's folder alone | first part in draft [#1728](https://github.com/dayfine/GamePilot/pull/1728): `--record-every-ms`, `--record-width` on the daemon and on `gamepilot run` (whole run at one pace; 10 a second at 1280 wide is about 1.3 MB a second; shown on a video file, not on a console). Not yet: dense frames only around a contact, reader readings and the chosen turn in the log, the attacker's name |
| E5 | Planner replay: recorded clips through the readers and the real planner | clearance and side chosen per clip, against the user's | first cut 2026-12-15, open loop over all of drive 4 with the real code (`perception_eval plan`): 3 mark events, 3 on the hand drive's side; 8 wide-gap events, 4 on its side, 4 where it ran straight, none opposite; of 35 hand turns the code sees nothing near 19 (the classes the herd reader misses, and route turns). Not yet: clearance, closed loop, hand turns labelled as avoidance or route |
| E6 | Simulator that calls the real planner, agents fitted from clips | battle rate per planner with fitted numbers | offline (own planner, guessed numbers) |
| E7 | Console A/B protocol: N runs of one leg with the feature on and off | a table with denominators in the PR that turns a feature on | todo |
| E8 | A few clips as CI tests | reader and planner results pinned on them | todo |
| E9 | Leg passes on its end: last frame of the leg scored against its waypoint frame (far-band yaw, landmarks); a 1 s wedge fails it | a run that ends in the rock corner (99.32, 2026-12-15) is a fail | todo |
| E10 | Simulator sensor noise: range error growing with distance squared, dropouts, false blobs, one frame late; bars on the noisy run | noisy and clean results side by side per scene | now |
| E11 | Scenario families swept over parameters and seeds: pinch, wall, crossing, head-on, chaser side and behind, rock or slab beside, slope, teleport | each family in the simulator summary | partly (4 new scenes) |
| E12 | Metrics: clearance 5th percentile, time to goal against the straight line, degrees turned, side switches, range at first turn, stops, wedges, leg-end distance | printed by the simulator and by the run grader | now (simulator part) |
| E13 | Run grader: one command per console run folder prints battles with causes, wedges, falls, turns, leg-end scores, and a small sheet of leg ends beside waypoints | used on every console run | todo |

The tools go in `dev/eval/`, beside the route pace eval.

### P. Perception

| # | Item | Proof | State |
|---|---|---|---|
| P1 | `core.find@1`: HSV ranges and each blob's ring share | daemon tests, protocol v1.30 | merged ([#1706](https://github.com/dayfine/GamePilot/pull/1706)); a fix in draft ([#1712](https://github.com/dayfine/GamePilot/pull/1712)) |
| P2 | Herd reader `Meadow_pokemon` (orange-yellow on grass) | 20 real frames and their colour shifts; E2's recall | draft ([#1707](https://github.com/dayfine/GamePilot/pull/1707)); E2: 56% of herd-coloured boxes at first, most near misses its own exclusion zones; zones fixed 2026-12-15, now 73% (60 of 70 at 1-3 s) |
| P3 | Ground grid `Ground_ahead` (top pitch, grass or not) | real frames as tests; E2's score | branch; E2: 47 of 50 Pokémon inside the grid marked, no false cell on grass, but 22% of frames have a Pokémon in view outside the grid |
| P4 | Alert mark `Alert_mark` (the "!") | every alert event of drive 4 found, none invented; frames from runs as tests | draft ([#1725](https://github.com/dayfine/GamePilot/pull/1725)): one HSV blob probe, a solid bar ringed by white; all 27 mark frames of drive 4 and no other; 72 marks in 5,871 run frames, each checked by eye, none false; 28 test frames and their colour shifts |
| P5 | More classes: dark, pale, pink, lilac; shade | E2's recall per class | offline rule found 2026-12-15 (`detector-v2/`, a Python mirror of the blob probe, not the daemon): Venomoth's violet-white (hue 112-135) and Chansey's pink (hue 136-164) are colours little else in the meadow has. On the 160 label frames it finds 59 of the 118 other-colour boxes (herd reader: 0) with 9 false sightings; flying 46 of 64. Held out by clip before any tuning on it: 16 of 63. Still unseen: Meditite and the small pale ground ones (0 of 35), dark flyers (2 of 9). False near a crystal tree and in stream water. Next: port as a second probe of the herd reader, in its own PR after #1707 |
| P6 | Tracks: sightings joined across frames, velocity, persistence | track continuity on the clips | offline |
| P7 | Flyers: dark shape against cliff or sky, or its shadow | recall on the clips with a flyer | violet-white flyers by colour (P5's rule: 44 of 55 pale and lilac flying boxes); dark flyers 2 of 9, their colour is the companions' clothes; shadows not tried |
| P8 | Companions masked out of the near readings | false sightings near the player in E2 | todo; P5's rule leaves 3 on companions (hair, a shoe) in 160 frames, a dark-violet filter 36 |
| P9 | Landmark readers for a leg's goal (Station 1's huts by stripe colour) | real frames as tests | branch (`Station_huts`); aim step in draft ([#1711](https://github.com/dayfine/GamePilot/pull/1711)) |

### W. World model and prediction

| # | Item | Proof | State |
|---|---|---|---|
| W1 | Screen row to seconds of running, per camera pitch | step shots: out and back closes within 15% | offline (fit for two pitches) |
| W2 | Camera policy: one middle pitch for both ranges, or a glance | E2 at each pitch | todo |
| W3 | Species numbers fitted from clips: sight range and cone, alert delay, chase speed | prediction error at 1 s and 2 s | todo (guesses in the simulator) |
| W4 | Track state: unaware, alerted, chasing, left behind | alerts called against labelled alert events | todo |
| W5 | Track filter: constant velocity per track, noise growing with distance squared, range-widening gate, speed trusted above its error | noisy scenes: fewer degrees turned, later first turn | now |
| W6 | Yaw compass and stall detector (daemon probe on the far band and a ground patch) | replayed drives within 2 degrees; wedge logs trip within 1 s | todo |
| W7 | Position fix on the area plane (particle filter: sticks, compass, landmark bearings) | teleport scenes; leg-end scores on replays | todo |
| W8 | Range from feet row and box height combined; camera self-calibrated from standing tracks | range residual on logged tracks | todo |

### N. Planning

| # | Item | Proof | State |
|---|---|---|---|
| N1 | `dodge_pokemon`: turn around what is in view, then back | simulator 53-85% battles: weak, likely replaced by N4 | draft WIP ([#1708](https://github.com/dayfine/GamePilot/pull/1708)) |
| N2 | `lanes` and `rim`: near dodge on the ground grid, a rim never turned toward | 20.04 passes; E7 on its ledge legs | branch; `rim` reads only the centre and rim-side cells and always turns to the open side, so it turned into 7 Pokémon standing there (E3): to fix |
| N3 | Alert reaction: head away from a mark within about 25 degrees of the heading; run on past one far to the side | simulator with alerts; E7 | branch `az-console`: `Alert_escape`, read by every steered leg (`dodge_pokemon`, `lanes`). Any mark less than 60 degrees off the way ahead is turned from at once, by what is missing, held 2 s past the mark's last frame; one farther to the side is run past, with no turn toward it; a mark counts on two frames in a row (first a 25 degree cone: the replay showed the hand drive turning from a mark 29 degrees off). Rule and loop tests. Replayed over drive 4's marks with the real code it picks the side the hand drive took each time (left 49 degrees against 29 by hand in 1.5 s, right 57 against 70, right 31 against 91). Console: not shown, both saves are past the meadow. From E3: 9 of 13 marks followed by a battle were within 25 degrees, 20 of 30 escapes were further to the side |
| N4 | Lane choice: pass the herd wide from first sight | simulator 23-45% on a timed line, 4-20% with a goal | offline |
| N5 | Goal-seeking legs: a landmark's bearing or a pinned heading instead of a timed replay | 20.03's meadow leg reaches the stream without a replay | branch (`follow`, one landmark) |
| N6 | One planner module, called by the walk, the replay and the simulator | the same numbers from all three on one clip | todo |
| N7 | Disc planner: player and Pokémon as discs, 2 s horizon, margin about 2.5 player widths, nearest clear heading back to the line | simulator gate; gap and wall scenes with noticing off 44 and 43 of 50 | branch (2026-12-15) |
| N8 | Act on closest approach; beyond about 2.5 s to contact only a 10 degree bias | noisy scenes | now |
| N9 | Terrain as obstacles from the ground grid | slab and rock scenes | todo |
| N10 | Speed choice (run, walk, stop, at most 3 s) and a held gap | pinch and wall scenes | todo |
| N11 | Route graph and pure pursuit on the estimated pose; re-plan after displacement | teleport scenes | todo (needs W7) |
| N12 | Track intent (patrol, noticed, charging) and evasion by speed ratio | chaser scenes | todo |

### C. Control

| # | Item | Proof | State |
|---|---|---|---|
| C1 | Turns in steps, leg clock by progress along the line, back on the line at the leg's end | end pose within tolerance after a detour | draft WIP (in #1708) |
| C2 | Reads wait out the plan's own camera swings; no standing step | no stop in a leg after its first seconds | branch |
| C3 | Delay from decision to stick, measured | a number per console | todo |
| C4 | Pinned on a rock or a fence is noticed and left within a second | no battle on a pinned player (4 in E3) | todo |
| C5 | Recovery ladder: back up and turn from the hazard, jump or strafe, stop and re-locate, fly or reload | wedge scenes and wedge logs | todo (needs W6) |

### R. Recovery

| # | Item | Proof | State |
|---|---|---|---|
| R1 | Battle menu read over bright grass | reader tests | merged ([#1698](https://github.com/dayfine/GamePilot/pull/1698)) |
| R2 | `"wild": "flee_and_go"`: Run, sticks resume the same second | console: fled in 8.6 s and resumed | draft ([#1703](https://github.com/dayfine/GamePilot/pull/1703)) |
| R3 | Look around while the battle menu is up, set the heading from the goal landmark, then Run | heading after a flee within tolerance of before | todo |
| R4 | End checks that fail a lost walk: start pin, absent-landmark after a fall | false passes of 20.03 and 20.04 caught | branch |
| R5 | Reset by the fall's warp | 20.03 ends at the river rocks pose | branch |
| R6 | After a flee, run at once and away from the Pokémon beside the player | no second battle within 5 s of a flee (7 in E3; in `lanes` mode the walk stood 0.9 s, then turned back toward it) | branch `az-console`: no standing step after a battle (in `lanes` the camera goes back to its top pitch while the walk runs); in the first half second the turn that clears the nearest Pokémon within 2.5 s of running is taken and held 2 s, as from a "!". Loop tests. Sees only what the herd reader sees (no moths yet, P5). Console: not shown |
| R7 | Every step watches for a battle, camera steps and the wait before a run included | contact noticed within 2 s (E3: 4.7 s median on walks, 12-58 s on legs with no watch, never on camera steps) | todo |
| R8 | Run or fight, chosen by cost | E3: a flee costs 10 s, a won fight 25 s median, two unwon fights about 170 s | todo |

### I. Integration

| # | Item | Proof | State |
|---|---|---|---|
| I1 | 20.04's ledge legs with `lanes` | three passes in a row from a fresh save, each game | branch: 7 of 8 then 9 of 12 on Scarlet, 2 of 2 walks on Violet |
| I2 | 20.03's meadow leg: goal-seeking, lane, alert reaction | battle in at most 2 of 10 runs | todo |
| I3 | Research Station 2 and on | a recorded hand drive first | todo |
| I4 | `az-console` carved into reviewable PRs (readers alone, walk options with tests) | the branch is empty against main | todo |

## What the recorded battles say (E3, 2026-12-15)

92 run folders of plans 20.01-20.06, 58.9 minutes of walking, 54 wild battles in 40 runs, each
tagged from its frames (about one per second) and its log; 5 of the tags are weak. Data and
contact sheets: `padbridge/2026-12-15-area-zero-eval/battles/` (`report.md`, `battles.csv`).

| Cause | Battles | Layer to fix |
|---|---|---|
| In view, no avoidance on that leg | 21 | plan: turn avoidance on (I2, the handover at the ledge's end) |
| Player not moving for 2 s or more (camera step, pinned, standing after a battle, idle before a run) | 10 | plan and control (C2, C4, R7) |
| Reported 1.5 s or more before, walk did not turn away or turned toward | 7 | planner (N2's `rim` rule) |
| Attacked again within 5 s of a flee by the Pokémon beside the player | 7 | recovery (R6) |
| Avoidance on, no report until under 1.5 s before | 5 | readers (P7: 3 are Venomoth above the grid) |
| Turned away, caught anyway | 2 | reaction (N3, W3) |
| Never in view before contact | 2 | none in reach |

- The attacker was in a frame 3 s or more before contact in 31 of the 35 battles on a moving
  player (median 4.1 s). This is not a blind-spot problem.
- `lanes` on the first ledge leg is the one measured gain: 0.23 battles a minute (3 in 13.3
  minutes) against 1.68 without (4 in 2.4). Small counts, and the leg changed in other ways too.
- The leg along the rim is the worst at 1.51 a minute, from the `rim` rule and from flyers.
- A battle nearly always ends the run: in 20.04's later runs 1 of 14 runs with a battle passed,
  against 9 of 18 without.
- Girafarig 25, Venomoth 14, Jumpluff 4, Raichu 4, Corviknight 3, Chansey 2, Pawmo 1, Braviary 1.
- Alert marks: 61 events in 41 runs. 19 of the 54 battles show the mark on the attacker before
  contact, most of them only in the last frame (about 1 s).

## What the readers see (E1 and E2, 2026-12-15)

Scored with the real reader code on probe values from the daemon's own probe tool. Clips, labels
and the scorer: `padbridge/2026-12-15-area-zero-eval/perception/` (`report.md`, `score.py`).

| Reader | On | Result |
|---|---|---|
| `Meadow_pokemon` | 160 label frames of drive 4 | herd-coloured 160 of 284 (56%); under 1 s 15 of 20, 1-3 s 43 of 70, over 3 s 102 of 194; pale, lilac, pink, dark 0 of 118; flying 0 of 64 |
| `Meadow_pokemon` | false sightings | 22 in 160 frames: 18 on companions, 4 on the subtitle name bar's gold dots |
| `Meadow_pokemon` | warning time | 25 herd tracks came within 3 s: 2 never seen, median 1.5 s before the closest approach |
| `Ground_ahead` | 78 top-pitch frames of 20.04 runs | 47 of 50 Pokémon inside the grid marked (ground 25 of 28, flying 22 of 22); 0 of 269 grass cells marked; a bare patch or a companion reads the same as a Pokémon |

- Of the herd reader's 32 misses within 3 s, 22 were its player box, 4 its minimap test, 3 its
  other zones and only 3 the Pokémon's size. The closest pass of the drive was dropped by the
  minimap test.
- After the zone fix (the player's own box, a blob that starts inside the minimap's corner, a
  subtitle's name bar's dots), the same score: herd-coloured 207 of 284 (73%); under 1 s 16 of
  20, 1-3 s 60 of 70, over 3 s 131 of 194; 18 false sightings, all on companions; of the 25 herd
  tracks 2 never seen, median warning 2.5 s. The table above is the first score.
- Beyond 3 s most misses are blobs under the 100 pixel floor (63 of 92).
- The ground grid's offline values match the run's logged ones in 92% of 2080 cells.
- Drive 4 holds four "!" marks (14.5, 109.6, 111.9 and 117.1 s) and five "?" marks; `Alert_mark`
  (P4) finds the four and reads no "?" as one.
- Not measurable from this drive: true distance (the user moved the camera pitch), the grid's
  warning time (run frames are one per second at 640 wide), shade, Violet, and a view with
  companions and no Pokémon.

## Stages

1. **Measure** (E1-E4): a baseline for perception and a cause for every battle. Nothing else is
   turned on by guess after this.
2. **React** (P4, N3, R3, C2): the "!" read on console, the walk runs from it, a flee ends with a
   heading. A/B on 20.04's ledge and 20.03's meadow.
3. **Plan ahead** (P5-P8, W1-W4, N4-N6, E5-E6): the herd passed wide on a goal-seeking leg, with
   the planner the simulator tested.
4. **Carry over** (I1-I4): Station 2 onward, three passes in a row on both games, and the same
   readers offered to the SV hunts that walk open ground.

## Data

Hand drives, run frames, the offline detector, tracker, camera fit and simulator are in the
GamePilot data folder under `padbridge/` (`2026-12-14-area-zero-drive4*`,
`2026-12-15-area-zero-sim/`, `2026-12-15-area-zero-eval/`); the clip set that becomes a test moves
into the repo with E8.
