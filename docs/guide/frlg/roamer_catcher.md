# Roamer Catcher

Trains the catcher of [Roaming RNG](roaming_rng.md)'s catch: a level 100 Haunter that knows Mean
Look, Hypnosis and Night Shade. Run it once, before or after the hunt; the catch needs this Haunter
in the party and stops at its pre-flight without it.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Start anywhere outdoors where Fly works. The save needs a Haunter in any PC box (holding anything)
that knows Hypnosis and Night Shade, Rare Candies for every level it has to go to 100, a free party
slot and a party member that knows Fly.

<!-- generated:needs -->
- 2 free party slots (joining: gastly in 00-gastly-to-haunter, haunter in 01-haunter-lv100)
- a free party slot
- a member knows fly (fly)
- the thunder badge (fly)
- rare-candy at least x4 (candy_level)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` with the commands
below.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.roamer_catcher --from 00-gastly-to-haunter --to 01-haunter-lv100 --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.roamer_catcher --from 00-gastly-to-haunter --to 01-haunter-lv100 --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.roamer_catcher --from 00-gastly-to-haunter --to 01-haunter-lv100
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00-gastly-to-haunter | From anywhere outdoors: Rare Candies and a Gastly out of Lavender's PC, candied to a Haunter Lv 100 with Mean Look, Hypnosis and Night Shade |
| 01-haunter-lv100 | From anywhere outdoors: Fly to Viridian City, Haunter out of the Center's PC and to Lv 100 with Rare Candies, Mean Look learned, out of the Center |

<!-- plans: 72b9fd9d3064 -->
<!-- /generated -->

1. **To the PC:** the run flies to Viridian City and walks to the Pokémon Center's PC.
2. **Haunter withdrawn:** from any box; a Haunter already in the party is used as it is.
3. **Read first:** the party summaries and the Rare Candy count are read before the first candy.
4. **Rare Candies to level 100:** at level 64 it learns Mean Look over one of its other moves,
   never Hypnosis or Night Shade; every other move offered is declined.
5. **Out of the Center:** the run saves on Viridian City's street, outdoors, where the catch can
   start.

## When it stops

- **Catcher not ready:** Haunter is missing Hypnosis or Night Shade, or the bag holds too few Rare
  Candies for the levels to go; it fails before any candy is used.
- **No Haunter:** no Haunter in the PC and none in the party.

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 00-gastly-to-haunter | a free party slot; a member knows fly (fly); the thunder badge (fly); rare-candy at least x3 (candy_level); at the start, anywhere outdoors where Fly works |
| 01-haunter-lv100 | a free party slot; party includes haunter; a member knows fly (fly); the thunder badge (fly); rare-candy at least x1 (candy_level); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## Known limits

- The pre-flight checks for one Rare Candy, not the full count: the run counts them itself before
  the first.

## How it works

GamePilot's own: the fork has no roamer catch. The PC withdraw and `candy_level` are the ones
[Catcher Prep](catcher_prep.md) and [Team Training](team_training.md) use; `candy_level` counts the
bag's Rare Candies before the first, and takes the first rule for an offered move that names a move
Haunter knows (Mean Look over Lick, Spite, Curse and so on), keeping Hypnosis and Night Shade.

A level 100 Haunter outspeeds the level 50 roamer, so Mean Look lands before the roamer flees on its
first turn; Night Shade then does a fixed 100 damage.
