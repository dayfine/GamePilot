---
name: sv-walk-eval
description: Grade Scarlet/Violet Area Zero leg-walk runs against strict per-leg postconditions and gate console testing behind offline recorded-ground simulation diffs. Use after every SV console walk (pass or fail) and before running any SV walk change on console.
---

# SV Walk Evaluation & TDD Gate

Data-driven audit for SV open-world walks by legs (`99.90-station-2-to-3-by-legs` and other Area Zero leg routes). Replaces ad-hoc log skimming and stops dirty passes or unverified fixes from reaching console hardware. See [CHECKLIST.md](CHECKLIST.md) for per-leg postconditions, verdict definitions, and root-cause taxonomy.

## Rule 0: No Dirty Passes, No Blind Console Reruns

- Only `CLEAN_PASS` counts toward 3/3 console verification. A `DIRTY_PASS` (reached the end after falling, wall-slamming, or leg-looping) is treated as a failure.
- Never test a navigation fix on Console A until the failure is reproduced offline (RED test or failing sim seed), fixed to GREEN, and `dev/sv/sim_gate.py` passes with zero regressions.

## Workflow 1 — After Every Console Walk (Pass or Fail)

1. Close Violet cleanly back to Switch HOME (never save).
2. Run the automated grader and visual bundle generator:
   ```sh
   python3 dev/sv/grade_walk.py <run_dir> --out-dir <artifact_dir>/<run_tag>
   ```
3. Inspect all three generated images before reporting:
   - `contact_sheet.jpg`: 16-frame annotated strip (`WALL` red, `RIV` cyan, `TREE` green, `lead` yellow).
   - `first_wrong.jpg`: 2x2 full-resolution zoom around the first wrong decision (`blocked`, backtrack, sharp dodge, or fall).
   - `map_overlay.png`: top-down dead-reckoned path plotted over `station_2_to_3_ground.json` alongside the reference walk.
4. Report the verdict (`CLEAN_PASS` / `DIRTY_PASS` / `FAIL`), per-leg table vs Golden Handrun (`90.5 s`, `L1 = 44.0 s`), and every violated postcondition without sugarcoating.
5. On `DIRTY_PASS` or `FAIL`, stop console runs and move to Workflow 2.

## Workflow 2 — Offline Red-Green Fix Loop

1. Reproduce the first wrong decision offline first:
   - Add a failing unit test (`test_lane`, `test_open_ground`, `test_turn_from_wall`, `test_legs_walked`, `test_planned_dodge`) or recorded-ground regression test (`test_walk_on_ground`) that fails on `origin/main`.
2. Implement one focused fix (one concern per PR) until the new test and all SV suites pass and `sh dev/lint/lint_ocaml.sh` is clean.
3. Run the 40-walk recorded-ground simulator gate against `origin/main`:
   ```sh
   python3 dev/sv/sim_gate.py --candidate <worktree> --baseline <main_worktree>
   ```
4. Attach the `sim_gate.py` markdown table to the PR `## Metrics` section.
5. Only run Console A after `sim_gate.py` exits `0` (zero regressed seeds, zero new falls).
