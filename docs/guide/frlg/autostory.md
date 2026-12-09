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

00.01a starts a new game from the title screen of a game with no save: as the boy, with the
game's default name, and GREEN for the rival. 00.01b only closes what is open and sets the options
again (the fork's return from SID Helper).

<!-- generated:needs -->
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.autostory --from 00.01a --to 00.29 --mode verification
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00.01a | new game to the bedroom |
| 00.01b | after SID Helper: close the Trainer Card, save in the bedroom |
| 00.02 | bedroom to Pallet Town |
| 00.03 | Oak stops the player and walks them to the lab |
| 00.04a | to Squirtle's ball, south of the table |
| 00.04b | Squirtle, then the rival's battle |
| 00.06 | Oak's Parcel to the Pokedex |
| 00.08 | Viridian Forest to Pewter Center |
| 00.09 | Pewter Gym: Camper Liam, then Brock |
| 00.10 | Pewter: the Running Shoes from Oak's aide |
| 00.11 | Pewter Center, then Route 3's trainers |
| 00.12a | Route 3 and 4 to the Magikarp salesman |
| 00.16 | Nugget Bridge: the nurse, five trainers and the Rocket |
| 00.17 | Route 24 and 25 to Bill's Sea Cottage: Franklin, Kelsey, Nob and Haley |
| 00.18 | Bill's Sea Cottage: the Cell Separator and the S.S. Ticket |
| 00.19 | Route 25's south path back to Cerulean's Pokemon Center |
| 00.21 | The Cerulean Rocket, Route 5, the Underground Path and Route 6 to Vermilion's Pokemon Center: Jeff |
| 00.22 | The S.S. Anne: the rival, HM01 Cut from the Captain, back to Vermilion's Pokemon Center |
| 00.29 | Route 10 south to Lavender Town's Pokemon Center |

<!-- plans: 877e9ccd47b1 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 00.01a |  |
| 00.01b | at the start, PalletTown_PlayersHouse_2F |
| 00.02 | at the start, PalletTown_PlayersHouse_2F |
| 00.03 | at the start, PalletTown |
| 00.04a | at the start, PalletTown_ProfessorOaksLab |
| 00.04b | at the start, PalletTown_ProfessorOaksLab |
| 00.06 | at the start, ViridianCity_Mart |
| 00.08 | at the start, ViridianForest |
| 00.09 | at the start, PewterCity_PokemonCenter_1F |
| 00.10 | at the start, PewterCity_Gym |
| 00.11 | at the start, PewterCity |
| 00.12a | at the start, Route3 |
| 00.16 | at the start, CeruleanCity |
| 00.17 | at the start, Route24 |
| 00.18 | at the start, Route25_SeaCottage |
| 00.19 | at the start, Route25 |
| 00.21 | at the start, CeruleanCity_PokemonCenter_1F |
| 00.22 | at the start, VermilionCity_PokemonCenter_1F |
| 00.29 | at the start, Route10 |
<!-- /generated -->

## Known limits

- Only part of the story is ported: the checkpoints between the listed ones need the Viridian shop, teaching moves, the Mt. Moon fossil, the Vermilion Gym's
  trash cans, the fork's mart, grind and capture arguments, and the PC deposit of the gift.
- A step into a trainer's line takes one tile and does not watch for the trainer: the fork steps
  up to three tiles until the trainer sees the player (`trainer_line`), or waits for a trainer who
  looks around (`trainer_wait`).
- A `ready` event walks to its Pokemon Center tile and does nothing else; the fork first tries
  items for a status or low HP and goes to the nurse only when they cannot help.

## How it works

The plans come from PokemonSimulation's `data/story/frlg-authored/frlg-00.*.plan.json`, the fork's
AutoStory story data (its C++ is `Programs/AutoStory/` on the fork's `frlg/lean` branch). Each
event keeps its id, kind, args and declared end; the fork's notes are appended to its `why`, and
the fork's sections are listed in the plan's `metadata.notes`. The end position is the last tile
the plan names.

GamePilot sorts a lettered checkpoint before the bare one (`cp-05a` before
`cp-05`), the fork after it, so a fork id with lettered parts gets an `a`: the fork's 00.04 is
00.04a here, before 00.04b.

A `legs` event walks the tiles its plan gives ("north 3, east 4") rather than a planned route,
each leg pressed over FireRed's step rules (`Frlg_overworld.Fixed_legs`, the fork's
`fixed_route`); the fork's `taps` variant is not ported.

The fork's early plans play with a shorter Start menu (`before_pokemon`, `before_pokedex`). FireRed
here finds each Start menu row by its name, so those menus run like the full one.
