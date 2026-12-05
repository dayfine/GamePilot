# Checkpoint efficiency audit (draft 3, 2026-12-05)

Status: **design only, nothing built.** Draft 1 proposed a scorecard over the run records; draft 2
added a first stage (timing written into each plan, time bounds in a test). This draft is a review
of both against the run records, reworked into one plan. What changed and why is in section 6.

The plan in one paragraph: the cost of console checkpoints is in failed and repeated attempts, and
the worst of it is retrying a long checkpoint to test a short part of it. The rule against that
already exists (`.agents/rules/self-correcting-dev-loop.md`, rule 4) and was not followed, because
nothing shows the agent the number when it decides to rerun. So the first step is small: every
console attempt ends with one line saying what a retry costs, and the dev-loop skill says what to
do when that line is over budget. After it come two checks on a checkpoint's ends (the start is
the expected one; the end holds), then the measurements across runs. Timing kept in plan files is
deferred.

It extends `.agents/skills/checkpoint-dev-loop/` and `dev/lib/run_diag.py` (one failed run's
bundle). Movement is [Waypoint-Movement.md](Waypoint-Movement.md),
[SwSh-Movement.md](SwSh-Movement.md) and [Motion-Flow-Probe.md](Motion-Flow-Probe.md); this note
does not redesign it.

## 1. The problem, from the records

### One session: SV 02.13, 2026-12-05

`02.13-indigo-disk-unlock` on Scarlet: 28 attempts in 72 minutes, 57 of them console time, 15
reloads (14 minutes; 57 s each). Read from `run.json` and `watch_plan.json` of each attempt:

| Attempts | What happened | Cost |
|---|---|---|
| 1 to 9 | The fly cursor's `hold_ms` found by trial. Each miss waits out a 30 s timeout, most after a reload | 41 s once, 100 s three times |
| 3, 6, 8, 12, 14, 16, 20, 25, 27 | The first attempt of a run starts from wherever the last one ended, fails at "the map did not open after Y", and the reload follows | 12 s each, nine times |
| 13 | First pass through `meet_cyrano` (7 events): 57 s reload + 126 s of events, 90 s of them that scene | 183 s |
| 15 | `travel_to_blueberry` added (a 123 s scene). First pass through it: 57 s + 251 s | 308 s |
| 21 to 28 | The 10 s after the trip (Cyrano repeats his line on his own; the end check; the save) tuned by rerunning everything: attempts 21, 22, 23, 24, 26, 28 | 305 to 366 s each, 32 minutes |

Attempt 22 spent 309 s to fail at `ensure_overworld` in its last 3 s. Attempts 21, 23 and 24 passed
with saving off; attempt 26, the first with the end save on, failed after 366 s because the menu
would not open while Cyrano talked. The passes before it had measured luck, not a stable end.

The checkpoint is now split on branch `sv/fly-map-region` (local, not yet pushed) into
`02.13-academy-cyrano` (ends with free control in the Entrance Hall) and `02.14-blueberry-arrival`.
The split removes 126 s from a retry of the tail. `02.14` still replays the 123 s trip before it:
57 s + 125 s, twice the budget. No split fixes that, because there is no free control inside the
scene.

From attempt 15 on, the record had everything needed to stop: a 308 s cycle and a player standing
on the bridge, the tail's start state. A one-event plan run from where the player stands needs no
reload; SwSh's `99.01-probe` did that about twenty times the same day at a median of 6 s.

### The other failures of the day

| Failure | Evidence | What it cost |
|---|---|---|
| **A one-time page in one save.** Violet showed the "Switching between Maps" tutorial the first time the map opened; Scarlet had seen it long ago. It ate the R press, so the cursor moved on the wrong map | `02.13-academy-cyrano` attempts 1, 2: `failure.png` shows "Fly to this spot?" over Mossui Town | two 41 s timeouts and a reload |
| **The save moved.** Violet has autosave on. After the pass (attempt 3) the reload came back in the Entrance Hall, not at the checkpoint's start | attempts 4, 5: `failure.png` shows the map opened indoors | two reloads and two timeouts, 95 s each |
| **An end state that does not hold.** An NPC repeats a line on his own next to the player | 02.13 attempts 21 to 26, above | three false passes, then a 366 s failure |
| **The wrong game launched.** HOME orders tiles by recency, so a tile index started the other game | reported in the session, not found in a run record. `Launch_by_title` exists and SV's new game uses it; SV's reload still logs `cursor on tile 0, the game's tile none` | a run in the wrong game |
| **The first press after a load dropped** | reported in the session. Exposed to it: the plans that begin with a bare `press_button` (SV 02.02, 02.03, 02.05, and the new 02.14: `talk_cyrano`, A three times) | a run that fails at its first event |

All five are about the state at a checkpoint's start or end: the start was not the expected one,
or the end was called good too early. None is about time, and no bound on durations finds them.

### Across all runs

From `$GAMEPILOT_RUNS` on 2026-12-05 (about 2,250 run folders; one folder is one attempt). The
figures are draft 1's, from a prototype script that is not in the repo; the totals were recomputed
for this draft and agree within 3%.

| | SV | SwSh | PLZA |
|---|---|---|---|
| Attempts (pass / fail) | 444 (112 / 305) | 421 (134 / 274) | 218 (190 / 26) |
| Console hours (in failed attempts) | 18.4 (11.4) | 12.1 (6.4) | 5.1 (0.6) |
| Checkpoints that passed on their first attempt | 15 of 33 | 15 of 39 | 47 of 54 |
| Attempts to the first pass, p50 / p90 / worst | 2 / 9 / 28 | 2 / 10 / 20 | 1 / 2 / 6 |
| Failures that are movement | 67% | 86% | 1 of 26 |
| Reload before an attempt, p50 | 57 s | 35 s | autosave, in the run |
| Passing attempt, p50 | 193 s | 88 s | 63 s |

- **The cost is failed attempts, not slow passes**: 62% of SV's console hours. In a pass, walking
  is about a tenth of the time and scenes most of the rest, so there is little to gain inside one.
- **The costly checkpoints are few**: SV 02.07 (Olive Roll) took 28 attempts and 134 minutes to its
  first pass; the median checkpoint took two attempts.
- **A late failure replays what is before it**: 110 s at p90 in SV, 164 s in SwSh, on top of the
  reload.
- **SV's reload alone is 57 s.** Rule 4's "tuning cycle under ~90 s" leaves 33 s of events; none
  of the 8 SV checkpoints measured here fits. The budget only makes sense as *events replayed
  before the event being worked on*, with the reload apart. Measured before the last event that is
  not an end check, 12 of the 58 checkpoints whose latest pass matches today's plan are over 90 s
  (SV 2 of 8, SwSh 4 of 21, PLZA 6 of 29); 3 are over 180 s.

## 2. Which check goes where

A test can assert what is in a file: a plan's shape, a reader's value on a frame, a decision on
fake screens, a recorded run replayed. It cannot say whether an end state is stable or a place is a
good one to split at. The agent that drives the console can: it reads frames and logs. But it only
judges what it is prompted to look at, at a moment it is already looking. So each check below has
an owner and a moment.

| Failure class | Static (code, tests, CI) | Agent's judgement | When |
|---|---|---|---|
| Retrying the wrong slice | The run prints its retry cost (section 3). New | Where to split: is there free control, can the game save there, does anything move? Or tune from where the run stopped | after every console attempt |
| Wrong start (moved save, wrong game, other save's state) | `Launch_by_title` (exists). The start frame kept after a pass (`Keep_start_frame`, exists) to compare with. A start check before the first event. New | Compare the live frame with the kept start frame before the first run on a save or after an idle gap | before an attempt |
| One-time page (tutorial, first-visit prompt) | After the first sighting: the frame as a reader fixture with its colour-shifted variants, and a `fake_game_steps` test with and without the page (both exist as patterns; `map-switch-tutorial.jpg` is being added this way) | First run on a second save fails where the first save passed: put the failing frame beside the same step's frame from the first save's pass (`frames/index.jsonl` has the step of every frame) before any retry | first failure on the other save |
| End that does not hold | An end check that must still be true a few seconds later with no input, and that can open the menu. New (section 4) | Read the last seconds of a pass's frames: is anyone still talking or walking next to the player? | before a pass counts |
| First press after a load dropped | Plan lint: a plan's first event is a bare `press_button` or `mash_button`. New, small; fires on 3 of SV's 35 plans today | none | CI, on the plan's PR |
| A fix that is not locked in | Fixture, `fake_game_steps` test or wire-log replay (`gamepilot replay checkpoint`) before the next console run. Exists (rule 6) | which form reproduces it most cheaply | after each diagnosis |
| A checkpoint that is costly or flaky over time | The scorecard (section 4). New | The audit of the costliest few, by the checklist in section 5 | periodically, with the rule audit |

What replay cannot do stays true: a wire log replays the screens the console showed for the inputs
sent. Change a leg's time and it diverges; it says nothing about where the new leg ends. Replay
guards readers, decisions and plan decoding. SV has 31 replay fixtures; the SwSh and PLZA story
programs have none in the tree, which AGENTS.md asks for.

## 3. First step: the run says what a retry costs

**What.** In testing mode on a console, every attempt, passing or failing, ends with one line in
`story.log` and `summary.txt`, from the times the run already keeps for `watch_plan.json`:

```
[Cost] retry of travel_to_blueberry: reload 57 s + 128 s of events before it + 123 s. Longest: travel_to_blueberry 123 s, meet_cyrano 90 s.
[Cost] over the budget (90 s of events before the event under work). Split, or tune from here: checkpoint-dev-loop, Phase 1.
```

The event named is the one that failed, or the last one on a pass. The second line is printed only
over the budget. It needs no event kinds, so it lives in `engine/run` and names no game. It is the
only code in this step.

**The trigger in the skill.** `checkpoint-dev-loop` Phase 1 gains: when a run prints the second
line, do not rerun the checkpoint. In order:

1. **Split** at the last point before the long part with free control where the game can save
   (the agent's judgement, checked by looking at the frame). 02.13: after `meet_cyrano`.
2. **Tune from where the run stopped** when the long part is one scene right before the event:
   copy the events under work into an uncommitted one-checkpoint probe plan (`99.NN-probe`) and
   run it. The first attempt of a testing run does not reload, so a try costs seconds. Put the
   player back with `gamepilot ctl` between tries. The whole checkpoint is run again only to
   verify.
3. **Stop and ask** if neither is possible (today's stop condition).

**Why not timing in the plan first** (draft 2's first stage). It writes a plan's times after its
three passes, so it has nothing to say while a new checkpoint is being written, which is when
02.13 happened. Its `--attempts` option moves it into development but as a command to remember at
the moment the rule was already forgotten; a line in the output the agent reads anyway needs no
memory. Its bounds were also measured against today's records, and they do not hold up (section 6).

**What it would have changed on 02.13.** The second line first appears at attempt 15, the first
run through the trip (128 s of events before it; a 308 s cycle). The six full reruns after that
cost 32 minutes; most of the tail
could have been tuned from the bridge at seconds a try. It would not have caught the false passes.
The end check in section 4 is for that.

## 4. What follows, in order

Each is one PR or a few. Steps 1 to 3 change what a console run does and are tested as any runner
change: unit tests, then a console run.

1. **The cost line and the skill's trigger** (section 3).
2. **An end check that holds.** Today an SV checkpoint's end is `ensure_overworld` read once, and
   the end save runs only on the last of a run's trials, so the first passes never test whether the
   end can be saved. Proposed: the end check reads free control, waits a few seconds with no
   input, and reads it again; and where the game saves from a menu, it opens and closes the menu
   (the save's own precondition, with no save made). A few seconds per pass. On 02.13 this fails
   attempts 21, 23 and 24 instead of passing them.
3. **A start check.** Before the first event, the run compares the screen with what the checkpoint
   expects, and says "wrong start: reload" at once instead of failing its first action 12 to 41 s
   later. PLZA has `Screen_signature`; SV and SwSh have nothing (PLZA still logs
   `START UNCHECKED` 31 times). The cheap version first: the agent compares the live frame with
   the kept start frame (a skill line, no code). A reader for it is per game and comes later.
   Autosave is the special case: a save with autosave on does not reload to the checkpoint's
   start after a pass, so the run should be told (open question 4).
4. **Record gaps**, each small:
   - `run.json` has no commit (`gamepilot --version` knows it). Without it a flaky checkpoint
     cannot be told from one still being written.
   - `run.json` does not say which console or save ran. The Scarlet and Violet sessions above
     differ only in their `language` option.
   - Recoveries have no common mark, and some log nothing (`Story_walk.enter_door`'s side-step).
     One convention, `[Recover] <event>: <what>`, so a fallback that fires in every pass can be
     counted.
5. **The scorecard**: `dev/lib/checkpoint_scorecard.py` beside `run_diag.py`, stdlib only, reading
   `run.json`, `watch_plan.json` and `watch_log.jsonl`, writing nothing. One row per checkpoint:
   attempts and console minutes to the first pass, pass rate since, pass p50 and p90, the events
   with the widest spread, the top failure classes. It replaces the prototype that made section 1,
   so those numbers can be reproduced. No console time.
6. **The audit** of the three costliest checkpoints the scorecard names (today SV 02.07, 02.06,
   SwSh 01.13b) with the checklist in section 5, one finding per change. Then periodically, with
   the rule audit (`.agents/agents/rule-audit.md`).
7. **The plan lint**: first event is a bare press; and from section 5, a timed leg with no end.
   Warnings in CI first, as format-only changes are printed today.
8. **Replay fixtures for SwSh and PLZA**, one per checkpoint as it reaches three passes.

Three passes in a row stays the bar to land a checkpoint. It admits one; it does not show it is
reliable (a checkpoint that passes 80% of the time passes three in a row half the time). The
scorecard over later runs says that.

## 5. Audit checklist for a 3D plan

For step 6, and for an agent reviewing a plan before its verification passes. "Plan" lines can be
read from the plan file and may become lint; "records" lines need the scorecard; "frames" lines
need an agent looking.

| # | Look for | Read from | Seen today |
|---|---|---|---|
| 1 | A timed leg that ends against nothing (no screen end, no wall) | plan | SwSh: 22 of 60 leg events end `done`; SV 7 of 17 |
| 2 | A number found by trial, with no measurement named beside it | plan `why` | 02.13's fly `hold_ms: 1075` |
| 3 | A camera turn before a walk that sets its own heading | plan | SV: `press_button L, 800 ms` five times |
| 4 | A fixed wait a screen condition could replace | plan | SV: 34 `wait_ms` args, 50 s in all |
| 5 | The same two or three events copied across plans | plan | SV: mount, recentre, open the map |
| 6 | A plan that starts with a bare press | plan | SV 02.02, 02.03, 02.05 |
| 7 | A timeout much longer than the pass | records | 02.13's fly: 23 s when it works, 41 s to fail |
| 8 | A recovery that fires in most passes | records, once recoveries are marked | SwSh stalls in 26% of passes |
| 9 | A long replay before an event that still fails | records, the cost line | 02.13 |
| 10 | A reader that fails where the plan stands (a hidden N, a banner) | records, then frames | SV: 69 failures |
| 11 | An end next to something that moves or talks | frames | 02.13's bridge |
| 12 | A start the first event cannot tell from a wrong one | frames | 02.13-academy-cyrano in the Entrance Hall |

An audit's output is a short list in an issue: the line, the event, the run folder, the change.

## 6. Review of drafts 1 and 2

What the records and the code did not support, and what was cut.

- **The first stage could not catch its own example.** Timing is written after three passes
  (above). And the 300 s retry-cycle bound was set beside the one case it had to catch: 02.13's
  cycle is 307 s.
- **The bounds are noisy or silent on today's plans.** "Event under 2 s" hits 9 of 33 events in
  the SV plans that have a matching pass (a mount press is 1.7 s by design). "Scene time ahead of
  a later event" hits only the two Olive Roll checkpoints; on old 02.13 the only event after the
  trip was `ensure_overworld`, which the same table exempts as a check. The cycle bound, if set to
  rule 4's 90 s, hits every SV plan.
- **Backfill covers a minority.** The command keeps passes whose event ids match the plan. The
  latest pass does so for 8 of SV's 32 passed checkpoints, 21 of SwSh's 37 and 29 of PLZA's 56.
  The rest need new console passes just to have timing.
- **Three thresholds for one idea**: the checklist split at 90 s of prefix, the bounds table at
  300 s of cycle and 90 s of scene, rule 4 at a 90 s cycle. Now one: 90 s of events before the
  event under work, reload apart (open question 1).
- **Two readers of the same records**: the timing command in OCaml and the scorecard in Python.
  Now one, the script.
- **Console `--from-event` from the current screen** was proposed as new work. The SV and SwSh
  runners refuse `--from-event`, and a probe plan already does the same with no code.
- **The 02.13 account was out of date** (23 attempts and 4 passes; the session ran to 28 and 7)
  and missed the point of its last third: passes that were not passes.
- **Four of the day's five other failures had no check at all**: start and end state.
- **Cut as not earning their place yet**: `metadata.timing` with its command, bounds test, waiver
  file and guide-digest change; `SCORECARD.tsv`, the hub table and regression flags; idle-console
  soak runs; dead time from the wire log; `kind` in `watch_plan.json` (only the bounds needed it);
  pruning rules for records. Each can come back when the scorecard shows a use for it. Timing in a
  plan's diff is still a fair idea for review; it is a second step after the scorecard, not a
  first one.

## 7. Proposed alongside (not in this PR)

- `.agents/rules/self-correcting-dev-loop.md`, rule 4: say what the 90 s counts (events replayed
  before the event under work; the reload is apart), and that the run's `[Cost]` line is the
  trigger.
- `.agents/skills/checkpoint-dev-loop/SKILL.md`: Phase 1 gains the three-way trigger of section 3
  and the probe-plan recipe; Phase 0 gains "compare the live frame with the kept start frame on a
  new save or after an idle gap"; Phase 3 gains "on the second save, compare with the first save's
  frame at the same step"; Phase 4 gains "a pass counts once the end held and one pass ran with
  the end save on; read the last frames". The stop condition "cycle time over 90 s" becomes step 3
  of the trigger.
- The user-level `console-iteration` skill: the same trigger, by reference.
- `.agents/rules/operating-rules.md`: a console run on a save with autosave on is told so
  (depends on open question 4).
- `.agents/agents/rule-audit.md`: the checklist of section 5 as an input of the periodic audit,
  once the scorecard exists.
- A checkpoint's PR body quotes its attempts and console minutes to the first pass, once the
  scorecard exists.

## Open questions

1. **The budget.** 90 s of events before the event under work, reload not counted, marks about
   one checkpoint in five today; 180 s marks 3 of 58. Which one, and should rule 4 be reworded to
   match?
2. **The cost line**: advisory as proposed, or should a testing run refuse a second over-budget
   attempt of the same checkpoint without a flag? Advisory is how rule 4 failed, but the line is
   in the agent's face where the rule was not.
3. **The end check** (hold a few seconds, open and close the menu): in every game's end, or only
   where a checkpoint asks for it? And how many seconds: Cyrano's interval is not measured yet.
4. **Autosave.** Violet's is on by choice. Should runs on it get an option that skips the
   reload-to-start assumption, or should checkpoint development happen only on saves with autosave
   off?
5. **Probe plans**: stay uncommitted `99.NN-probe` files in the plans folder, or get a flag
   (`gamepilot run --plan FILE`) so nothing stray sits beside real plans?
6. **Where the scorecard lives**: the Python script beside `run_diag.py` (proposed), or
   `gamepilot runs --scorecard` in OCaml.
7. **`[Recover]`**: a log convention (proposed), or a counted effect the runner records per event
   (exact, but it touches `core/effects`).
8. **Timing in the plan**: dropped for now. Wanted later for review, and if so in the plan's
   `metadata` or in a file beside it?
