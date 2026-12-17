# SID Finder

Starts a new game at a chosen point of the game's random numbers and tells you your secret ID
(SID) candidates. FireRed draws your trainer ID (TID) and SID the moment the intro's last line
ends; this program times that A press for a target advance, reads the TID off your Trainer Card,
and lists the SIDs the advances around the target give that TID. The SID is never shown in game,
and the shiny RNG programs (Gift RNG, Static RNG, Wild RNG) need it.

<!-- generated:backends -->
Runs on: the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Start a new game (English FireRed, on the Switch's GBA app) and play up to the player's naming
screen; type the name you want and leave the keyboard there. Do not press OK: the program does.

<!-- generated:needs -->
<!-- /generated -->

## Running it

Run the commands below from the naming screen; add `--options target_advances=N` (odd) for
another target. The pre-flight has nothing to check yet: there is no save.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target_advances` | 2275 to 99999 | default `3001` | the advance the trainer IDs are drawn at; odd. Arbitrary unless you aim for a given TID/SID pair |
| `candidates` | 1 to 11 | default `5` | how many SIDs to list around the target |
<!-- /generated -->

<!-- generated:commands -->
```sh
# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.sid_finder --from 01-sid-finder --to 01-sid-finder --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.sid_finder --from 01-sid-finder --to 01-sid-finder
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-sid-finder | On a new game's name screen with the player's name typed: the OK and the intro's last A timed for a target advance, the TID read off the Trainer Card, the candidate SIDs listed |

<!-- plans: bf830a564dd9 -->
<!-- /generated -->

1. **Timed name:** Presses START to put the cursor on OK, then A; the wait starts here. It goes
   through Oak's lines, picks the rival's first default name, and presses the last A so the IDs
   are drawn at `target_advances` (3001 by default, about 21 seconds after OK).
2. **Intro's end:** Waits for the screen to go black and come back in the bedroom.
3. **Trainer Card:** Opens the Start menu, picks your name (the row under BAG) and reads the
   five digits after IDNo.
4. **SIDs:** Logs the TID and `candidates` SIDs (5 by default), one per advance two apart around
   the target, then closes the card.

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-sid-finder |  |
<!-- /generated -->

- **Listed:** the TID and the SIDs are in the run's log; the card is closed and you stand in
  the bedroom. Your SID is the one at the target if the timing held, else a neighbour; confirm it
  with a shiny or a known Pokémon before trusting it, then give it to the RNG programs with
  `--options sid=N` or `trainer_ids.json`.
- **No black screen** (`sid_no_black_screen`), **no Trainer Card** after five tries
  (`sid_no_trainer_card`) or **the ID did not read** (`sid_tid_unread`): the IDs are already
  drawn, so nothing is retried; read IDNo. on the card yourself.

## Known limits

- It has not run on a console yet. The presses, waits and the 7-advance offset are the fork's
  (`PokemonFRLG_SidHelper.cpp`), measured there on the Switch; mGBA runs at another frame rate, so
  the program is for the Switch only.
- English only: the fork's timings for other languages (their last line's length and an extra A)
  are left out, and the card's ID is read where the English card prints it.
- The rival's default name is picked with the D-pad's Down, where the fork tilts the stick.

## How it works

Uses the `sid_finder` game action (`src/games/pokemon/frlg/actions/lib/rng/sid_finder.ml`), with
the wait and the SID list of `src/games/pokemon/frlg/rng/lib/sid_candidates.ml`: the LCG seeded
with the TID, stepped to each advance, the high half of its state.
