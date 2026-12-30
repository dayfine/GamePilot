# FRLG Navel Rock (Ho-Oh & Lugia)

Goal: catch a shiny Method 1 **Ho-Oh** (Lv 70) and **Lugia** (Lv 70) on Navel Rock in Luxury
Balls via `static_rng`, starting from anywhere outdoors.

Status: both caught on console B on 2026-12-10 with these plans (Ho-Oh in run
`2026-12-10-04-ho-oh-testing-4`, 29 balls; Lugia in `2026-12-10-06-lugia-testing-4`, 110 balls).
The plans live in `src/games/pokemon/frlg/programs/dex/legendaries/plans/` (`frlg.legendaries`, 40-46; they were `navel_rock/` 00-06):

- `40-to-navel-rock` (anywhere outdoors -> Fly to `VermilionCity` -> pier sailor -> Seagallop to `NavelRock_Harbor` `(8, 5)`)
- `41-ho-oh-front` (`NavelRock_Harbor` -> `NavelRock_Fork` -> Summit Path -> `NavelRock_Summit` `(9, 13)` north, saved)
- `42-ho-oh` (`static_rng`, `walk_up` trigger onto Ho-Oh's coord event `(9, 12)`)
- `43-lugia-front` (`NavelRock_Summit` `(9, 12)` -> `NavelRock_Fork` -> Base Path -> `NavelRock_Base` `(10, 16)` north, saved)
- `44-lugia` (`static_rng`, talked to from `(10, 16)`)
- `45-leave-navel-rock` (`NavelRock_Base` -> `NavelRock_Harbor` -> Seagallop to Vermilion's pier `(23, 32)`)
- `46-restock` (Indigo Plateau Mart: 10 Full Restores and 5 Max Potions, what one trip needs)

Run them as `frlg.legendaries --from 40-to-navel-rock --to 45-leave-navel-rock`
([guide](/docs/guide/frlg/legendaries.md)).
Navel Rock has no PC, so the chain's two catches need two free party slots; the runner's
make-room step frees them at a Pokémon Center before `40-to-navel-rock` when the party is too
full.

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
- Back: the Navel Rock sailor lists VERMILION, EXIT (`MULTICHOICE_SEAGALLOP_VERMILION`); the
  ferry lands on Vermilion's pier at `(23, 32)`.

`Frlg_actions.Seagallop` handles both directions (`ferry` with `"to": "NavelRock"` or
`"VermilionCity"`).

## 2. Escape Rope / Dig disabled in Navel Rock (`pret/pokefirered`)

Checked every `data/maps/NavelRock_*/map.json` in `pret/pokefirered` (all 22 maps):

| Maps | `map_type` | `allow_escaping` | `allow_cycling` | `allow_running` |
|---|---|---|---|---|
| `NavelRock_Harbor` | `MAP_TYPE_INDOOR` | **`false`** | `false` | `false` |
| `NavelRock_Exterior` | `MAP_TYPE_ROUTE` | **`false`** | `true` | `true` |
| `NavelRock_1F`, `NavelRock_B1F`, `NavelRock_Fork` | `MAP_TYPE_UNDERGROUND` | **`false`** | `false` | `true` |
| `NavelRock_SummitPath_2F`..`5F`, `NavelRock_Summit` | `MAP_TYPE_UNDERGROUND` | **`false`** | `false` | `true` |
| `NavelRock_BasePath_B1F`..`B11F`, `NavelRock_Base` | `MAP_TYPE_UNDERGROUND` | **`false`** | `false` | `true` |

Because **`allow_escaping` is `false` on all 22 maps**, Escape Rope and Dig cannot be used
anywhere inside Navel Rock. So `43-lugia-front` walks from Ho-Oh's spot back down the Summit Path
to `NavelRock_Fork` and down the Base Path to Lugia, and `45-leave-navel-rock` walks back out to
the harbor.

## 3. Trigger difference: Ho-Oh (step) vs Lugia (A-press)

- **Lugia (`NavelRock_Base`)**: a static overworld object at `(10, 15)`, talked to (A) from
  `(10, 16)` facing north, like Articuno, Zapdos, Moltres and Mewtwo.
- **Ho-Oh (`NavelRock_Summit`)**: a **coord event** (`NavelRock_Summit_EventScript_HoOh`) at
  `(9, 12)`, started by stepping north onto it from `(9, 13)`; Ho-Oh then flies down into battle.
  `static_rng`'s `walk_up` trigger waits with no Start menu and steps up (the fork's
  `encounter_hooh_after_delay`).

## 4. Catching party

Both are Lv 70 with catch rate 3 and **Recover**:

| Target | Moveset (pret `pokefirered`) | Main hazards |
|---|---|---|
| **Ho-Oh** | Recover, Fire Blast, Sunny Day, Swift | 4x Fire weakness on Parasect, 2x on Scyther; Recover undoes False Swipe. |
| **Lugia** | Recover, Hydro Pump, Rain Dance, Swift | Recover undoes False Swipe; Rain Dance + Hydro Pump hits Scyther hard. |

What caught both: the Phase 1 policy with Parasect's **Stun Spore** (`status_move` 2; paralysis
does not wear off, so a knocked-out sleeper is not needed again), Scyther's False Swipe, and a
Lv 100 **Blastoise** in slot 4 (`wall_slot` 4) as the tank and the `chipper` (Bite, Strength, Surf,
Blizzard) that wears the target down when False Swipe alone is not enough. Up to 300 Luxury Balls
(Lugia took 110), medicine from `46-restock` or `frlg.supplies`, and `cure_party` before each
save, which also revives a member the last battle knocked out.
