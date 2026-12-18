# Scarlet and Violet AutoStory

AutoStory plays the Scarlet and Violet story on one save. Each checkpoint follows a section of the route and reports where the run stopped.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

00.00-new-game starts on the Switch HOME with no save for the game, its tile among HOME's first eight. The game is Scarlet unless `--options game=violet` picks Violet. It has no save until after the opening, so closing the game is enough to start over. It closes the running game, finds the game's tile by its HOME title, and starts it. On the language list it picks the language, picks the look, types the name on the Switch keyboard and confirms Ready!. It ends as the opening movie starts, which is where 00.01-opening-movie begins.

The tile is found by HOME's title in Traditional Chinese (朱 for Scarlet, 紫 for Violet), as console A shows it. A console with HOME in another language needs its own title templates. The name is typed on the keyboard's Latin page, which it opens on in English and Traditional Chinese (both played on console A). Korean is refused before any press, untried.

01.01-options starts in the bedroom with free control, where 00.01-opening-movie ends, with the game in English or Traditional Chinese (`--options language=en` or `zh-Hant`; the checkpoints after 00.00-new-game read the game's text, and a run past the new game in another language is refused before it starts). It saves first, as the fork does at each tutorial checkpoint. Then it opens Options and sets text speed Fast, skip move learning On, send to boxes Automatic, give nicknames Off, camera support Off, autosave Off, show nicknames Don't show, skip cutscenes On and helping functions Off. The rest keep their defaults and the volumes are left alone. Autosave Off means later checkpoints restart from that save.

01.02-map-tutorial starts in the bedroom with free control, where 01.01-options ends, and saves first. It goes downstairs, where the Skwovet stops the player, then talks with Mom in the kitchen and Clavell at the front door. It dresses up upstairs, talks with Clavell in the living room, and takes the Rotom Phone outside. It ends after opening the map, clearing the map app's tutorial, setting the map to fixed view and closing the phone. If it fails, close the game from HOME and start it, which reloads the bedroom save.

01.06-catch-tutorial starts at the gate with free control, where 01.05-mom-sandwich ends, and saves first. It walks to Nemona in five legs, each a camera turn by the minimap's N and a timed walk: up the path past the rock, toward the path's bend, along the cliff by the path and round its corner, west past a bush, then north through the gap. The first walks end either at the bend or a few metres short of it by the cliff; sliding along the cliff brings both to the gap, and once Nemona's scene starts the legs left are skipped. The fork places two map markers instead and retries the checkpoint until it passes. It then presses A through Nemona's catch tutorial and its battle with a Lechonk until the overworld returns (with B after each A, so it does not talk to her again), and checks that control has returned. The battle may be lost; the story goes on.

01.04-nemona-battle, 01.05-mom-sandwich and 01.06-catch-tutorial are each four events in their plan: the save, the walk (its legs, each a compass heading in degrees and a time with the stick up, then forward until a dialog box), the talk mashed through, and checking that control has returned. A run that stops names the event it stopped in.

To run 00.01-opening-movie alone, start during the opening movie, or while the seated player’s left-stick prompt is visible. The program assumes you prepared that start. It can recognize Switch system screens, but cannot distinguish another in-game scene before it starts pressing A.

02.07-olive-roll starts in front of the Olive Roll attendant after the optional trainer battles. It enters the arena, rolls the olive into the finish basket, and clears the completion dialogue. This checkpoint is still in testing.

02.10-teal-mask-unlock starts outside Cortondo Gym after Katy's Bug Badge. It flies to the Academy and joins Ms. Briar's field trip, then checks for free control at the Kitakami bus stop.

02.11-bus-stop-to-mossui starts from the Kitakami bus-stop save. It uses the minimap to get onto the center of the road, faces toward town, and follows the paved road through the bends. It checks that control is available at the Mossui Town entrance before the Community Center encounter.

02.12-mossui-town-intro starts at the town entrance and covers the Carmine and Kieran battles, the Community Center welcome and overnight scenes, and Clavell’s call. This checkpoint is still in testing.

02.13-academy-cyrano starts in Mossui Town after Clavell’s call. It opens the map, switches it from Kitakami to Paldea with R, and flies to the Academy. It then mounts, faces north, and rides straight up the stairs and through the front doors. It presses A through Director Cyrano’s Entrance Hall introduction. A also picks the first answer to his question about the player’s name. It ends in the hall with control back and Cyrano in front of the player. This checkpoint is still in testing.

02.14-blueberry-arrival talks to Cyrano. A picks the default yes to leaving and clears the trip, until control returns on the Blueberry Academy bridge. Cyrano repeats his line about the sunset on his own while the player stands near him, which would block the save menu. The checkpoint closes his line, walks two seconds toward the gate, and closes it again. This checkpoint is still in testing.

02.15-academy-entrance walks from the bridge through the gate into the entrance plaza, where Lacey's welcome starts. The welcome ends in a double battle against Lacey's Plusle and Minun at Lv. 70: the checkpoint fights it, picking each move's target and sending in the next healthy member when one faints, and moves on whether the party wins or loses. It ends when control returns on the battle court. This checkpoint is still in testing.

02.16-terarium walks from the battle court into the ticket gates, takes the first destination (the Terarium) and walks down the tunnel until the Terarium's scene starts. Lacey's tour adds the Terarium's map and the Blueberry Pokédex, and the checkpoint ends when control returns on the Terarium's entrance overlook. It passed three times on Scarlet and once on Violet; it is still in testing.

02.17-back-to-cortondo goes back to the Paldea main story: from the Terarium's overlook it flies to Cortondo West Pokécenter, switching the fly map from Blueberry to Paldea, and lands facing the Pokécenter's counter, where PA's next segment starts. It passed three times on Scarlet and once on Violet; it is still in testing.

02.21 to 02.24 ride from Area One Central south along the road, north by the lake and up the valley to the Open Sky Titan, and battle Bombirdier (its second phase a double battle). 02.25 to 02.28 go on to West Province (Area One) North, ride north to Cassiopeia's call at the Segin Squad's base, beat the grunt at its gate, and play the Star Barrage and the boss. 02.29 rides through the desert to Cascarrafa (North)'s Pokécenter and 02.30 rides up Cascarrafa's two lifts to the Gym, where Kofu runs off. They ride waypoints on `west_province_one` and two more stitched maps, `cascarrafa_south` and `cascarrafa`. 02.21 to 02.29 passed three times on Scarlet and once on Violet; 02.30 passed two of three on Scarlet so far. All are still in testing.

08.01 to 08.08 go from Kofu's Gym to Larry's in Medali, along PA's route: fly to Porto Marinada and heal, ride the road north-east over two bridges to Medali (West)'s Pokécenter, talk to Nemona and the Gym's receptionist, then heal and buy 10 Super Potions at Medali (West)'s Pokécenter (PA's log says East, but its flies land at West). They end by walking into the Treasure Eatery, ordering the secret menu (Grilled Rice Balls, medium serving, extra crispy, lemon) and beating Larry, then Nemona. The ride is three checkpoints, each ending on a bridge's far end or at the Pokécenter: waypoints on the road's centreline on a stitched map of the stretch (porto_marinada_medali), so a wild battle on the way does not throw it off. The map shows no road for about 95 px between the road east of Porto Marinada and the trail to the first bridge, so 08.02 crosses that bit of grass. In Medali the rides follow the streets on the same map to the Gym's and the Treasure Eatery's doors, since PA's timed legs start from another landing; the Medali places are read from the stitched map. A wild battle on the three rides starts with the lead's second move, Flamethrower (the walk's `wild_move`), rather than Torch Song, where the game puts the cursor, so Torch Song's 10 PP are left for the bosses.

09.01 to 09.09 go from Larry's Gym north to Glaseado Mountain, east to Montenevera and on to the Pokécenter by Glaseado Gym. 09.01 walks out of the Gym, flies to Medali (West)'s Pokécenter as 08.06 does, heals and buys 5 Hyper Potions (on five badges the shop's list has grown to 19 rows). 09.02 to 09.04 ride the road north out of Medali, over a creek's ford (the ride swims a few steps) and up to the road's fork below the snow, waypoints on the road's centreline on a stitched map of the stretch (medali_montenevera). 09.05 rides straight legs over the snow and up a ridge to Glaseado Mountain's Pokécenter: a snow wall the map does not show stands under the Pokécenter's plateau, so the ride goes round its east end and comes at the Pokécenter from the north-east, then registers the flypoint and heals. The rides' wild battles start on the lead's second move, Flamethrower, keeping Torch Song's PP for bosses. 09.01 to 09.05 passed on Scarlet. The lakes east of Glaseado Mountain are open water and a waterfall blocks the way along them, so 09.06 to 09.09 ride the way the user drove by hand instead of the fork's markers, straight legs split at the drive's turns. 09.06 flies to Glaseado Mountain's flypoint and rides north-east up an unmarked way north of the lakes to the top above Montenevera. 09.07 rides round the top's east end and down Montenevera's north arm to its Pokécenter, registers the flypoint and heals. 09.08 rides south out of Montenevera over its bridge and down the valley west of the lake, and 09.09 rides up from the valley's bottom toward the Pokécenter by Glaseado Gym, to register its flypoint and heal. Wild battles on the snow are frequent. 09.06 to 09.08 passed once on Scarlet. 09.09 is a draft: past the ridge east of the valley the minimap misreads and the map check scores too low to take, so the ride loses its way short of the Pokécenter.

15.01 to 15.06 cross Glaseado Mountain's north side by ride, glide and climb, from the user's hand drives on console A rather than the fork's markers. 15.01 flies from the Casseroya islet where 17.04 ends to the Pokécenter by Glaseado Gym and heals. 15.02 rides to a lamp post at the plaza's edge, glides down to a trainer on the snow and walks east to a ridge corner, a spot to save at. 15.03 glides from the corner to a high point and on to the foot of Glaseado Mountain Watchtower, registers its flypoint, flies onto it so the climb always starts from the same spot, and climbs the tower. 15.04 glides east from its top to North Province (Area One)'s Pokécenter and registers it. 15.05 climbs to the ruins under the next rock face, and 15.06 climbs that face and glides to North Province (Area Two)'s Pokécenter, registering the flypoint where 18.01 starts. Each glide is one event in its plan; a wild battle met on landing is ended first. All are still in testing, and 15.06 has not run yet.

16.01 to 16.03 beat the Quaking Earth Titan (Great Tusk on Scarlet) in the Asado Desert. 16.01 flies from the Pokécenter by Glaseado Gym to Porto Marinada, rides the road east and round the tip of the cliff under the plateau, then one timed leg south-west over the open sand; it ends with the Titan quest's marker on the minimap, a fixed spot in the ground the Titan rolls round, not the Titan itself. 16.02 rides south-west onto the Titan's track until it runs into the ride, and fights the first phase with Azumarill's Water moves; a wild battle on the way (its menu shows a ball button) is fought and the ride goes on. 16.03 rides at the Titan where it waits under the south-west cliff, fights the second phase beside Arven and clears the talk that gives the ride its glide. Both headings were picked by hand from run frames: no reader finds the Titan in view yet. 16.02 and 16.03 passed once on Scarlet; 16.01 passed in two parts.

17.01 to 17.04 beat the False Dragon Titan (Dondozo and Tatsugiri) on Casseroya Lake. 17.01 flies from Great Tusk's ground to Glaseado Mountain's Pokécenter and rides west down to Casseroya Watchtower No. 3, whose flypoint registers only at the tower's foot. The first drop off the tower's cliff starts Arven's call, whose scene moves the player to the lake's south shore, so 17.02 flies back to the tower and swims one straight leg to the Titan's islet until its marker shows on the minimap. 17.03 walks round a bush to the Tatsugiri at the islet's south tip and fights the first phase; 17.04 rides to the rock shelf by the west island where Arven's scene starts and fights the rest. 99.71 is a probe that never saves: it climbs the tower's ladder and turns the camera for frames of the bay. 17.01 passed twice on Scarlet; 17.02 to 17.04 are drafts.

19.01 to 19.07 finish the main story, after the fork's checkpoints 85 to 90. 19.01 flies to the Academy after all five Star bases and beats Clavell at its door. 19.05 goes round Rika's desk and beats the Elite Four (Rika, Poppy, Larry, Hassel), 19.06 beats Top Champion Geeta, and 19.07 registers the League Pokécenter, flies to the Academy and beats Nemona in the plaza. The Lv100 Azumarill leads every League battle: the rooms have no minimap, so the lead is set once before Rika. All four are still in testing.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `language` | en \| es-ES \| fr \| de \| it \| ja \| ko \| zh-Hans \| zh-Hant | optional | the game's language, by tag: picked on the new game's list, and the text every later checkpoint reads (en or zh-Hant) |
| `look` | 1 to 8 | optional | the look: 1 to 4 along the picker's top row, 5 to 8 the bottom |
| `name` | text | optional | the player's name, typed on the Switch keyboard |
| `game` | scarlet \| violet | optional | the game played (scarlet when not given): 00.00-new-game launches it, and any other checkpoint's first attempt checks it runs |
| `starter` | sprigatito \| fuecoco \| quaxly | optional | the starter used by 01.03-pick-starter and 19.04-league-reception (fuecoco when not given, the fork's default) |
<!-- /generated -->

A key not given keeps 00.00-new-game's plan's arg (English, look 1, "Kosmos").

## Running it

The runner opens the main menu when saving after a checkpoint. With saving disabled, a checkpoint that checks for free control leaves the game in the overworld.

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run sv.autostory --from 00.00-new-game --to 99.99-area-zero-station-2-probe-k --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

Use the full program ID `sv.autostory`. The opening precedes the first save. To repeat it, start again from 00.00-new-game, which closes the game and makes a new one.

Console A holds both Scarlet and Violet. Before the first attempt of any checkpoint but 00.00-new-game, the run presses HOME, reads the running game's title over its tile (in Traditional Chinese, as for the new game), and goes back to the game. If the game is not the run's (`--options game=violet` for Violet, Scarlet when not given), the run stops there and names the game it found, leaving the console in that game. Start the run's game from its save, then run again. A reload within the run restarts the game it checked. Attempts chained from a pass are not checked again.

A checkpoint that passes saves the game where it ends, after its end checks, so the game can be closed between checkpoints and the next one starts from that save. 00.00-new-game is the exception: it ends in the opening movie, before the game can save. `--no-save-after-pass` skips the end save. Replaying a recorded attempt (below) makes no end save, because the attempts recorded so far had none.

For an offline run, give the Switch backend a video file. GamePilot uses its fake controller and records the same checkpoint events and wire log.

```sh
gamepilot run sv.autostory --mode testing --backend switch --replay opening.mkv
```

To check a recorded attempt offline, run the following from the repository root, replacing `RUN/wire.jsonl` with the log from the checkpoint’s run folder.

```sh
(cd src && opam exec -- dune build bin/gamepilot.exe)
src/_build/default/bin/gamepilot.exe replay checkpoint RUN/wire.jsonl \
  src/games/pokemon/sv/programs/autostory/plans/00.01-opening-movie.plan.json
```

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00.00-new-game | A new game from HOME to the opening movie |
| 00.01-opening-movie | Stand up and walk left in the bedroom |
| 01.01-options | Save, then set the options |
| 01.02-map-tutorial | Downstairs to Mom and Clavell, dress up, the Rotom Phone and its map |
| 01.03-pick-starter | To Nemona's house, pick the starter, swap its moves |
| 01.04-nemona-battle | To the beach, battle Nemona |
| 01.05-mom-sandwich | To the gate, Mom's sandwich |
| 01.06-catch-tutorial | Nemona's catch tutorial |
| 01.07-mystery-cry | Reach the cliff and trigger the mysterious cry |
| 01.08-rescue-legendary | Rescue Koraidon/Miraidon and exit Inlet Grotto |
| 01.09-arven-battle | Walk to Poco Path Lighthouse and battle Arven |
| 01.10-lighthouse-nemona | Climb Poco Path Lighthouse and talk to Nemona |
| 01.11-los-platos | Walk to Los Platos and clear Let's Go tutorial |
| 01.12-mesagoza-south | Walk from Los Platos to Mesagoza (South) Pokécenter |
| 01.13-nemona-mesagoza | Battle Nemona at Mesagoza gate and enter Mesagoza |
| 01.14-team-star | Battle Team Star at the academy stairs |
| 01.15-jacq-classroom | Enter the academy and meet Jacq in the classroom |
| 01.16-arven-cafeteria | Leave classroom, visit Cafeteria, and talk to Arven |
| 01.17-staff-room | Talk to Cassiopeia, visit Staff Room, and receive Victory Road |
| 01.18-directors-office | Visit Director's Office and talk to Clavell and the Professor |
| 01.19-dorm | Talk to Nemona, visit dorm, and sleep until Treasure Hunt |
| 01.20-treasure-hunt | Start the Treasure Hunt and mount ride for the first time |
| 02.01-mesagoza-west-gate | Reach the Mesagoza West Gate flypoint |
| 02.02-south-province-area-two | Ride to South Province (Area Two) Pokecenter |
| 02.03-cortondo-east | Ride to Cortondo (East) Pokecenter |
| 02.04-cortondo-gym-reception | Register at Cortondo Gym reception and reach Cortondo (West) Pokecenter |
| 02.05-olive-roll-trainer-1 | Ride to Olive Roll arena and defeat Trainer 1 |
| 02.06-olive-roll-trainer-2 | Re-enter Olive Roll arena and defeat Trainer 2 |
| 02.07-olive-roll | Complete the Cortondo Olive Roll gym test |
| 02.08-cortondo-gym-entry | Heal and enter Cortondo Gym lobby |
| 02.09-cortondo-gym-battle | Defeat Cortondo Gym Leader Katy (Bug Badge) |
| 02.10-teal-mask-unlock | Unlock The Teal Mask and reach the Kitakami bus stop |
| 02.11-bus-stop-to-mossui | Walk from the Kitakami bus stop to Mossui Town |
| 02.12-mossui-town-intro | Battle Carmine and Kieran in Mossui Town |
| 02.13-academy-cyrano | Meet Director Cyrano at the Academy (The Indigo Disk) |
| 02.14-blueberry-arrival | Travel to Blueberry Academy (The Indigo Disk) |
| 02.15-academy-entrance | Blueberry Academy's entrance plaza and welcome |
| 02.16-terarium | Blueberry Academy's Terarium |
| 02.17-back-to-cortondo | Fly back from the Terarium to Cortondo West (Paldea) |
| 02.18-cortondo-west-switchback | Ride from Cortondo West up the road's switchback |
| 02.19-west-bank-road | Ride the river's east bank road to the bridge |
| 02.20-west-province-area-one-central | Ride over the bridge to West Province (Area One) Central |
| 02.21-area-one-south-road | Ride the road south and west from Area One Central |
| 02.22-lake-shore-to-bombirdier | Ride north along the lake to the cliff below the Flying Titan |
| 02.23-valley-to-bombirdier | Ride up the valley west of the ridge toward the Flying Titan |
| 02.24-bombirdier-titan | Battle Bombirdier, the Open Sky Titan |
| 02.25-west-province-area-one-north | Reach West Province (Area One) North |
| 02.26-cassiopeia-call | Ride north to Cassiopeia's call |
| 02.27-segin-gate-grunt | Beat the grunt at the Segin Squad's gate |
| 02.28-segin-star-barrage | The Segin Squad's Star Barrage and boss |
| 02.29-cascarrafa-north | Ride to Cascarrafa (North)'s Pokecenter |
| 02.30-cascarrafa-elevator | Up Cascarrafa's lifts to the Gym, where Kofu runs off |
| 03.01-fly-to-mesagoza | Fly to Mesagoza |
| 03.02-south-province-area-three | South Province (Area Three) Pokecenter |
| 03.03-road-below-klawf | Battle prep, then the road below Klawf |
| 03.04-klawf-platform | Up the canyon to Klawf's platform |
| 03.05-klawf-titan | Klawf, the Stony Cliff Titan |
| 04.01-ride-to-artazon | Ride to Artazon |
| 04.02-artazon-nemona | Walk into Artazon Gym (Nemona's talk) |
| 04.03-sunflora-1-to-5 | Artazon Gym test: Sunflora 1 to 5 |
| 04.04-sunflora-6-to-10 | Artazon Gym test: Sunflora 6 to 10 |
| 04.05-brassius | Beat Brassius, the Artazon Gym Leader |
| 04.06-ride-to-east-province | Ride to East Province (Area One) Pokecenter |
| 05.01-fire-base-clive | Ride to the Schedar Squad's base (Clive and Cassiopeia) |
| 05.02-fire-base-barrage-mela | Fire base: Star Barrage and Mela |
| 05.03-ride-to-area-two | Ride to East Province (Area Two) Pokecenter |
| 05.04-ride-to-levincia | Ride to Levincia (South) Pokecenter |
| 05.05-levincia-gym-arrival | Walk through Levincia into the gym |
| 05.06-levincia-gym-test | Levincia Gym test: hide-and-seek with Clavell |
| 05.07-iono | Beat Iono, the Levincia Gym Leader |
| 05.08-fly-to-levincia-north | Fly to Levincia (North) Pokecenter |
| 05.09-ride-north-of-levincia | Ride north out of Levincia |
| 05.10-heal-at-levincia-north | Heal at Levincia (North) Pokecenter |
| 05.11-ride-to-orthworm-road | Ride to the road below East Province (Area Three) Watchtower |
| 05.12-ride-to-orthworm-pit | Ride to the rim of Orthworm's pit |
| 05.13-orthworm-to-hole3 | Chase Orthworm round its holes to hole 3 |
| 05.14-orthworm-two-rams | Ram Orthworm twice: hole 3 -> 1 -> 2 |
| 05.15-orthworm-phase1 | Orthworm, Titan phase 1 |
| 05.16-orthworm-tunnel | Orthworm phase 2: through the tunnel |
| 05.17-orthworm-chase | Orthworm phase 2: chase it out of the holes |
| 05.18-orthworm-phase2 | Orthworm phase 2: the battle |
| 05.19-ride-to-poison-center | Ride to the Area Three Pokecenter by the Poison base |
| 05.20-poison-base-clive-grunt | Poison base: Clive and the gate grunt |
| 05.21-poison-base-barrage-atticus | Poison base: Star Barrage and Atticus |
| 06.01-heal-after-atticus | Heal at the Area Three Pokecenter after Atticus |
| 06.02-fly-to-cascarrafa-north | Fly to Cascarrafa (North) Pokecenter |
| 07.01-ride-into-asado-desert | Ride from Cascarrafa (North) into the Asado Desert's rocks |
| 07.02-ride-along-the-rocks | Ride west along the rocks to Porto Marinada's road |
| 07.03-ride-to-porto-marinada | Ride up the road to Porto Marinada's Pokecenter |
| 07.04-porto-marinada-auction | Return Kofu's wallet and win the auction at Porto Marinada |
| 07.05-cascarrafa-west-heal-and-mart | Fly to Cascarrafa (West), heal and buy Super Potions |
| 07.06-cascarrafa-gym-nemona | Fly to Cascarrafa (North), ride up to the Gym and take Nemona's warm-up battle |
| 07.07-kofu | Beat Kofu, the Cascarrafa Gym Leader |
| 08.01-porto-marinada-heal | Fly to Porto Marinada Pokecenter and heal |
| 08.02-ride-to-bridge-one | Ride the road from Porto Marinada over the first bridge |
| 08.03-ride-to-bridge-two | Ride the road along the river over the second bridge |
| 08.04-ride-to-medali | Ride the road south-east to Medali (West) Pokecenter |
| 08.05-medali-gym-reception | Ride into Medali Gym and talk to the receptionist |
| 08.06-medali-heal-and-mart | Fly to Medali (West) Pokecenter, heal and buy Super Potions |
| 08.07-walk-to-treasure-eatery | Ride from Medali (West) Pokecenter into the Treasure Eatery |
| 08.08-larry | Order the secret menu and beat Larry, the Medali Gym Leader |
| 09.01-medali-heal-and-mart | Fly to Medali (West) Pokecenter, heal and buy Hyper Potions |
| 09.02-ride-medali-north | Ride the road north out of Medali to its bend |
| 09.03-ride-over-creek | Ride the road north over the creek's ford |
| 09.04-ride-to-road-fork | Ride the road north to its Y fork below the snow |
| 09.05-ride-to-glaseado-mountain | Ride up the snow to Glaseado Mountain Pokecenter and heal |
| 09.06-ride-to-top-above-montenevera | Ride north-east over the snow to the top above Montenevera |
| 09.07-ride-into-montenevera | Ride down into Montenevera and heal at its Pokecenter |
| 09.08-ride-south-from-montenevera | Ride south out of Montenevera to the valley's bottom |
| 09.09-ride-to-glaseado-gym-pokecenter | Ride up to the Pokecenter by Glaseado Gym and heal |
| 10.01-montenevera-gym-reception | Fly to Montenevera and talk to the Gym's receptionist |
| 10.02-montenevera-gym-test | Win Montenevera Gym's test: MC Sledge's three double battles |
| 10.03-ryme | Beat Ryme, the Montenevera Gym Leader |
| 11.01-ride-to-glaseado-gym | Fly to the Pokecenter by Glaseado Gym and ride to the Gym |
| 11.02-glaseado-gym-reception | Beat Nemona in Glaseado Gym and talk to the receptionist |
| 11.03-glaseado-gym-test | Run Glaseado Gym's test: the Snow Slope Run |
| 11.04-grusha | Beat Grusha, the Glaseado Gym Leader |
| 12.01-ride-towards-alfornada | Fly to Area One Central and ride the valley road south |
| 12.02-ride-to-alfornada-cavern | Ride down the valley path to Alfornada Cavern's mouth |
| 12.03-into-alfornada-cavern | Ride into Alfornada Cavern to its u-turn |
| 12.04-out-of-alfornada-cavern | Out of Alfornada Cavern to its Pokecenter and heal |
| 12.05-walk-to-alfornada-gym | Walk to Alfornada Gym |
| 12.06-alfornada-gym-reception | Alfornada Gym reception |
| 12.07-alfornada-gym-test | Alfornada Gym test: ESP training |
| 12.08-tulip | Tulip, Alfornada's Gym Leader |
| 13.01-fly-north-from-alfornada | Fly north from Alfornada to West Province (Area One) North |
| 14.01-ride-to-area-three-center | Ride to the North Province (Area Three) Pokecenter |
| 14.02-ruchbah-base-clive-grunt | Ruchbah base: Clive and the gate grunt |
| 14.03-ruchbah-base-barrage-ortega | Ruchbah base: Star Barrage and Ortega |
| 15.01-fly-to-glaseado-gym-center | Fly to the Pokecenter by Glaseado Gym |
| 15.02-to-glaseado-ridge-corner | From the Glaseado Gym Pokecenter's counter by ride and glide to the ridge corner |
| 15.03-to-glaseado-watchtower-top | From the ridge corner by glides to the top of Glaseado Mountain Watchtower |
| 15.04-glide-to-area-one-center | Glide from the watchtower's top to North Province (Area One)'s Pokecenter |
| 15.05-ride-to-area-one-ruins | Ride to the ruins under the rock face |
| 15.06-climb-glide-to-area-two-center | Climb the rock face and glide to North Province (Area Two)'s Pokecenter |
| 16.01-ride-to-quaking-earth-titan | Fly to Porto Marinada and ride to Great Tusk's ground in the Asado Desert |
| 16.02-quaking-earth-titan | The Quaking Earth Titan (Great Tusk), phase 1 |
| 16.03-quaking-earth-titan-phase2 | The Quaking Earth Titan (Great Tusk), phase 2 |
| 17.01-casseroya-watchtower-three | Fly to Glaseado Mountain Pokecenter and ride to Casseroya Watchtower No. 3, registering its flypoint |
| 17.02-swim-to-false-dragon-titan | Swim from Casseroya Watchtower No. 3 to the water by the False Dragon Titan's islet |
| 17.03-false-dragon-titan | The False Dragon Titan (Dondozo and Tatsugiri), phase 1 |
| 17.04-false-dragon-titan-phase2 | The False Dragon Titan (Dondozo and Tatsugiri), phases 2 and 3 |
| 18.01-caph-base-call-grunt | Caph base: the call and the gate grunt |
| 18.02-caph-base-barrage-eri | Caph base: Star Barrage and Eri |
| 19.01-academy-clavell | Academy: Clavell's battle |
| 19.04-league-reception | League reception: Rika interview |
| 19.05-elite-four | Elite Four: Rika, Poppy, Larry, Hassel |
| 19.06-geeta | Top Champion Geeta |
| 19.07-nemona | Champion Nemona at the Academy |
| 19.08-penny | Penny in the schoolyard |
| 19.09-director-office | Director's office after Penny |
| 19.10-academy-steps | Out of the Academy to its flypoint |
| 19.11-arven | Arven at the lighthouse |
| 20.01-zero-gate | Ride to the Zero Gate |
| 20.02-zero-gate-descent | Down from the Zero Gate into Area Zero |
| 20.03-area-zero-warp-reset | Area Zero: past the river, off the cliff, reset by warp |
| 20.04-area-zero-station-1 | Area Zero: river rocks to Research Station 1 |
| 20.05-area-zero-station-1-lock | Area Zero: Research Station 1, its lock |
| 20.06-area-zero-station-1-to-station-2 | Area Zero: Research Station 1 to Research Station 2 cutscene |
| 20.07-area-zero-station-2-lock | Area Zero: Research Station 2, its lock |
| 20.08-area-zero-station-2-to-station-3 | Area Zero: Research Station 2 to Research Station 3 |
| 20.09-area-zero-station-3-lock | Area Zero: Research Station 3, its lock |
| 20.10-area-zero-station-3-to-cavern | Area Zero: Research Station 3 to Crystal Cavern entrance |
| 20.11-area-zero-cavern-to-station-4 | Area Zero: Crystal Cavern to Research Station 4, its lock |
| 20.12-area-zero-station-4-to-zero-lab | Area Zero: Research Station 4 to Zero Lab, Paradox battles |
| 20.13-area-zero-finale | Area Zero: Zero Lab finale, AI Professor, credits |
| 99.30-area-zero-station-2-sc-a1 | Area Zero probe (Scarlet): door to corner A at the low pitch, Pokémon dodging on, falls fail |
| 99.30-area-zero-station-2-sc-rock-a | Area Zero probe (Scarlet): Station 1's door to the rock with the item beam under the big tree, low pitch, Pokémon dodging on every moving leg |
| 99.31-area-zero-station-2-sc-rock-b | Area Zero probe (Scarlet): Station 1's door to the rock with the item beam, low pitch, legs alone (no Pokémon dodging), to compare each leg's end with the hand drive |
| 99.32-area-zero-station-2-sc-rock-c | Area Zero probe (Scarlet): Station 1's door to the gap right of the big tree, legs taken from the plane file's waypoints, low pitch, no Pokémon dodging |
| 99.33-area-zero-station-2-data-off | Area Zero data run (Scarlet): plan 99.32's route with Pokémon dodging off, to record notices and charges at 10 frames a second |
| 99.40-area-zero-simple-two-legs | Area Zero probe (Scarlet): the user's simple route, door to the rock spot in two legs, Pokémon dodging on, then a look-around |
| 99.41-area-zero-gap-then-rock | Area Zero probe (Scarlet): 99.32's legs to the gap right of the big tree, then 60 degrees left to the rock with the item beam, then a look-around |
| 99.42-area-zero-gap-then-station-2 | Area Zero probe (Scarlet): 99.33's legs to the big-tree gap, then the user's leg 3 straight to Station 2; no dodging, a battle aborts |
| 99.43-area-zero-rock-spot-then-station-2 | Area Zero probe (Scarlet): 99.33 legs to the big-tree gap, on 9 s to the rock spot (item beam on the right), then 25 degrees left and on to Station 2; no dodging, a battle aborts |
| 99.44-area-zero-rock-spot-then-station-2-b | Area Zero probe (Scarlet): as 99.43 with the bend at the rock spot 14 degrees left, not 25 |
| 99.45-area-zero-rock-spot-then-station-2-c | Area Zero probe (Scarlet): as 99.44, with a 15 degree bend right after the path tree so the boulder beyond it stays on the left |
| 99.46-area-zero-rock-spot-aligned | Area Zero probe (Scarlet): 99.33 legs to the gap, 9 s to the rock spot, camera squared on the far arch and waterfall there, then the last leg with one bend right after the path tree |
| 99.47-area-zero-rock-spot-aligned-b | Area Zero probe (Scarlet): as 99.46, with the gap leg and the rock-spot leg one walk, so the player does not stop at the gap |
| 99.48-area-zero-rock-spot-dodge | Area Zero probe (Scarlet): as 99.46, with the gap leg and the rock-spot leg one walk, so the player does not stop at the gap |
| 99.49-area-zero-rock-spot-dodge-follow | Area Zero probe (Scarlet): as 99.48, with each walk split at its camera turns and a followed far landmark on each piece where one holds, so a fled battle turns the camera back to the piece's heading |
| 99.50-area-zero-rock-spot-beam-gate | Area Zero probe (Scarlet): as 99.49, the rock spot checked by the item beam on the right before the arch squares the heading |
| 99.50-area-zero-station-2-pan-door | Area Zero map: panorama at Station 1 door pose |
| 99.51-area-zero-rock-spot-beam-arrive | Area Zero probe (Scarlet): as 99.49, the rock spot checked by the item beam on the right before the arch squares the heading |
| 99.51-area-zero-station-2-pan-slab-end | Area Zero map: panorama at the slab low end |
| 99.52-area-zero-rock-spot-seek-rock | Area Zero probe (Scarlet): as 99.50, then the rock under the tree sought by turning the camera, walked up to and passed on its left, before the beam and arch gates |
| 99.52-area-zero-station-2-pan-rim | Area Zero map: panorama near the rim boulder |
| 99.53-area-zero-rock-spot-seek-trunk | Area Zero probe (Scarlet): as 99.52, but sought on the big tree's trunk with the rock beside it (cut above the player's head), then a short followed walk to the rock's left |
| 99.53-area-zero-station-2-pan-gap | Area Zero map: panorama at the gap right of the big tree |
| 99.54-area-zero-rock-spot-one-walk-seek | Area Zero probe (Scarlet): 99.47's single walk to the rock spot with avoidance on, then the trunk-and-rock search and approach of 99.53 |
| 99.55-area-zero-rock-spot-keyframe | Area Zero probe (Scarlet): 99.54's single walk to the rock spot, stopped by the spot's key frames, then the pose checked against them |
| 99.56-area-zero-rock-spot-keyframe-steer | Area Zero probe (Scarlet): 99.55's walk to the rock spot, its heading kept on the hand drive's waypoint key frames |
| 99.57-area-zero-rock-spot-goal-walk | Area Zero probe (Scarlet): the walk to the rock spot steered to its point on the plane, its place fixed from landmarks after a battle |
| 99.58-area-zero-rock-spot-scaled-goal-walk | Area Zero probe (Scarlet): 99.57's goal walk to the rock spot on the scaled plane (bearings x1.15), its place fixed from landmarks after a battle |
| 99.60-area-zero-station-1-to-2-goal-walk | Area Zero: Research Station 1 to Research Station 2 (goal walk) |
| 99.60-area-zero-station-2-replay-a | Area Zero probe: the Station 2 hand drive replayed in legs from Station 1's door to Station 2's scene |
| 99.61-area-zero-station-2-route-a | Area Zero route probe A: probe K to the ramp below Station 1, then right of the big tree on the lower lawn, a wide sweep on the run, and on |
| 99.62-area-zero-station-2-pins-a | Area Zero probe: at the lone tree, stepped right turn to find the second tree's bearing |
| 99.63-area-zero-station-2-pins-b | Area Zero probe: pitch samples to the lone tree, then small right steps past it |
| 99.63-area-zero-station-2-pins-i | Area Zero probe: level views left of the door pin, then 6 s at 33 degrees left |
| 99.63-area-zero-station-2-pins-p | Area Zero probe: the corrected first leg, bending left to the rim boulder, and on toward the big tree |
| 99.64-area-zero-station-2-pins-c | Area Zero probe: level pitch to the lone tree, then 20 degree right steps to 100 degrees |
| 99.64-area-zero-station-2-pins-j | Area Zero probe: left of the lone tree along the pin line, then a slow right curve |
| 99.64-area-zero-station-2-pins-q | Area Zero probe: the corrected first leg, bending left to the rim boulder, and on toward the big tree |
| 99.65-area-zero-station-2-pins-d | Area Zero probe: level pitch, 80 degrees right past the lone tree and on |
| 99.65-area-zero-station-2-pins-k | Area Zero probe: to the fence end left of the pin line, then a slow right curve |
| 99.65-area-zero-station-2-pins-r | Area Zero probe: the hand drive's route by its inputs, door to the dirt path, timed legs only |
| 99.66-area-zero-station-2-pins-e | Area Zero probe: level pitch, 120 degrees right round the lone tree and on |
| 99.66-area-zero-station-2-pins-l | Area Zero probe: past the lone tree on its right, the second tree followed, then a slow right curve |
| 99.66-area-zero-station-2-pins-s | Area Zero probe: round the upper end of the rock slab, then the hand drive's left bends toward the big tree |
| 99.67-area-zero-station-2-pins-f | Area Zero probe: pin on the second tree, past it, then right |
| 99.67-area-zero-station-2-pins-m | Area Zero probe: the second tree followed, then 20 degrees right for 4 s at a level pitch |
| 99.67-area-zero-station-2-pins-t | Area Zero probe: round the upper end of the rock slab, then the hand drive's left bends toward the big tree |
| 99.68-area-zero-station-2-pins-g | Area Zero probe: the second tree followed on the run, past it, then right |
| 99.68-area-zero-station-2-pins-n | Area Zero probe: left of the second tree, into the gap beside the pale boulders |
| 99.68-area-zero-station-2-pins-u | Area Zero probe: round the low end of the rock slab, then 45 degrees left of the pin line along the rim meadow |
| 99.69-area-zero-station-2-pins-h | Area Zero probe: the second tree followed on the run, past it, then right |
| 99.69-area-zero-station-2-pins-o | Area Zero probe: past the second tree, right to the notch between the dark cliff and the grey slope |
| 99.70-area-zero-station-2-ext-a | Area Zero probe: past the big tree on its right, then left to the second tree and the dirt path by timed legs |
| 99.71-area-zero-station-2-seg-1 | Area Zero probe, segments 1-1: Station 1's door to the rim boulder of the hand drive (120.4 s) |
| 99.71-dondozo-look-around | Probe: look round from the rock by Casseroya Watchtower No. 3 |
| 99.72-area-zero-station-2-ext-b | Area Zero probe: right of the big tree through the gap by the slab, then right again along the cliff wall |
| 99.72-area-zero-station-2-seg-2 | Area Zero probe, segments 1-2: to the gap right of the big tree (drive 151 s) |
| 99.73-area-zero-station-2-ext-c | Area Zero probe: right of the big tree after the slab rock ends, then right again along the cliff wall |
| 99.73-area-zero-station-2-seg-3 | Area Zero probe, segments 1-3: to the wide lawn past the boulder pile (drive 158 s) |
| 99.74-area-zero-station-2-ext-d | Area Zero probe: right of the big tree, then right of the boulder pile with the waterfall off the left edge |
| 99.74-area-zero-station-2-seg-1p | Area Zero probe, segments 1-1 at the lower pitch (pitch row 440 ms) |
| 99.75-area-zero-station-2-ext-e | Area Zero probe: the first leg's yaw held on the far arch and waterfall, then right of the big tree and of the boulder pile |
| 99.75-area-zero-station-2-seg-1q | Area Zero probe, segments 1-1 at the lower pitch (pitch row 580 ms) |
| 99.76-area-zero-station-2-ext-f | Area Zero probe: right of the big tree, then straight over the grass crest left of the boulder pile, ground steering on |
| 99.76-area-zero-station-2-seg-a1 | Area Zero probe, segment 1 only at the lower pitch: door to corner A, the turn row calibrated on the drive's far scene |
| 99.77-area-zero-station-2-ext-g | Area Zero probe, segment 1 only: Station 1's door to the rim boulder of the hand drive |
| 99.78-area-zero-station-2-ext-h | Area Zero probe, segment 1 only: Station 1's door to corner A (13 s of running) |
| 99.78-area-zero-station-2-four-legs | Area Zero probe: the hand drive as four straight legs to Station 2, wild Pokemon avoided |
| 99.79-area-zero-station-2-probe-l | Area Zero probe: probe K's way down the ramp below Station 1, then right to the big tree on the lower lawn and on to its left |
| 99.80-save-here | Probe: save here |
| 99.81-area-zero-station-1-scene-resume | Area Zero: Station 1 scene, resumed after a lost capture feed |
| 99.82-area-zero-station-2-probe | Area Zero: probe toward Station 2 (the lone tree) |
| 99.83-dorm-door-probe | Probe: to the dorm door, its place list open |
| 99.84-area-zero-station-2-probe-a | Area Zero probe: to the lone tree, then a look around to the left |
| 99.85-area-zero-wander-avoiding | Area Zero wander test, avoidance on: a square of 4 s sides by the lone tree, twice round |
| 99.86-area-zero-wander-plain | Area Zero wander test, avoidance off: the same square by the lone tree, twice round |
| 99.87-area-zero-station-2-probe-b | Area Zero probe: past the lone tree to the left, then a look around |
| 99.88-area-zero-station-2-probe-c | Area Zero probe: to the boulder at the rim left of the lone tree, then a look around and down |
| 99.89-area-zero-station-2-probe-d | Area Zero probe: to the boulder at the rim left of the lone tree, then a look around and down |
| 99.89-area-zero-station-2-probe-h | Area Zero probe: along the rim past the boulder on its right, two 20 degree curves to the left, then a running circle |
| 99.89-area-zero-station-2-probe-h-avoiding | Area Zero probe: along the rim past the boulder on its right, two 20 degree curves to the left, then a running circle (Pokémon dodging on after the tree) |
| 99.90-area-zero-station-2-probe-e | Area Zero probe: past the rim rocks without a standing step, then two running circles to look around |
| 99.91-area-zero-station-2-probe-f | Area Zero probe: past the rim boulder on its right, 30 degrees left behind it, then a running circle |
| 99.92-area-zero-station1-probe | Probe: Area Zero to Station 1 |
| 99.93-area-zero-stretch1-probe | Probe: Area Zero stretch 1 |
| 99.93-fly-ruchbah-to-glaseado-center | Detour: fly from Ruchbah base to the Glaseado Gym Pokecenter |
| 99.94-area-three-mart | Buy Super Potions and Antidotes at the Area Three Pokecenter |
| 99.94-area-zero-station-2-probe-g | Area Zero probe: to the rim two seconds right of the Girafarig herd, then left along the rim, and a running circle |
| 99.95-area-zero-station-1-pad-probe | Area Zero probe: Research Station 1's floor pad, A on it at three spots |
| 99.95-fly-to-artazon | Fly from Levincia to Artazon and heal |
| 99.96-area-zero-station-1-pad-probe-b | Area Zero probe: Research Station 1's floor pad, A at its centre and lower half facing up |
| 99.96-artazon-gym-again | Walk from Artazon (West) Pokecenter into the gym |
| 99.97-area-zero-station-2-probe-i | Area Zero probe: past the rim rock and down the slope beyond it, steering round Pokémon, two look-arounds on the run |
| 99.97-artazon-to-levincia | Fly back from Artazon Gym to Levincia and heal |
| 99.98-area-zero-station-2-probe-j | Area Zero probe: the fork's line, past the boulder pair on its right, then 20 degrees left, two look-arounds on the run |
| 99.99-area-zero-station-2-probe-k | Area Zero probe: probe J's line past the boulders, then the long left turn onto the slope below Station 1's terrace, glances on the run |

<!-- plans: e3b64d8a3c59 -->
<!-- /generated -->

## When it stops

01.01-options stops when the main menu, the Options cursor's row, a row's value or the save prompts are not read in time. It stops, for instance, when a row's value is still not read after three presses of Right. It never confirms Options with a row it could not read.

01.02-map-tutorial stops when a walk finds no dialog box within 60 s, when outside neither a dialog, the Rotom Phone's card nor the overworld shows for 60 s, or when the map's fixed view or the overworld after closing the phone does not come.

If the stick prompt fails to appear within four minutes, the checkpoint stops pressing A. If the prompt remains after the stand-up input, the checkpoint stops before walking left. The final left walk is timed. Its position still needs visual confirmation. The opening has passed synthetic video tests on GamePilot’s fake controller. Console qualification is pending.

## How it works

01.01-options follows PA checkpoint 001 in `PokemonSV_AutoStory_Segment_01.cpp`. The fork reads each Options row by text recognition. GamePilot instead matches the highlighted row's name and value against picture templates of their dark text, cut from console A in English and in Traditional Chinese. A new save asks two more questions after skip cutscenes is turned on: a warning, then "Are you sure you want to skip cutscenes?". The checkpoint answers Yes, as the fork does.

01.02-map-tutorial follows PA checkpoint 002: the same timed stick tilts, and talks advanced with A at each dialog's arrow. Its readers are new: a person's grey dialog box and its navy arrow, the overworld by the yellow ball under the minimap, the white A button that closes the Rotom Phone's card, and the map app's exit button, "Rotate Map" hint and cream tutorial pages. The fork tells the map's fixed view by a small arrow; GamePilot instead checks that the "Rotate Map" hint is gone. It waits 2 s on each map reading, because the map's opening animation looks like the fixed view before the tutorial comes up. The map is fixed with the right stick's click, which needed wire protocol v1.25.

The opening follows PA checkpoint 000 in `PokemonSV_AutoStory_Segment_00.cpp`. The reader matches the fork’s white stick glyph in the bedroom prompt box for 250 ms. GamePilot also watches for the glyph to disappear before sending the left walk.
