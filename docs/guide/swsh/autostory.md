# AutoStory

Plays Pokémon Sword and Shield through the early story to the Crown Tundra Max Lair.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- `00.00-new-game` starts on the Switch HOME menu with no Sword or Shield save (delete any existing save first), with Pokémon Shield on tile 1. It launches the game, picks language, look, and trainer name, confirms Yes, clears Chairman Rose's opening cutscene, and saves in the Postwick Home living room.
- To start at `01.01-options-and-save` instead, begin in the Postwick Home living room with free movement on a new English save (with the Expansion Pass / Crown Pass active on the console).
- Keep the console at 1080p (`native` viewport).
- `01.01-options-and-save` sets Text Speed to Fast, Battle Effects to Off, Battle Style to Set, Send to Boxes to Automatic, Give Nicknames to Don't Give, Autosave to Off, and Skip Movies to On, then saves manually.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `language` | en \| es \| fr \| de \| it \| ja-hira \| ja \| ko \| zh-hans \| zh-hant | optional | the game's language, by tag, picked on 00.00-new-game's language grid |
| `look` | 1 to 8 | optional | the look: 1 to 4 along the picker's top row, 5 to 8 the bottom |
| `name` | text | optional | the player's name, typed on the Switch keyboard |
<!-- /generated -->

A key not given keeps `00.00-new-game`'s plan arg (English, look 1, `"Shield"`).

<!-- needs: SwSh's plans state no needs -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run swsh.autostory --from 00.00-new-game --to 01.01-options-and-save --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00.00-new-game | Start a new game from HOME through Chairman Rose's intro |
| 01.01-options-and-save | Set story options and make the first manual save |

<!-- plans: 533c1275bbce -->
<!-- /generated -->

## When it stops

Stops inside the Crown Tundra Max Lair right in front of the Dynamax Adventure Scientist, with the game saved.

<!-- preflight: SwSh's plans state no pre-flight -->

## Known limits

- English UI at 1080p (`native` viewport); tested on Pokémon Shield (Avery's Wedgehurst Station scene and Zamazenta in Slumbering Weald).
- Uses screen-observed endpoints (`dialog`, `fade_black`, `fade_white`, `battle_menu`, `station_menu`) and deterministic anchors (post-cutscene, doorway iris-wipe, station arrival) rather than an in-game minimap or grid reader.
- Supports `--mode testing` (once per checkpoint) and `--mode verification` (3 trials by default, reloading the in-game save from HOME between trials); each checkpoint saves at its end on the final passing trial unless `--no-save-after-pass` is passed.
