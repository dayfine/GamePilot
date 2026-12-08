# FRLG Birth Island / Deoxys static encounter

Draft plans and design notes for reaching Birth Island, solving the deterministic triangle puzzle,
and timing a shiny Method 1 Lv 30 Deoxys via `static_rng`.

Plans live in `src/games/pokemon/frlg/programs/birth_island/plans/` (unregistered draft plans for
now so they can be run directly with `gamepilot run` without touching `frlg_programs.ml` until
console verification):

- `00-to-birth-island.plan.json`: from `{"anywhere": "outdoors"}`, Flies to `VermilionCity`, walks
  to the Vermilion Harbor sailor (`VermilionCity (23, 33)` facing east toward `(24, 33)`), takes the
  Seagallop ferry to `BirthIsland_Harbor (8, 5)`, and steps north through `warp_0 (8, 2)` onto
  `BirthIsland_Exterior (15, 24)` facing north.
- `01-triangle-puzzle.plan.json`: solves the 10-move triangle puzzle from `BirthIsland_Exterior`
  `(15, 24)` to `(15, 11)` facing north, puts Parasect in slot 1, and lets `save-after-pass` save.
- `02-deoxys.plan.json`: cures, saves, and runs `static_rng` for shiny Lv 30 Deoxys in a Luxury
  Ball.

## 1. Arrival: AuroraTicket ferry from Vermilion Harbor

- Prerequisite on the save: **AuroraTicket** in Key Items (no Sevii story required) and a Fly user.
- `00-to-birth-island.plan.json` starts at `{"anywhere": "outdoors"}`, Flies to `VermilionCity`
  `(15, 7)`, and walks south to `VermilionCity (23, 33)` facing east toward
  `LOCALID_VERMILION_FERRY_SAILOR` at `(24, 33)` (`VermilionCity_EventScript_FerrySailor`).
- Taking the Seagallop ferry (`action: "ferry"`, `{"to": "BirthIsland"}`) sails to
  `BirthIsland_Harbor` (`sSeagallopSpawnLocations`, landing at `(8, 5)` facing south).
- Walking north through `BirthIsland_Harbor` to `warp_0` at `(8, 2)` (`cave_entrance`) enters
  `BirthIsland_Exterior` at `warp_0` `(15, 24)` facing north, where `01-triangle-puzzle` begins.
- Current gap: `Frlg_actions.Seagallop` (`src/games/pokemon/frlg/actions/lib/overworld/seagallop.ml`)
  currently handles only the Sevii Islands 1–3 sailor list (`OneIsland_Harbor`,
  `TwoIsland_Harbor`). Extending `ferry` to support the Vermilion Harbor AuroraTicket /
  MysticTicket menu is required before running `00-to-birth-island` live.

## 2. Birth Island triangle puzzle (`BirthIsland_Exterior.json`)

Source of truth: `pret/pokefirered` `src/field_specials.c` (`sDeoxysCoords`, `sDeoxysStepCaps`,
`Task_DoDeoxysTriangleInteraction`, `MoveDeoxysObject`) and
`data/maps/BirthIsland_Exterior/scripts.inc`.

- Every overworld step on `BirthIsland_Exterior` increments `VAR_DEOXYS_INTERACTION_STEP_COUNTER`
  (turning in place does not).
- Interacting with the triangle resets the step counter to `0` and checks
  `sDeoxysStepCaps[num - 1] < steps`; if exceeded, the triangle glides back to `(15, 12)` and
  `VAR_DEOXYS_INTERACTION_NUM` resets to `0`.
- Every leg from stage 1 through stage 10 has **zero slack** (exact shortest path = step cap), and
  `(15, 11)` facing north is the unique valid final standing tile:

| Stage | Triangle coord | Stand tile | Facing | Steps / Cap | Shortest path |
|------:|----------------|------------|--------|------------:|---------------|
| 0 | `(15, 12)` | `(15, 13)` | north | 11 / none | 11N from `warp_0` `(15, 24)` up rock stairs `(15, 19)-(15, 17)` |
| 1 | `(11, 14)` | `(11, 13)` | south | 4 / 4 | 4W |
| 2 | `(15, 8)` | `(15, 9)` | north | 8 / 8 | 4N, 4E |
| 3 | `(19, 14)` | `(19, 13)` | south | 8 / 8 | 4S, 4E |
| 4 | `(12, 11)` | `(13, 11)` | west | 8 / 8 | 2N, 6W |
| 5 | `(18, 11)` | `(17, 11)` | east | 4 / 4 | 4E |
| 6 | `(15, 14)` | `(15, 13)` | south | 4 / 4 | 2S, 2W |
| 7 | `(11, 14)` | `(12, 14)` | west | 4 / 4 | 1S, 3W |
| 8 | `(19, 14)` | `(18, 14)` | east | 6 / 6 | 6E |
| 9 | `(15, 15)` | `(15, 14)` | south | 3 / 3 | 3W |
| 10 | `(15, 10)` | `(15, 11)` | north | 3 / 3 | 3N across `(15, 12)` |

Notes on plan encoding:

- Stages 0–9 stay strictly outside both the triangle's current tile and its initial tile `(15, 12)`,
  so standard `route` events find exact shortest paths on `BirthIsland_Exterior.json`.
- Stage 10 must walk straight north across `(15, 12)` (`(15, 14) -> (15, 13) -> (15, 12) -> (15, 11)`).
  Because `BirthIsland_Exterior.json` statically lists the `meteorite` NPC at `(15, 12)`, a `route`
  would detour around it in 5 steps and fail the 3-step cap; `01-triangle-puzzle` therefore uses
  three explicit `step` events (`north`).
- `MoveDeoxysObject` calls `SetObjEventTemplateCoords`, so saving at `(15, 11)` facing north
  preserves `VAR_DEOXYS_INTERACTION_NUM = 10`, `VAR_DEOXYS_INTERACTION_STEP_COUNTER = 3`, and the
  red triangle's position at `(15, 10)` across hard resets (`OnTransition` only runs on map warp,
  not Continue from Save; `OnReturnToField` restores the red palette).

## 3. Deoxys Lv 30 encounter, timing, and battle hazards

### Intro-animation timing (`BirthIsland_Exterior_EventScript_Deoxys`)

Unlike Articuno, Zapdos, Moltres, and Mewtwo (which open a short cry dialog box and call
`setwildbattle` on the dismissing A press), pressing A on the final red triangle:

1. Opens **no dialog box**.
2. Spawns `LOCALID_BIRTH_ISLAND_DEOXYS` at `(15, 3)` and runs `FLDEFF_DESTROY_DEOXYS_ROCK`.
3. Walks Deoxys 7 tiles south with `walk_slower_down` (`Movement_DeoxysApproach`, ~448 frames /
   ~7.5 s).
4. Plays `SPECIES_DEOXYS`'s encounter cry + `delay 40` + `waitmoncry`.
5. Calls `seteventmon SPECIES_DEOXYS, 30` (Method 1 PID/IV generation) and `StartLegendaryBattle`.

Consequently, Deoxys's `ingame_offset` is roughly **500–600 frames (~8–10 s) longer** than a
standard `Talk` static encounter. `02-deoxys` keeps `advances: [900, 4000]` (plenty of headroom
above ~600 frames), but its `ingame_offset` must be calibrated on console.

### Moveset and catch hazards (Lv 30, catch rate 3)

- **FireRed (Attack Forme — 50 HP / 180 Atk / 20 Def / 180 SpA / 20 SpD / 150 Spe)**:
  knows **Taunt** (Lv 15), **Pursuit** (Lv 20), **Psychic** (Lv 25), and **Superpower** (Lv 30).
  - **Taunt** blocks Spore if Deoxys moves first or wakes up and Taunts. At Lv 30, Attack Forme
    Deoxys has 95–104 Speed (neutral) and up to 114 (+Spe nature, 31 IV), so the lead Spore
    Parasect needs **Speed >= 115** to guarantee outspeeding turn 1.
  - **Pursuit** hits a switching Parasect (when swapping to False Swipe Scyther), and **Psychic** /
    **Superpower** hit hard off 180 attacking stats — keep Parasect and Scyther high level (e.g.
    Lv 100) and healed before saving.
- **LeafGreen (Defense Forme — 50 HP / 70 Atk / 160 Def / 70 SpA / 160 SpD / 90 Spe)**:
  knows **Knock Off** (Lv 15), **Spikes** (Lv 20), **Psychic** (Lv 25), and **Snatch** (Lv 30).
  - **Knock Off** removes Leftovers if Deoxys wakes up; **Snatch** does not interfere with Spore or
    False Swipe.
- Catch rate is **3** (same as Articuno/Zapdos): at 1 HP asleep, a Luxury Ball has ~3.9% capture
  rate per throw, so `balls: 99` is required.

## 4. What needs console verification before promotion

1. **`Talk.talk` on the triangle**: verify on mGBA / Switch that pressing A on the triangle
   (`FLDEFF_MOVE_DEOXYS_ROCK`, 5 frames, no dialog box) settles immediately back to overworld in
   `Scene_readings.settle` without waiting for a missing text box.
2. **Save & hard-reset state**: confirm that after `01-triangle-puzzle` saves at `(15, 11)` facing
   north, hard-resetting and loading the save keeps the red triangle at `(15, 10)` and triggers
   Deoxys on the next A press.
3. **`static_rng` intro timing & calibration**: measure the exact `ingame_offset` of
   `Movement_DeoxysApproach` on Switch, verify whether `Static_encounter_presses.Talk`'s extra A
   press during the locked cutscene is harmless or if a dedicated `Deoxys` single-A trigger +
   `Switch_rng_calibration` slot is cleaner, and add `"deoxys"` to `Static_targets.all`.
4. **Vermilion Harbor ferry**: extend `Seagallop` for the AuroraTicket / MysticTicket menu and
   register `frlg.birth_island` in `frlg_programs.ml` with a player guide in
   `docs/guide/frlg/birth_island.md`.
