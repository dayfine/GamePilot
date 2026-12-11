# FRLG shiny living dex beyond #151 (2026-12-10)

The Kanto requirement (`FRLG-Shiny-Living-Dex.md`, `assets/shiny_living_dex.json`) stops at #150.
Console B's FireRed has the National Dex, so this doc lists what FireRed can add from #152-#386,
how each would be caught shiny (the rule: an RNG action, a Luxury Ball, one per species, later
stages evolved from their own copy with Rare Candies), and which need a program we don't have.
The requirement is `src/games/pokemon/frlg/assets/shiny_living_dex_beyond_151.json`, the Kanto
file's format (`gamepilot-living-dex/1`, decoded by `Dex_needs`); no program reads it yet.

Sources: pret pokefirered `ce6406d` (`src/data/wild_encounters.json`, `evolution.h`,
`ingame_trades.h`, `species.h`), PokemonSimulation's FireRed maps (items, boulders, gates) and
`assets/encounter_slots_firered.json` (the tables `wild_rng` searches). Of the 235 species
#152-#386, **55 are in FireRed** (9 FireRed only), 56 in LeafGreen (10 LeafGreen only), and 170 in
neither: those need Ruby, Sapphire, Emerald, Colosseum, XD or an event, and the file lists them
with `"requires": "other game"`.

## The 55, by how we would get them

- **(a) wild, `wild_rng` today: 18.** Sentret, Ledyba, Spinarak, Natu, Hoppip, Yanma, Wooper,
  Murkrow, Wobbuffet, Dunsparce, Qwilfish, Heracross, Slugma, Swinub, Delibird, Skarmory, Phanpy,
  Larvitar. `wild_rng` triggers grass (Sweet Scent, cave floors too), surf and Super Rod
  encounters (`Wild_rng_plan.encounter_method`); not Rock Smash, Old or Good Rod. Murkrow (Lost
  Cave) and Dunsparce (the east half of Three Isle Port, reached only through the Dunsparce
  Tunnel) wait for those maps in PokemonSimulation; the other 16 have walks.
- **(b) evolved from a copy: 13.** Furret, Ledian, Ariados, Xatu, Skiploom, Jumpluff, Quagsire,
  Magcargo, Piloswine, Donphan, Pupitar, Tyranitar by level (`candy_level`), Bellossom by the Sun
  Stone (`use_evolution_stone`). The ledger's `evolve` steps and `candy_level` know levels and
  stones only, so friendship evolutions are in (d).
- **(c) static, gift or roamer: 5.** Lugia and Ho-Oh (`frlg.navel_rock`), Deoxys
  (`frlg.birth_island`), Raikou (`frlg.roaming_rng`; this save's roamer, from Squirtle), and
  Togepi: an egg from the Water Labyrinth's gentleman, which needs a `gift_rng` target first
  (#600 tracks gifts).
- **(d) needs a new program or a second save: 19.** Eggs: Pichu, Cleffa, Igglybuff, Togetic (a
  second Togepi), Tyrogue, Hitmontop, Smoochum, Elekid, Wynaut. Link trades: Politoed, Steelix,
  Scizor, Kingdra, Porygon2. Friendship: Crobat, Blissey. Unown. Entei and Suicune (the roamers of
  a Bulbasaur or Charmander save).

## The FireRed rows, checked

Each row was read again against pret's tables and the maps (rates are a map's summed slot rates).

| # | Species | Group | FireRed source (checked) | Gate |
|---|---|---|---|---|
| 161 | Sentret | a | Sevault Canyon Entrance, Meadow, Water Path grass 30% Lv10-15 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 162 | Furret | b | Sentret copy, Lv 15 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 165 | Ledyba | a | Pattern Bush grass 5% Lv9-14 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 166 | Ledian | b | Ledyba copy, Lv 18 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 167 | Spinarak | a | Pattern Bush grass 30% Lv9-14 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 168 | Ariados | b | Spinarak copy, Lv 22 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 169 | Crobat | d | Golbat, friendship | National Dex |
| 172 | Pichu | d | breed Pikachu + Ditto | Four Island Day Care |
| 173 | Cleffa | d | breed Clefairy + Ditto | Four Island Day Care |
| 174 | Igglybuff | d | breed Jigglypuff + Ditto | Four Island Day Care |
| 175 | Togepi | c | egg from the Water Labyrinth gentleman (lead at top friendship) | Sevii 4-5 (Rainbow Pass) |
| 176 | Togetic | d | a bred second Togepi, friendship | Four Island Day Care |
| 177 | Natu | a | Ruin Valley grass 25% Lv15-20 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 178 | Xatu | b | Natu copy, Lv 25 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 182 | Bellossom | b | Gloom (Route 15) + Ruin Valley's Sun Stone (Strength x4) | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 186 | Politoed | d | Poliwhirl traded holding King's Rock (Sevault Canyon) | link partner |
| 187 | Hoppip | a | Meadow grass 15% Lv10-15 (Memorial Pillar 100%: no map) | Sevii 4-5 (Rainbow Pass) |
| 188 | Skiploom | b | Hoppip copy, Lv 18 | Sevii 4-5 (Rainbow Pass) |
| 189 | Jumpluff | b | Hoppip copy, Lv 18 then 27 | Sevii 4-5 (Rainbow Pass) |
| 193 | Yanma | a | Ruin Valley grass 10% Lv18 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 194 | Wooper | a | Ruin Valley grass 10% Lv15 (surf 100%) | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 195 | Quagsire | b | Wooper copy, Lv 20 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 198 | Murkrow | a | Lost Cave grass 5-20% Lv15-22 (no map yet) | Sevii 5, Lost Cave |
| 201 | Unown | d | Tanoby chambers 100% Lv25 (letter-bound PID; no slot table) | Tanoby Key puzzle |
| 202 | Wobbuffet | a | Ruin Valley grass 5% Lv25 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 206 | Dunsparce | a | Three Isle Port grass 100% Lv5-35, past the Dunsparce Tunnel (no map yet) | Sevii 3 |
| 208 | Steelix | d | Onix traded holding Metal Coat (Memorial Pillar) | link partner |
| 211 | Qwilfish | a | Super Rod 40% Lv15-25 (Water Path bank) | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 212 | Scizor | d | Scyther traded holding Metal Coat | link partner |
| 214 | Heracross | a | Pattern Bush grass 20% Lv15-30 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 218 | Slugma | a | Ruby Path B2F grass 60% Lv22-32 | sevii_story 07-08 |
| 219 | Magcargo | b | Slugma copy, Lv 38 (wild only by Rock Smash) | sevii_story 07-08 |
| 220 | Swinub | a | Icefall Cave 1F grass 50% Lv23-31 | Sevii 4-5 (Rainbow Pass) |
| 221 | Piloswine | b | Swinub copy, Lv 33 | Sevii 4-5 (Rainbow Pass) |
| 225 | Delibird | a | Icefall Cave 1F grass 5% Lv30 | Sevii 4-5 (Rainbow Pass) |
| 227 | Skarmory | a | Sevault Canyon grass 5% Lv30 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 230 | Kingdra | d | Seadra traded holding Dragon Scale (Water Path) | link partner |
| 231 | Phanpy | a | Sevault Canyon Entrance 15% Lv10-15, Canyon 20% Lv15 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 232 | Donphan | b | Phanpy copy, Lv 25 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 233 | Porygon2 | d | Porygon traded holding Up-Grade (Rocket Warehouse) | link partner |
| 236 | Tyrogue | d | breed Hitmonchan + Ditto | Four Island Day Care |
| 237 | Hitmontop | d | Tyrogue, Lv 20 with Atk = Def | Four Island Day Care |
| 238 | Smoochum | d | breed Jynx + Ditto | Four Island Day Care |
| 239 | Elekid | d | breed Electabuzz + Ditto | Four Island Day Care |
| 242 | Blissey | d | Chansey (Safari Zone), friendship | National Dex |
| 243 | Raikou | c | roamer (Squirtle save); frlg.roaming_rng | Sapphire to Celio |
| 244 | Entei | d | roamer of a Bulbasaur save | second save |
| 245 | Suicune | d | roamer of a Charmander save | second save |
| 246 | Larvitar | a | Sevault Canyon grass 5% Lv15-20 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 247 | Pupitar | b | Larvitar copy, Lv 30 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 248 | Tyranitar | b | Larvitar copy, Lv 30 then 55 | Sevii 6-7 (Rainbow Pass, sevii_story 10) |
| 249 | Lugia | c | Navel Rock; frlg.navel_rock | Mystic Ticket (ACE) |
| 250 | Ho-Oh | c | Navel Rock; frlg.navel_rock | Mystic Ticket (ACE) |
| 335 | Wynaut | d | breed Wobbuffet + Ditto, Lax Incense (Lost Cave) | Four Island Day Care |
| 385 | Deoxys | c | Birth Island; frlg.birth_island | Aurora Ticket (ACE) |

**Corrections to the first draft.** Sentret's Seven Island grass is the Sevault Canyon *Entrance*,
not the Canyon. Phanpy is 20% Lv15 in the Canyon and 15% Lv10-15 in the Entrance. Murkrow is 20%
only in Lost Cave rooms 11-14 (5% Lv22 in rooms 1-10, the table `wild_rng` has as `lost_cave`).
Magcargo's one wild source is B3F's Rock Smash, which `wild_rng` can't trigger: it is now a
second Slugma evolved at Lv 38 (Slugma `wanted` 2, `also` Magcargo). Wobbuffet's Cerulean Cave rate
is 1-5% by floor. Bellossom's Sun Stone in Ruin Valley (43, 32) sits behind three Strength
boulders. Unown has no table in `encounter_slots_firered.json`.

**Mt. Ember's Ruby Path (Slugma, Magcargo).** Not "after Blaine": the mouth (42, 39) is rock on
the map until Celio asks for the Ruby, which he does only with the National Dex
(`OneIsland_PokemonCenter_1F_EventScript_CelioRequestRuby` sets his VAR to 4;
`MtEmber_Exterior_OnLoad` then opens the metatile), and the two Rocket grunts in front of it
leave once both are beaten (`FLAG_HIDE_MT_EMBER_EXTERIOR_ROCKETS`). That is
`frlg.sevii_story` 07-08, already run on B. Inside, B1F and B2F are reachable with no boulder
pushed (B2F: Slugma 60%); B3F (100%, and Rock Smash) is past B2F's three boulders (09-ruby-path).

## Plan

Each plan is a `dex_collection` checkpoint that starts outdoors in Kanto and takes the Seagallop
from Vermilion (Fly from the Sevii Islands reaches no Kanto town). It catches with `wild_rng`, sails
back, and ends healed at Vermilion's Center with the catch deposited.

Each plan is one species: a round trip, Vermilion → Seagallop → island → catch → back. Plans that
share an island run one after another:

1. **Sun Stone** from Ruin Valley (behind three Strength boulders), for Bellossom at the end.
2. **Six Island:**
   - Ruin Valley: Natu and Xatu, Yanma, Wooper and Quagsire, Wobbuffet.
   - Pattern Bush: Spinarak and Ariados, Ledyba and Ledian, Heracross.
   - Water Path, Super Rod: Qwilfish.
3. **Seven Island:**
   - Sevault Canyon Entrance: Sentret and Furret, Phanpy and Donphan.
   - Sevault Canyon: Skarmory, Larvitar, Pupitar, Tyranitar.
4. **Five Island Meadow:** Hoppip, Skiploom, Jumpluff.
5. **Four Island, Icefall Cave 1F:** Swinub and Piloswine, Delibird.
6. **One Island, Ruby Path B2F:** Slugma, Magcargo.
7. **Bellossom:** a Gloom copy from Route 15 and the Sun Stone.

Then (c): Raikou (`frlg.roaming_rng`) **before** Sevii 17b hands over the Sapphire, Lugia, Ho-Oh
and Deoxys with their programs, and Togepi once `gift_rng` has its target. Murkrow and Dunsparce
join a trip once their maps are in PokemonSimulation. (d) waits for its programs, eggs (#601)
first, as they give 9 species.

**Before the first trip:**
- Enough Rare Candies for the 13 evolutions: about 40 for Tyranitar alone; duplicate them first if
  short (`frlg.supplies`).
- Luxury Balls for each wild catch, up to 30 a plan.
- The Super Rod, and Max Repels for the walks.
- Two things the simulator can't confirm: Fly out of Pattern Bush, and the walks that follow a
  catch or candy step (14 of 216; the Kanto plans have the same gap).

The plans are generated (one per species, as the Kanto ones in `dex_collection`) and land in the
program's plan folder trip by trip, each after its trip passes on the console.

## (d): what each new piece would need

- **Eggs (#601).** A Four Island Day Care program: deposit a parent and a Ditto, walk until the
  old man holds an egg, take it, hatch it by steps. Shiny by RNG needs an egg target in
  `Frlg_rng` (the egg's PID is drawn from the RNG when the Day Care makes it), a way to time the step that makes it, and a parent list per species: Pikachu, Clefairy,
  Jigglypuff, Togepi, Hitmonchan, Jynx, Electabuzz, Wobbuffet (holding the Lax Incense from Lost
  Cave room 11). Hitmontop then needs Lv 20 with Attack equal to Defense, read off the summary.
- **Link trades.** Two consoles (or mGBA's link) running FRLG, a trade program on both sides,
  and the held items: King's Rock (Sevault Canyon), Metal Coat (Memorial Pillar; Steelix and
  Scizor each use one), Dragon Scale (Water Path), Up-Grade (Rocket Warehouse). A trade keeps a
  shiny shiny.
- **Friendship.** A `candy_level` mode, or a walking loop, that levels until friendship reaches
  220 (a Luxury Ball adds 1 per gain); Golbat from Victory Road, Chansey from the Safari Zone's
  `wild_rng` (Safari Balls, not Luxury).
- **Unown.** An Unown-aware wild target (FRLG makes the PID until its letter matches the
  chamber's), Tanoby's chamber tables, and the Tanoby Key puzzle walked.
- **Entei, Suicune.** A FireRed save that chose Bulbasaur or Charmander, as for the Kanto
  starters (`requires: second save`).

## LeafGreen only

Marill, Azumarill, Slowking, Misdreavus, Sneasel, Remoraid, Octillery, Mantine, Magby, Azurill:
`"requires": "leafgreen"` in the file (the draft's LeafGreen columns, not re-walked).

## Not checked here

LeafGreen's rows (taken from the same tables, not walked) and the 170 "other game" rows. The
Lost Cave's incense rooms, Memorial Pillar's Metal Coat and the Togepi gentleman's terms are the
first draft's reading of pret's map scripts, not re-read (no map file holds them).
