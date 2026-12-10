# AutoStory

Plays FireRed's story from a new game to Lavender Town's Pokemon Center: Oak's Lab and Squirtle,
the Boulder Badge, Mt. Moon, the Cascade Badge, Bill, the S.S. Anne, the Thunder Badge and Rock
Tunnel. Its checkpoints are the fork's FRLG AutoStory plans, ported one at a time.

So far only the checkpoints listed under "What happens" are here; the ones between them need
actions GamePilot does not have yet (see "Known limits"), so a run cannot yet go end to end.

<!-- generated:backends -->
Runs on: mGBA.
<!-- /generated -->

## Before you start

01.01-new-game starts a new game from the title screen of a game with no save: as the boy, with the
game's default name, and GREEN for the rival. 01.02-bedroom-save only closes what is open and sets
the options again (the fork's return from SID Helper).

<!-- generated:needs -->
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.autostory --from 01.01-new-game --to 08.02-route10-to-lavender --mode verification
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01.01-new-game | new game to the bedroom |
| 01.02-bedroom-save | after SID Helper: close the Trainer Card, save in the bedroom |
| 01.03-bedroom-to-pallet | bedroom to Pallet Town |
| 01.04-oak-to-lab | Oak stops the player and walks them to the lab |
| 01.05-to-squirtle | to Squirtle's ball, south of the table |
| 01.06-squirtle-and-rival | Squirtle, then the rival's battle |
| 02.02-parcel-to-pokedex | Oak's Parcel to the Pokedex |
| 03.01-viridian-forest | Viridian Forest to Pewter Center |
| 03.02-pewter-gym | Pewter Gym: Camper Liam, then Brock |
| 03.03-running-shoes | Pewter: the Running Shoes from Oak's aide |
| 04.01-route3-trainers | Pewter Center, then Route 3's trainers |
| 04.02-to-magikarp-salesman | Route 3 and 4 to the Magikarp salesman |
| 05.03-nugget-bridge-trainers | Nugget Bridge: Beat 5 trainers, return to Center |
| 05.05-nugget-bridge-rocket | Nugget Bridge: beat the Rocket |
| 05.06-route24-25-to-bill | Route 24 and 25 to Bill's Sea Cottage: Franklin, Kelsey, Nob and Haley |
| 05.07-bills-cottage | Bill's Sea Cottage: the Cell Separator and the S.S. Ticket |
| 05.08-route25-to-cerulean | Route 25's south path back to Cerulean's Pokemon Center |
| 05.10-cerulean-to-vermilion | The Cerulean Rocket, Route 5, the Underground Path and Route 6 to Vermilion's Pokemon Center: Jeff |
| 06.01-ss-anne | The S.S. Anne: the rival, HM01 Cut from the Captain, back to Vermilion's Pokemon Center |
| 08.02-route10-to-lavender | Route 10 south to Lavender Town's Pokemon Center |

<!-- plans: 76a1630f58fe -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01.01-new-game |  |
| 01.02-bedroom-save | at the start, PalletTown_PlayersHouse_2F |
| 01.03-bedroom-to-pallet | at the start, PalletTown_PlayersHouse_2F |
| 01.04-oak-to-lab | at the start, PalletTown |
| 01.05-to-squirtle | at the start, PalletTown_ProfessorOaksLab |
| 01.06-squirtle-and-rival | at the start, PalletTown_ProfessorOaksLab |
| 02.02-parcel-to-pokedex | at the start, ViridianCity_Mart |
| 03.01-viridian-forest | at the start, ViridianForest |
| 03.02-pewter-gym | at the start, PewterCity_PokemonCenter_1F |
| 03.03-running-shoes | at the start, PewterCity_Gym |
| 04.01-route3-trainers | at the start, PewterCity |
| 04.02-to-magikarp-salesman | at the start, Route3 |
| 05.03-nugget-bridge-trainers | at the start, CeruleanCity_PokemonCenter_1F |
| 05.05-nugget-bridge-rocket | at the start, CeruleanCity_PokemonCenter_1F |
| 05.06-route24-25-to-bill | at the start, Route24 |
| 05.07-bills-cottage | at the start, Route25_SeaCottage |
| 05.08-route25-to-cerulean | at the start, Route25 |
| 05.10-cerulean-to-vermilion | at the start, CeruleanCity_PokemonCenter_1F |
| 06.01-ss-anne | at the start, VermilionCity_PokemonCenter_1F |
| 08.02-route10-to-lavender | at the start, Route10 |
<!-- /generated -->

## Known limits

- Only part of the story is ported: the checkpoints between the listed ones need the Viridian shop,
  teaching moves, the Mt. Moon fossil, the Nugget Bridge 10x farm (`05.04`), the Vermilion Gym's
  trash cans, the fork's mart, grind and capture arguments, and the PC deposit of the gift.
- A step into a trainer's line takes one tile and does not watch for the trainer: the fork steps
  up to three tiles until the trainer sees the player (`trainer_line`), or waits for a trainer who
  looks around (`trainer_wait`).
- A `ready` event walks to its Pokemon Center tile and does nothing else; the fork first tries
  items for a status or low HP and goes to the nurse only when they cannot help.

## How it works

The plans are numbered to match the fork's AutoStory story data (`Programs/AutoStory/StoryData/`
on the fork's `frlg/lean` branch), with a short name added to each id. Each event keeps its id,
kind, args and declared end; the fork's notes are appended to its `why`. The end position is the
last tile the plan names.

GamePilot sorts a lettered checkpoint before the bare one (`05.02a` before `05.02`), the fork
after it, so any fork id with lettered parts gets an `a` when ported.

A `legs` event walks the tiles its plan gives ("north 3, east 4") rather than a planned route,
each leg pressed over FireRed's step rules (`Frlg_overworld.Fixed_legs`, the fork's
`fixed_route`); the fork's `taps` variant is not ported.

The fork's early plans play with a shorter Start menu (`before_pokemon`, `before_pokedex`). FireRed
here finds each Start menu row by its name, so those menus run like the full one.
