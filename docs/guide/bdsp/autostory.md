# AutoStory

Will play Brilliant Diamond and Shining Pearl's story from a new game: the bedroom, Barry's house,
Route 201, Lake Verity and the starter, then back through Twinleaf to Sandgem and the Pokedex. Its
checkpoints are the fork's BDSP AutoStory plans, ported one at a time.

It cannot run on a console yet: no runner drives BDSP's grid walks, its scenes or its own actions
(the starter's briefcase). What the plans hold today is checked in tests: every walk is planned on
PokemonSimulation's BDSP maps, the same maps the fork walked.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

<!-- needs: BDSP's plans state no needs -->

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

- No console runner: `gamepilot run bdsp.autostory` stops before the console moves.
- The walks are planned on the maps, not walked on a simulated console or the Switch: a door, a
  stairway or a scene's end is where the plan declares it, not where a walk found it.
- 00.00's new game, 00.02's briefcase, starter and Starly battle, and every scene are only listed.
