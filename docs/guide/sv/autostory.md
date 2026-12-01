# Scarlet and Violet AutoStory

AutoStory plays the Scarlet and Violet story on one save. Each checkpoint follows a section of the route and reports where the run stopped.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

For the opening checkpoint, use a fresh save after confirming the character’s name and appearance. Start during the opening movie, or while the seated player’s left-stick prompt is visible. The program assumes you prepared that start. It can recognize Switch system screens, but cannot distinguish another in-game scene before it starts pressing A.

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run sv.autostory --from 00.01-opening-movie --to 00.01-opening-movie --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

Use the full program ID `sv.autostory`. The opening precedes the first save. To repeat it, prepare a fresh start for each trial.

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
| 00.01-opening-movie | Stand up and walk left in the bedroom |

<!-- plans: f2bc74fee395 -->
<!-- /generated -->

## When it stops

If the stick prompt fails to appear within four minutes, the checkpoint stops pressing A. If the prompt remains after the stand-up input, the checkpoint stops before walking left. The final left walk is timed. Its position still needs visual confirmation. The opening has passed synthetic video tests on GamePilot’s fake controller. Console qualification is pending.

## How it works

The opening follows PA checkpoint 000 in `PokemonSV_AutoStory_Segment_00.cpp`. The reader matches the fork’s white stick glyph in the bedroom prompt box for 250 ms. GamePilot also watches for the glyph to disappear before sending the left walk.
