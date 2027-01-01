---
trigger: model_decision
description: Read before writing or reviewing OCaml, C++, plans or docs for a PR: the user's review rules, one entry each.
harness: project
---

# Review rules — GamePilot

The general rules the user has stated in reviews, one entry each, so they can be checked on new
PRs (qc-structural reads this file) and audited across the tree now and then (the `rule-audit`
agent, `.agents/agents/rule-audit.md`; how to run it: `dev/review/rule_audit.md`).

Each entry: the rule in one sentence; why, with the date and where it was said; a bad and a good
example; and how to find it. Text in quotation marks is the user's own words, linked where they
were written; words said in a working session, with no page to link, say so instead of a link. A
call the user made without words worth quoting is paraphrased, without quotation marks, and links
a PR only where it was applied. "How to find it" is a lint or check name when
one exists; else a recipe an auditor runs from the repo root (its hits are candidates, to be
confirmed by reading); else "judgment" with what to read.

A new rule is added here when the user's review comment states a general rule (AGENTS.md, "PR
gate loop"). Ids are never reused; a retired rule keeps its id with "Retired:" and why.

The hard rules in `AGENTS.md` that a lint already enforces (function and file length, nesting,
magic numbers, `.mli` coverage, layers, `never_links`, no exceptions, no C in OCaml, the opam
allowlist) are not repeated here. Those no lint checks yet are linked in the last section.

## From the review of #109 (FRLG ACE setup, 2026-11-25)

### R1 A doc says what a thing does, never a list of what plugs in

A doc comment does not enumerate the other modules or entries that register with the thing (a list
that must grow with every addition); it says what the thing does.

- Why: "noisy change -- we should just drop the listing" (user, 2026-11-25, on
  `game_actions.mli`: https://github.com/dayfine/GamePilot/pull/109#discussion_r4697763368).
- Bad: `(** One handler per {!Action_requests.names}; then mg-06's ({!Mail_glitch_use.handlers})
  and the Rare Candy ones ({!Candy_actions.handlers}). *)`
- Good: `(** Every FireRed game action a plan can name, by its name. *)`
- Find: lint `doc_listing` (`dev/lint/ocaml_lint.conf`, `doc_listing handlers`): an `.mli` doc
  comment that cross-references one registration value in two or more modules. Lists in prose
  ("the Mail Glitch, Rare Candy and ACE actions") or of other value names: judgment, reading the
  doc comments of modules that gather others (`grep -rln --include='*.mli' -E '\{![A-Z]' src`
  and the `.mli`s of registries, action tables and `*_actions` modules).

### R2 Generated guide needs leave out zero or empty requirements

A need any save meets (0 free party slots, an item or money at least 0, an empty list) is no need,
and the generated guide blocks do not print it.

- Why: "if it's 0 then it's not a requirement and we should not mention it" (user, 2026-11-25:
  https://github.com/dayfine/GamePilot/pull/109#discussion_r4697777309).
- Bad: `- 0 free party slots` in a guide's `needs` block.
- Good: the line left out; `- 2 free party slots (joining: ...)` when slots are needed.
- Find: the generator (`src/games/pokemon/frlg/series/lib/guide_tables.ml`,
  `Frlg_checkpoints.Plan_needs.asks_something`)
  leaves them out and CI's `gamepilot guide --check` fails on a stale block. A new kind of need
  must say in `asks_something` when it asks nothing. Recipe for leftovers:
  `grep -rnE '^- 0 |x0\b|¥0\b|at least 0' docs/guide`.

### R3 A plan states needs as capabilities or roles, not incidental species

What a plan needs of the save is said as the capability it uses ("a member that knows Fly", "a free
party slot", "a member with no mail record"), never as the species that happened to provide it in
the run the plan was written from. A species is named only when the story needs that species.

- Why: "do we simply need *a* flying user? at which spot? is the species required to be exact?"
  and "do we just need a mail user?" (user, 2026-11-25:
  https://github.com/dayfine/GamePilot/pull/109#discussion_r4697782820,
  https://github.com/dayfine/GamePilot/pull/109#discussion_r4697784353).
- Bad: `pidgey in the party (fly)`; `party includes ... mr-mime in slot 3` when any member with no
  mail would do.
- Good: `a member knows Fly (fly)`; `a member holding no mail`.
- Find: recipe, then judgment on each hit (is the species part of the story, a trade's offer, or
  only the member the action used?):
  `find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE '"species"|"party_includes"|"party"' {} +`
  and `grep -rnE 'in the party \(|party includes' docs/guide`.

### R4 A program's first checkpoint starts anywhere sensible

The first checkpoint of a program accepts any start the story allows (anywhere outdoors where Fly
works, say), not the tile the author stood on, unless the story truly needs that spot; it walks or
flies from wherever the player is.

- Why: "location shouldn't matter as we can fly?" and "start can really be `any` or `outdoor`?"
  (user, 2026-11-25: https://github.com/dayfine/GamePilot/pull/109#discussion_r4697786807,
  https://github.com/dayfine/GamePilot/pull/109#discussion_r4697866247).
- Bad: a program whose first plan starts at `CeladonCity_DepartmentStore_1F (6, 2)` and then flies
  away.
- Good: the first checkpoint starts outdoors anywhere Fly works and flies to where it needs to be.
- Find: recipe, then judgment (does the first event need the spot, or does it leave it?):

  ```sh
  find src/games -path '*/programs/*/plans/*.plan.json' | sort | python3 -c '
  import json, os, sys
  seen = set()
  for f in map(str.strip, sys.stdin):
      d = os.path.dirname(f)
      if d in seen: continue
      seen.add(d)
      s = json.load(open(f))["checkpoint"].get("start") or {}
      print(f, s.get("map"), s.get("tiles"))'
  ```

  The fix may need the plan format to say "outdoors" or "any": that format change is structural
  and goes first, in its own PR.

### R5 Each event is skipped when the game already holds its result

An event whose result the game can already hold (a member caught or traded, an item bought or
picked up, a mail written) carries a `skip_if` on that game state, so a rerun or a different save
does not do it twice. No plan assumes its save came from one particular earlier run, unless it says
so as a checked precondition.

- Why: "what if we already have Magikarp?" and "huge assumptoin [sic] which might be wrong",
  "this assumes it's' [sic] chained from the particular mail glitch setup we used?" (user,
  2026-11-25: https://github.com/dayfine/GamePilot/pull/109#discussion_r4697876656,
  https://github.com/dayfine/GamePilot/pull/109#discussion_r4697884303). Earlier, the user's call
  on the Sevii start (2026-11-24, in a working session), paraphrased: a program checks its
  preconditions instead of needing a special save.
- Bad: a `catch` event for Magikarp with no `skip_if`; a plan's notes saying "the party from mg-08"
  with no precondition checking it.
- Good: `"skip_if": ["magikarp_in_party"]` on the catch; `metadata.preconditions` (or a
  postcondition of the checkpoint before) stating the party it needs.
- Find: recipe, then judgment on each event (can the game already hold its result?):

  ```sh
  find src/games -path '*/programs/*/plans/*.plan.json' | sort | python3 -c '
  import json, sys
  for f in map(str.strip, sys.stdin):
      for e in json.load(open(f))["checkpoint"]["events"]:
          if e.get("kind") in ("game_action", "talk", "pickup") and "skip_if" not in e:
              print(f, e["id"], e.get("action", e.get("kind")))'
  find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE \
    'from (mg|tt|su|sb)-[0-9]+|chained|as left by|the save from' {} +
  ```

### R6 One doc page per program: its guide

A program has one page, `docs/guide/<game>/<program>.md`; the developer's reasoning goes in its "How it
works" section. There is no separate `docs/programs/<program>.md` page.

- Why: "huh ok, so we have docs/guide/frlg.ace_setup.md and we have this?" (user, 2026-11-25:
  https://github.com/dayfine/GamePilot/pull/109#discussion_r4697827206).
- Bad: `docs/programs/frlg-supplies.md` beside `docs/guide/frlg/supplies.md`.
- Good: `docs/guide/frlg/supplies.md` with a "How it works" section; the descriptor's `doc` points
  at it.
- Find: recipe (every hit is a finding; the folder is gone, and adding a program is in
  `docs/guide/README.md`): `ls docs/programs/` and
  `grep -rn 'doc = "docs/programs/' src/program_registry/lib`.

## From the user's earlier structural calls

### R7 Names say what a thing is or does

A name explains itself without the PR for context: no private jargon, no format where the job
belongs, no "story" on what is not story-specific, and a conversion's name says its direction.
(`AGENTS.md`, hard rule "Names say what a thing is or does", is the base rule; this adds the
cases the user called out.)

- Why: "what is a `rig`? can it be an easier-to-understand naming?" and "what's only does here?"
  (user, 2026-11-24: https://github.com/dayfine/GamePilot/pull/30#discussion_r4688349381,
  https://github.com/dayfine/GamePilot/pull/30#discussion_r4688361342); "what does _look really
  mean?" and "what does no_end really mean?" (user, 2026-11-25:
  https://github.com/dayfine/GamePilot/pull/89#discussion_r4693210307,
  https://github.com/dayfine/GamePilot/pull/89#discussion_r4693212720); "let's really take a moment
  and scrutinize the names" (user, 2026-11-25, in a working session; the renames applied in #89);
  "_text really stands out as not obvious" (user, 2026-11-25, in a working session; applied in
  #97). The user's calls in working sessions, paraphrased: drop `story` from GamePilot names, since
  goal programs like the Mail Glitch are generic (2026-11-24); a `*_json` name is too vague, it says
  the format, not the job (2026-11-25, applied in #97); a conversion's name says its direction
  (2026-11-25, applied in #77).
- Bad: `Walk_look`, `no_end`, `story_runner` for a goal program's runner, `plan_json`, `convert`.
- Good: `Walk_screen`, `Last_leg_end`, `checkpoint_runner`, `plan_format`, `of_plan`/`to_text`.
- Find: judgment on new and renamed modules; recipe for the known offenders:
  `grep -rnE --include='*.ml*' '\b[a-z_]*(_look|_only|_json|story)[a-z_]*\b' src | grep -v '/test/'`
  (story is fine where the thing is story-specific, e.g. `sevii_story`).

### R8 The record of game reads and actions is `game_steps`

`AGENTS.md`, hard rule "What a deciding module reads and does in the game is its `game_steps`".

- Why: "what is a `rig`? can it be an easier-to-understand naming?" (user, 2026-11-24:
  https://github.com/dayfine/GamePilot/pull/30#discussion_r4688349381). The user's call on the
  naming convention (2026-11-24, in a working session), paraphrased: one name anyone can grep for,
  and not `handler`, which clashes with effect handlers.
- Bad: `type candy_rig = { read_party : ...; press : ... }`.
- Good: `type game_steps = { read_party : ...; press : ... }`, built by `candy_game_steps`, faked
  by `fake_game_steps`.
- Find: recipe, then judgment (is the hit a record of game steps?):
  `grep -rnE --include='*.ml*' --exclude-dir=_build '\b(rig|driver|ops|callbacks)\b|type [a-z_]*(deps|handlers) = \{' src`
  and `lib/` records with step fields (`press`, `submit`, `read_*`) not named `game_steps`:

  ```sh
  find src -path '*/lib/*.ml*' -not -path '*/_build/*' | sort | python3 -c '
  import re, sys
  for f in map(str.strip, sys.stdin):
      text = open(f).read()
      for m in re.finditer(r"type\s+([a-z_][a-z0-9_]*)\s*=\s*\{([^}]*)\}", text):
          if m.group(1) != "game_steps" and re.search(r"\b(press|submit|read_[a-z0-9_]*)\s*:", m.group(2)):
              line = text.count("\n", 0, m.start()) + 1
              print(f"{f}:{line}: type {m.group(1)}")'
  ```

### R9 A port's doc comment names the source files, not their functions or constants

A ported module's doc comment names the C++ (or pret) file(s) it comes from, so the two can be laid
side by side, and says where it differs; it does not name the fork's C++ functions, classes or
constants. pret is the exception: its files are long, so a doc comment may name the pret function,
table or constant it follows (`naming_screen.c`'s `sKeyboardChars`), with the file. The BDSPLab lab
scripts (`plza_claim_and_bank.sh`, `delete_save.sh`) are never referred to at all: no file, no
function, no stage. The lab is retired; the doc comment says what the code does.

- Why: "let's not refer to the old C++ symbols" (user, 2026-11-25:
  https://github.com/dayfine/GamePilot/pull/89#discussion_r4693220866). The base rule is `AGENTS.md`, "Port the C++
  transparently".
- Bad: `as upstream's [use_rare_candy()] watches for it: ... its PartyLevelUpWatcher`.
- Good: `as upstream's PokemonFRLG_RngNavigation.cpp does after a Rare Candy: the stats window ...`.
- Good (pret): `the key grids of pret's naming_screen.c (sKeyboardChars)`; pret symbols allowed
  (user, 2026-11-25, on #208's qc FLAG).
- Why (lab scripts): "just eliminiate reference" (user, 2026-11-25, in session), on doc comments
  that cite a lab script's file and functions as the route's source.
- Bad (lab scripts): `The route is [type_code_cmds] in [plza_claim_and_bank.sh] from the BDSPLab
  lab tools`.
- Good (lab scripts): `Typing a code: the keyboard's layout, the key-to-key moves round the
  disabled keys, and the presses (D-pad 80 ms, released 140; A 80 ms, released 180)`.
- Find: recipe over every `.mli` mentioning the fork, upstream or C++ (including extensionless and
  `.{h,cpp}` source names), then judgment:

  ```sh
  grep -rlE --include='*.mli' --exclude-dir=_build 'fork|upstream|C\+\+|\.(cpp|h|c|\{h,cpp\})\b' src | xargs grep -nE \
    '[A-Za-z_]+\(\)|\b[A-Z][a-z]+([A-Z][a-z]+)+(Watcher|Detector|Reader)\b'
  ```

  and for the lab scripts, where every hit is one (our own `dev/` and `run/` scripts may be named):
  `grep -rnE --include='*.ml*' --exclude-dir=_build 'plza_claim_and_bank|delete_save\.sh\b|BDSPLab|lab (script|tool)' src`.

### R10 One decision lives in one module; contexts supply only what they read

A decision taken in several contexts (level-up: learn, forget, evolve) lives in one shared module,
with its checks; each context supplies only its readers and inputs, never its own copy of the
decision.

- Why: the user's calls while reviewing the Rare Candy work (2026-11-24, in a working session),
  paraphrased: the Rare Candy and post-battle level-ups share one level-up module, and its shared
  checks (the evolution YES/NO) live there by default, each context supplying only its readers.
  Applied in #30 (`Level_up`).
- Bad: the battle and the Rare Candy actions each answering the evolution YES/NO box.
- Good: `Level_up` decides; `candy_game_steps` and the battle's steps supply the screens.
- Find: judgment. Read modules that answer the same prompt or screen
  (`grep -rnE --include='*.ml' 'yes_no|evolution|forget|learn_move' src/games | cut -d: -f1 | sort | uniq -c`)
  and the S7 FLAGs of past qc-structural reviews.

### R11 Every type and val in an interface is documented for a newcomer

Every `type`, constructor and `val` in a `lib/` `.mli` has a doc comment a newcomer understands,
and text read from the game screen names its language risk. (qc-structural row S5.)

- Why: "again, what's right and why doesn't have a comment for itself?" and "risk of the dialogue
  is of various length in different languages? let's document clearly" (user, 2026-11-24:
  https://github.com/dayfine/GamePilot/pull/30#discussion_r4688400289,
  https://github.com/dayfine/GamePilot/pull/30#discussion_r4688370726). Supporting every language
  is a standing goal.
- Bad: `type verdict = As_asked | Wrong of string | Unread of string` with no doc line.
- Good: `(** What the box screen says about the checked slot. *)` above it.
- Find: lint `interface_docs` (`dev/lint/ocaml_lint.conf`, `interface_docs src`): every `type`,
  `val`, variant constructor and `exception` in a `lib/` `.mli` needs a doc comment the compiler
  attaches to it (right before or after, no blank line between); a constructor may instead be
  named in its type's doc (a re-exported variant's are documented where defined), and a record documented only through its fields is a finding. Files
  with gaps on the day it landed are waived file by file in `dev/lint/ocaml_lint_exceptions.conf`
  (a list that only shrinks), so in a waived file, new items are judgment: run the check with the
  file's line removed. Whether a doc says what a thing means, and the language risk of screen
  text, are judgment:

  ```sh
  find src/games -path '*/lib/*.ml' \( -path '*/readers/*' -o -path '*/text/*' \
    -o -path '*/actions/*' -o -path '*/battle/*' \) | \
    xargs grep -lE '"[A-Z][a-z]+ [a-z]+.*[?!.]"' | xargs grep -L -iE 'language|english'
  ```

### R12 Tests check one fact per expectation and say what their fakes are

A test's expectation is one fact; a long expected string that packs several (a whole trace, a
multi-line log) is split. Each test file says what its fakes stand in for. (qc-structural row S6.)

- Why: "what is this? it's a really long string" (user, 2026-11-24:
  https://github.com/dayfine/GamePilot/pull/30#discussion_r4688422803), answered by splitting the
  case into one expectation per member.
- Bad: `check "trace" (String.concat "\n" trace) "press A\nread menu\npress down\n..."`.
- Good: one case per press and per reading.
- Find: recipe, then judgment:
  `find src -path '*/test/*.ml' -not -path '*/_build/*' -exec grep -HnE '\\n[^"]*\\n[^"]*\\n' {} + | grep -vE 'failwith|Printf'`
  and test files without a top comment (`for f in $(find src -path '*/test/*.ml' -not -path '*/_build/*'); do head -1 "$f" | grep -q '^(\*' || echo "$f"; done`).

### R13 Repeated plan steps become named places; a place has one spelling

Steps repeated across plans ("walk to the lift, ride to 4F, walk to the clerk") are a named place
and a `go_to`, not copies; places and towns are typed keys in the places table, never names built
from strings.

- Why: "how do we dedup'd the go-to-XF of department store?" and "code abstraction? data
  composition?" (user, 2026-11-24: https://github.com/dayfine/GamePilot/pull/25#discussion_r4688693488).
  The user's call on the town key (2026-11-24, in a working session), paraphrased: one spelling per
  town and no place names built from strings, typed keys over naming conventions; applied in #40.
- Bad: the same three events in `su-01` and `tt-01`; `town ^ "_nurse"`.
- Good: `{"kind": "route", "args": {"place": "celadon_dept_4f_clerk"}}`; `towns.celadon.nurse`.
- Find: recipe for runs of three identical events in two plans, and string-built place names:

  ```sh
  find src/games -path '*/programs/*/plans/*.plan.json' | sort | python3 -c '
  import json, sys, collections
  seen = collections.defaultdict(set)
  for f in map(str.strip, sys.stdin):
      ev = [json.dumps({k: v for k, v in e.items() if k not in ("id", "why")}, sort_keys=True)
            for e in json.load(open(f))["checkpoint"]["events"]]
      for i in range(len(ev) - 2): seen["|".join(ev[i:i + 3])].add(f)
  for k, fs in seen.items():
      if len(fs) > 1: print(sorted(fs), k[:160])'
  grep -rnE --include='*.ml' '\^ "_|"_" \^|\^ "(nurse|mart|center|fly)' src
  ```

### R14 Programs are configurable, validate their input and check preconditions first

What a player would choose (a shopping list, a count, a target level) is a program option, not a
literal; the input is validated (no Master Ball on a shopping list); and the pre-flight refuses
before the first event, naming the missing fact and the checkpoint that provides it.

- Why: "should it be configurable?", "prerequisite is flying and money (do we check from trainer
  card)?" and "it should now [sic] how to go to different locations or reject invalid items (e.g.
  master balls)?" (user, 2026-11-24: https://github.com/dayfine/GamePilot/pull/25#discussion_r4688670416);
  "decisions must be predefined" (user, 2026-11-24, in a working session on level-ups). The user's
  call on unmet needs (2026-11-24, in a working session), paraphrased: refuse before the first
  event, naming the missing fact and the checkpoint that provides it.
- Bad: a plan buying a hard-coded 30 Ultra Balls; a run that fails at event 12 because money ran
  out.
- Good: `--count 30` with a default, validated; the pre-flight's `money at least ¥36000` row.
- Find: judgment. Read each program's plans for counts, targets and lists a player would set
  (`find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE '"(quantity|count|target_level|level)": *[0-9]{2,}' {} +`)
  and each guide's "Before you start" block for a need the pre-flight does not check.

### R15 Supplies are stocked beyond the immediate need

A program that stocks or duplicates an item makes more than the next step uses, so later steps
never run short.

- Why: the user's call on team training's tt-01 (2026-11-24, in a working session), paraphrased:
  duplicate more than the immediate need, so later steps never run short.
- Bad: duplicating exactly the 8 Retro Mail the next checkpoint gives away.
- Good: duplicating to 99 and leaving the rest in the bag.
- Find: judgment. Compare each stocking checkpoint's `gained` postcondition with what later
  checkpoints spend: `find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE '"(gained|spent|quantity)"' {} +`.

### R16 Nothing is shared before a second user exists

Code moves to a shared layer (`src/pokemon`, `src/engine`, a cross-game folder) when a second game
or program uses it, not before; until then it lives with its one user.

- Why: on where the RNG goes: "each game's mechanism is different ... then we need to invent some
  gen directory" (user, 2026-11-24, in a working session; applied in #24). The call, paraphrased:
  keep it in `games/pokemon/frlg/rng`, and share nothing before a second user exists.
- Bad: `src/pokemon/rng/` holding FireRed's seeding with FireRed its only caller.
- Good: `src/games/pokemon/frlg/rng/`, moved when a second Gen 3 game needs it.
- Find: recipe, then judgment: for each library under `src/pokemon` and `src/engine`, the
  top folders whose `dune` files link it (one game, or only its own layer, is a candidate; a
  library a shared one links is used through it, so follow the chain):

  ```sh
  for d in $(find src/pokemon src/engine -name dune -path '*/lib/*' -not -path '*/_build/*'); do
    n=$(sed -n 's/.*(name \([a-z_]*\)).*/\1/p' "$d" | head -1)
    echo "$n: $(grep -rlw "$n" --include=dune src | grep -v _build | grep -v "^$d$" |
      cut -d/ -f2-3 | sort -u | tr '\n' ' ')"
  done
  ```

### R17 One kind of command with optional fields, not a second kind

When a command or case needs an extra, optional part, the existing case gets an optional field;
no parallel `X_with_y` case.

- Why: "we don't need a second kind of press" (user, 2026-11-25, in a working session; applied in
  #59): one wire command, one OCaml case.
- Bad: `Press of press | Press_with_sticks of press * sticks`.
- Good: `Press of { ...; left_stick : stick option; right_stick : stick option }`, built by
  `Wire.press ?left_stick`.
- Find: recipe, then judgment: `grep -rnE --include='*.ml*' '\| *[A-Z][a-z_]*_with_[a-z_]+' src`.

### R18 A value fixed for a run is an input, not a query

What does not change during a run (the backend's picture, the game size) is passed to the program
once, as an argument, not read through an effect or a new query.

- Why: the user's call (2026-11-25, in a working session), paraphrased: a value fixed for a run is
  an input, not a query. Applied in #86 (`run_with_backend ~picture`).
- Bad: a `read Picture` effect the program calls before each walk.
- Good: `run_with_backend ~picture` handing it to the program at start.
- Find: judgment. Read new effects and probe kinds, and readers called with the same arguments on
  every step (`grep -rnE --include='*.ml' 'Effects\.read .*(viewport|picture|game_size|backend)' src`).

### R19 A result with several meanings is a variant, not an option or a bool

A function whose answer has more than two meanings returns a variant naming each (`verdict`),
not `result option` or a pair of bools.

- Why: the rename list the user approved (2026-11-25, in a working session) gave `Last_leg_end` a
  verdict type instead of a result option; applied in #89.
- Bad: `val last_leg_end : ... -> (pose, string) result option`.
- Good: `type verdict = Arrived of pose | Off_route of string | Not_yet`.
- Find: recipe, then judgment: `grep -rnE --include='*.mli' 'result option|bool \* bool|option option' src`.

### R20 Pure rules are kept apart from I/O conversions

A game's rules, plan types, runner and checks link no JSON or text library; formats live in their
own codec, text and saved-state modules, converted at the edge.

- Why: "my main concern is layering -- there is lots of I/O conversions here which I'd prefer to
  isolate" (user, 2026-11-25, in a working session; applied in #77).
- Bad: `Pokemon_rules` calling `Yojson.Safe.to_string` in a failure message.
- Good: failures carry values, rendered to text by the text module.
- Find: lint `never_links` covers the libraries listed in `dev/lint/ocaml_lint.conf`. For new
  rules libraries not yet listed: judgment, reading `dune` files under `src/*/checkpoints/` and
  `src/games/*/checkpoints/` for `yojson`, `json_field` or `*_text`.

### R21 Proof fixtures go once the run they proved passed

Fixtures kept only to prove a change on mGBA or the console (before/after captures, one-off logs)
are deleted once that run passed; the unit tests that pin the behaviour stay.

- Why: the user's call on the `before/` fixtures (2026-11-24, in a working session), paraphrased:
  delete them now that mGBA passed and keep the expansion unit tests, since proof fixtures go stale.
  Applied in #39 and #40.
- Bad: a `before/` folder of expanded plans beside the expansion tests.
- Good: the expansion tests alone.
- Find: recipe, then judgment (is any test or doc reading it?):
  `find src docs -type d \( -name before -o -name after -o -name proof \)` and unreferenced
  fixtures checked against every tracked non-image file (`daemon/` included):

  ```sh
  for f in $(git ls-files src | grep -E '\.(png|jsonl\.gz|log)$'); do
    git grep -qF "$(basename "$f")" -- ':!*.png' ':!*.jsonl.gz' ':!*.log' || echo "$f"
  done
  ```

### R22 Plan files have short descriptive names

A plan file is its order number and one to five words saying what it does, with species names,
not nicknames: `03-trade-mr-mime.plan.json`, not `mg-03.plan.json`. Where the game numbers its own
steps (PLZA's story rows), the order number is `NN.NN`, the mission and the checkpoint's place in
it, with no letter: `03.03-battle-taunie.plan.json`; otherwise it is `NN`. The id is the file name
without `.plan.json`.

- Why: the user's calls on plan file names (2026-11-24, in a working session), paraphrased: short
  descriptive names, one or two words ideally and at most five, using species, not nicknames;
  applied in #43. On 2026-12-11 the user dropped the last exceptions, `su-01` and `tt-01`:
  "console run su-01 etc is a bad name". On PLZA
  (2026-11-25): the story's mission number in front; then the fork's split letters dropped and the
  checkpoints renumbered `NN.NN` in run order, the fork's file name kept in each plan's `source`
  as the trail back to it.
- Bad: `mg-03.plan.json`, `03-trade-mimien.plan.json`, `03.02b.plan.json`,
  `03.02b-battle-taunie.plan.json`.
- Good: `03-trade-mr-mime.plan.json`, `03.10-fourth-species.plan.json`.
- Find: recipe:
  `find src/games -path '*/programs/*/plans/*.plan.json' | grep -vE '/[0-9]{2}(\.[0-9]{2})?-[a-z0-9]+(-[a-z0-9]+){0,4}\.plan\.json$'`.

### R23 No runtime dependency on Packages; per-language assets are committed

Code reads game text and assets from files committed in this repo, one per language, never from
`third_party/Packages` at run time; every language is kept even when only English is tested.

- Why: the user's call on move names (2026-11-24, in a working session), paraphrased: no runtime
  dependency on Packages, per-language assets committed and every language kept, for CI and
  portability; languages matter even when untested.
- Bad: a reader opening `third_party/Packages/.../MoveNames.json` at start.
- Good: `src/games/pokemon/frlg/text/assets/move_names.<lang>.json` committed, loaded per language.
- Find: recipe: `grep -rn 'Packages' --include='*.ml' --include=dune src | grep -v '/test/'`.

## From the review of #146 (review rules catalog, 2026-11-25)

### R24 A precondition names the game's own gate, not a proxy

A checkpoint's preconditions (declared in `metadata.preconditions` or derived from its events) name
what the game itself checks: a specific badge, a story flag, a key item. Never a proxy that
happened to hold on the save the plan was written from: a badge count, the Hall of Fame, a species.
Find the gate in pret pokefirered (the script or the C that checks it) and cite it.

- Why: the user's call while reviewing the rules catalog (2026-11-25, in a working session),
  paraphrased: what Sevii part 1 really needs is the Fire-type badge, and what lets us fly is a
  specific badge; those are the more specific and likely the correct checks for some checkpoints.
- Bad: Sevii 01 with `"preconditions": {"badges": 8, "hall_of_fame": true}`; a `fly` event that
  needs only `pidgey in the party (fly)`.
- Good: `"preconditions": {"badges": ["volcano"]}` (Blaine's win sets `FLAG_BADGE07_GET` and
  starts Bill's scene: `data/maps/CinnabarIsland_Gym/scripts.inc`); a `fly` event needing
  `the thunder badge (fly)` beside its member (`src/party_menu.c`: an HM outside battle needs
  `FLAG_BADGE01_GET` + its field move: Flash Boulder, Cut Cascade, Fly Thunder, Strength Rainbow,
  Surf Soul, Rock Smash Marsh, Waterfall Volcano; `Frlg_checkpoints.Plan_needs` derives it).
- Find: recipe, then judgment on each hit (is the count or the Hall of Fame what the game checks?):
  `find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE '"(badges|hall_of_fame)": *(true|[0-9])' {} +`;
  for field moves,
  `find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE '"action": "(fly|surf|strength|rock_smash|waterfall|cut_tree|flash)"' {} +`
  checked against `field_move_badges` in `src/games/pokemon/frlg/actions/lib/action_args.ml`, and
  `grep -rnE 'in the party \((fly|surf|strength|cut)' docs/guide` for an HM need by species (R3).

## From the review of #198 (PLZA Main Mission 01.02–01.03, 2026-11-25)

### R25 A program's description and guide intro say what it does, never how far it gets today

A program's `description` in `src/program_registry`, and the hand-written intro of its guide
(`docs/guide/<game>/<program>.md`, the prose before the generated blocks), say what the program does, not
which checkpoints, missions or steps it covers so far: coverage changes with every plan PR and is
shown by the plans and the guide's generated checkpoints table.

- Why: "this doesn't need to change every single timme / This is leaking details" (user,
  2026-11-25, on `program_registry.ml`:
  https://github.com/dayfine/GamePilot/pull/198#discussion_r4702448448).
- Why (guide intro): the user widened it to the guide's intro (user, 2026-11-25, in session): the
  intro says what the program does; the generated checkpoints table carries coverage.
- Bad: `"Plays the story; for now from the new game's Confirm Choices through Main Mission 01
  (checkpoints 01.00b to 01.03)."`
- Good: `"Plays the story from a new game, checkpoint by checkpoint."`
- Bad (guide intro): `So far it plays Main Missions 01 to 03 (checkpoints 01.00a to 03.11).`
- Find: recipe, then judgment on each hit:
  `grep -nA2 'description =' src/program_registry/lib/*.ml | grep -nE 'for now|so far|[0-9]{2}\.[0-9]{2}'`;
  for guide intros, the lines before each page's first generated block:
  `for f in docs/guide/*/*.md; do awk '/<!-- generated:/{exit} {print FILENAME": "$0}' "$f"; done | grep -nE 'for now|so far|today|currently|up to|through|[0-9]{2}\.[0-9]{2}'`;
  and `git log -p -- src/program_registry/lib docs/guide` for a description or
  intro edited alongside a plan change.

## From the session of 2026-11-25 (PLZA new game choices)

### R26 Personal per-run choices are given with `--options`, never kept in the repo

A choice that is the player's own for one run (the player's name, and the like) is never written
into a plan, a test fixture or a doc as the value to use: it is given on the command line with
`--options KEY=VALUE`. The plan keeps the fork's default (PLZA's name "Kosmos"), so a run with no
option plays as the fork does.

- Why: "that should not be in the repo, but a local CLI flag (into --options)" (user, 2026-11-25,
  in session).
- Bad: a plan's name entry changed to the user's own name, committed; or edited locally for one run.
- Good: the plan's `"name": "Kosmos"`, and `gamepilot checkpoints ... --options name=<name>` for
  a run that wants another.
- Find: judgment; read new-game choice args in plans (name, look, language) and check each is the
  fork's default with a registry option to change it:
  `find src/games -path '*/programs/*/plans/*.plan.json' -exec grep -HnE '"(name|player_name|look|language)": *"' {} +`.

## From the session of 2026-11-26 (BDSP readers)

### R27 Group related numeric constants into typed records, not flat `let` walls

When a module holds a family of related numeric parameters (color bands, screen/ROI geometry,
material thresholds, timing tables), group them into compact typed records whose fields carry the
names instead of 15–40 flat top-level scalar `let` bindings. `ocaml_lint`'s `no_magic_numbers`
already accepts numeric literals inside named record fields, so typed records stay lint-clean while
keeping related values side by side.

- Why: "do you think we can do better than a list of 20+ constants?" and "let's make a rule for
  this so the same style can be applied going forward and we audit all existing code for the same
  (and maybe this can be linted?)" (user, 2026-11-26, in session on #309).
- Bad: 30 flat `let pink_r_min = 180`, `let pink_g_max = 140`, `let pink_b_min = 165`, ...
  bindings above a reader.
- Good: `type rgb_band = { min_r : int; max_r : int; min_g : int; max_g : int; min_b : int; max_b : int }`
  with `let pink_band = { min_r = 180; max_r = 255; min_g = 0; max_g = 140; min_b = 165; max_b = 255 }`.
- Find: recipe, then judgment on each hit (`>= 15` top-level scalar numeric `let` bindings in a
  `lib/` module; candidate for an `ocaml_lint` advisory/hard check once existing hits are cleaned):

  ```sh
  python3 -c '
  import glob, re
  for f in sorted(glob.glob("src/**/lib/*.ml", recursive=True)):
      if "/_build/" in f: continue
      n = sum(1 for l in open(f) if re.match(r"^let [a-z0-9_]+ = -?[0-9]", l))
      if n >= 15: print(f"{n:3d}  {f}")'
  ```

### R28 Unit tests compare typed values, not formatted text

Unit tests assert equality on typed values (records, variants, tuples) rather than formatting
results to strings and comparing text. Formatters belong in the failure message (or in tests whose
job is testing formatting/golden text fixtures).

- Why: "I think we should prefer comparing values / records (derived eq anyway) over comparing text
  forms" (user, 2026-11-26, on #307:
  https://github.com/dayfine/GamePilot/pull/307#discussion_r4714122866).
- Bad: `check_eq name ~expected:"80000809 08090809 2 31/31/8/9/1/31 0 2 22 70 67 66" ~actual:(pokemon_text p)`.
- Good: `check_pokemon name ~expected:{ ec = 0x80000809; ... } ~actual:p` (formatting to text only
  in the `Error` branch on mismatch).
- Find: judgment; inspect unit tests that format domain records with `Printf.sprintf` or
  `*_to_string` right before comparing against string literals (excluding golden text fixture
  parsers and dedicated formatting tests):
  `grep -rnE --include='test_*.ml' '\|> [a-z_]*(to_string|text|format)|Printf\.sprintf.*= "' src`.

## From issue #339 (test matchers, 2026-11-27)

### R29 Unit tests assert with `matchers`, records through `[@@deriving test_matcher]`

A new or reworked unit test is an OUnit2 suite asserting with `Matchers` (`assert_that`,
`equal_to`, `float_equal`, `is_some_and`, `elements_are`, `matching`, ...) instead of OUnit2
assertions (`assert_equal`, `assert_bool`, `assert_failure`, `assert_raises`) or hand-rolled
`fail` / `assert_true` / `assert_float_near` helpers. OUnit's `assert_equal` takes arguments in
Yoda order (`expected actual`), whereas `assert_that actual (equal_to expected)` reads naturally. A
record checked field by field gets a
matcher from `ppx_test_matcher`: the test re-declares the type
(`type box = Wire.box = { ... } [@@deriving test_matcher]`) and calls `match_box`, passing `__`
for a field it ignores on purpose, so a field added to the record breaks the test until it says
what it expects. Pass `equal_to ~printer` where the value prints cheaply (strings, ints, bools,
or a printer the library already has), so a failure shows the expected and the actual value. A
re-declared type derives `show` together with `test_matcher` (`[@@deriving test_matcher, show]`,
`ppx_deriving.show`), and its `equal_to` gets `~printer:show_<type>` (`[%show: <type> list]` for a
list); a library variant a test compares whole is re-declared for `show` alone when it is small. The
packages are test-only (`lint_dune.sh` refuses them in a `lib/dune`).

- Why: the user filed the adoption as https://github.com/dayfine/GamePilot/issues/339: hand-rolled
  helpers encourage field-by-field assertions and give minimal failure diagnostics. Complements R28.
- Bad: `assert_true "spec" ({ got with box = want.box } = want && box_near ~eps got.box want.box)`.
- Good: `assert_that specs (elements_are [ match_probe_spec ~id:(equal_to id) ~box:(match_box
  ~x:(near 0.38) ...) ~ink:is_none ... ])`
  (`src/games/pokemon/bdsp/readers/test/test_eye_blink_reader.ml`).
- Good: `type verdict = Checkpoint_trials.verdict = ... [@@deriving show]`, then
  `equal_to ~printer:show_verdict expected` (`src/engine/run/test/test_checkpoint_trials.ml`).
- Bad: a new test file built on `Table_test` cases whose expectation is a string
  (`case "kept across runs" ... "deposit '', reload 'fly=3:'"`): "use ounit instead of table case"
  (user, 2026-11-30, reviewing https://github.com/dayfine/GamePilot/pull/559).
- Bad: `assert_equal ~printer:string_of_int 3 got` or `assert_bool "ok" ok` (OUnit2 assertions;
  `assert_equal` is Yoda-order `expected actual`): "don't use ounit assertion which is yoda"
  (user, 2026-12-03, reviewing https://github.com/dayfine/GamePilot/pull/738).
- Find: tests that still roll their own: `grep -rlnE --include='test_*.ml' '^let (fail|assert_[a-z_]+) ' src`;
  OUnit2 assertions: `grep -rnE --include='test_*.ml' '\bassert_(equal|bool|failure|raises)\b' src`;
  new or reworked test files on `Table_test`: `git diff --name-only origin/main -- '*.ml' | xargs grep -l 'Table_test'`.
  Older tests migrate in their own PRs, not as a side effect of an unrelated change.

## From the session of 2026-12-03 (overworld map waypoints)

### R30 Pin overworld waypoints from the North-up map or closed-loop minimap templates

Do not eyeball or trial-and-error blind compass headings or durations off a rotated minimap when
building overworld routes. Prefer closed-loop minimap-template waypoints (`map_template`) whenever a
map exists; where no map template exists yet, open the North-up in-game map, measure exact
road-centerline `(dx, dy)` pixel segments (`atan2(dx, -dy)` and calibrated walking/riding speed),
and monitor the live watch frame (`/frame`) while tuning so stuck walks are caught immediately.

- Why: "make sure this way of working with minimap to pin reliable waypoints is how we will operate
  in all future runs" (user, 2026-12-03, in session).
- Bad: a multi-leg overworld `walk` event built by eyeballing compass headings off a rotated
  minimap and tweaking durations by blind trial and error.
- Good: closed-loop `map_template` waypoints where a map template exists, or multi-leg `walk`
  headings and durations derived from measured North-up in-game map `(dx, dy)` road-centerline
  segments (`atan2(dx, -dy)` and calibrated speed), monitored live on `/frame`.
- Find: judgment; check new or modified overworld `walk` events in `*.plan.json` with multi-leg
  `legs` (`git diff origin/main -- '**/*.plan.json'`) — confirm the PR description or plan notes
  cite either `map_template` waypoints or measured North-up map coordinates rather than guessed
  headings.

## From the review of #793 (SV 02.13–02.14, The Indigo Disk, 2026-12-05)

### R31 A plan states intent, not mechanics

A plan event says what it does in the game's terms: named places, directions and actions, not raw
stick vectors, hold times or button counts where a named action can say it; and a plan ends
without a check the previous event already guarantees.

- Why: on a fly's `x`, `y` and `hold_ms`: "x, y -- can we codify those? to named locations?
  hold_ms -- feels like an implementation details that should have been hide"
  (https://github.com/dayfine/GamePilot/pull/793#discussion_r4813749348); on a separate
  `mount_ride` press: "should this be packed into `walk` as a `mode`? in terms of encapuslation"
  (https://github.com/dayfine/GamePilot/pull/793#discussion_r4813753106); on A pressed three
  times to talk: "feels also very low-level"
  (https://github.com/dayfine/GamePilot/pull/793#discussion_r4813759976); on `[0.0, 1.0, 2000]`:
  "what are the 3 args form? like the 1.0?"
  (https://github.com/dayfine/GamePilot/pull/793#discussion_r4813762131); on a trailing
  `ensure_overworld` after `mash_until_overworld` with `stop_on_overworld`: "feels unnccessary"
  (https://github.com/dayfine/GamePilot/pull/793#discussion_r4813758219) (user, 2026-12-05).
- Bad: `{"kind": "fly", "args": {"switch_map": "R", "x": -0.16, "y": -0.99, "hold_ms": 1075}}`;
  `{"kind": "press_button", "args": {"button": "A", "count": 3}}` to start a talk; a
  `mash_until_overworld` with `stop_on_overworld` followed by `ensure_overworld`.
- Good: `{"kind": "fly", "args": {"from": "mossui_town", "to": "naranja_uva_academy"}}`, the
  stick and hold computed from SV's fly places table; a talk event that presses A until a dialog
  shows; the plan ending on the event that proves the overworld.
- Find: judgment, with candidates from `grep -rnE '"(x|y|hold_ms|count)":' --include='*.plan.json'
  src/games` and from plans whose last two events are `mash_until_overworld` (with
  `stop_on_overworld`) then `ensure_overworld`.

## From the review of #840 (SV walks fight wild battles, 2026-12-06)

### R32 A comment says what the code does and why, not how we found out

A comment (a doc comment or a plain one) says what the thing is or does, the conditions its value
depends on (unit, language, resolution, game version) and a reason the code cannot show. It does
not hold:

1. the run that found a fact: a date, a console, a save, which checkpoint's run or capture showed
   it, how many passes;
2. history: a PR or issue number (an open TODO may link its issue), what the code did before, who
   asked for it and when;
3. the callers of today: the checkpoints or plans that use a shared thing, or the cases the code
   behind an interface handles so far, a list that changes with every feature (as R1);
4. the code again: its steps retold line by line, or the same paragraph in the `.mli` and the `.ml`;
5. the fork's steps retold: a port names its source file and where it differs (R9), no more.

A `val`'s doc is mostly one to three lines; a doc that needs twenty is doing a test's, a design
doc's or a PR's work. What is cut has a home: a measurement, its date and its console go in the
commit message and the PR body (and the run's record holds the frames); a fact about one route
goes in that plan's `notes` or the event's `why`; an edge case becomes a test whose name says it,
and a test may say which capture its fixture was cut from; reasoning that spans modules goes in
`docs/design/`; open work is an issue.

- Why: "updating all the comments suggesting we leak too much details in the comments" (user,
  2026-12-06, in session, on #840, where a doc-only commit had to follow the code:
  https://github.com/dayfine/GamePilot/pull/840/commits/294cb8ede68e705b426b80451017c1fbeec5a6af).
- Bad (the run): `(** Measured on console A (Scarlet, 2026-12-01, 10 legs of 2000 ms back and
  forth on Poco Path): median 7.43 minimap px/s (mean 7.30, range 6.96 to 7.62), ±1 px reader
  repeatability. *)`
- Good: `(** On foot: 7.43 minimap px/s, the median measured; the reader repeats to ±1 px. *)`
- Bad (history, who asked): `The gate is deferred to the first titan checkpoint (user,
  2026-12-05): each titan checkpoint will declare the ability its end unlocks in an [unlocks]
  list, the decoder will accept ...`
- Good: `A plan may name them, but decode refuses them: no checkpoint unlocks one yet.` The plan
  for the gate is an issue.
- Bad (cases so far): `(** Check whether the overworld is still active, a story talk started, or
  a wild battle or a phone call interrupted and is over. *)`, edited with every new interruption.
- Good: `(** What the screen shows between two moves of the walk. *)`; each case is documented on
  its constructor.
- Bad (a run retold above a constant): `(* 02.21's console run (2026-12-06, Scarlet, day) stood
  on Area One Central's Pokémon Center with four wild Pokémon icons in the ring: the whole ring
  matched (541, 896) at 0.34, the masked ring (601, 900) at 0.93. *)`
- Good: `(* Wild Pokémon icons in the ring pull a whole-ring match off the player; the ring is
  matched with them masked. *)`, the scores in a test over that frame.
- Find: lint `comment_provenance` (`dev/lint/ocaml_lint.conf`): a calendar date or a
  `provenance_phrase` (`console A`, `console B`, `(user,`) in a comment of a non-test `.ml` or
  `.mli`; files with one on the day it landed are waived file by file in
  `dev/lint/ocaml_lint_exceptions.conf`, a list that only shrinks. A long comment is R35's lint
  (`comment_length`). The rest is judgment, with candidates from:

  ```sh
  # checkpoint and plan ids, PR and issue numbers, run narration
  grep -rnE --include='*.ml' --include='*.mli' --exclude-dir=test --exclude-dir=_build \
    '[0-9]{2}\.[0-9]{2}-[a-z]|\(#[0-9]+\)|PR #?[0-9]+|[Mm]easured on|console run|[0-9]/[0-9] (runs|passes)' src
  ```

  and, on a PR, any hunk that changes only comments in a file whose code the PR does not touch:
  the comment said more than its own level.

## From the review of #861 (SwSh 03.10, 2026-12-06)

### R33 A plan says what the run expects of its team, not which species or what a past run did

A plan's `why` and `notes` say what the checkpoint expects of the lead or the team (it sweeps with
its first move, it survives two hits), so the plan still reads true with another team. They do
not name the species that happened to win, or retell what a past run saw (as R32 for comments).
A species named because the game itself requires it (a story Pokémon, a party slot an action
reads) stays.

- Why: "(Starmie's first move wins each turn) -- this is a leak, it should just say the lead is
  expected to just sweep hop with first move" (user, 2026-12-06, on
  https://github.com/dayfine/GamePilot/pull/861, the 03.10 plan's `hop_battle` event).
- Bad: `"why": "A through Hop's talk and battle (Starmie's first move wins each turn) ..."`
- Good: `"why": "A through Hop's talk and battle (the lead is expected to sweep Hop with its first
  move) ..."`
- Find: judgment, with candidates from `grep -rnE '"(why|notes)":.*(wins|won|first move|Starmie|
  Combusken|Magneton)' --include='*.plan.json' src/games`, widened to the program's team.

## From the session of 2026-12-06 (PR #925's comment edits)

### R34 A comment earns its lines: no changelog, no lab notebook, no retelling

A comment explains the code to the next reader; a change to the code does not by itself call for a
change to its comment. R32 already keeps out provenance, history, today's callers and a comment that
repeats the code or another comment; beyond it, a comment does not hold:

1. "now", "no longer", "instead of before", "this used to": wording relative to an older version
   of the code, which the reader never saw;
2. a new sentence for each edge case a change handled (`a context that shows no stats window
   ...`), when the case reads from the code or a test's name;
3. a dump of numbers: every measured mean, range and score behind a threshold. A colour reader
   keeps its headroom in one short line (the reader-colour-tolerance practice), the rest goes in
   the PR body or the test;
4. hedges and guesses (`probably`, `seems to`, `might`) that leave the reader no surer. "About"
   on a measured mean or a typical value is a fact, not a hedge.

What stays: why a non-obvious choice was made, units and the conditions a value depends on, the
C++ file a port comes from and where it differs (R9), a threshold's one-line justification.

- Why: "925 is another example where the comment updates seems noisy than helpful / please
  dispatch an agent to sweep all the comments" (user, 2026-12-06, in session, on
  https://github.com/dayfine/GamePilot/pull/925).
- Bad: `(* The next member in slot order that levelled, after the last scene's. In a context that
  shows no stats window, no member is known to have levelled: the next member after the last
  scene's, whoever it is. *)` over a one-line [none_levelled] test.
- Good: `(* The next member in slot order that levelled (any member, when none is known to have),
  after the last scene's. *)`, the case named by its test.
- Bad: `(** ... The icons score 32 to 62, and 34 to 68 with their colours shifted (nine shifts);
  every one reads. On 640-wide run frames, blurred, they score 70 to 81, a few 116; shifted, some
  are lost but nothing else reads. *)`
- Good: `(** ... At 1080p the icons score 68 at most, colours shifted included; on blurred
  640-wide run frames up to 81, a few lost. *)`
- Find: judgment, on every comment line a PR adds or changes (as R32); candidates from
  `grep -rnE --include='*.ml' --include='*.mli' --exclude-dir=test --exclude-dir=_build
  '\b(now|no longer|used to|anymore|previously|before #)\b' src`; a long comment is R35's lint
  (`comment_length`).

## From the session of 2026-12-06 (SwSh Wooloo count board reader)

### R35 An interface says what and why, briefly; the how lives in the `.ml` next to the code, briefly

An `.mli`'s module doc says what the module gives and why it exists in a few lines; a `val`'s,
`type`'s, constructor's or field's doc in one to four. The algorithm (the steps, the thresholds,
the cases it tells apart) is not the caller's business: it goes in the `.ml`, as short comments
beside the code it explains, and what still needs a page goes in `docs/design/`. An `.ml` comment
explains one step in a few lines, not the whole file.

- Why: "still quite long comments -- we should have rules / skills / linters about comment length
  -- I know there are already some but we need to be mor aggressive" (user, 2026-12-06, in
  session, on the 16-line module doc of
  `src/games/pokemon/swsh/readers/lib/wooloo_board_digits.mli` that described the reader's
  algorithm).
- Bad: a module doc that walks through the reader: the face's segments, how the slant is undone,
  how each digit is cut out, scored and checked, over sixteen lines.
- Good: `(** The two numbers of the Wooloo count board ("17/20"), read from its ink
  ({!Wooloo_board_ink}). *)`, with a line or two above each step in the `.ml`.
- Find: lint `comment_length` (`dev/lint/ocaml_lint.conf`): in a non-test file, an `.mli` comment
  over `max_module_doc_lines` (8) lines, a doc on a type, value, constructor or field over
  `max_item_doc_lines` (4), or an `.ml` comment over `max_comment_lines` (8), counting lines with
  text. It fails only the comments a change adds or changes (`sh dev/lint/lint_ocaml.sh`, against
  `origin/main` or the PR's base in CI); `sh dev/lint/lint_ocaml.sh --all-comments` lists every
  long comment in the tree.

## From the session of 2026-12-06 (contract and implementation in comments and PR bodies)

### R36 A comment states the contract and changes only when the contract does; a PR body describes the change

The contract of a thing is what its users rely on: what it does, takes, returns and guarantees,
and why a non-obvious choice was made. The text that states a contract is an `.mli`'s module and
item docs, an `.ml`'s module doc, a plan's `notes` and each event's `why` (what the checkpoint
starts from, ends at and expects: R31, R33), a design doc's account of a module, and a program's
description and guide prose (R25). Three things follow:

1. That text states the contract, in few words. How the code does it stays in the `.ml`, beside
   the code, and only where the code cannot say it; how we got there stays out of both (R32, R34).
2. That text changes only when the contract changes, or when it was false. A change to the
   implementation alone (a retimed wait, a new threshold, a refactor, a fix that makes the code do
   what its doc already said) leaves it as it is. A change to the contract (a signature, a
   guarantee, a format, what a checkpoint promises, behaviour a user sees) updates it in the same
   PR.
3. A PR body opens with one sentence saying what the PR does, then `## Why` (what was wrong or
   missing), `## How` (what the change does, the contract change if there is one, "no contract
   change" otherwise) and `## Tested` (unit suites, mGBA, console, a reader's test images:
   which ran); the user, on #1224 and #1286 (2026-12-09): "PR description should start with a
   single sentence, then WHY, and then HOW", with headers "as well as TESTED".
   It claims nothing the diff does not do and leaves out no contract change the diff makes. It is not a walk through the files, and not the run's diary.

- Why: "we need feedforward and feedback on comments and PR decriptoins RE: contract vs.
  implementation -- again, comment should be short and to point, focusing on contract. We update
  the comment only when the contract changed, this is the same with plan description vs. mli
  comments etc. And a review skill should audit the described change vs. implemented change, and
  judge if a comment change is needed (and whether that matches what happend in the PR)" (user,
  2026-12-06, in session, after the comment sweeps that followed R34).
- Bad (illustrative; a PR that only retimes a wait inside `open_menu` also edits its `.mli`):
  `(** Open the menu: press X, wait 800 ms for the fade, then poll the cursor every 50 ms. *)`
- Good: the `.mli` untouched, `(** Open the menu; returns once its cursor shows. *)`; the 800 ms
  has its one-line reason beside the constant in the `.ml`.
- Bad (a contract change with the doc left behind): `find_row` starts returning `None` for a
  hidden row while its doc still says `(** The row's index; every row of the menu has one. *)`.
- Bad (a plan): a `why` rewritten because a leg's timing changed, the checkpoint's start, end and
  intent the same.
- Bad (a PR body): headers, a table of every file touched and each run's score, for a retimed
  wait.
- Good: "The menu opened before the fade ended on a slow save, so the first press was lost.
  `open_menu` waits longer before it polls; no contract change. Actions tests, and three console
  passes of the checkpoint."
- Find: a rule about a change, so it is checked on each PR (qc-structural, row S10), not in a
  tree audit; the wording half is R32's and R34's recipes. On a PR: `git diff
  origin/main...<tip> -- '*.mli'` shows whether signatures or only docs moved; a hunk that
  changes only comment lines, `notes` or `why` needs a contract change in the same PR to justify
  it; the PR body is read against `gh api --paginate "repos/dayfine/GamePilot/pulls/<N>/files"`.
  Lint: `dev/review/pr_shape.sh` (the Review tools check enforces R36.3's opening sentence and
  non-empty `## Why`, `## How`, `## Tested` sections in order).

## From the session of 2026-12-09 (reader test images, PR size)

### R37 A reader is tested on enough real frames, and lands in its own PR

A reader (a module that turns probe results into a reading of the screen) is tested on real
console frames that cover what it must tell apart: several frames where it should read yes
(different runs, both games or languages where the game has them, day and night, different
backgrounds) and several where it must read no (the screens it is most likely to confuse with its
target, not only an empty field). Each frame also gets the shifted copies of the reader fixture
pattern, and the test prints the headroom between the weakest yes and the strongest no. A new
reader, or a reader change that moves its boxes or thresholds, goes in a PR of its own; the
behaviour that uses it (an action, a battle or walk rule, a plan) follows in the next PR.

- Why: "should there be more than one test image? every reader image should have sufficent test
  images, and preferablly separate reader change from other changes -- make them a rule" (user,
  2026-12-09, in session, on #1201, whose Wild_ball_button template was cut from one frame and
  shipped with the trainer-battle change).
- Bad: a template reader with one positive frame, merged in the same PR as the battle rule that
  trusts it.
- Good: a reader PR with six positives across games and lighting, eight negatives (trainer, gym,
  Titan and Team Star menus, the Bag, the overworld), shifted copies and a headroom line; the
  battle rule in the PR after it.
- Find: on a PR, `git diff --name-only origin/main...<tip>` lists `readers/lib/` files next to
  `actions/` or `plans/` files (split them); count the reader's images under
  `readers/test/images/<reader>/` (fewer than about six positives or six negatives needs a reason
  in the PR body). In a tree audit, list each reader's image folder and count. Lint:
  `dev/review/pr_shape.sh` (the Review tools check fails a reader beside behaviour files without
  an `R37:` line in the body, and warns on a changed reader with under 8 images).

### R38 A PR touching 20 or more files is rejected unless there is a strong reason

A PR whose diff against its base touches 20 or more files gets NEEDS_REWORK and is split, unless
the body gives a strong reason it can't be: a refactor whose change per file is a few lines (a
rename, a moved function, a new argument threaded through), or a cross-wire integration that only
works when both ends land together (a protocol message and its daemon and OCaml sides). Fixture
images and generated fixture files count. Readers, their fixtures and their tests go in their own
PR (R37), which is usually the first cut.

- Why: "1203 -- separate reader changes -- I really can't stand these 30+ files PR anymore /
  reject any 20+ file PR outright unless there is a strong reason (refactor (but low number of
  lines per file), cross-wire integrations)" (user, 2026-12-09, in session, on #1203).
- Bad: #1203, 30+ files: a new reader with its asset, generator and fixtures, the heal-by-kind
  plan format, and its battle wiring in one PR.
- Good: the reader in one PR, the plan format and battle change on top of it in the next.
- Find: `gh pr diff <N> --name-only | wc -l` (or `git diff --name-only origin/main...<tip> | wc
  -l`); at 20 or more, look for the stated reason in the body and check the per-file line counts
  with `git diff --stat`. Lint: `dev/review/pr_shape.sh` (the Review tools check fails 20 or more
  files without an `R38:` line in the body).

## From the session of 2026-12-11 (guide prose)

### R39 A guide's prose names no checkpoint ids or numbers

The hand-written prose of a guide (`docs/guide/<game>/<program>.md`, outside the generated blocks)
says where the player starts and what to do in game terms (a place, a story point, an item), not by
checkpoint id (`00-celio-west`), number or plan file name. Checkpoint ids change with plan renames
and splits; the generated checkpoints block already lists them. This widens R25 from the intro to the
whole page.

- Why: "these docs are too detailed to describe checkpoint number and names -- we should eliminate
  those details" (user, 2026-12-11, in session, on the FRLG supplies and roaming guides).
- Bad: `Start from the save 17a-to-celio-with-sapphire leaves, then run 00-celio-west.`
- Good: `Start from a save beside Celio on One Island, after the Sapphire is delivered.`
- Find: for each guide, the lines outside the generated blocks:
  `for f in docs/guide/*/*.md; do awk '/<!-- generated:/{g=1} /<!-- \/generated/{g=0; next} !g {print FILENAME": "$0}' "$f"; done | grep -nE '\b[0-9]{2}[a-z]?-[a-z]|\b[0-9]{2}\.[0-9]{2}\b|\.plan\.json'`.

## From the session of 2026-12-15 (cross-reader negatives)

### R40 A reader reads nothing on the other readers' frames

A game's readers are each run on the whole frames among the other readers' test images, and a
reader must read nothing on at least 99% of them; a frame that truly shows its target is listed in
the test as a true overlap, with what it shows. SV's check is
`src/games/pokemon/sv/readers/test/test_cross_reader_negatives.ml` (the game-agnostic part:
`src/base/wire/test/cross_reader_negatives.ml`), over the frames `cross_sample.txt` lists, probed
into `fixtures/cross.probes.jsonl`. A reader PR that adds images adds its whole frames (not those
`dev/reader_fixtures/redact_frame.py` greyed outside the reader's boxes) to the sample and its
reader to `sv_cross_readers.ml`. A wrong reading is never hidden by loosening the test: it is fixed
in that reader's PR, or counted in the test's known defects, a list that only shrinks, with one
exception: a count may rise for a reader already listed, only by old misreads that frames new to
the sample expose (ones the reader already made before the PR), and the PR names them. A PR that
loosens a listed reader so that it misreads more, on new frames or old, still fails, and so does a
reader not yet listed.

A reader a program reads in one scene only (its probe subscribed for one plan step) may be listed
in the test's `one_scene_readers`, with the step that reads it and the reason: the test still
prints what it reads on the other frames, but does not hold it to the bar. The user decides who
joins that list; a reader read in many scenes (a battle's, the menus', the map's) never does.

- Why: "1725 added a bunch of images -- we should probably do something like run every readers on
  every images (maybe not literally, but sample a bunch of images from other reader's test image
  directories), and 99% of those should be false (unless trully overlapping)" (user, 2026-12-15,
  in chat, on #1725, the `Alert_mark` reader).
- Why (one scene): "Olive_detector might be allowlist given we use it in a single scene in the game
  / a single step in the plan" (user, 2026-12-15, in chat, on #1729).
- Why (a count may rise): asked whether a count may go up when new test frames expose old misreads
  in a reader already on the list, if the PR names them, the user said "sure" (2026-12-23, in chat,
  on #2023 and #2024).
- Bad: a reader PR with twenty new frames that only its own test reads; a reader that takes the
  Options list's header for the Bag's, found on the console.
- Good: the PR's whole frames in `cross_sample.txt`, the fixture remade, the new reader in the
  table reading nothing on the others' frames, and the others reading nothing on its frames but
  the minimap's readers, listed as true overlaps.
- Find: on a PR, `git diff --name-only origin/main...<tip>` lists files under
  `readers/test/images/` or a new `readers/lib/*.mli` with no change to `cross_sample.txt`,
  `fixtures/cross.probes.jsonl` and `sv_cross_readers.ml`. In a tree audit, the readers in neither
  the table nor its `not_run` list:
  `for m in $(ls src/games/pokemon/sv/readers/lib/*.mli | xargs -n1 basename | sed 's/\.mli$//'); do grep -qi "\"$m\"" src/games/pokemon/sv/readers/test/sv_cross_readers.ml || echo "$m"; done`;
  the readers over the bar: the test's last printed line; a `one_scene_readers` entry whose
  reader has a second caller (`grep -rn "Sv_readers.<Reader>\." src/games --include='*.ml'`
  outside `readers/`); and a game whose `readers/test` has no
  `test_cross_reader_negatives.ml` (every game but SV when this rule was written).

### R41 Wide or evolving records expose a `make` constructor with optional arguments

A config, descriptor or options record constructed across modules (six or more fields, or any
record with optional or defaulted fields) exposes a `make` constructor with labelled and optional
arguments, and prefers `type t = private { ... }` so callers read fields directly while
construction goes through one function. Adding an optional field with a default then touches only
`make` and the callers that opt in, instead of every construction site in the tree.

- Why: wide records constructed with bare record literals across modules turn every new optional
  field into a multi-file sweep (2026-12-16, in session).
- Bad: exposing `type descriptor = { id : string; ...; notes : string option; ... }` and writing
  `{ id = ...; ...; notes = None; ... }` at every registration site.
- Good: `type descriptor = private { id : string; ...; notes : string option; ... }` with
  `val make : id:string -> ... -> ?notes:string -> unit -> descriptor`, so callers omit defaults
  and adding a new optional field touches one place.
- Find: recipe for wide public records (`>= 6` fields) in `lib/*.mli` without `private`, then
  judgment (is the record constructed across modules?):

  ```sh
  python3 -c '
  import glob, re
  for f in sorted(glob.glob("src/**/lib/*.mli", recursive=True)):
      if "/_build/" in f: continue
      text = open(f).read()
      for m in re.finditer(r"type\s+([a-z_][a-z0-9_]*)\s*=\s*\{([^}]*)\}", text):
          fields = [l for l in m.group(2).splitlines() if ":" in l]
          if len(fields) >= 6:
              line = text.count("\n", 0, m.start()) + 1
              print(f"{f}:{line}: type {m.group(1)} ({len(fields)} fields)")'
  ```

### R42 A doc links another folder's file from the repo root

A link in a `.md` to a file of another folder starts with `/`, the repo root, and never climbs with
`../`. A page of the same folder or below may be linked by its name alone.

- Why: a `../../..` link breaks when its page moves, and does not say where it leads. The user on
  the Scarlet/Violet walk skill: "can we use absolute links in docs?" (2026-12-29, in session,
  about [#2327](https://github.com/dayfine/GamePilot/pull/2327)).
- Bad: a link to `../../../docs/design/sv/SV-Route-Legs.md`.
- Good: a link to `/docs/design/sv/SV-Route-Legs.md`.
- Find: `python3 dev/lint/lint_doc_links.py`, which CI runs.

### R43 A UI reader checks that its element ends where it should

A reader of a drawn UI element (a menu, a cursor, a box, a button) checks two places: inside the
element at least about 90% of the pixels are the target colour, and just outside it most are not.
The second check is what tells the element from a large patch of the same colour. A misread of a UI
element is fixed in the reader, never added to the known defects of R40.

- Why: "shouldn't UI element reader be quite exact?" and "UI area is of target color -- other area
  is not of target color? mostly? like 90%" (user, 2026-12-31, in session, on
  [#2456](https://github.com/dayfine/GamePilot/pull/2456), where a white Pokémon close to the camera
  read as the map's "Fly here" menu).
- Bad: a menu reader that asks only whether its box is pale; a white body over the whole screen
  passes.
- Good: `Map_place_menu`, which wants its highlighted row yellow and the strip under it not.
- Find: in a changed `readers/lib/*.ml` of a UI element, look for a probe outside the element's
  edge that must not be the target colour; if every probe lies inside, ask what the reader says on a
  picture filled with that colour.

## AGENTS.md hard rules no lint checks yet

Each is stated in `AGENTS.md` (the name below is its bold lead); the auditor runs the recipe and
reads each hit.

- **A1 Programs use only our effect set**: `grep -rnE --include='*.ml' '\b(Unix|Thread|Domain|Eio|Lwt|In_channel|Out_channel)\.' src/games/*/programs src/games/*/actions`.
- **A2 Port the C++ transparently** (each ported module names its source file): `grep -rLE --exclude-dir=_build '\.(cpp|h|c|\{h,cpp\})\b|Pokemon[A-Z]+_[A-Za-z0-9_]+|Programs/|Not in the fork|GamePilot.s own' $(grep -rlE --exclude-dir=_build 'fork|upstream|C\+\+' --include='*.mli' src)`; see also R9.
- **A3 Every checkpoint goes through the checkpoint runner**: judgment; `grep -rnE --include='*.ml' 'Effects\.submit' src/bin src/games/*/programs` for programs driving the game outside the runner.
- **A4 Submodules are read-only; maps are read, never copied**: `git -C third_party/<sub> status --short` is empty for each submodule, and `git ls-files src | grep -iE 'maps?/.*\.(json|txt)$'` lists no copied map (the shared FRLG Center floors, `frlg/overworld/lib/pokemon_center_*.json`, are the exception).
- **A5 Machine-specific paths come from environment variables**: `git grep -nE '/Users/|(^|[^$a-z_])/home/[a-z]|[A-Z]:\\\\' -- src docs dev run protocol daemon | grep -v /home/example/` (the protocol goldens' `/home/example` is an example).
- **A6 The FireRed ROM, its path and its hash never enter this repo**: `git grep -niE '\.gba\b|sha1.*[0-9a-f]{40}' -- . ':!third_party'`.
- **A7 Swappable parts sit behind one boundary each**: judgment; read new I/O backends, probes,
  handlers and RNG users for a second way in.

### Share an entry point across algorithm variants

- Review: “again, unify between the variatnt, don't define multiple functions
  (like overloads)” [FRLG calibration review](https://github.com/dayfine/GamePilot/pull/355#discussion_r4728855311).
- Find: look for public functions that repeat the same operation and vary only
  in a search or correction strategy. Keep a shared entry point and pass the
  strategy explicitly. Group related inputs into records when the argument
  list obscures which values describe the same thing.
