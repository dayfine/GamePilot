# AutoStory

Plays Pokémon Sword and Shield from Switch HOME (fresh save) through the opening new-game wizard and initial story options.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Start on Switch HOME with no existing save for Pokémon Sword or Shield (use `gamepilot ctl delete-save shield` to wipe an existing save).
- Keep the console at 1080p (`native` viewport).
- `00.00-new-game` launches the game, picks language, look, and name, and clears Chairman Rose's opening cutscene into Postwick Home.
- `01.01-options-and-save` sets Text Speed to Fast, Battle Effects to Off, Battle Style to Set, Send to Boxes to Automatic, Give Nicknames to Don't Give, Autosave to Off, and Skip Movies to On, then saves manually.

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

Stops in the Postwick Home living room after `01.01-options-and-save` saves with story options configured. Additional story checkpoints through the Crown Tundra Max Lair follow in the plans PR.

<!-- preflight: SwSh's plans state no pre-flight -->

## Known limits

- English UI at 1080p (`native` viewport); tested on Pokémon Shield (Avery's Wedgehurst Station scene and Zamazenta in Slumbering Weald).
- Uses screen-observed endpoints (`dialog`, `fade_black`, `fade_white`, `battle_menu`, `station_menu`) and deterministic anchors (post-cutscene, doorway iris-wipe, station arrival) rather than an in-game minimap or grid reader.
- `--mode testing` only; each checkpoint saves at its end on pass unless `--no-save-after-pass` is passed.
