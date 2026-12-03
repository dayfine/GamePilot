---
name: waypoint-walk-bringup
description: Maintain a per-waypoint reference frame table with heading, landmarks, blocked directions, and change rationale when authoring or tuning multi-leg 3D/overworld walks. Use when bringing up or debugging multi-leg walk plans (e.g., SV, PLZA, SwSh checkpoints), diagnosing walk_failed timeouts, or adjusting stick/heading legs.
---

# Waypoint Walk Bring-Up

Never tune a multi-leg walk by eyeballing `failure.png` alone and guessing angles in memory. Maintain a local waypoint reference sheet so every heading or duration edit is grounded in a specific observed frame.

## Workflow

1. **Create a waypoint sheet** in `scratch/<checkpoint>_<step>_waypoints.md` before editing any walk legs.
2. **Extract one reference frame per leg** from `<run-dir>/frames/index.jsonl` (filter by `"step":"<event_id>"` and pick the tick right at the end of each leg's duration, plus the first frame after each camera turn).
3. **Inspect each leg's frame and fill the table**:
   - **Facing heading**: compass degrees from the run log (`camera turn`) and minimap `N`.
   - **Landmarks & target bearing**: estimate target bearing from horizontal frame position (Switch 3D camera horizontal FOV is ~70°, i.e. ~±35° from center; e.g. 14% left of center ≈ −10° from facing heading).
   - **Blocked directions**: every obstacle visible around the player (fence, corner post, ramp, cliff, wall) with approximate compass bearing.
   - **Change rationale**: explicit reason for adding, removing, or modifying a leg, citing the reference frame.
4. **Edit one waypoint at a time** (or replace downstream legs only from a verified, unobstructed reference frame).
5. **Stop-loss on full-checkpoint retries**: if the same walk step fails twice on full-checkpoint runs, stop re-running the whole checkpoint from the start and step interactively with `gamepilot ctl` from the last good waypoint to measure headings and durations directly.

## Waypoint Sheet Template

```md
# <checkpoint-id> — `<event-id>` Waypoint Reference

Source run: `<run-dir>`

| Leg | Heading (deg) | Duration (ms) | Ref Frame | Facing & Landmarks | Blocked Directions | Change Rationale |
|---|---|---|---|---|---|---|
| Start | `274.7` | — | `frames/000225.jpg` | East lane after Trainer 1. | East outer fence (`~105°`). | Baseline. |
| 1 | `19.1` | `7000` | `frames/000234.jpg` | NNE up east lane; ramp on left-rear, short fence ahead-left. | East fence (`~105°`), inner fence ahead-left (`~330°`). | Shortened from `8000ms` (hit corner post between ramp and fence) so leg 2 crosses the ramp. |
| 2 | `284.0` | `5600` | `frames/000247.jpg` | Center-west square; facing `10.2°`, Trainer 2 visible at ~36% from left (`~0.0°` due North) across open ground. | Ramp at `~25°`, fence at `~345°`, inner fence behind-east (`~115°`). | Keep `284.0° 5600ms`; unobstructed sightline to target. |
| 3 | `0.0` | `0` (until dialog) | — | Direct line to Trainer 2. | None along `0.0°`. | Replaced `10.2° + 115.1°` (which turned east into inner fence) with `0.0°` straight to target. |
```

## Checklist Before Editing a Plan

- [ ] Every leg in the walk has a reference frame from `frames/index.jsonl` (not just `failure.png`).
- [ ] Every edited or pinned waypoint records facing heading, landmarks/target bearing, and blocked directions.
- [ ] Change rationale states which obstacle was hit or why the new bearing clears it.
- [ ] No machine-specific paths enter committed plan notes or repo files.
