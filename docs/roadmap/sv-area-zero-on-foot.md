# SV Area Zero on foot: issue log, lessons, design calls

The running record for SV AutoStory's walk from Research Station 1 to Station 2 in Area Zero
(Scarlet first; both games are saved inside Station 1). Update it after every console batch
and every simulator result, so the next session starts from here and not from memory.
Where the work stopped, and where every branch, PR, run and tool lives:
[sv-area-zero-handoff.md](sv-area-zero-handoff.md).
Wild Pokémon avoidance has its own plan in [sv-wild-pokemon-avoidance.md](sv-wild-pokemon-avoidance.md)
and design in [SV-Wild-Pokemon-Avoidance.md](../design/sv/SV-Wild-Pokemon-Avoidance.md).

## Where it stands (2026-12-16)

- No program run has reached Station 2. The furthest is the rock spot under the big tree
  (about a third of the way), in 3 of about 35 runs.
- Route: the user's simplified plane route `station-1-to-2-simple` (#1792): door → past the
  slab → the grey rock under the big tree, with an item's red beam on the rock's right →
  one long leg to Station 2. "Doesn't need to literally be 3 straight lines."
- Realistic simulator (corrected plane, rocks block, true tap rate, late readings), 50 seeds:
  99.57 arrives 3/50 with no battle and 5/50 with a battle push; 99.58 (new route points)
  23/50 and 15/50. The bar is 45/50 (90%). The old 50/50 came from a simulator that took the
  map as true.
- Console, plan 99.57: 0 of 3 arrived (rock face, battles near the door, too far right).

## Open issues

| # | Issue | Evidence | Status |
|---|---|---|---|
| S1 | The simulator must reproduce the console before its rates count | on the corrected plane with blocking rocks and real tap and lag: 99.47 arrives 48/50, 99.57 run 4 ends right 44/50, 99.56's old rule swings; 99.57 run 1's long wedge does not reproduce (rock pile placed only to ±9 s, flee detour not in the scene) | 3 of 4; run 1 being added |
| H1 | The plane's angles were too small and the focal length wrong. From recorded full circles (view back at its start): taps turn 0.088°/ms, the focal length is 1260 px at 1920 wide (the code used 367 at 640 and 1400 at 1920), and the plane's bearings need ×1.15 | 99.47's sticks on the corrected plane come within 0.4–0.6 s of the spot (3.5–4.3 s before); 99.57 run 4 ends 5.7 s right of it | settled; corrected plane `area-zero-station-1-to-2-scaled` on `sv-goal-walk-heading`; next: one focal constant in the code, simulator on the new plane |
| H4 | Per-leg heading shots from 99.47 run 2 fail their held-out gate: 99.47 run 4 logged frames in bursts (4.9 s gap), 99.47 never ran the past-slab → rim-boulder leg, and the last leg has no usable shot | `dev/sv/heading_refs.py` on `sv-goal-walk-heading` | parked until H1 |
| H2 | 99.57 run 4 went 25–30° right of the drive on the past-slab → rim-boulder leg | frame match against the drive, stick angle subtracted | waits on H1 |
| H3 | The walk assumes taps turn 0.085°/ms; the true rate is 0.088 (the earlier 0.094–0.102 came from the wrong focal length) | full circles, 6 series | to fix with H1 |
| B1 | After a battle the walk does not know where it is | battle pushes of 1–3 s; runs end lost | building: re-fix by landmark bearings, aim at the next route point, reset the time limit to the remaining distance |
| B2 | Battles before the goal walk (near the door) break the earlier alignment step | 99.57 testing-3 failed `landmark_not_seen` at the lone tree | open |
| A1 | Dodges have no side preference beyond "away from the Pokémon"; with the herd on the left and the goal on the left, every dodge pushes away from the goal | 99.57 run 4: all dodges right | building: prefer the goal's side when there is room, never toward a rock |
| A2 | The "!" escape turn is uncapped and ignores rocks | run 4 ran +21° at 29.9 s | building: cap at 45°, turn away from hazards |
| A3 | Ledges and drops: the walk fell off the rim | 99.55 run 3 | reader built (`Ground_ahead`, #1804); wiring pending |
| P1 | Some Pokémon are missed: the one on our line in 99.32 was never boxed | sightings replay | reader tuned; flyers and shade remain weak |
| N1 | The approach pictures for the rock spot are too narrow: a run that ended at the big tree did not match any of them on a 45° look-round | 99.58 run 1 | building: wider pictures, gated on run 1's end pose |
| S2 | The console walks never had a real landmark fix. With the daemon's SIFT matcher on 1573 console frames, every landmark crop fails (9–17 inliers, 15 needed): the daemon stretches each reference to a full frame and masks its centre and bottom. The arch's holds are all false (scale-0 fits, 641 of them with the arch out of view). The item beam gets no SIFT match. The rock-spot near picture never reaches its threshold | `dev/sv/perception.py`; with this perception in the sim, 99.58 arrives 2/50 (0/50 with a battle) | building: pictures that match as crops, reject degenerate fits, beam bearing from the colour reader |
| S3 | Landmark pictures now cut as full frames (landmark kept where it stood, the rest blacked out), with fits held to scale 0.3–3. Held out, three pass: ledge tree 62% of in-view frames with 0 false, stone arch 98%, big tree 82%. Dropped: waterfall, trunk-rock, rim boulder (matched the slab), item beam (neither SIFT nor the colour reader saw it) | `sv-goal-walk-perception` a2f2aab2c | the sim is still 2/50: next, fix by a camera look-round with range from scale, and arrive by the big tree's bearing and scale |
| A4 | The "!" escape turned 55–90° on the console (no cap yet) | 99.58 runs 1 and 2 | cap 45° done (`sv-goal-walk-escape`) |
| A5 | The walk had no map of the hazards, so escapes and dodges ran it off the rim (falls the top cause, 11/50 with the console's herd in the sim) | `sv-goal-walk-escape` e110c3674 gives the walk the plane hazards: 99.58 18→30 no battle, 15→20 battle push; falls 11→6 and 10→4; herd-left scene 29→50 | WIP: falls gate ≤2 not met (mostly after a battle with a 20–30° wrong fix heading); two meadow bars broke; lint not clean; friends not avoided |
| S4 | The 3 passing landmarks are bunched west (median spread 18°; 30° in only 19% of places), so a look-round fix can't pin the distance | `sv-goal-walk-perception` e2d9af677, `dev/sv/look_round_geometry.py` | next: range from scale, a landmark east or north of the route, a heading kept through battles, and the big-tree arrival rule |
| N2 | The friends walking with us block the path, and the simulator has no friends | 99.58 run 2 ended pressed against them | building: friends follow in the sim; the walk steps around them |
| R1 | A second daemon starts about 1 s after each run on the same run folder and empties `wire.jsonl` | blank input logs on 99.55 runs | open |

## Lessons

- **Measure each picture on real frames before the walk relies on it.** Landmark pictures
  were used for months of console runs without ever matching. Their gate is: holds on most
  in-view frames, rarely out of view, measured with the daemon's own matcher.

- **Measure scale from something that does not depend on it.** The tap rate and the focal
  length were each measured using the other, so both were off. A full camera circle (the view
  back at its start) fixes the turn rate with no image geometry; then the focal length follows.

- **Stopping on a reference shot needs shots from the approach.** Shots taken from the parked
  pose never matched on the way in (99.55: no frame above 16 inliers, and those were the HUD).
- **Late readings make a stop overshoot and a steer swing.** Reference readings arrive about
  0.8 s late. Steering that tapped again on an old reading swung ±20° (99.56). Fix: one tap,
  wait for a fresh reading past the settle time, half the error, a 5° deadband, a 15° cap.
  The walk-in now goes in 400 ms steps and checks a fresh reading standing still.
- **Uploading big reference images stalled the walk for 4–14 s** while its clock ran.
  The daemon now reads 64 KiB at a time, and a batch's clock starts when its sticks go out.
- **Matching against the hand drive's frames cannot steer.** The user weaves and taps the
  camera while driving, so the drive's heading is noisy (false alarms of 17–82° on a run
  that arrived) and the position along the route is good only to 3–5 s.
- **Dead reckoning alone drifts.** After every dodge the walk called itself "0.0 s off" with
  nothing on screen to confirm it. Something seen (a reference shot, a landmark bearing) has
  to close the loop.
- **Many short walks drift more than one long walk.** 99.50–99.53 split 99.47's single walk
  into five and none arrived.
- **macOS Camera permission follows the binary's path as well as its signature.** Each
  worktree's daemon build prompted again. Console runs now use one installed, signed copy.
  Any step that can raise a macOS prompt runs under a 60 s limit and notifies the user.

## Design calls (the user's)

- Avoidance is always on for moving legs; relying on no encounter is too fragile.
- Two ways to survive battles, ideally both: avoidance good enough that the planned route
  works, and landmarks to re-fix the position after a battle push. The camera can turn
  during a battle to look for them before choosing Run.
- Turns to avoid should be small (15–30°, not 60–90°), and the walk must return to its line
  without overshooting it. Without collisions, position from the inputs should be exact:
  it is merging vectors.
- Ignore humans. Parallel with a Pokémon → take the other side and let it pass. "!" means it
  will charge: run away from it.
- Keep the camera low enough to see the ground ahead.
- No learned detector (YOLO) for Area Zero: readers are colour and geometry.
- Hand drives are guidance, read together with their frames; each segment is proven before
  the next is added.
- Fail it in the simulator first, then fix it there, then the console. No point playing on
  the console while the parts are weak.
- Don't save at the rock spot; save only at Station 2 after 3 arrivals in a row.

## How a change is evaluated

1. **Simulator fidelity first.** The simulator must reproduce known console outcomes before
   its arrival rate counts: 99.56's old-rule swing, 99.57 run 1 stuck on the rock face, 99.57
   run 4 ending right of the spot, 99.47's arrivals.
2. **Simulator bar.** 45 of 50 seeds (90%) arrive, with and without a battle push, with leg
   angle error, tap over-turn and 0.8 s reading lag modelled.
3. **Offline replay** on recorded console runs for every new reading (hold one run out).
4. **Console:** three runs in a row without saving; each run graded on the map (walked path
   against the planned one).

## Run log

| Plan | What it tried | Console result |
|---|---|---|
| 99.47 | the user's sticks replayed, avoidance off | testing-2 and testing-4 reached the rock spot |
| 99.50–99.53 | split walks, trunk-and-rock search | none arrived (99.53: 0 of 3, all against rock walls) |
| 99.54 | one walk with avoidance, then search | run 1 walked past the target |
| 99.55 | stop on parked-pose reference shots | 0 of 3 (stall, never matched, fell) |
| 99.56 | steer by reference shots | swung ±20°, stopped |
| 99.57 | goal walk along plane route points | 0 of 3 (rock face; battles at the door; too far right) |
| 99.58 | 99.57 on the corrected plane, one focal length | 0 of 3 (sim predicted about half): run 1 reached the big tree but the look-round matched no spot picture; run 2 stopped short against the friends by the rim; run 3 lost after a battle |
