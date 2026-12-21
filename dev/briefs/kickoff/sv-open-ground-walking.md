# Kickoff: SV open-ground walking (Area Zero)

For the session that restarts this work, on any agent CLI. It names files in this repository
only. The brief is `dev/briefs/sv-open-ground-walking.md`; this page is the order of work.

## Read first

1. `dev/briefs/sv-open-ground-walking.md`: the seven parts, the budget and the stop rules.
2. `.agents/rules/scarce-runs.md` and `.agents/rules/ramp-up-brief.md`: how a console run is
   started and what the gate refuses.
3. The header of `dev/scarce/console_run.sh`: the one way to start a console run.
4. `dev/notes/handoff-sv-autostory-area-zero-overnight-2026-12-17.md` on branch
   `sv/autostory-area-zero-overnight` (#1834): what was tried and where each game's save is.
5. `.agents/rules/operating-rules.md`, the console sections: one program on a console at a
   time, and how to park a console when you stop. Frames are read at 640x360 only (brief, part 3).

## Set up

- The walks' code, plans, planes and simulator are on the #1834 branch, which predates the gate.
  Merge `main` into it first; until then `dev/scarce/console_run.sh` does not exist there and a
  build made there does not ask the gate.
- Before any run: `sh dev/scarce/console_run.sh --dry-run ...` and check the target it prints
  against the brief's `targets:` line.
- Saves: Violet inside Research Station 1 (next 20.06), Scarlet inside Research Station 3 (next
  20.10). Take one 640x360 shot and confirm before the first run.
- Check the capture feed (`gamepilot ctl status`) before the first run: a daemon started by a
  program without the Camera permission gets no frames.

## Order of work

1. **Baseline, console: 2 runs of 20.06 on Violet.** `--kind baseline`, with `--mode testing
   --retries 0 --no-save-after-pass --options game=violet`. From `story.log` write down the
   failing step, the last landmark fix and the time from the save to each step. These fill the
   brief's two "read it off a baseline run" unknowns.
2. **Recording, console: 2 runs of 20.06 on Violet.** `--kind recording`, the same flags plus
   `--record-every-ms 200 --record-width 1280`. Copy `frames/` and `wire.jsonl` out of the run
   folder the same day: run folders lose both after 2 days.
3. **Offline: the graded number.** A parser of `story.log`'s goal-walk lines that gives route
   progress in plane seconds (brief, part 5), with a test.
4. **Offline: make the simulator fail as the console does.** Build a meadow_sim scene from the
   recordings until it fails at `to_ramp_foot` and at `station_2_scene` at about the console's
   rate. Settle the ramp foot first: the plan note, the goal walk and the scaled plane give
   three different coordinates for it.
5. **Then** record the tier result with `sh dev/lib/scarce-run.sh tier`, set the brief to
   `status: checked`, and open a PR that sets `SCARCE_BRIEF_DIR=dev/briefs` in
   `dev/scarce-run.conf`.

## Not yet

- No probe or verification run, and no change to routes, thresholds or 20.x plans, before step 4
  is done. The budget until then is 4 baseline and 4 recording runs.
- No 20.06 or 20.08 on Scarlet: its save is past them.
- No learned detector: readers stay hand-written on "differs from green ground".
- Do not watch a running launch; start it in the background and read the verdict it prints.

## When stuck

A question is not a block: decide, write it under "Decided without you" or "Open questions" in
the PR, and go on. When the gate parks the target, ask the user for exactly one of the things on
the brief's Escalate line, park console A at HOME with keep-awake, and work the offline steps.
