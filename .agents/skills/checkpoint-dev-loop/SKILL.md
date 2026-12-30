---
name: checkpoint-dev-loop
description: Self-correcting checkpoint development and debugging loop for GamePilot (2D grid, 3D fixed-camera, and 3D free-camera games). Use when authoring, tuning, or diagnosing a checkpoint plan, walk leg, reader, or probe.
---

# Checkpoint Dev Loop

Structured loop for building and debugging GamePilot checkpoints without blind timer tuning or long hardware retry cycles. See [REFERENCE.md](REFERENCE.md) for the per-game signal matrix, keyframe extraction recipe, and offline test patterns, [SWSH.md](SWSH.md) for Sword/Shield plan rules, and [SV-WALKS.md](SV-WALKS.md) for Scarlet/Violet walks by legs, which are backtested before a console run.

## Phase 0 — Pre-flight Topology & Signal Check

1. Load top-down ground truth first: `PokemonSimulation` map grids (FRLG/BDSP), reference map/minimap (PLZA/SV), or top-down schematics/guidebooks (SwSh/Octopath).
2. Identify the observable signals for each transition: warp fades, dialog boxes, HUD markers, `wall_slide` / `stop: wall` anchors, optical-flow progress, or tile coordinates.
3. Reject any leg that relies purely on an open-loop timer when a closed-loop anchor or screen probe is available.

## Phase 1 — Fast-Loop Isolation (~30–90 s)

1. Narrow execution to the active slice: `gamepilot run <program> --from <ID> --to <ID> --mode testing`.
2. On mGBA, add `--from-event <ID|N>` (and `--to-event <ID|N>`) plus `--speed <S>` to iterate in seconds.
3. On console games without save states, split checkpoints right after long cutscenes at a hard pose-resetting landmark (doorway, room warp, or in-game save) so every retry stays under ~90 s.
4. Keep every console run on the watch hub (`--watch`) and record frames (do not pass `--no-record` while debugging).

## Phase 2 — Self-Correcting Control

1. Drive state changes from screen/probe reads, never blind button sequences.
2. Anchor movement against geometry (`wall_slide` + `stop: wall`), fade transitions, or UI prompts rather than raw duration holds.
3. Track forward progress continuously (optical flow, minimap delta, or tile delta) and trigger stall abort/recovery within ~250–300 ms so stuck legs fail fast and cleanly.

## Phase 3 — Miss #1 Diagnosis Protocol

Do **not** re-run or tweak timers blindly after a failure. On miss #1:

1. Open the run folder and correlate `story.log`, `wire.jsonl`, and `frames/index.jsonl`.
2. Pull the four diagnostic keyframes: `event_start`, `last_moving`, `stall_onset`, and `failure`.
3. For multi-leg walks, maintain a local waypoint reference sheet (`scratch/<checkpoint>_<step>_waypoints.md`, template in [REFERENCE.md](REFERENCE.md)) recording one reference frame per leg, facing heading, landmarks/target bearing (Switch 3D horizontal FOV ≈ 70°, i.e. ±35° from center), blocked directions (fence/post/ramp/wall), and explicit change rationale before editing or pinning any waypoint.
4. Classify the root cause: geometry/angle drift, missed probe threshold, unexpected dialog/encounter, or timing race.
5. If a probe or template needs tuning, verify it offline with `probe_images` against the captured PNGs before touching hardware again.

## Phase 4 — Regression Lock-In & 3× Verification

1. Encode the diagnosed failure in an offline test before re-running console hardware:
   - Logic/action/recovery bug: unit test with `fake_game_steps` and `Matchers`.
   - End-to-end plan/reader sequence: save/update a `wire.jsonl.gz` fixture and verify with `gamepilot replay checkpoint <wirelog> <plan>`.
2. Run `cd src && opam exec -- dune runtest` and `sh dev/lint/lint_ocaml.sh`.
3. Run the isolated checkpoint on hardware (or mGBA first for GBA games), then verify **3× consecutive console passes** without manual intervention.

## Stop Conditions

Stop and escalate to the user instead of continuing to loop when:

- **2 consecutive misses** on the same leg without a new falsifiable hypothesis from keyframe/wire evidence — for console multi-leg walks, switch to interactive `gamepilot ctl` stepping from the last good waypoint instead of re-running the full checkpoint.
- **Cycle time > 90 s** on console because a checkpoint cannot be split cleanly behind an unskippable cutscene.
- **Unobserved state** where no existing probe can distinguish the failure mode (propose a new probe or daemon change first).
- **Hardware/capture instability** (dropped frames, disconnected controller, or another process driving the Switch).
