# AutoStory

Plays Pokémon Sword and Shield from the first controllable frame in Postwick Home through the early story, catching the Galarian Slowpoke in Wedgehurst Station, boarding the train to **Crown Tundra Station**, clearing Peony's Slippery Slope intro battle, and entering the **Max Lair** (Dynamax Adventure cave).

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Start a new English save of Pokémon Sword or Shield (with the Expansion Pass / Crown Pass active on the console), pick your language, look, and name, and clear Chairman Rose's opening cutscene until you have free movement in the Postwick living room.
- Keep the console at 1080p (`native` viewport).
- `01.01-options-and-save` sets Text Speed to Fast, Battle Effects to Off, Battle Style to Set, Send to Boxes to Automatic, Give Nicknames to Don't Give, Autosave to Off, and Skip Movies to On, then saves manually.

<!-- needs: SwSh's plans state no needs -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run swsh.autostory --from 01.01-options-and-save --to 01.23-enter-max-lair --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01.01-options-and-save | Set story options and make the first manual save |
| 01.02-grab-bag-and-leave | Grab the bag, leave Postwick Home, and save outside |
| 01.03-hops-house | Visit Hop's house and exit back to Postwick |
| 01.04-to-wedgehurst-station | Walk Route 1 to Wedgehurst Station and return to Hop's yard |
| 01.05-starter-and-hop | Choose Sobble, win the first Hop battle, and save |
| 01.06-enter-weald | Meet Hop at the broken gate and enter Slumbering Weald |
| 01.07-slumbering-weald | Clear Slumbering Weald and the Zamazenta encounter |
| 01.08-zamazenta | Play the scripted Zamazenta encounter and return to Postwick |
| 01.09-mom-and-route1-tutorial | Trigger and clear Leon's Route 1 catch tutorial, then save |
| 01.10-route1-to-lab | Clear Wedgehurst Lab Pokedex scene and save |
| 01.11-lab-to-pokecenter | Visit Wedgehurst Pokemon Center and save outside |
| 01.12-route2-entry | Receive 20 Poke Balls from Leon on Route 2 and save |
| 01.13-route2-to-magnolia | Clear Professor Magnolia's indoor scene and save |
| 01.14-magnolia-hop-dynamax | Finish Dynamax Band cutscene and save |
| 01.15-train-to-wild-area | Arrive at Wild Area Station and save |
| 01.16-meetup-spot-box-link | Exit Wild Area Station to the Meetup Spot, get the Box Link from Sonia, and save |
| 01.17-return-to-wedgehurst | Trigger and clear Avery's arrival cutscene in Wedgehurst Station |
| 01.18-catch-slowpoke | Catch the Galarian Slowpoke in Wedgehurst Station |
| 01.19-crown-tundra-station | Board train to Crown Tundra Station |
| 01.20-exit-crown-tundra-station | Exit Crown Tundra Station into Slippery Slope |
| 01.21-peony-battle | Clear Peony intro cutscene and battle in Slippery Slope |
| 01.22-max-lair-approach | Walk down Slippery Slope to the Max Lair entrance |
| 01.23-enter-max-lair | Enter the Max Lair and clear the Dynamax Adventure intro |

<!-- plans: 0126434663cc -->
<!-- /generated -->

## When it stops

The final checkpoint (`01.23-enter-max-lair`) walks through the Max Lair cave archway from Slippery Slope, clears Peony and the Scientist's interior intro cutscene, and saves inside the Max Lair right in front of the Dynamax Adventure Scientist.

<!-- preflight: SwSh's plans state no pre-flight -->

## Known limits

- English UI at 1080p (`native` viewport); tested on Pokémon Shield (Avery's Wedgehurst Station scene and Zamazenta in Slumbering Weald).
- Uses screen-observed endpoints (`dialog`, `fade_black`, `fade_white`, `battle_menu`, `station_menu`) and deterministic anchors (post-cutscene, doorway iris-wipe, station arrival) rather than an in-game minimap or grid reader.
- `--mode testing` only; each checkpoint saves at its end on pass unless `--no-save-after-pass` is passed.
