# Handoff: sv/autostory-area-zero-overnight (2026-12-17)

Branch `sv/autostory-area-zero-overnight`, worktree `~/Projects/wt/GamePilot-stall`.
It carries SV AutoStory through Area Zero, from Research Station 1 (20.06) to the
finale and credits (20.13). It is a long-running console branch (172 commits off
`origin/main` at `30200bfdb`; it also carries the older `az-console` and
`sv-goal-walk*` merges), not a reviewable PR. Small main-based PRs should be cut from it.

## What is on the branch

Committed (up to `6464463f8`, 2026-12-17 01:19):

- Goal walk on a measured plane (`actions/walk/lib/goal_walk*.ml`,
  `landmark_fix.ml`): dead reckoning between landmark fixes, mid-route
  rechecks, post-flee fixes, Pokémon dodging, "!" escapes, camera steering by
  right stick.
- Readers for Area Zero: `Meadow_pokemon`, `Alert_mark`, `Curious_mark`,
  `Item_beam`, `Far_item_beam`, `Far_band`, `Yaw_compass`, `Station_huts`,
  with test images.
- `meadow_sim`: an offline simulator of the walk among the herd, with scenes,
  fidelity checks and nav metrics (jitter, pauses, effective speed).
- Plans 20.03 to 20.06 and probe plans 99.30 to 99.99.

WIP commit on top (the uncommitted tree as found, 2026-12-17 02:51 to 19:40):

- New plans 20.07 to 20.13 (Station 2's lock, Station 2 to 3 with the Paradox
  double battle, Station 3's lock, Station 3 to the Crystal Cavern, cavern to
  Station 4, Station 4 to Zero Lab with three Paradox battles, the finale and
  credits), with their planes, sim scenes and three cave landmark PNGs.
- 20.06 retuned: longer back-out (6 s), `min_score` 0.4 to 0.28 on the tree
  alignment, the route moved north, a rim boulder and ramp cliff on the plane.
- `goal_walk.ml`: `accept_recheck` returns Full / Heading_only / Reject; a
  one-landmark fix now sets the heading; rechecks repeat whenever drift passes
  1.15 (no more one-shot `checked_mid`); a sharp turn (>= 45 deg) turns first
  and then rechecks. `landmark_fix.ml` falls back to a heading-only fix even
  with a heading prior.
- `dodge_frame.ml`: "!" marks and ground clearance only when `avoid` is on.
- `Meadow_pokemon`: a second probe, `sv.cave_pokemon`, for Pokémon on the
  cave's slate-blue stone (warm, pink and violet blobs, player box excluded).
- Plan format: `mash_until_overworld` takes `limit_s` (default 360; the
  credits need ~960); `trainer_battle` takes `terastallize_every_turn` (the
  finale's Koraidon/Miraidon, where Tera unlocks mid-battle).
- `meadow_sim/report/cave_goal_report.ml` (new report executable) and
  `dev/sv/build_plane_map.py` (builds a plane from video or run frames with
  OpenCV and scores it on held-out frames).
- Guide table updated for 20.07 to 20.13.
- The meadow_sim `oUnit-*.log`/`.cache` files that commit `01bab3721` tracked by
  mistake are untracked (test output, not source).

## Console results (Scarlet unless noted, from `~/.local/share/gamepilot/runs`)

| Checkpoint | Result |
| --- | --- |
| 20.06 Station 1 to 2 | Scarlet 4 passes of 33, last verification series 2/3; Violet 1 of 30 |
| 20.07 Station 2 lock | 3/3 verification |
| 20.08 Station 2 to 3 | 4 passes of 55; almost all failures at `station_3_scene` ("no dialog box within 20 s") |
| 20.09 Station 3 lock | 3/3 after two `to_lock_3` misses |
| 20.10 Station 3 to cavern | 1 pass of 23 (testing); fails in `into_cave_tunnel`, wild battles in the tunnel; last run (testing-23, 13:29) cut off mid-walk |
| 20.11 to 20.13 | never run |

20.06's failures are `to_ramp_foot` (a fall's warp dialog) and `station_2_scene`
(no arrival dialog). The Violet runs (14:37 to 20:20) also hit start-up trouble
(wrong game, user select screen, `camera_not_aimed` at the tree).

Saves (user, 2026-12-17), both on console A: Scarlet is at Research Station 3, ready for 20.10 (Station 3 to the cavern); Violet is at Research Station 1, ready for 20.06 (Station 1 to Station 2). Still take a shot before any run.

## Offline tests at the WIP tip

- Pass: `sv/checkpoints/plan_format`, `sv/actions`, `sv/actions/walk`,
  `sv/readers`; `dune build @fmt` clean.
- Fail: `sv/meadow_sim` "herd left of a left-turning route" (34/50 pass;
  Station 1 to 2 sim: quiet 49/50, with herd 43/50).
- Fail: `sv/programs/autostory` "SV opening series: recorded Staff room": the
  wire-log replay diverges at line 96 (unsubscribe vs cancel). It touches the
  opening, not Area Zero; likely drift from main's opening changes. Not checked
  whether it also fails without the WIP commit.
- `sh dev/lint/lint_ocaml.sh`: 52 findings, including nesting in
  `cave_goal_report.ml` and `meadow_goal.ml`, `leg_moves` duplicated between
  `meadow_goal.ml` and `goal_walk_steps.ml`, long `.mli` comments.

## What is left

1. 20.06 to 3/3 on Scarlet and Violet (the falls on the ramp and missed
   arrivals at Station 2).
2. 20.08's `station_3_scene` walk: arrives about 1 run in 10.
3. 20.10's tunnel walk with the new cave Pokémon probe; then first runs of 20.11
   to 20.13 (their legs come from the walkthrough video and fork segments 38 to
   40 and are unproven).
4. Fix the meadow_sim regression and the opening replay test; clear the lint
   findings.
5. Carve main-based PRs (each under the 20-file limit): plan format fields
   (`limit_s`, `terastallize_every_turn`), the cave probe, goal-walk recheck
   rework, then the plans.

## Risks and open questions

- The new goal-walk acceptance rules (heading-only fixes, repeated rechecks)
  were tuned on a handful of runs; the herd sim got worse (34/50).
- `min_score` 0.28 on the tree alignment may accept a wrong match.
- 20.13 credits and the finale battle are guesses from the fork; a wrong press
  in the postgame tutorial is untested.
- The branch is far from main; merging main in will conflict in the walk code.

## How to resume

```sh
cd ~/Projects/wt/GamePilot-stall
git fetch origin && git status
cd src && opam exec -- dune build @games/pokemon/sv/meadow_sim/runtest \
  @games/pokemon/sv/programs/autostory/runtest
# one checkpoint on the console (console A), after a shot of the current state:
opam exec -- dune exec -- gamepilot run sv.autostory --backend switch \
  --from 20.08-area-zero-station-2-to-station-3 --to 20.08-area-zero-station-2-to-station-3 \
  --mode testing --watch --options game=scarlet
```

Use the console flags (`--capture`, `--serial`) from the console notes for the
console you own.
