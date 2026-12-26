# Sevii Story

Plays the Sevii Islands story after the Cinnabar Gym: Bill's trip to One Island, the Meteorite
errand and Lostelle's rescue, back to Cinnabar Island; then, with the National Pokedex, Celio's
Ruby from Mt. Ember and the Rainbow Pass; then HM07 from Four Island's Icefall Cave, taught to
Blastoise as Waterfall, and up the cave's falls to Lorelei and the Rockets at its back.

Then the Seagallop to Six Island, the Water Path and Ruin Valley, the Dotted Hole's door opened with
Cut, and down its holes to the Sapphire, which a thief takes.

Then Five Island: the Meadow's Rockets, the warehouse door's two passwords, the warehouse's spin
floor and its Admins, and Gideon, who gives the Sapphire back. Celio takes it and links the
network, which sends the Cerulean Cave guard away; the run ends in the cave, below Mewtwo.

Your save must have turned Bill down when he asked after the Cinnabar Gym, so that he still waits
in the Center. "What happens" below lists each checkpoint.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

<!-- generated:needs -->
- the volcano badge
- blastoise in the party (party_swap)
- a member knows fly (fly)
- a member knows surf (surf)
- a member knows strength (push_boulder)
- a member knows waterfall (waterfall)
- a member knows cut (cut_from_party)
- the thunder badge (fly)
- the soul badge (surf)
- the rainbow badge (push_boulder)
- the volcano badge (waterfall)
- the cascade badge (cut_from_party)
- escape-rope at least x4 (use_item)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

Also:

- Save anywhere outdoors in Kanto, where Fly works; Supplies and Team Training end so.
- Have turned Bill down when he asked after the Cinnabar Gym, so he still waits in the Pokemon
  Center.
- From 07 on, have the National Pokedex (Professor Oak upgrades it once 60 kinds are caught):
  without it Celio does not ask for the Ruby and 08's Rockets don't battle.
- For 08 to 10, a member that knows Surf and one that knows Strength; for 10, an Escape Rope
  each (in 10 Fly brings you back to One Island). No Rock Smash: every walk goes round the rocks. Super Repels help
  (fewer wild battles mid-walk) but are not required: a repel step with none in the bag is passed by.
- **FireRed or LeafGreen, English.** For LeafGreen pass `--options game=leafgreen`, so a Switch run opens
  LeafGreen's tile on HOME.
- Bring a strong sweeper (default `blastoise`; pass `--options sweeper=SPECIES` for another
  starter): the program moves it to the front before Three Island's Bikers, and it fights every
  trainer battle on its own (see "Known limits").

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME and its RNG seed table |
| `sweeper` | text | default `blastoise` | party member that leads and sweeps battles (species slug) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`).

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.sevii_story --from 01-to-one-island --to 18b-mewtwo-front --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.sevii_story --from 01-to-one-island --to 18b-mewtwo-front --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.sevii_story --from 01-to-one-island --to 18b-mewtwo-front
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-to-one-island | Fly to Cinnabar; Bill takes the Seagallop to One Island, Celio gives the Tri-Pass |
| 02-to-two-island | One Island's harbor: the Seagallop to Two Island, to the Joyful Game Corner's door |
| 03-to-three-island | The Joyful Game Corner's owner asks for Lostelle; the Seagallop to Three Island |
| 04-three-island-bikers | Three Island's port turns storage back on; the Bikers and Cue Ball Paxton |
| 05-berry-forest | Bond Bridge's trainers, the Berry Forest and Lostelle's Hypno; home to the Game Corner |
| 06-back-to-cinnabar | The Meteorite for a Moon Stone; Bill's goodbye on One Island and the Seagallop to Cinnabar |
| 07-celio-asks-for-ruby | Fly to Vermilion, the Seagallop to One Island; Celio asks for the Ruby |
| 08-mt-ember-rockets | Kindle Road to Mt. Ember; the Rockets' password, both grunts beaten, into the Ruby Path |
| 09-ruby-path | Down the Ruby Path: B2F's and B3F's boulders, the Ruby on B5F |
| 10-rainbow-pass | Escape Rope out of the Ruby Path, Fly to One Island; Celio takes the Ruby and gives the Rainbow Pass |
| 11-to-four-island | Fly to Vermilion and the Seagallop to Four Island on the Rainbow Pass |
| 12-icefall-hm07 | The rival's scene on Four Island, Surf into Icefall Cave, down through its thin ice and over B1F's ice to HM07 |
| 13-teach-waterfall | HM07 Waterfall to Blastoise over Bite, in Icefall Cave |
| 14-icefall-lorelei | Waterfall up Icefall Cave's falls, to the back: Lorelei and the Rockets, one Grunt |
| 15a-to-six-island | An Escape Rope out of Icefall Cave, Fly to Four Island, and the Seagallop to Six Island |
| 15b-water-path | Six Island and the Water Path, past Hiker Earl, to its south end by Ruin Valley |
| 15c-ruin-valley-door | Ruin Valley past its Ruin Maniacs to the Dotted Hole's door, opened with Cut from the party menu |
| 15d-dotted-hole | Down the Dotted Hole's holes to the Sapphire, and the thief's scene |
| 16a-to-five-island | Escape Rope out of the Dotted Hole, Fly to Six Island, the Seagallop to Five Island; healed |
| 16b-meadow-warehouse-door | Five Island Meadow: three Rockets, both passwords at the warehouse door, into the Rocket Warehouse |
| 16c-warehouse-spinners | Rocket Warehouse: over the spin floor past three grunts, to the east stop below the Admins |
| 16d-warehouse-gideon | Rocket Warehouse: both Admins, then Gideon; the Sapphire back |
| 17a-to-celio-with-sapphire | Escape Rope out of the warehouse, the Seagallop to One Island, below Celio with the Sapphire |
| 17b-celio-links-hoenn | Celio takes the Sapphire: the Network Machine links with Hoenn |
| 18a-to-cerulean-cave | The Seagallop to Vermilion, Fly to Cerulean, healed; Surf down the river into Cerulean Cave |
| 18b-mewtwo-front | Cerulean Cave: 1F, 2F and back down to B1F, below Mewtwo |

<!-- plans: a695c7040b16 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-to-one-island | the volcano badge; a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 02-to-two-island | tri-pass at least x1 (promised before); at the start, OneIsland_PokemonCenter_1F |
| 03-to-three-island | meteorite at least x1 (promised before); at the start, TwoIsland |
| 04-three-island-bikers | blastoise in the party (party_swap); meteorite at least x1 (promised before); at the start, ThreeIsland_Harbor |
| 05-berry-forest | at the start, ThreeIsland |
| 06-back-to-cinnabar | at the start, TwoIsland_JoyfulGameCorner |
| 07-celio-asks-for-ruby | the volcano badge; a member knows fly (fly); the thunder badge (fly); meteorite x0; at the start, anywhere outdoors where Fly works |
| 08-mt-ember-rockets | blastoise in the party (party_swap); a member knows surf (surf); the soul badge (surf); tri-pass at least x1 (promised before); at the start, OneIsland_PokemonCenter_1F |
| 09-ruby-path | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, MtEmber_RubyPath_1F |
| 10-rainbow-pass | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, MtEmber_RubyPath_B5F |
| 11-to-four-island | a member knows fly (fly); the thunder badge (fly); rainbow-pass at least x1 (promised before); ruby x0; tri-pass x0; at the start, anywhere outdoors where Fly works |
| 12-icefall-hm07 | one of super-repel, max-repel; blastoise in the party (party_swap); a member knows surf (surf); the soul badge (surf); at the start, FourIsland_Harbor |
| 13-teach-waterfall | blastoise in the party (teach); at the start, FourIsland_IcefallCave_1F |
| 14-icefall-lorelei | blastoise in the party (party_swap); a member knows surf (surf); a member knows waterfall (waterfall); the soul badge (surf); the volcano badge (waterfall); at the start, FourIsland_IcefallCave_1F |
| 15a-to-six-island | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, FourIsland_IcefallCave_Back |
| 15b-water-path | one of super-repel, max-repel; blastoise in the party (party_swap); at the start, SixIsland_Harbor |
| 15c-ruin-valley-door | one of super-repel, max-repel; blastoise in the party (party_swap); a member knows cut (cut_from_party); the cascade badge (cut_from_party); at the start, SixIsland_WaterPath |
| 15d-dotted-hole | at the start, SixIsland_RuinValley |
| 16a-to-five-island | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, SixIsland_DottedHole_SapphireRoom |
| 16b-meadow-warehouse-door | blastoise in the party (party_swap); at the start, FiveIsland_PokemonCenter_1F |
| 16c-warehouse-spinners | at the start, FiveIsland_RocketWarehouse |
| 16d-warehouse-gideon | at the start, FiveIsland_RocketWarehouse |
| 17a-to-celio-with-sapphire | sapphire at least x1 (promised before); escape-rope at least x1 (use_item); at the start, FiveIsland_RocketWarehouse |
| 17b-celio-links-hoenn | sapphire at least x1 (promised before); at the start, OneIsland_PokemonCenter_1F |
| 18a-to-cerulean-cave | a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); sapphire x0; at the start, OneIsland_PokemonCenter_1F |
| 18b-mewtwo-front | blastoise in the party (party_swap); a member knows surf (surf); the soul badge (surf); at the start, CeruleanCave_1F |
<!-- /generated -->

## Known limits

- Once Celio has given you the Tri-Pass, Bill's PC storage stays off until you reach Three Island's
  port. That is the game's own rule, so a program that uses the PC can't run in between.
- It stops on Cerulean Cave's B1F below Mewtwo, before the battle: a shiny Mewtwo is a static
  RNG from a save there ([Legendaries](legendaries.md)' `32-mewtwo`). Fly does not cross between Kanto and the Sevii Islands (nor between the Sevii maps for
  1 to 3, 4 and 5, and 6 and 7). With the Rainbow Pass `ferry` reads both destination pages from
  Vermilion and every Sevii harbor, so a plan can sail anywhere.
- 11 starts from a Kanto save, outdoors, not from 10's end in One Island's Center: Fly does not
  reach Vermilion from the Sevii Islands. Give `--options fly_slot=N`.
- 12 needs a Super Repel or a Max Repel (the pre-flight stops without one; Lavender's Mart sells
  Super Repels, Indigo Plateau's Max Repels) and a lead above Icefall Cave's wild Pokemon: a wild
  battle on 1F's thin ice can leave the program a tile off, and a second step on thin ice drops
  you a floor.
- 13 teaches Waterfall to Blastoise over Bite, so Blastoise must know Bite (or Waterfall already).
  The pre-flight does not read the TM Case: without HM07 the teach stops (`tm_not_found`).
- 14 needs a member knowing Surf and Waterfall and the Volcano Badge. Its Grunt (Zubat, Zubat and
  Golbat, Lv 38) is fought by the first Pokemon alone, as the Bikers are. A Max or Super Repel is
  used when held; without one a wild battle on the Entrance's water can leave the program a tile
  off below the falls.
- 15a needs a second Escape Rope (out of Icefall Cave's back) and Fly to Four Island, as the rope
  leaves you on a ledge cut off by water. 15b and 15c need a Super or Max Repel and fight the
  hikers in the way (Earl on the Water Path; Stanly and Foster in Ruin Valley, Lv 48 to 50 Rock
  and Ground types) with the first Pokemon alone. 15c opens the Dotted Hole's door with Cut chosen
  from the party menu, from the first member whose menu lists CUT, and needs the Cascade Badge.
- 16a and 17a each use an Escape Rope (out of the Sapphire Room, then out of the warehouse). There
  is no Center between 16a and 18a: the first Pokemon fights the Meadow's and the warehouse's
  Rockets alone, both Admins (Lv 52 to 55) and Gideon, so bring one strong enough, or potions.
  17b's hand-over starts the roaming beast; for a shiny one, run Roaming RNG from 17a's save
  instead. 18b needs a Super or Max Repel and Surf.
- Keep room in the bag's Items pocket for the Moon Stone: with none, Lostelle's father keeps it and
  the run fails its end check.
- Bring two Super Repels if you can: without them the run goes on, but a wild battle in Bond
  Bridge's grass can leave the program thinking you stand a tile from where you do, and it walks
  off its way.
- The Bikers' battles are fought by the party's first Pokemon alone, with its moves in order; if it
  faints, the program stops there. A team weaker than a Lv 60 BLASTOISE against Lv 37 to 39
  Koffing, Grimer, Weezing and Muk may lose. The same holds for Bond Bridge's trainers (Bellsprout,
  Weepinbell, Bulbasaur and Ivysaur, Lv 36 to 37) and Lostelle's Hypno (Lv 30).

## How it works

The roadmap is `docs/roadmap/frlg-sevii-islands.md`; the scripts named here are pokefirered's.

**The gate.** 01's precondition is the game's own gate for Bill's trip, the Volcano Badge, read off
the Trainer Card: Blaine's win sets it and starts Bill's scene
(`CinnabarIsland_Gym_EventScript_DefeatedBlaine`). Nothing on the trip checks the Hall of Fame but
one line of Celio's scene. Celio asks for the Ruby only once the National Dex is on
(`OneIsland_PokemonCenter_1F_EventScript_Celio`): that is the later stages' gate.

**The end.** The program ends when Cerulean Cave opens: Celio takes the Sapphire and the guard
leaves (`FLAG_HIDE_CERULEAN_CAVE_GUARD`). The roadmap plans the checkpoints after 06, from pret:

| Stage | Planned checkpoints | First missing feature |
|---|---|---|
| National Dex and the Ruby | done: 07-celio-asks-for-ruby to 10-rainbow-pass | |
| Icefall Cave (it moves Ruin Valley's scientist) | done: 11-to-four-island to 14-icefall-lorelei | |
| The Sapphire | 15-dotted-hole, 16-rocket-warehouse, 17-celio-sapphire | Cut from the party menu, holes, spinners |
| Proof | 18-cerulean-cave | Surf |

**01, the first trip.** Bill offers it when you leave Cinnabar Gym with the seventh badge; a player
who said no finds him in the Cinnabar Pokemon Center, even after the Hall of Fame
(`CinnabarIsland_EventScript_DeclineSailToOneIsland`). Vermilion's sailor sails only once that trip
is done (`VermilionCity_EventScript_FerrySailor`), and the Tri-Pass comes from Celio at its end. The
walkthrough drafts (#41) started at Vermilion and assumed the Tri-Pass; 01 replaces their sb-01.

**The YES.** It runs one script to its end: one `answer` event, then a `scene` that ends below Bill
in One Island's Center. On FireRed an `answer` event starts its own talk: a `talk` event's settle
presses B, and B answers NO.

**Standard Centers.** 17 of FireRed's 19 Centers share one layout: `Frlg_overworld.Standard_center`
codes that room as the fork's story does (`PokemonFRLG_CodedRooms`), with each Center's people
(`Frlg_overworld.Center_people`, from pret) as obstacles. The world loader uses it for every
standard Center, even where PokemonSimulation has a map, so Cinnabar's needs none. Only the Indigo
Plateau's and One Island's Centers, with layouts of their own, come from their map files.

**Bill's Center.** The `cinnabar_center_bill` place and the route reach Cinnabar's coded room, and
`heal_at` and `make_room` walk the same room in every standard Center.

**The fade-in.** A room entered by its door comes up dim and holds still for about 600ms before it
fades in; the walk waits for that (`Warp_fade_in`) before its first step, so no step is lost.
Celio's scene also turns off Bill's PC storage (`FLAG_SYS_PC_STORAGE_DISABLED`) until Three
Island's port turns it back on (`ThreeIsland_Port_OnTransition`).

**02, the Seagallop.** The `ferry` action (`Seagallop`) talks to a harbor's sailor, reads his list
(`Script_menu.seagallop_islands`), moves the cursor to the island and settles the crossing, which
lands at (8, 5) of the island's harbor, facing south. Until Bill's trip home the list is the two
other islands of One, Two and Three, then EXIT (`EventScript_ChooseDestFromOneIsland`).

**The list after Bill's trip.** VERMILION tops it; One and Two Island's are read
(`Script_menu.seagallop_vermilion`). Three Island's lists are in narrower windows, not read without
the Rainbow Pass.

**The Rainbow Pass's lists.** With it every sailor at Vermilion and the Sevii harbors shows the
destination pages instead (`DrawSeagallopDestinationMenu`), each leaving out the harbor sailed
from: page 0 lists the first four of VERMILION and One to Seven Island, then OTHER
(`Script_menu.seagallop_destinations`); OTHER opens page 1 with the next three
(`Script_menu.seagallop_more_destinations`).

At Vermilion a MysticTicket or AuroraTicket puts its list first, whose SEVII ISLANDS row opens the
pages. All of them are read.

**02's end.** It stops below the Game Corner's door facing east, not north: a press toward a door
walks in whichever way the player faces (`TryDoorWarp`).

**03, the owner's scene.** On the Joyful Game Corner's mat the scene runs at once
(`TwoIsland_JoyfulGameCorner_EventScript_HelpFindLostelleScene`): Lostelle's father comes down,
the player steps a tile west, and a Biker comes in on the door tile. 03 settles it as a `scene`
and declares where it leaves the player, (4, 8) facing east. It sets `VAR_MAP_SCENE_THREE_ISLAND`
to 2, which no screen we read shows. 03 then sails to Three Island (the list's second row).

**Scene-only people.** The room's map has that Biker on the door tile (5, 8), with his hide flag,
which the game sets at the new game and no script clears: the scene shows him with `addobject` and
takes him away. `Frlg_overworld.Scene_only_people` lists such people, and the runner's world treats
them as not there, so the walk out goes over the door. Other hidden people still count.

**04, the Bikers' rows.** 04 walks through the port into town and stops below the Bikers at
(8, 28). Two rows of coord events cross the street: row 27 runs the boss's intro
once the scene var is 2, row 26 the battles once the intro has set it to 3. Their text shows the
moment the player lands, so each row is reached with a `step` event, which holds one tile and
watches nothing; a walk would take the text for a message on its way, press B and answer NO.

**04, the battles.** The intro is a `scene`. On (8, 26) a Biker asks "You wanna make something of
it or what?": an `answer` YES, whose settle stops at the battle it starts. One `train` event with 4
battles fights the three goons and Cue Ball Paxton (`Frlg_actions.Trainer_battles`): it presses the
lines between battles, the lead attacks with its moves in slot order, and the last lines are
settled to a quiet overworld. A fainted lead fails the event as `battle_lost`.

**04, the lead.** A `party_swap` puts BLASTOISE (Lv 60, Surf) first. On mGBA, with MIMIEN (Lv 33)
in slot 1, every battle opened on it, since Gen 3 puts the party back in order after a battle, and
it fainted in the second. Surf takes most of the Lv 37 to 39 Pokemon in one hit, so there is no
heal first (no free control between the battles anyway).

**04, the battle style.** The save plays with the Set battle style; under Shift, "Will ... change
POKéMON?" is read (`Switch_offer`) and answered NO.

**04's money.** It ends on (8, 26) facing north with $3,196 more: 740, 760, 760 and 936 (4 x the
last Pokemon's level x the class's base, Biker 5, Cue Ball 6).

**05, the repels.** It heals at Three Island's Center, since 04 does not. The Bikers' scene removed
them for good, so `Frlg_overworld.Scene_removed_people` leaves them off the maps. Two Super Repels
keep wild Pokemon away: without them a wild battle on an open leg in the bridge's grass left the
walk reckoned a tile ahead, and it went on into grass off the way.

**05, the repels' steps.** A Super Repel lasts 200 steps and the game refuses another while one
works. The first, used at the Center, has some 30 steps left at the forest's mat; the walk paces
row 39 by the mat wall to wall four times (57 steps) and uses the second there, for the 190 or so
steps to Lostelle. Each wears off on a leg held to a wall, which walks on after the message.

**Bond Bridge's trainers.** `ThreeIsland_BondBridge` has seven, and two cannot both be walked
around (a reachability pass over the map and their sight): Aroma Lady Violet at (68, 10) looks west two tiles over the only way from the east half,
and Aroma Lady Nikki wanders a 3 by 3 box round (27, 10) looking five tiles every way. The planner
keeps off a standing trainer's line where it can (the twins' double battle is walked around) and
treats the rest as open.

**Fighting them.** On a route event with `"fight_trainers": true` (05's `over_bond_bridge`; off by
default), a leg onto a tile an unbeaten trainer may see is walked in pieces
(`Frlg_overworld.Trainer_crossing`). Each piece ends on such a tile, then the walk waits as long as
the fork's `trainer_full_watch()`: 1.5 s, a walking tile for each tile of sight, then 1 s.

**After a sighting.** A text is closed first. With no battle after it (a Repel's end), the walk
watches again and goes on. A battle after it is the trainer's, a `train` battle: they are
beaten for the rest of the walk, and the walk is planned again from that tile round where the
trainer may now stand (the tile beside the player toward each tile they may have looked from). The fork instead holds the whole leg and finds the player from the stop's timing; a
wanderer may see the player from more than one tile, so here the tile is fixed first.

**05, Lostelle.** The walk goes from the Berry Forest's south mat to (4, 9), below her. Her script
(`ThreeIsland_BerryForest_EventScript_Lostelle`) starts a wild battle with a Hypno Lv 30 and does
not check its outcome. The `talk` stops at the battle, and a `battle` event
(`Frlg_actions.Scene_battle`) fights it with the lead's moves in slot order.

**05's end.** A `scene`: Lostelle gives an Iapapa Berry, sets `FLAG_RESCUED_LOSTELLE`, and the game
warps the player to the Joyful Game Corner (6, 6), turned north, where her father's thanks run at
once (`TwoIsland_JoyfulGameCorner_EventScript_FoundLostelleScene`).

**06, the Moon Stone.** It talks to Lostelle's father at (5, 5)
(`TwoIsland_JoyfulGameCorner_EventScript_LostellesDaddy`): he takes the Meteorite, sets Celio's VAR
to 2 and gives a Moon Stone if the bag has room. Then it sails to One Island (the list's first row)
and walks into its Center.

**06, the goodbye.** Column 12 of One Island's Center, rows 6 to 9, holds four coord events while
Celio's VAR is 2 (`OneIsland_PokemonCenter_1F_EventScript_LeaveOneIslandScene`): the walk stops at
(11, 7) and a `step` goes on. The script sails the player with Bill to Cinnabar, (21, 7)
(`src/seagallop.c`), and Bill's last line runs (`CinnabarIsland_EventScript_ReturnFromSeviiIslands`).

**After 06.** One `scene` settles that; 06 ends at (21, 7) facing south. Cinnabar's VAR is now 4,
so every Sevii harbor's list starts with VERMILION (`EventScript_ChooseDestFromOneIslandVermilionAllowed`),
a window of four rows that `Seagallop` reads at One and Two Island. The two islanders by Three Island's
street hide once Lostelle is home (`ThreeIsland_EventScript_HideAntiBikers`).

**07, Celio's request.** Fly does not reach the Sevii Islands, so 07 flies to Vermilion and takes
the pier's Seagallop: with the Tri-Pass its sailor shows ONE, TWO and THREE ISLAND
(`VermilionCity_EventScript_ChooseSeagallopDestTriPass`). Celio stands at (15, 6) facing his
machine; with the National Pokedex on, he asks for the Ruby
(`OneIsland_PokemonCenter_1F_EventScript_CelioRequestRuby`) and sets his VAR to 4.

**08, the Rockets.** Kindle Road is walked as [Legendaries](legendaries.md)' Moltres trip walks it (two Surf
crossings, the joggers' gap in column 14). The only way to the Ruby Path's mouth crosses row 43 at
x 37 to 39, whose coord events run the Rockets' password scene
(`MtEmber_Exterior_EventScript_RocketPasswordScene`), so a `step` lands on it.

**08, the grunts.** They are not trainers that look: each is talked to, a `talk` then a `battle`,
and the lines after are a `scene`. The second one beaten makes both leave in a fade. The mouth (42, 39) is rock in the map
file: `MtEmber_Exterior_OnLoad` puts the cave entrance there once Celio's VAR is 4.

**09, the boulders.** B2F's three boulders and B3F's two shut the way down; 09 pushes them with
`push_boulder` (Strength turned on at the first push of each floor): on B2F (9, 3) east twice,
(12, 5) east, (12, 2) north; on B3F (10, 4) east then south, and (15, 13) ten tiles west to the end
of row 13. The Ruby on B5F is picked up as an item ball.

**10, the Rainbow Pass.** An Escape Rope leaves the Ruby Path to the tile below its mouth, and Fly
takes the player to One Island, below its Pokemon Center.

**Fly on the Sevii Islands.** The fly map shows the islands' own page (1 to 3 from Mt. Ember), with
no switch to another, so Fly reaches only that page's towns (`src/region_map.c`,
`InitRegionMapType`). The cursor starts on the player and stops at the page's edge, so the up-left
corner works there as in Kanto.

**10, Celio.** He takes the Ruby and asks "May I ask one more favor?"; an `answer` YES, then a
`scene`: the Tri-Pass for the Rainbow Pass and the map's page for Four to Seven Island
(`OneIsland_PokemonCenter_1F_EventScript_GiveRainbowPass`), and his VAR goes to 5.

**11 and 12, Four Island.** 11 flies to Vermilion and sails on the Rainbow Pass's pages to Four
Island's harbor. Its first arrival runs the rival's scene at once
(`FourIsland_EventScript_RivalScene`); the player ends a tile west of the harbor's mat.

**12, the way to HM07.** HM07 lies on 1F east of its ledges, reached only by B1F's ladder (15, 16)
from B1F's ice field. Only a fall through 1F's thin ice at (16, 9) reaches the field, and that room
only B1F's ladder (12, 3), under the thin ice at (8, 3).

**12, thin ice and ice.** Thin ice cracks under a first step; the next drops the player to the same
tile a floor down (`IcefallCaveIcePerStepCallback`). Walks step on each thin tile once, and
`thin_ice_drop` steps on, back and on again. On ice the walker slides as the game does
(`Frlg_overworld.Ice_floor`): B1F's field is slid north, east, south and west to (17, 13).

**13, Waterfall.** The `teach` action (`Frlg_actions.Teach_move`) reads the party, opens HM07 in the
TM Case, picks Blastoise and forgets Bite, keeping Surf and Blizzard. The player stays on the tile, where
the next stage climbs the cave's waterfall.

**14, the way to the falls.** 1F's ledges go only west and south, so the walk goes back out of 1F's
mouth to the Entrance's west bank and Surfs east, then north to (17, 21) below the falls (x 15 to 19,
y 14 to 20 in pret's layout). The maps draw falls as water; a step onto them while surfing is
pushed back south (`ForcedMovement_PushedSouthByCurrent`).

**14, Waterfall.** The `waterfall` action (`Frlg_actions.Waterfall`) turns north if it must, presses
A on the falls, answers YES to "Would you like to use WATERFALL?" and waits out the climb: the game
walks the player north while the tile is still falls (`Task_UseWaterfall`), so the plan declares
the end, (17, 13), on the water above.

**14, Lorelei.** From the top the walk lands at (9, 9), takes the warp (9, 7) to 1F's north part
and goes through (3, 6) to the back. Row 18 there runs Lorelei's scene
(`FourIsland_IcefallCave_Back_EventScript_LoreleiRocketsScene`), so a `step` lands on (12, 18). One
`train` battle covers the scene: the player is walked to (13, 15), the Grunt battles at once, then
the Grunts leave and Lorelei thanks the player, who ends facing west. The prize is $1,216.
