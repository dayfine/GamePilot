# Dex Evolutions

Evolves a single Pokemon in your party from anywhere in the overworld, using either Rare Candies
(fed one at a time until it evolves, declining any newly offered moves) or an evolution stone.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save anywhere in the overworld with the target Pokemon in the chosen party slot (`--options slot=N`, default `1`).
- Carry Rare Candies (for `--options item=rare-candy`) or the chosen evolution stone (`fire-stone`, `water-stone`, `thunder-stone`, `leaf-stone`, `moon-stone`, or `sun-stone`) in your bag.

<!-- generated:needs -->
- rare-candy at least x1 (evolve_member)
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `slot` | 1 to 6 | default `1` | party slot of the Pokemon to evolve (1-6) |
| `item` | rare-candy \| fire-stone \| water-stone \| thunder-stone \| leaf-stone \| moon-stone \| sun-stone | default `rare-candy` | rare-candy (feed until evolution) or an evolution stone |
| `evolutions` | 1 to 2 | default `1` | evolutions to reach when using rare-candy (1 or 2) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.dex_evolutions --from 01-evolve --to 01-evolve --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.dex_evolutions --from 01-evolve --to 01-evolve --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.dex_evolutions --from 01-evolve --to 01-evolve
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-evolve | From anywhere in the overworld: evolve the chosen party slot with Rare Candies (until evolution) or an evolution stone |

<!-- plans: 2d0df0a1ba2f -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-evolve | rare-candy at least x1 (evolve_member) |
<!-- /generated -->

## Known limits

- New moves offered during candy leveling (when the Pokemon already knows four moves) are always declined.
- For Rare Candy evolutions, feeding stops after 60 candies if the requested number of evolutions has not been reached.
