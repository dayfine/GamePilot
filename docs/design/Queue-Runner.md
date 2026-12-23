# Queue runner: checkpoints with attempt budgets, one job (draft, 2026-12-20)

Issue #1852. Console B's dex catches run from a text queue of shell commands
(`dex_queue_runner.sh`, `roundrobin.sh`, `dexloop8.sh`): each line runs one checkpoint folder,
retries it on an RNG miss, gives every unfinished target a few tries per round, and after a pass
may run follow-up plans (egg pickup, deposit, parents out). A queue file replaces them. #1855
already moves the player from wherever a plan ended to the next plan's start (`Start_travel`, run
by every FRLG grid checkpoint), so the queue does not move anyone itself.
Start_travel flies, so an entry chains after any other only if the plan before it ends outdoors;
`python3 dev/plans/plan_ends_audit.py --stranded` lists the FRLG plans that do not.

A queue sits beside program sequences (`Program-Sequences.md`): a sequence runs whole programs once
each in a fixed order; a queue runs single checkpoints, each tried up to a budget, and keeps going
past a target that runs out of tries.

## The format

`*.queue.json`, `"format": "gamepilot-queue/1"`:

```json
{
  "format": "gamepilot-queue/1",
  "id": "frlg-dex-b",
  "title": "Console B dex catches",
  "options": {"game": "firered", "fly_slot": "3"},
  "miss_reasons": ["wild_rng_no_encounter", "wild_rng_not_shiny"],
  "items": [
    {"id": "egg-squirtle", "program": "frlg.dex_collection", "checkpoint": "06.10-egg",
     "attempts": 4,
     "on_pass": [
       {"program": "frlg.dex_collection", "checkpoint": "06.11-deposit"},
       {"program": "frlg.dex_collection", "checkpoint": "06.12-parents-out"}]},
    {"rounds": 3, "entries": [
      {"id": "seel", "program": "frlg.dex_collection", "checkpoint": "05.20-seel",
       "options": {"species": "seel"}, "attempts": 8},
      {"id": "ponyta", "plan_dir": "/abs/plans/ponyta", "checkpoint": "05.30-ponyta",
       "attempts": 8}]}
  ]
}
```

- **An entry** is one checkpoint: a registered `program` or a `plan_dir`, the `checkpoint` id (run
  as `--from C --to C`), its `options` (over the queue's own `options`), and `attempts`, the runs
  it gets per round (default 1). `id` names it in the progress file (default: the checkpoint) and
  is unique in the queue. An optional `title` is what a person reads for it ("Shiny
  Seel"); without one, the `id`.
- **An item** is an entry, or a round-robin group: `rounds` and its `entries`. Each round gives
  every entry of the group that has not passed its `attempts`, in order; a pass takes it out of
  later rounds. A lone entry is a group of one round.
- **`on_pass`**: steps (same fields as an entry, no budget) run once, in order, after the entry
  passes. A failed follow-up stops the queue: the save is mid-way (an egg in the party).
- **`miss_reasons`**: what a "no luck within budget" failure says. A failed run whose last ending
  (`at: reason`) contains one of them is a miss and counts against the budget. The engine knows
  no reason names; the game's queue files list them.

## Running

`gamepilot queue run FILE.queue.json [--dry-run] [FLAGS]` takes the console's claim once (as a
sequence does) and runs the items in order. The runner's flags (`--console`, `--watch`, ...) pass
to every run.

- **Pass**: the entry is done; its `on_pass` steps run next.
- **Miss**: one attempt used. When the round's attempts are used, the entry waits for the next
  round, or is spent after its last round. The queue goes on.
- **Any other failure** (a run's hard failure, a refused plan, a failed follow-up): the queue
  stops, with the entry, the run's `at: reason`, and exit code 1. The attempt is not counted.
- **Stop** (`gamepilot stop`, the hub): the queue stops after the current run, exit 130.

## Progress and resume

Progress lives at `<runs>/queues/<run id>/queue.json` beside a copy of the file (`spec.json`),
rewritten after every run: each entry's status (`pending`, `following N`, `passed`, `spent`),
rounds done, tries this round and tries in all, and the stop reason. An entry is consumed only
when it passes (with its follow-ups) or spends its budget, so `gamepilot queue resume RUN_ID`
starts at the same entry, round and try count. `gamepilot queue status RUN_ID` prints it.

`queue.json` also keeps `pid`, the process running the queue. It is written aside and renamed, so a
reader never gets half a file.

### Whether a queue runs

A killed process leaves `stopped: null` behind, so a reader (`queue_progress`) decides in this
order:

1. Every entry passed or spent: finished.
2. `stopped` is set: stopped, with that reason.
3. Its run id holds a console's claim, or `pid` is a live process that started before
   `queue.json` was last written (a later one only got a dead producer's number): running. The
   entry running now is the one whose status is `following N`, else the first `pending` one in the
   runner's order (the first unfinished item; in a round-robin group, the fewest `rounds_done`).
4. Otherwise: not running.

## The watch page

Each run goes under `Series_watch.with_sequence`, as a sequence step. Its series record also carries
the queue's whole list (`sequence.listed`): each entry's title, checkpoint, state (`done`,
`running`, `waiting`, `out_of_tries`), tries and budget, as they stood when the run started. The run's page
draws it in the Run card under "Step 3 of 7", which then counts entries, not runs. The running row
is kept in view, and shows passed or failed once the run ends; the next run's page has the new
list. A record without `listed` (an older runner, a program sequence) shows only the step line.

The list is the queue this runner runs. When a script runs its list as several queues, the page
shows the inner queue; the script's own list is on `gamepilot ui`.

## The hub's queue card

`gamepilot ui` shows each recent queue run as a card under "Active & Recent Runs" (`GET
/api/queues`; `src/hub/lib/queue_api`; `src/hub/web/queues.js`): the console
while it is held, and every entry in file order with its checkpoint, state, tries of its budget and
follow-up steps. Running queues come first and open, each holding the card of its run going now,
matched by run folder; then the runs of no queue; then the last eight ended queues, folded, with
the reason a stopped one stopped. A queue's run is one the hub did not start, so its card has the
watch page's link and the command, with no log and no Stop: Stop is on the console's own card, and
stops the queue.

Whether a queue runs is decided as above ("Whether a queue runs"). The hub finds the process with
`ps`; Windows has none, so there only the claim counts.

**The link to the live run** is the newest `.watch/series/<run id>-<n>.json` still going. A
running queue with none of its own takes the one of the only other running queue whose current entry
has the same `program` (or `plan_dir`) and `checkpoint`; that other queue is then listed inside this
entry and has no card of its own. A queue between runs counts as a match too, so two matches give no
link, and queues known to be on different consoles never match. A script's list does not say its
console: while its own queue is not running yet, or has just ended, it can still show a queue on
another console at the same checkpoint.

### What another producer writes

A script that runs its list as several queues can show the whole list as one card. It makes one
folder `<runs>/queues/<run id>/`, with a run id no other queue run has, and writes two files:

- `spec.json`, once: a queue file as above (`format`, `id`, `title`, `items`), with every item of
  the list. Copy each item's `program` and `checkpoint` from the queue that will run it, or the
  card has no live link.
- `queue.json`, at the start and after every change:

  ```json
  {
    "run_id": "console-b-20261222-210000",
    "queue_id": "console-b",
    "pid": 4242,
    "stopped": null,
    "entries": [
      {"id": "seel", "status": "passed", "rounds_done": 0, "tries_in_round": 0, "tries": 2},
      {"id": "ponyta", "status": "pending", "rounds_done": 0, "tries_in_round": 0, "tries": 0}
    ]
  }
  ```

  Every field but `pid` and `stopped` is required. `status` is `pending`, `following N` (passed;
  its `on_pass` step N, from 1, runs now), `passed` or `spent` (given up). `tries` counts runs that
  passed or missed. An entry left out counts as pending with no tries.

`pid` is the process that stays alive for the whole list (`$$` in a shell script, not a child's).
Write `queue.json` aside and rename it over the old one, so the hub never reads half a file. When
the list stops early, set `stopped` to the reason; set it back to `null` to go on. The folder is
only read: `gamepilot queue resume` would run a copy's items itself.

## The hub's queue card

`gamepilot ui` shows each recent queue run as a card under "Active & Recent Runs" (`GET
/api/queues`; `src/hub/lib/queue_api`; `src/hub/web/queues.js`): the console
while it is held, and every entry in file order with its checkpoint, state, tries of its budget and
follow-up steps. Running queues come first and open, each holding the card of its run going now,
matched by run folder; then the runs of no queue; then the last eight ended queues, folded, with
the reason a stopped one stopped. A queue's run is one the hub did not start, so its card has the
watch page's link and the command, with no log and no Stop: Stop is on the console's own card, and
stops the queue.

Whether a queue runs is decided as above ("Whether a queue runs"). The hub finds the process with
`ps`; Windows has none, so there only the claim counts.

**The link to the live run** is the newest `.watch/series/<run id>-<n>.json` still going. A
running queue with none of its own takes the one of the only other running queue whose current entry
has the same `program` (or `plan_dir`) and `checkpoint`; that other queue is then listed inside this
entry and has no card of its own. A queue between runs counts as a match too, so two matches give no
link, and queues known to be on different consoles never match. A script's list does not say its
console: while its own queue is not running yet, or has just ended, it can still show a queue on
another console at the same checkpoint.

### What another producer writes

A script that runs its list as several queues can show the whole list as one card. It makes one
folder `<runs>/queues/<run id>/`, with a run id no other queue run has, and writes two files:

- `spec.json`, once: a queue file as above (`format`, `id`, `title`, `items`), with every item of
  the list. Copy each item's `program` and `checkpoint` from the queue that will run it, or the
  card has no live link.
- `queue.json`, at the start and after every change:

  ```json
  {
    "run_id": "console-b-20261222-210000",
    "queue_id": "console-b",
    "pid": 4242,
    "stopped": null,
    "entries": [
      {"id": "seel", "status": "passed", "rounds_done": 0, "tries_in_round": 0, "tries": 2},
      {"id": "ponyta", "status": "pending", "rounds_done": 0, "tries_in_round": 0, "tries": 0}
    ]
  }
  ```

  Every field but `pid` and `stopped` is required. `status` is `pending`, `following N` (passed;
  its `on_pass` step N, from 1, runs now), `passed` or `spent` (given up). `tries` counts runs that
  passed or missed. An entry left out counts as pending with no tries.

`pid` is the process that stays alive for the whole list (`$$` in a shell script, not a child's).
Write `queue.json` aside and rename it over the old one, so the hub never reads half a file. When
the list stops early, set `stopped` to the reason; set it back to `null` to go on. The folder is
only read: `gamepilot queue resume` would run a copy's items itself.

## Layers

- `src/program_sequence/lib` (pure): `queue_format` (the file), `queue_state` (progress, the next
  action, an outcome applied, JSON), `queue_progress` (each entry and the queue as a
  person follows them), `queue_runner` (the loop over a `game_steps` record: run a
  step, save progress, stop asked). Tests drive it with a fake runner.
- `src/core/live_run`: `Series_watch.with_endings` collects the endings of the runs inside a call,
  so the runner reads why a run failed without parsing logs.
- `src/bin/queue_command.ml`: the command, the claim, runs through `Checkpoint_families`.

## Not in v1

Branching on outcomes other than a pass, a per-entry time box, and a hub Resume button.
