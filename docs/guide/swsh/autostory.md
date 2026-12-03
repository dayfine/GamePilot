# AutoStory

Plays Pokémon Sword and Shield through the early story to the Crown Tundra Max Lair.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Start a new English save of Pokémon Sword or Shield (with the Expansion Pass / Crown Pass active on the console), clear Chairman Rose's opening cutscene, and stand in the Postwick Home living room with free movement.
- Keep the console at 1080p (`native` viewport).
- `01.01-options-and-save` sets Text Speed to Fast, Battle Effects to Off, Battle Style to Set, Send to Boxes to Automatic, Give Nicknames to Don't Give, Autosave to Off, and Skip Movies to On, then saves manually.

<!-- needs: SwSh's plans state no needs -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run swsh.autostory --from 01.01-options-and-save --to 01.01-options-and-save --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01.01-options-and-save | Set story options and make the first manual save |

<!-- plans: 170782b95ac5 -->
<!-- /generated -->

## When it stops

Stops inside the Crown Tundra Max Lair right in front of the Dynamax Adventure Scientist, with the game saved.

<!-- preflight: SwSh's plans state no pre-flight -->

## Known limits

- English UI at 1080p (`native` viewport); tested on Pokémon Shield (Avery's Wedgehurst Station scene and Zamazenta in Slumbering Weald).
- Uses screen-observed endpoints (`dialog`, `fade_black`, `fade_white`, `battle_menu`, `station_menu`) and deterministic anchors (post-cutscene, doorway iris-wipe, station arrival) rather than an in-game minimap or grid reader.
- Supports `--mode testing` (once per checkpoint) and `--mode verification` (3 trials by default, reloading the in-game save from HOME between trials); each checkpoint saves at its end on the final passing trial unless `--no-save-after-pass` is passed.
