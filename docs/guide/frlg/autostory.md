# AutoStory

Plays FireRed's story from a new game through the Champion and the Hall of Fame. Its checkpoints
are ported from the fork's FRLG AutoStory plans.

The default route picks Squirtle; Charmander and Bulbasaur are supported via `--options starter=...`.
With `--options use_mail_glitch=true` (the default), the run uses the Celadon Mail Glitch and a
Lv 100 Lapras after the Safari Zone (pass `use_mail_glitch=false` with Squirtle for the glitchless
Blastoise route).

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

01.01-new-game starts a new game from the title screen of a game with no save: as the boy, with the
game's default name, and GREEN for the rival. 01.02-bedroom-save only closes what is open and sets
the options again (the fork's return from SID Helper).

### A shiny starter on the Switch

On the Switch, two options make the start a shiny one, as the fork's SID Helper and Starter RNG
did by hand between its AutoStory runs. They work only on the Switch, whose timing they are
calibrated for; on mGBA leave them off:

- `--options sid_finder=true`: once the first new game has saved in the bedroom with FAST text,
  the run starts a NEW GAME over that save (a new game keeps the save's options, and the SID
  Finder's blind presses need FAST text, which a cartridge with no save cannot have).
- It then runs the SID Finder ([SID Finder](sid_finder.md)) from the player's keyboard: it presses
  OK on its own timing, reads the TID off the Trainer Card and keeps it, with the SID of the
  target advance, as this console's ids in `trainer_ids.json` (under `consoles`).
- `--options starter_rng=true`: from the save in front of the starter's ball, the run uses Gift RNG
  ([Gift RNG](gift_rng.md)) on the console's ids (`--options tid=… sid=…` win over the file), and
  saves the shiny before the rival's battle, which then only needs a step south past the rival.

With `--options game=leafgreen` the run opens LeafGreen's tile and Gift RNG uses its seed table.
Both need `--console ID` (the ids and the RNG calibration are per console). Without them the story is
the same as before.

### A shiny Snorlax on the Switch

By default the story wakes Route 16's Snorlax and runs from it. With `--options snorlax_rng=true` it
sells 3 Nuggets, buys 30 Great Balls in Lavender Town, saves in front of the Snorlax and times the
Poke Flute for a shiny one ([Static RNG](static_rng.md)). A miss resets to that save. No shiny has
been caught this way yet: the Snorlax can heal with Rest, use Yawn and beat a weak team.

Before you turn it on:

- Leave a party slot free, and have 3 Nuggets and at least $3,500: the balls cost
  $3,000 more than the Nuggets bring, and the Safari Zone's entry after them is $500.
- With Bulbasaur as the starter, Venusaur must be in slot 1, at Lv 42 or lower, with Tackle, Razor
  Leaf, Leech Seed and Vine Whip in that order. It weakens the Snorlax first; the other starters
  only throw balls.
- The sale leaves less money for the League, which may then skip its Full Restores.

<!-- generated:needs -->
- no existing save (starts a new game from the title screen)
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `starter` | bulbasaur \| charmander \| squirtle | default `squirtle` | starter picked from Oak's table (squirtle is the default) |
| `use_mail_glitch` | true \| false | default `true` | use Mail Glitch + Lv 100 Lapras carry after Safari Zone (default true; false allowed for squirtle) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME and its RNG seed table |
| `player_name` | text | optional | the player's name, typed at the new game's keyboard (up to 7 characters); the game's default without it |
| `gender` | boy \| girl | default `boy` | the player character picked in Oak's intro: boy or girl (boy is the default) |
| `fossil` | helix \| dome | default `helix` | the Mt. Moon fossil taken in 04.05c: helix (Omanyte) or dome (Kabuto) |
| `pre_brock_catches` | 0 to 2 | default `0` | wild Pokemon to catch in Viridian Forest before Pewter Gym (0 to 2, default 0; buys 4 extra Poke Balls in Viridian Mart when non-zero) |
| `sid_finder` | true \| false | default `false` | true: 01.02b starts a new game over the first save and the SID Finder times the IDs, keeping the TID and the target's SID for the console. Switch only: mGBA has no console timing to aim with |
| `starter_rng` | true \| false | default `false` | true: 01.05b takes a shiny starter by Gift RNG on the console's TID/SID. Switch only |
| `snorlax_rng` | true \| false | default `false` | true: 11.01b catches Route 16's Snorlax shiny by Static RNG on the console's TID/SID, with Great Balls 11.01a buys; false: it runs from it. Switch only |
| `target_advances` | 2275 to 99999 | default `3001` | the advance the trainer IDs are drawn at; odd. Arbitrary unless you aim for a given TID/SID pair |
| `candidates` | 1 to 11 | default `5` | how many SIDs to list around the target |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back, except for a catch kept by keep_plain (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

From 10.01 on, the plans fly: give `--options fly_slot=N`, the party slot of the member that knows
Fly, with the commands below.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.autostory --from 01.01-new-game --to 20.06-league-champion-hof --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.autostory --from 01.01-new-game --to 20.06-league-champion-hof --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.autostory --from 01.01-new-game --to 20.06-league-champion-hof
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01.01-new-game | new game to the bedroom |
| 01.02-bedroom-save | after SID Helper: close the Trainer Card, save in the bedroom |
| 01.02b-sid-finder | SID Finder: a new game over the first save, its IDs timed |
| 01.03-bedroom-to-pallet | bedroom to Pallet Town |
| 01.04-oak-to-lab | Oak stops the player and walks them to the lab |
| 01.05-to-starter | to the starter's ball, south of the table |
| 01.05b-starter-rng | Starter RNG: the shiny starter from its ball |
| 01.06-starter-and-rival | starter, then the rival's battle |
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
| 04.05-mt-moon-1f | Mt. Moon 1F: through to the Moon Stone |
| 04.05b-mt-moon-b2f | Mt. Moon: down to B2F, past the Grunt at (37, 21) |
| 04.05c-mt-moon-fossil | Mt. Moon B2F: a Rocket, Miguel and a fossil |
| 04.06-mega-kick-to-cerulean | Route 4: Mega Kick from its tutor, then east to Cerulean's Pokemon Center |
| 05.01-cerulean-catch-rattata | Cerulean: Buy balls/potions, catch Rattata (Cut user), return to Center |
| 05.02-cerulean-grind-bite | Cerulean: Grind to Lv19 (Bite), return to Center |
| 05.02b-cerulean-gym-misty | Cerulean Gym: Beat Misty, return to Center, teach Water Pulse |
| 05.02c-route4-razor-leaf | Route 4: Ivysaur to Lv22 for Razor Leaf, healed, back below the rival |
| 05.02d-cerulean-rival | Cerulean: Beat Rival, return to Center |
| 05.03-nugget-bridge-trainers | Nugget Bridge: Beat 5 trainers, return to Center |
| 05.04-nugget-bridge-farm | Nugget Bridge 10x farm: deposit lead, farm 10 Nuggets, withdraw lead |
| 05.05-nugget-bridge-rocket | Nugget Bridge: beat the Rocket |
| 05.06-route24-25-to-bill | Route 24 and 25 to Bill's Sea Cottage: Franklin, Kelsey, Nob and Haley |
| 05.07-bills-cottage | Bill's Sea Cottage: the Cell Separator and the S.S. Ticket |
| 05.08-route25-to-cerulean | Route 25's south path back to Cerulean's Pokemon Center |
| 05.10-cerulean-to-vermilion | The Cerulean Rocket, Route 5, the Underground Path and Route 6 to Vermilion's Pokemon Center: Jeff |
| 06.01-ss-anne | The S.S. Anne: supplies, ticket check, and 2F to the rival |
| 06.01a-ss-anne-rival-and-cut | The S.S. Anne: the rival, HM01 Cut from the Captain, back to Vermilion's Pokemon Center |
| 06.02-vermilion-gym-puzzle | Vermilion Gym: Cut and Dig, the tree, Dwayne, Baily and Tucker, the trash cans |
| 06.03-route6-grind-to-surge | Route 6's grass until the lead is Lv31, then through the open beams to Lt. Surge |
| 06.04-vermilion-gym-surge | Vermilion Gym: Lt. Surge, the THUNDERBADGE, then the Center |
| 07.01-bike-voucher-and-bicycle | The BIKE VOUCHER from the Fan Club, back north to Cerulean, the BICYCLE, Repels and Escape Ropes |
| 07.02-route9-to-route10 | East over Route 9 to Route 10's Pokemon Center: the two trees, Alicia, Jeremy and Conner |
| 08.01a-route10-to-rock-tunnel-b1f | Into Rock Tunnel: Ashton, and down the first ladder |
| 08.01b-rock-tunnel-b1f-south | Rock Tunnel B1F, south side: Winston, Martha and Allen |
| 08.01c-rock-tunnel-1f-west | Rock Tunnel 1F, west side: Lenny |
| 08.01d-rock-tunnel-b1f-west | Rock Tunnel B1F, west side: Sofia and Dudley, past Cooper |
| 08.01e-rock-tunnel-to-route10-south | Rock Tunnel 1F, east side: Dana, and out to Route 10 |
| 08.02-route10-to-lavender | Route 10 south to Lavender Town's Pokemon Center |
| 08.03-lavender-to-celadon | Lavender Mart, then west over Route 8 on the Bicycle, the Underground Path, a Pidgey on Route 7, Celadon's Pokemon Center |
| 09.01-celadon-hideout-lift-key | Celadon Game Corner and the Rocket Hideout down to B4F: the poster guard, the Lift Key Grunt, the LIFT KEY and B3F's Rare Candy |
| 09.02-hideout-giovanni-silph-scope | Rocket Hideout: B2F arrows, Moon Stone, and lift to B4F |
| 09.02a-hideout-b4f-giovanni | Rocket Hideout B4F: door guards, Giovanni, Silph Scope, and Escape Rope out |
| 09.03-celadon-mansion-tea-and-eevee | Celadon Mansion: the TEA on 1F, then the roof room, saved facing the Eevee's ball |
| 09.04-eevee-gift-save | after Gift RNG: save with the Eevee |
| 10.01-celadon-store-fly-to-lavender | X items on the Department Store's 5F, HM02 Fly from Route 16's house, taught to the Pidgey, and Fly to Lavender Town's Pokemon Center |
| 10.02-pokemon-tower-to-rival | Pokemon Tower 1F and 2F, saved below the rival's trigger |
| 10.03-pokemon-tower-rival | Pokemon Tower 2F: the rival |
| 10.04-pokemon-tower-3f-to-5f | Pokemon Tower 3F to 5F: a Super Repel, Ruth and Tammy |
| 10.05-pokemon-tower-6f-marowak | Pokemon Tower 6F: Jennifer, Emilia, the Rare Candy and the Marowak ghost |
| 10.06-pokemon-tower-7f-poke-flute | Pokemon Tower 7F: three Rocket Grunts, Mr. Fuji and the POKE FLUTE |
| 11.01a-walk-to-snorlax | Fly to Celadon City and bike to Route 16's Snorlax |
| 11.01b-snorlax-encounter | Wake Route 16's Snorlax with the POKE FLUTE and run from it, or catch it shiny with snorlax_rng=true |
| 11.02-cycling-road-to-fuchsia | Down the Cycling Road (Route 17) to the Safari Zone's door in Fuchsia City |
| 11.03-safari-zone-surf-and-teeth | The Safari Zone: the FULL RESTORE, the GOLD TEETH and HM03 SURF from the Secret House, and Fly back to Fuchsia City |
| 12.01-fuchsia-gym-to-koga | Fuchsia: heal, HM03 Surf, Mart supplies, and enter Fuchsia Gym |
| 12.01a-fuchsia-gym-jugglers-to-koga | Fuchsia Gym: Jugglers Kayden and Kirk, round the top edge to west of Koga |
| 12.02-fuchsia-gym-koga | Koga, the SOULBADGE and TM06 Toxic |
| 12.02b-warden-strength | The GOLD TEETH to the Warden for HM04 STRENGTH; heal at Fuchsia's Center |
| 12.03-fuchsia-to-cinnabar | Fuchsia Mart supplies and Fly to Pallet Town |
| 12.03a-route21-surf-to-cinnabar | Pallet Town to Cinnabar: Surf down Route 21 ashore to the Mansion door |
| 13.01-mansion-to-3f-holes | Cinnabar to the Pokemon Mansion: 1F and 2F up to 3F's room of holes, the statue switch pressed on the way |
| 13.02-mansion-3f-to-b1f | Pokemon Mansion 3F's hole to 1F, 1F's stairs to B1F |
| 13.03-mansion-b1f-tm14-blizzard | Pokemon Mansion B1F: the Elixir and TM14 |
| 13.04-mansion-secret-key | Pokemon Mansion B1F to the SECRET KEY, out by an Escape Rope |
| 14.01-cinnabar-gym-quiz | Cinnabar: heal, the gym's six quiz machines (YES, NO, NO, NO, YES, NO) to below Blaine |
| 14.02-cinnabar-gym-blaine | Blaine and the VOLCANOBADGE |
| 14.02b-decline-bill-heal | Out through the quiz doors, NO to Bill, heal at Cinnabar's Center |
| 14.03-celadon-gym-to-erika | Cinnabar's Center out to the street and Fly to Celadon City, Cut into the gym's yard, Beauty Tamia, the inner tree, Beauty Lori, to below Erika |
| 14.04-celadon-gym-erika | Celadon Gym: Erika, the RAINBOWBADGE and TM19 |
| 14.04b-celadon-gym-out-heal | Out of the gym, Fly to Celadon's Center and heal |
| 15.01-celadon-to-saffron | Celadon to Saffron: the TEA to Route 7's gate guard, Fly to Saffron's Center and heal |
| 16.01-silph-co-to-5f | Saffron to Silph Co.: 3F's pad to 9F's, 9F's to 5F's corridor, the CARD KEY |
| 16.02-silph-co-card-key | Silph Co. 5F: the pad pair to the bottom corridor, the Rocket there, the CARD KEY |
| 16.03-silph-co-rival | Silph Co. 7F: the rival |
| 16.03b-silph-co-to-lapras | To the employee with the Lapras |
| 16.04-lapras-gift-save | after Gift RNG: save with the Lapras |
| 16.05-silph-co-giovanni | Silph Co. 11F: Giovanni |
| 16.05b-silph-co-master-ball | Silph Co. 11F: the president and the MASTER BALL |
| 16.06-silph-co-escape-heal | Silph Co. to Saffron: Escape Rope out, Fly to the Center |
| 16.06b-saffron-to-gym | Saffron City: from the Center to the Gym's door |
| 17.01-saffron-gym-pads | Saffron Gym: the teleport pads from the door to Sabrina's room |
| 17.02-saffron-gym-sabrina | Saffron Gym: Sabrina and the MARSHBADGE |
| 17.02b-saffron-gym-out-heal | Out of Saffron Gym by Escape Rope, Fly to Saffron's Center and heal |
| 17.03-celadon-x-accuracies | Fly to Celadon for 2 X Accuracies on the Department Store's 5F, Fly back to Saffron's Center |
| 18.01-saffron-to-viridian-gym | Saffron to Viridian Gym: Fly, Warren |
| 18.02-viridian-gym-to-giovanni | Viridian Gym: Takashi, to Giovanni |
| 18.03-viridian-gym-giovanni | Viridian Gym: Giovanni and the EARTHBADGE |
| 18.03b-viridian-gym-out-heal | Out of the gym, Fly to Viridian's Center and heal |
| 19.01-lavender-restock | Restock before the Route 22 rival: Super Potions and status heals at Lavender's Mart |
| 19.02-route22-approach | Route 22, to the east end of the rival's road |
| 19.03-route22-rival | The rival on Route 22, at the road's east end |
| 19.04-route22-gate | Route 22's north gate: the Boulder Badge guard, onto Route 23 |
| 19.05-route23-badges-surf | Route 23: Cascade, Thunder, and Rainbow guards to the Surf shore |
| 19.05a-route23-surf-to-victory-road | Route 23: Surf past Soul and Marsh guards, Volcano and Earth guards to Victory Road |
| 19.06-victory-road-strength | Victory Road: HM04 Strength over Water Pulse, into the cave |
| 19.07a-victory-road-1f | Victory Road 1F: push the boulder onto the floor switch |
| 19.07a2-victory-road-1f-to-2f | Victory Road 1F: through the 1F barrier and up the ladder to 2F |
| 19.07b-victory-road-2f-3f | Victory Road 2F: west boulder onto its switch and up to 3F |
| 19.07b2-victory-road-3f-boulder | Victory Road 3F: push the north boulder onto its switch |
| 19.07c-victory-road-3f-hole-exit | Victory Road 3F's hole: a boulder down to 2F, onto its switch, out to Route 23 |
| 19.08-indigo-plateau-heal | Victory Road's exit to Indigo Plateau: heal at its Center |
| 20.01-indigo-prep-shop | Indigo Plateau: the Magikarp from BOX 1, Full Restores before the Elite Four |
| 20.02-league-lorelei | The League: Lorelei |
| 20.03-league-bruno | The League: Bruno |
| 20.04-league-agatha | The League: Agatha |
| 20.05-league-lance | The League: Lance |
| 20.06-league-champion-hof | The League: the Champion, then the Hall of Fame |

<!-- plans: fe79ddfb0152 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01.01-new-game |  |
| 01.02-bedroom-save | at the start, PalletTown_PlayersHouse_2F |
| 01.02b-sid-finder | at the start, PalletTown_PlayersHouse_2F |
| 01.03-bedroom-to-pallet | at the start, PalletTown_PlayersHouse_2F |
| 01.04-oak-to-lab | at the start, PalletTown |
| 01.05-to-starter | at the start, PalletTown_ProfessorOaksLab |
| 01.05b-starter-rng | at the start, PalletTown_ProfessorOaksLab |
| 01.06-starter-and-rival | at the start, PalletTown_ProfessorOaksLab |
| 02.01-oaks-parcel | at the start, PalletTown_ProfessorOaksLab |
| 02.02-parcel-to-pokedex | at the start, ViridianCity_Mart |
| 02.03-viridian-shopping-to-forest | money at least ¥2800 (mart, mart); at the start, PalletTown_ProfessorOaksLab |
| 03.01-viridian-forest | poke-ball at least x18 (capture); at the start, ViridianForest |
| 03.02-pewter-gym | at the start, PewterCity_PokemonCenter_1F |
| 03.03-running-shoes | at the start, PewterCity_Gym |
| 04.01-route3-trainers | at the start, PewterCity |
| 04.02-to-magikarp-salesman | at the start, Route3 |
| 04.03-after-magikarp-save | at the start, Route4_PokemonCenter_1F |
| 04.04-magikarp-to-box | at the start, Route4_PokemonCenter_1F |
| 04.05-mt-moon-1f | at the start, Route4_PokemonCenter_1F |
| 04.05b-mt-moon-b2f | at the start, MtMoon_1F |
| 04.05c-mt-moon-fossil | at the start, MtMoon_B2F |
| 04.06-mega-kick-to-cerulean | antidote at least x1 (heal_party); potion at least x1 (heal_party); at the start, Route4 |
| 05.01-cerulean-catch-rattata | money at least ¥2500 (mart); at the start, CeruleanCity_PokemonCenter_1F |
| 05.02-cerulean-grind-bite | at the start, CeruleanCity_PokemonCenter_1F |
| 05.02b-cerulean-gym-misty | at the start, CeruleanCity_PokemonCenter_1F |
| 05.02c-route4-razor-leaf | at the start, CeruleanCity |
| 05.02d-cerulean-rival | at the start, CeruleanCity |
| 05.03-nugget-bridge-trainers | at the start, CeruleanCity_PokemonCenter_1F |
| 05.04-nugget-bridge-farm | at the start, CeruleanCity_PokemonCenter_1F |
| 05.05-nugget-bridge-rocket | at the start, CeruleanCity_PokemonCenter_1F |
| 05.06-route24-25-to-bill | at the start, Route24 |
| 05.07-bills-cottage | at the start, Route25_SeaCottage |
| 05.08-route25-to-cerulean | at the start, Route25 |
| 05.10-cerulean-to-vermilion | at the start, CeruleanCity_PokemonCenter_1F |
| 06.01-ss-anne | money at least ¥13000 (mart); nugget at least x1 (mart_sell); at the start, VermilionCity_PokemonCenter_1F |
| 06.01a-ss-anne-rival-and-cut | at the start, SSAnne_2F_Corridor |
| 06.02-vermilion-gym-puzzle | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, VermilionCity_PokemonCenter_1F |
| 06.03-route6-grind-to-surge | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, VermilionCity_PokemonCenter_1F |
| 06.04-vermilion-gym-surge | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, VermilionCity_Gym |
| 07.01-bike-voucher-and-bicycle | a member knows cut (cut_tree); the cascade badge (cut_tree); money at least ¥2850 (mart); at the start, VermilionCity_PokemonCenter_1F |
| 07.02-route9-to-route10 | a member knows cut (cut_tree); the cascade badge (cut_tree); at the start, CeruleanCity_PokemonCenter_1F |
| 08.01a-route10-to-rock-tunnel-b1f | a member knows cut (cut_tree); the cascade badge (cut_tree); repel at least x1 (use_item); at the start, Route10_PokemonCenter_1F |
| 08.01b-rock-tunnel-b1f-south | repel at least x1 (use_item); at the start, RockTunnel_B1F |
| 08.01c-rock-tunnel-1f-west | at the start, RockTunnel_1F |
| 08.01d-rock-tunnel-b1f-west | repel at least x1 (use_item); at the start, RockTunnel_B1F |
| 08.01e-rock-tunnel-to-route10-south | repel at least x1 (use_item); at the start, RockTunnel_1F |
| 08.02-route10-to-lavender | at the start, Route10 |
| 08.03-lavender-to-celadon | money at least ¥6000 (mart); poke-ball at least x5 (capture); at the start, LavenderTown_PokemonCenter_1F |
| 09.01-celadon-hideout-lift-key | at the start, CeladonCity_PokemonCenter_1F |
| 09.02-hideout-giovanni-silph-scope | at the start, RocketHideout_B3F |
| 09.02a-hideout-b4f-giovanni | escape-rope at least x1 (use_item); at the start, RocketHideout_B4F |
| 09.03-celadon-mansion-tea-and-eevee | at the start, CeladonCity |
| 09.04-eevee-gift-save | at the start, CeladonCity_Condominiums_RoofRoom |
| 10.01-celadon-store-fly-to-lavender | pidgey in the party (teach); a member knows cut (cut_tree); a member knows fly (party_swap); the cascade badge (cut_tree); the thunder badge (fly); money at least ¥15600 (mart); nugget at least x1 (mart_sell); at the start, CeladonCity_Condominiums_RoofRoom |
| 10.02-pokemon-tower-to-rival | at the start, LavenderTown_PokemonCenter_1F |
| 10.03-pokemon-tower-rival | at the start, PokemonTower_2F |
| 10.04-pokemon-tower-3f-to-5f | super-repel at least x1 (use_item); at the start, PokemonTower_2F |
| 10.05-pokemon-tower-6f-marowak | at the start, PokemonTower_5F |
| 10.06-pokemon-tower-7f-poke-flute | at the start, PokemonTower_6F |
| 11.01a-walk-to-snorlax | a member knows fly (fly); the thunder badge (fly); at the start, LavenderTown_VolunteerPokemonHouse |
| 11.01b-snorlax-encounter | at the start, Route16 |
| 11.02-cycling-road-to-fuchsia | at the start, Route16 |
| 11.03-safari-zone-surf-and-teeth | a member knows fly (fly); the thunder badge (fly); super-repel at least x1 (use_item); at the start, FuchsiaCity |
| 12.01-fuchsia-gym-to-koga | a member knows cut (cut_tree); the cascade badge (cut_tree); money at least ¥5300 (mart, mart); at the start, FuchsiaCity |
| 12.01a-fuchsia-gym-jugglers-to-koga | at the start, FuchsiaCity_Gym |
| 12.02-fuchsia-gym-koga | at the start, FuchsiaCity_Gym |
| 12.02b-warden-strength | a member knows fly (fly); the thunder badge (fly); at the start, FuchsiaCity_Gym |
| 12.03-fuchsia-to-cinnabar | a member knows cut (cut_tree); a member knows fly (fly); the cascade badge (cut_tree); the thunder badge (fly); money at least ¥2800 (mart); at the start, FuchsiaCity_PokemonCenter_1F |
| 12.03a-route21-surf-to-cinnabar | a member knows surf (surf); the soul badge (surf); repel at least x1 (use_item); at the start, PalletTown |
| 13.01-mansion-to-3f-holes | at the start, CinnabarIsland |
| 13.02-mansion-3f-to-b1f | at the start, PokemonMansion_3F |
| 13.03-mansion-b1f-tm14-blizzard | at the start, PokemonMansion_B1F |
| 13.04-mansion-secret-key | escape-rope at least x1 (use_item); at the start, PokemonMansion_B1F |
| 14.01-cinnabar-gym-quiz | at the start, CinnabarIsland |
| 14.02-cinnabar-gym-blaine | at the start, CinnabarIsland_Gym |
| 14.02b-decline-bill-heal | at the start, CinnabarIsland_Gym |
| 14.03-celadon-gym-to-erika | a member knows fly (fly); a member knows cut (cut_tree); the thunder badge (fly); the cascade badge (cut_tree); rare-candy at least x1 (use_item); at the start, CinnabarIsland_PokemonCenter_1F |
| 14.04-celadon-gym-erika | at the start, CeladonCity_Gym |
| 14.04b-celadon-gym-out-heal | a member knows fly (fly); the thunder badge (fly); at the start, CeladonCity_Gym |
| 15.01-celadon-to-saffron | a member knows fly (fly); the thunder badge (fly); at the start, CeladonCity_PokemonCenter_1F |
| 16.01-silph-co-to-5f | at the start, SaffronCity_PokemonCenter_1F |
| 16.02-silph-co-card-key | at the start, SilphCo_5F |
| 16.03-silph-co-rival | at the start, SilphCo_5F |
| 16.03b-silph-co-to-lapras | at the start, SilphCo_7F |
| 16.04-lapras-gift-save | at the start, SilphCo_7F |
| 16.05-silph-co-giovanni | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, SilphCo_7F |
| 16.05b-silph-co-master-ball | at the start, SilphCo_11F |
| 16.06-silph-co-escape-heal | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, SilphCo_11F |
| 16.06b-saffron-to-gym | at the start, SaffronCity_PokemonCenter_1F |
| 17.01-saffron-gym-pads | at the start, SaffronCity_Gym |
| 17.02-saffron-gym-sabrina | at the start, SaffronCity_Gym |
| 17.02b-saffron-gym-out-heal | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, SaffronCity_Gym |
| 17.03-celadon-x-accuracies | a member knows fly (fly); the thunder badge (fly); money at least ¥1900 (mart); at the start, SaffronCity_PokemonCenter_1F |
| 18.01-saffron-to-viridian-gym | a member knows fly (fly); the thunder badge (fly); at the start, SaffronCity_PokemonCenter_1F |
| 18.02-viridian-gym-to-giovanni | at the start, ViridianCity_Gym |
| 18.03-viridian-gym-giovanni | at the start, ViridianCity_Gym |
| 18.03b-viridian-gym-out-heal | a member knows fly (fly); the thunder badge (fly); at the start, ViridianCity_Gym |
| 19.01-lavender-restock | a member knows fly (fly); the thunder badge (fly); money at least ¥13000 (mart); at the start, ViridianCity_PokemonCenter_1F |
| 19.02-route22-approach | at the start, ViridianCity |
| 19.03-route22-rival | at the start, Route22 |
| 19.04-route22-gate | at the start, Route22 |
| 19.05-route23-badges-surf | at the start, Route23 |
| 19.05a-route23-surf-to-victory-road | a member knows surf (surf); the soul badge (surf); at the start, Route23 |
| 19.06-victory-road-strength | at the start, Route23 |
| 19.07a-victory-road-1f | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, VictoryRoad_1F |
| 19.07a2-victory-road-1f-to-2f | at the start, VictoryRoad_1F |
| 19.07b-victory-road-2f-3f | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, VictoryRoad_2F |
| 19.07b2-victory-road-3f-boulder | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, VictoryRoad_3F |
| 19.07c-victory-road-3f-hole-exit | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, VictoryRoad_3F |
| 19.08-indigo-plateau-heal | at the start, Route23 |
| 20.01-indigo-prep-shop | a member knows fly (fly); the thunder badge (fly); money at least ¥52650 (mart, mart, mart); nugget at least x2 (mart_sell); at the start, IndigoPlateau_PokemonCenter_1F |
| 20.02-league-lorelei | at the start, IndigoPlateau_PokemonCenter_1F |
| 20.03-league-bruno | at the start, PokemonLeague_BrunosRoom |
| 20.04-league-agatha | at the start, PokemonLeague_AgathasRoom |
| 20.05-league-lance | at the start, PokemonLeague_LancesRoom |
| 20.06-league-champion-hof | at the start, PokemonLeague_LancesRoom |
<!-- /generated -->

## Known limits

- The SID kept is the target advance's: if the intro's timing slipped, the real SID is one of the
  neighbours the log lists, and Starter RNG claims a starter that is not shiny until it gives up.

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
