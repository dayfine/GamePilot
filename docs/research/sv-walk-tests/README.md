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
| Station 2 to 3 | 28:20-29:55 | `99.98-area-zero-station-2-to-3`, `99.90-station-2-to-3-by-legs` 1-7 |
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

No recorded picture of Area Zero is walked through in CI: a reader is tested on stills, a walk on
made-up land.

## Only on one machine

| Case | Made from | Must show |
|---|---|---|
| Clips T1, T6 | own Station 2 to 3 walks played to the real daemon as video | all four legs end, the talk opens |
| Clip W1 | an own walk that did not arrive | goes on until the clip ends |
| Six walks reread | `99.90-station-2-to-3-by-legs` 1-6 | which way each leg leads, picture by picture |
| Recorded walks replayed | the kept pictures of 29 own Station 2 to 3 walks and the seven failed ones | the leg leads towards the way on, picture by picture |
| Exact replay | the wire logs of the seven failed walks, each on the build that walked it | the same sticks as on the console; then, from 3 s before each sharp dodge, what the newer code does |
| Picture simulation | the readings of 35 own Station 2 to 3 walks, on a map of where they ran | whole walks from start to huts, pushed off course at random |

The clips can't react to the sticks. The simulation can, but only where one of the 35 walks has
been: elsewhere its outcome is unknown.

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

## Not covered

- Pictures and sticks together, in CI.
- Station 1 to 2 by legs: the first lawn is unsolved.
- The other walks by legs: their landmarks have no reader.
- A fall: nothing recovers from one.
