# Gift RNG

Claims a shiny gift Pokémon by timing the game's random numbers: a Celadon Game Corner prize
(Abra, Clefairy, Dratini, Porygon; Scyther on FireRed, Pinsir on LeafGreen), Hitmonchan or
Hitmonlee at the Saffron Dojo, a fossil revived at the Cinnabar Lab (Omanyte, Kabuto, Aerodactyl), Lapras, Eevee, or your starter
(Bulbasaur, Squirtle, Charmander) in Professor Oak's lab.

`--options target=<species>` picks which; the options table below lists every gift. Without it,
the plan's species is claimed: Hitmonchan. On LeafGreen, add `--options game=leafgreen`.

On each attempt, it resets the game, presses A on the title screen to land on a known initial
seed, loads the save, goes through the gift's dialog and times its last A, the one the game makes
the Pokémon on: YES on the prize clerk's "So, you want ...?", YES on "You want the
piston-punching HITMONCHAN?" at the Dojo ball, or the A that closes "Your fossil is back to
life!" at the Cinnabar Lab scientist.

It declines the nickname and checks the Summary's shiny star; a gift that is not shiny is never saved: the next attempt resets past it. A shiny one is
saved by the runner once the checkpoint passes.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Save with at least one free party slot and your game options set to **Mono** sound and **Help**
button mode, standing where the gift needs you. A gift needs no Poké Balls.

- **A Game Corner prize** (Celadon Game Corner prize room, the clerk on the right who trades
  Pokémon): facing the clerk with enough coins in the Coin Case for the prize. Each game's
  list, top to bottom:

  | FireRed prize | Coins | LeafGreen prize | Coins |
  |---|---|---|---|
  | Abra | 180 | Abra | 120 |
  | Clefairy | 500 | Clefairy | 750 |
  | Dratini | 2,800 | Pinsir | 2,500 |
  | Scyther | 5,500 | Dratini | 4,600 |
  | Porygon | 9,999 | Porygon | 6,500 |

  A prize the game doesn't sell is refused before any button is pressed.

  Each attempt is reset before the prize is saved, so the coins are spent only once, on the shiny.
- **Hitmonchan or Hitmonlee** (Saffron City Dojo, after beating the Karate Master): directly facing
  the Poké Ball of the one you want, on the table at the back of the Dojo. The Dojo gives only one:
  taking Hitmonlee first removes the Hitmonchan ball (and the other way round), so a save past
  either gift has none left.
- **A fossil: Omanyte, Kabuto or Aerodactyl** (Cinnabar Lab, the experiment room at the back on
  the right): with the Helix Fossil, Dome Fossil or Old Amber in the bag, standing on the mat
  just inside the room's door (walk in and save there). The checkpoint hands the fossil to the
  doctor, goes out to the lab's hall and back in (the fossil is revived only once you have left),
  walks back to the doctor and saves facing him before the first reset.

  A save already facing the doctor with the fossil revived (no fossil left in the bag) works too:
  nothing is pressed before the RNG.

  The doctor wanders, and the game saves where he stands. If the first attempt ends with no fossil
  Pokemon in the party, save again with him on the tile north of the one where the walk ends (the
  tile left of the desk): walls and you hold him there, so every attempt finds him.

  No Old Amber yet, or not at the lab? `00a-old-amber` and `00b-to-cinnabar-lab-mat` fetch it
  and walk you onto the mat (see "The Old Amber" below).
- **Lapras** (Silph Co. 7F, after beating Giovanni) and **Eevee** (Celadon Condominiums roof room):
  facing the Silph employee or the Eevee ball.
- **A starter: Bulbasaur, Squirtle or Charmander** (Professor Oak's lab, before you pick one):
  south of Oak's table, facing the ball of the one you want (Bulbasaur from tile 8,5, Squirtle
  from 9,5, Charmander from 10,5), saved there with no Pokémon yet. The attempt talks to the
  ball, answers YES, times the A that closes "This POKéMON is really quite energetic!", then
  mashes B past the nickname and your rival's pick.

Give your trainer ID (TID) and secret ID (SID) via `--options tid=N --options sid=N`, or set
`GAMEPILOT_FRLG_TID` and `GAMEPILOT_FRLG_SID`, or store `{"tid": N, "sid": N}` in
`trainer_ids.json` under the local FRLG config directory (`GAMEPILOT_FRLG_CONFIG`, defaulting to
`~/.local/share/gamepilot/frlg`). `--options` overrides the environment variables, which override
`trainer_ids.json`.

On the Switch, `--options max_rare_candies=N` lets a missed catch whose Summary matches several
RNG states use up to N Rare Candies on it, reading its stats again after each, to tell the states
apart before calibrating; it stops early when no level within the rest can tell them apart. The
pre-flight then wants N Rare Candies in the bag; the soft reset gives them back. Without it (0),
every state the miss matches counts toward the calibration, and later misses settle which one.

<!-- generated:needs 01-gift-rng -->
- 1 free party slot (joining: hitmonchan in 01-gift-rng)
<!-- /generated -->

## Running it

On the Switch, with the game in the GBA app, from the save above (FireRed; for LeafGreen add
`--options game=leafgreen` to each command):

```sh
# Hitmonchan, facing its ball in the Saffron Dojo
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --options target=hitmonchan --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --options target=hitmonchan

# Omanyte, on the experiment room's mat with the Helix Fossil in the bag
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --options target=omanyte --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --options target=omanyte

# a Game Corner prize, e.g. Porygon, facing the prize clerk with 9,999 coins (LeafGreen: 6,500)
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --options target=porygon
```

Up to 25 attempts, unless `--options attempts=N` or the plan says otherwise.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME and its RNG seed table |
| `target` | abra \| clefairy \| dratini \| scyther \| pinsir \| porygon \| hitmonchan \| hitmonlee \| omanyte \| kabuto \| aerodactyl \| lapras \| eevee \| bulbasaur \| squirtle \| charmander | optional | the gift or Game Corner prize to claim shiny (default hitmonchan, the plan's) |
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (default: the plan's, or 25) |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back, except for a catch kept by keep_plain (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

<!-- generated:commands 01-gift-rng -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 01-gift-rng --to 01-gift-rng
```
<!-- /generated -->

### The Old Amber

For an Aerodactyl on a save that never took the Old Amber. Start anywhere outdoors in Kanto,
with a Cut user and a Fly user in the party, and give the Fly user's slot as
`--options fly_slot=N`.

- `00a-old-amber` flies to Pewter City, cuts the tree east of the museum, goes in by the back
  door and talks to the scientist, who gives the Old Amber. It walks out the back door and ends
  outdoors there. A bag that already holds the Old Amber skips it. If he gave it before on this
  save (and it is no longer in the bag), he says "Get the OLD AMBER checked!" instead, and the
  checkpoint stops (`not_said`).
- `00b-to-cinnabar-lab-mat` flies to Cinnabar Island and walks into the Pokémon Lab and onto the
  experiment room's mat, where `01-gift-rng` starts. The runner saves there.

<!-- generated:needs 00a-old-amber..00b-to-cinnabar-lab-mat -->
- a member knows fly (fly)
- a member knows cut (cut_tree)
- the thunder badge (fly)
- the cascade badge (cut_tree)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

Then `01-gift-rng` with `--options target=aerodactyl`, or all three in one run:

```sh
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 00a-old-amber --to 01-gift-rng --options target=aerodactyl --options fly_slot=3 --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 00a-old-amber --to 01-gift-rng --options target=aerodactyl --options fly_slot=3
```

<!-- generated:commands 00a-old-amber..00b-to-cinnabar-lab-mat -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.gift_rng --from 00a-old-amber --to 00b-to-cinnabar-lab-mat --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 00a-old-amber --to 00b-to-cinnabar-lab-mat --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.gift_rng --from 00a-old-amber --to 00b-to-cinnabar-lab-mat
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00a-old-amber | From anywhere outdoors: the OLD AMBER from the scientist in the Pewter Museum's back room (through the Cut tree east of it), out again on Pewter City's back-door path |
| 00b-to-cinnabar-lab-mat | From anywhere outdoors: to the Cinnabar Lab experiment room's mat, where 01-gift-rng starts a fossil |
| 01-gift-rng | Facing a gift Pokemon (the prize clerk, a Dojo ball), or for a fossil on the Cinnabar Lab experiment room's mat with it in the bag (handed over, out and back in, saved facing the doctor): hard reset timed for a shiny Method 1 gift, summary star check |

<!-- plans: eae790902f0d -->
<!-- /generated -->

1. **Target search:** Reads the seed table (the Switch's on the Switch), applies the console's
   calibration for the gift's dialog when running on the Switch, and finds the earliest shiny
   Method 1 advance for your TID and SID that the dialog's presses leave time for.
2. **Timed claim:** Hard-resets, presses A on the title screen at the target seed delay, loads the
   save, waits out the recap, goes through the dialog (for a prize: the list scrolled to its row)
   and presses its last A at the target advance.
3. **Shiny check:** Mashes B past the nickname and opens the new party member's Summary. A shiny
   passes (the runner saves it); a miss corrects the console's offsets for that dialog from the
   Summary's nature and IVs and resets (up to 25 attempts;
   `--options attempts=N` changes it).

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 00a-old-amber | a member knows fly (fly); a member knows cut (cut_tree); the thunder badge (fly); the cascade badge (cut_tree); at the start, anywhere outdoors where Fly works |
| 00b-to-cinnabar-lab-mat | a member knows fly (fly); the thunder badge (fly); old-amber at least x1 (promised before); at the start, anywhere outdoors where Fly works |
| 01-gift-rng |  |
<!-- /generated -->

- **Shiny claimed:** Succeeds once the Summary shows the star; the runner saves.
- **Not shiny after every attempt:** Fails before saving (`gift_rng_not_shiny`, or
  `gift_rng_claim_failed` when the dialog did not settle back); the save still faces the gift.
- **No room:** a full party fails at once (`gift_rng_party_full`).

## Known limits

- The fossil's walk, and `00b`'s from the lab's door to the mat, are counted steps on pret's
  room layouts (the Cinnabar Lab is in no map of the map set yet), so a step lost on the console
  leaves the player off the path. The hand-over has run on a console (LeafGreen's Dome Fossil);
  `00b` has not.
- The walk ends facing the doctor's desk from the west. If he has stepped away before the save,
  the gift's A finds no one and every attempt misses (`gift_rng_not_shiny`). Save again with him
  held on the north tile (see "A fossil" above) and run again: the hand-over is skipped once the
  fossil is out of the bag.
- For Aerodactyl, the doctor's list shows the Mt. Moon fossil above the Old Amber when you hold
  both; the bag is read to pick the right row.
- The pre-flight does not count the Coin Case, but a prize claim reads it from the bag before the
  first reset and stops as `prize_too_few_coins` when it can't pay. The coins clerk sells no
  more once the Coin Case holds 9,950, so Porygon's 9,999 on FireRed needs a slot
  machine win on top.
- On Switch, console boot and in-game timing offsets depend on your console's calibration entry,
  the one of the console the run drives (`--console ID`); a run whose console is not configured
  is refused before any button.
- The boot offset is the console's; the in-game offset is kept per dialog: `gift` (the prize
  clerk's, the key every gift shared before), `gift_dojo`, `gift_fossil`, `gift_eevee`,
  `gift_lapras` and `gift_starter`. A dialog that has learned none starts from the prize
  clerk's and corrects it on its first miss.
- The Dojo, fossil, Lapras and Eevee dialogs' presses and fixed durations are the fork's
  (`PokemonFRLG_BlindNavigation.cpp`), with GamePilot's 5 s recap lead and a 2 s floor before the
  timed A. They have not yet been run on a console here.
- The starter ball's presses (a 7200 ms fixed duration) are the
  fork's and have not run on a console here. Its in-game offset is learned as `gift_starter`.
  Before the Pokédex the Start menu starts at POKéMON; the Summary check finds its row from the
  menu's top row.
- Lapras's count of dialog pages is the one for every language but French.
- Plan-level parameters (`ingame_offset`, `advances`) are configured in the plan;
  `--options` sets `game`, `target`, `attempts`, `tid`, `sid` and `fly_slot`.

## How it works

Uses the `gift_rng` game action (`src/games/pokemon/frlg/actions/lib/rng/gift_rng.ml`) with the
dialog of `gift_dialog.ml`, ported from the fork's gift collections in
`PokemonFRLG_BlindNavigation.cpp`.

`gift_targets.ml` holds the gifts table: each species, where it
is, and the dialog it is received through; a prize's row and price are in `game_corner.ml`, by
game. The plan names `"species_option": "target"`, which makes its action read the species from the option.

A fossil target runs two more events first, both with `"skip_if": ["target_not_fossil"]`, so any
other target skips them: `revive_fossil` (`fossil_revival.ml`, its walk in
`fossil_revival_steps.ml`) and a save. Dex
Collection's prize checkpoints (`gift_rng_prize`) use the same action with their own species and
prize row.
