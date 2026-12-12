# Egg RNG

Hatches a shiny egg from the Four Island Day Care by timing the game's random numbers, as the
PA/CC fork's Egg RNG does. An egg's PID is made in two halves: the low half on the step that rolls
for an egg (the held advance), the high half when the Day Care man hands it over (the pickup
advance). The program searches the seed table for the soonest pair that makes a shiny egg for your
trainer IDs, then times each half from its own save.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Leave both parents at the Day Care lady on Four Island (a shiny Ditto and one of your Pokémon
make an egg of the other's species) and save right there, facing her, without taking a step.
Have a Max Repel on the Items pocket's second row, the Bicycle registered on Select, two free
party slots, and your options on **Mono** sound and **Help** button mode. On the Switch, pass
`--console ID` so the console's calibration applies.

<!-- generated:needs -->
<!-- /generated -->

## Running it

`01-egg-prep` uses the Max Repel and paces the house until it wears off, plus four steps: 254
steps since the drop-off, saved. `02-egg-held` resets and times the 255th step, walks out to the
Day Care man, and saves with the egg held. `03-egg-pickup` resets, takes the egg on the timed
YES, rides until it hatches and checks the Summary star; a plain one resets.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `attempts` | 1 to 99 | optional | pickup attempts, each a reset, the timed egg and its hatch (default: the plan's) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.egg_rng --from 01-egg-prep --to 03-egg-pickup --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.egg_rng --from 01-egg-prep --to 03-egg-pickup --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.egg_rng --from 01-egg-prep --to 03-egg-pickup
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-egg-prep | In the Four Island Day Care house just after the second parent is dropped off: a Max Repel, 254 steps counted by its end, saved one step short of the egg roll |
| 02-egg-held | From the 254-step save: hard reset timed so the next step rolls the egg's PID low half at the held advance, out of the house to the Day Care man, saved |
| 03-egg-pickup | Facing the Four Island Day Care man with the egg held: hard reset timed to take the egg at the pickup advance, hatched on the bike, summary star check |

<!-- plans: 129378f58498 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-egg-prep |  |
| 02-egg-held |  |
| 03-egg-pickup | at the start, FourIsland |
<!-- /generated -->

## Known limits

- The held step is not checked. The fork catches a pond Pokémon to learn the seed it hit and
  reads the hatched egg's stats before it saves the held frame; GamePilot does not yet, so if
  `03-egg-pickup` finds no shiny after many attempts, `02` probably missed: drop the parents off
  again and start over from `01`.
- Each pickup attempt hatches its egg, which takes minutes on the bike.
- Not run on a console or mGBA yet; the house walks are the fork's blind timings.

