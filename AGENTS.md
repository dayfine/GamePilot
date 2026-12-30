# AGENTS.md

GamePilot automates games through three layers (design: `docs/design/Layered-Automation-Stack.md`):

- `daemon/` (C++): I/O (frame source, input sink, one clock) and probes (pixels -> numbers).
  Glue only: no thresholds, no state machines, no game names. Its own CMake build,
  `clang-format`, strict warnings.
- `src/` (OCaml 5.2+, dune): one dune project. Every library is `<name>/lib` with its tests in
  `<name>/test`.
  - `base/`: pure, game-agnostic code with no effects (`wire`: the protocol codec; `run_options`:
    a program's `--options`, declared on its registry entry).
  - `core/`: the effects programs use (`effects`) and their handlers (`session`, `live`, `replay`);
    `live_run`: a run's daemon, its watch page and hub, and one checkpoint run in its own daemon,
    shared by every game's series runner.
  - `engine/`: the game-agnostic program engine (`docs/design/Engine-Boundary.md`), one library
    per folder: `rules` (`GAME_RULES`, what a game family gives the engine), `postcondition`
    (promises, counts, money), `plan` (types), `plan_format` (how a plan file is read), `text`
    (plans, failures and log lines printed), `event_snapshot` (what a run keeps beside each
    event's save state), `run` (one checkpoint: handlers, trials, event progress), `series`
    (chains, order, rounds), `expand` (plan JSON rewrites), `watch` (a plan's run on the watch
    page), `flags` (`gamepilot run`'s flags, a game's own carried along) and `program_engine`
    (`Program_engine.Make`, the engine applied to a family's rules). It names no game, grid or
    Pokémon type.
  - `pokemon/`: code shared by Pokemon games: the navigation grid, a shop order cut to the
    money held (`shop_order`), and in `checkpoints/` the
    Pokémon rules (`rules`: grid poses, Pokémon actions, postconditions), their plan format
    (`plan_format`) and event snapshot (`event_snapshot`), the engine applied to them
    (`instance`: `Pokemon_engine`), the declared end of a checkpoint (`checkpoint_end`), who
    goes to the PC when a chain needs party room (`room_policy`), which bag item heals the
    battler out and when (`heal_policy`, its plan decoder `heal_decode`), console runs
    (`series`), place-route rewrites (`expand`) and the Pokémon flags of `gamepilot run` (`flags`).
  - `games/pokemon/<game>/` for a Pokémon game (FRLG, PLZA, BDSP), `games/<game>/` for any
    other: `readers/`, `actions/`, `maps/`, `checkpoints/`, `series/` (the game's checkpoint
    series runner, which `bin/checkpoint_families.ml` picks by the registry's `rules`), and
    `programs/<program>/` (FRLG groups most of its programs: `programs/<group>/<program>/`).
  - `program_registry/`: every program's descriptor (game, group, name, doc, checkpoints folder,
    backends), as PA/CC's program list. A new program registers there (`docs/guide/README.md`, "Adding a program").
  - `hub/`: the local `gamepilot ui` control hub (`Ui_api`, `Ui_page`, `Http_router`, `Run_manager`, `External_runs`), sitting above `program_registry` and `core`.
  - `bin/`: the `gamepilot` command.
- `protocol/`: golden JSON-RPC messages both sides must parse. The only thing they share.
  Formatted by `dev/lint/fmt_json.py` (one key per line, lists of scalars inline).

## Hard rules

- **Names say what a thing is or does.** No catch-all modules or folders (`helpers`, `utils`, `common`, `misc`):
  a function with no obvious home gets a module named for its job. The C++ folder names on the
  fork are a guide where they are informative.
- **What a deciding module reads and does in the game is its `game_steps`.** One record,
  `<Module>.game_steps`, verb-phrase fields; builders `<context>_game_steps` (or `<Module>_steps.make`),
  test fakes `fake_game_steps`. Never `rig`, `driver`, `handlers`, `ops` or `callbacks`; `deps` only
  for a struct that holds external resources or connections.
- **A comment states the contract, and changes only when the contract does.** An `.mli` or module
  doc, a plan's `notes` and `why`, a design doc's account of a module: what the thing does, takes,
  returns and guarantees, and why a non-obvious choice was made, in few words. How it does it and
  how we got there (runs, dates, consoles, PR numbers, "now", "no longer") stay out. A change to
  the implementation alone leaves them untouched. A PR body describes the change the same way, in
  a few sentences under fixed headers (`.agents/rules/review-rules.md`, R36; shape below).
- **OCaml passes `sh dev/lint/lint_ocaml.sh`** (`dev/lint/`, configured by `dev/lint/ocaml_lint.conf`): function
  length, nesting, magic numbers, file length, `.mli` for every `lib/` module, layer boundaries,
  no exceptions; complexity is advisory. Waive only in `dev/lint/ocaml_lint_exceptions.conf`,
  with a reason.
- **Errors are values.** Code under `src/` (tests aside) returns a `Result`: no `exception`,
  `raise`, `failwith`, `invalid_arg` or `try`/`match ... with exception` (`no_exceptions` in
  `dev/lint/`). The one kept exception is the effects boundary (`Effects.Rpc_error`,
  `Disconnected`, `Stop_requested`, `Replay.Divergence`), confined to `core/effects`, `session`,
  `live`, `replay` and the runner that catches them. Today's other uses are waived file by file in
  `dev/lint/ocaml_lint_exceptions.conf`; that list only shrinks.
- **No C in OCaml.** No `foreign_stubs`, `foreign_archives`, `extra_objects` or `ctypes` in any
  `dune` file (`dev/lint/lint_dune.sh`). Every opam dependency is listed in
  `dev/lint/opam-allowlist.txt`. The Windows CI build is the real gate.
- **Programs use only our effect set** (`submit`, `await`, `race`, `now`, `read`), never an I/O
  library directly. The real handler is stdlib only.
- **Swappable parts sit behind one boundary each**: I/O backend, probes, effect handler, RNG.
- **Port the C++ transparently.** A port of fork code keeps the C++ behaviour, steps, order and
  timings, and each module's doc comment names the C++ file(s) it comes from, so a reader can lay the
  two side by side. Improvements and reshaping come later, in their own PRs. Where we deliberately
  differ (a missing reader, a new strategy), say so in the doc comment.
- **Comments say what the code does and why.** Not when, where or on which console a fact was
  found, which checkpoint, PR or review asked for it, or the cases the code behind an interface
  handles today: those go in the commit, the PR, the plan's `notes` or a test (R32 in
  `.agents/rules/review-rules.md`; lint `comment_provenance`, its waivers only shrink).
- **Every checkpoint goes through the checkpoint runner** (`engine/run`) and its dev loop: run
  from the checkpoint's start state, verify its end state, retry, record. Programs run in order
  (01-celadon-setup → 08-activate-and-verify), each tested on mGBA before it runs on the Switch.
  A game with no emulator (PLZA, Sword/Shield, Octopath 0) is tested instead by its reader and
  game tests, a scripted run (including a lost walk) and a wire-log replay of a console run in CI,
  then three console passes in a row.
- **Re-examine the approach after 3 consecutive failed fix attempts on the same checkpoint.**
  Stop micro-tuning leg durations or thresholds one by one and step back to check: (1) whether the
  checkpoint is too long and should be split at a natural save boundary, and (2) whether a
  structural issue underneath (open-loop drift across battles, missing wall alignment, wrong
  detector or recovery handler) is causing the failures.
- **Pre-flight state check and late-tail probing.** Before run #1 of a checkpoint, verify party
  HP/healing, ride-unlock state, and Autosave OFF; validate new late-checkpoint mechanics from a
  temporary save/tail before running a 5+ minute end-to-end checkpoint.
- **Triage with `run_diag.py` first and keep images out of the coordinator.** Before pushing a
  plan-timing or threshold tweak or reading any `failure.png` or keyframe, run
  `python3 dev/lib/run_diag.py <run-dir>` and inspect `frames/index.jsonl`. Read only the 1–2
  frames immediately before the failing step, and delegate multi-frame or ROI image triage to a
  short-lived subagent so full-res images do not accumulate in the main coordinator's context.
- **Wait on process exit and CI, don't poll.** Launch long live runs as background commands with a
  15-minute notification timeout rather than `nohup` + short-interval cron polling. For CI, use a
  single `gh pr checks <N> --repo dayfine/GamePilot --watch` background command
  (`NotificationTimeoutSeconds: 600`) or let the PR subagent own waiting. Never call
  `manage_task status` in a loop unless a notification timeout actually fired or the user asks.
- **Batch checkpoint-discovery tweaks until 1× hardware pass.** While bringing up a checkpoint,
  keep reader/timeout tweaks on one working branch until the checkpoint passes once on hardware,
  then split into clean PRs (code + plan) rather than opening a separate 1-line PR for each
  mid-run threshold bump.
- **Avoid repeated `dune exec` noise and manual reload sleeps.** Build once
  (`dune build bin/main.exe`) and invoke `src/_build/default/bin/main.exe` directly for repeated
  `ctl`/`run` calls when no `.ml` files changed.
- **Delegate self-contained PRs to subagents; invoke `qc-structural` properly.** Keep the main
  coordinator session lean for diagnosis and hardware decisions; delegate self-contained
  edit → format → test → lint → PR loops to a fresh subagent. Always use
  `TypeName: "qc-structural"` (never `self`) for PR structural reviews, and only after CI is green.
- **Submodules are read-only.** `third_party/Arduino-Source` tracks the fork branch
  `gamepilot/base`, `third_party/Packages` tracks upstream, and `third_party/PokemonSimulation`
  tracks its `main`: never edit them here. Maps are read from PokemonSimulation
  (`data/games/<game>/maps`), never copied, except the floors the standard FRLG Centers share
  (`frlg/overworld/lib/pokemon_center_*.json`); a map change lands there first. A program's own
  checkpoint plans live with it (its folder's `plans/`) and are refined here.
- **`gamepilot/base` is the whole overlay**: fork `main` plus the fewest, smallest patches
  GamePilot needs (today one: `CoreLib` exports its usage requirements). A daily sync
  merges fork `main` into it; it is never merged back.
  A patch goes there as one commit with a message saying why GamePilot needs it, then the
  submodule is bumped here. Prefer a change in GamePilot over a patch.
- The daemon uses `CoreLib` only, through upstream's `SourceFiles.cmake` and `CoreLib.cmake`.
  Vision is OpenCV. Paths go through `Common/Cpp/Filesystem` (UTF-8 on Windows).
- Nothing here is published upstream. PRs: `--repo dayfine/GamePilot --base main --draft --label
  <scope>` (every PR targets main; `PR base` moves any other base back), one
  scope label (`game:<game>` or `core`), after `python3 -I dev/review/pr_labels.py --check-new <scope>`
  (at most five open PRs per game; `.agents/rules/operating-rules.md`). The body is one sentence on
  its own line, then `## Why`, `## How` and `## Tested`, a sentence or two each (R36); check it
  with `sh dev/review/pr_shape.sh origin/main HEAD <body file>` before `gh pr create`. CI runs both
  checks (`pr-labels`, `review-tools`). A brief for an agent that opens PRs says both. A draft is work in
  progress; a PR is marked ready once only a merge or the user's review is left (the gate below),
  and goes back to draft when a new commit makes its verdict stale.
- The FireRed ROM, its path and its hash never enter this repo or any log.
- The Switch (a Switch with a capture card and a controller board) is shared with other
  automation: only one program may drive the console at a time.
- Machine-specific paths come from environment variables (`GAMEPILOT_*`, see `docs/mgba.md`),
  never from a home path in code, docs or tests.

## PR gate loop

PRs follow the risk-based autosubmission policy in `.agents/rules/autosubmission-policy.md`
(Tiers 0–3). Each PR goes through, in order: **CI green → qc-structural at the tip (skipped for
Tier 0) → squash merge**. A Tier 3 PR — a design doc (`docs/design/`, unless only code
names were renamed in it), a PR reworked twice, a `gate/policy` change (`AGENTS.md`, `dev/review/`, `.agents/checks/`, `.github/workflows/`, or gate
rule files), or a PR labeled `review:user` — waits for the user's review instead; once the user
approves it (in chat or on GitHub), the main session adds the `user:approved` label and the gate
merges it like any other at an APPROVED verdict. A PR reworked twice whose body shows a console run of the
change (frames and a low-res clip) and that carries the `console:tested` label is not held: it
merges at an APPROVED verdict like a Tier 2 PR (user, 2026-12-20). A Tier 2 PR that changes structure merges on its
APPROVED verdict like any other (user, 2026-11-24); the main session holds one now and then for
the user to spot check.

- A PR is Tier 2 (changes structure) when it adds, deletes or renames a library module or a `dune`
  file under `src/`; changes the `.mli` of a library shared across games (`src/base`, `src/core`,
  `src/engine`, `src/pokemon`); changes a format (the plan, goal or places format, `protocol/`, a
  `*_decode.ml`); or exceeds Tier 1 size (`> 15` files or `> 400` changed lines). Rename-only PRs
  count. The gate marks these `merge (structural: <reason>)`, so they are easy to pick for a spot
  check.

- A review thread (a line comment) left unresolved holds the merge: the gate's next step is
  `answer comments (<n>)` until each is answered, fixed and resolved
  (`.agents/rules/operating-rules.md`).

- qc-structural (`.agents/agents/qc-structural.md`, rows in
  `.agents/rules/qc-structural-authority.md`) runs only on green CI. It posts its verdict as a
  COMMENT review: `Reviewed SHA: <sha>` on line 1, `## Verdict` then `APPROVED` or `NEEDS_REWORK`.
  Its FLAGs are questions for the user and do not block.
- A verdict holds for the SHA it names. A rework commit invalidates it: review the new tip.
- Merge one by one; don't let PRs pile up (user, 2026-11-29: "qc review each PR and try to merge
  them in one by one, don't hold a long pile of PRs"). As soon as a PR's CI is green, run
  qc-structural at its tip and merge it on APPROVED, whoever opened it. Don't leave it waiting
  for its author to get back to it. When several are ready, review and merge them in order,
  checking after each merge that the next one still merges cleanly.
- **An agent merges only with `sh dev/review/merge_pr.sh N --message "<body>"`**, never with
  `gh pr merge`, the merge API or the web page. It reads the gate at the PR's head and merges only
  on `merge`, `merge (tier 0: <reason>)`, or `merge (structural: <reason>)`, marking a draft ready
  itself; it passes that head's SHA to GitHub, so a push in between fails the merge, and it sets
  the squash title (`<PR title> (#N)`, or `--title`) and message. Anything else it refuses with the
  reason; `--dry-run` only reports. Don't mark a PR ready in order to merge it. The user's own
  merges on GitHub do not go through it and nothing blocks them: there is no required check or
  branch protection. `sh dev/review/ungated_merges.sh [COUNT]` lists the recent merges that had no
  APPROVED verdict at their head when they merged (on 2026-12-06, #801 and #807 merged that way
  seconds after being marked ready).
- **Tier 0 PRs skip qc-structural** (CI is still required):
  1. **Docs-only** (every file `.md` or under `docs/`, excluding `docs/design/` and `gate/policy`
     files). A PR of prose only (every file a `.md` added or changed in place, outside
     `docs/guide/`) needs only the `review-tools` check, and Harness Check when a file is under
     `.agents/`: no build reads such a file's text (user, 2026-11-25 and 2026-12-29). A guide page
     waits for the builds (`gamepilot guide --check`), and so does a deleted or renamed page (the
     registry's docs must exist).
  2. **`.ml` comment-only** (every file modified `.ml`, `<= 20` files, `<= 400` changed lines,
     verified identical outside comments by `dev/lint/lib/comment_only.ml` via
     `dev/review/annotate_comment_only.py`; OCaml attributes `[@...]` count as code).
  3. **Waiver-shrink-only** (modifies only `dev/lint/ocaml_lint_exceptions.conf`, `additions == 0`,
     `deletions > 0`).
- `sh dev/review/pr_gate_status.sh [PR...]` prints each open PR's CI, verdict (ok / rework /
  stale(<sha>) / none / skip) and next step (`merge`, `merge (tier 0: <reason>)`,
  `merge (structural: <reason>)`, or `user review (<reason>)`).
  `--sync-draft` also sets each PR's draft flag from its DRAFT column, so GitHub's ready PRs are
  the merge and review queue.
  `sh dev/review/format_only_changes.sh` lists files changed only in formatting; CI prints the same list as warnings.

When the user's review comment states a general rule (not only a fix for that PR), add it to
`.agents/rules/review-rules.md` in the same PR or in a follow-up right after, with the user's words
(in quotation marks only when verbatim, linked where they were written) and how to find it.
qc-structural checks new PRs against the catalog; the next rule audit
(`.agents/agents/rule-audit.md`, run as in `dev/review/rule_audit.md`) finds the older instances,
and periodic maintenance turns them into fix PRs.

## User guides

A new or changed program updates its guide. Every registered program has a player's page in
`docs/guide/<game>/<program>.md` (`docs/guide/README.md`): hand-written prose around blocks generated
from the registry and the plans. After changing a program's plans, its descriptor or its commands,
run `cd src && opam exec -- dune exec -- gamepilot guide --write` and reread the prose around the
blocks. CI runs `gamepilot guide --check`, which fails on a missing page, a stale block (any plan
change makes its checkpoints block stale), a skeleton's unfinished `TODO(guide)`, or a program
that declares options with no `options` block on its page.

## Agents

Harness from `dayfine/agent-harness` (`.agents/agents/`, `.agents/rules/`, `dev/lib/`, `.agents/checks/`).

Standing rules for console runs, catching, testing, merging and housekeeping: `.agents/rules/operating-rules.md`.
An agent starts a program run on a console only with `sh dev/scarce/console_run.sh --kind ... -- <gamepilot run arguments>`, which
asks the scarce-run gate first (`.agents/rules/scarce-runs.md`, set up in `dev/scarce-run.conf`); a hook refuses the raw command.
A run the human starts by hand is not gated (`SCARCE_RUN_HUMAN=1` in front of a command is the human's override), and neither is the emulator.
Checkpoint dev-loop guardrails and workflow: `.agents/rules/self-correcting-dev-loop.md` and `.agents/skills/checkpoint-dev-loop/SKILL.md`.
