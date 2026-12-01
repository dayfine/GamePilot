# Scarlet and Violet AutoStory

AutoStory plays the Scarlet and Violet story on one save. Each checkpoint follows a section of the route and reports where the run stopped.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

00.00-new-game starts on the Switch HOME with no Violet save, Violet among HOME's first eight tiles. Violet has no save until after the opening, so closing the game is enough to start over. It closes the running game, finds Violet's tile by its HOME title, and starts it. On the language list it picks the language, picks the look, types the name on the Switch keyboard and confirms Ready!. It ends as the opening movie starts, which is where 00.01-opening-movie begins.

Violet's tile is found by HOME's title in Traditional Chinese (紫), as console A shows it. A console with HOME in another language needs its own title template. The name is typed on the keyboard's Latin page, so the languages are English, Spanish, French, German and Italian. Japanese, Korean and Chinese are refused before any press.

01.01-options starts in the bedroom with free control, where 00.01-opening-movie ends, with the game in English. It saves first, as the fork does at each tutorial checkpoint. Then it opens Options and sets text speed Fast, skip move learning On, send to boxes Automatic, give nicknames Off, camera support Off, autosave Off, show nicknames Don't show, skip cutscenes On and helping functions Off. The rest keep their defaults and the volumes are left alone. Autosave Off means later checkpoints restart from that save.

To run 00.01-opening-movie alone, start during the opening movie, or while the seated player’s left-stick prompt is visible. The program assumes you prepared that start. It can recognize Switch system screens, but cannot distinguish another in-game scene before it starts pressing A.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `language` | en \| es-ES \| fr \| de \| it \| ja \| ko \| zh-Hans \| zh-Hant | optional | the language picked on the new game's list, by tag |
| `look` | 1 to 8 | optional | the look: 1 to 4 along the picker's top row, 5 to 8 the bottom |
| `name` | text | optional | the player's name, typed on the Switch keyboard |
<!-- /generated -->

A key not given keeps 00.00-new-game's plan's arg (English, look 1, "Kosmos").

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run sv.autostory --from 00.00-new-game --to 01.01-options --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

Use the full program ID `sv.autostory`. The opening precedes the first save. To repeat it, start again from 00.00-new-game, which closes the game and makes a new one.

For an offline run, give the Switch backend a video file. GamePilot uses its fake controller and records the same checkpoint events and wire log.

```sh
gamepilot run sv.autostory --mode testing --backend switch --replay opening.mkv
```

To check a recorded attempt offline, run the following from the repository root, replacing `RUN/wire.jsonl` with the log from the checkpoint’s run folder.

```sh
(cd src && opam exec -- dune build bin/gamepilot.exe)
src/_build/default/bin/gamepilot.exe replay checkpoint RUN/wire.jsonl \
  src/games/pokemon/sv/programs/autostory/plans/00.01-opening-movie.plan.json
```

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00.00-new-game | A new game from HOME to the opening movie |
| 00.01-opening-movie | Stand up and walk left in the bedroom |
| 01.01-options | Save, then set the options |

<!-- plans: 80243bc6b881 -->
<!-- /generated -->

## When it stops

01.01-options stops when the main menu, the Options cursor's row, a row's value or the save prompts are not read in time. It stops, for instance, when a row's value is still not read after three presses of Right. It never confirms Options with a row it could not read.

If the stick prompt fails to appear within four minutes, the checkpoint stops pressing A. If the prompt remains after the stand-up input, the checkpoint stops before walking left. The final left walk is timed. Its position still needs visual confirmation. The opening has passed synthetic video tests on GamePilot’s fake controller. Console qualification is pending.

## How it works

01.01-options follows PA checkpoint 001 in `PokemonSV_AutoStory_Segment_01.cpp`. The fork reads each Options row by text recognition. GamePilot instead matches the highlighted row's name and value against picture templates of their dark text, cut from console A in English. A new save asks two more questions after skip cutscenes is turned on: a warning, then "Are you sure you want to skip cutscenes?". The checkpoint answers Yes, as the fork does.

The opening follows PA checkpoint 000 in `PokemonSV_AutoStory_Segment_00.cpp`. The reader matches the fork’s white stick glyph in the bedroom prompt box for 250 ms. GamePilot also watches for the glyph to disappear before sending the left walk.
