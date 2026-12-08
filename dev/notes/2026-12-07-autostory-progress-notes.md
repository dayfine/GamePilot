# SV AutoStory progress notes, 2026-12-07

Where the Scarlet and Violet runs stand at the end of the day, what was learned about the
Artazon Sunflora test, and what is next. The checkpoint and leg changes named here live in a
local test build and are not merged yet; the PRs for them are listed under "Next steps".

## Where the two games are

| Game | Language | Saved at | Badges |
|---|---|---|---|
| Scarlet | zh-Hant | the start of 05.10-ride-to-orthworm once its 05.08 and 05.09 reruns save (until then, outside Levincia Gym after Iono) | Brassius (grass), Iono (electric) |
| Violet | en | the start of 05.10-ride-to-orthworm (the end of 05.09) | Iono, Brassius |

Neither game has reached Orthworm. Autosave is off on Violet; Scarlet's Options are not
checked yet.

## Checkpoint parity (from the run records, 04.01 on)

Both games went through the same story stops, in a different order: Scarlet did the grass gym
before Iono, Violet did Iono first.

| Story stop | Scarlet | Violet |
|---|---|---|
| 04.01 ride to Artazon, 04.02 Nemona at Artazon | saved | saved |
| 04.06 ride east, 05.01-05.02 fire base (Clive, Mela) | saved | saved |
| 05.03 ride to area two, 05.04 ride to Levincia, 05.05 gym arrival | saved | saved |
| Levincia gym test and Iono (05.06-05.07, earlier numbered 05.12-05.13) | saved | saved |
| back to Artazon Gym | the old 05.06/05.07 plans | probe plans 99.95/99.96 |
| 04.03-04.05 Sunflora 1-10, Brassius | saved | saved (04.03 and 04.04 in parts) |
| 99.97 Artazon to Levincia | saved | saved |
| 05.08 fly to Levincia (North) Pokecenter | passed twice, not saved; rerun with a save | a probe fly from Levincia (South) Pokecenter, where 99.97 ends |
| 05.09 ride north of Levincia | passed once, not saved; rerun with a save | saved |

Violet reached some spots through probe plans rather than numbered checkpoints, so a replay
from a new game would not follow the same files. Before 04.01 the records cannot tell the two
games apart: Violet's early runs carry no game option.

## The Sunflora test on Violet

The fork's route through the test is blind timed legs anchored on walls and corners. Every
Violet miss was a leg that ended short of its wall or corner, so all later legs started from
the wrong place. The Sunflora stand still (an 8 s watch without input showed no movement) and
are in the same places in both games.

- Sunflora 1: the wall push is now 8 s (was 4 s; from some starts the wall is about 8 s away).
  The diagonal after it ends in a real corner: pushing on does not move the player. From
  that corner, the leg to Sunflora 1 is 5.2 s (was 2.4 s), measured by hand.
- Sunflora 4: leg 4 is now 3.2 s (was 1.6 s), so it always reaches the hedge wall under the
  playground roof; the diagonal then slides into the corner by the purple bush, where
  Sunflora 4 stands, as on Scarlet.
- Sunflora 5: after the A mash, a 250 ms step on foot to the right and another mash. The same
  step as a ride leg carried the player into the pond.
- 04.04 (Sunflora 6-10) passed on Violet unchanged; Sunflora 8 registered only during the
  leg to 9, so it may be marginal.

Scarlet's passes used the old leg times; the new ones need a Scarlet run when it is next at
Artazon.

## 05.10, the ride to Orthworm

- Scarlet's first run hit the 420 s event limit at waypoint 52 of 69 while still moving: five
  wild battles took the time. The ride's limit is now 900 s.
- A Violet test run (no save) reached waypoint 68 of 69 and pressed against a wall there:
  the last waypoints cross a ledge the map cannot show.
- The wild-battle fight presses the first move even at 0 PP (Skeledirge's Flamethrower was at
  0/15 on both games). The game refuses it, nothing happens for 90 s, and then the walk flees.

## Next steps

1. Align first: Scarlet's 05.08 and 05.09 with saves, so both games start 05.10 from the same
   spot.
2. Fix 05.10: re-plan its last waypoints around the ledge, heal at a Pokecenter before it, and
   ride with dash (`"by": "dash"`; Klawf's Titan unlocked it). Then pass it three times on one
   game and once on the other.
3. Orthworm: the chase and battle from the fork's checkpoint 55, then its second phase.
4. PRs from the test build: the 04.03 leg changes, the 05.08-05.10 plans, the
   levincia_north_pokecenter fly place and the east_province_three map. Delete the probe plans
   (99.77-99.89, 99.95, 99.96) first.
5. Follow-ups:
   - Wild battles: choose a move with PP left, or flee at once when there is none.
   - The save step fails when the main menu cursor is not on its default row; it should find
     Save wherever the cursor is.
   - The door check takes a wild battle's missing minimap for a door; it should tell the two
     apart and flee the battle.
   - A Sunflora count reader (the Pokedex digit reader with dark-on-light ink), so a missed
     Sunflora can step and retry as the fork does.
   - An obstacle check: find a blob in front of the player that looks unlike the ground
     around it, and steer around it, to cut the wild battles that slow rides.

## Lessons

- A leg meant to end at a wall or corner should be long enough to always get there: extra
  time against a wall costs nothing, and a short leg breaks every leg after it.
- Before calling something on screen "moving", stand still and watch it; camera motion looks
  like movement.
- Read the fork's comments ("realign to wall", "align to corner 4.1") before probing for
  anchors: the fork already names them.
- Keep the two games on the same stop: a checkpoint run on the leading game only tests a
  route, it does not move the pair forward.
