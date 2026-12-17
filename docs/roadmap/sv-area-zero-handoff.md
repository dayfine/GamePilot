# SV Area Zero on foot: handoff (2026-12-17)

Start here when picking up SV AutoStory's walk from Research Station 1 to Station 2. This page
says where the work stopped and where everything lives. The issue log, lessons, design calls
and run log are in [sv-area-zero-on-foot.md](sv-area-zero-on-foot.md); read it next. Update both
pages when you stop.

Paths below use three short names for folders outside the repo:

- `<wt>`: the linked worktrees folder (`Projects/wt` in the home folder).
- `<data>`: GamePilot's data folder (`.local/share/gamepilot` in the home folder): runs, hand
  drives, the installed daemon, and the session's scratch tools.
- `<memory>`: Claude Code's memory folder for this project
  (`.claude/projects/-Users-<user>-Projects-GamePilot/memory`).

## Goal and state

- **Goal:** finish SV AutoStory on console A, Scarlet first. Both games are saved inside
  Research Station 1 (lock off); the Lv100 team is in Scarlet.
- **Route:** the user's plane route `station-1-to-2-simple`
  ([#1792](https://github.com/dayfine/GamePilot/pull/1792)): door → past the slab → the grey rock
  under the big tree (the item's red beam on the rock's right; the user parked on its left) →
  one long leg to Station 2.
- **Furthest reached:** the rock spot, in 3 of about 40 console runs. No program run has
  reached Station 2.
- **Saving:** don't save at the rock spot; save only at Station 2 after 3 arrivals in a row.
- **Simulator:** it is the gate, and it must reproduce known console results before its
  arrival rate counts.
  - With perception measured on console frames: plan 99.58 arrives 2/50.
  - With the hazard-aware walk but generous perception: 30/50 with no battle, 20/50 with a
    battle push.
  - Bar: 45/50.
- **Console A:** parked on HOME. No program running; no agents running.

## Branches (all pushed; no PR unless named)

| Branch | Tip | Contents | Worktree |
|---|---|---|---|
| `az-console` | f3e454a42 | the console build (= `sv-goal-walk-scaled`); monolith PR [#1769](https://github.com/dayfine/GamePilot/pull/1769) | `<wt>/GamePilot-azexe` (local branch `az-arrive`) |
| `sv-goal-walk-scaled` | f3e454a42 | one focal length (1260 px at 1920), tap rate 0.088°/ms, sim on the scaled plane, plan 99.58 | — |
| `sv-goal-walk-diag` | c997117c2 | the goal walk checks its place by landmarks at every arrival; run-1 replay scene | — |
| `sv-goal-walk-perception` | e2d9af677 (WIP) | full-frame landmark pictures (ledge tree, arch and big tree pass held out); fits held to scale 0.3–3; measured perception model; `dev/sv/perception.py`, `dev/sv/look_round_geometry.py` | `<wt>/GamePilot-kfsteer` |
| `sv-goal-walk-escape` | e110c3674 (WIP) | herd and friends in the sim; "!" escape capped at 45°; plane hazards in the walk (`Plane_hazards`); hazard-aware dodge, escape and return | `<wt>/GamePilot-stall` |
| `sv-goal-walk-heading`, `sv-goal-walk-bar` | e08fa9f7d, 3f6b0744a | camera-scale tools, the stepped walk-in; contained in the branches above | — |
| `sv-area-zero-nav-log` | this PR | this page and the issue log | `<wt>/GamePilot-reader-cross` |

`perception` and `escape` both branch from `diag`, and were kept to separate files so they
merge.

## Pull requests and issues

- [#1810](https://github.com/dayfine/GamePilot/pull/1810): these docs (draft).
- [#1804](https://github.com/dayfine/GamePilot/pull/1804): readers `Curious_mark` and
  `Ground_ahead`. CI green and merged with main; waiting on the user.
- [#1802](https://github.com/dayfine/GamePilot/pull/1802): the dodge planner (draft).
- [#1769](https://github.com/dayfine/GamePilot/pull/1769): the monolith (`az-console`, draft).
  Carve it into reviewable PRs in the order in [sv-wild-pokemon-avoidance.md](sv-wild-pokemon-avoidance.md).
- Merged:
  - [#1792](https://github.com/dayfine/GamePilot/pull/1792): the simple route.
  - [#1779](https://github.com/dayfine/GamePilot/pull/1779): daemon signing.
  - [#1711](https://github.com/dayfine/GamePilot/pull/1711): `align_camera`.
- Issues:
  - [#1719](https://github.com/dayfine/GamePilot/issues/1719): avoidance, roadmap item I.
  - [#1754](https://github.com/dayfine/GamePilot/issues/1754): one program to move the team
    between Scarlet and Violet.

## Where things are in the repo

- **Docs:**
  - [sv-area-zero-on-foot.md](sv-area-zero-on-foot.md): issues, lessons, design calls, eval
    steps, run log.
  - [sv-wild-pokemon-avoidance.md](sv-wild-pokemon-avoidance.md): avoidance roadmap.
  - [SV-Wild-Pokemon-Avoidance.md](../design/sv/SV-Wild-Pokemon-Avoidance.md): avoidance design.
  - [SV-Walk-Compass-And-Map-Check.md](../design/sv/SV-Walk-Compass-And-Map-Check.md).
- **Plans:** `src/games/pokemon/sv/programs/autostory/plans/`.
  - 99.47: the user's sticks replayed; 2 of the arrivals.
  - 99.55–99.58: reference-shot stop, steering, the goal walk, the corrected plane.
  - The Area Zero story checkpoints are numbered 20.x.
- **Plane:** `src/games/pokemon/sv/programs/autostory/planes/area-zero-station-1-to-2.plane.json`
  (and `.svg`). The corrected copy `area-zero-station-1-to-2-scaled.plane.json` is on the
  branches above. Drawn by `dev/maps/plane_svg.py`.
- **Pictures:** `src/games/pokemon/sv/assets/landmarks/area-zero-*.png`. Only the full-frame
  pictures on `sv-goal-walk-perception` are proven to match on console frames.
- **Walk code:** `src/games/pokemon/sv/actions/walk/lib/`: the goal walk, `Dodge_sticks`,
  `Dodge_frame`, `Pokemon_dodge`, `Alert_escape`, `Landmark_fix`, `Walk_pose`,
  `Plane_hazards` (escape branch).
- **Rules:** `src/games/pokemon/sv/checkpoints/rules/lib/` (`Walk_args`, `Keyframe_gate`,
  `Sv_rules`).
- **Readers:** `src/games/pokemon/sv/readers/lib/`: `Meadow_pokemon`, `Curious_mark`,
  `Ground_ahead`, `Item_beam`, `Yaw_compass`.
- **Simulator:** `src/games/pokemon/sv/meadow_sim/`. Its tests are the bars;
  `test_meadow_goal_walk` is the 99.57/99.58 bar, and `area-zero-perception.json` is the
  measured perception model.
- **Offline tools in `dev/sv/`** (on the branches):
  - `perception.py`: runs the daemon's matcher over console frames.
  - `look_round_geometry.py`.
  - `plane_scale.py` and `camera_scale/`: scale from full camera circles.
  - `heading_refs.py`, `herd_sightings.py`, `goal_walk_diag.py`, `position_replay.py`.

## Where things are outside the repo

- **Console runs:** `<data>/runs/2026-12-1x-<plan id>-testing-<n>/`, with `frames/`,
  `story.log` and `watch_log.jsonl`. The key ones:
  - 99.47 testing-2 and testing-4 (arrived);
  - 99.57 testing-1 (rock face), testing-3 (battles at the door), testing-4 (too far right);
  - 99.58 testing-1 to testing-3 (0/3).
- **Hand drives:** `<data>/padbridge/`.
  - `2026-12-15-area-zero-station-2-drive*`: the user's Station 1 → 2 drive, inputs and frames.
  - `2026-12-15-area-zero-big-tree-rock-spot/`: shots of the parked spot.
  - `2026-12-15-area-zero-eval/`: the earlier evaluation sets.
- **Installed daemon:** `<data>/bin/gamepilot_daemon`. One fixed path, so the macOS Camera
  grant sticks.
- **Scratch tools, kept from this session:** `<data>/area-zero-scratch-2026-12-17/`.
  - `areazero/s2/probe.sh`: one console run of a plan (`RUN_TREE=<wt>/GamePilot-azexe sh probe.sh <full plan id> <tag>`). It holds the console lock through `<data>/padbridge/2026-12-15-violet-catch-up/locked.sh` and runs `tries.sh`. Both scripts set their working folder (`S=`, `O=`) to the session's temp scratch folder: copy them back there, or edit that line.
  - `areazero/grade/grade.py`: places a run on the drive by frame matching and draws it. Coarse
    (±3–5 s); it still draws the old plane.
  - `areazero/s2/kfscan.py`, `sight.py`, `route_draw*.py`, `drive2.py`, `yaw.py`.
  - `gwbar/scripts/`: yaw track, heading against the drive, tap rate.
  - `images/`: scale, diagnosis and run maps.
  - `lm/fits2.jsonl`: per-frame landmark fits with poses, ready for a scale-to-range fit.
  - `operating-rules.md` and `console-agent-log.md`: the console agent's notes.
- **Walkthrough video and digest:** a public walkthrough is the reference for later legs
  (`<memory>/sv-area-zero-video-reference.md`). Another session writes notes to
  `<wt>/GamePilot-area-zero-digest/docs/roadmap/sv-area-zero/`; it hasn't changed since
  30db2487f.
- **Memory:** `<memory>/MEMORY.md`. Relevant entries:
  - sv-area-zero-station-1-state, sv-avoidance-rules, sv-avoidance-offline-first;
  - sv-few-legs-through-anchors, sv-alert-mark-run-away, sv-plan-escape-in-battle;
  - sv-camera-see-ahead, sv-retest-no-save;
  - blocked-step-notify, new-daemon-binary-camera, kill-only-own-console-daemon.

## Next steps

1. **Escape branch:** fix the two meadow bars it broke ("avoid passes herd", "avoid passes
   ahead") and its lint (complexity, file length, nesting, doc length).
2. **Merge** `sv-goal-walk-perception` and `sv-goal-walk-escape` into a new branch from
   `sv-goal-walk-diag`. Run the SV and meadow_sim tests. Report:
   - the fidelity table (simulator against console);
   - 99.58 at 50 seeds, with no battle and with a battle push.
3. **Fix the position.** The three good landmarks lie west within about 18° of each other, so
   a look-round can't pin the distance.
   - Get range from fit scale (arch, big tree; the cached fits are in the scratch `lm/`).
   - Find a landmark east or north of the route.
   - Keep the camera heading known through battles: look around during the battle before
     choosing Run.
4. **Arrive by the big tree.** Stop when it sits at the bearing and scale it had at 99.47's
   arrival. Gate held out on 99.47 testing-4 and 99.58 testing-1. This replaces the spot
   pictures, which never matched.
5. **Friends:** the walk doesn't avoid the friends who follow us; they blocked 99.58 testing-2.
6. **Console:** reach 45/50 in the realistic simulator first. Then fast-forward
   `<wt>/GamePilot-azexe`, build `src/bin/gamepilot.exe`, shoot the console, and run the plan
   3 times without saving through `probe.sh`. Grade each run on the plane.
7. **Station 2:** after 3 arrivals in a row at the rock spot: the ramp, the hairpin, the huts,
   and the scripted Scream Tail battle, which is fought, not fled.

## Operating notes

- Restart console A's watch session from `<wt>/GamePilot-areazero` with
  `GAMEPILOT_DAEMON_REAL=<data>/bin/gamepilot_daemon` and
  `gamepilot console watch --console console-a --daemon dev/macos/daemon_via_launchd.sh --listen 0.0.0.0`.
  Then `ctl --port 47900 press HOME` to park.
- If `daemon/` changes: rebuild, sign with
  `timeout 60 codesign -f -s "GamePilot Local Signing" -i gamepilot_daemon`, and copy into
  `<data>/bin/`. On a timeout, notify the user; a keychain prompt once hung for 7 hours.
- **Open:** a second daemon starts about 1 s after each run on the same run folder and empties
  `wire.jsonl`.
- **Console B** is not ours. Stop only processes you started. Never rebuild the command a
  console run is using.
- **Disk:** `<wt>` is over its 30 GB budget. Remove `GamePilot-kfsteer`, `GamePilot-stall`
  and `GamePilot-reader-cross` once their branches merge.
