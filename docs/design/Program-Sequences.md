# Program sequences: several programs in order on one console, as one job (draft, 2026-11-29)

A program run covers one program's checkpoints. Some jobs are several programs in a row on the same
console, repeated with different options: the PLZA language sweep plays a new game in each
language, claims its gifts, banks them in Pokémon HOME and deletes the save, then starts over in the
next language. Today that is a person (or an agent) starting each run by hand, about 40 runs for
ten languages. A sequence is that list in a file, run by one command under one claim, stopped and
resumed as one job, and shown as one entry on the hub.

It builds on `Console-Control.md` (the claim, Stop, the hub) and `Watch-Page.md` (series records),
and comes after Console-Control's step 4 (sessions; its off and reserve half is PR #437), since both
change `Console_hold`.

## What exists

- **The programs.** `plza.autostory` plays 00.00-new-game to 03.15-mable-reward and takes
  `language`, `look`, `name` and `starter` (`src/program_registry/lib/plza_programs.ml`).
  `plza.claim-gifts` takes `language` (default `en`), the language its Internet gifts' names are
  found in. `pokemon_home.bank-plza` (code in `src/games/pokemon/plza/programs/bank_home`, PLZA
  engine) moves the gift catalog's Pokémon from Box 1 into their HOME boxes and saves HOME.
- **Delete-save.** Attended deletion is `gamepilot ctl delete-save GAME`, then
  `delete-save --confirm` after a person looks at the Caution screen
  (`src/bin/delete_save_command.ml`); unattended deletion for sequences is
  `Switch.Delete_save.delete` (returns `Ok Not_in_list` on HOME when no row of the
  first 6 is the game) and `src/games/switch/programs/delete_save`. Its steps are
  game-agnostic, in `src/core/switch/lib/delete_save.ml`; GAME is a key of a
  game's `delete_save_icons` (`plza`, `scarlet`, `shield`, `firered`).
- **Chains and rounds** (`src/engine/series`) cover one program's checkpoints and their trials.
  Nothing runs one program after another.
- **The claim is taken once per program run**: `Console_hold.with_target`, called by
  `Switch_series.run_series` for every Switch family and by FRLG's `run_command.ml`, and released
  when the run ends. Runs one after another leave the console free between them, and a caller
  cannot hold the claim around them: `Claim.take` refuses a process that already holds it.
- **Checkpoint families** (`src/bin/checkpoint_families.ml`): `run_series : string -> string list
  -> (int, string) result`, a plan folder and the command's args in, an exit code out.

## The gaps

For the sweep, beyond the runner itself:

1. **Korean is not typed** (`New_game_choices`, `typed = false` for `ko`). AutoStory's `language`
   option takes only the typed tags, so `language=ko` is refused before any press.
2. **Gift-name images** exist for en, fr, ja and zh-Hans only
   (`plza/assets/gift-name-vivillon-poke-ball-<lang>.png`). Claim-gifts' `language` takes all ten
   tags; a missing image is noticed only at the claim, after the menus are open ("no template of
   its name in the game's language", `gift_claim.ml`). Its option check should refuse a language
   with no image for an Internet gift still in date.
3. **Names.** Japanese and Chinese names are typed on the Latin keyboard (Simplified Chinese
   presses 英文 first) and take 6 characters; the plan's `Kosmos` has 6, so the default passes in
   every typed language. A longer name is refused for ja and zh before any press
   (`New_game_choices.problem`). The name is the player's (R26): the file leaves it out, and a
   person gives it with `--options` (below).
4. **HOME boxes 164–167 fill up**: two boxes of 30 per gift, so 60 of each gift. Nothing reads
   HOME before banking; a full box fails bank-plza mid-batch with HOME left open, unsaved
   (`Stop_open`). No static check can see this. Until a sequence step reads HOME's room first
   (`ctl home-boxes`' Look), the guide says how many sweeps fit and how to empty the boxes.
5. **Delete-save as a program** (PR 2 below), and the console states that say which program may
   follow which.

The static check (below) catches 1 and 3 before the first press today, and 2 once claim-gifts'
option check knows the images. 4 is a live failure.

## The format

A sequence is a file, `*.sequence.json`, `"format": "gamepilot-sequence/1"`. The sweep lives with
its game, at `src/games/pokemon/plza/sequences/language-sweep.sequence.json`:

```json
{
  "format": "gamepilot-sequence/1",
  "id": "plza-language-sweep",
  "title": "Every language: story to 03.15, gifts, HOME, delete",
  "options": [
    {
      "key": "languages",
      "selects": "language",
      "doc": "the languages to run, in the order below (not given: all of them)"
    }
  ],
  "for_each": [
    {"language": "en"},
    {"language": "fr"},
    {"language": "ja"},
    {"language": "zh-Hans"}
  ],
  "steps": [
    {
      "program": "plza.autostory",
      "options": {"language": "{language}"}
    },
    {
      "program": "plza.claim-gifts",
      "options": {"language": "{language}"}
    },
    {
      "program": "pokemon_home.bank-plza"
    },
    {
      "program": "switch.delete-save",
      "options": {"game": "plza"}
    }
  ],
  "on_failure": "stop"
}
```

- **`steps`**: each a registered program and its options. `"always": true` marks a clean-up step
  (below, "Failure"). A step runs its whole program; only a resume gives it `--from`.
- **`for_each`**: a list of variable sets; the steps run once per set, `{language}` replaced by the
  set's value in every option. No `for_each`: the steps run once.
- **It sets options only**, never edits a plan. Every choice a step needs is already one of its
  program's options (R14). A sequence's `--options` that are not its own pass to every step whose
  program declares them (`name=...` reaches AutoStory), so the player's choices stay out of the
  file (R26). One that no step declares, or that a step already sets, is refused.
- **It declares its own options**, as a program does. v1 has one kind, `selects`: a list of values
  of a `for_each` variable, keeping those sets in the file's order, so
  `gamepilot run language-sweep.sequence.json --options languages=en,fr` runs two. `Run_options`
  has no list value today (`One_of` takes one word); this adds `Some_of of string list`, checked
  against the values `for_each` gives the variable.

Expanded, the sweep is 4 iterations of 4 steps, 16 runs. Ten languages would be 40.

## Layers

- **`src/program_sequence/lib`**, pure, no effects: `sequence_format` (the file, as values and
  JSON), `sequence_expand` (options and `for_each` into the list of steps), `sequence_check` (the
  static check), `sequence_state` (each step's state, and the resume point). A lint layer
  `sequence` (`src/program_sequence/**`), `allow sequence sequence registry core base`; the hub's
  layer gains `sequence`.
- **The runner** is `src/bin/sequence_command.ml`. It reaches each step's program through
  `Checkpoint_families` by the registry's `rules`, as `gamepilot run` does. Plan checks are the
  games' own (`New_game_event.series_choices`, `Bank_home_game.check_plan`), out of the sequence
  layer's reach, so `Checkpoint_families.t` gains `check_series` (a plan folder and args in, the
  plans and options checked, nothing pressed), run for every step before the first press.
- **`gamepilot run`** takes a sequence file: `Run_args` gets `Sequence of string` for a path ending
  in `.sequence.json` (today any path with a `/` is a plan folder), and `--resume SEQ_ID`.

## Failure

- **`on_failure: "stop"`** (the default): the first step that fails ends the sequence, failed. The
  console is left as the step left it, for a look; `always` steps do not run.
- **`on_failure: "next_iteration"`**, opt-in: the failed iteration's `always` steps run, then the
  next iteration starts. The sweep keeps `stop`: delete-save as an `always` step would delete a save
  whose gifts a failed bank did not move.
- **No retries at the sequence level.** Each program already retries its checkpoints (its trials);
  a sequence that tried a step again would multiply them.
- **A step refused before any press** (the static check, a plan or option check, `run_series`'
  `Error`) is never retried, under either policy: it would be refused again.
- **Someone watches a stopped sequence.** A sequence runs unattended, but an agent (or the user)
  watches it and steps in when it stops on a failure: the sequence does not try to clean up after
  itself.
  - **Waking the watcher.** The sequence's process ends when it fails, so an agent that started it
    in the background is woken by its exit. For a sequence started elsewhere (`--detach`, the hub),
    `gamepilot sequence wait SEQ_ID` blocks until the sequence ends and prints its result: the
    failed step, its program and options, the step's failure (code and detail), its last frame's
    path and its run folder. An agent runs it in the background and is woken the same way.
  - **What the watcher finds.** The sequence's record says `failed` at step N with the resume
    point. The console is as the step left it (no close-game, no `always` steps), and the claim is
    released, so the watcher can look (`ctl` screenshot) and fix it by hand (`ctl` presses). To keep
    other programs off the console meanwhile, the watcher reserves it (`console reserve`, #437).
  - **Going on.** `--resume SEQ_ID` reruns the failed step as above. When the watcher finished the
    step by hand, `--resume SEQ_ID --after STEP` records that step as done by hand (in the
    sequence's record, so the history shows it) and starts at the next one. The watcher can also
    end the sequence: `gamepilot sequence abandon SEQ_ID`, recorded the same way.
- **Stop is not failure.** Today a stopped series ends as a failure at `stopped` / `stop`
  (`Switch_series`, `Series_daemons`) with exit code 1; the runner tells a stop by
  `Claim.stop_requested` on the claim it holds and ends the sequence "stopped".

## Resume

- **Explicit only**: `gamepilot run --resume SEQ_ID`, or the hub's **Resume**. A failed or stopped
  sequence never starts itself again.
- It starts at the **first step not passed**. A step recorded `running` (the process died) counts as
  failed.
- **AutoStory resumes `--from`** the checkpoint after its last passed one, read from the step's
  series record. Its new-game options are then dropped: AutoStory refuses `language`, `look` and
  `name` for a series with no 00.00-new-game, and `starter` for one that starts after
  01.04-starter-and-andi (`New_game_event`, `Starter_option`).
- **The other steps restart whole**, which each already allows: claim-gifts reads a gift an earlier
  run left in party slot 6 and a gift already received; a failed bank leaves HOME unsaved
  (`Stop_open`), so nothing was moved; `Switch.Delete_save.delete` counts
  "not in the list" as done (`Ok Not_in_list`, returning to HOME).

## The claim

- **One claim for the whole sequence.** `Console_hold.with_target` gets `?held:Claim.held`: given
  one, it takes nothing and releases nothing, installs no Ctrl-C handler of its own and announces
  nothing; it still wraps the body in `Live.with_run_stop`, so a stop ends the step. The held claim
  reaches `Switch_series.run_series` and FRLG's `run_command.ml` through `Checkpoint_families.t`'s
  `run_series`, which gains a `?held` argument (its args are strings today, which cannot carry it).
- **The holder is the sequence**: kind `Run`, ID the sequence ID (`Console_hold.run_id` of the
  sequence's `id`). So `gamepilot stop SEQ_ID`, the hub's Stop and the watch page's Stop end the
  current step at its next wait, and the sequence ends "stopped", exit code 130, its resume point
  saved. A step's own run ID is not the claim's and stops nothing.
- **Between steps** the claim is held with no daemon (`Claim.set_daemon held None`), as between a
  series' checkpoints. A stop asked then ends the sequence before the next step.
- Ctrl-C in the sequence's terminal is the sequence's handler: the first asks for the stop, the
  second ends the process.

## Records

- **Each step keeps its own run folders**, as a program run does, and its run.json and series record
  get `"sequence": {"id", "step", "of", "iteration"}`.
- **A series ID must not repeat** within one sequence. Today it is `<date>-<from>-<to>-<pid>`
  (`Series_watch`): claim-gifts' `01-claim-gifts` run in four iterations by one process would write
  one record four times. With a sequence, the series ID is `<sequence id>-<step>`.
- **The sequence's folder** is `$GAMEPILOT_RUNS/sequences/<seq-id>/` (beside `sessions/`, so the
  hub's scan of run folders does not take it for one) with `sequence.json`: the file as given, the
  options, the expanded steps, each step's state (`pending`, `running`, `passed`, `failed`,
  `skipped`, `stopped`) and series ID, and the result. It is rewritten whole at each change.
- **A `RESULTS.tsv` row** when the sequence ends: run = the sequence ID, checkpoint = its `id`,
  mode `sequence` (added to `Run_record.modes`), and the failed step as `at`.
- **`.watch/sequences/<id>.json`**, beside `.watch/series/`, for the hub and the watch page, while
  the runner lives and after.
- A sequence always runs with its watch page: series records are written only with one.

## The start and end checks

- **Static**, before the first press, for every expanded step: the program exists, runs on the
  backend, its options pass `Program_registry.check_options`, its plans pass its family's
  `check_series`, and each step's end state fits the next step's start, across iterations too.
- **Console states.** Registry entries declare `console_states`: what the program starts on and what
  it leaves, given its options and its first checkpoint.

  ```ocaml
  type console_state =
    | Switch_home  (** the Switch's HOME menu *)
    | Switch_home_no_save of string  (** HOME, and this game has no save *)
    | In_game  (** the program's game running, past its title *)
    | Any  (** anything the HOME button reaches *)
  ```

  `Any` starts after every state; `Switch_home_no_save g` fits a start on `Switch_home`. For the
  sweep, from the code's own start checks:

  | Step | Starts on | Leaves |
  |---|---|---|
  | `plza.autostory` from 00.00 | `Switch_home_no_save "plza"` | `In_game` |
  | `plza.autostory` from a later checkpoint | `In_game` | `In_game` |
  | `plza.claim-gifts` (its start reaches the main menu from the overworld) | `In_game` | `In_game` |
  | `pokemon_home.bank-plza` (HOME from anywhere; closes the game itself) | `Any` | `Switch_home` |
  | `switch.delete-save game=G` | `Any` | `Switch_home_no_save G` |

  The first step's start is not checked statically: nothing knows the console's screen before a
  daemon reads it.
- **Live**: each program's own start checks run as today (`Initial_screen.check_unless_chained`,
  the start checks of each game's checkpoints). A step never starts "already at its start": each
  starts cold.

## The watch page and the hub

- **The watch page** shows the step above the series it already shows: "Step 7 of 16:
  pokemon_home.bank-plza (fr), iteration 2 of 4". It reads that from the series record's `sequence`
  field, which the C++ watch hub serves as the runner wrote it (`watch_series.h`), so the daemon and
  its hub learn nothing of sequences.
- **The URL stays the same** for the whole sequence: every step's daemon takes the console's
  `watch_port` (`Console_config.effective_watch_port`), and the page reconnects between steps as it
  does between checkpoints.
- **The hub** (`gamepilot ui`) reads `.watch/sequences/`, folds each step's series under its
  sequence (as `run_history_series.ml` folds runs under their series), and offers **Stop** and, for
  a failed or stopped sequence, **Resume**. It launches one with `POST /api/sequences` (a sequence
  file and its options), beside `POST /api/runs`, detached as runs are.

## Order of PRs

1. This doc.
2. **`switch.delete-save`** as a program: a `switch` game and `switch_programs.ml` in the registry,
   a rules variant for it, one plan `01-delete-save`, option `game` (a key of the games'
   `delete_save_icons`). At first its code is in `src/games/pokemon/plza/programs/delete_save` on
   the PLZA engine, with PLZA's HOME tile (`Plza_readers.Switch_home_tile`; the registry's PLZA
   entry has no `switch` record, so `ctl delete-save` uses `$GAMEPILOT_LAB_GAME`'s tile). The Caution
   screen's reader takes the place of the person's look; "not in the list" is a pass, said in its
   doc comment. Guide page, a scripted test from `core/switch/test`'s delete-save fixtures, a
   wire-log replay (the PLZA families have no checkpoint replay yet: `replay_checkpoint` is an
   error, so that comes first), three console passes.
3. **Console states** in the registry, and the function that says whether one fits the next.
4. **The pure sequence library** and its lint layer; `Run_options.Some_of`.
5. **`Console_hold`'s `?held`**, through `Checkpoint_families.t.run_series`, and `check_series`.
6. **The runner**: `sequence_command.ml`, `gamepilot run FILE.sequence.json`, `--resume` (and
   `--after STEP`), `gamepilot sequence wait` and `abandon`, the records, the series ID per step.
7. **The watch page and the hub**: the step header, `.watch/sequences/`, Stop, Resume,
   `POST /api/sequences`.
8. **The PLZA sweep file** with the four languages that have gift images; then claim-gifts' option
   check of the images, the other six images, and Korean typing, each widening the file.
9. **A sequence replay in CI** (the sweep's wire logs, one iteration), then three console passes of
   the sweep.

Steps 5–7 wait for Console-Control's step 4 (sessions), which changes the same claim code, and for
the open PRs it rests on (#420 shutdown, #426 `--detach`, #434 the hub's claims).

## Open questions

1. **HOME's room**: a first step that reads HOME's boxes and refuses when the sweep would not fit,
   or bank-plza's own check before its first move.
2. **A sequence of sequences** (the sweep, then a Shield run on the other console): not in v1; a
   sequence drives one console.
