# FRLG LeafGreen Support

Design for running GamePilot's FRLG programs (`frlg.autostory`, `frlg.mail_glitch`,
`frlg.sevii_story`, `frlg.wild_rng`, `frlg.dex_collection`, `frlg.ace`, and Switch `ctl`)
on **LeafGreen** alongside FireRed, without duplicating shared plans or breaking FireRed defaults.

## Why support LeafGreen

LeafGreen has its own version-exclusive Pokémon (Sandshrew, Vulpix, Bellsprout, Slowpoke,
Staryu, Magmar, Pinsir; Sevii: Marill, Remoraid, Sneasel, Misdreavus, Mantine) needed for the
shiny living dex, and is also a natural pair for a Bulbasaur/Venusaur save (Entei roamer, see
`docs/roadmap/frlg-autostory-bulbasaur.md`). Today FRLG programs assume FireRed in several places.

## Audit of FireRed-only assumptions

### 1. Celadon Game Corner prizes, levels, and coin prices

`src/games/pokemon/frlg/actions/lib/game_corner.ml` hardcodes `fire_red_prizes = ["abra";
"clefairy"; "dratini"; "scyther"; "porygon"]` (also used by `game_actions.ml` and
`party_room.ml`). LeafGreen swaps slots 2 and 3, replaces Scyther with Pinsir, and changes coin
costs and levels:

| Slot | FireRed | LeafGreen |
|---|---|---|
| 0 | Abra (Lv 9, 180 coins) | Abra (Lv 7, 120 coins) |
| 1 | Clefairy (Lv 8, 500 coins) | Clefairy (Lv 12, 750 coins) |
| 2 | Dratini (Lv 18, 2800 coins) | Pinsir (Lv 18, 2500 coins) |
| 3 | Scyther (Lv 25, 5500 coins) | Dratini (Lv 24, 4600 coins) |
| 4 | Porygon (Lv 26, 9999 coins) | Porygon (Lv 18, 6500 coins) |

- **Impact on `frlg.mail_glitch` `01-celadon-setup`:** buys 200 coins, redeems slot 0 (Abra), and
  checks `coins: {gained: 20}`. On LeafGreen, 200 - 120 = **+80 coins**, failing the postcondition.
- **Downstream grind impact:** `03-trade-mr-mime` trades that Abra for MIMIEN at the same level
  (Lv 7 in LG vs Lv 9 in FR), adding a few extra battles in `05-grind-mr-mime`.

### 2. Version-exclusive catches, HM carriers, and Wild RNG

- **Encounter table hardcoded (`wild_rng_plan.ml`):** loads `encounter_slots_firered.json` even
  though `src/games/pokemon/frlg/assets/encounter_slots_leafgreen.json` is already extracted.
- **FR-only targets:** `dex_collection/plans/04-ekans.plan.json` and
  `wild_rng/plans/02-shiny-ekans.plan.json` target Ekans on Route 10 (LG has Sandshrew).
- **Cut / Sweet Scent carrier (`05.09`, `06.02`, `wild_rng_steps.ml`, Sevii Ruin Valley):**
  - Oddish (Route 24, learns Sweet Scent at Lv 7) is FR-only; LG has Bellsprout (Route 24,
    Lv 12–14, does not learn Sweet Scent until Lv 23).
  - **Rattata** (caught in `05.01` in both FR and LG) learns HM01 Cut in both games and is the
    version-agnostic Cutter across all three starters.
  - `wild_rng_steps.ml` blind-presses Sweet Scent in the last party slot at menu row 2, which breaks
    if Cut precedes Sweet Scent in the move list or if the Sweet Scent user is not last.
  - `07-glitch-prep.plan.json` carries a stale `"species": "rattata"` arg on `cut_tree` (ignored
    at runtime; `cut_tree` already uses the overworld prompt).
- **Good (already version-agnostic):** `fly_user.ml` scans party summaries dynamically to find any
  member knowing `fly` and computes its exact field-move row.

### 3. Switch HOME tile and Delete Save Data icon

`src/program_registry/lib/program_registry.ml` defines a single `switch_home` entry for `frlg`
matching FireRed's orange Charizard HOME tile (`fire_red_tile`) and
`delete-save-icon-firered.png`. LeafGreen's Switch HOME tile is green (Venusaur) and has its own
delete-save icon.

- **In-game readers:** GBA in-game menu palettes (Start, Dialog, Party, Bag, Summary, Battle, PC,
  Pokédex, Naming, Easy Chat, Load Menu) are identical between FR and LG in `pokefirered`, and no
  title-screen color reader is used. `trainer_card_front.ml` checks RGB sum rather than hue, so it
  is likely LG-safe but needs LG test fixtures.

### 4. ACE payloads (`frlg.ace`)

`src/games/pokemon/frlg/assets/ace_presets.json` targets `firered-en-1.1` only. The Switch-adjusted
Box 10–11 exit jumps to ROM `0x08000398` (`BX LR` in FR 1.1) and species `0x0351`'s overflow target
(`0x02070602`) depends on `gSpeciesNames` layout.

Switch LeafGreen works: `frlg.ace` with `game=leafgreen` passed on console A on 2026-12-24, so both
addresses hold there. By pret's source the overflow target is the same in every English release
(`test_ace_name_jump`). Still open: LeafGreen 1.0/1.1 on mGBA is not tested, and the exit address in
those ROMs is not proven.

## Proposed design

### 1. First-class `version` option (`firered` | `leafgreen`)

- Add a shared `version` option (`One_of ["firered"; "leafgreen"]`, default `"firered"`) to FRLG
  programs in `src/program_registry/lib/frlg_programs.ml`, matching `plza.autostory`'s `language`
  option.
- Introduce `Frlg_version.t = Fire_red | Leaf_green` and thread it into `Game_actions.context`,
  `Checkpoint_game`, `Wild_rng_plan`, `Game_corner`, `Party_room`, and `Ace_presets`.

### 2. Version-aware Game Corner and `01-celadon-setup`

- Replace `Game_corner.fire_red_prizes` with `Game_corner.prizes : Frlg_version.t -> (string * int) list`
  (species and coin cost per slot).
- Allow `redeem_prize_mon` to target `"species": "abra"` (resolving its slot via `prizes version`)
  instead of a raw slot index, so Dratini/Scyther vs Pinsir/Dratini slot swaps never break.
- In `01-celadon-setup.plan.json`, either buy version-exact coins (200 in FR, 150 in LG) or check a
  version-safe coin postcondition (`at_least: 20` plus `party_includes: ["abra"]`).

### 3. Version-agnostic HM and Sweet Scent carriers

- **Cut:** standardize on **Rattata** (caught in `05.01` in both FR and LG) as the shared AutoStory
  Cutter so `06.02` works identically across FR, LG, and all starters. For party-menu Cut (Sevii
  Ruin Valley), resolve the Cut user dynamically via `Fly_user`-style summary scanning.
- **Surf / Strength / Waterfall:** use Silph Co.'s guaranteed **Lapras** (non-Squirtle routes) or
  Blastoise (Squirtle route) — identical in FR and LG.
- **Sweet Scent (`wild_rng_steps.ml`):** resolve the Sweet Scent user's party slot and field-move
  row dynamically via `Fly_user`-style summary scanning instead of blind-pressing last slot / row 2.
- **Wild RNG & Dex Collection:** load `encounter_slots_firered.json` or
  `encounter_slots_leafgreen.json` from `version`; split or version-key exclusive catch plans
  (e.g., `04-ekans` vs `04-sandshrew`).

### 4. Switch HOME and ACE version keying

- Extend `Program_registry` Switch HOME metadata and `delete_save_icons` to key by version
  (`firered` vs `leafgreen`), adding LeafGreen's green Venusaur HOME tile bounds and
  `delete-save-icon-leafgreen.png` once captured on console.
- Key `ace_presets.json` payloads by `games` (`firered-en-1.1`, `leafgreen-en-1.1`,
  `firered-switch`, `leafgreen-switch`) and validate the active version before typing box names.

## Verification needed in `PokemonSimulation`

1. **LeafGreen encounter & grind tables (`grind_pret.py`):** export `_LeafGreen` land/water/fishing
   tables alongside `_FireRed`, and re-run the Mail Glitch grind Monte Carlo with MIMIEN starting at
   **Lv 7** (LG Game Corner Abra) to confirm `heal_every` and `max_rounds` on Victory Road 2F and
   Pokémon Tower 5F.
2. **Early AutoStory HM/catch plans (`05.01` Rattata Cutter, Route 24 Bellsprout, Route 4 grind):**
   verify Route 4 Sandshrew vs Ekans EXP and confirm whether Rattata Cutter + Bellsprout (or
   skipping Route 24 Grass catch on Bulbasaur/Squirtle) changes any battle thresholds.
3. **ACE exit on LeafGreen for mGBA (`pret/pokefirered` `BPG[E]` rev 0/1):** confirm the ROM `BX LR`
   address (`0x08000398` vs LG equivalent). The Switch release is proven by its console run.
4. **LeafGreen reader fixtures:** capture LG screenshots for `trainer_card_front` (0–4 stars),
   Switch HOME green Venusaur tile, and Delete Save Data icon for `readers/test/` and
   `switch_home/test/`.
