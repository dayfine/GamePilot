# User guides

How to run each GamePilot program, written for a player rather than a developer: what it does,
what your save needs, the commands, what happens, how long it takes and what to do when it stops.
Each page ends with "How it works", for developers: the ported files, the mechanics and the timings.

<!-- generated:programs -->
### [Pokémon FireRed/LeafGreen](frlg/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [AutoStory](frlg/autostory.md) | `frlg.autostory` | mGBA, the Switch | Plays the story from a new game to Lavender Town. |
| [Sevii Story](frlg/sevii_story.md) | `frlg.sevii_story` | mGBA, the Switch | Plays the Sevii Islands story after the Cinnabar Gym. |
| [Mail Glitch](frlg/mail_glitch.md) | `frlg.mail_glitch` | mGBA, the Switch | Turns on the Mail Glitch against Lea & Jed on Route 16 and copies one item with it. |
| [ACE Setup](frlg/ace_setup.md) | `frlg.ace_setup` | mGBA, the Switch | Sets up arbitrary code execution: the ? Mail puts species 0x0351 in Box 3 slot 1. |
| [ACE](frlg/ace.md) | `frlg.ace` | mGBA, the Switch | Runs code typed as PC box names through species 0x0351: 999 of an item in the PC, some of them to the bag. |
| [Supplies](frlg/supplies.md) | `frlg.supplies` | mGBA, the Switch | Stocks what other programs use up: Retro Mail and Super Repels, and battle medicine for legendary catches. |
| [Team Training](frlg/team_training.md) | `frlg.team_training` | mGBA, the Switch | Copies Rare Candies with the Mail Glitch to level the team. |
| [Catcher Prep](frlg/catcher_prep.md) | `frlg.catcher_prep` | mGBA, the Switch | Catches Paras and levels it into a Spore Parasect for wild hunts. |
| [Dex Collection](frlg/dex_collection.md) | `frlg.dex_collection` | mGBA, the Switch | Catches Pokemon the Pokedex lacks, toward the National Pokedex. |
| [Legendaries](frlg/legendaries.md) | `frlg.legendaries` | mGBA, the Switch | Walks to each legendary (Zapdos, Articuno, Moltres, Mewtwo, Ho-Oh, Lugia, Deoxys) and catches it shiny. |
| [National Dex](frlg/national_dex.md) | `frlg.national_dex` | mGBA, the Switch | Catches new species one location at a time, then evolves them, saving after each, toward the 60 that unlock the National Dex. |
| [Dex Evolutions](frlg/dex_evolutions.md) | `frlg.dex_evolutions` | mGBA, the Switch | Evolves a party Pokemon with Rare Candies or an evolution stone. |
| [Tyrogue Evolution](frlg/tyrogue_evolution.md) | `frlg.tyrogue_evolution` | mGBA, the Switch | Makes a spare shiny Tyrogue a Hitmontop with Rare Candies, Protein and Iron. |
| [Link Trade](frlg/link_trade.md) | `frlg.link_trade` | mGBA, the Switch | Trades party Pokemon between two linked consoles, supporting straight swaps and cyclic touch-trades. |
| [Living Dex](frlg/living_dex.md) | `frlg.living_dex` | mGBA, the Switch | Organizes boxed shinies into Boxes 8-12 and extras into Boxes 1-2. |
| [Living Dex Tour](frlg/living_dex_tour.md) | `frlg.living_dex_tour` | mGBA, the Switch | Shows each PC box, then every living-dex Pokemon and Unown letter in turn. |
| [Release Box](frlg/release_box.md) | `frlg.release_box` | mGBA, the Switch | Releases every throwaway Pokemon in one PC box. |
| [Wild RNG](frlg/wild_rng.md) | `frlg.wild_rng` | mGBA | Catches a chosen shiny wild Pokemon by timing the game's random numbers. |
| [Static RNG](frlg/static_rng.md) | `frlg.static_rng` | mGBA, the Switch | Catches a shiny static Pokemon by timing the game's random numbers. |
| [Roaming RNG](frlg/roaming_rng.md) | `frlg.roaming_rng` | mGBA, the Switch | Finds a shiny roaming legendary by timing the game's random numbers. |
| [Roamer Catcher](frlg/roamer_catcher.md) | `frlg.roamer_catcher` | mGBA, the Switch | Trains a level 100 Haunter with Mean Look to catch a roaming legendary. |
| [Gift RNG](frlg/gift_rng.md) | `frlg.gift_rng` | mGBA, the Switch | Claims a shiny gift Pokemon by timing the game's random numbers. |
| [SID Finder](frlg/sid_finder.md) | `frlg.sid_finder` | the Switch | Starts a new game at a chosen RNG advance and lists the secret IDs it may have drawn. |
| [Egg RNG](frlg/egg_rng.md) | `frlg.egg_rng` | mGBA, the Switch | Hatches a shiny Day Care egg on Four Island by timing the game's random numbers. |

### [Pokémon Legends: Z-A](plza/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [AutoStory](plza/autostory.md) | `plza.autostory` | the Switch | Plays the story from a new game, checkpoint by checkpoint. |
| [Claim Gifts](plza/claim-gifts.md) | `plza.claim-gifts` | the Switch | Claims the Mystery Gifts of its catalog that have not expired, puts their Pokémon in the Boxes and saves. |

### [Pokémon HOME](pokemon_home/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [Bank PLZA in HOME](pokemon_home/bank-plza.md) | `pokemon_home.bank-plza` | the Switch | Moves the claimed gifts from the game's box into their Pokémon HOME boxes and saves HOME. |
| [Dex Sync SV in HOME](pokemon_home/dex-sync-sv.md) | `pokemon_home.dex-sync-sv` | the Switch | Moves a range of Pokémon HOME boxes into Scarlet or Violet backwards from Box 32, saves, reopens, and returns them for Pokédex registration; with keep_in_game=true, saves once and leaves them in the game. |
| [Check SV Team in HOME](pokemon_home/check-sv-team.md) | `pokemon_home.check-sv-team` | the Switch | Checks that the first row of a Pokémon HOME box holds the late-game SV team (Skeledirge, Iron Hands, Sylveon, Gholdengo, Azumarill, Annihilape), in any order; nothing is moved. |

### [Pokémon Brilliant Diamond / Shining Pearl](bdsp/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [Grand Underground](bdsp/underground.md) | `bdsp.underground` | the Switch | Farms Mysterious Shards and treasures in the Grand Underground. |
| [Static Legendary RNG](bdsp/static_rng.md) | `bdsp.static_rng` | the Switch | Hunts shiny static legendaries using 0PK pedestal player-blink seed recovery, in-chamber 1PK re-identification, and timed encounter triggers. |
| [Battle Catch](bdsp/battle_catch.md) | `bdsp.battle_catch` | the Switch | Catches an active BDSP wild encounter using Sleep or Paralysis, optional tank heavy-chipping to 20–30%, False Swipe to 1 HP, and Poké Balls. |
| [AutoStory](bdsp/autostory.md) | `bdsp.autostory` | the Switch | Plays the story from a new game, checkpoint by checkpoint. |

### [Pokémon Scarlet and Violet](sv/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [AutoStory](sv/autostory.md) | `sv.autostory` | the Switch | Plays the Scarlet and Violet story checkpoint by checkpoint on the same save. |
| [Pokédex Rewards and Exp. Candies](sv/dex_rewards.md) | `sv.dex_rewards` | the Switch | Claims every Pokédex book's rewards, then uses every Exp. Candy on one party member, from the overworld on foot. |
| [Box Transfer](sv/box_transfer.md) | `sv.box_transfer` | the Switch | Moves the team between the party and the HOME transfer zone (box 31's top row) on the in-game box screen. |
| [Tera Raid Multi-Farmer](sv/tera_multi_farmer.md) | `sv.tera_multi_farmer` | the Switch | Coordinates 2 to 4 consoles to farm a Tera Raid den: the host shares the link code and resets to preserve the den while joiners catch and save. |

### [Pokémon Sword and Shield](swsh/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [AutoStory](swsh/autostory.md) | `swsh.autostory` | the Switch | Plays the Sword and Shield story checkpoint by checkpoint to unlock the Crown Tundra DLC. |

### [Octopath Traveler 0](octopath0/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [Money Farm](octopath0/money_farm.md) | `octopath0.money_farm` | the Switch | Takes one enemy's money and escapes, again and again, healing on the ship between rounds. |

### [Nintendo Switch](switch/README.md)

| Program | Id | Runs on | What it does |
|---|---|---|---|
| [Delete Save Data](switch/delete-save.md) | `switch.delete-save` | the Switch | Deletes one game's save data from System Settings and returns to HOME. |
<!-- /generated -->

The Mail Glitch has a second page for its last checkpoint:
[item duplication](frlg/mail_glitch.item_duplication.md).

## Starting and stopping Switch consoles

Each configured Switch console has one persistent watch session (`gamepilot console watch --console
ID`) that owns its daemon and fixed watch page (`watch_port` in `consoles.json`). `gamepilot run`
attaches to that session, starts one if the console is Free, and prints the console's URL.

- On an attached Switch run, `--watch-port` is ignored with a warning (the session owns the port).
- If the session's daemon binary is older than `gamepilot`'s and the console is idle, `run`
  restarts the session first; pass `--keep-session` to attach without restarting.
- To hand the hardware to another app, turn the console Off (`gamepilot console off --console ID`);
  turn it back on with `gamepilot console on --console ID`.

| Action | Hub | CLI | Watch page |
|---|---|---|---|
| See who holds each console | console card | `gamepilot console status` | header |
| Start or view the watch session | console card | `gamepilot console watch --console ID` | console `watch_port` |
| Start a program run | **Run** | `gamepilot run PROGRAM --console ID` (`--detach`, `--keep-session`) | – |
| Stop a run | **Stop Run** | Ctrl-C, `gamepilot stop RUN_ID` (or `--console ID`) | **Stop Run** |
| Force a stuck run to end | **Stop Run** again | Ctrl-C again, `gamepilot stop RUN_ID --force` | **Stop Run** again |
| Take a console out (Off) | **Turn Off** | `gamepilot console off --console ID [--note TEXT]` | **Turn Off** |
| Put it back (hub restores session) | **Turn On** | `gamepilot console on --console ID` | – |
| Lend it to one owner | **Reserve** | `gamepilot console reserve --console ID --for OWNER [--note TEXT]` | – |
| End the loan | **Release** | `gamepilot console release --console ID` | – |
| Use a reserved console anyway | **Use anyway** | `--override` on `run` / `ctl` | – |
| Keep-awake on or off, now | toggle | `gamepilot console keepawake on\|off --console ID` | toggle |
| Drive by hand | **Take Control** | `gamepilot ctl --console ID ...` | **Take Control** / **Leave** |
| Take a screenshot (any time) | live picture | `gamepilot ctl --console ID shot FILE` | live picture |

## Playing with a game controller

You can play a console yourself from the Mac with a game controller, between program runs or to
set a save up by hand.

1. Plug a Switch Pro Controller into the Mac by USB. No macOS setting needs changing.
2. Start driving by hand: on the hub, the console card's Take Control (its Drive by Hand panel
   opens); on the console's watch page, Drive by Hand. The hub must run with `--manual-control`.
3. With that page focused, press any button on the controller: the browser shows a pad only after
   that. Until then the page says "No gamepad seen"; then "Gamepad: <name> → <console>".

- The controller drives only the console of the page that is focused and driving, so with two
  consoles open in two tabs, it moves the one you are looking at.
- Each button press is one tap (100 ms); a held button does not stay held. The sticks stream
  their tilt for as long as you hold them.
- The controller's HOME button opens the Mac's Games app instead: use the page's HOME button.

For real holds, several buttons at once or recording a route played by hand, use
[padbridge](/dev/padbridge/README.md), a small Mac program that drives the console's daemon
straight from the controller.

## For contributors

Guides are organized by game under `<game>/`, with an index at `<game>/README.md`. Each registered
program has a page at `<game>/<program>.md`, and may have more for a part of it,
`<game>/<program>.<part>.md`. The blocks between `<!-- generated:NAME -->` and `<!-- /generated -->`
come from the registry and the plans; everything else is hand-written and kept as it is.

    cd src && opam exec -- dune exec -- gamepilot guide --write    # refill every block; start missing pages
    cd src && opam exec -- dune exec -- gamepilot guide --check    # what CI runs
    cd src && opam exec -- dune exec -- gamepilot guide frlg.mail_glitch    # print a program's blocks

The blocks:

- `programs [GAME]`: the program index grouped by game (no argument), or one game's table for
  `<game>/README.md`.
- `backends`: where it runs (on the Switch, with its game picture).
- `checkpoints [RANGE]`: each checkpoint's title, and a digest of its plans, so any plan change
  needs a regenerated page.
- `needs [RANGE]`: what the save needs for the chain, from the pre-flight.
- `preflight [RANGE]`: what the pre-flight checks before each checkpoint.
- `commands [RANGE]`: the commands that run it.
- `gifts`: `plza.claim-gifts`' gift catalog, from `src/games/pokemon/plza/gift_catalog/gifts.json`
  (a block of that program's own).
- `options`: the keys its `--options` take, from its descriptor (or that it takes none). A program
  that declares options must have this block on its page; the check names the page that lacks it.

RANGE is `FROM..TO` or one checkpoint id; without it, every checkpoint. A new page starts from a
skeleton whose `TODO(guide)` the check refuses until the prose is written.

Write for a player who reads in passing:

- Open with what the program does in one or two sentences, then at most a short paragraph. Keep the
  registry's `description` to one short sentence.
- No hand-written paragraph or list item over 5 lines; `guide --check` names the file and line of
  one that is.
- What the save needs and the steps to take go in lists. Leave to the "What happens" table what it
  already says.

## Adding a program

Every program GamePilot runs is listed in the program registry, `src/program_registry/lib/`, as
PA/CC lists its programs (game, then group, then program). `gamepilot programs` prints the list.
A descriptor (`Program_registry.t`) gives:

- `id`: `<game>.<program>`, e.g. `frlg.mail_glitch`; the program's folder is
  `src/games/pokemon/<game>/programs/<program>/` for a Pokémon game,
  `src/games/<game>/programs/<program>/` for any other. FRLG groups its folders by kind
  (`autostory/`, `glitch/`, `dex/`, `rng/`), which the id does not show.
- the game (`Program_registry.game`): its id and display name, its Switch titles' icons on their
  Delete Save Data page by the key `gamepilot ctl delete-save` takes (`delete_save_icons`), and its
  Switch HOME data when measured (`switch`: the title park and resume go back to, its HOME
  tile's colour, and the lab app panel whose console setup `gamepilot switch-devices` reads).
- the display name, the shared `category` (`Testing`, `Story`, `Glitch_setup`, `Farming`,
  `Dex_collection`, `Shiny_hunting`, `Gifts`, `Storage`) and a one-line description.
- `doc`: its guide, `docs/guide/<game>/<program>.md` (or an existing page, for a proof of concept).
- `checkpoints`: its plans folder, or none for a one-shot program (`gamepilot run`).
- the backends it runs on.
- `viewport`: where its game picture sits in a Switch capture, `Nso_gba` (a GBA game in the
  Switch's GBA app: every FRLG program) or `Native` (a full-screen Switch game, the whole frame).
- `rules`: the rules its checkpoint plans are written over, which pick the library that loads and
  runs them (`Pokemon_grid`: the Pokémon grid rules, FRLG's runner). `src/bin/checkpoint_families.ml`
  is the one place in `src/bin` that picks a family's code from it.
- `options`: the choices a run takes as `gamepilot run ID --options KEY=VALUE` (one pair each,
  repeatable), each a `Run_options.declared`: its key, its values (`One_of` a list of words,
  `Int_range` low to high, or `Text`), whether it is `Required`, `Optional` or has a `Default`,
  and one line of what it chooses. `[]`: none.

A run's options are checked against the declaration before anything is pressed: an unknown key
(the keys it takes are printed), a value its key refuses or a required key left out stops the
run. `gamepilot programs` and the `options` block list them.

The options are written into run.json (`"options": {"item": "master-ball"}`) and the series
record, shown in the watch page's run header, and handed to the program's game actions, which
look them up (FRLG: `Checkpoint_game.config.program_options`, read with `Run_options.find` or
`Run_options.int`).

The lab console's game is `$GAMEPILOT_LAB_GAME`, else the one game with Switch HOME data. A game
may have no program yet (PLZA, for delete-save).

Every daemon of a program's Switch runs takes its viewport as `--viewport nso-gba|native`
(`daemon/src/viewport.h`): the checkpoints' daemons, the pre-flight's, 00-make-room's and the
bring-up's frame check (`gamepilot bring-up --program ID`), so no run needs the flag and a native
game never runs with the GBA picture. An explicit `--viewport` that differs is refused; it is only
for a plan folder no program registers.

To add a program, add its descriptor to its game's module in `src/program_registry/lib/` (such as
`frlg_programs.ml`, `plza_programs.ml` or `pokemon_home_programs.ml`; registration is those lists,
nothing registers itself at start-up) and write its guide here (`gamepilot guide --write` starts
it).

The registry's tests check that ids are unique, that every doc and checkpoints folder exists, and
that every plan decodes.

What a program needs of the save (free party slots, field moves) is not declared: it is derived
from its plans, the same way the pre-flight derives it.

Each run's `run.json` carries the program's game, id, display name and group, so the hub's runs
list can show and filter them (`docs/design/Watch-Page.md`). `gamepilot runs --backfill` adds a
`run.json` to run folders from before it, from the checkpoint id in the folder's name (dry run;
`--apply` writes).
