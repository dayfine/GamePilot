# Test cases of the Scarlet/Violet walks

Every case that a walk through Area Zero is tested on without a console: what it is made from, what
it must show, and where it runs. A console walk that fails adds a case here before its fix is run
on a console. What is counted over these cases, and the target of each count, is in
[metrics.md](/docs/research/sv-walk-tests/metrics.md).

## Where pictures come from

- **Our own runs** are named by run folder and picture time (`t_ms` in `frames/index.jsonl`). Their
  pictures and the numbers read from them may be checked in.
- **The walkthrough video** (YouTube `smTTrRm2fbg`) is named by its time only. No picture of it and
  no data made from it is checked in.

| Walk | Walkthrough | Own runs, by run folder |
|---|---|---|
| Entrance to Station 1 | 13:30-15:40 | `99.92-entrance-to-station-1-maps` |
| Station 1 to 2 | 19:30-21:20 | `99.97-area-zero-station-1-to-2` |
| Station 2 to 3 | 28:20-29:55 | `99.98-area-zero-station-2-to-3`, `99.90-station-2-to-3-by-legs` 1-18 |
| Station 3 to the cavern | 35:50-36:26 | `20.10-station-3-to-cavern` |
| Cavern to Station 4 | 37:59-39:52 | `20.11-cavern-to-station-4` |

## In CI

| Suite | Made from | Shows |
|---|---|---|
| `readers/test` | stills of our own runs, with shifted copies | each reader finds its thing, and nothing in the other readers' stills |
| `autostory/test/test_legs_on_recorded_walks` | numbers of six own walks, two for each of the first three walks (`leg_walks.json`) | where the legs end |
| `walk/dodging/test/test_leg_way_walks` | a made-up land | legs lead a whole walk over a river, past a tree, to the huts |
| `walk/live/test/test_live_leg_route` | a made-up meadow | the same through the live loop, with a battle and Pokémon in the way |
| `walk/live/test/test_walks_*` | the made-up meadow | dodging, walls, battles and talks |
| `walk/live/test/test_walk_on_ground` | where the kept Station 2 to 3 walks ran, and what their pictures showed there | the last two legs lead from past the river to the huts, also after a battle that turned the camera; a Pokémon ahead on the slope is dodged; running over an edge ends the walk; what is close by shows on its side |

No suite walks through recorded pictures: readers are tested on stills, and the walks take what a
picture shows from numbers. The first two legs over recorded ground are not in CI: too many
simulated walks from Station 2 still fall or stray from the route on them.

## Only on one machine

| Case | Made from | Must show |
|---|---|---|
| Clips T1, T6 | own Station 2 to 3 walks played to the real daemon as video | all four legs end, the talk opens |
| Clip W1 | an own walk that did not arrive | goes on until the clip ends |
| Six walks reread | `99.90-station-2-to-3-by-legs` 1-6 | which way each leg leads, picture by picture |
| Recorded walks replayed | the kept pictures of 29 own Station 2 to 3 walks and the seven failed ones | the leg leads towards the way on, picture by picture |
| Exact replay | the wire logs of the seven failed walks, each on the build that walked it | the same sticks as on the console; then, from 3 s before each sharp dodge, what the newer code does |
| Many walks on recorded ground | the same ground as in CI, by `walks_on_ground.exe` in the same folder | how many of many walks arrive, fall or leave the known ground, for two versions of the code |
| Picture simulation | the readings of 35 own Station 2 to 3 walks, on a map of where they ran | whole walks from start to huts, pushed off course at random |

The clips can't react to the sticks. The last two can, but only where one of the recorded walks has
been: elsewhere the outcome is unknown.

## The failed walks by legs, Station 2 to 3

| Walk | What went wrong | Case that covers it in CI |
|---|---|---|
| 1 | stopped by hand | - |
| 2 | pinned against a rock | `test_turn_from_wall`, on made-up readings |
| 3 | ran off the slope's left edge | none |
| 4 | the wall rule led too far right | the `wall-*` stills in `beyond-grass` |
| 5 | a shaded rock was taken for bare ground | the `boulder-face*` stills in `floor-underfoot` |
| 6 | pinned in a pocket between a boulder and the wall | `test_turn_from_wall` and `test_planned_turn`, on made-up readings; the pocket itself only in the picture simulation |
| 7 | ran into a boulder at the wall after a battle, took its shaded face for the riverbed, and followed the later legs in the wrong place | none |
| 8 | the huts were in view before the leg to them began, but it began with a turn away from them, into a corner of rock | "it begins to what was seen early" in `test_leg_way`, on made-up readings |
| 9 | a pale Pokémon was read as the river, which turned him into the cliff wall; later he ran off the slope's edge twice | none |
| 10 | at the bend he drifted right, away from the way between wall and river; then he was held at a rock corner and at the cliff by the river, where he kept running back to the old heading | none |
| 11 | after a battle the camera stayed too level to show the slope, and he slid off its left edge beside a boulder | the camera: "down again after a battle on a slope" in `test_camera_leveller`; the edge itself: none |
| 12 | he steered by ground seen before a battle, and by a heading that was off after running along a wall; more than eight battles ended the walk | `test_way_ahead` for the ground, `test_sent_sticks` and `test_ground_ahead` for the heading, on made-up readings; the battles: none |
| 13 | with wall and river both known he turned to the far wall, was held along it, came out far left and ran off the lawn's far edge | none |
| 14 | on the river bed he kept the heading he came down with, right of the crossing, into a gap between two rocks, and stayed there | none (far-grass rule in #2428 showed no gain in sim and needs a rethink) |
| 15 | past the river a rock hid the tree, which counted as passed; the huts behind a near rock were read in too few looks; then he was sent back over the river | `test_legs_walked` for the tree and for going back, on made-up pictures; `test_station_huts` for the huts, on two pictures of the walk |
| 16 | a white Pokémon (Altaria) was read as the dialog box, falsely ending the walk before the huts | `test_dialog_box` (`altaria-fills-the-screen`, `altaria-turning-to-battle`) |
| 17 | led 75-90 right into the cliff wall, swung ~80 degrees left when blocked, ran over one lawn edge onto a lower lawn, then straight over the next ledge into the abyss ("You hurried back" unhandled) | `test_turn_from_wall` ("no long turn toward an edge", #2468), `test_round_rock` ("round a drop on grass", #2469); the fall-recovery screen: none |
| 18 | after fleeing Floette, jumped from 68 to 107-116 right into the cliff foot as `along_river` flipped across 30 degrees, swung to -54, pinned on a boulder, and timed out wedged in rocks | `test_lane` ("blends smoothly as the sides part", "road heading turns gradually", #2470) |

## Not covered

- Pictures and sticks together, in CI.
- The falls of failed walks 9, 11 and 13: no simulated picture shows where the lawn ends.
- The fall of failed walk 3 and the first boulder of walk 7: the walks on recorded ground run the
  same way but have not repeated them.
- Station 1 to 2 by legs: the first lawn is unsolved.
- The other walks by legs: their landmarks have no reader.
- A fall: nothing recovers from one.
