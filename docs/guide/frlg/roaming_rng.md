# Roaming RNG

Finds a shiny roaming legendary (Raikou, Entei or Suicune) by timing the game's random numbers,
and leaves it roaming in the save without throwing a ball at it.
The beast is the one the save's starter decides: Raikou after Squirtle, Entei after Bulbasaur,
Suicune after Charmander. `--options target=<species>` names it; without it the plan's Raikou.

The roamer is made when Celio is given the Sapphire on One Island. On each attempt, it resets the
game, presses A on the title screen to land on a known initial seed, loads the save beside Celio
and gives him the Sapphire, timing the A on his last line for the target advance.

It then walks out of the Pokémon Center, takes the Seagallop ferry to Vermilion, flies to Pallet
Town, uses a Repel there before each walk to Route 1 and turns in place at its edge until a battle
starts. It steps off
and back on between tries to move the roamer, flies back every fifth try, and stops at 250.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Start from a save below Celio in One Island's Pokémon Center with the Sapphire in the bag, before
handing it to him, where the [Sevii Story](sevii_story.md) brings the Sapphire back. The first
checkpoint walks to his left (west), puts a party member of level 50 or lower first
(`--options lead=<species>`, Oddish when not given) so the Repel still lets the level 50 roamer
through, and the run saves there.

The save needs at least one free party slot, **Mono** sound, **Help** button mode and fast text,
a party member that knows Fly, and a Repel of any kind in the bag. The first use takes the plan's
`"repel"` (Max Repel) when the bag holds it, else a Super Repel or a Repel; later uses take the
Repel left under the bag's cursor, with no search.

Keep a Master Ball in the Poké Balls pocket: each attempt whose intro is not shiny throws one to
catch the roamer for its Summary, which calibrates the next attempt. The roamer flees on its first
turn, so only a Master Ball is sure; the reset gives it back. It throws the pocket's top row;
`--options cal_ball_row=N` names another row (from 0) when the Master Ball is not on top. A shiny
intro gets no ball.

Give your trainer ID (TID) and secret ID (SID) as for [Static RNG](static_rng.md), and the Fly
user's party slot with `--options fly_slot=N`.

<!-- generated:needs -->
- 1 free party slot (joining: raikou in 01-roaming-rng)
- oddish in the party (party_swap)
- one of max-repel, super-repel, repel
- master-ball at least x1 (static_rng)
- at the start, OneIsland_PokemonCenter_1F
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | raikou \| entei \| suicune | optional | the roaming legendary the save's starter gives (Squirtle: raikou, Bulbasaur: entei, Charmander: suicune; default raikou, the plan's) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; each Fly checks its menu lists FLY, and fails at once without the option |
| `lead` | text | optional | party member of level 50 or lower that 00-celio-west puts first (species slug; default oddish, the plan's) |
| `cal_ball_row` | 0 to 20 | optional | 0-based Poké Balls pocket row of the Master Ball that catches a missed roamer for calibration; a shiny gets no ball (default 0) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.roaming_rng --from 00-celio-west --to 01-roaming-rng --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.roaming_rng --from 00-celio-west --to 01-roaming-rng --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.roaming_rng --from 00-celio-west --to 01-roaming-rng
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00-celio-west | From below Celio with the Sapphire: to his west, a lead of level 50 or lower, saved for the roaming RNG |
| 01-roaming-rng | Beside Celio with the Sapphire: hard reset timed for a shiny roaming legendary, ferry and Fly to Route 1, find it, visual shiny check, flee the shiny so the save keeps it roaming |

<!-- plans: fc6c22400a1c -->
<!-- /generated -->

1. **Target search:** finds the earliest shiny advance between 3300 and 8000 for your TID and SID
   in the seed table, after any persisted Switch calibration (the roamer's own in-game offset,
   `roamer`).
2. **Timed release:** hard-resets, sets the seed on the title screen, loads the save and presses
   through Celio's lines, the last A at the target advance.
3. **The search:** the ferry, the Fly, the Repel (renewed at each Fly, so it never wears off on
   the walk) and the turns at Route 1's edge. A Pidgey or Rattata is fled, the battle checked
   gone, and the Repel renewed.
4. **Visual shiny check:** a battle's intro is checked for a shiny before its name is read. A
   shiny gets no ball: the run picks RUN on turn 1 (if the escape fails, the roamer flees on its
   own turn), checks that the battle has ended, and the run saves on Route 1. Gen 3 keeps a roamer's
   personality value, IVs, HP and status in the save, so the same shiny can be caught later, in a
   Luxury Ball, with a Pokémon that traps it.

## When it stops

- **Shiny found:** the attempt's intro reads shiny (its frame is kept in the run folder), the
  battle is left, and the run saves with the shiny roaming.
- **Not fled:** the battle still shows after the RUNs; the checkpoint fails before saving.
- **Attempts exhausted:** fails before saving, the original save intact.
- **The search fails:** a step of the ferry, the Fly or the bag that does not come, or 250 turns
  without a battle, counts as an attempt without an encounter.

## Known limits

- Not run on a console yet.
- English game only: Celio's lines are timed as the fork's English sequence.
- It does not catch the shiny: a separate catch is still to come.
- Seen-but-not-roamer battles other than Pidgey and Rattata are taken as the roamer.

## How it works

Uses the `static_rng` game action with the `give_sapphire` trigger, ported from PA/CC's
`PokemonFRLG_RoamingLegendaryRng`, `PokemonFRLG_BlindNavigation` (`activate_roamer`) and
`PokemonFRLG_RngNavigation` (`encounter_roamer`): `roamer_search.ml` finds the roamer, and the
miss search generates its IVs as the game's roamer bug does (HP and three bits of Attack, the rest
0).
