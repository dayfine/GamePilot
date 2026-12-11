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
| requires | the same line's `requires`: eggs, link trade, leafgreen, second save |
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
it), and it holds no run data. The National Dex's #152-#386 have their own file beside it,
`shiny_living_dex_beyond_151.json` (`FRLG-Dex-Beyond-151.md`).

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
B's names are `frlg.ace_setup`'s ARM code (`ace_presets.json`, `docs/design/FRLG-ACE-Execution.md`):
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

None; the user answered the last one (no spill-over past 60).

