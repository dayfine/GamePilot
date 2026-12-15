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
Nothing reads the "!" on console yet. No console comparison of avoidance on against off exists.

## Work tracks

State: **merged**, **draft** (a PR, held), **branch** (on `az-console`, no PR), **offline**
(scripts and data only), **now** (being built), **todo**.

### E. Evaluation

| # | Item | Proof it is done | State |
|---|---|---|---|
| E1 | Clip set: 12-16 five-second clips from drive 4, with hand-checked Pokémon labels | `clips.json`, `labels.json`, a second look at a sample | now |
| E2 | Perception score for the herd reader and the ground grid | one command prints recall by class and distance, false sightings, warning time | now |
| E3 | A cause for every battle in the recorded 20.x runs | table of battles by cause, plan and leg | now |
| E4 | Run recording: the last seconds at 10 frames per second with reader values, written on a battle, an alert or a fall | a run's folder holds the window; a battle's cause is decidable from it | todo |
| E5 | Planner replay: recorded clips through the readers and the real planner | clearance and side chosen per clip, against the user's | todo |
| E6 | Simulator that calls the real planner, agents fitted from clips | battle rate per planner with fitted numbers | offline (own planner, guessed numbers) |
| E7 | Console A/B protocol: N runs of one leg with the feature on and off | a table with denominators in the PR that turns a feature on | todo |
| E8 | A few clips as CI tests | reader and planner results pinned on them | todo |

The tools go in `dev/eval/`, beside the route pace eval.

### P. Perception

| # | Item | Proof | State |
|---|---|---|---|
| P1 | `core.find@1`: HSV ranges and each blob's ring share | daemon tests, protocol v1.30 | merged ([#1706](https://github.com/dayfine/GamePilot/pull/1706)); a fix in draft ([#1712](https://github.com/dayfine/GamePilot/pull/1712)) |
| P2 | Herd reader `Meadow_pokemon` (orange-yellow on grass) | 20 real frames and their colour shifts | draft ([#1707](https://github.com/dayfine/GamePilot/pull/1707)) |
| P3 | Ground grid `Ground_ahead` (top pitch, grass or not) | real frames as tests; E2's score | branch |
| P4 | Alert mark `Alert_mark` (the "!") | every alert event of drive 4 found, none invented; frames from runs as tests | offline prototype: 4 of 4 events on drive 4, 47 marks in run frames, 40 of 40 checked real |
| P5 | More classes: dark, pale, pink, lilac; shade | E2's recall per class | offline (pink and lilac only) |
| P6 | Tracks: sightings joined across frames, velocity, persistence | track continuity on the clips | offline |
| P7 | Flyers: dark shape against cliff or sky, or its shadow | recall on the clips with a flyer | todo |
| P8 | Companions masked out of the near readings | false sightings near the player in E2 | todo |
| P9 | Landmark readers for a leg's goal (Station 1's huts by stripe colour) | real frames as tests | branch (`Station_huts`); aim step in draft ([#1711](https://github.com/dayfine/GamePilot/pull/1711)) |

### W. World model and prediction

| # | Item | Proof | State |
|---|---|---|---|
| W1 | Screen row to seconds of running, per camera pitch | step shots: out and back closes within 15% | offline (fit for two pitches) |
| W2 | Camera policy: one middle pitch for both ranges, or a glance | E2 at each pitch | todo |
| W3 | Species numbers fitted from clips: sight range and cone, alert delay, chase speed | prediction error at 1 s and 2 s | todo (guesses in the simulator) |
| W4 | Track state: unaware, alerted, chasing, left behind | alerts called against labelled alert events | todo |

### N. Planning

| # | Item | Proof | State |
|---|---|---|---|
| N1 | `wide_berth`: turn around what is in view, then back | simulator 53-85% battles: weak, likely replaced by N4 | draft WIP ([#1708](https://github.com/dayfine/GamePilot/pull/1708)) |
| N2 | `lanes` and `rim`: near dodge on the ground grid, a rim never turned toward | 20.04 passes; E7 on its ledge legs | branch |
| N3 | Alert reaction: head away from the mark's bearing, keep running | simulator with alerts; E7 | todo |
| N4 | Lane choice: pass the herd wide from first sight | simulator 23-45% on a timed line, 4-20% with a goal | offline |
| N5 | Goal-seeking legs: a landmark's bearing or a pinned heading instead of a timed replay | 20.03's meadow leg reaches the stream without a replay | branch (`follow`, one landmark) |
| N6 | One planner module, called by the walk, the replay and the simulator | the same numbers from all three on one clip | todo |

### C. Control

| # | Item | Proof | State |
|---|---|---|---|
| C1 | Turns in steps, leg clock by progress along the line, back on the line at the leg's end | end pose within tolerance after a detour | draft WIP (in #1708) |
| C2 | Reads wait out the plan's own camera swings; no standing step | no stop in a leg after its first seconds | branch |
| C3 | Delay from decision to stick, measured | a number per console | todo |

### R. Recovery

| # | Item | Proof | State |
|---|---|---|---|
| R1 | Battle menu read over bright grass | reader tests | merged ([#1698](https://github.com/dayfine/GamePilot/pull/1698)) |
| R2 | `"wild": "flee_and_go"`: Run, sticks resume the same second | console: fled in 8.6 s and resumed | draft ([#1703](https://github.com/dayfine/GamePilot/pull/1703)) |
| R3 | Look around while the battle menu is up, set the heading from the goal landmark, then Run | heading after a flee within tolerance of before | todo |
| R4 | End checks that fail a lost walk: start pin, absent-landmark after a fall | false passes of 20.03 and 20.04 caught | branch |
| R5 | Reset by the fall's warp | 20.03 ends at the river rocks pose | branch |

### I. Integration

| # | Item | Proof | State |
|---|---|---|---|
| I1 | 20.04's ledge legs with `lanes` | three passes in a row from a fresh save, each game | branch: 7 of 8 then 9 of 12 on Scarlet, 2 of 2 walks on Violet |
| I2 | 20.03's meadow leg: goal-seeking, lane, alert reaction | battle in at most 2 of 10 runs | todo |
| I3 | Research Station 2 and on | a recorded hand drive first | todo |
| I4 | `az-console` carved into reviewable PRs (readers alone, walk options with tests) | the branch is empty against main | todo |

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
