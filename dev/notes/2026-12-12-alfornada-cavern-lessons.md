# Alfornada Cavern lessons, 2026-12-12

SV AutoStory 12.03 (Scarlet, console A): ride from the cave mouth (524, 793) on
`south_province_six` to the u-turn (897, 939), about 400 map px that the user drives by hand
in about 30 s. It took most of a day. This note records what cost the time, what was learned,
possible improvements from small to hard, and a design sketch for driving by vision.

## What cost the most

1. **Trusting reads that were never checked.** The aim confirm (#1511) searched the map
   between the hold's reckoned end and the pin, which for an aim leg are the same point: a
   circle of about 25 px round the pin. A ride a rock stopped short read 0.63 on the circle's
   edge, was refused, and the route went on from points it never reached. Running the reader
   offline on the run's own probe pixels (wire log) found it in minutes; blaming the reader
   first cost hours. Fix: search from the leg's start to the pin.
2. **"Passed" without a verified end.** The scratch reverse run and the first 12.03 runs said
   PASS while pinned against a wall: their last checks failed and the walk took the planned
   points as reached.
3. **Blind holds.** Timed holds ran in full into rock; nothing noticed the stall. With the
   camera pitched down, even the frames afterwards showed only ground.
4. **Guessing instead of seeing.** A drive dead-reckoned from inputs with a fitted camera rate
   was presented as the user's route. It only made sense once frames were recorded and the
   user marked waypoints on the zoomed map.
5. **Wrong-sized reactions.** Asked "what next" at an informative spot, I reloaded and planned
   a full rerun, losing the spot; the answer was "one step right". The opposite mistake too:
   probing one slow step at a time let wild Makuhita and Hariyama catch me four times and
   burned all fire PP. Move first, correct on the move; one command does the move and the shot.
6. **Console state.** Stopping runs mid-reload left the console on user select or the title.
   Frames were deleted before checking what the next step needed (the wp3-to-mouth part of the
   user's recording is gone). Earlier, forgetting `--no-save-after-pass` overwrote saves.

## Lessons

- The zoomed map reads 0.83-0.98 everywhere in this cave, under the town too, when the search
  window is right. It is the ground truth, to a few px.
- The minimap is useless here (icons; it draws the town above, not the cave). Its N marker
  still gives the camera heading.
- Tilt the camera so the vanishing point sits mid-screen; re-tilt after mounting and on slopes.
  Near level about 0.06 s of right stick moves the view a tenth of the screen.
- The user's route is mostly straight; the passage bends gently. Straight legs plus one or two
  map-checked corners are enough.
- Pass wild Pokémon on their far side, keep riding, and flee battles at once while probing.
- Get routes from the user recorded: frames plus waypoints they mark, not dead-reckoned inputs.
- After every run, a per-leg sheet (forward frame at the hold's end, map read, px off the
  target) shows a stall at a glance.

## Possible improvements, small to hard

1. A walk whose final check does not read must not pass. (small)
2. A camera tilt step in plans: done in 12.03 with `timed_sticks`; better a `tilt_up` that
   measures the horizon. (small)
3. Stall detection inside holds: the frame stops changing while the stick is held, so stop
   and map-check. (medium; it would have caught every wall that day)
4. Map checks that stand on any strong read inside the leg's window (in #1511), and every read
   logged with its offset from the target so the per-leg sheet comes from the run. (small)
5. The per-leg sheet in the run record; it is a scratch script today. (medium)
6. A "flee wild battles" option for travel walks in crowded caves, and a PP check that refills
   from the bag before cave checkpoints. (medium)
7. Steer by the vanishing point: keep the opening's centre mid-screen while riding, as the user
   does; the map only confirms corners. (hard; what would make cave routes robust)
8. A closed-loop camera turn on the minimap's N marker in one quick call; it also fixes the
   turn that froze near crowded minimap icons. (medium)
9. A faster map read: about 5 s (Y, zoom, read, B) is what lets wild Pokémon reach the player.
   Under 2 s, or reads from the frames the run already records. (medium-hard)
10. A standard recording mode, padbridge plus frame capture, whenever the user drives. (small)

## Design sketch: driving by vision

With vision the map read is not needed for steering: vision steers, the map is an occasional
GPS fix, the route is the guide. Nothing here is Pokémon-specific; it fits any third-person 3D
game with a camera stick.

**Two speeds.** A fast reflex loop (10-30 Hz, daemon probes and OCaml control): keep the
vanishing point in the middle third, keep the stick on the heading, catch a stall, flee a
battle the moment its menu shows. A slow planner (every 1-5 s, a model): read a frame, see the
passage, rocks, Pokémon and openings, and set the next leg's heading and length with the route
as the guide, without stopping the ride. The map read (about 5 s) only at leg ends or when the
planner is unsure.

**True time.** Every frame carries its capture time; every decision and input its time made
and time applied. The planner plans from the predicted pose: the frame's pose plus velocity
times (input time - capture time). At a 3 s planning delay and 13 px/s that is about 40 px,
the size of the day's misses. Measure the latency (press, then see when the frame changes);
don't assume it. Frames already carry `t_ms`/`unix_ms`, programs have `now`, and dead reckoning
has a measured speed; what is missing is stamping decisions and predicting from them.

**Seeing.** Camera pose: estimate the horizon or vanishing point and keep it in the middle
third. Free space: the part of the lower screen that continues the floor under the player; the
steering target is the centre of its far edge, pulled toward the route's bearing. Obstacles:
non-floor in the lower-centre band; wild Pokémon as sprites with a keep-out margin, passed on
their far side. Ego-motion: image flow gives speed and turn rate, and a stall at once.

**Planning.** Global: waypoints, or a bearing per stretch. Local: score candidate headings
(-40 to +40 degrees) by free floor ahead, closeness to the route bearing and distance from
obstacles; hold the best for the predicted time; rescore each frame and change heading
smoothly.

**Layers.** The daemon measures pixels (horizon row, floor mask, image flow, stall); OCaml
decides (reflex control, leg choice); the slow planner sits above as a program step.

**First steps with today's infra.** (1) Stall detection from frame change inside holds.
(2) A horizon probe and a tilt keeper. (3) Timestamped decisions and forward prediction in aim
legs. (4) A free-floor probe that biases steering within a leg. (5) A slow planner in the loop
over a fast interface (frames in, heading targets out) instead of one shell call per step.

The hard parts: dark caves make floor detection unreliable, moving Pokémon need tracking, and
a slow planner is only safe if the reflex loop covers the next few seconds alone.
