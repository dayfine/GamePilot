# Check SV Team in HOME

Opens Pokémon HOME on Pokémon Scarlet or Violet and checks that the first row of a HOME box (box
91 when not given) holds the late-game SV team: Skeledirge, Iron Hands, Sylveon, Gholdengo,
Azumarill and Annihilape, in any order. Nothing is moved and HOME is not saved.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Pokémon HOME is installed and its tile is among the first 8 tiles on the Switch's HOME menu.
  The console may be anywhere the HOME button reaches the HOME menu; any running game is closed.
- HOME holds the living dex: odd box `b`, slot `s` holds National Dex `15 * (b - 21) + s`, boxes
  21 to 89. The program learns each species' icon there, so each team member's living-dex slot
  must hold that species (Skeledirge box 81 slot 11, Iron Hands 87 slot 2, Sylveon 67 slot 10,
  Gholdengo 87 slot 10, Azumarill 33 slot 4, Annihilape 85 slot 19).
- The Switch's capture is the whole 1920x1080 picture (the daemon's `--viewport native`).

<!-- needs: SV's plans state no needs -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | scarlet \| violet | optional | Scarlet or Violet: which game Pokémon HOME connects to (scarlet when not given). |
| `box` | 1 to 300 | default `91` | The HOME box whose first row holds the team (91 when not given). |
<!-- /generated -->

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run pokemon_home.check-sv-team --from 01-check-team --to 01-check-team --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-check-team | HOME box 91's first row holds the six team members |

<!-- plans: 199c4ff33e40 -->
<!-- /generated -->

## When it stops

<!-- preflight: SV's plans state no pre-flight -->

- The six slots do not hold the team: `team_differs`. The log and the failure name each slot's
  read ("slot 1: Skeledirge (#0911 0.952, +0.310)"), then the members no slot holds and the
  slots that hold none of them (empty, unknown, another species or a second copy).
- A team member has no icon template (its living-dex slot read empty), a box does not open, or
  HOME does not reach its boxes: `home_team_check_failed`.
- Either way HOME is closed without saving; nothing was moved, so a rerun starts over.
- The run folder keeps the log, the wire log, and `failure.png`, the last frame of a failed run.

## Known limits

- A slot reads its species by its icon against the living dex's copy. A regional form, a gender
  with its own icon or a species with no template reads unknown; a shiny copy mostly still reads.
- Paging through the 35 living-dex boxes takes about a minute before box 91 is read.

## How it works

The team is `src/games/pokemon/sv/programs/home_team_check/team.json`, taken from
PokemonSimulation's `data/games/sv/battles/team.json` (the members' species only).
`Sv_home_team_check.Home_team_check_game` reads it and the options, and runs
`Pokemon_home.Team_check_session`.

The session opens HOME (`Home_launch`), harvests icon
templates from every living-dex box (`Icon_templates.harvest`), pages to the team's box, reads
slots 1 to 6 (`Icon_match`) and closes HOME. `Pokemon_home.Team_check` matches each slot's
species to a member not yet matched.
