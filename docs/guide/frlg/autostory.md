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
- 3 free party slots (joining: rattata in 05.01-cerulean-catch-rattata, oddish in 05.09-route24-catch-oddish, pidgey in 08.03-lavender-to-celadon)
- a member knows cut (cut_tree)
- the cascade badge (cut_tree)
- money at least ¥5900 (all the purchases)
- nugget at least x1 (mart_sell)
- poke-ball at least x5 (capture)
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.autostory --from 01.01-new-game --to 08.03-lavender-to-celadon --mode verification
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
| 02.01-oaks-parcel | Route 1 to Viridian Mart: Oak's Parcel |
| 02.02-parcel-to-pokedex | Oak's Parcel to the Pokedex |
| 02.03-viridian-shopping-to-forest | Viridian shopping, then into Viridian Forest |
| 03.01-viridian-forest | Viridian Forest to Pewter Center |
| 03.02-pewter-gym | Pewter Gym: Camper Liam, then Brock |
| 03.03-running-shoes | Pewter: the Running Shoes from Oak's aide |
| 04.01-route3-trainers | Pewter Center, then Route 3's trainers |
| 04.02-to-magikarp-salesman | Route 3 and 4 to the Magikarp salesman |
| 04.03-after-magikarp-save | after Gift RNG: save with the Magikarp |
| 04.04-magikarp-to-box | Route 4 Center: the Magikarp into BOX 1 |
| 04.05-mt-moon-fossil | Mt. Moon: a Moon Stone, a Rocket, Miguel and the Helix Fossil |
| 04.06-mega-kick-to-cerulean | Route 4: Mega Kick from its tutor, then east to Cerulean's Pokemon Center |
| 05.01-cerulean-catch-rattata | Cerulean: Buy balls/potions, catch Rattata (Cut user), return to Center |
| 05.02-cerulean-grind-bite | Cerulean: Grind to Lv19 (Bite), return to Center |
| 05.02b-cerulean-gym-misty | Cerulean Gym: Beat Misty, return to Center, teach Water Pulse |
| 05.02c-cerulean-rival | Cerulean: Beat Rival, return to Center |
| 05.03-nugget-bridge-trainers | Nugget Bridge: Beat 5 trainers, return to Center |
| 05.04-nugget-bridge-farm | Nugget Bridge 10x farm: deposit lead, farm 10 Nuggets, withdraw lead |
| 05.05-nugget-bridge-rocket | Nugget Bridge: beat the Rocket |
| 05.06-route24-25-to-bill | Route 24 and 25 to Bill's Sea Cottage: Franklin, Kelsey, Nob and Haley |
| 05.07-bills-cottage | Bill's Sea Cottage: the Cell Separator and the S.S. Ticket |
| 05.08-route25-to-cerulean | Route 25's south path back to Cerulean's Pokemon Center |
| 05.09-route24-catch-oddish | Route 24's grass: an Oddish for Cut, then the Center |
| 05.10-cerulean-to-vermilion | The Cerulean Rocket, Route 5, the Underground Path and Route 6 to Vermilion's Pokemon Center: Jeff |
| 06.01-ss-anne | The S.S. Anne: the rival, HM01 Cut from the Captain, back to Vermilion's Pokemon Center |
| 06.02-vermilion-gym-puzzle | Vermilion Gym: Cut and Dig, the tree, Dwayne, Baily and Tucker, the trash cans |
| 06.03-route6-grind-to-surge | Route 6's grass until the lead is Lv31, then through the open beams to Lt. Surge |
| 06.04-vermilion-gym-surge | Vermilion Gym: Lt. Surge, the THUNDERBADGE, then the Center |
| 07.01-bike-voucher-and-bicycle | The BIKE VOUCHER from the Fan Club, back north to Cerulean, the BICYCLE, Repels and Escape Ropes |
| 07.02-route9-to-route10 | East over Route 9 to Route 10's Pokemon Center: the two trees, Alicia, Jeremy and Conner |
| 08.01-rock-tunnel | Through Rock Tunnel: Ashton, Winston, Martha, Allen, Lenny, Sofia, Dudley, Cooper and Dana |
| 08.02-route10-to-lavender | Route 10 south to Lavender Town's Pokemon Center |
| 08.03-lavender-to-celadon | Lavender Mart, then west over Route 8 on the Bicycle, the Underground Path, a Pidgey on Route 7, Celadon's Pokemon Center |

<!-- plans: 5217204d2401 -->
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
| 02.01-oaks-parcel | at the start, PalletTown_ProfessorOaksLab |
| 02.02-parcel-to-pokedex | at the start, ViridianCity_Mart |
| 02.03-viridian-shopping-to-forest | money at least ¥2000 (mart); at the start, PalletTown_ProfessorOaksLab |
| 03.01-viridian-forest | at the start, ViridianForest |
| 03.02-pewter-gym | at the start, PewterCity_PokemonCenter_1F |
| 03.03-running-shoes | at the start, PewterCity_Gym |
| 04.01-route3-trainers | at the start, PewterCity |
| 04.02-to-magikarp-salesman | at the start, Route3 |
| 04.03-after-magikarp-save | at the start, Route4_PokemonCenter_1F |
| 04.04-magikarp-to-box | at the start, Route4_PokemonCenter_1F |
| 04.05-mt-moon-fossil | at the start, Route4_PokemonCenter_1F |
| 04.06-mega-kick-to-cerulean | at the start, Route4 |
| 05.01-cerulean-catch-rattata | money at least ¥2500 (mart); at the start, CeruleanCity_PokemonCenter_1F |
| 05.02-cerulean-grind-bite | at the start, CeruleanCity_PokemonCenter_1F |
| 05.02b-cerulean-gym-misty | at the start, CeruleanCity_PokemonCenter_1F |
| 05.02c-cerulean-rival | at the start, CeruleanCity |
| 05.03-nugget-bridge-trainers | at the start, CeruleanCity_PokemonCenter_1F |
| 05.04-nugget-bridge-farm | at the start, CeruleanCity_PokemonCenter_1F |
| 05.05-nugget-bridge-rocket | at the start, CeruleanCity_PokemonCenter_1F |
| 05.06-route24-25-to-bill | at the start, Route24 |
| 05.07-bills-cottage | at the start, Route25_SeaCottage |
| 05.08-route25-to-cerulean | at the start, Route25 |
| 05.09-route24-catch-oddish | money at least ¥1400 (mart); at the start, CeruleanCity_PokemonCenter_1F |
| 05.10-cerulean-to-vermilion | at the start, CeruleanCity_PokemonCenter_1F |
| 06.01-ss-anne | money at least ¥13000 (mart); nugget at least x1 (mart_sell); at the start, VermilionCity_PokemonCenter_1F |
| 06.02-vermilion-gym-puzzle | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, VermilionCity_PokemonCenter_1F |
| 06.03-route6-grind-to-surge | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, VermilionCity_PokemonCenter_1F |
| 06.04-vermilion-gym-surge | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, VermilionCity_Gym |
| 07.01-bike-voucher-and-bicycle | a member knows cut (cut_tree); the cascade badge (cut_tree); money at least ¥2850 (mart); at the start, VermilionCity_PokemonCenter_1F |
| 07.02-route9-to-route10 | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, CeruleanCity_PokemonCenter_1F |
| 08.01-rock-tunnel | a member knows cut (cut_tree); the cascade badge (cut_tree); repel at least x4 (use_item); at the start, Route10_PokemonCenter_1F |
| 08.02-route10-to-lavender | at the start, Route10 |
| 08.03-lavender-to-celadon | money at least ¥6000 (mart); poke-ball at least x5 (capture); at the start, LavenderTown_PokemonCenter_1F |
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
