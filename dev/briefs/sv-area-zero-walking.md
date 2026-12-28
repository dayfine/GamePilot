---
class: sv-area-zero-walking
targets: sv.autostory/20.0?-area-zero-*, sv.autostory/20.1?-area-zero-*, sv.autostory/99.98-station-2-to-3
resource: console-a
status: checked
---

# Ramp-up brief: sv-area-zero-walking

One page, written before the first probe or verification run on SV Area Zero
overworld walking (where both the minimap compass and zoomed Y-map are
disabled). Checked by `sh dev/lib/brief-check.sh check`.

## 1. Acceptance verifier

- Accepted when: `gamepilot run sv.autostory --console console-a --mode verification` passes 3 trials in a row (`SCARCE_ACCEPT_PASSES=3`) on the target checkpoint.
- Cost per run: 1.5 to 3.0 minutes of real-time Switch Console A time per trial (including ~35 s game reload).
- Probe 99.98 (from Violet's save inside Station 2 to the scene before Station 3, steered by the named route `station-2-to-3`, run with `--no-save-after-pass`) is accepted when the run passes and its last picture shows the scene's first dialog box, in 3 runs in a row. At most 6 tries. A fall ends the tries until its cause is known.
- Scarce resource: `console-a` (shared Switch 1 with capture card 0 and PABotBase2 board `/dev/cu.usbmodem5C630032771`).

## 2. Cheaper tiers

- Tier: Tier 0 OCaml unit and kinematic tests (`dune runtest games/pokemon/sv`, ~2 s)
  - Can test: `Yaw_compass` far-band integration, `Battle_heading` post-flee taps, `Dodge_sticks` / `Planned_dodge` steering math, visual `Stall_watch` state machine, and plan-format decoding.
  - Cannot test: real Switch pixel lighting, Scarlet/Violet colour differences, wild-Pokémon spawn timing, or 3D ledge/camera physics.
  - Predicts above: catches 100% of steering-math and plan-format regressions before touching Tier 1 or Console A.
- Tier: Tier 1 real-frame sequence replay (`python3 dev/sv/eval_corridor_recordings.py --benchmark-default`, ~5 s)
  - Can test: deterministic surface floor coverage (`grass`, `rock_trail`, `cave_stone`), 3-sector asymmetry, grass-to-rock and grass-to-cave transitions, `Station_huts` beacons, and `motion_flow` stall onset on recorded Console A frames and walkthrough waypoints.
  - Cannot test: closed-loop camera auto-follow response or unseen wild-spawn collisions.
  - Predicts above: calibrated HSV masks separate S1–S6 biomes at 82–88% median coverage with <4% cross-talk and reproduce stalls on pinned `20.06` (`testing-50`) and `20.10` (`testing-23`) failure recordings.

## 3. Readable state and recorder

- Readable state: live daemon probes (`core.motion_flow@1` far-band yaw + ground stall, `core.color_count@1` / `core.find@1` surface & wild-Pokémon blobs, `core.keyframe_match@1` / `Station_huts` beacons, `Far_band` grayscale pre-battle snapshot) logged to `wire.jsonl` and `story.log`.
- Recorder: `--record-every-ms 200 --record-width 1280` saves `frames/` + `wire.jsonl` + `watch_plan.json`; baseline/recording runs are copied to `~/.local/share/gamepilot/kept/area-zero/` before 2-day GC, and failures are triaged via `dev/lib/run_diag.py` + `dev/sv/contact_sheet.py` (1 stitched 2x2 JPEG max).

## 4. Ground truth

- Demonstration: `~/.local/share/gamepilot/padbridge/2026-12-15-area-zero-station-2-drive-frames` (+ `.tsv`, 2,184 frames) for `20.06`; `docs/roadmap/sv-area-zero/frames/` (34 redacted waypoints, S0–S7) plus 1–2 pinned automated `recording` runs per section for `20.08`–`20.12`.

## 5. Graded number

- Graded number: events completed in `watch_plan.json` (each corridor leg is its own event, reported automatically by `dev/scarce/console_run_trials.py`; unit: completed events).
- Better is: higher

## 6. Restore point

- Restore point: indoor Research Station save loaded via `reload-game` (Violet inside Station 1 for `20.06`–`20.09`, Scarlet inside Station 3 for `20.10`–`20.13`, Violet inside Station 2 for `99.98`; `--no-save-after-pass` mandatory on all non-verification runs).
- Replay cost: ~35 s boot/load plus 10–45 s to reach the failing leg with stall/milestone fail-fast.

## 7. Stop rules and budget

- Budget: gate defaults (`SCARCE_STREAK_LIMIT=3`, `SCARCE_REPLAN_LIMIT=1`, `SCARCE_TIER_FAILS=2`), ~10–12 console runs (~20 console minutes) max per checkpoint before park.
- Stop: after 3 fails in a row at the same step, require a genuine structural `replan` (`cheaper-tier` after pinning the failure recording into Tier 1, or `split` into shorter visual-milestone legs); never repeat parameter tweaks.
- Escalate: on park (`G3`), immediately switch Console A to the parallel save track (Violet `20.06+` <-> Scarlet `20.10+`) or offline `main` PR carving so the agent never blocks; leave a packet with approaches tried, graded numbers, 1 contact sheet, and specific ask (e.g. a 2-min `padbridge` hand demo).
