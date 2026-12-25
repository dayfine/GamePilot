# Wild RNG

Catches a shiny Ekans in Route 10's grass, on purpose, in about a minute. As PA/CC's RNG programs
do, it restarts the game and presses A on the title screen, then uses Sweet Scent, at moments
worked out for your trainer ID and secret ID, so the wild Pokémon is the one chosen in advance. It
throws Poké Balls and checks the star on the catch's summary before saving.

<!-- generated:backends -->
Runs on: mGBA.
<!-- /generated -->

## Before you start

Your party's last Pokémon must know Sweet Scent (Oddish here), with Sweet Scent second on its menu,
and the game's sound must be Mono with the button mode Help.

Give your trainer ID (TID) and secret ID (SID) via `--options tid=N --options sid=N`, or set
`GAMEPILOT_FRLG_TID` and `GAMEPILOT_FRLG_SID`, or store `{"tid": N, "sid": N}` in
`trainer_ids.json` under the local FRLG config directory (`GAMEPILOT_FRLG_CONFIG`, defaulting to
`~/.local/share/gamepilot/frlg`). `--options` overrides the environment variables, which override
`trainer_ids.json`.

The TID is on your Trainer Card. The game never shows the SID: find it with PA/CC's SID Helper
(Pokémon FRLG, *SID Helper*), which runs on a new game's naming screen and lists the possible SIDs.

The list shows in the program's *TID/SID Results* box, in its *SID Candidates* notification and
in its log (`Possible SIDs:`). At the PA/CC version GamePilot builds against, the box is not saved
in `SerialPrograms-Settings.json`, so copy the SID from the box or the log.

Each save also needs its seed shift measured (below).

<!-- generated:needs -->
- a member holds no Mail (pc_deposit)
- a member knows fly (fly)
- the thunder badge (fly)
- poke-ball at least x8 (wild_rng)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (default: the plan's, or 25) |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back, except for a catch kept by keep_plain (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`).

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.wild_rng --from 01-route10-grass --to 02-shiny-ekans --mode verification
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-route10-grass | From anywhere outdoors: fly to Route 10, a party slot free in the Center's PC, into the north grass, saved |
| 02-shiny-ekans | Route 10's north grass: a hard reset timed for a shiny Ekans, Sweet Scent, the catch, its summary's star, saved |

<!-- plans: 0bba26ee0fbe -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-route10-grass | a member holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 02-shiny-ekans | poke-ball at least x8 (wild_rng); at the start, Route10 |
<!-- /generated -->

- **No ball:** The run does not start without the ball the plan names (`no_ball`). If that ball
  runs out during a shiny's battle, an Ultra, Great or Poké Ball is thrown instead, with
  `visual_shiny_check` on or a `catch_mode` other than `throw_only`.
- **A shiny still on the screen** is never reset away when `visual_shiny_check` is on. The battle
  goes on past the plan's `balls` and turn limits and the checkpoint's time limit, while the bag has
  balls. The game is then suspended on HOME with the shiny on the screen, the run ends as
  `needs_takeover` with no retry, and the log says why. This happens when:
  - no ball is left;
  - the catch cannot go on: no healthy Pokémon to send in, a screen it does not know, or a step
    that failed, such as a ball whose name did not read twice;
  - the foe is a species the hunt does not list (Safari Zone). With `"skip_other_shinies": true`
    in the plan, as in all of Dex Collection's Safari plans, such a shiny is reset away instead.
- **Without `visual_shiny_check`** (the default on mGBA, so also this page's Ekans hunt) the intro is
  not read: the plan's limits apply, and a failed catch is tried again from the save.
- **A catch whose summary was not reached**, with `visual_shiny_check` on: when a shiny's dialogs do
  not end, or the overworld or the summary does not come up, the game is suspended on HOME the same
  way.
- **A shiny caught but not saved yet** is never reloaded away, on mGBA too. When anything fails
  after it, the save itself included, the run ends as `needs_takeover` with no retry. The log names
  the shiny, and on the Switch the game is suspended on HOME. A lost daemon or capture cannot
  confirm that: look at the console.
- **What you do then:** resume the game from HOME, look at the shiny's summary and save in the game.
  Only then start another run, since every run begins by reloading the save.
  A Stop, or a pass with `--no-save-after-pass`, leaves the shiny unsaved too, and the log says so.
- **A shiny gone with its battle**, with `visual_shiny_check` on: it fled, fainted, or the whole
  party did. The next attempt resets and times the same target; after the last one the run fails
  (`wild_rng_shiny_lost`).

## Known limits

- This program's plans are mGBA only: 02 names the mGBA seed table and frame model, measured from
  the Sevii story's end save, and its `seed_shift` from the save 01 makes; a save made another
  number of saves later can need another offset, and misses the target until it is measured.
  The `wild_rng` action itself also runs on the Switch: [Dex Collection](dex_collection.md)'s
  catches use it there, with the Switch frame model, its seed table and per-console calibration.
- If the catch is not shiny, the checkpoint fails before saving and the run tries again from its
  start.
- One species and one place so far: Ekans in Route 10's north grass.

## How it works

A port of the fork's WildRng (PA/CC's `PokemonFRLG/Programs/RngManipulation/`) for Sweet Scent in
grass, so every catch toward the 60 the National Pokédex needs can be shiny (issue #14). The
action is `wild_rng` (`src/games/pokemon/frlg/actions/lib/rng/wild_rng*.ml`).

**The seed.** The seed is the title screen's A press: `backend.reset` (mGBA's power switch) boots
the game from its save, and the press N frames later gives the same seed every time.

**The seed table.** `src/games/pokemon/frlg/assets/rng_seeds_mgba_sevii_save.json` (FR_Eng.json's shape,
delays in ms that round to the press frame) was measured on mGBA from the Sevii story's end save,
the save 01 starts from. The plan names its table (`seeds`).

**The seed shift.** The plan's `seed_shift` is added to every seed. A save's boot ends a few
timer counts later or sooner by where its last save left the flash sectors (the save count modulo
14: 0, 4, 8 or 12 on these saves), which moves every seed by that much. 01's end save adds 8,
measured: the table it gives is the Sevii table plus 8, row for row.

**The in-game offset.** The plan's optional `ingame_offset` (default `0`, in advances) shifts the
Sweet Scent wait, as in the fork's calibration, when the overworld's RNG lands a few advances off
the target (for example on routes with walking NPCs).

**The target.** It is searched, not given: of the table's seeds and advances 900 to 4000, the
shiny Ekans for the plan's TID and SID whose waits add up least (`Frlg_rng.Wild_target`).
A plan's optional `min_seed_ms` skips the table's rows before that delay: on the Switch the press
for the first rows (30537 ms) can come before the title takes input, and the blind presses after
it then open New Game instead of Continue (nothing is saved; the attempt fails).

**Unown's target.** Unown's shinies come in runs, one Pokémon at many nearby advances. The target
is the middle of a run, and a wide run is worth a longer wait: the search divides an attempt's time
by its chance of a hit.

**The waits.** They are the C++'s `prepare_timings` with mGBA's frame model
(`Frlg_rng.Rng_timings.mgba`): one advance per frame where the C++ counts two on the Switch, and
Sweet Scent's encounter 183 advances before the formula without its offset.

**The star.** The fork listens for the shiny sound in battle; GamePilot has no audio, so the
Pokémon is caught and its summary read (`Frlg_readers.Shiny_star`). A catch without the star fails
the checkpoint (`wild_rng_not_shiny`) before the save, and the runner retries from the start state.

**Keeping a plain catch.** With the action's optional `"keep_plain": true` (off by default), a
caught Pokémon of the wanted species ends the action without the star too: it stays in the party, to
breed from, and the log says it is plain. If the battle intro had read as shiny, the log asks for a
look at its summary instead.

A plain catch of another species, or one whose name does not read, is still reset. A caught shiny
of any species is kept with or without this option, also one caught to learn the timing whose
summary shows the star. A Safari hunt with `visual_shiny_check` on still does not catch every shiny
it meets: one that is neither its target nor a Safari species the save still needs is left on the
screen for a person, or reset with `"skip_other_shinies"`, as without the option.

**Catching a miss without Spore.** On the Switch, with `visual_shiny_check` on, a miss is caught to
learn the timing from its summary, unless its catch rate is under 50. The catch opens with the
lead's move 1, which must be Spore. For a lead without it, give the action
`"calibration_catch": "throw_only"`: balls from the first turn, so no attack knocks the foe out.

That catch throws up to 10 of the plan's ball (or the `cal_ball_row` one). If none holds, the miss
gives no sample and the next attempt starts.

The option changes only how a miss is caught. A foe that may be shiny is caught by `catch_mode`, so
such a lead also needs `throw_only` there, the default. The run is refused before it starts if
`catch_mode` would use the lead's move 1 on the shiny: `spore_ball`, or `phase1` and `phase2`
without another `status_move`.

It is also refused where the plan says that no miss is caught this way: with `visual_shiny_check`
off, in the Safari Zone, and on mGBA without `keep_plain`. A plan that names no `frame_model` is
not refused on mGBA; the option then does nothing.

**On the Switch.** A plan that names no `frame_model` or `seeds` takes the backend's: on the
Switch, `Frlg_rng.Rng_timings.switch` (two advances a frame, as the C++ counts) and
`rng_seeds_switch_fr_eng.json`, plus the console's offsets from `switch_rng_calibration.json` in
the local FRLG config directory: its boot offset and seed shift, and its `wild` in-game offset.

Gift and static RNG runs keep in-game offsets of their own on the same console, so a Sweet Scent
miss corrects only the wild one.

The console is the one the run drives (`--console ID`, or the
console in `consoles.json` whose controller board `--serial` is); a Switch run on an unconfigured
board is refused before any button.

With `visual_shiny_check` (on by default on the Switch with a
catch policy) a miss is caught with the plan's ball (or the `cal_ball_row` one), its Summary stats
give the seed and advance it really hit, and the console's offsets are refined before the next reset
(`Frlg_rng.Rolling_calibrator`), as the C++ calibrates. With `keep_plain`, a miss that ends the
action is calibrated on the same way but not reset, so Rare Candies used on it stay used.

**Next.** Switch plans for this program's own Ekans checkpoint. More species, toward the National
Pokédex, are [Dex Collection](dex_collection.md)'s.
