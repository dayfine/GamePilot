# FRLG Navel Rock (Ho-Oh & Lugia)

Goal: automate reaching and catching shiny Method 1 **Ho-Oh** (Lv 70) and **Lugia** (Lv 70) on
Navel Rock in Luxury Balls via `static_rng`, starting from anywhere outdoors.

Draft plans live in `src/games/pokemon/frlg/programs/navel_rock/plans/`:
- `00-to-navel-rock.plan.json` (anywhere outdoors -> Fly to `VermilionCity` -> pier sailor -> Seagallop ferry to Navel Rock)
- `01-ho-oh-front.plan.json` (`NavelRock_Harbor` -> `NavelRock_Fork` -> `NavelRock_Summit` `(9, 13)`, blocked on `NavelRock_*` maps)
- `02-ho-oh.plan.json` (in front of Ho-Oh at `NavelRock_Summit` -> `static_rng`)
- `03-lugia-front.plan.json` (`NavelRock_Summit` -> `NavelRock_Fork` -> `NavelRock_Base` `(10, 16)`, blocked on `NavelRock_*` maps)
- `04-lugia.plan.json` (in front of Lugia at `NavelRock_Base` -> `static_rng`)

`02-ho-oh.plan.json` and `04-lugia.plan.json` omit `start` poses so either can still be run
directly once saved in position via
`gamepilot run src/games/pokemon/frlg/programs/navel_rock/plans ...` (not yet registered in
`frlg_programs.ml`).

## 1. Access: MysticTicket & Vermilion Harbor ferry

Verified in `pret/pokefirered` (`data/maps/VermilionCity/map.json` and `scripts.inc`):

- The Seagallop Ferry sailor (`VermilionCity_EventScript_FerrySailor`) stands on the Vermilion pier
  in `VermilionCity` at `(24, 33)` — there is no separate `VermilionCity_Harbor` map. Approach to
  `(24, 32)` facing `south`.
- `VermilionCity_EventScript_CheckSeagallopPresent` only checks `ITEM_MYSTIC_TICKET` and
  `FLAG_ENABLE_SHIP_NAVEL_ROCK` inside `VermilionCity_EventScript_ChooseSeagallopDestRainbowPass`,
  which requires `VAR_MAP_SCENE_ONE_ISLAND_POKEMON_CENTER_1F >= 5` (Rainbow Pass).
- On the first visit (`FLAG_SHOWN_MYSTIC_TICKET` unset), the sailor plays an extra acknowledgment
  dialog (`VermilionCity_EventScript_ShowMysticTicket`) before opening the destination menu.
- Destination multichoice window:
  - MysticTicket only: `multichoice 17, 6, MULTICHOICE_SEVII_NAVEL, FALSE` (row 0: Sevii Islands,
    **row 1: Navel Rock**, row 2: EXIT).
  - MysticTicket + AuroraTicket: `multichoice 13, 5, MULTICHOICE_SEVII_NAVEL_BIRTH, FALSE` (row 0:
    Sevii Islands, **row 1: Navel Rock**, row 2: Birth Island, row 3: EXIT).
- **Needed in OCaml (`Frlg_actions.Seagallop` / `Frlg_readers.Script_menu`)**:
  - Extend `Seagallop.islands` (currently only `OneIsland_Harbor` and `TwoIsland_Harbor`) to support
    departing from `"VermilionCity"` to `"NavelRock"` (harbor `"NavelRock_Harbor"`, landing at
    `(8, 5)` facing `south`).
  - Add reader support for `MULTICHOICE_SEVII_NAVEL` / `MULTICHOICE_SEVII_NAVEL_BIRTH` and handle
    the optional first-visit `FLAG_SHOWN_MYSTIC_TICKET` dialog before the list opens.

## 2. Escape Rope / Dig disabled in Navel Rock (`pret/pokefirered`)

Checked every `data/maps/NavelRock_*/map.json` in `pret/pokefirered` (all 22 maps):

| Maps | `map_type` | `allow_escaping` | `allow_cycling` | `allow_running` |
|---|---|---|---|---|
| `NavelRock_Harbor` | `MAP_TYPE_INDOOR` | **`false`** | `false` | `false` |
| `NavelRock_Exterior` | `MAP_TYPE_ROUTE` | **`false`** | `true` | `true` |
| `NavelRock_1F`, `NavelRock_B1F`, `NavelRock_Fork` | `MAP_TYPE_UNDERGROUND` | **`false`** | `false` | `true` |
| `NavelRock_SummitPath_2F`..`5F`, `NavelRock_Summit` | `MAP_TYPE_UNDERGROUND` | **`false`** | `false` | `true` |
| `NavelRock_BasePath_B1F`..`B11F`, `NavelRock_Base` | `MAP_TYPE_UNDERGROUND` | **`false`** | `false` | `true` |

Because **`allow_escaping` is `false` on all 22 maps**, **Escape Rope and Dig cannot be used
anywhere inside Navel Rock** (neither at `NavelRock_Summit`, `NavelRock_Base`, nor any path or fork
room).

Consequence for checkpoint chaining:
- `02-ho-oh.plan.json` has **no** Escape Rope step after Ho-Oh.
- `03-lugia-front.plan.json` starts directly at `NavelRock_Summit` `(9, 12)` and walks back down
  `NavelRock_SummitPath_5F` -> `4F` -> `3F` -> `2F` -> `NavelRock_Fork`, then takes the east/down
  stairs at `(26, 1)` through `NavelRock_BasePath_B1F`..`B11F` to `NavelRock_Base` `(10, 16)`
  facing `north`. This also avoids retracing `NavelRock_Exterior <-> 1F <-> B1F <-> Fork`.

## 3. Missing `NavelRock_*` maps in `PokemonSimulation`

`third_party/PokemonSimulation/data/games/frlg/maps/base/` does not yet export the 22
`pret/pokefirered` Navel Rock maps. Before `01-ho-oh-front` and `03-lugia-front` can run, export:

- `NavelRock_Harbor` (sailor at `(8, 6)`, warp to Exterior at `(8, 2)`)
- `NavelRock_Exterior` (warps at `(9, 16)` Harbor, `(9, 8)` `NavelRock_1F`)
- `NavelRock_1F`, `NavelRock_B1F`, `NavelRock_Fork` (warps at `(13, 95)` `B1F`, `(3, 1)` `SummitPath_2F`, `(26, 1)` `BasePath_B1F`)
- `NavelRock_SummitPath_2F` through `NavelRock_SummitPath_5F`, `NavelRock_Summit` (Ho-Oh coord event at `(9, 12)`, stand at `(9, 13)` north)
- `NavelRock_BasePath_B1F` through `NavelRock_BasePath_B11F`, `NavelRock_Base` (Lugia object at `(10, 15)`, stand at `(10, 16)` north)

Once exported, verify the routes in `01-ho-oh-front` and `03-lugia-front` and fill in the `start`
poses on `02-ho-oh` and `04-lugia`.

## 4. Trigger difference: Ho-Oh (step) vs Lugia (A-press)

- **Lugia (`NavelRock_Base`)**: standard static overworld object at `(10, 15)` triggered by pressing
  **A** while facing Lugia from `(10, 16)`. This matches the existing `Talk` trigger in
  `Static_encounter_presses` (same as Articuno, Zapdos, Moltres, Mewtwo).
- **Ho-Oh (`NavelRock_Summit`)**: triggered by a **coord event** (`NavelRock_Summit_EventScript_HoOh`)
  at `(9, 12)` when the player steps north from `(9, 13)`, followed by Ho-Oh flying down into
  battle — pressing A from one tile away does not start the encounter.
- **Needed in OCaml**:
  - Add a `Step_up` (or `Step_north`) trigger variant to `Static_encounter_presses.trigger` and
    `Static_rng` arg decoding, timed from the Start-menu hold just like `Talk` (pressing Up
    instead of A, with any flight-animation advance offset calibrated on Switch).
  - Add `"ho-oh"` and `"lugia"` to `Static_targets.all` once the step trigger is implemented and
    calibrated.

## 5. Lv 70 catcher & moveset notes

Both legendaries are Lv 70 with catch rate 3 and **Recover**, making them significantly harsher
than Lv 50 Articuno/Zapdos/Moltres for the standard Phase 1 catcher pair (Parasect + Scyther):

| Target | Lv | Moveset (pret `pokefirered`) | Main hazards |
|---|---|---|---|
| **Ho-Oh** | 70 | Recover, Fire Blast, Sunny Day, Swift | **4x Fire weakness** on Parasect (and 2x on Scyther): Sunny Day + Fire Blast OHKOs Parasect on any wakeup. Recover undoes False Swipe progress. |
| **Lugia** | 70 | Recover, Hydro Pump, Rain Dance, Swift | Recover undoes False Swipe progress. Rain Dance + Hydro Pump hits Scyther hard (Parasect resists Water with Dry Skin not present in Gen 3, still 0.5x Grass). |

### Catcher options to evaluate before live runs

1. **Master Ball fallback**: If the save has ACE-cloned Master Balls (`frlg-ace-balls.md`),
   catching Ho-Oh/Lugia in a Master Ball avoids the Recover + Fire Blast wipe entirely; only needed
   if Luxury Ball is not strictly required for these two.
2. **Spore + False Swipe (Phase 1) with Taunt**: Lead a fast **Taunt** user (e.g. Lv 100
   Haunter/Gengar, as planned for Mewtwo in `frlg-legendaries.md`) to block Recover (and Sunny
   Day / Rain Dance) before switching into Spore + False Swipe, or re-Spore + re-False-Swipe when
   Recover fires.
3. **Fire-safe False Swiper for Ho-Oh**: Against Ho-Oh specifically, Parasect cannot safely stay
   in if Ho-Oh wakes up. A high-level False Swiper that resists Fire (e.g. **Kabutops** with
   0.25x Fire resistance, **Marowak**, or **Smeargle** with Spore + False Swipe + Taunt) or keeping
   Parasect strictly behind a guaranteed sleep turn / revive buffer reduces wipe risk during the
   99-Luxury-Ball throw loop.
4. **PP / Struggle watch**: Both have 5 PP on Fire Blast / Hydro Pump, 5 PP on Sunny Day / Rain
   Dance, 20 PP on Recover, and 20 PP on Swift (50 total PP). With a 3 catch rate in Luxury Balls
   at 1 HP asleep, average balls is ~30–40, so the fight rarely reaches Struggle unless Recover
   drags it out — blocking Recover or keeping Ho-Oh/Lugia asleep is essential.
