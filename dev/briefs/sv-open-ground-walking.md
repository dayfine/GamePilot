---
class: sv-open-ground-walking
targets: sv.autostory/20.03*, sv.autostory/20.04*, sv.autostory/20.06*, sv.autostory/20.08*, sv.autostory/20.10*, sv.autostory/20.11*, sv.autostory/20.12*, sv.autostory/99.*-area-zero-*
resource: console-a
status: draft
---

# Ramp-up brief: sv-open-ground-walking

SV AutoStory walks on open ground with no usable minimap: Area Zero from Research Station 1
onward. The code, plans, planes and simulator live on the draft branch of #1834
(`sv/autostory-area-zero-overnight`), not on main; paths below are on that branch. Targets
cover both forms `console_run.sh` gives a checkpoint (`sv.autostory/20.06` as typed, or the
full id). The locks (20.05, 20.07, 20.09) and the finale (20.13) are not walks: not covered.
Rule: `.agents/rules/ramp-up-brief.md`.

## 1. Acceptance verifier

- Accepted when: `gamepilot run sv.autostory --mode verification` passes the checkpoint 3 runs
  in a row on the game being run; Scarlet and Violet are proven separately (Violet differs).
  For 20.06 the end is `station_2_scene`'s `dialog_race`: Station 2's arrival dialog appears.
- Cost per run: 3-5 min of console A (run folders of 12-16/17: failed runs median 2.9 min,
  passes 4.5-5.2 min). Whether that includes the save reload: UNKNOWN, read it off a baseline run.
- Scarce resource: console A (`console-a` in consoles.json), one program at a time.

## 2. Cheaper tiers

- Tier: unit and reader tests (`dune test` of `sv/readers`, `sv/actions/walk`,
  `sv/checkpoints/plan_format`; seconds)
  - Can test: a reader's answer on stored frames, goal-walk geometry, plan parsing.
  - Cannot test: whether a walk arrives; terrain; the herd.
  - Predicts above: never checked against the console. All pass at the branch tip.
- Tier: meadow_sim (`sv/meadow_sim`, `meadow_sim_report`, 50 seeds on a plane and a scene; minutes)
  - Can test: the real walk and dodge code among a simulated herd on the plane, reader lag and
    noise, falls over the plane's drawn hazards, wedges on drawn rocks.
  - Cannot test: real terrain (the ramp's slope and edges are hand-drawn), reader misses beyond
    its noise model, whether an arrival dialog fires, the camera after a real flee.
    Station 2 to 3 (20.08) has no scene at all.
  - Predicts above: NO, untrusted. Station 1 to 2 passed 49/50 quiet and 43/50 with the herd,
    while the console passed 20.06 in 4 of 33 Scarlet runs and 1 of 30 Violet runs (#1834
    handoff); the herd-left scene fell to 34/50. It must reproduce the console's two failure
    steps (`to_ramp_foot`: a fall's warp dialog; `station_2_scene`: no arrival dialog) before
    it judges a change.
- Tier: real-frame replay (`perception_eval replay`, `dev/sv/position_replay.py`,
  `dev/sv/perception.py`; open loop on a recorded run's frames; minutes)
  - Can test: readers and landmark fits on real frames, the walk's believed pose against the
    hand drive's frames.
  - Cannot test: anything closed loop; a changed walk sees other frames.
  - Predicts above: UNKNOWN, no check recorded. Most 12-17 runs lost their frames to the
    2-day cleanup, so it has little console data to replay.

## 3. Readable state and recorder

- Readable state: per frame, the probes `sv.meadow_pokemon`, `sv.cave_pokemon`, alert and
  curious marks, item beams, `Station_huts`, `Yaw_compass`; per straight, a landmark fix
  (bearings of plane landmarks, giving place, heading and rms) logged beside the dead-reckoned
  place. Area Zero's minimap is frozen, so it gives no position.
- Recorder: each run folder keeps `story.log` (straights, reckoned ends, landmark fixes,
  dodges), `watch_plan.json` (events done), `failure.png`, a `RESULTS.tsv` row, and frames
  (1 Hz, 640 wide) plus `wire.jsonl` (probe results). Frames and wire log are deleted 2 days
  after the run (`Runs_gc_policy.default_ttl`). A recording run adds `--record-every-ms 200
  --record-width 1280` (about 5 Hz, the rate the replay scripts used) and its `frames/` and
  `wire.jsonl` are copied out before then; frames used as test fixtures go to the readers'
  test images. Agents look at frames only at 640x360.

## 4. Ground truth

- Demonstration: the user's 2026-12-15 Violet hand drive of Station 1 to 2 (padbridge
  session `area-zero-station-2-drive` in `$GAMEPILOT_PADBRIDGE`; placed on the plane in
  `planes/area-zero-station-1-to-2.drive-frames.json`); the walkthrough video smTTrRm2fbg
  (Scarlet, Station 1 to ramp foot 92 s at 19:32-21:08) with its digest of legs and 34
  waypoint frames on the local, unpushed branch `docs/sv-area-zero-walkthrough`. Use inputs
  together with frames, never alone (skill `sv-hand-drive-to-legs`). No hand drive of
  Station 2 to 3: UNKNOWN whether the video's Section 3 frames are enough.

## 5. Graded number

- Graded number: route progress, in plane seconds along the plan's route (20.06:
  `station-1-to-2` on `area-zero-station-1-to-2-scaled`, 84.9 s door to Station 2): the last
  landmark fix's place, else the reckoned place, at the run's end, projected on the route.
  It must still be built: a parser of `story.log`'s goal-walk lines. Until then
  `console_run_trials.py`'s measure, events done (of 8 for 20.06, of 13 for 20.08). 20.08's
  timed legs log no place: UNKNOWN how to grade them before a recording run gives frames.
- Better is: higher

## 6. Restore point

- Restore point: the in-game save at the checkpoint's start (Violet inside Station 1 for
  20.06; Scarlet inside Station 3 for 20.10). Scarlet cannot rerun 20.06/20.08 without
  replaying the story; whether a warp back re-triggers Station 2/3's scenes: UNKNOWN.
  A shorter one is a save near the ramp top (plan `99.80-save-here`) then `--from-event`;
  UNKNOWN whether that start is repeatable.
- Replay cost: about 1.5-2 min from the Station 1 save to the ramp (exit, align, then the
  goal walk); the exact time to each failing step: UNKNOWN, read it off a baseline run.

## 7. Stop rules and budget

- Budget: before the simulator reproduces the console: at most 4 baseline and 4 recording
  runs (about 40 min of console A), no probe, no verification, no route tuning.
- Stop: two baselines failing at the same step for the same seen cause are enough: no third,
  move the question to the simulator. Retests use `--no-save-after-pass`. Any change to
  readers or avoidance fails then passes in meadow_sim and the real-frame replay before the
  console. Keep the standing rules: hand readers on "differs from green ground" (no learned
  detector, no fork YOLO model); few legs ending on checkable anchors; straight legs from a
  certain start at an exact heading. About 1 h or 10 runs without 3 of 4: step back.
- Escalate: at a park ask the user for one of: a hand drive (padbridge) of the ramp descent
  and the Station 2 arrival on Violet; a split of 20.06 at the ramp top; or an unpark after
  the simulator reproduces the console. Park console A at HOME with keep-awake first.
