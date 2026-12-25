# Roaming RNG

Finds a shiny roaming legendary (Raikou, Entei or Suicune) by timing the game's random numbers,
leaves it roaming in the save, then finds it again and catches it in a Luxury Ball with a level
100 Haunter.
The beast is the one the save's starter decides: Raikou after Squirtle, Entei after Bulbasaur,
Suicune after Charmander. `--options target=<species>` names it; without it the plan's Raikou.

The roamer is made when Celio is given the Sapphire on One Island. On each attempt, it resets the
game, presses A on the title screen to land on a known initial seed, loads the save beside Celio
and gives him the Sapphire, timing the A on his last line for the target advance.

It then walks out of the Pokémon Center, takes the Seagallop ferry to Vermilion, flies to Celadon
City, uses a Repel there and walks east to Route 7's gate to Saffron City. Each round goes into the
gate and back out, which sends the roamer to a new route, walks up into the grass, turns in place
for about 7 seconds until a battle starts, and walks back down to the gate.

The Repel is renewed when its "wore off" box shows; when it is about to wear off, the run walks
inside the gate until it does. It flies back only when the gate does not open, and stops after
300 rounds.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Start from a save below Celio in One Island's Pokémon Center with the Sapphire in the bag, before
handing it to him, where the [Sevii Story](sevii_story.md) brings the Sapphire back. The first
checkpoint walks to his left (west), puts a party member of level 23 to 50 first
(`--options lead=<species>`, Pidgeotto when not given) so the Repel keeps Route 7's wild Pokémon
(levels 17 to 22) away but still lets the level 50 roamer through, and the run saves there.

When the lead is the Fly user, pass `--options fly_slot=1`.

The save needs one free party slot (the hunt's calibration catch holds it while it runs, and
the reset gives it back; the caught roamer takes it at the end), **Mono** sound, **Help** button mode and fast text,
a party member that knows Fly, and a Repel of any kind in the bag. The first use takes the plan's
`"repel"` (Max Repel) when the bag holds it, else a Super Repel or a Repel; later uses take the
Repel left under the bag's cursor, with no search.

Keep a Master Ball in the Poké Balls pocket: each attempt whose intro is not shiny throws one to
catch the roamer for its Summary, which calibrates the next attempt. The roamer flees on its first
turn, so only a Master Ball is sure; the reset gives it back. The bag is read for it by name;
`--options cal_ball_row=N` throws from a row (from 0) instead. A shiny intro gets no ball.

On the Switch, `--options max_rare_candies=N` lets a missed catch whose Summary matches several
RNG states use up to N Rare Candies on it, reading its stats again after each, to tell the states
apart before calibrating; it stops early when no level within the rest can tell them apart. The
pre-flight then wants N Rare Candies in the bag; the soft reset gives them back. Without it (0),
every state the miss matches counts toward the calibration, and later misses settle which one.

Give your trainer ID (TID) and secret ID (SID) as for [Static RNG](static_rng.md), and the Fly
user's party slot with `--options fly_slot=N`.

The catch needs a level 100 Haunter in the party that knows Mean Look, Hypnosis and Night Shade.
This program does not train it: run [Roamer Catcher](roamer_catcher.md) first (before or after the
hunt), or keep such a Haunter in the party. The pre-flight checks it before the first checkpoint
and stops at once when it is missing, so a hunt never starts without its catcher.

For the catch, keep Luxury Balls (60 by default, `--options balls=N`) and, if you can, Full
Restores, Max Potions or Hyper Potions for Haunter.

<!-- generated:needs -->
- 1 free party slot (joining: raikou in 01-roaming-rng, raikou in 02-roamer-catch)
- pidgeotto in the party (party_swap)
- haunter in the party (party_swap)
- a member knows fly (fly)
- one of max-repel, super-repel, repel
- the thunder badge (fly)
- master-ball at least x1 (static_rng)
- luxury-ball at least x60 (capture)
- at the start, OneIsland_PokemonCenter_1F
- haunter at Lv 100 or more knowing mean-look, night-shade, hypnosis (roamer_catch)
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | raikou \| entei \| suicune | optional | the roaming legendary the save's starter gives (Squirtle: raikou, Bulbasaur: entei, Charmander: suicune; default raikou, the plan's) |
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (default: the plan's, or 20) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
| `lead` | text | optional | party member of level 23 to 50 that 00-celio-west puts first, so a Repel keeps Route 7's wild Pokemon off but not the roamer (species slug; default pidgeotto, the plan's) |
| `cal_ball_row` | 0 to 20 | optional | 0-based Poké Balls pocket row of the Master Ball that catches a missed roamer for calibration; a shiny gets no ball (default: found by name) |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back, except for a catch kept by keep_plain (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.roaming_rng --from 00-celio-west --to 04-back-to-celio --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.roaming_rng --from 00-celio-west --to 04-back-to-celio --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.roaming_rng --from 00-celio-west --to 04-back-to-celio
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00-celio-west | From below Celio with the Sapphire: to his west, a lead of level 23 to 50, saved for the roaming RNG |
| 00a-leave-celio | From Celio's west, the Sapphire not handed over: the Seagallop to Vermilion, saved there |
| 01-roaming-rng | Beside Celio with the Sapphire: hard reset timed for a shiny roaming legendary, ferry and Fly to Celadon City, find it on Route 7, visual shiny check, flee the shiny so the save keeps it roaming |
| 01a-roamer-chip | From the hunt's save, a Lv 100 Haunter in the party: Fly to Celadon City, Haunter leads, find the shiny roamer with no Repel, one Night Shade and no Mean Look, so it flees: its lost HP is kept in the save |
| 01b-roamer-sleep | From the chipped save: Fly to Celadon City, Haunter leads, find the shiny roamer, Hypnosis with no Mean Look until it sleeps, then run: its sleep is kept in the save |
| 02-roamer-catch | From the hunt's save, a Lv 100 Haunter in the party: Fly to Celadon City, Haunter leads, find the shiny roamer again with no Repel, Mean Look, Night Shade, Hypnosis, Luxury Balls |
| 04-back-to-celio | From anywhere outdoors in Kanto: Fly to Vermilion, the Seagallop to One Island, below Celio |

<!-- plans: 1a3c470aa85e -->
<!-- /generated -->

1. **Target search:** finds the earliest shiny advance between 3300 and 8000 for your TID and SID
   in the seed table, after any persisted Switch calibration (the roamer's own in-game offset,
   `roamer`).
2. **Timed release:** hard-resets, sets the seed on the title screen, loads the save and presses
   through Celio's lines, the last A at the target advance.
3. **The search:** the ferry, the Fly, the Repel and the rounds between Route 7's gate and its
   grass. A wild Pokémon of Route 7 is fled, the battle checked gone, and the Repel renewed, as it
   is when its "wore off" box shows. A box that stops a walk, or a gate that does not open, sends
   the run back by Fly.
4. **Visual shiny check:** a battle's intro is checked for a shiny before its name is read. A
   shiny gets no ball: the run picks RUN on turn 1 (if the escape fails, the roamer flees on its
   own turn), checks that the battle has ended, and the run saves on Route 7. Gen 3 keeps a roamer's
   personality value, IVs, HP and status in the save, so the same shiny can be caught later, in a
   Luxury Ball, with a Pokémon that traps it.
5. **The catch:** from the hunt's save, it flies to Celadon City, puts Haunter first and reads its
   level, its moves and the Luxury Ball's row. It then searches Route 7 again with no Repel: a
   level 100 lead's Repel would keep the level 50 roamer away too, so Route 7's wild Pokémon are
   fled.
6. **The catch's battle:** Mean Look on turn 1, as Haunter moves first. Night Shade's fixed 100
   damage is used once, only while the roamer has more than 67% of its HP, so it can never faint.
   Then Hypnosis until it sleeps, again whenever it wakes, and Luxury Balls (about 2% each). If the
   battle ends any other way (Roar, Haunter fainting, out of balls), the checkpoint fails and is
   retried from the save there, up to 30 times (`--retries N`).
7. **The chip (01a-roamer-chip, before the catch):** the same search with no ball and no Mean Look:
   Haunter's Night Shade lands first, and the untrapped roamer runs on its turn, so it never gets a
   turn to Roar. A roamer that fled keeps its HP in the save, so each of the catch's tries starts
   with it at about 35-40%: Mean Look, Hypnosis, then balls. A Roar or any other end reloads the
   save and tries again.
8. **The sleep (01b-roamer-sleep, after the chip):** the same search again, Hypnosis with no Mean
   Look until the roamer sleeps, then RUN. A miss lets it run, and it is hunted again. It keeps its
   sleep in the save, the turns left included, so each catch try traps it and uses two X Accuracies
   (Hypnosis then lands 99% of the time) while it sleeps, before the first ball.

## What to expect

On the Switch, each miss narrows down the console's timing: the next attempt aims where most misses
agree. If the console lands within a couple of advances of where it aims, a hunt takes about 10 to
12 attempts, roughly 2.5 hours. If it lands exactly where it aims, the shiny follows in under an
hour once the calibration settles, in 3 or 4 attempts. When a miss leaves the aim unchanged, the
next attempt times another target, so it does not catch the same roamer again.

## When it stops

- **Shiny found:** the attempt's intro reads shiny (its frame is kept in the run folder), the
  battle is left, and the run saves with the shiny roaming.
- **No catcher:** the pre-flight finds no Haunter of level 100 knowing Mean Look, Hypnosis and
  Night Shade in the party; nothing runs.
- **Shiny caught:** the Luxury Ball catches it and its Summary shows the star; the run saves.
- **A catch whose summary was not reached:** when the shiny's dialogs do not end, or the overworld or
  the summary does not come up, the game is suspended on HOME (`needs_takeover`), not reset, with no
  retry.
- **A shiny caught but not saved yet** is never reloaded away, on mGBA too. When anything fails
  after it, the save itself included, the run ends as `needs_takeover` with no retry. The log names
  the shiny, and on the Switch the game is suspended on HOME. A lost daemon or capture cannot
  confirm that: look at the console.
- **What you do then:** resume the game from HOME, look at the shiny's summary and save in the game.
  Only then start another run, since every run begins by reloading the save.
  A Stop, or a pass with `--no-save-after-pass`, leaves the shiny unsaved too, and the log says so.
- **Catch lost:** Roar, a faint or no balls left; the save is reloaded for another try.
- **No shiny in the save:** the catch's intro reads not shiny; it stops without retrying.
- **Not fled:** the battle still shows after the RUNs; the checkpoint fails before saving.
- **Attempts exhausted** (20, or `--options attempts=N`): fails before saving, the original save intact.
- **The search fails:** a step of the ferry, the Fly or the bag that does not come, or 300 rounds
  without a battle, counts as an attempt without an encounter.

## Known limits

- Not run on a console yet.
- English game only: Celio's lines are timed as the fork's English sequence.
- Hypnosis is counted as 15 uses, not its 20 PP: after 15 the catch goes on with balls alone.
- The catch reads the roamer's route on its Pokédex AREA page after each pass through Route 7's
  gate and walks into the grass only while the roamer is on Route 7 (about one pass in 24). The
  AREA reader knows the Switch's green Pokédex only; an unread page searches blind as before.
- Nothing reads whether the walk reached Route 7's grass: only the gate's fades check where the
  player is, once each way per round.
- Seen-but-not-roamer battles other than Route 7's wild species are taken as the roamer; a foe
  whose name does not read is fled.
- With the default Pidgeotto lead (the Fly user moved to slot 1), the catch's Haunter swap moves it
  again, so the catch needs its own `--options fly_slot`.

## How it works

Uses the `static_rng` game action with the `give_sapphire` trigger, ported from PA/CC's
`PokemonFRLG_RoamingLegendaryRng`, `PokemonFRLG_BlindNavigation` (`activate_roamer`) and
`PokemonFRLG_RngNavigation` (`encounter_roamer`): `roamer_search.ml` finds the roamer, and the
miss search generates its IVs as the game's roamer bug does (HP and three bits of Attack, the rest
0).

The Switch calibration departs from the fork: where the fork votes on one RNG state per miss,
`rng_offset_scores.ml` keeps every state a miss matches and aims at the timing most misses agree on.
