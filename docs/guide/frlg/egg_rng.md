# Egg RNG

Hatches a shiny egg from the Four Island Day Care by timing the game's random numbers, as the
PA/CC fork's Egg RNG does. An egg's PID is made in two halves: the low half on the step that rolls
for an egg (the held advance), the high half when the Day Care man hands it over (the pickup
advance). The program searches seeds near the calibrated ones for the held egg most likely to turn
out shiny for your trainer IDs, then times each half from its own save.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Stand outside the Four Island Center with only the Ditto at the Day Care and the parent in its
living-dex slot, or in the box slot `--options parent_slot=BOX/POS` names. The run takes the parent
from the PC and leaves it with the Day Care lady; a Ditto and one of your Pokémon make an egg of the
other's species.

With the Ditto in your party, pass `--options ditto=party` on every step. The drop-off stops before
anything is left with the lady if you forget; a run started at a later step doesn't check, and
searches with the parents' IVs swapped.

An egg run with `ditto=party` or `ditto=back` ends with the Ditto in your party again, so the next
one needs `ditto=party` too. To keep it at the Day Care between eggs, leave it with the lady by
hand, alone, before the first egg: the steps here don't do that yet.

Have the Bicycle registered on Select, two free party slots, and your options on **Mono** sound
and **Help** button mode. On the Switch, pass `--console ID` so the console's calibration applies.

<!-- generated:needs -->
- 2 free party slots (joining: ditto in 00-ditto-out, blastoise in 00-parents-in, blastoise in 05-parents-out)
- squirtle in the party (candy_level)
- a member knows fly (fly)
- the thunder badge (fly)
- rare-candy at least x1 (candy_level)
- at the start, FourIsland
<!-- /generated -->

## Which egg

The plans hatch a Squirtle from Blastoise. `--options parent=...` picks the Pokémon left with the
Ditto, and its egg from the table below (`--options species=...` picks the egg itself, with the
row's parent): `00-parents-in` withdraws that parent from its living-dex slot, `05-parents-out`
puts it back, `02-egg-held` and `03-egg-pickup` aim at its egg with that pair's compatibility
(`--options compatibility=` overrides it).

A parent kept elsewhere is named by its box and position (0 to 29, row by row):
`--options parent=mr-mime --options parent_slot=1/3` takes the traded Mr. Mime from Box 1 and puts
it back there, and the hatched shiny goes to the living-dex slot. A plain Chansey or Kangaskhan is
kept that way too: the living-dex slot is for the shiny.

Hitmonlee is a parent too, for a Tyrogue. The Ditto pairs with every parent here,
whatever its gender.

Pass the parent's IVs as `--options parent_ivs=HP/Atk/Def/SpA/SpD/Spe` when
you know them: the test eggs' searches then predict the egg's IVs from both parents, as the plans
do for Blastoise and the Ditto.

The in-game trades' Mr. Mime, Farfetch'd, Lickitung and Jynx always have the same IVs, so a run at
medium compatibility fills them in. If yours came from another player by link trade instead, pass
its own `parent_ivs`: the filled-in ones would rule out the true frame.

Any other parent without `parent_ivs` is searched with the inherited stats left free, which still
finds the hit but less surely.

| Egg | Parent with the Ditto | Compatibility | Also needs |
|---|---|---|---|
| Squirtle | Blastoise | low | |
| Bulbasaur | Ivysaur | medium | the Ivysaur came by link trade; for one of your own trainer ID, pass `compatibility=low` |
| Charmander | Charizard | medium | as Bulbasaur, by link trade |
| Pichu | Pikachu | low | |
| Cleffa | Clefairy | low | |
| Igglybuff | Jigglypuff | low | |
| Elekid | Electabuzz | low | |
| Wynaut | Wobbuffet | low | the Wobbuffet holds the Lax Incense (Lost Cave) |
| Eevee | Eevee | low | |
| Omanyte | Omastar | low | |
| Tyrogue | Hitmonchan | low | |
| Chansey | Chansey | low | a Safari Zone catch, plain or shiny; the slowest egg here, up to 10,496 steps |
| Kangaskhan | Kangaskhan | low | a Safari Zone catch, plain or shiny |
| Mr. Mime | Mr. Mime | medium | the in-game trade's: another trainer's ID |
| Farfetch'd | Farfetch'd | medium | the in-game trade's |
| Togepi | Togetic | low | a Togetic, from the Water Labyrinth's egg |
| Lickitung | Lickitung | medium | the in-game trade's |
| Smoochum | Jynx | medium | the in-game trade's |
| Magby | Magmar | medium | LeafGreen only: the Magmar comes by link trade |
| Azurill | Marill | medium | LeafGreen only, by link trade; the Marill holds the Sea Incense, or the egg is a Marill |
| Kabuto | Kabutops | medium | from a save that took the Dome Fossil, by link trade |

A line's other stages work as `parent` too: a Charmeleon gives a Charmander, an Azumarill an
Azurill. The other LeafGreen-only Pokémon need no egg: catch them shiny on LeafGreen and trade
them over.

"Low" is a Ditto and a Pokémon of your own trainer ID, "medium" one of another trainer's (the
man says "fairly well").

`04-egg-deposit` stores the hatched shiny in its own living-dex slot. When that slot is filled,
`--options deposit_as=<stage>` candies it to a later stage first and stores that (Wartortle at 16,
Electabuzz or Jynx at 30, Hitmonlee or Hitmonchan at 20, Omastar at 40); with neither `parent` nor
`species` the plans' own Squirtle goes to Wartortle's slot as before.

`--options ditto=` says where the Ditto is: `daycare` (the default: left with the lady before, it
stays: only the parent goes in and out, from her second row), `party` (it goes in after the parent
and comes back with it) or `back` (at the Day Care at the start, taken back with the parent: the
last egg of a run). Give every step of one egg the same.

With the Ditto there first its IV row is the Day Care's first, so the
searches swap the rows. For example, Pichu with the Ditto in the party:
`--options parent=pikachu --options ditto=party`.

## Running it

`01-egg-prep` walks 254 steps inside the house, each leg ended by a wall so no Max Repel is
needed, and saves one step above the door mat. `02-egg-held` resets, times the step onto the mat
(the 255th, which rolls the egg), walks out and looks for the Day Care man by the grass: no man, no
egg, and it resets. With an egg it learns the seed from a pond catch, hatches test eggs, and saves
by the man once one has shown the held frame hit on the target seed.

`02-pond-catch-to-box` takes that pond catch, fifth in the party, to the Center's PC and into Box 4,
or Box 1 or 2 when it is full, and walks back to the man: `03` needs two free slots, for the egg and
its own pond catch.

`03-egg-pickup` aims at the egg `02` committed to. When `02`'s log shows the save holds
another held frame than the one aimed at (the 12-14 Squirtle aimed at 600 and saved on 594), pass
it: `--options held_seed=A91A --options held_advance=594`.

Each attempt resets, takes the egg on the timed YES, catches a pond Pokémon to learn the seed
(another seed resets), rides until the egg hatches and checks the Summary star. A plain one's stats
are searched for the pickup advance it hit, and the next reset is timed from those hits.

The run stops on a shiny. When the eggs show that the save holds another held frame than the one
aimed at, the run searches for a target from that frame and goes on by itself (Known limits, below).
A plain egg from a shiny advance that no other held frame explains stops it as a failure: check the
TID and SID.

### Aiming between two shiny advances

The Switch's presses land about 3 advances either side of the aim, so one shiny pickup advance is hit
on about 14% of the tries that reach the right seed. So the program picks the egg with the best
chance: two shiny pickup advances close together, with the aim on or between them.
`--options aim=single` picks the soonest shiny egg instead.

With the trainer ID 15287 and secret ID 51290:

- low: about 24%, held 2EC0 at 2474, pickup 4D22 aimed at 4473 (shiny at 4472 and 4475);
- medium: about 27%, held 2EC0 at 1896, pickup 4D22 aimed at 4012 (shiny at 4012 and 4013).

Each reset waits 11 to 21 seconds longer than for the soonest egg. The search keeps to seeds next to
the calibrated ones, and takes the soonest egg when they hold no such pair for your trainer IDs.

Pass the same `aim` to `02` and `03`. `02` keeps it with the held frame it saved, and `03` follows
that, so an egg already held for a single target keeps its pickup whatever `aim` says. A plain egg
from the aim itself is a miss when the aim is not shiny, and the run tries again.

A target with no hit of its own starts from the timing offsets the last target at the same
compatibility learned, on each side. Only its hits are its own, so `02` still hatches a test egg to
confirm the new held frame.

After a shiny, `03` saves at once wherever it hatched (so a later failure keeps it), then flies to
Four Island's Center door, where the pass saves and `04-egg-deposit` starts.

`04-egg-deposit` starts outside the Four Island Center after the hatch: it puts the shiny in its
living-dex slot (Squirtle's is filled, so the Squirtle is candied to Wartortle first) and `03`'s
pond catch in Box 4, 1 or 2, then walks back out. The last step takes the parent back from the
lady and puts it in its slot. The Ditto stays with her for the next egg, or comes back to the party
with `ditto=party` or `ditto=back`.

Each pass records where the two are in the save's borrowed file (`daycare` or `party`), so the living
dex shows their slots borrowed, not empty, while they are out.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `parent` | azumarill \| blastoise \| bulbasaur \| chansey \| charizard \| charmander \| charmeleon \| clefairy \| eevee \| electabuzz \| farfetchd \| hitmonchan \| hitmonlee \| ivysaur \| jigglypuff \| jynx \| kabuto \| kabutops \| kangaskhan \| lickitung \| magmar \| marill \| mr-mime \| omastar \| pikachu \| togetic \| venusaur \| wobbuffet | optional | the Pokémon left with the Ditto, withdrawn from its living-dex slot or the parent_slot named; the egg is its baby (default blastoise, a squirtle egg) |
| `species` | squirtle \| bulbasaur \| charmander \| pichu \| cleffa \| igglybuff \| elekid \| wynaut \| eevee \| omanyte \| tyrogue \| chansey \| kangaskhan \| mr-mime \| farfetchd \| togepi \| lickitung \| smoochum \| magby \| azurill \| kabuto | optional | the egg to hatch shiny, its parent left with the Ditto (default squirtle, the plans') |
| `ditto` | party \| daycare \| back | optional | where the Ditto is around this egg, the same for all of the egg's steps: daycare (the default: left there before, only the parent goes in and out), party (left after the parent, taken back with it) or back (at the Day Care, taken back to the party with the parent) |
| `deposit_as` | wartortle \| ivysaur \| charmeleon \| electabuzz \| hitmonlee \| hitmonchan \| omastar \| kabutops \| magmar \| jynx | optional | the stage the hatched shiny is candied to and stored as, when the egg's own slot is filled (default: the egg itself, uncandied; with neither parent nor species, wartortle as the plans) |
| `compatibility` | low \| medium \| high | optional | the Day Care man's words for the pair (default: the species' row, or the plan's) |
| `parent_ivs` | text | optional | the parent left with the Ditto: its IVs as HP/Atk/Def/SpA/SpD/Spe (without them: the plan's own for its species, the game's for an in-game trade at medium compatibility, else inherited stats free) |
| `parent_slot` | text | optional | where the parent is kept, as BOX/POS (position 0-29), when that is not its living-dex slot: taken from there and put back there (an in-game trade's Mr. Mime in Box 1) |
| `held_seed` | text | optional | the held frame's seed (hex) 02-egg-held saved on, for 03-egg-pickup |
| `held_advance` | 0 to 100000 | optional | the held frame's advance 02-egg-held saved on, for 03-egg-pickup |
| `aim` | single \| pair | optional | pair (the default): an aim between two shiny pickup advances close together, likelier per try, or the soonest shiny egg when there is no such pair; single: always the soonest. Give 02 and 03 the same; 03 follows the one 02 saved for |
| `attempts` | 1 to 99 | optional | resets 02-egg-held or 03-egg-pickup may use, most of the pickup's with an egg to hatch (default: the plan's) |
| `held_save` | yes \| no | optional | the held phase saves on the commit rule (yes, the default) or only logs it (no: a first console test that keeps the save) |
| `held_check` | yes \| no | optional | after the held phase's save, hatch a test egg to confirm the held frame (yes, about 24 min more) or leave that to the pickup's first eggs (no, the default); held_save=no always hatches it |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

The commands below start with the Ditto in its box slot, so add `--options ditto=party` to them.
When the Ditto is at the Day Care already, start one step later, without it.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.egg_rng --from 00-ditto-out --to 05-parents-out --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.egg_rng --from 00-ditto-out --to 05-parents-out --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.egg_rng --from 00-ditto-out --to 05-parents-out
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00-ditto-out | Outside the Four Island Center before the first egg: the shiny Ditto from its living-dex slot to the party, back outdoors |
| 00-parents-in | Outside the Four Island Center: the parent (Blastoise, or --options parent) from its living-dex slot to the Day Care lady, with the party's Ditto under --options ditto=party, left with her for its egg |
| 01-egg-prep | Across the Four Island Day Care lady's counter just after the second parent is dropped off: 254 wall-stopped steps inside the house, saved at (4, 6) one Down short of the egg roll |
| 02-egg-held | From the 254-step save: hard reset timed so the Down onto the mat rolls the egg's PID low half at the held advance, the man checked for an egg, saved on the fork's commit rule |
| 02-pond-catch-to-box | Below the Four Island Day Care man with the egg held: the held phase's pond catch to the first of Boxes 4, 1 and 2 with room at the Center's PC, back below the man |
| 03-egg-pickup | Facing the Four Island Day Care man with the egg held: hard reset timed to take the egg at the pickup advance, hatched on the bike, summary star check, then outside the Center |
| 04-egg-deposit | Outside the Four Island Center after the hatch: the shiny (a Squirtle candied to Wartortle, or the run's egg) put in its living-dex slot, the pond catch to the first of Boxes 4, 1 and 2 with room, back outdoors |
| 05-parents-out | Outside the Four Island Center after the egg: the Day Care man's pending egg declined, the parent (and the Ditto, unless it stays) taken back from the Day Care lady, the parent to its living-dex slot |

<!-- plans: 1d79952194b9 -->
<!-- /generated -->

The watch page's `phase` counter names the step under way as `<step>/<count> <name>`, the step's number within its plan,
e.g. `7/8 hatch ride`. A step a run does not need is skipped.

- Phase 2, held (`02-egg-held`): 1 reset (the timed boot, to the step that rolls the egg),
  2 step out of the house, 3 egg check (does the man have one), 4 pond seed check (and
  back to the man), 5 save (only on the commit rule: an earlier hit and the target seed), 6
  test egg pickup (untimed), 7 hatch ride, 8 egg search (Summary, Rare Candies, search).

  After a hit, a wrong seed goes back to 1 from 4, and the save ends the phase: steps 6 to 8
  only run while the held frame was never hit, or with `held_check=yes` or `held_save=no`. They
  also run after a hit carried over from an earlier run and not yet checked, when the pond catch
  fits the target seed as well as the wrong one.
- Phase 3, pickup (`03-egg-pickup`): 1 reset (the timed boot from the save), 2 timed pickup
  (the YES; shown once the timed presses end), 3 pond seed check (and back to the man), 4
  hatch ride, 5 star check, 6 save (a shiny: the save after the pass), 7 egg search (not
  shiny).

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 00-ditto-out | at the start, FourIsland |
| 00-parents-in | at the start, FourIsland |
| 01-egg-prep |  |
| 02-egg-held |  |
| 02-pond-catch-to-box | at the start, FourIsland |
| 03-egg-pickup | a member knows fly (fly); the thunder badge (fly); at the start, FourIsland |
| 04-egg-deposit | squirtle in the party (candy_level); rare-candy at least x1 (candy_level); at the start, FourIsland |
| 05-parents-out | at the start, FourIsland |
<!-- /generated -->

- **A shiny hatched but not saved yet** is never reloaded away, on mGBA too. When anything fails
  after it, the save itself included, the run ends as `needs_takeover` with no retry. The log names
  the shiny, and on the Switch the game is suspended on HOME. A lost daemon or capture cannot
  confirm that: look at the console.
- **What you do then:** resume the game from HOME, look at the shiny's summary and save in the game.
  Only then start another run, since every run begins by reloading the save.
  A Stop, or a pass with `--no-save-after-pass`, leaves the shiny unsaved too, and the log says so.

## Known limits

- After the save that keeps the egg by the Day Care man, nothing has checked which held frame it
  holds; the eggs hatched from it do, each with a chance at the shiny. `held_check=yes` hatches a
  test egg first (about 24 min). `held_save=no` saves nothing: run it with
  `--no-save-after-pass`.
- The hatched eggs show that the save holds another held frame in one of two ways: three more eggs
  fit that one frame than the target, or one plain egg can only be the target's shiny pickup and
  also fits another frame that the other eggs do not contradict. The run then aims at the frame
  found.
- If a plain egg showed it, check the TID and SID first: with a wrong one the shiny expected hatches
  plain, so a good save looks wrong. Then keep the save, correct the ID, and run the pickup step with
  `held_seed` and `held_advance` set to the frame first aimed at ("aiming at 02's saved held frame" in
  the first run's log). Without them it aims at the frame found.
- With the right IDs, the run stops with `egg_rng_held_missed` in two cases, and the log says which:
  - No attempts are left. Keep the save and run the pickup step again: it aims at the frame found.
  - No shiny pickup exists on that frame. Start the egg over with a new held save.
- A held frame given with `held_seed` and `held_advance` is never corrected this way.
- No parent's IVs are read from the game: a high-level parent's stats carry EVs. Pass
  `parent_ivs` when known; otherwise only the in-game trades' parents have theirs, and the rest
  leave inherited stats free.
- An Eevee egg whose slot is filled has no `deposit_as` (its evolutions take stones).
- The target search asks only for a shiny PID: a Tyrogue meant for Hitmonlee or Hitmontop (its
  Attack against its Defense at Lv 20) needs a stat condition the search does not have yet.
- Each pickup attempt hatches its egg, which takes minutes on the bike.
- The house walk's timings are measured walking speeds.

