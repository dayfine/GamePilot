# National Dex

Brings a save to the 60 species caught that Professor Oak asks for before he unlocks the National
Dex, in few catches: it catches the lowest stage of each line and evolves the catches at the end.
The catches are plain ones, not shiny; for a shiny of each species use
[Dex Collection](dex_collection.md).

Each location flies in, then catches one new species a round and saves after every round, so a
faint or a full reset costs one catch at most. The evolutions come after seven locations, at the
Route 4 Pokémon Center's PC, each saved as it is made. Victory Road and its three evolutions follow
for a save that is still short.

The number of species caught is read from the Trainer Card after each round that passes and after
each set of evolutions. At 60 that location's rounds end, but the run still goes on to every later
location and plays one round there, which must catch something new if anything listed is missing. So
stop it yourself once you have 60.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

<!-- generated:needs -->
- 1 free party slot (joining: jigglypuff in 75c-evolve-route3, nidoran-m in 75c-evolve-route3, mankey in 75c-evolve-route3, spearow in 75c-evolve-route3, pidgey in 75c-evolve-route3, meowth in 75d-evolve-routes-7-11, oddish in 75d-evolve-routes-7-11, sandshrew in 75d-evolve-routes-7-11, ekans in 75d-evolve-routes-7-11, drowzee in 75d-evolve-routes-7-11, voltorb in 75e-evolve-caves, magnemite in 75e-evolve-caves, pikachu in 75e-evolve-caves, gastly in 75e-evolve-caves, cubone in 75e-evolve-caves, diglett in 75e-evolve-caves, growlithe in 75f-evolve-mansion, grimer in 75f-evolve-mansion, koffing in 75f-evolve-mansion, machop in 85c-evolve-victory-road, geodude in 85c-evolve-victory-road, zubat in 85c-evolve-victory-road)
- jigglypuff in the party (pc_deposit)
- nidoran-f in the party (pc_deposit)
- nidoran-m in the party (pc_deposit)
- mankey in the party (pc_deposit)
- spearow in the party (pc_deposit)
- pidgey in the party (pc_deposit)
- meowth in the party (pc_deposit)
- bellsprout in the party (pc_deposit)
- oddish in the party (pc_deposit)
- sandshrew in the party (pc_deposit)
- ekans in the party (pc_deposit)
- drowzee in the party (pc_deposit)
- voltorb in the party (pc_deposit)
- magnemite in the party (pc_deposit)
- pikachu in the party (pc_deposit)
- gastly in the party (pc_deposit)
- cubone in the party (pc_deposit)
- diglett in the party (pc_deposit)
- vulpix in the party (pc_deposit)
- growlithe in the party (pc_deposit)
- grimer in the party (pc_deposit)
- koffing in the party (pc_deposit)
- machop in the party (pc_deposit)
- geodude in the party (pc_deposit)
- zubat in the party (pc_deposit)
- onix in the party (pc_deposit)
- jigglypuff holds no Mail (pc_deposit)
- nidoran-f holds no Mail (pc_deposit)
- nidoran-m holds no Mail (pc_deposit)
- mankey holds no Mail (pc_deposit)
- spearow holds no Mail (pc_deposit)
- pidgey holds no Mail (pc_deposit)
- meowth holds no Mail (pc_deposit)
- bellsprout holds no Mail (pc_deposit)
- oddish holds no Mail (pc_deposit)
- sandshrew holds no Mail (pc_deposit)
- ekans holds no Mail (pc_deposit)
- drowzee holds no Mail (pc_deposit)
- voltorb holds no Mail (pc_deposit)
- magnemite holds no Mail (pc_deposit)
- pikachu holds no Mail (pc_deposit)
- gastly holds no Mail (pc_deposit)
- cubone holds no Mail (pc_deposit)
- diglett holds no Mail (pc_deposit)
- vulpix holds no Mail (pc_deposit)
- growlithe holds no Mail (pc_deposit)
- grimer holds no Mail (pc_deposit)
- koffing holds no Mail (pc_deposit)
- machop holds no Mail (pc_deposit)
- geodude holds no Mail (pc_deposit)
- zubat holds no Mail (pc_deposit)
- onix holds no Mail (pc_deposit)
- a member knows fly (fly)
- a member knows surf (surf)
- the thunder badge (fly)
- the soul badge (surf)
- moon-stone at least x2 (use_evolution_stone)
- leaf-stone at least x1 (use_evolution_stone)
- thunder-stone at least x1 (use_evolution_stone)
- fire-stone at least x1 (use_evolution_stone)
- full-restore at least x16 (heal_party)
- poke-ball at least x105 (capture)
- rare-candy at least x19 (candy_level)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

- **Use a save without a living dex.** Evolving uses up the lower stage: it still counts as caught,
  but it is gone from the boxes. The program takes the first of the species it finds there, which
  may be one you caught yourself, and any item it holds goes with it. Only a Pokémon in its own
  living-dex slot is left alone.
- Count what you own. From the seven locations a save gains at most 37 species, so it needs 23
  others to reach 60. Victory Road adds at most 7 more, so 16 others are enough with it. A species
  below that you already own counts among the 37, not among the others.
- Carry about 180 Rare Candies if you own none of these lines, and the stones for your game. A
  missing candy or stone stops the run at that evolution. The pre-flight looks only at the
  checkpoint a run starts from, so a run started at a catching stop does not check them.
- The list above names each catch "in the party". Those are what the program catches and then stores
  before the evolutions; bring none of them.
- On LeafGreen give `--options game=leafgreen`: the default is FireRed, and it decides which game's
  lines take the Leaf Stone, the Fire Stone and the second Moon Stone.
- Keep one party slot free for the evolutions.
- Lead with a strong member that can run from or beat wild Pokémon up to Lv 36, or Lv 48 on Victory
  Road, and bring spare healing items: the program does not heal at a Pokémon Center.
- It throws Poké Balls unless you name another ball. It may throw Master Balls, which Dex Collection
  refuses.
- A catch joins the party while it has room, then goes to the PC's current box. Pick a box with
  space first.
- Leave Repel off, or the wild battles stop.

| Location | Caught there | Evolved to |
|---|---|---|
| Route 7 | Meowth; Bellsprout (LeafGreen) or Oddish (FireRed) | Persian; Weepinbell and Victreebel, or Gloom and Vileplume (Leaf Stone) |
| Power Plant | Voltorb, Magnemite, Pikachu | Electrode, Magneton, Raichu (Thunder Stone) |
| Pokémon Tower 7F | Gastly, Cubone | Haunter, Marowak |
| Diglett's Cave | Diglett | Dugtrio |
| Route 11 | Drowzee; Sandshrew (LeafGreen) or Ekans (FireRed) | Hypno; Sandslash or Arbok |
| Route 3 | Mankey, Jigglypuff, Pidgey, Spearow; Nidoran♀ (LeafGreen) or Nidoran♂ (FireRed) | Primeape, Wigglytuff (Moon Stone), Pidgeotto and Pidgeot, Fearow; Nidorina and Nidoqueen, or Nidorino and Nidoking (Moon Stone) |
| Pokémon Mansion 1F | Grimer, Vulpix (LeafGreen) or Koffing, Growlithe (FireRed) | Muk, Ninetales or Weezing, Arcanine (Fire Stone) |
| Victory Road 2F, if needed | Machop, Geodude, Zubat, Onix | Machoke, Graveler, Golbat |

That is two Moon Stones and one each of Leaf, Thunder and Fire. The other game's species are rare or
absent where you play, and their stone lines are left alone even if you own one.

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME; also which version's catches take the Leaf, Fire and second Moon Stone |
| `ball` | poke-ball \| great-ball \| ultra-ball \| luxury-ball \| master-ball | optional | the ball to throw (overrides each catch plan's default) |
| `balls` | 1 to 999 | optional | max balls to throw per catch attempt (overrides plan default) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
| `battler` | text | optional | party member (species slug) that fights trainer battles on walks, switched in on each battle's first turn so the lead stays in front for wild catches; withdraw_battler withdraws it (default: the lead fights) |
<!-- /generated -->

Choose the stops with `--from` and `--to`. A location whose listed species you all own costs only
the trip: its rounds fight nothing. To save the trip too, start after that location, or run the ones
you need in separate commands. To leave Victory Road out, end with
the step out of the Route 4 Center.

Do not start at the step that stores the catches: its pre-flight asks for all of them in the party
at once. Start at the trip to the Center before it, or, already at its PC with a party slot free, at
the first set of evolutions.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.national_dex --from 25a-route7 --to 85c-evolve-victory-road --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.national_dex --from 25a-route7 --to 85c-evolve-victory-road --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.national_dex --from 25a-route7 --to 85c-evolve-victory-road
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 25a-route7 | To Route 7's grass |
| 25b-route7-catches | Route 7's grass (repeats): one new species a round, saved after each (repeats, at most 4 rounds) |
| 30a-power-plant | To the Power Plant |
| 30b-power-plant-catches | the Power Plant (repeats): one new species a round, saved after each (repeats, at most 5 rounds) |
| 30c-power-plant-out | Out of the Power Plant |
| 35a-pokemon-tower | To Pokemon Tower 7F |
| 35b-pokemon-tower-catches | Pokemon Tower 7F (repeats): one new species a round, saved after each (repeats, at most 4 rounds) |
| 35c-pokemon-tower-out | Out of Pokemon Tower 7F |
| 40a-digletts-cave | To Diglett's Cave |
| 40b-digletts-cave-catches | Diglett's Cave (repeats): one new species a round, saved after each (repeats, at most 3 rounds) |
| 40c-digletts-cave-out | Out of Diglett's Cave |
| 45a-route11 | To Route 11's grass |
| 45b-route11-catches | Route 11's grass (repeats): one new species a round, saved after each (repeats, at most 4 rounds) |
| 65a-route3 | To Route 3's grass |
| 65b-route3-catches | Route 3's grass (repeats): one new species a round, saved after each (repeats, at most 7 rounds) |
| 70a-pokemon-mansion | To Pokemon Mansion 1F |
| 70b-pokemon-mansion-catches | Pokemon Mansion 1F (repeats): one new species a round, saved after each (repeats, at most 4 rounds) |
| 70c-pokemon-mansion-out | Out of Pokemon Mansion 1F |
| 75a-evolution-center | To the Route 4 Center PC |
| 75b-store-catches | Store the catches still in the party |
| 75c-evolve-route3 | Evolve the Route 3 catches (repeats, at most 1 rounds) |
| 75d-evolve-routes-7-11 | Evolve the Route 7 and Route 11 catches (repeats, at most 1 rounds) |
| 75e-evolve-caves | Evolve the Power Plant, Pokemon Tower and Diglett's Cave catches (repeats, at most 1 rounds) |
| 75f-evolve-mansion | Evolve the Pokemon Mansion catches (repeats, at most 1 rounds) |
| 75g-evolution-center-out | Out of the Route 4 Center |
| 80a-victory-road | To Victory Road 2F |
| 80b-victory-road-catches | Victory Road 2F (repeats): one new species a round, saved after each (repeats, at most 6 rounds) |
| 80c-victory-road-out | Out of Victory Road 2F |
| 85a-evolution-center | To the Route 4 Center PC |
| 85b-store-catches | Store the Victory Road catches still in the party |
| 85c-evolve-victory-road | Evolve the Victory Road catches (repeats, at most 1 rounds) |

<!-- plans: b2350446c60b -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 25a-route7 | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 25b-route7-catches | full-restore at least x2 (heal_party); poke-ball at least x10 (capture); at the start, Route7 |
| 30a-power-plant | a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 30b-power-plant-catches | full-restore at least x2 (heal_party); poke-ball at least x15 (capture); at the start, PowerPlant |
| 30c-power-plant-out | at the start, PowerPlant |
| 35a-pokemon-tower | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 35b-pokemon-tower-catches | full-restore at least x2 (heal_party); poke-ball at least x10 (capture); at the start, PokemonTower_7F |
| 35c-pokemon-tower-out | at the start, PokemonTower_7F |
| 40a-digletts-cave | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 40b-digletts-cave-catches | full-restore at least x2 (heal_party); poke-ball at least x5 (capture); at the start, DiglettsCave_B1F |
| 40c-digletts-cave-out | at the start, DiglettsCave_B1F |
| 45a-route11 | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 45b-route11-catches | full-restore at least x2 (heal_party); poke-ball at least x10 (capture); at the start, Route11 |
| 65a-route3 | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 65b-route3-catches | full-restore at least x2 (heal_party); poke-ball at least x25 (capture); at the start, Route3 |
| 70a-pokemon-mansion | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 70b-pokemon-mansion-catches | full-restore at least x2 (heal_party); poke-ball at least x10 (capture); at the start, PokemonMansion_1F |
| 70c-pokemon-mansion-out | at the start, PokemonMansion_1F |
| 75a-evolution-center | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 75b-store-catches | jigglypuff in the party (pc_deposit); nidoran-f in the party (pc_deposit); nidoran-m in the party (pc_deposit); mankey in the party (pc_deposit); spearow in the party (pc_deposit); pidgey in the party (pc_deposit); meowth in the party (pc_deposit); bellsprout in the party (pc_deposit); oddish in the party (pc_deposit); sandshrew in the party (pc_deposit); ekans in the party (pc_deposit); drowzee in the party (pc_deposit); voltorb in the party (pc_deposit); magnemite in the party (pc_deposit); pikachu in the party (pc_deposit); gastly in the party (pc_deposit); cubone in the party (pc_deposit); diglett in the party (pc_deposit); vulpix in the party (pc_deposit); growlithe in the party (pc_deposit); grimer in the party (pc_deposit); koffing in the party (pc_deposit); jigglypuff holds no Mail (pc_deposit); nidoran-f holds no Mail (pc_deposit); nidoran-m holds no Mail (pc_deposit); mankey holds no Mail (pc_deposit); spearow holds no Mail (pc_deposit); pidgey holds no Mail (pc_deposit); meowth holds no Mail (pc_deposit); bellsprout holds no Mail (pc_deposit); oddish holds no Mail (pc_deposit); sandshrew holds no Mail (pc_deposit); ekans holds no Mail (pc_deposit); drowzee holds no Mail (pc_deposit); voltorb holds no Mail (pc_deposit); magnemite holds no Mail (pc_deposit); pikachu holds no Mail (pc_deposit); gastly holds no Mail (pc_deposit); cubone holds no Mail (pc_deposit); diglett holds no Mail (pc_deposit); vulpix holds no Mail (pc_deposit); growlithe holds no Mail (pc_deposit); grimer holds no Mail (pc_deposit); koffing holds no Mail (pc_deposit); at the start, Route4_PokemonCenter_1F |
| 75c-evolve-route3 | moon-stone at least x2 (use_evolution_stone); rare-candy at least x4 (candy_level); at the start, Route4_PokemonCenter_1F |
| 75d-evolve-routes-7-11 | leaf-stone at least x1 (use_evolution_stone); rare-candy at least x5 (candy_level); at the start, Route4_PokemonCenter_1F |
| 75e-evolve-caves | thunder-stone at least x1 (use_evolution_stone); rare-candy at least x5 (candy_level); at the start, Route4_PokemonCenter_1F |
| 75f-evolve-mansion | fire-stone at least x1 (use_evolution_stone); rare-candy at least x2 (candy_level); at the start, Route4_PokemonCenter_1F |
| 75g-evolution-center-out | at the start, Route4_PokemonCenter_1F |
| 80a-victory-road | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 80b-victory-road-catches | full-restore at least x2 (heal_party); poke-ball at least x20 (capture); at the start, VictoryRoad_2F |
| 80c-victory-road-out | at the start, VictoryRoad_2F |
| 85a-evolution-center | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 85b-store-catches | machop in the party (pc_deposit); geodude in the party (pc_deposit); zubat in the party (pc_deposit); onix in the party (pc_deposit); machop holds no Mail (pc_deposit); geodude holds no Mail (pc_deposit); zubat holds no Mail (pc_deposit); onix holds no Mail (pc_deposit); at the start, Route4_PokemonCenter_1F |
| 85c-evolve-victory-road | rare-candy at least x3 (candy_level); at the start, Route4_PokemonCenter_1F |
<!-- /generated -->

## Known limits

- Oak also wants One Island visited; that is [Sevii Story](sevii_story.md)'s first part.
- While a listed species is missing, a round that catches nothing new in 25 battles fails and is
  tried again from the last save. If every try fails, the run stops there: start again at that
  location's catches, or at the step after them to go on without it.
- An evolution is skipped when its species, or a middle stage of the line, is already caught. It
  fails when the lower stage is caught but no longer in the boxes (traded or released), or is already
  past the level that evolves it. The rest of that set is then not made: go on from the next set,
  and evolve what is left one at a time with [Dex Evolutions](dex_evolutions.md).
- The search for a catch in the boxes gets stuck at a box with the Savanna wallpaper, Box 4's
  default, and fails after seven minutes. Give that box another wallpaper before the evolutions.
- Stages that need a trade (Gengar, Machamp, Golem, Steelix) are not made.
- Wild Pokémon you already own are run from.
