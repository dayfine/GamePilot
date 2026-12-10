# AutoStory

Plays Brilliant Diamond and Shining Pearl's story from a new game, checkpoint by checkpoint. Its
checkpoints are the fork's BDSP AutoStory plans; every walk in them is planned on PokemonSimulation's
BDSP maps, the same maps the fork walked.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

<!-- needs: BDSP's plans state no needs -->

## Options

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `starter` | turtwig \| chimchar \| piplup | default `chimchar` | The starter picked from Rowan's briefcase at Lake Verity. |
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# no console runner yet: the plans' walks, planned on BDSP's maps
cd src && opam exec -- dune build @games/pokemon/bdsp/overworld/test/runtest
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00.00 | New game: the intro and the settings |
| 00.01 | Bedroom to the Verity Lakefront |
| 00.02 | Lake Verity: the starter and the Starly battle |
| 00.03 | Back to Sandgem: Rowan, Dawn and the Pokedex |

<!-- plans: b22a5791f4c2 -->
<!-- /generated -->

## When it stops

<!-- preflight: BDSP's plans state no pre-flight -->

## Known limits

- No console runner yet: nothing drives BDSP's grid walks, its scenes or its own actions (the
  starter's briefcase), so `gamepilot run bdsp.autostory` stops with that error before the console
  moves. The program is registered so its plans are decoded and planned in CI and its guide is
  checked.
- The walks are planned on the maps, not walked on a simulated console or the Switch: a door, a
  stairway or a scene's end is where the plan declares it, not where a walk found it.
- 00.00's new game, 00.02's briefcase, starter and Starly battle, and every scene are only listed.
