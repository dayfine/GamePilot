# FRLG dex plans: audit and layout

Status: proposal (2026-12-19). The user asked that every dex plan can follow any other: consistent
names, the few navigation and legendary plans out of the catch list, and plans that start and end
cleanly, Kanto to Sevii and back. This page audits today's plans and proposes the layout and the
start/end convention. The parallel queue runner (issue #1852, branch `frlg/dex-queue`) relies on
that convention; this page builds no runner.

## Findings

- **Names.** 88 plans carried a `shiny-` (02-13, the first mGBA-era batch) or `switch-` (14 on)
  prefix. Every dex catch is shiny and most run on both backends, so the prefix said nothing a
  plan's title does not. They are now `<n>-<species>` (`45-switch-abra` → `45-abra`). Numbers
  stay, so `--from 45` still works.
- **Catches already conform.** Every wild and prize catch starts "anywhere outdoors" and ends
  outdoors in front of a Pokémon Center door (`<town>_center_outside`) or the Celadon prize
  room's door. Every Sevii catch ferries itself both ways: `vermilion_to_ferry_sailor` +
  `seagallop_to_sevii` out, `sevii_to_vermilion_center` back. So any catch can follow any other.
- **The save comes before the deposit.** `store_catch_at_center` saves the catch, then deposits,
  heals and walks out without saving. A reload after the plan puts the catch back in the party
  (party slot 6 full), so the next catch's room check fails or the PC step repeats.
- **Navigation-only plans sit among the catches**: Seafoam 26-31 (Articuno 32), Mt. Ember 72, 73,
  75 (Moltres 74), Cerulean Cave 77 (Mewtwo 76). They start at fixed indoor tiles and only work
  as a chain.
- **Legendary chains do not end cleanly.** 32 (Articuno) ends in Seafoam B4F with no exit plan; 75
  ends at Mt. Ember (Sevii) with no ferry home; 76 (Mewtwo) starts in Cerulean Cave B1F and no plan
  walks there; Birth Island's 02 (Deoxys) ends on the island. Navel Rock's 05 sails home to
  Vermilion (good). `navel_rock/` and `birth_island/` are plan folders with no registry entry.
- **Utility plans** (01 Ultra Balls, 08 Snorlax, 12 Super Rod, 20 sell candies, 21 coins, 70 Good
  Rod) catch nothing. 01, 12, 20, 21 and 70 do not save; 08 ends on a Route 12 tile.
- **Gift RNG's 00b** ends indoors at the Cinnabar Lab mat (by design: 01 starts there), so a queue
  that runs it must run 01 next; Fly fails from there.

## Convention (proposed)

Every catch plan:

1. **starts "anywhere outdoors"**, in Kanto or Sevii, and reaches its spot by itself: Fly within
   the region, the Seagallop from Vermilion (or `sevii_to_vermilion_center` the other way) across
   regions;
2. **ends saved, outdoors, on the tile in front of a Pokémon Center door**, with the catch
   deposited and the party healed. Sevii catches end at Vermilion's Center, as today.

Why outside the door and not facing the PC: the engine's only position-free start is
`"anywhere": "outdoors"` (Fly needs outdoors), so a plan that ends facing the PC forces every
next plan to begin with an exit-the-building leg, and a reload there boots indoors. Outside the
door is one step from the PC and the nurse, it is what `store_catch_at_center` already does for
~90 plans, and `heal_at`/`pc_deposit` route into the Center from there. The one change: save
once more at the very end, so the saved state is the clean one.

Utility plans follow the same rule (end outside a Center or shop door, saved). A legendary
chain is one unit: its first plan starts anywhere outdoors and its last plan ends outside a
Kanto Center, saved.

## Layout (proposed)

The plan folder is flat (`engine/series/plan_folder.ml` reads one directory, plus `routes/`
manifests), so subfolders inside `dex_collection/plans/` would need an engine change. Instead:

- `dex_collection/plans/`: wild and prize catches plus the utility plans they need (balls,
  rods, coins, Snorlax), numbered as today.
- A new `frlg.legendaries` program (`programs/legendaries/plans/`), the one
  `docs/roadmap/frlg-legendaries.md` already names: Articuno (Seafoam 26-32 + a new exit
  plan), Moltres (72-75 + ferry home), Mewtwo (a new walk in + 76-77), and the
  `navel_rock/` and `birth_island/` folders (+ a ferry home after Deoxys), each chain starting
  anywhere outdoors and ending outside a Kanto Center. Numbered per legendary in tens
  (`10-` Articuno, `20-` Moltres, ...), so a chain is a `--from 20 --to 29` range.
- Optionally later, `routes/` manifests in `dex_collection` (`routes/sevii.json`,
  `routes/kanto.json`) for region-grouped queues, using the existing route mechanism.

## Plans

| program | plan | start | end | Sevii | saves | notes |
|---|---|---|---|---|---|---|
| dex | `01-ultra-balls` | anywhere outdoors | `IndigoPlateau_Exterior` |  | no | utility (shopping), no catch; no save |
| dex | `02-voltorb` | anywhere outdoors | `route10_center_outside` |  | yes, 5 steps before end |  |
| dex | `03-drowzee` | anywhere outdoors | `vermilion_center_outside` |  | yes, 6 steps before end |  |
| dex | `04-ekans` | anywhere outdoors | `route10_center_outside` |  | yes, 5 steps before end |  |
| dex | `05-growlithe` | anywhere outdoors | `celadon_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `06-oddish` | anywhere outdoors | `saffron_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `07-psyduck` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `08-wake-snorlax` | anywhere outdoors | `Route12 tile (14,69)` |  | yes | utility, no catch; ends on Route 12 tile, not at a Center |
| dex | `09-shellder` | anywhere outdoors | `vermilion_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `10-scyther` | anywhere outdoors | `celadon_prize_room_outside` |  | yes, 4 steps before end | catch |
| dex | `100-unown` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `101-mantine` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `102-tangela` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `103-seel` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `104-dewgong` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `105-ponyta` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `106-koffing` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `107-grimer` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `11-paras` | anywhere outdoors | `route4_center_outside` |  | yes, 4 steps before end |  |
| dex | `12-super-rod` | anywhere outdoors | `route12_fishing_house_outside` |  | no | utility, no catch; ends outside Fishing House; no save |
| dex | `13-meowth` | anywhere outdoors | `celadon_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `14-voltorb` | anywhere outdoors | `route10_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `15-drowzee` | anywhere outdoors | `vermilion_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `16-magnemite` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `17-pikachu` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `18-magneton` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `19-tentacool` | anywhere outdoors | `vermilion_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `20-sell-rare-candies` | anywhere outdoors | `celadon_dept_store_west_door_outside` |  | no | utility, no catch; no save |
| dex | `21-game-corner-coins` | anywhere outdoors | `celadon_prize_room_outside` |  | no | utility, no catch; no save |
| dex | `22-dratini` | anywhere outdoors | `celadon_prize_room_outside` |  | yes, 4 steps before end | catch |
| dex | `23-clefairy` | anywhere outdoors | `celadon_prize_room_outside` |  | yes, 4 steps before end | catch |
| dex | `24-jigglypuff` | anywhere outdoors | `route4_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `25-horsea` | anywhere outdoors | `vermilion_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `26-seafoam-west-entrance` | anywhere outdoors | `seafoam_1f_west_entrance (indoor)` |  | no | nav only; ends **indoors** (Seafoam 1F) |
| dex | `27-seafoam-1f-boulders` | fixed: SeafoamIslands_1F[6, 21] | `seafoam_b1f_east_hole_landing` |  | no | nav only; fixed indoor start and end |
| dex | `28-seafoam-b1f-boulders` | fixed: SeafoamIslands_B1F[29, 8] | `seafoam_b2f_west_hole_landing` |  | no | nav only; fixed indoor start and end |
| dex | `29-seafoam-b2f-boulders` | fixed: SeafoamIslands_B2F[22, 7] | `seafoam_b3f_east_hole_landing` |  | no | nav only; fixed indoor start and end |
| dex | `30-seafoam-b3f-boulders` | fixed: SeafoamIslands_B3F[24, 9] | `seafoam_b4f_west_hole_landing` |  | no | nav only; fixed indoor start and end |
| dex | `31-seafoam-articuno-front` | fixed: SeafoamIslands_B4F[9, 17] | `seafoam_b4f_articuno_front (indoor)` |  | no | nav only; indoor |
| dex | `32-articuno` | fixed: SeafoamIslands_B4F[9, 3] | `SeafoamIslands_B4F (indoor)` |  | yes | static legendary; ends **in Seafoam B4F**, no exit plan |
| dex | `33-pidgey` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `34-rattata` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `35-caterpie` | anywhere outdoors | `pewter_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `36-metapod` | anywhere outdoors | `pewter_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `37-weedle` | anywhere outdoors | `pewter_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `38-kakuna` | anywhere outdoors | `pewter_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `39-nidoran-m` | anywhere outdoors | `pewter_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `40-nidoran-f` | anywhere outdoors | `pewter_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `41-mankey` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `42-zubat` | anywhere outdoors | `route4_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `43-geodude` | anywhere outdoors | `route4_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `44-spearow` | anywhere outdoors | `route10_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `45-abra` | anywhere outdoors | `celadon_prize_room_outside` |  | yes, 4 steps before end | catch |
| dex | `46-electabuzz` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `47-gastly` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `48-haunter` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `49-cubone` | anywhere outdoors | `lavender_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `50-doduo` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `51-venonat` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `52-gloom` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `53-pidgeotto` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `54-ditto` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `55-porygon` | anywhere outdoors | `celadon_prize_room_outside` |  | yes, 4 steps before end | catch |
| dex | `56-fearow` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `57-raticate` | anywhere outdoors | `fuchsia_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `58-arbok` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `59-golbat` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `60-machop` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `61-machoke` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `62-onix` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `63-marowak` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `64-primeape` | anywhere outdoors | `indigo_plateau_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `65-magikarp` | anywhere outdoors | `celadon_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `66-poliwag` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `67-poliwhirl` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `68-gyarados` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `69-seadra` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `70-good-rod` | anywhere outdoors | `FuchsiaCity` |  | no | utility, no catch; ends on a Fuchsia tile; no save |
| dex | `71-krabby` | anywhere outdoors | `viridian_center_outside` |  | catch saved; deposit/heal unsaved | catch |
| dex | `72-to-mt-ember` | anywhere outdoors | `MtEmber_Exterior` | via ferry | no | nav only; ends in **Sevii** (Mt. Ember) |
| dex | `73-mt-ember-moltres-front` | fixed: MtEmber_Exterior[28, 48] | `MtEmber_Summit (9,7)` |  | no | nav only; fixed start |
| dex | `74-moltres` | fixed: MtEmber_Summit[9, 7] | `MtEmber_Summit (9,7)` |  | yes | static legendary; ends in Mt. Ember Summit |
| dex | `75-leave-mt-ember` | fixed: MtEmber_Summit[9, 7] | `MtEmber_Exterior` |  | no | nav only; ends in **Sevii**, no ferry back |
| dex | `76-mewtwo` | fixed: CeruleanCave_B1F[7, 13] | `CeruleanCave_B1F` |  | yes | static legendary; **starts in Cerulean Cave B1F**, no plan walks there |
| dex | `77-leave-cerulean-cave` | fixed: CeruleanCave_B1F[7, 13] | `CeruleanCity` |  | no | nav only; ends outdoors (Cerulean) |
| dex | `78-natu` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `79-yanma` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `80-wooper` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `81-wobbuffet` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `82-spinarak` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `83-ledyba` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `84-heracross` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `85-qwilfish` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `86-sentret` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `87-phanpy` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `88-skarmory` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `89-larvitar` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `90-hoppip` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `91-swinub` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `92-delibird` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `93-slugma` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `94-sneasel` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `95-marill` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `96-remoraid` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `97-dunsparce` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `98-murkrow` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| dex | `99-misdreavus` | anywhere outdoors | `vermilion_center_outside` | via ferry | catch saved; deposit/heal unsaved | Sevii catch, ferries back to Vermilion Center |
| navel_rock | `00-to-navel-rock` | anywhere outdoors | `NavelRock_Harbor (Sevii)` | via ferry | no | separate unregistered folder; nav only |
| navel_rock | `01-ho-oh-front` | fixed: NavelRock_Harbor[8, 5] | `NavelRock_Summit` |  | no |  |
| navel_rock | `02-ho-oh` | fixed: NavelRock_Summit[9, 13] | `NavelRock_Summit` |  | yes |  |
| navel_rock | `03-lugia-front` | fixed: NavelRock_Summit[9, 12] | `NavelRock_Base` |  | no |  |
| navel_rock | `04-lugia` | fixed: NavelRock_Base[10, 16] | `NavelRock_Base` |  | yes |  |
| navel_rock | `05-leave-navel-rock` | fixed: NavelRock_Base[10, 16] | `VermilionCity` | via ferry | no | ends Vermilion outdoors (good) |
| navel_rock | `06-restock` | anywhere outdoors | `indigo_plateau_center_outside` |  | no | utility |
| birth_island | `00-to-birth-island` | anywhere outdoors | `BirthIsland_Exterior` | via ferry | no | separate unregistered folder; nav only |
| birth_island | `01-triangle-puzzle` | fixed: BirthIsland_Exterior[15, 24] | `BirthIsland_Exterior (15,11)` |  | no |  |
| birth_island | `02-deoxys` | fixed: BirthIsland_Exterior[15, 11] | `BirthIsland_Exterior (Sevii)` |  | yes | ends on **Birth Island**, no ferry back |
| gift_rng | `00a-old-amber` | anywhere outdoors | `PewterCity` |  | no | ends on a Pewter tile |
| gift_rng | `00b-to-cinnabar-lab-mat` | anywhere outdoors | `Cinnabar Lab mat (indoor)` |  | no | ends **indoors** (Cinnabar Lab) |

"catch saved; deposit/heal unsaved": the last save is the `store_catch_at_center` step before
the deposit (see Findings). "Sevii: via ferry": the plan sails out from Vermilion and back.

## Follow-up PRs

1. Save at the end of `store_catch_at_center` (one fragment; the plans' goldens follow).
2. `frlg.legendaries`: move the legendary chains and the two event-island folders, register
   them, guide page; add the missing exit, walk-in and ferry-home plans.
3. Utility plans: end outside a door, saved.
