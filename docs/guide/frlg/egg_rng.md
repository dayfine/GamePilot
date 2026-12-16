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
Have the Bicycle registered on Select, two free party slots, and your options on **Mono** sound
and **Help** button mode. On the Switch, pass `--console ID` so the console's calibration applies.

<!-- generated:needs -->
- squirtle in the party (pc_deposit)
- wooper in the party (pc_deposit)
- squirtle holds no Mail (pc_deposit)
- wooper holds no Mail (pc_deposit)
<!-- /generated -->

## Running it

`01-egg-prep` walks 254 steps inside the house, each leg ended by a wall so no Max Repel is
needed, and saves one step above the door mat. `02-egg-held` resets, times the step onto the mat
(the 255th, which rolls the egg), walks out and looks for the Day Care man by the grass: no man, no
egg, and it resets. With an egg it learns the seed from a pond catch, hatches test eggs, and saves
by the man once one has shown the held frame hit on the target seed.

`03-egg-pickup` resets, takes the egg on the timed YES, catches a pond Pokémon to learn the seed
(another seed resets), rides until the egg hatches and checks the Summary star. A plain one's stats
are searched for the pickup advance it hit, and the next reset is timed from those hits; the run
stops on a shiny, or as a failure when the hit is the target yet not shiny.

`04-egg-deposit` starts outside the Four Island Center after the hatch: it puts the shiny in its
living-dex slot and the two pond catches (the needs above: the hatched Squirtle and the Wooper
`03` leaves in the party) in box 4, then walks back out.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `attempts` | 1 to 99 | optional | pickup attempts, each a reset, the timed egg and its hatch (default: the plan's) |
| `held_save` | yes \| no | optional | the held phase saves on the commit rule (yes, the default) or only logs it (no: a first console test that keeps the save) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.egg_rng --from 01-egg-prep --to 04-egg-deposit --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.egg_rng --from 01-egg-prep --to 04-egg-deposit --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.egg_rng --from 01-egg-prep --to 04-egg-deposit
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-egg-prep | Across the Four Island Day Care lady's counter just after the second parent is dropped off: 254 wall-stopped steps inside the house, saved at (4, 6) one Down short of the egg roll |
| 02-egg-held | From the 254-step save: hard reset timed so the Down onto the mat rolls the egg's PID low half at the held advance, the man checked for an egg, saved on the fork's commit rule |
| 03-egg-pickup | Facing the Four Island Day Care man with the egg held: hard reset timed to take the egg at the pickup advance, hatched on the bike, summary star check |
| 04-egg-deposit | Outside the Four Island Center after the hatch: the shiny to its living-dex slot, the pond catches to box 4, back outdoors |

<!-- plans: 61c37c9e4182 -->
<!-- /generated -->

The watch page's `phase` counter names the step under way as `<step>/<count> <name>`, the step's number within its plan,
e.g. `7/8 hatch ride`. A step a run does not need is skipped.

- Phase 2, held (`02-egg-held`): 1 reset (the timed boot, to the step that rolls the egg),
  2 step out of the house, 3 egg check (does the man have one), 4 pond seed check (and
  back to the man), 5 save (only on the commit rule: an earlier hit and the target seed), 6
  test egg pickup (untimed), 7 hatch ride, 8 egg search (Summary, Rare Candies, search).
- Phase 3, pickup (`03-egg-pickup`): 1 reset (the timed boot from the save), 2 timed pickup
  (the YES; shown once the timed presses end), 3 pond seed check (and back to the man), 4
  hatch ride, 5 star check, 6 save (a shiny: the save after the pass), 7 egg search (not
  shiny).

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-egg-prep |  |
| 02-egg-held |  |
| 03-egg-pickup | at the start, FourIsland |
| 04-egg-deposit | squirtle in the party (pc_deposit); wooper in the party (pc_deposit); squirtle holds no Mail (pc_deposit); wooper holds no Mail (pc_deposit); at the start, FourIsland |
<!-- /generated -->

## Known limits

- `02-egg-held` hatches a test egg after its commit save, then soft resets to that save, so the
  save after the pass keeps the commit. With `held_save=no` it ends on `01`'s save instead: run
  it with `--no-save-after-pass`.
- Each pickup attempt hatches its egg, which takes minutes on the bike.
- Not run on a console or mGBA yet; the house walk's timings are measured walking speeds.

