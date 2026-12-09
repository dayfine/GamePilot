# AutoStory

Plays Pokémon Sword and Shield's story from a new game, checkpoint by checkpoint.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- `00.00-new-game` starts on the Switch HOME menu with no Sword or Shield save (delete any existing save first), with Pokémon Shield on tile 1. It launches the game, picks language, look, and trainer name, confirms Yes, clears Chairman Rose's opening cutscene, and saves in the Postwick Home living room.
- To start at `01.01-options-and-save` instead, begin in the Postwick Home living room with free movement on a new English save (with the Expansion Pass / Crown Pass active on the console).
- Keep the console at 1080p (`native` viewport).
- `01.01-options-and-save` sets Text Speed to Fast, Battle Effects to Off, Battle Style to Set, Send to Boxes to Automatic, Give Nicknames to Don't Give, Autosave to Off, and Skip Movies to On, then saves manually.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `language` | en \| es \| fr \| de \| it \| ja-hira \| ja \| ko \| zh-hans \| zh-hant | optional | the game's language, by tag, picked on 00.00-new-game's language grid |
| `look` | 1 to 8 | optional | the look: 1 to 4 along the picker's top row, 5 to 8 the bottom |
| `name` | text | optional | the player's name, typed on the Switch keyboard |
<!-- /generated -->

A key not given keeps `00.00-new-game`'s plan arg (English, look 1, `"Shield"`).

<!-- needs: SwSh's plans state no needs -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run swsh.autostory --from 00.00-new-game --to 08.04-ballonlea-opal --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00.00-new-game | Start a new game from HOME through Chairman Rose's intro |
| 01.01-options-and-save | Set story options and make the first manual save |
| 01.02-grab-bag-and-leave | Grab the bag, leave Postwick Home, and save outside |
| 01.03-hops-house | Visit Hop's house and exit back to Postwick |
| 01.04-to-wedgehurst-station | Walk Route 1 to Wedgehurst Station and return to Hop's yard |
| 01.05-starter-and-hop | Choose Sobble, win the first Hop battle, and save |
| 01.06-enter-weald | Meet Hop at the broken gate and enter Slumbering Weald |
| 01.07-slumbering-weald | Clear Slumbering Weald and the Zamazenta encounter |
| 01.08-mom-goodbye | Visit Mom inside Postwick Home for her goodbye cutscene |
| 01.09-route1-catch-tutorial | Leave Postwick Home and clear Leon's Route 1 catch tutorial |
| 01.10-route1-to-lab | Walk Route 1 to Wedgehurst Lab and receive Pokedex |
| 01.11-lab-to-pokecenter | Visit Wedgehurst Pokemon Center and save outside |
| 01.12-route2-entry | Walk from Wedgehurst Pokemon Center to the Route 2 entrance cutscene |
| 01.13-leon-pokeballs | Walk onto Route 2 and get Leon's 20 Poke Balls |
| 01.14-route2-to-magnolia | Walk Route 2 to Professor Magnolia's house and save |
| 01.15-magnolia-hop-dynamax | Exit Magnolia's house, beat Hop, get the Dynamax Band, and save |
| 01.16-train-to-wild-area | Return to Wedgehurst Station, ride the train to Wild Area Station, and save |
| 01.17-meetup-spot-box-link | Exit Wild Area Station to the Meetup Spot, get the Box Link from Sonia, and save |
| 01.18-return-to-wedgehurst | Return to Wedgehurst Station and clear Avery's Slowpoke cutscene |
| 01.19-catch-slowpoke | Catch the Galarian Slowpoke in Wedgehurst Station |
| 01.20-crown-tundra-station | Board train to Crown Tundra Station |
| 01.21-exit-crown-tundra-station | Exit Crown Tundra Station into Slippery Slope |
| 01.22-peony-battle | Clear Peony intro cutscene and battle in Slippery Slope |
| 01.23-max-lair-approach | Walk down Slippery Slope to the Max Lair entrance |
| 01.24-enter-max-lair | Enter the Max Lair and clear the Dynamax Adventure intro |
| 01.25-max-lair-explanation | Hear the Dynamax Adventure explanation and let Peony leave |
| 02.01-max-lair-to-crown-tundra-station | Walk from the Max Lair to Crown Tundra Station |
| 02.02-train-to-wild-area-station | Take the train from Crown Tundra Station to the Wild Area Station |
| 03.01-deposit-team | Put the level 65 team in Box 1 inside the Wild Area Station |
| 03.02-pick-up-fence-note | Box Sobble and walk to the note by the Meetup Spot fence |
| 03.03-lose-to-onix | Lose to the Onix, take the escort and climb into Motostoke |
| 03.04-withdraw-team | Take the level 65 team back out of Box 1 in Motostoke |
| 03.05-motostoke-sonia | Sonia at Motostoke's Pokémon Center, then Leon at the lift |
| 03.06-gym-challenge-sign-up | Sign up for the Gym Challenge at Motostoke Stadium |
| 03.07-walk-to-inn | Walk west along the stadium's tier into the Budew Drop Inn |
| 03.08-budew-drop-inn | Clear Team Yell from the Budew Drop Inn's desk and check in |
| 03.09-opening-ceremony | Escorted to Motostoke Stadium for the opening ceremony |
| 03.10-hop-at-route-3 | The Flying Taxi to Motostoke's west Pokémon Center, then Hop's battle |
| 04.01-route-3-sonia | Route 3 to Sonia |
| 04.02-route-3-to-mine | Route 3 north to the Galar Mine |
| 04.03-galar-mine-bede | Galar Mine to Bede |
| 04.04-route-4-to-turffield | Route 4 to Turffield |
| 04.05-turffield-geoglyph | Turffield's geoglyph, Sonia and Hop, into the stadium |
| 04.06-turffield-gym-entry | Register for Turffield's Gym mission and enter its field |
| 04.07-turffield-pen-1 | Herd the first pen's Wooloo onto the mat |
| 04.08-turffield-pen-2 | Herd the second pen's Wooloo onto the mat |
| 04.09-turffield-pen-3 | Beat Gym Trainer Leah, then herd the third pen's Wooloo up its east side onto the mat |
| 04.10-turffield-mission-end | Climb out of Turffield's Gym mission into the tunnel before Milo's pitch |
| 04.11-turffield-milo | Beat Gym Leader Milo for the Grass Badge |
| 05.01-route-5-interview | Leave Turffield for Route 5 and battle the interviewer |
| 05.02-route-5-rotom-bike | Chase Team Yell off the Rotom Bike on Route 5 |
| 05.03-route-5-hop | Battle Hop on Route 5's long bridge |
| 05.04-hulbury-oleana | Route 5 into Hulbury and Oleana's greeting |
| 05.05-hulbury-lighthouse-nessa | Find Nessa by Hulbury's lighthouse |
| 05.06-hulbury-gym-entry | Register for Hulbury's Gym mission and enter it |
| 05.07-hulbury-gym-julia | Beat Julia on the Hulbury Gym mission's first platform |
| 05.08-hulbury-gym-first-switches | Press the Hulbury Gym mission's first switches |
| 05.09-hulbury-gym-heather | Beat Heather on the Hulbury Gym mission's second platform |
| 05.10-hulbury-gym-second-switches | Press the Hulbury Gym mission's second switches |
| 05.11-hulbury-gym-lynn | Beat Lynn on the Hulbury Gym mission's third platform |
| 05.12-hulbury-gym-third-switches | Press the Hulbury Gym mission's third switches |
| 05.13-hulbury-mission-end | Leave the Hulbury Gym mission for the tunnel before Nessa's pitch |
| 05.14-hulbury-nessa | Beat Gym Leader Nessa for the Water Badge |
| 05.15-hulbury-stadium-exit | Leave Hulbury Stadium and get Rose's League Card from Oleana |
| 05.16-hulbury-captains-table | Dinner with Chairman Rose at Hulbury's seafood restaurant |
| 06.01-galar-mine-2-entrance | From the Captain's Table to Galar Mine No. 2 |
| 06.02-galar-mine-2-bede | Galar Mine No. 2: Bede's battle |
| 06.03-galar-mine-2-francis | Galar Mine No. 2: Worker Francis |
| 06.04-galar-mine-2-team-yell | Galar Mine No. 2: Team Yell and Hop's double battle |
| 06.05-galar-mine-2-vincent | Galar Mine No. 2: Rail Staff Vincent |
| 06.06-galar-mine-2-kabu | Galar Mine No. 2: Kabu, out to the Motostoke Outskirts |
| 06.07-motostoke-lift | Motostoke Outskirts: Flying Taxi to Motostoke, a heal, up the lift |
| 06.08-budew-drop-inn-marnie | Budew Drop Inn: Marnie's battle, the night, Kabu's League Card |
| 06.09-motostoke-stadium-hop | Motostoke Stadium: Hop at the door |
| 06.10-motostoke-gym-reception | Motostoke Stadium: register for Kabu's gym mission |
| 06.11-motostoke-gym-mission | Motostoke Stadium: catch the east patch's Sizzlipede in Kabu's gym mission |
| 06.12-motostoke-gym-mission-west | Motostoke Stadium: catch the west patch's Vulpix in Kabu's gym mission |
| 06.13-motostoke-gym-mission-north | Motostoke Stadium: catch the north patch's Litwick and clear Kabu's gym mission |
| 06.14-motostoke-kabu | Beat Gym Leader Kabu for the Fire Badge |
| 06.15-motostoke-stairs-bede | Out of Motostoke Stadium: Hop and Bede at the foot of Motostoke's stairs |
| 07.01-motostoke-riverbank-bridge | Wild Area: east along Motostoke's wall and across the canal bridge into Motostoke Riverbank |
| 07.02-riverbank-to-bridge-field | Wild Area: north up Motostoke Riverbank under the road into Bridge Field |
| 07.03-bridge-field-to-plateau-wall | Wild Area: Bridge Field from the giant tree up to the plateau's brick walls |
| 07.04-plateau-to-stony-wilderness | Wild Area: from Bridge Field's plateau between the bridge pillars into Stony Wilderness |
| 07.05-stony-wilderness-big-rock | Wild Area: Stony Wilderness from the bridge pillars to the wide low rock |
| 07.06-stony-wilderness-to-dusty-bowl | Wild Area: from Stony Wilderness's wide low rock into Dusty Bowl |
| 07.07-dusty-bowl-north-rock | Wild Area: across Dusty Bowl and up its slope to a big rock |
| 07.08-dusty-bowl-to-den-2 | Wild Area: by Rotom Bike from Dusty Bowl's big rock past den 1 to the rock in front of den 2 |
| 07.09-hammerlocke-gate | Wild Area: by Rotom Bike from Dusty Bowl's den 2 to the grass short of Hammerlocke's gate |
| 07.10-stow-on-side-center-out | Stow-on-Side: out of the Pokémon Center onto the street |
| 07.11-stow-on-side-hop | Stow-on-Side: through the market to the stadium stairs and Hop's battle |
| 07.12-stow-on-side-gym-entry | Stow-on-Side Stadium: up the stairs, in and registered for the Gym mission |
| 07.13-stow-on-side-gym-cup-1 | Stow-on-Side Gym mission: the first teacup course and its trainer |
| 07.14-stow-on-side-gym-cup-2 | Stow-on-Side Gym mission: the second teacup course and its trainer |
| 07.15-stow-on-side-gym-cup-3 | Stow-on-Side Gym mission: the third teacup course and its trainer |
| 07.16-stow-on-side-gym-goal | Climb to the Stow-on-Side Gym mission's goal |
| 07.17-stow-on-side-allister | Beat Gym Leader Allister for the Ghost Badge |
| 07.18-stow-on-side-mural | Climb to Stow-on-Side's mural and beat Bede |
| 07.19-stow-on-side-to-glimwood | Leave Stow-on-Side for Glimwood Tangle |
| 08.01-glimwood-to-ballonlea | Through Glimwood Tangle to Ballonlea |
| 08.02-ballonlea-gym-entry | Ballonlea's stadium and the gym's registration |
| 08.03-ballonlea-gym-mission | Opal's auditions |
| 08.04-ballonlea-opal | Opal's gym battle |

<!-- plans: 5cd2771d0e5e -->
<!-- /generated -->

## When it stops

Stops in Ballonlea Stadium's lobby after Opal's battle, with the Grass, Water, Fire, Ghost and Fairy Badges, TM87 Draining Kiss, and the level 65 team in the party. On the way the level 65 team waits in Box 1 while 03.02 and 03.03 lose to the Onix on purpose, the quickest way to Motostoke, and 03.04 takes it back out.

Between `01.25-max-lair-explanation` and `02.01-max-lair-to-crown-tundra-station` the game is
played by hand. Run a few Dynamax Adventures and catch a few level 65 Pokémon: they are the team the
rest of the story uses. Then walk out of the Max Lair and save on Slippery Slope just outside it, with
the camera behind you and facing away from the cave. Walking out and stopping as the area loads puts
you there. 02.01 starts from that save.

`02.01` aims the camera at the station's lit clock before its last leg, so the station must be in
view at that point: it fails with `landmark_not_seen` if fog or a wild Pokémon hides the clock.

`03.01` expects the party as the Max Lair left it (Starmie, Slowpoke, Magneton, Sobble, Combusken)
and Box 1's first three columns empty; its plan names the party rows it boxes.

<!-- preflight: SwSh's plans state no pre-flight -->

## Known limits

- English UI at 1080p (`native` viewport); tested on Pokémon Shield (Avery's Wedgehurst Station scene and Zamazenta in Slumbering Weald).
- Uses screen-observed endpoints (`dialog`, `fade_black`, `fade_white`, `battle_menu`, `station_menu`, and `area`, the area-name banner on entering a new area) and deterministic anchors (post-cutscene, doorway iris-wipe, station arrival) rather than an in-game minimap or grid reader. Free-camera walks turn the camera by the angle the plan gives, as a timed right-stick hold (`turn_camera`); where a leg is too narrow for that, the camera is aimed at a far landmark first (`align_camera`, on a template the plan gives, matched by colour difference or, where haze washes the colours out, by grey correlation: `"match": "ncc"` with a `min_score`, and with `"scales": [0.85, 1.0, 1.15]` for a landmark seen nearer or farther from run to run; the best-scoring scale counts by its centre, so `target_x` stays the left edge at scale 1.0).
- Supports `--mode testing` (once per checkpoint) and `--mode verification` (3 trials by default, reloading the in-game save from HOME between trials); each checkpoint saves at its end on the final passing trial unless `--no-save-after-pass` is passed.
