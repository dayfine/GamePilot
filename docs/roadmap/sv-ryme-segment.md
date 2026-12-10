# SV AutoStory 09: Medali to Ryme (Montenevera, Ghost gym)

Plan only: nothing here has run on the console. It is the next stop after 08.08 (Larry) on both
Scarlet and Violet, in the order the save's level allows (Ryme Lv41-42; the fork's next stops,
the Dondozo Titan and the Team Star (Fairy) base, are much higher and are skipped for now).

## What the fork does

PA's route from Larry to Ryme is checkpoints 63, 70 and 71-73
(`third_party/Arduino-Source/SerialPrograms/Source/VideoGames/PokemonSV/Programs/AutoStory/`):

- **63** (`Segment_26.cpp`): out of Medali Gym, three flies to clear the minimap, then
  `move_from_medali_to_glaseado_mountain`: 11 map markers north, riding only to cross a creek
  (marker 4), ending at Glaseado Mountain Pokecenter (`fly_to_overlapping_flypoint` registers it).
- **64-69** (`Segment_27/28.cpp`): Dondozo Titan and the Fairy base. Skipped.
- **70** (`Segment_28.cpp`): flies back to Glaseado Mountain Pokecenter, then
  `move_from_glaseado_mountain_to_montenevera`: 7 markers, the last one ridden, and
  `fly_to_overlapping_flypoint` at Montenevera Pokecenter.
- **71** (`Segment_29.cpp`): flies away and back, walks four timed legs to the Gym, talks to Jacq
  inside, then the receptionist.
- **72**: back out, walks at one heading to MC Sledge and plays the Gym test: three
  `run_trainer_double_battle_press_A` in a row.
- **73**: walks at one heading to Ryme and mashes A for 420 s through her double battle.

The fork's radians below are headings as in the other ports: 360 - rad x 180 / pi.

## (1) Checkpoints

| Checkpoint | Start → end | Events | Fork source |
|---|---|---|---|
| 09.01-medali-heal-and-mart | In Medali Gym after Larry and Nemona (08.08's end) → Medali (West) Pokecenter's Mart counter | Walk out (08.06's 5.2 s back + 3 s), B to the overworld. Fly `medali_gym` → `cascarrafa_north_pokecenter` → `medali_west_pokecenter` and land (08.06's three flies). Heal at the counter. Buy 5 Hyper Potions (5 badges now; 07.05's mart steps). | 63, up to its flies; heal and mart are ours |
| 09.02-ride-medali-north | Medali (West) PC → the road's bend north of town, (610, 1002) | `ensure_overworld`, `fly_to_overlapping_flypoint`, one walk `by: ride`, 41 s | 63, markers 1-3 |
| 09.03-ride-over-creek | (610, 1002) → top of the road at the snow's edge, (724, 466) | One ride, 49 s, swims about 11 px where the road meets the creek | 63, marker 4 (the fork's ridden creek crossing) to 6 |
| 09.04-ride-to-glaseado-mountain-pc | (724, 466) → Glaseado Mountain PC | One ride, 25 s, last point within 5 px of the PC icon; `fly_to_overlapping_flypoint` (registers it); heal at the counter (wild battles on the way are Lv34-42) | 63, markers 7-11 and its fly |
| 09.05-ride-glaseado-east | Glaseado Mountain PC → east of the frozen ponds, (1064, 262) | Fly away and back (the fork's minimap clearing, as 70), one ride, 32 s | 70, markers 1-4 |
| 09.06-ride-to-montenevera-pc | (1064, 262) → Montenevera PC | One ride, 31 s, along the town's street from the north-west, end within 5 px of the PC icon; `fly_to_overlapping_flypoint` | 70, markers 5-7 and its fly |
| 09.07-montenevera-gym-reception | Montenevera PC → Gym lobby after the receptionist | Heal at the counter. Ride the street along the fork's legs (272° 4.0 s, 143° 8.8 s, 88° 1.6 s, 118° 4.8 s, drawn on the map as 05.05 did in Levincia), `enter_door` at 98°. A through Jacq (the Lucky Egg), receptionist by `dialog_race`, B through her talk (08.05's way). | 71 |
| 09.08-montenevera-gym-test | Gym lobby → in front of MC Sledge after the test | Walk out, 219° walk until his talk (`directional_spam_a`). Three `trainer_battle` events, `double`, `confirm_intro`, `end_on_dialog`, then B to the overworld. `time_limit_s` 900 each. | 72 |
| 09.09-ryme | In front of MC Sledge → Ryme beaten | 46° walk until her talk. `trainer_battle` `double`, `confirm_intro`, `terastallize`, moves and heal below, `time_limit_s` 900. A through the talk to the overworld. | 73 (the fork mashes A; ours fights) |
| 09.10-montenevera-heal | After Ryme → Montenevera PC counter | Walk out, fly away and back, heal (the next stop starts here) | 74's first fly; heal is ours |

Each checkpoint saves at its end. The ride splits fall on landmarks (a road bend, the creek's far
bank, the snow line, the pond's east end) and each is under 50 s, so a retry stays short.

## (2) Rides on the map

There is no stitched map north of Medali yet: `porto_marinada_medali` ends about 450 px above the
town. These drafts were planned with `dev/maps/sv_route_plan.py --swim` on a stand-in colour map:
Bulbapedia's Paldea map (`Paldea.png`, the in-game art at half the minimap's scale) scaled 2x,
with our real `porto_marinada_medali` tiles pasted over the overlap. It registers on our map at
NCC 0.80, scale exactly 0.5, and its frame is `porto_marinada_medali` shifted by (-1780, +774),
so Medali (West) PC (2069, 615) is (289, 1389) here. Points are in that frame and will move once
the real map is stitched; the routes' shape should not.

![Overview: Medali to Montenevera](img/sv-ryme-overview.png)

Medali to Glaseado Mountain PC, 115 s, three checkpoints. The route takes the road north out of
Medali, swims the creek where the road meets it (the fork rides across there too), climbs the
road to the snow line and goes up the snow to the PC:

![09.02-09.04](img/sv-ryme-ride-glaseado.png)

Glaseado Mountain PC to Montenevera, 63 s, two checkpoints, then the Gym on the fork's legs
(black, drawn at an assumed 8 px/s on foot; to be measured):

![09.05-09.07](img/sv-ryme-ride-montenevera.png)

The PC called "Glaseado Mountain Pokecenter" in the fork is taken to be the red roof at the
snow's south-west edge, (674, 262): the fork's next leg from it goes to Casseroya Watchtower 3,
which is near there. Montenevera is the town at (1260, 280), with its PC's red roof at the north
end of its street and the Gym's dark building at the south-east end; Bulbapedia puts the battle
court in front of the Gym. All three need confirming on the console's map. The planner's route
tried to circle the Montenevera PC block, so 09.06 is cut at the street west of it and ends with
one straight leg east into the PC.

Scratch files (`/private/tmp/claude-501/s/742321713219/scratchpad/ryme/`): `draft_colour.png`,
the plans `full/91-a.plan.json` and `full/92-b.plan.json`, and `draw.py`.

## (3) Battle plan

Party: Skeledirge Lv41 (Torch Song, Flamethrower, Tackle, Snarl), Fletchinder Lv30, Kirlia Lv27;
about 15 Super Potions and 3 Revives. Every battle in this Gym is a double, so slots 0 and 1 lead.

- **Gym test** (Lv40 pairs: Shuppet/Greavard, Haunter/Misdreavus, Sableye/Drifblim). The game
  heals the party between the three battles. Same moves as Ryme; no Tera.
- **Ryme**: Banette 41, Mimikyu 41, Houndstone 41, Toxtricity 42 (Tera Ghost). Her moves include
  Shadow Sneak, Sucker Punch, Phantom Force, Crunch and Hex, all super effective on Skeledirge
  (Fire/Ghost), plus spread moves (Icy Wind, Discharge, Hyper Voice).
- **Lead**: Skeledirge + Fletchinder. Kirlia stays third: Ghost and Poison hit it hard.
- **Moves**: Skeledirge `[0, 1, 3, 2]` as 08.08 (Torch Song first: STAB, and +1 Sp. Atk each use;
  fire is neutral on all four). Fletchinder: its fire move first.
- **Tera**: Skeledirge on turn 1. Tera Fire removes its Ghost and Dark weaknesses and doubles
  STAB on Torch Song. Check its Tera type on the summary first.
- **Heals**: `{"use": "hp", "when": "hp_below", "hp_below": 35}` (the 12-09 policy) on Skeledirge,
  up to 8 uses, Hyper Potions first. Start 09.08 and 09.09 at full HP (09.07 heals).
- **Odds**: `late.cjs` (singles, approximate movesets) gives Lv41 36%, Lv42 69%, Lv44 91% with
  Tera, and 4-21% without. Doubles with a Lv30 partner is likely worse. Following "no grind first",
  try at the natural level (the test and the rides add some EXP) and retry a couple of times. After
  two losses, grind Skeledirge to about Lv44 with the Lucky Egg that Jacq gives at 09.07.

## (4) Gaps before plans can run

1. **Map.** Capture and stitch `medali_montenevera` (Medali to Montenevera, about 1600 x 1500
   minimap px; `dev/maps/README.md`). Then re-plan on the real colour mosaic, read the PC and Gym
   icons into `fly_places.json` (`glaseado_mountain_pokecenter`, `montenevera_pokecenter`,
   `montenevera_gym`) and check the stand-in's PC guesses. The planner has no snow class: snow is
   classed as "light" open ground (cost 15) and frozen ponds as water or light, so it cannot see
   slopes. On snow, use few straight legs at a measured heading (the open-ground rule), not
   many corrected waypoints.
2. **Double battles.** `trainer_battle` `double` has run once (02.15, Lacey, no heal). Missing:
   - a move list per active (one `moves` list drives both Skeledirge and Fletchinder);
   - a heal in a double: `Battle_hp` reads the acting Pokémon's card, but the heal always goes to
     party slot 0, so the partner's low HP can trigger a heal on Skeledirge;
   - the crowd's cheer lines during Ryme's battle: check they do not end the battle;
   - three back-to-back doubles (`end_on_dialog`, then `confirm_intro` into the next) never run.
   Reader changes need positive and negative double-battle frames (R37), in their own PR.
3. **Level gap.** Skeledirge is Lv41 against a sim that wants Lv44. There is no SV grind
   program and no step that gives a held item (the Lucky Egg). Only needed if 09.09 loses twice.
   A doubles version of the scratch sim (`route.cjs` is singles only) should come first.
4. **Inside Montenevera.** The Gym door, MC Sledge and Ryme are reached only by the fork's
   headings from the fly landing. If the street ride along its legs fails twice, record one hand
   ride (padbridge) and probe each spot with a radius-400 one-point plan.
5. **Fly on snow.** The fork notes that the snowy map falsely triggers its fly-menu detector
   (`MapDestinationMenuDetector`) and works around it with a marker or a zoom-out. Check that our
   fly's destination-menu read holds on snow before 09.05.

## (5) PR order

1. This note.
2. Console: capture `medali_montenevera`, stitch, PGM and README line; confirm the PCs on the map.
3. Doubles: a move list per active and the heal target, with tests (reader frames in a separate PR
   if a reader changes).
4. 09.01-09.04 plans, fly place for Glaseado Mountain PC, guide paragraph. Run 3x on the leading game, then 1x on the other.
5. 09.05-09.06 plans and the Montenevera PC fly place.
6. 09.07-09.08 (reception, Gym test).
7. 09.09-09.10 (Ryme, heal) and the guide's 09 paragraph. Grind tooling only if 09.09 needs it.
