# Checkpoint efficiency audit (draft 1, 2026-12-05)

Status: **design only, nothing built.** How to measure what a story checkpoint costs, on the console
and in development, from the run records we already keep; what to look for in the plans of the 3D
games (SV, SwSh, PLZA), where movement is not a solved grid; how to make an iteration cheaper; and
how much of an eval system is worth building.

It extends the dev loop in `.agents/skills/checkpoint-dev-loop/` (what to do after one miss) and
`dev/lib/run_diag.py` (one failed run's bundle) with the view across runs. Movement itself is
[Waypoint-Movement.md](Waypoint-Movement.md), [SwSh-Movement.md](SwSh-Movement.md) and
[Motion-Flow-Probe.md](Motion-Flow-Probe.md); this note does not redesign it.

## Answers

1. **The cost is in failed attempts, not in slow passes.** Of SV's 18.4 console hours, 11.4 (62%)
   went to runs that failed. A passing run is mostly scenes: walking is about a tenth of its time.
   So the audit ranks checkpoints by *console minutes to the first pass* and by *pass rate since*,
   and only then by seconds in a pass.
2. **Movement is where the 3D games fail.** 67% of SV's failures and 86% of SwSh's are a walk, a
   heading or a position read. PLZA, whose walks are short and end on events, has 1 walk failure in
   218 runs.
3. **A scorecard from the existing records is enough to start**, and it needs no console time. One
   script over `$GAMEPILOT_RUNS` gives every number in this note. Three small gaps in the record
   (section 2) keep it from being exact.
4. **An eval system is worth it only in two thin layers:** offline checks in CI (replay fixtures,
   reader checks on recorded frames, a plan lint), and the scorecard kept per commit from runs we
   make anyway. No separate eval harness, no dedicated console eval runs beyond the three passes we
   already require, until the scorecard shows where they would pay.
5. **Smallest first step:** `dev/lib/checkpoint_scorecard.py` plus its test, run over the records
   of today, and one audit of the three costliest checkpoints it names (section 7).

## 1. What the records say today

Computed on 2026-12-05 from `$GAMEPILOT_RUNS`: 2,228 run folders with a `run.json`, of which 2,112
have `watch_log.jsonl` (each log line with its time), 1,552 a `frames/index.jsonl` and 1,237 a wire
log; 22 GB in all. A "folder" is one attempt: a run that reloads and tries again makes two.

| | SV | SwSh | PLZA | FRLG on the Switch (grid) |
|---|---|---|---|---|
| Attempts (pass / fail) | 444 (112 / 305) | 421 (134 / 274) | 218 (190 / 26) | 218 (95 / 108) |
| Console hours (in failed attempts) | 18.4 (11.4) | 12.1 (6.4) | 5.1 (0.6) | 34.6 (15.7) |
| Checkpoints that passed on their first attempt | 15 of 33 | 15 of 39 | 47 of 54 | 31 of 72 |
| Attempts to the first pass, p50 / p90 / worst | 2 / 9 / 28 | 2 / 10 / 20 | 1 / 2 / 6 | 1 / 4 / 14 |
| Failures that are movement | 205 of 305 (67%) | 235 of 274 (86%) | 1 of 26 | (warps, flies: 17 of 108) |
| Reload before an attempt, p50 | 57 s (184 reloads, 2.9 h) | 35 s (91 reloads, 0.9 h) | autosave, in the run | none recorded |
| Passing attempt, p50 | 193 s | 88 s | 63 s | 510 s |

FRLG's hours are long RNG and catch programs, not walking: its worst three are shiny hunts. It is
here as the grid baseline for attempts to a first pass.

What stands out:

- **The costliest checkpoints are few.** SV 02.07 (Olive Roll) took 28 attempts and 134 console
  minutes to its first pass; 02.06, 53 minutes; SwSh 01.16 and 01.13b, 25 and 23 minutes. The
  median checkpoint took two attempts.
- **Failure rate by kind of event** (events the current plans still name; ids renamed since are left
  out, half or more of all event starts):

  | Event | SV failed / started | SwSh | PLZA |
  |---|---|---|---|
  | Walk of timed legs | 9 / 63 (14%) | 67 / 215 (31%) | 0 / 54 |
  | Walk of map waypoints (`route`) | 13 / 95 (14%) | none | (in `catch_in_zone`) |
  | Walk with only an end (`enter_door`, `dialog_race`) | 79 / 269 (29%) | | |
  | Walk clearing battles | | 21 / 183 (11%) | |
  | `olive_roll` | 26 / 39 (67%) | | |
  | `mash_until_overworld` | 21 / 149 (14%) | 0 / 145 | |

  Closed loop is not yet more reliable than timed legs in SV: its failures moved to the readers
  (`leg_off_target` 31, `direction_unread` 29, `map_pin_not_read` 9). The audit therefore asks
  what a leg ends against, not only whether it reads a map.
- **Recoveries fire in runs that pass.** SwSh logged a stall in 35 of 134 passes (118 stalls) and
  the turn-away recovery in 26. Their cost shows as spread: `walk_into_magnolia_yard` (01.13b)
  takes 8 s at p50 and 112 s at p90; SV's `south_province_road` 12 s and 62 s when a correction
  walk is needed. PLZA's "Failed to lock on. Rotating camera" fired 37 times in 6 passes.
- **Walking is a small part of a pass.** In SV's passes, route walks are 6% of event time, timed
  legs 3%, end-only walks 1%; `mash_until_overworld` is 25% and the long scripted actions 23%.
  Shortening scenes is not ours to do, so the seconds worth chasing in a pass are fixed waits and
  recoveries, and they are small beside the failed attempts.
- **A failure late in a checkpoint replays everything before it.** The prefix replayed before the
  failing event is 110 s at p90 in SV and 164 s in SwSh, 3.4 h and 3.9 h in total, on top of the
  reloads.

### One session, read from its records

SV 02.13 (`02.13-indigo-disk-unlock`), 2026-12-05: 23 attempts in 50 minutes, 36 of them console
time, 4 passes.

- The fly cursor's `hold_ms` was found by trial: attempts 1, 2, 4 and 7 each waited out a 30 s
  timeout (40 s in the event) after a 57 to 59 s reload. About 100 s per try for one number.
- 12 reloads cost 11.6 minutes, a third of the console time.
- 8 attempts are the 12 s try from wherever the last run ended ("the map did not open after Y"),
  before the reload that follows. Cheap, but it is a start check done by failing an action.
- Once the first six events passed, reaching the last one meant 57 s of reload plus 250 s of
  events, 212 s of them two scenes (`meet_cyrano` 89 s, `travel_to_blueberry` 123 s). Attempt 22
  spent 309 s to fail at `ensure_overworld` in its last 3 s.
- `enter_academy` (`Story_walk.enter_door`) took 3 to 5 s in all seven completions. A straight
  push is 1.6 s (`door_push_ms`), so a side-step probe very likely fired every time, and the
  record cannot say: `door_probes` logs nothing. A fallback that fires every time is the leg
  before it ending off-centre.
- Two events (`face_west`, `center_camera`) came from an older plan and were removed by attempt 17;
  the camera turn then failed once on the minimap's N hidden under an objective marker.

The same day, SwSh's `99.01-probe` (a one-event scratch plan run from where the player stands) cost
14 s per attempt, eight times. That is the loop to make normal.

## 2. What to measure

All of it comes from files a run already writes. `story.log` has no times; `watch_log.jsonl` has
the same lines with `unix_ms`, and `watch_plan.json` has each event's `started_ms`, `ended_ms` and
state. `run.json` has the checkpoint, mode, result, `at` and reason.

**Per attempt** (one folder):

| Measure | From |
|---|---|
| Wall time, result, failing event, reason class (the text before the first `:`) | `run.json` |
| Reload time: run start to `[Run] <id>: start, N events` | `watch_log.jsonl` |
| Prefix replayed: checkpoint start to the failing event's start | `watch_log.jsonl` |
| Recoveries: lines of a known recovery (stall, turn-away, correction, retry, lock-on rotate) per event | `watch_log.jsonl` |
| Each event's duration | `watch_plan.json`, or `frames/index.jsonl` by `step` |

**Per checkpoint** (its attempts in time order):

| Measure | Meaning |
|---|---|
| Attempts and console minutes to the first pass | what it cost to develop |
| Pass rate since the first pass, leaving out attempts under 20 s | how flaky it is now. Today it mixes in later plan edits and the second game (SV 27%, SwSh 46%, PLZA 92%), so it needs the commit (below) to mean much |
| Pass time p50 and p90, and p90 minus p50 per event | where recoveries and retries hide |
| Recoveries per pass | a fallback that fires in most passes is a bug in the step before it |
| Top failure classes and failing events | what to fix first |
| Reload and prefix seconds per failure | what an iteration costs here; says where to split |

**Per event, from the wire log** (second step, not computed yet): *dead time*, from the first frame
on which the condition the event waits for reads true to the event's next input or its end. It
needs the probe values in `wire.jsonl` matched to the event's condition, so it is per action, and
worth writing only for the actions the scorecard ranks high.

### Sketch

`dev/lib/checkpoint_scorecard.py`, beside `run_diag.py` and with a test like `test_run_diag.py`:
stdlib only, reads folders, writes nothing by default.

```sh
python3 dev/lib/checkpoint_scorecard.py --runs-dir "$GAMEPILOT_RUNS" \
  --program sv.autostory [--since 2026-12-01] [--checkpoint 02.13-indigo-disk-unlock] \
  [--events] [--json]
```

```python
EVENT = re.compile(r"^\[Run\] (\S+) #(\d+) ([^:]+): (start|done|failed)")
BEGIN = re.compile(r"^\[Run\] (\S+): start, (\d+) events")

def attempt(folder):                      # one run folder
    run = json.load(open(folder / "run.json"))
    lines = [json.loads(l) for l in open(folder / "watch_log.jsonl")]
    begin = first(l["unix_ms"] for l in lines if BEGIN.match(l["line"]))
    events = pair_start_with_end(lines)   # id, t0, t1, result, the lines between
    return {
        "checkpoint": run["checkpoint"], "result": run.get("result"),
        "wall_s": (run.get("ended_ms", lines[-1]["unix_ms"]) - run["started_ms"]) / 1000,
        "reload_s": (begin - run["started_ms"]) / 1000 if reloaded(lines) else 0,
        "prefix_s": (failing(events).t0 - begin) / 1000 if failing(events) else None,
        "recoveries": Counter(tag for e in events for tag in recovery_tags(e.lines)),
        "events": events,
    }

def scorecard(attempts):                  # one checkpoint, in time order
    first_pass = index_of_first(a["result"] == "pass" for a in attempts)
    later = [a for a in attempts[first_pass + 1:] if a["wall_s"] >= 20]
    passes = [a for a in attempts if a["result"] == "pass"]
    return {
        "attempts_to_first_pass": first_pass + 1,
        "minutes_to_first_pass": sum(a["wall_s"] for a in attempts[:first_pass + 1]) / 60,
        "pass_rate_since": rate(later), "pass_p50_s": p50(passes), "pass_p90_s": p90(passes),
        "recoveries_per_pass": mean_counts(passes), "failures": Counter(reason_class(a) ...),
    }
```

The output is one row per checkpoint, sorted by minutes to the first pass, then the events with
the widest p90 minus p50 and the recoveries seen in passes. A prototype of this produced section 1.

### Three gaps in the record

Small, each its own PR, each makes the scorecard exact instead of inferred:

1. **`run.json` has no commit.** `gamepilot --version` knows its `git_sha`; write it (and whether
   the plan file differs from the commit's) into `run.json`. Without it "pass rate since the first
   pass" cannot tell a flaky checkpoint from one still being written.
2. **An event's kind is not recorded.** The log has the event's id; the scorecard has to join it
   to today's plans, and half the ids have been renamed. Add `kind` to the events of
   `watch_plan.json`.
3. **Recoveries have no common mark.** Each is a sentence of its own ("stalled on obstacle;
   turning", "correction 1 from", "stuck; backing up"), and some log nothing (`door_probes`). One
   convention: every recovery path logs `[Recover] <event>: <what> (<n>)`. The scorecard then
   counts one tag, and a silent fallback is a review finding.

## 3. Audit checklist for a 3D plan

Run it on a checkpoint the scorecard ranks high, or before its three verification passes. Each
line names what to look at and what it usually means. Counts are from the plans on `main` today.

| # | Look for | Where | Today |
|---|---|---|---|
| 1 | **A leg that ends against nothing.** A timed leg with no screen end and no wall, not between two legs that have one (SwSh-Movement, "the plan-writing rule") | `legs` with no `end`, or `end: done` | SwSh: 22 of 60 leg events end `done`, 2 end `wall`; SV: 7 of 17; PLZA: 7 of 27 |
| 2 | **A timed leg where a position is readable.** Outdoors in SV, and in PLZA's zones, a `route` waypoint replaces `[heading, ms]` | `legs` in a checkpoint whose other events use `route` | SV: 37 timed legs (138 s) beside 60 waypoints; SwSh: 110 timed legs (503 s), no reader yet |
| 3 | **A number found by trial.** A `hold_ms`, cursor offset or wait with no measurement named beside it | plan `why`, action doc comments | 02.13's fly `hold_ms: 1075` |
| 4 | **A camera turn before a walk that sets its own heading.** `Camera_turn.face` already turns to the leg's heading; a turn, an L press or a "face west" before it is left over | `press_button L`, a walk with only a heading, next to a `route` or `legs` event | SV: `press_button L, 800 ms` five times, identical; 02.13's `face_west` and `center_camera` |
| 5 | **A recovery in most passes.** Stall, turn-away, correction, side-step, lock-on rotate | scorecard `recoveries_per_pass`; p90 minus p50 over 20 s | SwSh stalls in 26% of passes; `enter_academy` every time |
| 6 | **A fixed wait a screen condition could replace.** `wait_ms` after a press, a timeout that is waited out in the normal case | `wait_ms`, `duration_ms`; an event whose duration equals its timeout | SV: 34 `wait_ms` args, 50 s in all; `Plus, 1500 ms` (mount) four times |
| 7 | **A timeout much longer than the pass.** A failure should cost about the pass time, not 30 s more | event p50 against the action's limit | 02.13's fly: 23 s when it works, 41 s to fail |
| 8 | **A copied sequence.** The same two or three events in several plans (mount, recentre, open the map) want one named action or a place fragment, so a fix lands once | identical `(kind, args)` runs across plans | SV: 20 distinct events repeated, 108 uses (52 of them the two bare ones, `ensure_overworld` and `mash_until_overworld`) |
| 9 | **A late event behind long scenes.** More than about 90 s of prefix before an event that still fails: split the checkpoint at the scene's end | scorecard `prefix_s` | 02.13: 250 s before `ensure_overworld` |
| 10 | **A start check done by failing.** The first event fails when the start state is wrong, instead of a start signature saying so | attempts under 20 s; `START UNCHECKED` in the log | 02.13: 8 of 23 attempts; PLZA logs `START UNCHECKED` 31 times |
| 11 | **A reader that fails where the plan stands.** A heading or pin read that is hidden by a marker, a banner or the time of day at this spot | `direction_unread`, `map_pin_not_read`, `leg_off_target` at one event | SV: 69 failures |
| 12 | **A mash with a gap.** A scene with stretches of no dialog box ends the mash early or runs past the end | `mash_until_overworld` duration spread; a talk restarted by one A too many | 02.13's `travel_to_blueberry` |

Lines 1, 2, 6 and 8 can be read from the plan files alone, so they can become a plan lint (section
5). The rest need the records.

An audit's output is a short list in the checkpoint's PR or an issue: the line number above, the
event, the evidence (run folder and number), and the change. Not a rewrite: one change per finding,
each verified as the dev loop says.

## 4. A cheaper, sturdier iteration

Ordered by what it saves for what it costs.

1. **Calibrate in a scratch plan, not in the checkpoint.** A number (a fly cursor hold, a leg's
   time, a turn) is measured by a one-event plan run from where the player stands, with no reload,
   as `99.01-probe` did at 14 s a try against about 100 s. Make it a habit and a place: a
   `scratch/` plan folder that is never registered, and the dev-loop skill saying "a number is
   found in a probe plan or with `gamepilot ctl`, then written into the checkpoint with the run
   that measured it".
2. **Measure, do not search.** Where a reader exists, the number is computed: the fly cursor's
   offset from the map's two icons, a leg's time from two position reads and the measured speed
   (`Stick_walk.Move_physics`). A search by reload is the last resort.
3. **Start from the event under test.** mGBA has `--from-event`; a console has no save state, but
   it often has the state already: after a failure at event 6, the player stands where event 6
   starts. Let `gamepilot run --from-event ID` on a console run from the current screen when the
   event declares a start it can check (a place, free control), and say `START UNCHECKED` when it
   cannot. This removes the reload and the prefix for every retry of a late event.
4. **Split at scenes.** A checkpoint whose prefix is over about 90 s (checklist line 9) is two. The
   games autosave or save at different points, so the split is where a save exists; SV's rule that
   progress is saved at the next start applies.
5. **Fail fast.** A timeout sits a little above the slowest pass seen, not at a round number; the
   scorecard gives the p90 to set it from.
6. **Check the start first.** A start signature (PLZA's `Screen_signature`, SV's
   `ensure_overworld` plus a place read) turns the 12 s failed first event into an immediate
   "reload needed", and makes item 3 safe.
7. **Turn each console failure into an offline case before the next console run** (dev-loop phase
   4), in the cheapest form that reproduces it:
   - a reader miss: the frame from `frames/` or `failure.png` into the reader's fixtures, checked
     by `probe_images` and the reader's test (the hidden N of 02.13 is one frame);
   - a decision bug: a `fake_game_steps` test;
   - a sequence: the passing run's `wire.jsonl.gz` as a replay fixture
     (`gamepilot replay checkpoint`). SV has 31 under `sv/programs/autostory/series/test/`; the
     SwSh and PLZA story programs have none in the tree, which AGENTS.md's rule for games with no
     emulator asks for.
8. **Know what replay cannot do.** A wire log replays the screens the console showed for the
   inputs that were sent. Change a leg's time and the replay diverges (`Replay.Divergence`); it
   says nothing about where the new leg ends. Replay guards readers, decisions and plan decoding.
   Movement changes are checked by physics tests (a fake console that walks a leg and stops at a
   wall, SwSh-Movement section 4) and then on the console.
9. **Keep the frames that matter.** Records are 22 GB; the audit needs `run.json`,
   `watch_log.jsonl`, `watch_plan.json` and `frames/index.jsonl`, which are small. A pruned run
   should keep those when its frames and wire log go.

## 5. An eval system: how much

**Needed: a scorecard and three offline checks. Not needed yet: a harness that schedules console
runs to score checkpoints.** The console is the scarce thing, and section 1 came from runs made for
other reasons.

### Offline, in CI (gates)

| Check | What it catches | State |
|---|---|---|
| Replay fixtures: a recorded pass still passes | a reader, decision or plan-format change that breaks a known-good run | SV has 31; add one per SwSh and PLZA checkpoint as it reaches three passes |
| Reader corpus: frames with the expected read, per reader, positives and negatives | thresholds; the "hidden N" class | per-reader fixtures exist; grow them from failures (section 4, item 7) |
| Plan lint: checklist lines 1, 2, 6 and 8 as warnings in `gamepilot guide --check` or its own command | a new leg with no end, a new fixed wait, a copied sequence | not built; warnings first, as CI prints format-only changes |

These gate a PR like any test. They cost no console time and they are deterministic.

### On the console (advisory)

- **The scorecard per checkpoint and commit**, from every testing and verification run: pass rate
  over the last N attempts at commits on `main`, pass p50 and p90, recoveries per pass, minutes to
  the first pass. Kept as a file beside `RESULTS.tsv` (`SCORECARD.tsv`, rewritten by the script),
  so the hub can read it.
- **A regression is flagged, not gated**: a checkpoint whose rolling pass rate drops below its
  baseline by more than its noise, whose p50 rises by more than 20%, or that starts logging a
  recovery in most passes. The flag goes on the hub and into the session brief. It cannot gate a
  PR, because the run that shows it happens after the merge and on a shared console.
- **Three passes in a row stays the bar to land a checkpoint**, with its meaning stated: a
  checkpoint that passes 80% of the time passes three in a row half the time (0.8³ = 0.51). So
  three passes admit a checkpoint; the scorecard, over the runs that follow, is what says it is
  reliable. Showing 90% with any confidence takes about 22 straight passes, an hour or more per
  checkpoint.
- **Soak only where the scorecard points.** When a console would otherwise sit idle, run the three
  checkpoints with the worst pass rate since their first pass, in verification mode, and let the
  scorecard absorb the result. That is a use of `gamepilot run`, not a new system.

### On the watch hub

The hub's runs list already reads every folder (`/history.json`). Two additions, after the script
has proved the numbers useful: a `/scorecard.json` (the file above) with a table per program, and
on a checkpoint's Plan card its row (pass rate, p50, last failure class) with each event's p50
beside its live time, so a run that is slow or in a recovery is visible while it happens.

### What it is not

No learned model, no synthetic benchmark, no score across games. A checkpoint is compared with
its own past, at its own commit.

## 6. What this changes in the rules

- The dev-loop skill gains: numbers are found in a probe plan; every recovery logs `[Recover]`; a
  checkpoint's PR quotes its scorecard row (attempts to first pass, pass time, recoveries).
- `qc-structural` can check the plan-lint lines once they exist.
- Nothing changes in the engine boundary: the scorecard reads records, and `[Recover]` is a log
  line through the existing effect.

## 7. Steps, smallest first

1. **`dev/lib/checkpoint_scorecard.py` and its test**, reading today's records. No code under
   `src/` changes. Run it; file one issue per program with its table.
2. **Audit the three costliest checkpoints it names** with section 3 (today: SV 02.07 and 02.06,
   SwSh 01.13b), one finding per change.
3. Record gaps: the commit in `run.json`, `kind` in `watch_plan.json`, `[Recover]` lines (and one
   for `door_probes`).
4. Probe plans and console `--from-event` from the current screen (section 4, items 1 and 3).
5. Plan lint as warnings; replay fixtures for SwSh and PLZA.
6. `SCORECARD.tsv` and the hub's table; flags in the session brief.
7. Dead time from the wire log, for the actions step 2 found slow.

Steps 1 and 2 need no review of structure and no console. Each later step is its own PR.

## Open questions

1. Is "console minutes to the first pass" the right first ranking, or should pass rate on the
   finished story (the unattended run) lead once a program is complete?
2. Console `--from-event` from the current screen: acceptable for testing mode only, or never,
   given that every checkpoint is meant to run from its start state?
3. Where the scorecard lives in the end: the Python script beside `run_diag.py`, or `gamepilot
   runs --scorecard` in OCaml once the hub reads it.
4. Whether `[Recover]` should be a log convention or a counted effect the runner records per
   event (exact, but it touches `core/effects`).
5. How long to keep records, and whether pruning keeps the small files (section 4, item 9).
6. Whether idle-console soak runs of the worst checkpoints are wanted, given the one-program rule
   for the shared Switch.
