# Checkpoint efficiency audit (draft 4, 2026-12-05)

Status: **design only, nothing built.** Draft 1 proposed a scorecard over the run records; draft 2
added timing written into each plan with time bounds in a test; draft 3 reviewed both against the
run records and put a retry cost line first. This draft widens that line into an **attempt
report**, after the user's question on the PR: should the checkpoint runner say more than passed
or failed?

The plan in one paragraph: the cost of console checkpoints is in failed and repeated attempts, and
a pass says too little. On SV 02.13 a pass hid a five-minute retry cycle, recoveries that fired, an
end that did not hold and an event that did nothing; a failure hid a wrong start. The rule against
long cycles already exists (`.agents/rules/self-correcting-dev-loop.md`, rule 4) and was not
followed, because nothing shows the agent the number when it decides to rerun. So the first stage
is one thing: after every testing attempt the runner prints a short report (section 3), and the
dev-loop skill says what to do with each line. The measurements across runs follow. Timing kept in
plan files is deferred.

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

The checkpoint is now split, in draft PR 793 (branch `sv/fly-map-region`), into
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

| **Recoveries inside passes.** The fly presses Y again when the map does not open (its failure says "after Y, twice"); `enter_academy` took 3 to 5 s in every completion against a 1.6 s straight push, so a side-step probe very likely fired each time | neither logs anything when it works, so the record cannot say | a pass that looks clean and is not |
| **An event that changes nothing.** `ensure_overworld` right after a `mash_until_overworld` that stops on the overworld | `02.13-academy-cyrano` attempt 3: 0.0 s. Flagged by the user on PR 793 and dropped there | nothing per run; a plan that says more than it does |

The first five are about the state at a checkpoint's start or end: the start was not the expected one,
or the end was called good too early. None of the seven is about time, and no bound on durations finds them.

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
| Retrying the wrong slice | Report line `cost`. New | Where to split: is there free control, can the game save there, does anything move? Or tune from where the run stopped | after every attempt |
| A pass that leaned on recoveries | Report line `recoveries`, from a counted call. New | Which earlier step leaves the recovery needed | after every attempt |
| End that does not hold | Report line `end`: the end check read again after a wait and before the save. New | When it fails: read the last frames; who is talking or walking next to the player? | after every pass |
| Wrong start (moved save, wrong game, other save's state) | Report line `start`: the live start frame against the kept one (`Keep_start_frame`, exists). `Launch_by_title` (exists) | When it differs: look at the two frames; reload, or is the kept frame the stale one? | before the first event |
| One-time page (tutorial, first-visit prompt) | Report line `events` shows an event far off its earlier passes or at its timeout. After the first sighting: the frame as a reader fixture with its colour-shifted variants, and a `fake_game_steps` test with and without the page (patterns exist; `map-switch-tutorial.jpg` is being added this way) | Put the failing frame beside the same step's frame from the other save's pass (`frames/index.jsonl` has the step of every frame) before any retry | first failure on the other save |
| An event that does nothing | Report line `events`: no input sent, under 100 ms. New | Drop it, or does it guard a case this pass did not meet? | after every pass; at review |
| First press after a load dropped | Plan lint: a plan's first event is a bare `press_button` or `mash_button`. New, small; fires on 3 of SV's 35 plans today | none | CI, on the plan's PR |
| A fix that is not locked in | Fixture, `fake_game_steps` test or wire-log replay (`gamepilot replay checkpoint`) before the next console run. Exists (rule 6) | which form reproduces it most cheaply | after each diagnosis |
| A checkpoint that is costly or flaky over time | The scorecard (section 4). New | The audit of the costliest few, by the checklist in section 5 | periodically, with the rule audit |

What replay cannot do stays true: a wire log replays the screens the console showed for the inputs
sent. Change a leg's time and it diverges; it says nothing about where the new leg ends. Replay
guards readers, decisions and plan decoding. SV has 31 replay fixtures; the SwSh and PLZA story
programs have none in the tree, which AGENTS.md asks for.

## 3. First stage: the attempt report

After every attempt in testing mode, passing or failing, the runner prints a report of at most
five lines. It goes to `story.log`, `summary.txt` and the watch page's Plan card. It is written in
`engine/run` from what the runner already holds (event times, the plan, the kept frames), so it
names no game. A line with nothing to say is left out. Its shape, on old 02.13's attempt 21 (the
recoveries are the likely ones; the record cannot confirm them):

```
[Report] 02.13-indigo-disk-unlock: WEAK PASS (2 recoveries; end not checked for saving)
  cost        retry of ensure_overworld: reload 57 s + 245 s of events before it. Over the 90 s budget: split, or tune from here.
  recoveries  fly_to_academy: map reopened (1); enter_academy: side-step (1)
  end         free control at +0 s; not read again; save off
  start       matches the start kept from attempt 15
  events      enter_academy 5.1 s (earlier passes 3.4 s)
```

**The verdict** has three values. A *clean pass*: no recoveries, the end held, the start matched.
A *weak pass*: it reached the end, with a recovery, an unchecked end or an unchecked start. A
*fail*. Whether a weak pass counts toward three in a row is open question 2; either way the agent
and the PR see which kind each pass was.

**1. Cost.** Reload time, plus the events replayed before the event that failed (the last one on a
pass), plus the longest events. Over the budget it says so. The dev-loop skill's answer, in order:
split at the last point with free control where the game can save (02.13: after `meet_cyrano`);
else tune from where the run stopped, in an uncommitted one-checkpoint probe plan (`99.NN-probe`;
the first attempt of a testing run does not reload, so a try costs seconds), and rerun the whole
checkpoint only to verify; else stop and ask. *Case: attempt 15 is the first with 128 s before
`travel_to_blueberry`; the six full reruns after it cost 32 minutes.*

**2. Recoveries.** A game tells the runner each time a recovery path runs: a counted call,
`Effects.show_recovery "side-step"`, beside `show_log`. Like `show_log` it waits for no answer and
is not in the wire log, so replay is unchanged. The runner counts per event and prints the counts.
This settles draft 3's question in favour of the call, not a `[Recover]` log convention: the
runner needs the count to give the verdict, a parsed sentence breaks when someone rewords it, and
a recovery that logs nothing today stays invisible under a convention nobody is made to follow.
The cost is one new value in `core/effects`'s interface (a structural change for the PR gate) and
a call added at each recovery path, game by game. A path not yet converted counts as zero, so the
first reports under-count. *Case: the fly's second Y and `enter_door`'s side-step, both silent.*

**3. End.** The runner reads the checkpoint's end check when the last event ends, again after a
few seconds with no input, and once more just before the save. The report gives the reads. With
saving off it says so, and the pass is weak: nothing showed the end can be saved. *Case: attempts
21, 23 and 24 passed with saving off while Cyrano repeated his line; attempt 26, the first to
save, failed at 366 s. A second read fails them at once if his line comes back within the wait
(open question 3).*

**4. Start.** Before the first event the runner takes a frame and compares it with the start frame
kept from an earlier pass of the same checkpoint on the same save. How alike they are is one
number from an image probe, with the game giving the region to compare (the minimap, not the whole
free-camera view). A mismatch is reported, not fatal: the agent looks at both frames. With no kept
frame the line says `unchecked`. *Cases: `02.13-academy-cyrano` attempts 4 and 5 started in the
Entrance Hall after Violet's autosave moved the save; nine attempts of old 02.13 started wherever
the last run stopped. Each failed its first action 12 to 41 s later instead of at once. It does
not catch the Violet tutorial page, which shows only once the map opens; the events line does.*

**5. Events.** Only the events worth a look:

- *Off its earlier passes*: duration against the median of earlier passes of this plan, shown when
  it differs by more than a third. Case: Violet's `fly_to_academy`, 42 s against 23 s.
- *Ran into its timeout*: the event ended on its limit, not on its condition. The action has to
  report which, so this arrives with the recoveries call. Case: the same fly, "did not return to
  the overworld within 30 s".
- *Changed nothing*: the event sent no input and ended in under 100 ms. Case: `ensure_overworld`
  after a mash that stops on the overworld. The line is a prompt, not a verdict: on old 02.13 the
  same event took 3 s and failed attempt 22, catching Cyrano's line. With line 3 in the runner,
  that job is no longer the plan's.

**Why not timing in the plan first** (draft 2's first stage). It writes a plan's times after its
three passes, so it has nothing to say while a new checkpoint is being written, which is when
02.13 happened. Its `--attempts` option is a command to remember at the moment the rule was
already forgotten; a report the runner prints needs no memory. Its bounds do not hold up against
today's records (section 6).

**How it is built**, smallest first, each its own PR: the cost and events lines from times (no
game code); the end reads; the start compare; the recoveries call and the timeout report, one game
at a time. The report's shape is there from the first PR, with `unchecked` where a line has no
source yet.

## 4. What follows, in order

1. **The attempt report** (section 3).
2. **Record gaps**, each small:
   - `run.json` has no commit (`gamepilot --version` knows it). Without it a flaky checkpoint
     cannot be told from one still being written.
   - `run.json` does not say which console or save ran. The Scarlet and Violet sessions above
     differ only in their `language` option, and the start compare needs the save.
   - The report itself, as `report.json` in the run folder, so the scorecard reads verdicts and
     recovery counts and does not parse text.
3. **The scorecard**: `dev/lib/checkpoint_scorecard.py` beside `run_diag.py`, stdlib only, reading
   `run.json`, `watch_plan.json` and `report.json`, writing nothing. One row per checkpoint:
   attempts and console minutes to the first pass, clean and weak passes since, pass p50 and p90,
   the top failure classes. It replaces the prototype that made section 1, so those numbers can be
   reproduced. No console time.
4. **The audit** of the three costliest checkpoints the scorecard names (today SV 02.07, 02.06,
   SwSh 01.13b) with the checklist in section 5, one finding per change. Then periodically, with
   the rule audit (`.agents/agents/rule-audit.md`).
5. **The plan lint**: first event is a bare press; and from section 5, a timed leg with no end.
   Warnings in CI first, as format-only changes are printed today.
6. **Replay fixtures for SwSh and PLZA**, one per checkpoint as it reaches three passes.

Three passes in a row stays the bar to land a checkpoint. It admits one; it does not show it is
reliable (a checkpoint that passes 80% of the time passes three in a row half the time). The
verdicts and the scorecard over later runs say that.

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
| 8 | A recovery that fires in most passes | the report's `recoveries` | SwSh stalls in 26% of passes |
| 9 | A long replay before an event that still fails | the report's `cost` | 02.13 |
| 10 | A reader that fails where the plan stands (a hidden N, a banner) | records, then frames | SV: 69 failures |
| 11 | An end next to something that moves or talks | the report's `end`, then frames | 02.13's bridge |
| 12 | A start the first event cannot tell from a wrong one | the report's `start`, then frames | 02.13-academy-cyrano in the Entrance Hall |

An audit's output is a short list in an issue: the line, the event, the run folder, the change.

## 6. Review of the earlier drafts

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
- **The day's other failures had no check at all**: start and end state, silent recoveries.
- **Draft 3's cost line was one fifth of the answer.** It is now the report's first line; its
  separate end check, start check and `[Recover]` convention are the report's other lines.
- **Cut as not earning their place yet**: `metadata.timing` with its command, bounds test, waiver
  file and guide-digest change; `SCORECARD.tsv`, the hub table and regression flags; idle-console
  soak runs; dead time from the wire log; `kind` in `watch_plan.json` (only the bounds needed it);
  pruning rules for records. Each can come back when the scorecard shows a use for it. Timing in a
  plan's diff is still a fair idea for review; it is a second step after the scorecard, not a
  first one.

## 7. Proposed alongside (not in this PR)

- `.agents/rules/self-correcting-dev-loop.md`: rule 4 says what the 90 s counts (events replayed
  before the event under work; the reload is apart) and names the report's `cost` line as its
  trigger. A new rule: read the attempt report after every attempt, a pass included.
- `.agents/skills/checkpoint-dev-loop/SKILL.md`: one answer per report line. `cost`: split, probe
  plan, or stop (Phase 1; replaces the "cycle time over 90 s" stop condition). `recoveries`: fix
  the step before. `end`: read the last frames. `start`: look at both frames before any retry; on
  a second save, compare with the first save's frame at the same step. `events`: drop or justify.
  Phase 4: three passes are reported as clean or weak.
- The user-level `console-iteration` skill: the same, by reference.
- `.agents/rules/review-rules.md`: a recovery path calls `show_recovery`; a silent fallback is a
  review finding, which qc-structural then checks on new actions.
- `.agents/rules/operating-rules.md`: a console run on a save with autosave on is told so
  (depends on open question 5).
- `.agents/agents/rule-audit.md`: the checklist of section 5 as an input of the periodic audit;
  older plans ending in a redundant `ensure_overworld` are its first batch (promised on PR 793).
- A checkpoint's PR body quotes its attempts to the first pass and its last three verdicts.

## Open questions

1. **The budget.** 90 s of events before the event under work, reload not counted, marks about
   one checkpoint in five today; 180 s marks 3 of 58. Which one, and should rule 4 be reworded to
   match?
2. **Weak passes.** Do three weak passes land a checkpoint, or must they be clean? Clean is the
   honest bar, but SwSh logs a stall in a quarter of its passes today, so it would hold work up
   until those are fixed. Proposed: weak passes count for now and the PR says how many were weak.
3. **The end reads**: how many seconds between them? Cyrano's interval is not measured yet. And
   should testing mode save on every pass, not only the last trial, so each pass proves the end?
   That moves the save, so the next attempt cannot reload to the start.
4. **The start compare**: is one similarity number on a game-given region good enough in a
   free-camera game, or should the first version only show the two frames side by side on the
   watch page and leave the judgement to the agent?
5. **Autosave.** Violet's is on by choice. Should runs on it get an option that skips the
   reload-to-start assumption, or should checkpoint development happen only on saves with autosave
   off?
6. **The report's strength**: advisory as proposed, or should a testing run refuse a second
   over-budget attempt of the same checkpoint without a flag? Advisory is how rule 4 failed, but
   the report is in the agent's face where the rule was not.
7. **Probe plans**: stay uncommitted `99.NN-probe` files in the plans folder, or get a flag
   (`gamepilot run --plan FILE`) so nothing stray sits beside real plans?
8. **Where the scorecard lives**: the Python script beside `run_diag.py` (proposed), or
   `gamepilot runs --scorecard` in OCaml.
9. **Timing in the plan**: dropped for now. Wanted later for review, and if so in the plan's
   `metadata` or in a file beside it?
