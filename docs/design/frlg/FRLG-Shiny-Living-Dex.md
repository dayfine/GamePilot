# FRLG shiny living dex: tracker, layout and moves (2026-11-30)

The user's goal (2026-11-30): "plan catching all 151 (150?) pokemons as shinies -- the most
important thing to start with is to keep a status tracker so we know which is done and which is
not. Actually using a living index might actually be simplest? we can use box 8, 9, 10, 11, 12?
it's still early so moving the mons now might be easiest. The box census should write down where
each mon is right now, and we can compute where each should go, and have a move-from-to routine.
Then do it 10 at a time, save, and repeat."

The user's answers to the first draft's open questions (2026-11-30) are folded in below: Mew is
left out ("leave it out"), so the dex is 150; LeafGreen is "for later"; ACE stays and Box 1 is
found by "the star box name background"; duplicates and non-shinies go "in box1/2"; party shinies
stay "in the party for now as they might be used".

This doc plans the tracker first, then the box layout, absolute box numbers, the move routine and
the PRs. The save in mind is console B's FireRed (handoff 2026-11-30: Squirtle starter, Helix
fossil, Hitmonchan from the Dojo, `frlg.ace_setup`'s box-name code typed). Pret references are
pokefirered at `ce6406d`.

## 1. The status tracker

One table, 150 rows, one per national dex number #1-#150 (Mew is left out):

| Column | From |
|---|---|
| dex, species | pret `include/constants/species.h` |
| shiny owned (yes / no / unread) | the save's box census (`census.json`, `Census_cache`, keyed by save) |
| where (Box N slot P, party, or none) | the same census, with absolute box numbers (section 3) |
| how FireRed gets it | the requirement, `assets/shiny_living_dex.json` (hand-edited): a line's `also` and `evolve` |
| requires | the same line's `requires` (eggs, link trade, second save) and `only_in` (firered or leafgreen; section 7) |
| covered by | the requirement's `checkpoint`, plus each program's catch checkpoints |

**Obtainability** is plain data, typed by hand into the requirement (its first lines were read once
from pret's wild encounters, evolutions and map scripts; no script or asset keeps them). The save's
one-time choices (starter, fossil, Dojo) are its lines' `requires`. The boxes are the only truth for
what is owned. The reasoning behind the data, for B's choices:

| How in FireRed | n | Species |
|---|---|---|
| wild (grass, water, Rock Smash, rods) | 85 | everything not listed below |
| evolve a catch (level, stone) | 21 | Wartortle, Blastoise, Butterfree, Beedrill, Pidgeot, Raichu, Nidoqueen, Nidoking, Clefable, Wigglytuff, Vileplume, Arcanine, Poliwrath, Dodrio, Muk, Cloyster, Kingler, Exeggutor, Rhydon, Dragonite, Omastar |
| static (soft reset, static RNG) | 5 | Snorlax, Articuno, Zapdos, Moltres, Mewtwo |
| gift (one each) | 5 | Squirtle (starter), Hitmonchan (Dojo), Omanyte (Helix), Aerodactyl, Eevee |
| prize, not wild | 1 | Porygon |
| **eggs needed** (Day Care, Ditto) | 8 + 1 | Hitmonlee (Tyrogue from Hitmonchan, Lv 20 with Atk > Def), Farfetch'd, Lickitung, Mr. Mime, Jynx (Smoochum, Lv 30): in-game trades only, whose fixed personality and OT id (`ingame_trades.h`) are never shiny; Vaporeon, Jolteon, Flareon: one gift Eevee for four slots; and one more Omanyte for Omanyte + Omastar |
| **link trade** (trade evolution) | 4 | Alakazam, Machamp, Golem, Gengar |
| **LeafGreen save** | 13 | Sandshrew, Sandslash, Vulpix, Ninetales, Bellsprout, Weepinbell, Victreebel, Slowpoke, Slowbro, Staryu, Starmie, Magmar, Pinsir |
| **second save** (other choice) | 8 | Bulbasaur, Ivysaur, Venusaur, Charmander, Charmeleon, Charizard (starters), Kabuto, Kabutops (Dome fossil) |

So FireRed alone, on this save, can fill **125 of 150**; 116 without eggs (one Helix fossil fills
Omanyte or Omastar, not both). The 25 it can't: the 13 LeafGreen exclusives, the 4 trade
evolutions, the other 6 starter-line species and the Kabuto line. They are out of scope for now
(user: "we have a leaf green game but we can scope it for later"): a LeafGreen save exists, and
link trades come later. The tracker still lists them, as "requires: LeafGreen / link trade / second
save". The egg rows are what https://github.com/dayfine/GamePilot/issues/601 (egg RNG) decides on;
the gift rows are https://github.com/dayfine/GamePilot/issues/600.

**Where it lives.** The requirement is one file per game, not per program:
`src/games/pokemon/frlg/assets/shiny_living_dex.json`, format `gamepilot-living-dex/1` (generic to
Pokémon games, so BDSP can have its own file in it), read by every FRLG program through
`Dex_needs`. It is committed; the guide does not copy its list (the file is the one place to read
it), and it holds no run data. The National Dex's #152-#386 are in the same file, after the Kanto rows
(section 7).

**What a save has** is a second file, local and never in the repo: each census writes
`<GAMEPILOT_FRLG_CONFIG>/dex/<save key>.have.json` (`Dex_have`, format
`gamepilot-living-dex-have/1`: the save's key, `read_at`, `from` (the run's `census.json`),
`shiny` counts by the Pokémon's own species, and how many were `unchecked`). The requirement is
compared against it (`Dex_have.short`: a shiny counts toward its own line, else the line listing it
in `also`); a census run prints the count of lines still short. The per-save tracker is
local run data that CI cannot see, so it never goes into `docs/`: a command (working name
`gamepilot frlg-dex-status`, `--save console-<id>` or an mGBA state) joins the save's kept census
and the requirement, prints the table, and writes
`dex-status.md` and `dex-status.json` beside the census in `GAMEPILOT_FRLG_CONFIG` (`census/<key>`).
It is regenerated by rerunning the command; it runs no console. The census is the only truth for
"owned": a run's log lines and `dex_progress.json` are not consulted (`Census_command` replaced the latter).
"Shiny owned" counts a Pokémon only by its own species (a shiny Seadra fills #117, not Horsea's
row), unlike `Census_ledger.counted_as`, which serves catch targets.

## 2. Layout

Boxes 8-12 hold dex #1-#150 in national order: dex `n` goes to Box `8 + (n-1) / 30`, position
`(n-1) mod 30`, where position is the game's row-major index (row `p / 6`, column `p mod 6`; pret
`IN_BOX_ROWS` x `IN_BOX_COLUMNS`). Mew (#151) has no slot.

The census's `slot` is the walk's order, which snakes (`Pc_box_walk.move_from`: right along even
rows, left along odd ones), not the game's position: position = `row * 6 + col`, with `row = k / 6`
and `col = k mod 6` on even rows, `5 - k mod 6` on odd ones. Phase 2 records the position in the
census so nothing downstream converts again.

**What is in Boxes 8-12 now.** On B, the census of 2026-11-30 (`box-census-testing-6`) found
Pokémon only in walked boxes 1-3 and 5, and walked box 3 is Box 1 (section 3), so Boxes 8-12 are
walked 10-14, all empty. The batch program checks this before its first move anyway: anything in a
dex box that is not that slot's shiny is moved out first (section 4).

**Holding boxes: Boxes 1 and 2.** The user: "put them in box1/2". Shiny duplicates (the stock for
evolutions: a second Dratini for Dragonair) and non-shinies are gathered into Boxes 1 and 2, 60
slots. No spill-over (user: spilling into Boxes 4-7 is "OK but likely YAGNI"): past 60 the planner
fails as `no_room` before its first move and the tracker prints `holding boxes full`, so the user
can release or trade some. Boxes 13 (slot 7 on) and 14 are never used, for ACE.

**Party.** Party shinies stay in the party (user: "leave in the party for now as they might be
used"). The tracker counts a party member as owned, its row reads "party", and its dex slot stays
empty; the planner never moves a party member. A boxed shiny of the same species still fills the
slot.

**Intake box.** A catch with a full party goes to the current box (pret `pokemon.c`: `SendMonToPC`
starts at `StorageGetCurrentBox`), and the PC reopens on it. So every batch leaves the PC on the
first of Boxes 4-7 with room, never a dex or holding box; the next batch files the catches.

## 3. Absolute box numbers

FRLG shows a box's name, never its number, and the PC opens on the box last viewed
(`gPokemonStoragePtr->currentBox`), so today's census numbers boxes from wherever the walk starts.
B's names are `frlg.ace_setup`'s ARM code (`ace_presets.json`, `docs/design/frlg/FRLG-ACE-Execution.md`):
Box 1 `xFUnDRRn` ... Box 11 `xn`, Boxes 12-14 `A`, with Boxes 5-8 depending on the last item made.
ACE stays (user, 2026-11-30), so the boxes are not renamed.

**Box 1 by its wallpaper.** The user: "yes, we should check the star box name background as
box1". On B, Box 1's wallpaper is Stars, and no other box's is: a new save gives box `i` (from 0)
wallpaper `i mod 4`, Forest, City, Desert, Savanna (`SetBoxWallpaper(boxId, boxId %
(MAX_DEFAULT_WALLPAPER + 1))`, pret `src/pokemon_storage_system_menu.c`; `WALLPAPER_STARS` is
12 in `include/pokemon_storage_system.h`), and Stars comes only from the box's WALLPAPER menu. The
title strip shows the wallpaper's band behind the name, and the census already keeps each walked
box's title frame (`kept-box-<n>-1.png`). So the census finds the one walked box `w1` whose title
background is Stars and numbers the rest by walk order: `absolute = (walked - w1) mod 14 + 1`. No
Stars box, or two, fails as `box_one_unread` and keeps the relative numbers.

**Cross-check by title.** `Frlg_text.Box_title` already matches these names (measured on mGBA on
all 16 wallpapers with the bag-prep names, nearest wrong name 0.011). The census reads each title
against the candidates (the `get_item_999` names, every item's Boxes 5-8, the default
`BOX1`-`BOX14`) and fails as `box_numbers_disagree` if a unique read names another box than the
wallpaper's numbering. It reads frames the census keeps already, with no button press, so it stays.
The three `A`s check nothing.

**The reader.** A title-background reader, `Box_wallpaper` in `games/pokemon/frlg/readers/`: the
title strip outside the name's text, scored against the wallpapers' title bands from pret
`graphics/pokemon_storage/wallpapers/<name>/tiles.png` and `tilemap.bin` (Stars:
`wallpapers/stars/`, loaded as `sWallpaperTiles_Stars` in `src/pokemon_storage_system_graphics.c`).
It answers Stars or not, and scores the other 15 for headroom. Like every colour reader it gets the
perturbation test and a headroom report (the nearest other wallpaper's distance), on B's kept title
frames and on mGBA.

**What B's kept frames show.** In `2026-11-30-01-box-census-testing-6` (all 14 walked boxes),
walked box 3 is the only Stars title (purple band, stars, rainbow), and its title reads `xFUnDRRn`,
Box 1's name. So `absolute = walked - 2` (mod 14): walked 1-2 are Boxes 13-14 (Box 14 titled `A`),
walked 4 is Box 2 (`...o/E!n`, City bricks), 5 is Box 3 (Desert), 6 is Box 4 (`E?BRm`, Savanna),
and 14 is Box 12 (`A`, Savanna); every other wallpaper is the default `(box - 1) mod 4`.
`testing-3`, which failed after walked box 5, shows the same Stars and `xFUnDRRn` at walked 3 (its
walked box 1 frame is the PC menu, kept too early). This agrees with the "?" check: walked box 5
slot 1 read `unread`, which is 0x0351 at Box 3 slot 1, where `ace_setup` leaves it. So B's PC opened
on Box 13, and the boxed Pokémon are in Box 13 (3 shinies, two of them in slots 10-11), Box 14 (21
shinies), Box 1 (15, of which Mr. Mime, Farfetch'd and Parasect are not shiny) and Box 3 (the "?"
and a Rattata). Boxes 13-14 hold Pokémon the ACE code needs gone (FRLG-ACE-Execution.md, "Box 13
slot 7 onward and all of Box 14 empty"); the moves empty them as a side effect.

## 4. The move routine

**Planner (pure).** Input: the census with absolute boxes and positions, the layout, and the
frozen slots. Output: moves `{from: (box, pos), to: (box, pos), species}` in batches of 10.

- For each dex slot not already holding its own shiny: one shiny of that species from outside the
  dex boxes (a party member is never taken), the lowest box and position first.
- A dex slot holding anything else is emptied first, to its own dex slot when it is a shiny whose
  slot is free, else to the holding boxes.
- Every other boxed Pokémon outside Boxes 1-2 (a shiny duplicate or a non-shiny) moves to Boxes
  1-2, first empty position; past 60, `no_room` (section 2).
- Every move goes to an empty slot (PLACE); a cycle is broken through a free slot in Boxes 4-7.
  SHIFT is never used.
- **Frozen**, never a `from` or a `to`: 0x0351 (Box 3 slot 1 on an ACE save; any census entry
  whose species did not read), the ACE partner MIMIEN, and Box 13 slot 7 on and Box 14 as targets.
- The "?" is never picked up or opened. The hand may pass over it (the census does, and only
  PKMN DATA is drawn), but the planner's hand routes in its box avoid its slot anyway.

**On the game (`game_steps`, from MOVE POKéMON's box screen).** Per move: the title to the source
box, LEFT or RIGHT the shorter way round the 14 (`HandleInput_BoxTitle`, which scrolls whether or
not a Pokémon is held); the hand to the position; PKMN DATA must read the expected species; A opens
the menu, whose row 0 must read MOVE (`SetMenuTextsForMon`: MOVE, SUMMARY, WITHDRAW, MARK, RELEASE,
CANCEL); A grabs (`MonPlaceChange_Grab`, pokemon_storage_system_data.c). Then the title to the
target box, the hand to the position, A, and row 0 must read PLACE: `SetMenuTextsForMon` shows
SHIFT over an occupied slot, which the routine refuses (B, fail). A places
(`MonPlaceChange_Place`, `SetPlacedMonData`), and PKMN DATA must read the species back. Normal hand
only: SELECT's multi-move hand (`ToggleCursorMultiMoveMode`) turns A on a Pokémon into a box
selection (`HandleInput_InBox_Normal`, `INPUT_MULTIMOVE_START`). B while holding is refused by the
game ("You're holding a POKéMON!", pokemon_storage_system_tasks.c), so leaving is only between
moves.

**Batch.** Fly to Celadon and its Center's PC (as `00-box-census`), MOVE POKéMON, up to 10 moves,
the title to the first of Boxes 4-7 with room, B out, save. Before the save, the batch writes `pending.json` (its
moves) beside the census; after the save it applies them to the kept census (`Census_cache.store`,
not a new walk: a move does not change shininess) and deletes `pending.json`.

**Resume.** A batch fails before its save: soft reset; the save is the last batch's, the kept census
is still right, and the next run replans. A run that dies between the save and the census update
leaves `pending.json`: the next run first reads the first pending move's `to` and `from` slots by
PKMN DATA; moved means the save holds the batch, so it is applied; not moved means it is dropped;
anything else means a full census. A full census (19 min with every summary) is also the end of
the last batch's check.

## 5. Phases and PRs

1. **Tracker.** The requirement for all 150 (hand-edited), the status command from a kept census
   (relative boxes until 2). No console: run it on B's kept census.
2. **Absolute box numbers.** The `Box_wallpaper` reader with its perturbation and headroom tests;
   `box_census` finds Box 1 by it and cross-checks the titles; `census.json` v2 with `box`
   absolute, `walked`, and `position` (a format change: structural). Tests on the kept title
   frames. mGBA: a census on the ACE copy of
   `02-write-ace-mail.end.ss` with Box 1's wallpaper set to Stars once by hand, 0x0351 at Box 3
   slot 1. Console B: one census; confirm walked 3 reads as Box 1 and Boxes 8-12 are empty.
3. **Move action.** The planner (pure, tested on B's census and made-up cycles) and `move_pokemon`
   (`{"from": [box, pos], "to": [box, pos], "species"}`) with `fake_game_steps` tests for the menu
   reads and the SHIFT refusal. mGBA: three moves, one across the 14 to 1 wrap, one onto an occupied
   slot (refused). Console B: one move of a non-shiny and back.
4. **Batch program** `frlg.living_dex` (registry entry, guide page, `--options batch=10`). mGBA: two
   batches, then one killed before its save and one after it, each resumed. Console B: the real
   batches until the planner has nothing left, then a full census and the tracker.
5. **The gaps.** In order: the wild and evolution rows `frlg.dex_collection` and
   `frlg.dex_evolutions` don't cover yet, the gifts (#600), the statics (Static RNG), then the egg
   rows (#601). A catch lands in the party or, with a full party, the intake box; the next batch
   files the boxed ones.

## 6. Open questions

None; the user answered the last one (no spill-over past 60), and the six of sections 8-9
(2026-12-12).

## 7. The National Dex beyond #151 (2026-12-10)

The sections above stop at #151. Console B's FireRed has the National Dex, so this section lists
what FireRed can add from #152-#386, how each would be caught shiny (an RNG action, a Luxury Ball,
one per species, later stages evolved from their own copy with Rare Candies), and which need a
program we don't have. Its rows are in the same file, `shiny_living_dex.json`, after the Kanto ones.

Sources: pret pokefirered `ce6406d` (`src/data/wild_encounters.json`, `evolution.h`,
`ingame_trades.h`, `species.h`), PokemonSimulation's FireRed maps (items, boulders, gates) and
`assets/encounter_slots_firered.json` (the tables `wild_rng` searches). Of the 235 species
#152-#386, 46 are in both games, 9 only in FireRed and 10 only in LeafGreen: **55 per FireRed
save, 56 per LeafGreen save**. The species available only in other games (Ruby, Sapphire,
Emerald, Colosseum, XD, events) are not listed.

### The 55, by how we would get them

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
- **(c) static, gift or roamer: 5.** Lugia and Ho-Oh (`frlg.legendaries`), Deoxys
  (`frlg.legendaries`), Raikou (`frlg.roaming_rng`; this save's roamer, from Squirtle), and
  Togepi: an egg from the Water Labyrinth's gentleman, which needs a `gift_rng` target first
  (#600 tracks gifts).
- **(d) needs a new program or a second save: 19.** Eggs: Pichu, Cleffa, Igglybuff, Togetic (a
  second Togepi), Tyrogue, Hitmontop, Smoochum, Elekid, Wynaut. Link trades: Politoed, Steelix,
  Scizor, Kingdra, Porygon2. Friendship: Crobat, Blissey. Unown. Entei and Suicune (the roamers of
  a Bulbasaur or Charmander save).

### The FireRed rows, checked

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
| 201 | Unown | d | Tanoby chambers 100% Lv25 (letter-bound PID; [FRLG-Unown.md](FRLG-Unown.md)) | Tanoby Key puzzle |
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
| 249 | Lugia | c | Navel Rock; frlg.legendaries | Mystic Ticket (ACE) |
| 250 | Ho-Oh | c | Navel Rock; frlg.legendaries | Mystic Ticket (ACE) |
| 335 | Wynaut | d | breed Wobbuffet + Ditto, Lax Incense (Lost Cave) | Four Island Day Care |
| 385 | Deoxys | c | Birth Island; frlg.legendaries | Aurora Ticket (ACE) |

**Corrections to the first draft.** Sentret's Seven Island grass is the Sevault Canyon *Entrance*,
not the Canyon. Phanpy is 20% Lv15 in the Canyon and 15% Lv10-15 in the Entrance. Murkrow is 20%
only in Lost Cave rooms 11-14 (5% Lv22 in rooms 1-10, the table `wild_rng` has as `lost_cave`).
Magcargo's one wild source is B3F's Rock Smash, which `wild_rng` can't trigger: it is now a
second Slugma evolved at Lv 38 (Slugma `wanted` 2, `also` Magcargo). Wobbuffet's Cerulean Cave rate
is 1-5% by floor. Bellossom's Sun Stone in Ruin Valley (43, 32) sits behind three Strength
boulders. Unown's seven chamber tables are in `encounter_slots_firered.json`.

**Mt. Ember's Ruby Path (Slugma, Magcargo).** Not "after Blaine": the mouth (42, 39) is rock on
the map until Celio asks for the Ruby, which he does only with the National Dex
(`OneIsland_PokemonCenter_1F_EventScript_CelioRequestRuby` sets his VAR to 4;
`MtEmber_Exterior_OnLoad` then opens the metatile), and the two Rocket grunts in front of it
leave once both are beaten (`FLAG_HIDE_MT_EMBER_EXTERIOR_ROCKETS`). That is
`frlg.sevii_story` 07-08, already run on B. Inside, B1F and B2F are reachable with no boulder
pushed (B2F: Slugma 60%); B3F (100%, and Rock Smash) is past B2F's three boulders (09-ruby-path).

### Plan

Each plan is a `dex_collection` checkpoint that starts outdoors in Kanto and takes the Seagallop
from Vermilion (Fly from the Sevii Islands reaches no Kanto town). It catches with `wild_rng`, sails
back, and ends healed at Vermilion's Center with the catch deposited.

Each plan is one species: a round trip, Vermilion → Seagallop → island → catch → back. Plans that
share an island run one after another; the numbers are their `dex_collection` checkpoints
(`78-natu` and on):

1. **Sun Stone** from Ruin Valley (behind three Strength boulders), for Bellossom at the end.
2. **Six Island:**
   - Ruin Valley: Natu and Xatu, Yanma, Wooper and Quagsire, Wobbuffet (`78` to `81`).
   - Pattern Bush: Spinarak and Ariados, Ledyba and Ledian, Heracross (`82` to `84`).
   - Water Path, Super Rod: Qwilfish (`85`).
3. **Seven Island:**
   - Sevault Canyon Entrance: Sentret and Furret (`86`).
   - Sevault Canyon: Phanpy and Donphan (20%, against the Entrance's 15%), Skarmory, Larvitar,
     Pupitar, Tyranitar (`87` to `89`).
4. **Five Island Meadow:** Hoppip, Skiploom, Jumpluff (`90`).
5. **Four Island, Icefall Cave 1F:** Swinub and Piloswine (`91`), Delibird (`92`).
6. **One Island, Ruby Path B2F:** Slugma, Magcargo (`93`, by Kindle Road; no boulder pushed).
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
- Escape Ropes for the cave trips (`91` to `93`): Fly works only once out of the cave.
- Two things the simulator can't confirm: Fly out of Pattern Bush, and the walks that follow a
  catch or candy step (14 of 216; the Kanto plans have the same gap).

The plans are generated (one per species, as the Kanto ones in `dex_collection`) and land in the
program's plan folder trip by trip, each after its trip passes on the console.

### (d): what each new piece would need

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
- **Unown.** The letter-bound PID and the chamber tables are in `Frlg_rng`, and the
  hunt can aim for a letter. The Tanoby Key has its plans (`118`, `119`). Still needed: the places of
  the six chambers past Monean and the trip plans ([FRLG-Unown.md](FRLG-Unown.md)).
- **Entei, Suicune.** A FireRed save that chose Bulbasaur or Charmander, as for the Kanto
  starters (`requires: second save`).

### Version exclusives

Either game may be run, so the file marks each version exclusive line with `"only_in"` and a
save's census wants its own game's lines and the lines both games have (Dex Collection's
`--options game=firered|leafgreen`, FireRed when not given). A line is exclusive by its own wild
slots or by the species it evolves or breeds from. Kanto's are by wild slot only:
`encounter_slots_firered.json` and `encounter_slots_leafgreen.json` differ by these species, and
pret's in-game trades and prizes give none of them to the other game.

| Game | Kanto (#1-#151) | #152-#386 |
|---|---|---|
| FireRed | Ekans, Arbok, Oddish, Gloom, Vileplume, Psyduck, Golduck, Growlithe, Arcanine, Shellder, Cloyster, Electabuzz, Scyther | Wooper, Quagsire, Murkrow, Qwilfish, Delibird, Skarmory; Bellossom (Gloom), Scizor (Scyther), Elekid (Electabuzz) |
| LeafGreen | Sandshrew, Sandslash, Vulpix, Ninetales, Bellsprout, Weepinbell, Victreebel, Slowpoke, Slowbro, Staryu, Starmie, Magmar, Pinsir | Marill, Azumarill, Misdreavus, Sneasel, Remoraid, Octillery, Mantine; Azurill (Marill), Slowking (Slowpoke), Magby (Magmar) |

An exclusive's other needs stay in `requires`: Scizor and Slowking a link trade, Elekid, Magby
and Azurill eggs.

### Not checked here

LeafGreen's rows (checked against `encounter_slots_leafgreen.json`, not walked). The Lost Cave's incense rooms, Memorial Pillar's Metal Coat and the Togepi gentleman's terms are the
first draft's reading of pret's map scripts, not re-read (no map file holds them).

## 8. Boxes and eggs beyond #151 (2026-12-11)

The user asked (2026-12-11): "plan out how to store the 151+ in the boxes - do we need to use
boxes 4-8?" and "we need egg RNG?".

### Boxes 5-7 hold #152-#386

A national-order layout of all 386 needs 13 boxes, which would overlap the holding boxes (1-2)
and the boxes ACE keeps (13 from slot 7, 14). Only 65 species past #151 can come to a FireRed or
LeafGreen save at all (46 in both, 9 FireRed only, 10 LeafGreen only; section 7), so they are
packed in national order into Boxes 5-7 (90 slots), each at a fixed position. Species the save
can't have yet (LeafGreen only, link trades, eggs, second save) keep their slot empty, so later
arrivals never shift the rest. The 25 spare slots stay at the end of Box 7; section 11 gives 18 of
them to extras.

| Box | Holds |
|---|---|
| 1-2 | holding: duplicates and non-shinies (section 2) |
| 3 | spare: holding overflow, if ever needed |
| 4 | intake: catches land here and a batch leaves the PC open on it (section 2) |
| 5-7 | #152-#386, the 65 FRLG species in national order |
| 8-12 | #1-#150 (section 2) |
| 13 (slot 7 on), 14 | kept for ACE (section 3) |

The positions are data: each line past #151 in `shiny_living_dex.json` gets its box and position,
so the planner reads the layout instead of computing it from the dex number.

### The living dex file (2026-12-13)

The user asked (2026-12-13): "do we have a local file that maps to living index status which we
can rely on and update every time we deposit into living index?" Each save gets one, local and
never in the repo: `<GAMEPILOT_FRLG_CONFIG>/dex/<save key>.living-dex.json` (`Living_dex_file`,
format `gamepilot-living-dex/1`). It has one row per living-dex slot (Boxes 5-12, 215 slots):
box, position, the species the slot is for, what the census holds there, whether it is shiny,
and a status:

| Status | Means |
|---|---|
| `filled` | a shiny of the slot's species is in it |
| `waiting` | a shiny of the stage before a link-trade evolution is in it (a Machoke in Machamp's slot, `"waits": "link trade"`), from the requirement's `evolve` steps with `trade` |
| `borrowed` | the save owns the slot's shiny but keeps it elsewhere on purpose; `"where"` is `daycare` (an egg RNG parent at the Four Island Day Care) or `party` (a program uses it) |
| `empty` | nothing is in it |

A slot holding anything else (another species, or one not shiny or not read) is `other`. The
summary counts each, and `owned` is filled plus borrowed.

Borrowed shinies are listed in a second local file beside it, `<save key>.borrowed.json`
(`Living_dex_borrowed`, format `gamepilot-living-dex-borrowed/1`: species to `daycare` or
`party`), set and cleared by hand for now (`Living_dex_borrowed.borrow` and `give_back`; a
`gamepilot` subcommand is a follow-up). A census never downgrades a borrowed slot to empty: it
keeps the entry until it finds the shiny back in its slot (the entry is cleared) or in the party
(`where` becomes `party`).

**Contract: deposit to its own slot, update the file.** The file follows the boxes between
censuses only through moves the series runner knows:

- Each census writes it, after settling the borrowed list.
- Each living-dex batch writes it from the kept census with that batch's moves applied.
- A checkpoint pass whose only box changes are `pc_deposit` events with a `"to"` (a box slot, or
  `living_dex`: the species' own slot) puts each deposit in its slot in the kept census, in
  `.have.json` and in this file, and the census stays fresh (`Census_after_pass`,
  `Box_deposits`). A deposit of a catch made by an RNG catch action is recorded as shiny.
  The plan's withdraws of a named species or slot, its Day Care moves and its party swaps are
  followed too, all in plan order.
- `Box_deposits` is an allow-list: every other event must be of a kind known to put no Pokémon
  in a box (walks, travel, field moves, battles that catch nothing, shops, heals, saves, menus,
  talks and scenes). A Pokémon comes into the save only through an action that obtains it (a
  catch, `gift_rng`, `revive_fossil`, a prize), and the plan files it with its deposit.
  Anything else (an in-game trade; a
  deposit with no `"to"`; a withdraw of no named species; an action not on the list; a catch
  the plan does not deposit; a party swap while a catch is in the party; an event that may
  change a party member's species; a partial run) marks the census out of date and sets the file's `stale_since`. The next census rewrites it.

So a catch plan keeps the file current by depositing its shiny with `"to": "living_dex"`. The
RNG catch fragments (wild and `gift_rng`) deposit with `"to": "living_dex_if_free"`: the
species' slot when it is empty, else the slot of each stage it can evolve into, nearest first
(the `"evolve"` steps of `shiny_living_dex.json`: a second Larvitar waits in Pupitar's slot, a
third in Tyranitar's, to be evolved there later), else the PC's next free place, which marks the
census stale like a deposit with no `"to"`. The other dex catch plans still deposit with no
`"to"`.

### Eggs need RNG

Eggs are the largest bucket left: 9 Kanto slots (Hitmonlee from a Tyrogue; Farfetch'd,
Lickitung, Mr. Mime and Jynx, whose only FireRed copies are never-shiny in-game trades; Vaporeon,
Jolteon and Flareon past the one gift Eevee; a second Omanyte) and 9 past #151 (section 7's (d)).
Without RNG an egg is shiny 1 time in 8192, too slow for 18 hatches, so the egg target in
`Frlg_rng` and a Four Island Day Care program (#601) are the next pieces after the wild trips.
First check how FRLG makes an egg's PID (when each half is drawn) and whether Ten Lines covers
FRLG eggs. Writing the Pokémon with ACE instead would be faster but is not RNG; that is the
user's call.

## 8. Trade evolutions (2026-12-12)

The user asked (2026-12-12): "we should plan for the linked trade ones too", and "we should plan
for the ones that can evolve further in later games, like 波克基斯 (Togekiss) 梦妖 (Misdreavus →
Mismagius) to name a few". Sections 8-10 answer both. Today the requirement file lists each trade
evolution as its own line with `"requires": "link trade"` and the reason "not planned", and counts
nothing for evolutions that only later games have.

Sources: pret pokefirered (`ce6406d` locally, map files from `master`): `src/pokemon.c`
(`GetEvolutionTargetSpecies`), `src/trade.c`, `src/data/pokemon/species_info.h`, and the map
files of Sevault Canyon, Memorial Pillar, Water Path and the Rocket Warehouse. Evolution chains are
from PokeAPI (`/pokemon-species/<name>` then `/evolution-chain/<id>`), fetched for all 215 species
the file lists (its lines and their `also` stages). The catch checkpoints are the files in
`src/games/pokemon/frlg/programs/dex_collection/plans/`.


FireRed and LeafGreen have 10 trade evolutions: the 4 Kanto ones and 6 Gen II ones with a held
item. Each one needs **one more copy of the stage that is sent**: one copy stays in its own slot and
the other is traded away, evolves on the partner's save and is traded back. A trade keeps the
Pokémon's personality value (so it stays shiny) and its original trainer, so the returned Pokémon
is this save's own and obeys.

| Evolves into | Send one more | Held item: where in FRLG | only_in | Partner save needs the National Dex | Copy caught by |
|---|---|---|---|---|---|
| Alakazam | Kadabra | none | both | no | Abra, `45-abra`, Rare Candies to Lv 16 |
| Machamp | Machoke | none | both | no | `61-machoke` |
| Golem | Graveler | none | both | no | Geodude, `43-geodude`, Rare Candies to Lv 25 |
| Gengar | Haunter | none | both | no | `48-haunter` |
| Politoed | Poliwhirl | King's Rock: one ball, Sevault Canyon (18, 45) | both | yes | `67-poliwhirl` |
| Slowking | Slowpoke | King's Rock: the same ball, so a LeafGreen save needs a second | leafgreen | yes | none yet (LeafGreen) |
| Steelix | Onix | Metal Coat: one ball, Memorial Pillar (4, 47) | both | yes | `62-onix` |
| Scizor | Scyther | Metal Coat: a second one, copied with the Mail Glitch | firered | yes | `10-scyther` |
| Kingdra | Seadra | Dragon Scale: one ball, Water Path (17, 87) | both | yes | `69-seadra` |
| Porygon2 | Porygon | Up-Grade: one ball, Rocket Warehouse (4, 5) | both | yes | `55-porygon` (Game Corner prize) |

**Counts.** A FireRed save needs 9 more copies (every row but Slowking); a LeafGreen save 9 too (every
row but Scizor), each traded there and back. Trades can
be chained: the partner sends back the last evolved Pokémon in the same trade that takes the next
copy, so n evolutions take n + 1 trades, the first and last swapping a filler. The items: one each
from the four balls, plus a second Metal Coat on FireRed (Steelix and Scizor) or a second King's
Rock on LeafGreen (Politoed and Slowking). No wild Pokémon in FRLG holds any of the four
(`species_info.h` gives them only to Politoed, Slowking, Steelix, Kingdra and Porygon2), so the
second item is a Mail Glitch copy (`frlg.mail_glitch`'s item duplication copies a held item). The
item is used up by the evolution. All four balls are on the Sevii Islands past Rainbow Pass, which
console B's save has reached; no plan picks them up yet.

**The partner's National Dex.** pret's `GetEvolutionTargetSpecies` evolves a Pokémon by a held
item into a species past #151 only when the save doing the evolving has the National Dex, and
`trade.c` refuses to send or receive a species past #151 without it (`CANT_TRADE_NATIONAL`). So
the 4 Kanto trades work with any partner save that has the Pokédex (the Cable Club opens then);
the 6 item trades need a partner with the National Dex.

### What is known and what is not

Known:
- FRLG trades through the Cable Club (Pokémon Center 2F, link cable) and the Union Room (Wireless
  Adapter). One trade moves one Pokémon each way; many trades fit in one session.
- Console B runs the FireRed save in the Switch GBA app (Squirtle, National Dex, Sevii 4-7
  open). A LeafGreen save exists (section 1).
- mGBA links several of its own windows by an emulated cable. That can be the test bed for a trade
  program, but trades there do not reach a Switch save.

Decided (user, 2026-12-12):
- The Switch GBA app links FRLG saves, and partner saves will be on other Switches (more saves
  to come), not a second account on B. A trade program drives two consoles: both daemons, a
  meeting point (both in the Trade Center at the same menu step), both consoles free for its
  length.
- The second Metal Coat (and any later Up-Grade) is copied with the Mail Glitch or written with
  ACE, not skipped.
- Trades wait: the egg program (#601) comes first, trades are not urgent.

## 9. Evolutions that only later games have (2026-12-12)


From the PokeAPI chains of all 215 species, 21 FRLG species evolve in Gen II, IV, VI, VIII or IX
into a species FRLG can't make (Espeon and Umbreon are Gen II, but evolve by friendship at a time
of day, and FRLG has no clock: pret's `EVO_FRIENDSHIP_DAY` and `EVO_FRIENDSHIP_NIGHT` cases are
commented out). Each needs **one more copy of the stage named**, kept unevolved until it can move
to a later game. Four more lines gained a pre-evolution in Gen IV; those come from breeding in a
later game and need no copy here, since a shiny parent does not make a shiny egg.

| Later species | Gen | Keep one more | How it evolves there (PokeAPI) | only_in | Copy caught by |
|---|---|---|---|---|---|
| Magnezone | 4 | Magneton | Thunder Stone (SwSh, BDSP); level up at a magnetic field | both | `18-magneton` |
| Lickilicky | 4 | Lickitung | level up knowing Rollout | both | eggs |
| Rhyperior | 4 | Rhydon | trade holding a Protector; Protector in Legends: Arceus | both | Rhyhorn, none yet; Rare Candies to Lv 42 |
| Tangrowth | 4 | Tangela | level up knowing Ancient Power | both | none yet |
| Electivire | 4 | Electabuzz | trade holding an Electirizer; the item in Legends: Arceus | firered | `46-electabuzz` |
| Magmortar | 4 | Magmar | trade holding a Magmarizer; the item in Legends: Arceus | leafgreen | none yet (LeafGreen) |
| Porygon-Z | 4 | Porygon2 | trade holding a Dubious Disc; the item in Legends: Arceus | both | `55-porygon`, traded with a second Up-Grade (Mail Glitch) |
| Togekiss | 4 | Togetic | Shiny Stone | both | eggs (Togepi) |
| Yanmega | 4 | Yanma | level up knowing Ancient Power | both | `79-yanma` |
| Mismagius | 4 | Misdreavus | Dusk Stone | leafgreen | none yet (LeafGreen) |
| Honchkrow | 4 | Murkrow | Dusk Stone | firered | none yet (Lost Cave) |
| Weavile | 4 | Sneasel | level up at night holding a Razor Claw | leafgreen | none yet (LeafGreen) |
| Mamoswine | 4 | Piloswine | level up knowing Ancient Power | both | Swinub, `91-swinub`, Rare Candies to Lv 33 |
| Leafeon | 4 | Eevee | Leaf Stone (SwSh, BDSP, SV); level up by a Moss Rock | both | eggs |
| Glaceon | 4 | Eevee | Ice Stone (SwSh, BDSP, SV); level up by an Ice Rock | both | eggs |
| Sylveon | 6 | Eevee | level up knowing a Fairy move with high friendship | both | eggs |
| Espeon | 2 | Eevee | level up with high friendship by day | both | eggs |
| Umbreon | 2 | Eevee | level up with high friendship at night | both | eggs |
| Kleavor | 8 | Scyther | Black Augurite (Legends: Arceus only) | firered | `10-scyther` |
| Annihilape | 9 | Primeape | use Rage Fist 20 times (SV) | both | `64-primeape` |
| Dudunsparce | 9 | Dunsparce | level up knowing Hyper Drill (SV) | both | none yet (Three Isle Port) |
| Munchlax | 4 | none | pre-evolution: Snorlax bred holding a Full Incense | both | - |
| Mime Jr. | 4 | none | pre-evolution: Mr. Mime bred holding an Odd Incense | both | - |
| Happiny | 4 | none | pre-evolution: Chansey or Blissey bred holding a Luck Incense | both | - |
| Mantyke | 4 | none | pre-evolution: Mantine bred holding a Wave Incense | leafgreen | - |

**Eevee (user, 2026-12-12): "just 3-4 should be good enough, we have a few shinies from later
game".** Eevee stays at its 4 copies (Eevee, Vaporeon, Jolteon, Flareon); the five later
Eeveelutions come from shiny Eevee already caught in later games, so their rows keep no copy here.

**Counts.** 13 more copies on a FireRed save (the 21 rows with a copy, less the 5 Eevee rows and
Magmortar, Mismagius and Weavile) and 13 on a LeafGreen save (less Electivire, Honchkrow and
Kleavor instead). On FireRed, 2 of the 13 are eggs (Lickitung, Togetic) and 11 are catches, 6 of
them with a checkpoint today. (Section 11 replaces the rest of this paragraph and drops Porygon-Z's
copy.) They live in Box 2 (user: "box 2 ideally, as 3 has the ACE mon"),
beside the trade copies waiting for a partner; Box 2 is a holding box (section 2), so the 60-slot
holding limit counts them.

**Not counted.** Perrserker, Sirfetch'd, Mr. Rime, Clodsire, Overqwil and Sneasler, and Galarian
Slowbro and Slowking, evolve only from a regional form (Galarian Meowth, Farfetch'd, Mr. Mime and
Slowpoke, Paldean Wooper, Hisuian Qwilfish and Sneasel), which FRLG doesn't have. Regional forms of
Kanto species (Alolan Raichu, Exeggutor, Marowak) are forms of a species FRLG already fills.

**The gate.** These copies are worth keeping only if a Pokémon can leave this save. The user
(2026-12-12): Pokémon can leave the Switch GBA app's save, so the copies are wanted.

## 10. Ledger change for sections 8 and 9


**Trades as evolve steps.** A trade evolution becomes a step of the sent stage's line, the same way
stones and levels are: the evolved species moves into that line's `also`, its own entry goes, and
the line's `wanted` grows by one. The step takes `"trade"` with the held item, or `null`:

```json
{
  "species": "haunter",
  "wanted": 2,
  "why": "Gengar evolves only by a link trade: a second Haunter traded there and back",
  "checkpoint": "48-haunter",
  "also": ["gengar"],
  "evolve": [{ "from": "haunter", "into": "gengar", "trade": null }]
}
```

Politoed's step is `{"from": "poliwhirl", "into": "politoed", "trade": "kings-rock"}` on the
Poliwhirl line. `Dex_needs` decodes the step as a new `Evolve_catch.step` kind (`Trade of string
option`) beside `Level` and `Stone`; `dex_evolutions` skips trade steps, and the trade program reads
them. A line's `requires` drops "link trade", since its steps say so; the Gen II rows' National Dex
need follows from the species number.

**Later games as a list beside `evolve`.** Each line with a later evolution gets `"later"`, one
item per later species, naming the stage kept and how it evolves there:

```json
"later": [{ "keep": "magneton", "into": "magnezone", "how": "Thunder Stone (SwSh, BDSP)" }]
```

`later` is counted apart from `wanted`: the ledger gains `wanted_with_later` (`wanted` plus the
number of `later` items), so the FRLG dex's own progress stays readable; the census wants the later
copies too, since they can leave the save. The decoder checks that `keep` is the
line's species or one of its `also` stages.

Both changes stay in format `gamepilot-living-dex/1`: they add optional fields, and a file without
them reads as today. The code change is in `dex_needs.ml`, `Evolve_catch` and `dex_evolutions`, with
`test_dex_needs.ml` cases for a trade step, an unknown item and a `later` item whose `keep` is not
in the line. It is its own PR, after the egg program.

## 11. What is left and where everything goes (2026-12-24)

The user (2026-12-24): "let's designate slots in our boxes for these extras, including the ones that
will [come] from leaf green", and, on Unown's 28 forms, "yes all 28, plan for it". This section is
the plan for console B's FireRed save, which holds 174 of the 215 living-dex shinies. Positions count
from 0 (section 2). What a save holds today is in its local files (section 8), not here.

### The boxes

| Box | Holds |
|---|---|
| 1 | holding: shiny duplicates, non-shinies |
| 2 | Unown: B to Z at positions 1-25, `!` 26, `?` 27 ([FRLG-Unown.md](FRLG-Unown.md)); position 0 stays empty, as A is the living dex's own Unown |
| 3 | position 0 is ACE's glitch Pokémon, never moved or released; ACE swaps through position 1; the rest is spare for plain catches, never shinies |
| 4 | intake, now full of plain catches |
| 5-7 | #152-#386 (section 8): Box 7 uses positions 0-4 |
| 7, positions 6-23 | extras kept for evolutions of later games (below); 5 and 24-29 stay free |
| 8-12 | #1-#150 |
| 13 (slot 7 on), 14 | kept for ACE |

Box 2 is a holding box until its Pokémon are moved to Box 1. `frlg.living_dex` still gathers
duplicates into Boxes 1 and 2, so it must not run on this save until it knows these slots.

### Living-dex slots left: from this save

| Species | Slot (box/position) | How |
|---|---|---|
| Togepi | 5/10 | egg, Togetic and Ditto |
| Togetic | 5/11 | a second Togepi egg, friendship by Rare Candies |
| Unown (A) | 5/27 | Monean Chamber |
| Hitmontop | 6/19 | a shiny Tyrogue from an egg, vitamins until Attack equals Defense, then Lv 20 |
| Blissey | 6/23 | a second Chansey: three Safari rounds of 16 tries first, an egg if all miss; friendship |
| Porygon | 12/16 | Game Corner prize, paid for by selling Rare Candies; one only |
| Charmander, Charmeleon | 8/3, 8/4 | two eggs, once Charizard has been traded in and can be the parent |

### Living-dex slots left: from other saves, by trade

- **LeafGreen only (23):** Sandshrew, Sandslash, Vulpix, Ninetales, Bellsprout, Weepinbell, Victreebel,
  Slowpoke, Slowbro, Slowking, Staryu, Starmie, Pinsir, Magmar, Magby, Marill, Azumarill, Azurill,
  Misdreavus, Sneasel, Remoraid, Octillery, Mantine.
- **Another save's choice or spare (10):** Hitmonlee, Charizard, Vaporeon, Jolteon, Flareon, Kabuto,
  Kabutops, Snorlax, Entei, Suicune.

### Extras for later games: Box 7

In National order; either stage named is accepted, unevolved until it leaves for the later game.

| Position | Keep | For | From |
|---|---|---|---|
| 6 | Mankey or Primeape | Annihilape | wild |
| 7 | Magnemite or Magneton | Magnezone | wild |
| 8 | Lickitung | Lickilicky | egg |
| 9 | Rhyhorn or Rhydon | Rhyperior | Safari Zone |
| 10 | Tangela | Tangrowth | wild |
| 11 | Scyther | Kleavor | Safari Zone |
| 12 | Elekid or Electabuzz | Electivire | wild or egg |
| 13 | Magby or Magmar | Magmortar | LeafGreen |
| 14, 15, 16 | Eevee | Leafeon, Glaceon, Sylveon | another save, if one has them to spare |
| 17 | Togepi or Togetic | Togekiss | a third Togepi egg |
| 18 | Yanma | Yanmega | wild |
| 19 | Murkrow | Honchkrow | wild |
| 20 | Misdreavus | Mismagius | LeafGreen |
| 21 | Dunsparce | Dudunsparce | wild |
| 22 | Sneasel | Weavile | LeafGreen |
| 23 | Swinub or Piloswine | Mamoswine | wild |

- Porygon-Z gets no copy (user, 2026-12-24: one more Porygon is enough).
- The three Eevee places are only reserved. Section 9's answer stands: the later Eeveelutions can come
  from shiny Eevee already caught in later games.

### Rules

- Never evolve a shiny out of its living-dex slot; evolve only a spare, and count every save's supply
  first.
- Nothing is released.

### Order

1. The three Togepi eggs (living dex, Togetic, the spare).
2. Between the next eggs: Safari rounds for Blissey, then Porygon.
3. Tyrogue for Hitmontop.
4. Unown A, which also measures the time a chamber trip takes.
5. The Box 7 extras this save can catch, and the other 27 Unown.
6. Trades with the other saves as those get there; Charmander and Charmeleon follow Charizard.

### Code still to write

- The Box 7 slots as data the deposits and `frlg.living_dex` read. Today they are only in a local
  file on the lab machine, and each plan names its slot by hand. Unown's slots are in the code.
- `frlg.living_dex` must treat Box 2 as Unown's, with Box 1 the only holding box. It leaves Unown in
  their letters' slots, but can still put other duplicates in Box 2's free ones.
- The Tyrogue to Hitmontop program.
- What is left for Unown, listed in [FRLG-Unown.md](FRLG-Unown.md).
