---
trigger: model_decision
description: Read before any console or emulator run, a catch, a test on hardware, a merge, or cleaning up worktrees and run folders.
harness: project
---

# Operating rules — GamePilot

How agents run consoles, catch, test, merge and keep the machine tidy: standing rules the user
gave in working sessions. Code rules from reviews live in `review-rules.md`; the hard rules and the
PR gate live in `AGENTS.md`. Neither is repeated here.

Each entry: the rule in one sentence; why, with the date; how to apply it. This file is refreshed
from the main session's memory now and then: a new standing rule about GamePilot work is added
here in a small docs PR, without personal details (no names, emails, trainer IDs, ROM details or
home paths).

## Console runs

### Advance the game only through program runs

Anything that moves a game forward (a new game, cutscenes, walks, battles) runs as a program or
plan, even when it fails first; hand presses with `ctl` are for setup outside the story and for
inspection.

- Why: hand-driven progress produces nothing reusable and skips the failures we learn from (said in
  a working session, 2026-11-25).
- Apply: if the program does not exist yet, park the console and write it. Allowed by hand: HOME,
  closing or starting the game, reading state, deleting a save.

### When a program misbehaves, rerun or fix it; never take over by hand

- Why: manual play hides program bugs, is not reproducible, and once cost a shiny (said in a working
  session, 2026-11-29).
- Apply: stop the run cleanly, keep its frames and log, then rerun with options or fix the code. If
  neither works, tell the user and let them decide.

### Every run is on the watch hub

- Why: a run that shows only on a localhost page cannot be watched (said in a working session,
  2026-11-25).
- Apply: on a configured Switch, `gamepilot run ... --console ID` attaches to the console's
  persistent watch session (which stays on the hub and is started automatically if Free). On mGBA,
  pass `--watch`. Never start a bare `gamepilot_daemon` by hand on a configured console; use
  `gamepilot console watch --console ID`. Check the hub's `/runs.json` lists the run.

### Per-run choices are program options, never local plan edits

- Why: an uncommitted plan edit is invisible, unreviewed and easy to leave behind (said in a working
  session, 2026-11-25). `review-rules.md` R26 covers what may be committed.
- Apply: pass choices with `--options KEY=VALUE`. If the program lacks the option, add it first.

### Never leave the console idle

When a run ends, start the next one at once, from the PR branch if the PR is not merged yet.

- Why: a long-idle game is not a known start state, and idle console time is wasted (said in a
  working session, 2026-11-29).
- Apply: if the console did sit idle, reset or reload the save before the next run.

### Keep an idle console awake, and park a running game at HOME

Whenever a console will sit idle (coding, waiting on CI, an agent or the user), keep a daemon with
keep-awake on. If a game is open, park it at HOME first (`gamepilot ctl --port N park` or
`gamepilot console park`): a game left in the overworld is not parked. With no game open, keep-awake
alone is enough.

- Why: an idle Switch went to sleep, the capture showed colour bars, and the wired controller board
  cannot wake it; a person had to press power (said in a working session, 2026-11-30). HOME alone
  still slept after about an hour (2026-12-01). The user asked for parking at HOME as the standing
  habit when a console was left idle in the overworld with only keep-awake, and keep-awake alone
  when no game is open (2026-12-05).
- Apply: game open: park first (`gamepilot console park --console ID`), then leave the console's
  persistent watch session running (its keep-awake is on by default, and `gamepilot run` attaches
  without stopping or restarting `console watch`). No game open: the watch session's keep-awake is
  enough. Resume or reload the save before the next run, and take a shot (`gamepilot ctl --console
  ID shot`) to check the capture is not colour bars.

### Near the usage limit, park and schedule a wake-up

- Why: a limit hit mid-run leaves the console mid-battle with nobody watching (said in a working
  session, 2026-11-30).
- Apply: on a usage-limit warning, stop the program at a safe point (never mid shiny catch), press
  HOME, and schedule a wake-up after the window resets; on waking, reload and resume.

### Decide operational choices; don't block on questions

Once the user has stated the goal, pick the route and act; never leave the console idle waiting
for an answer.

- Why: a confirmation question asked twice stalled work (said in a working session, 2026-11-25),
  and a question about in-game strategy left the console idle all night (2026-11-29).
- Apply: decide in-game and operational choices, then report the choice and how to override it.
  Check state with a screenshot before irreversible steps. Ask only what is truly the user's call
  (design decisions), and keep other work running meanwhile.

## Catching

### Keep a frame of every shiny

- Why: the shiny is the payoff of a long run, and the run record is the proof (said in a working
  session, 2026-11-30).
- Apply: any shiny verdict or catch, in any game, saves a named frame in the run folder that pruning
  never deletes, linked from the watch and series pages. A new catch path must keep it too.

### With a shiny out and an error the program can't handle, park at HOME

The program never soft resets or goes back to the last save while a shiny target is in battle.

- Why: a shiny was lost when a failed heal step led to a soft reset (said in a working session,
  2026-11-30).
- Apply: try every fallback first (keep throwing balls). Then go to HOME, log loudly, and end the
  run as needs-takeover, with no reset. This is the one exception to "never take over by hand".
- Except an RNG target: a reset times the same shiny again, so a catch that fails (paused, out of
  balls, party wiped, battle over) resets and starts over ("if whole thing failed, we just start
  all over again ... there is no reason to just stop and bail", the user, 2026-12-09). A shiny
  caught but stuck in the dialogs after the catch is still parked.

### After manual switches in a catch battle, finish the battle by hand

- Why: the catcher's slot options are save-order slots, and the battle party list reorders after
  switches; a restarted catcher picked the wrong Pokémon and knocked out a shiny (said in a working
  session, 2026-11-29).
- Apply: once anyone was switched by hand, throw the balls by hand too, or first check the catcher
  maps rows right. Never save after a lost legendary; soft reset.

### Calibration catches use the surest ball the save can spare

- Why: a calibration catch is never saved, so it only needs to succeed, at once: a Master Ball is
  the ideal (no missed throws, no turns for the foe). BDSP uses Ultra Balls today only because its
  save has few Master Balls; FRLG on console B has plenty (duplicated), so it calibrates with them
  (said in a working session, 2026-11-29 and 2026-11-30).
- Apply: pick the calibration ball per save from stock, not per game: Master Balls when the save
  can spare them (a new save that still has its Master Ball keeps it for calibration, not for a
  shiny), else the cheapest good ball (BDSP: `--options ball=ultra`). Shiny catches keep Luxury Balls.

### Count what each species still needs before catching

- Why: a duplicate catch wastes console time (said in a working session, 2026-11-30).
- Apply: keep a per-species ledger (wanted, have, still needed) per save, read from that save's
  Pokédex, not from run names. Check it before choosing a catch checkpoint and skip species already
  met. An evolution that is wild only out of reach counts as not wild; a static encounter counts as
  a source.

## Testing

### Test scope follows what changed

- Why: rerunning plans on mGBA after a refactor that provably expands to the same events wastes runs
  (said in a working session, 2026-11-24).
- Apply: no mGBA rerun when tests prove identical events (actions, args, targets, order). One smoke
  run of one plan when the live path changed (loader, handler, runner). Full mGBA, then Switch,
  testing only for behaviour changes: new actions, readers, timings, tiles. Say which case applies.

### Colour readers tolerate a different capture card

- Why: another capture card, or the emulator against the Switch, renders colours a bit differently
  (said in a working session, 2026-11-24).
- Apply: every new colour reader gets a test that perturbs its real frames and expects the same read
  (brightness ×0.9 and ×1.1, each channel ±12, contrast 10 % toward grey). Report each threshold's
  headroom on real mGBA and Switch frames; no threshold sits right at a measured value.

### Two editions of one game: three passes on one, one on the other

- Why: proves a checkpoint in both games and languages without tripling console time (said in a
  working session, 2026-11-30).
- Apply: a new checkpoint runs three passes on whichever edition is loaded first, then one on the
  other. Don't delete a save to re-verify old checkpoints; a planned wipe does that.

### Inside a town, fly past it before planning a route through it

- Why: the stitched colour map shows no town levels, walls, terraces or stairs, so planner routes
  through Artazon stopped at a new wall on every try (ten console runs, 2026-12-07); flying to its
  already-registered east Pokécenter and riding open ground passed first time.
- Apply: before routing through an SV town, open the map (Y) and look for a registered flypoint
  past it (a wing by the Pokécenter icon); measure it into `fly_places.json` and fly, outdoors only.
  Plan rides on open ground; use `--avoid` for areas the map can't see into. After two failures
  inside a town, ask the user for a recorded hand route.

### A new SwSh area starts from Bulbapedia's guidebook map

Before planning legs for any new SwSh area, fetch its north-up official-guidebook map from
Bulbapedia, `File:<Area>_SwSh.png` (towns `<Town>_SwSh.png`, routes `Galar_Route_<n>_SwSh.png`),
through the Wayback Machine.

- Why: the user pointed to this source twice: "we had a few map references before" (2026-12-06),
  and "same source as last time -- you should have a reference" (2026-12-08, for Glimwood
  Tangle). Walkthrough sites' images are mostly screenshots, and blind probing in an unmapped
  area wastes console hours.
- Apply: fetch the map before any web search for walkthroughs and before any console probing,
  with the recipe in `src/games/pokemon/swsh/maps/README.md`:

  ```sh
  F=Glimwood_Tangle_SwSh.png; H=$(printf %s "$F" | md5)   # md5sum on Linux
  curl -sL -o "$F" "https://web.archive.org/web/2024id_/https://archives.bulbagarden.net/media/upload/${H:0:1}/${H:0:2}/$F"
  file "$F"   # must say PNG image data
  ```

  Keep the image out of the repo; cite it in the map's `reference_source`.
- Then place yourself before every move: reset and pin the save on the map, mark ledges
  (short brown bars) and roads, number the route's points, and walk one short leg at a time,
  saying which point each frame shows ("can you tell where you are on the map?", user,
  2026-12-08). The steps are in that README, under "Walking a new area with the map".

### Hand legs go into a plan verbatim first

When a hand probe becomes plan legs, copy every leg as it was walked (stick angle `atan2(x, y)`
and hold time), blocked pushes included. Then reload the save and run it. Shorten or drop legs
only after a pass, one leg per test run.

- Why: Glimwood Tangle's 25 hand legs, replayed exactly, passed 3/3 from the first run. Ballonlea's
  town legs, tidied before any test, walked into the Pokémon Center's door on the first run.
  Each leg starts where the one before it stopped, so tidying one leg moves every leg after it
  (2026-12-08).

### A SwSh gym is entry, mission, leader

Before writing a gym's plans, scout the whole gym once by hand: walk, mash A and take a frame every
15 to 25 presses. Then reload the save and copy the shape of the last gym's plans: entry (to the
doors, ending on `fade_black`, a mash through any lobby scene, the carpet, `talk`, a mash through
registration), the gym's own mission ending with a `mission_cleared` mash to the tunnel, and one
`gym_leader_battle` with a 900 s limit.

- Why: Ballonlea's three gym checkpoints took about an hour this way, against several hours for
  earlier gyms planned piece by piece (2026-12-08).

### A fast chase replays the hand drive as fixed legs first

When a move must be fast (a titan that dives as you arrive, a moving target), record the user's
hand drive, cut it into a few compass legs between tracked points, and run them as one steered
dash (`by: dash` with `legs`: the camera turns once, the stick steers, no stop between legs).
Add closed-loop corrections only where that drifts.

- Why: hours of closed-loop chasing of Orthworm's second phase (minimap-corrected stick, camera
  turned onto the target) swung left and right ("too much left and right swings", user,
  2026-12-08) and never hit; the user's drive as five fixed legs passed first time, then 3/3.
  Noisy reads (a colour blob, a minimap position that jumps 10–15 px) make a steering loop swing.
- Apply: padbridge `--record` while the user drives, track positions from the frames
  (`sv-area-plane`), draw the legs over the user's path for the user, then run them. Check what
  the engine already has (`legs`, steered dash, `sticks`) before writing a scratch script.

### End a checkpoint on something you can see

- Why: a contact with a titan that "felt like a hit" was not one, three times; only the scene
  proved it. Ending 05.17 with Orthworm on the ground in front of the camera made each pass
  checkable from one frame ("make the end of the checkpoint with orthworm in sight so it's easy
  to verify", user, 2026-12-08).
- Apply: when no reader checks a checkpoint's goal, add a last event that turns the camera onto
  the proof (the titan, the door, the NPC) and read that end frame on every pass. Claim a hit,
  a catch or an unlock only with the frame that shows it.

### An SV titan's second phase is a double battle beside Arven

- Why: 05.18's first run failed with every move "refused" because the plan fought Orthworm's
  second phase as a single battle; Klawf's second phase had already shown the shape (2026-12-08).
- Apply: a titan checkpoint copies the last titan's plans: walk in (`end: "battle"`), phase 1,
  the chase or scene, then `titan_battle` with `double_phases: [1]` and its `unlocks`, a
  `mash_until_overworld` through the talk, and `ensure_overworld`.

### A timed pass is not proof: check the story moved

- Why: a gym-test checkpoint of timed walks "passed" while the player never left the lobby, and
  another while its counter stayed at 0 (2026-12-07).
- Apply: after a first pass of a checkpoint whose steps are timed, read its frames for the flag
  that should move (a counter, a talk, a place) before running it three times.

## PR workflow

### Merge PRs one by one; don't let them pile up

- Why: piled-up PRs go stale, conflict and hide progress (said in a working session, 2026-11-29).
- Apply: when `sh dev/review/pr_gate_status.sh` shows green CI with no current verdict, start
  qc-structural at once (Tier 0 PRs skip qc-structural per `.agents/rules/autosubmission-policy.md`)
  and merge when the gate allows (`sh dev/review/merge_pr.sh`), without waiting for the owning
  agent.

### Show the console run on the PR; a console-tested PR is not held for being reworked

- Why: on #1858, held as reworked twice after its console pass: "you tested that on console right?
  then with QC / CI passes if can just go in. The PR testing evidence is the console run
  (screenshot / low res recording) would have been helpful" (user, 2026-12-20).
- Apply: a PR tested on a console links that run in its `## Tested` section: a frame sheet (one
  frame every few seconds, 240 px wide tiles) and a low-res clip (480 px, 4 fps) made from the run's
  `frames/` with ffmpeg, uploaded to the `console-evidence` pre-release
  (`gh release upload console-evidence --repo dayfine/GamePilot --clobber <files>`, files named
  `pr<N>-<checkpoint>-...`) and linked by its download URL. Look at the sheet before linking it:
  it must show the step the PR changed. Then add the `console:tested` label. The run must be of the
  PR's code; a later commit that changes what ran needs a new run and new links. With the label, a
  PR reworked twice merges on CI and an APPROVED verdict at the tip (`merge (structural: reworked
  twice, console tested)` in `dev/review/gate_row.py`). A design doc, a `gate/policy` change and
  the `review:user` label still wait for the user.

### Answer every review comment before a merge

- Why: a line comment on #1859 ("nit: these do not run in the mgba app") sat unanswered while the
  gate showed the PR as mergeable: "do you also check PRs for comment as part of the process?"
  (user, 2026-12-20). The gate read only qc verdicts.
- Apply: `dev/review/gate_row.py` holds a PR with an unresolved review thread at `answer comments
  (<n>)` (`dev/review/add_unresolved_threads.py` counts them for `pr_gate_status.sh` and
  `merge_pr.sh`). Answer each thread with a reply saying what changed (or why nothing does), push
  the fix, then resolve it: `gh api graphql -f query='mutation { resolveReviewThread(input:
  {threadId: "<id>"}) { thread { isResolved } } }'` (ids from the PR's `reviewThreads`). A
  question for the user stays open until the user answers. Read the PR's plain comments too
  (`gh api repos/dayfine/GamePilot/issues/<n>/comments`) at every gate check; the gate does not
  count them.

### Keep at most five open PRs per game, and label every PR

- Why: "try to keep the working set under 5, also we should label the PRs" (user, 2026-12-06).
  Many open PRs at once hide which ones need the user, and stacks drift from main.
- Apply: before starting or delegating new PR work for a game, and again right before
  `gh pr create`, run `python3 -I dev/review/pr_labels.py --check-new game:<game>`: it fails when
  the game already has five open PRs (drafts count). At five, merge, finish or close one first.
  Set the scope label at creation (`gh pr create --repo dayfine/GamePilot --draft --label game:sv`)
  and keep the labels current:
  - exactly one scope label: `game:<game>` (one of those `.github/release.yml` lists) for game code,
    plans or maps, or `core` for the engine, base, core and tooling (no single game; no cap).
  - `review:user` while it waits on the user (a design doc, a PR reworked twice, a `gate/policy`
    change, or a design question; enforced as Tier 3 by `dev/review/gate_row.py`); remove it once
    the user has answered.
  - `stacked` while it says "Depends on #N" on another open PR; remove it once that one merges.
  - `design` for a design doc or a PR whose main question is a design call.
  Briefs for agents that open PRs say which labels to set. The `PR labels` workflow
  (`dev/review/pr_labels.py`) fails a PR with no scope label or two, and the sixth and later open
  PR of a game by creation time; `sh dev/review/pr_gate_status.sh` shows them as `add label` or
  `over cap`. An over-cap PR passes once an older one closes and its check reruns (a push, or the
  label removed and added again).

### Every PR targets main

- Why: "by default PRs should always target main. We are not even using development branches"
  (user, 2026-12-20), after #1882 was opened on #1859's branch, merged there, and lost when that
  branch was force-pushed, so #1859 reached main without it.
- Apply: open every PR with `--base main` (`gh pr create --repo dayfine/GamePilot --base main
  --draft`), and never move a base off main. Work that needs an open PR says "Depends on #N" above
  its first sentence and keeps base main; its diff shows the other PR's commits until that one
  merges, then rebase it on main. The `PR base` workflow (`.github/workflows/pr-base.yml`) moves a
  PR opened on, or moved to, another base back to main and comments why.

### One WIP draft per lane; small chunks cut from it onto main

- Why: "the stack keeps modifying the same files, so it's kind of noisy? maybe better to keep a
  monolith WIP PR and then split out submittable chunks out of it" (user, 2026-12-12), after two
  FRLG stacks (five and three PRs deep) touching the same files had to be restacked at every squash
  merge. Folding open PRs into each other was rejected ("not ok").
- Apply: a lane (one game's feature line, such as FRLG RNG and roamer) keeps one draft PR titled
  `WIP: <lane>`, labelled `game:<game>` and never marked ready. New work for the lane lands on its
  branch, and console runs build from it. When a piece stands alone on main, cut it as its own small
  PR from `origin/main` (no "Depends on"), take it through the gate, and rebase the WIP branch on
  main once it merges, so the WIP diff shrinks. Never stack a chunk on another open chunk, and never
  fold open PRs together without the user's word. The WIP draft takes one of the game's five slots.

### Hold some structural PRs for the user, and read inline comments first

- Why: about twenty structural PRs were once merged with none left to glance at, and one merged
  over an unread inline comment (said in a working session, 2026-11-25).
- Apply: in a stack or a long merge run, hold at least one PR per stack or per about five structural
  PRs, posted with its link and one line on what to look at. Read the user's inline comments before
  every merge.

### Merge what the user approved in substance

- Why: waiting for the user to press merge stalls the queue (said in a working session, 2026-11-25).
- Apply: merge such PRs (map PRs in PokemonSimulation too) once CI is green. Leave non-urgent reviews
  parked, and don't list them in every status.

### A PR body: one sentence, then Why, How and Tested

- Why: the body is what a reviewer reads first and what the squash commit keeps; a long one, or
  one that says something other than the diff, costs both (said in a working session, 2026-12-06;
  `review-rules.md`, R36). A body that opens on mechanism and numbers is "really hard to follow"
  (the user on #1224, 2026-12-09): it should "start with a single sentence, then WHY, and then
  HOW", with markdown headers for WHY and HOW "as well as TESTED" (on #1286, 2026-12-09).
- Apply: one sentence on its own line saying what the PR does, in words a reviewer new to the
  code follows; then three headed parts, a sentence or two each:
  - `## Why`: what was wrong or missing, as the player or the reviewer sees it.
  - `## How`: what the change does, and the contract change if any (else "no contract change").
    Only the one or two numbers that prove the point.
  - `## Tested`: say plainly which of these ran: unit tests (suites by name), mGBA, a console
    run (with its result), and for a reader its test images (how many real frames, positive and
    negative, R37). "Not run on mGBA or a console" when only unit tests ran.
  No other headers, tables or file lists; work on top of an open PR adds "Depends on #N" above
  the first sentence (base still main).
  After a rework, reread the body against the diff and correct it. Comments and plan
  `notes`/`why` change in the PR only when the contract did. Say both in briefs for agents that
  write code or PR text. qc-structural checks them as S10.

### Squash merges carry an explicit message

- Why: GitHub's default squash message joins every commit on the branch, so main's log grew into
  pasted descriptions (said in a working session, 2026-11-25).
- Apply: merge with `sh dev/review/merge_pr.sh N --message "<PR body prose and session trailer>"`,
  the only way an agent merges (AGENTS.md, "PR gate loop"). It refuses a merge with no message and
  sets the title to `<PR title> (#N)` unless `--title` gives another.

### Start small follow-ups at once

- Why: "later" items get lost (said in a working session, 2026-11-24).
- Apply: a bug found but not fixed, code that could move, or a review FLAG with an obvious fix
  becomes its own commit or PR in the same turn; if it depends on unmerged work, a commit on the
  lane's WIP branch. Park only big
  items or ones that need the user's decision, and say which.

### Dune aliases go in backticks on GitHub

- Why: a bare `@fmt` in a PR body notified a real GitHub user (said in a working session,
  2026-11-24). qc-structural checks it as S9.
- Apply: write `@fmt`, `@runtest` and the like in backticks in every PR body, comment and issue,
  and say so in briefs for agents that write PR text.

### Name issues and PRs to the user by full link

- Why: a chat session can be filed under another repo, so a bare `#N` links to the wrong place
  (said in a working session, 2026-11-25).
- Apply: in chat, write `https://github.com/dayfine/GamePilot/pull/N` (or `/issues/N`) every time.
  Inside GamePilot's own PR bodies and commits, `#N` is fine.

## Agents

### One task per subagent; retire it within about 1.5 hours

Give a subagent one bounded task (one PR stack step, one checkpoint group, one tool) and stop it
when that task ends or after about 1.5 hours, whichever comes first.

- Why: a merge agent resumed task after task for 2.5 hours grew a huge context and moved slowly;
  the user asked for a rule (said in a working session, 2026-12-07).
- Apply: at each check-in, look at agents' run times. Past about 1.5 hours, stop the agent at a
  safe point (between runs or merges) and start a fresh one with a short brief: branch tips, PR
  numbers, where the save is, what is left. Don't send a finished agent a new task.

### Read console frames small: one sheet per run

Load a console frame into context only downscaled (640x360 jpg), or as a full-size crop of the
small region that matters. A run is read as one contact sheet, at most 960 px wide and 12 tiles,
plus at most one zoomed frame.

- Why: contexts grew fast twice from frames: full-size shots while hand-walking (2026-12-05) and
  18 contact sheets of 1280-1900 px in one stretch of Area Zero probes ("figure out why your
  context grow so fast, too many images?", then "optimize your process to be more efficient",
  user, 2026-12-15).
- Apply: route every shot through a downscale step before reading it. Make the sheet from the
  steps the run added, not the whole run; don't reread an old sheet. Read a run's log as counts
  (battles, turns, failures) and only the failing lines, not the whole log.

### One command per console probe, and several legs per run

A probe loop on the console is one wrapper command per run: it takes the lock, runs the plan,
and prints the result line, the counts and the path of that run's one sheet.

- Why: each probe was three or four tool calls (run, log, sheet, zoom), and about 100 s of every
  run is the reload and the walk to where the new ground starts, so a probe that adds one leg
  wastes most of its run (2026-12-15).
- Apply: write the wrapper before the first probe of a stretch. Add three or four new legs per
  run. Generate the plans from a list of legs with a small script, so the next probe is a
  one-line change. Stop when the goal is seen once, or when two runs in a row add no new ground;
  then ask for a recorded hand drive rather than probing on blind.

### An image-heavy loop goes to a subagent that reports text

A loop that must look at frames run after run (route probing, reader tuning on console frames)
runs in a short-lived subagent; the main session gets its findings as text with frame paths.

- Why: the main session's context should hold decisions, not the frames behind them (same
  session, 2026-12-15).
- Apply: brief the subagent with the wrapper command, the frame limits above, the console rules
  (one run at a time, no save, no hand driving, nothing rebuilt) and a time box. It sends its
  first plan to the main session before the first console run, then runs on. It reports what it
  saw, with run folders and frame numbers, and says "not reached" plainly.

### A hand drive is guidance: legs come from its inputs and frames together

A recorded hand drive shows where a route goes. It is not a script to replay, and neither its
inputs nor its frames are enough alone.

- Why: the user, 2026-12-15 (SV Area Zero, Station 1 to Station 2): "my inputs are guidance",
  "you need to use it together with the frame!!!! not alone", "find representative frames as
  waypoint -- check for determinism", "get to each segment reliably one by one". That day a
  verbatim replay drifted onto rocks, a route drawn from frame shifts alone turned right where
  the drive turned left (11 console runs lost), and runs that pushed on through unproven legs
  always ended wedged. On calibration and the map, the same day: "are you able to calibrate?",
  "take it as a way to draw out the actual map", "try to draw it out in some minimal but readable
  (machine and human) / visual format and check them in? could be better than storing the legs in
  the plan". A four-straight-legs simplification that ignored the terrain walked under a tree's
  ledge and over a rim.
- Apply:
  - For every turn, the side read from the sticks must agree with what moves across the frames.
    Resolve a disagreement before drawing or running anything.
  - Each waypoint is one representative drive frame: where the user paused or turned, with two or
    more far marks that do not move and the horizon in view. Write down the file, the second and
    where each mark sits on screen.
  - A waypoint counts only when the program arrives at the same picture run after run, from a
    pinned start pose. Record the spread of the marks in pixels. A run with a battle proves
    nothing: rerun it.
  - One segment at a time: the plan ends right after the segment under test, and the next
    segment is added only after 3 arrivals in a row (2 while exploring).
  - Draw the program's legs over the drive's route, with the waypoint frames, and show the user
    before console runs; redraw when a run ends somewhere unexpected.
  - Calibrate instead of judging by eye. Turn rate = the far scene's measured shift per ms of
    camera stick over the focal length. Yaw error at a waypoint = the far scene's shift between
    the run's end frame and the drive's frame, in degrees. Correct a turn by the measured error
    and nothing else, one change per run. Rotation read from frames is only trusted while the
    camera stick moves: a sideways walk shows as false yaw.
  - Turn the measurements into the area's map and check it in as a plane file
    (`<area>.plane.json`; unit: seconds of running; origin: a pinned pose): landmarks
    triangulated from bearings (a standing look-around in the drive is a panorama from one
    spot), hazards where runs wedged or fell, waypoints at the route's corners with the marks
    that identify each, the driven path. `dev/maps/plane_svg.py` draws it as an SVG beside it
    and fails a stale one (`--check`); legs are not stored, they follow from the waypoints
    (`--legs`), so a correction moves one waypoint instead of every leg after it. Say in the
    file's `source` and notes what is measured and what is dead reckoning.

## Housekeeping

### Watch disk space

- Why: a full disk stops console runs, builds and agents at once; per-frame wire logs grow to about
  1 GiB a run (said in a working session, 2026-11-30).
- Apply: in every loop tick of a console session, check free disk space and report when it is under
  50 GB. Gzip finished wire logs right away.

### Keep worktrees within the disk budget

- Why: worktrees pile up quietly, and each GamePilot worktree holds its own submodule clones of
  0.5–2 GB (said in a working session, 2026-11-30).
- Apply: keep the primary clones and the worktree folder under 30 GB together and check at each loop
  tick. Remove a PR's worktree as soon as it merges, saving any uncommitted changes to a local
  `archive/wt-<name>` branch first. Reuse one worktree (a new branch from `origin/main`) for related
  PRs in a session. An agent's worktree with no open files may still be in use: ask the agent before
  removing it.
