---
trigger: always_on
harness: project
---

# Self-Correcting Checkpoint Dev Loop

Always-on engineering and iteration guardrails for checkpoint development across all GamePilot games (2D grid, 3D fixed-camera, and 3D free-camera).

1. **Ground truth before route tuning.** Inspect top-down geometry before editing walk legs or coordinates: `PokemonSimulation` map grids (`data/games/<game>/maps`) for FRLG/BDSP, reference maps or minimaps for PLZA/SV, and top-down schematics or guidebooks for SwSh/Octopath. A new SwSh area gets a waypoint map (`src/games/pokemon/swsh/maps/`, walked by `walk_route`) before any timed leg; its `reference_source` cites a public URL or guidebook page, never a local path.
2. **Read screen and probe state; never guess.** Every state transition (menu, dialog, battle, room load, movement) must read pixels or probes rather than firing blind button sequences or open-loop waits.
3. **Prefer closed-loop anchors over timers.** Use `wall_slide` + `stop: wall`, screen fades, dialog/UI readers, and progress tracking (optical flow, minimap, or tile position) instead of timed walks. Detect stalls and abort or recover fast (~250–300 ms).
4. **Keep each tuning cycle under ~90 s.** Isolate the failing slice with `--from ID --to ID` (and `--from-event` + `--speed` on mGBA). On console games, split checkpoints behind long unskippable cutscenes at a hard pose-resetting landmark or save point so retries stay short.
5. **Diagnose keyframes on miss #1 and pin a reference frame per waypoint.** On the very first failure, inspect four keyframes (`event_start`, `last_moving`, `stall_onset`, `failure`) from `frames/index.jsonl`, `story.log`, and `wire.jsonl` before touching timings or legs. For multi-leg walks, maintain a local per-waypoint reference sheet (reference frame, facing heading, landmarks/target bearing, blocked directions, and explicit change rationale) before pinning or editing any leg. Validate new or adjusted probes offline with `probe_images` before re-running hardware.
6. **Lock every fix offline before 3× console verification.** Capture every diagnosed bug as a unit test (`fake_game_steps` with `Matchers`) or a wire-log replay (`wire.jsonl.gz` via `gamepilot replay checkpoint`) before running the 3× consecutive console pass gate.

Full step-by-step workflow and per-game recipes: `.agents/skills/checkpoint-dev-loop/SKILL.md`.
