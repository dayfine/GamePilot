# Dex Collection

Catches wild Pokemon your Pokedex has not caught yet, toward the 60 Professor Oak asks for before
he gives you the National Pokedex, and every catch is shiny: each one is timed with the wild RNG
of [Wild RNG](wild_rng.md), so the Pokemon Sweet Scent brings out is a shiny one chosen in
advance.

Each checkpoint flies to the target town, walks to the encounter spot or prize counter, saves,
restarts at the timed moment (using Sweet Scent in grass or on water, a registered Super Rod on
shore, a Celadon Game Corner prize claim, or the Poké Flute for Route 12's Snorlax), verifies the
shiny star on Summary, saves, deposits the shiny in the Pokemon Center PC, and heals at the nurse.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save anywhere outdoors in Kanto: 01 flies to Indigo Plateau for Ultra Balls and ends outside its
  Center; each catch starts and ends outdoors.
- Bring ¥24,000 for 20 Ultra Balls at the Indigo Plateau's Pokemon Center.
- The party's last Pokemon must know Sweet Scent, the game's sound must be Mono and its button
  mode Help, as [Wild RNG](wild_rng.md) says. Supply your trainer ID and secret ID via
  `--options tid=N --options sid=N`, `GAMEPILOT_FRLG_TID` / `GAMEPILOT_FRLG_SID`, or
  `trainer_ids.json` in your local FRLG config directory.
- 02 starts with a full party and stores one member to make room; from then on each catch joins
  as the sixth member, is checked for the shiny star and goes to the PC.
- `07b-shiny-snorlax` wakes Route 12's sleeping Snorlax with the Poké Flute, timed by the static
  RNG ([Static RNG](static_rng.md)'s `poke_flute` trigger), so it needs the Poké Flute, Route 12's
  Snorlax still asleep, and Blastoise in the party to beat the fishermen on the way. It is timed
  for the Switch only, and Route 16's Snorlax is left asleep as a spare.
- The shiny Snorlax is caught with Spore and False Swipe (Phase 1): the Spore Parasect in slot 1
  and a False Swipe user in slot 2, each with that move first.
- `08-shiny-shellder` requires the Super Rod registered on Select, and `09-shiny-scyther` requires
  5,500 Game Corner coins.
- `10-shiny-paras` keeps its catch in the party (it becomes the Spore catcher of
  [Catcher Prep](catcher_prep.md)'s `02-train-catchers`), so it needs a free party slot; it
  ends outside Route 4's Center, where that checkpoint starts. It is timed for the Switch only.

<!-- generated:needs -->
- blastoise in the party (party_swap)
- parasect in the party (party_swap)
- a member holds no Mail (pc_deposit)
- a member knows fly (fly)
- a member knows surf (surf)
- the thunder badge (fly)
- the soul badge (surf)
- money at least ¥24000 (all the purchases)
- poke-flute at least x1 (static_rng)
- poke-ball at least x63 (wild_rng)
- luxury-ball at least x52 (static_rng)
- super-repel at least x1 (use_item)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `ball` | poke-ball \| great-ball \| ultra-ball \| luxury-ball | optional | the ball to throw (overrides each catch plan's default) |
| `balls` | 1 to 999 | optional | max balls to throw per catch attempt (overrides plan default) |
| `catch_mode` | throw_only \| phase1 \| phase2 \| spore_ball | optional | wild catch strategy (overrides each plan's catch_mode) |
| `cal_ball_row` | 0 to 20 | optional | 0-based Poké Balls pocket row for non-shiny calibration catches (default 0; e.g. 1 for Master Ball) |
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (overrides plan default) |
| `target` | everything \| missing-on-dex \| version-exclusive \| version-exclusive-uncaught \| specific-list | default `everything` | which species to catch (everything and missing-on-dex skip species recorded in local dex_progress.json) |
| `species` | text | optional | comma-separated species slugs for target=specific-list (e.g. ekans,voltorb) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.dex_collection --from 01-ultra-balls --to 10-shiny-paras --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.dex_collection --from 01-ultra-balls --to 10-shiny-paras --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.dex_collection --from 01-ultra-balls --to 10-shiny-paras
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-ultra-balls | From anywhere outdoors: Ultra Balls at Indigo Plateau, healed, outdoors |
| 02-shiny-voltorb | From anywhere outdoors: a shiny Voltorb in Route 10's grass by the wild RNG, stored in the PC, back to the nurse |
| 03-shiny-drowzee | From anywhere outdoors: a shiny Drowzee in Route 11's grass by the wild RNG, stored in the PC, back to the nurse |
| 04-shiny-ekans | From anywhere outdoors: a shiny Ekans in Route 10's grass by the wild RNG, stored in the PC, back to the nurse |
| 05-shiny-growlithe | From anywhere outdoors: shiny Growlithe in Route 7 grass, deposited and healed |
| 06-shiny-oddish | From anywhere outdoors: shiny Oddish in Route 7 grass, deposited and healed |
| 07-shiny-psyduck | From anywhere outdoors: shiny Psyduck surfing in Viridian City pond, deposited and healed |
| 07b-shiny-snorlax | From anywhere outdoors: Route 12's sleeping Snorlax woken by the Poke Flute, a shiny by the static RNG, stored in the PC, healed, out on Route 12 |
| 08-shiny-shellder | From anywhere outdoors: shiny Shellder with Super Rod on Vermilion City shore, deposited and healed |
| 09-shiny-scyther | From anywhere outdoors: shiny Scyther prize at Celadon Game Corner, deposited |
| 10-shiny-paras | From anywhere outdoors: a shiny Paras in Mt. Moon B1F by the wild RNG, kept in the party, healed at Route 4's Center |

<!-- plans: 9e1cc6a37e2c -->
<!-- /generated -->


## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-ultra-balls | a member knows fly (fly); the thunder badge (fly); money at least ¥24000 (mart); at the start, anywhere outdoors where Fly works |
| 02-shiny-voltorb | a member holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); ultra-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 03-shiny-drowzee | a member knows fly (fly); the thunder badge (fly); ultra-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 04-shiny-ekans | a member knows fly (fly); the thunder badge (fly); ultra-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 05-shiny-growlithe | a member knows fly (fly); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 06-shiny-oddish | a member knows fly (fly); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 07-shiny-psyduck | a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 07b-shiny-snorlax | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); the thunder badge (fly); poke-flute at least x1 (static_rng); luxury-ball at least x22 (static_rng); at the start, anywhere outdoors where Fly works |
| 08-shiny-shellder | a member knows fly (fly); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 09-shiny-scyther | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 10-shiny-paras | a member knows fly (fly); the thunder badge (fly); luxury-ball at least x30 (wild_rng); super-repel at least x1 (use_item); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## Known limits

- `02-shiny-voltorb`, `03-shiny-drowzee` and `04-shiny-ekans` are mGBA only: their plans name
  the mGBA seed table and frame model, with a `seed_shift` measured for each grass save of the
  Sevii story's end save. Started from another save, they miss: the checkpoint fails before
  saving (`wild_rng_not_shiny`). The other catches take their timing from the backend and run on
  both (below).
- Power Plant Electabuzz requires Surf navigation across Route 10 water tiles, which the overworld
  router does not plan through yet.
- A catch started where its Fly lands (outside that route's Center) fails at once: Fly to the town
  the player stands in lands where it took off, which the fly action takes for no landing. The
  order of the checkpoints never flies twice in a row to one town.
- A catch already recorded in local progress (`dex_progress.json` under `GAMEPILOT_FRLG_CONFIG`,
  defaulting to `~/.local/share/gamepilot/frlg`) is skipped under `target=everything`,
  `target=missing-on-dex`, and `target=version-exclusive-uncaught`. Use `target=version-exclusive`
  or `target=specific-list --options species=...` to target specific species regardless of local
  progress.
- Ball choice (`--options ball=...` and `--options balls=...`) overrides the ball thrown during
  catches; `01-ultra-balls` still buys Ultra Balls at Indigo Plateau (start from `02-shiny-voltorb`
  if you bring your own Poké Balls or Great Balls). When a plan omits `balls`, pre-flight computes
  the required ball count from Gen 3 catch-rate math (see [Capture Ball Budget](../../frlg/ball-count.md)).
- It never weakens a Pokemon before throwing: Ultra Balls catch these three often enough at full HP.
  Snorlax (catch rate 25) is the exception: Spore and False Swipe first.
- A non-shiny Snorlax is caught only to calibrate the console and is never saved: the run resets
  to the save in front of it, so its one encounter is never spent on a miss. On a save where Route
  12's Snorlax is already gone, `07b-shiny-snorlax` fails at its encounter with no catch saved.

## How it works

The first slice of the collector in `docs/roadmap/frlg-dex-exclusives.md` (issue #15, step 5),
every catch shiny (issue #14), toward the 60 caught the National Pokedex needs (Sevii checkpoint 07,
`docs/roadmap/frlg-sevii-islands.md`).

Each catch is the `wild_rng` action ([Wild RNG](wild_rng.md)) on the seed table
`src/games/pokemon/frlg/assets/rng_seeds_mgba_sevii_save.json`, measured on mGBA from the Sevii story's
end save, plus the plan's `seed_shift`. On mGBA the seed a title-screen press gives depends a
little on the save the game boots from: by where the last save left the flash sectors (the save
count modulo 14), the boot ends 0, 4, 8 or 12 timer counts later, and every seed moves with it.

Each catch saves twice (in the grass, then the catch), so in this chain the grass saves are the
save file's 139th, 141st and 143rd, which add 8, 4 and 4. Each offset was measured from the
checkpoint's own state before the reset: the seed a press 1801 frames after the reset gives,
against the table's.

**On the Switch.** A catch plan that names no `frame_model` or `seeds` takes the backend's: the
Switch frame model (`Frlg_rng.Rng_timings.switch`) and the seed table
`rng_seeds_switch_fr_eng.json`. The reset closes the GBA app from HOME, starts it again and
presses A on the title at the target's seed. Each console's timing offsets (`boot_offset_ms`,
`seed_shift`, `ingame_offset`) live in `switch_rng_calibration.json` in the local FRLG config.

They are keyed by the console the run drives: the one `--console ID` names (or the console in
`consoles.json` whose controller board `--serial` is). A Switch run with an RNG checkpoint on an
unconfigured board is refused before any button: pass `--console ID`.

With a catch policy (`--options catch_mode=...`) the Switch checks the battle intro for the
shiny sparkle (`Frlg_readers.Shiny_encounter_detector`). On a miss it catches the Pokémon with
the ball on `cal_ball_row` (`--options cal_ball_row=1` for Master Balls), reads its Summary to
find the seed and advance it really hit, refines the console's offsets
(`Frlg_rng.Rolling_calibrator`) and resets without saving.

Shiny Growlithe and Oddish were caught this way on console B (2026-11-27, `--options
ball=luxury-ball balls=30 catch_mode=spore_ball cal_ball_row=1 attempts=25`).

The waits can still land a few advances off the target: the overworld's RNG does not advance
exactly once a frame (Route 11's walkers draw on it too). So a plan also holds the fork's
`ingame_offset` calibration, found by replaying its presses on the grass save with an RNG trace in
the lab: -1 for Voltorb, -3 for Drowzee, +1 for Ekans.

The plain catches of the first version of this program (catch whatever the Pokedex lacks, run
from the rest) are gone: every catch toward the 60 is to be shiny.

**Next.**

- More grass routes, one checkpoint each from a Center with its map in PokemonSimulation: Route 22
  (Mankey), Routes 24 and 25 (Weedle, Caterpie), Route 8 (Meowth, Growlithe; behind a Cut tree),
  Routes 12 to 15 (Venonat, Ditto). Each needs its `seed_shift` and `ingame_offset` measured.
- A seed calibration from a miss, as the fork calibrates, so a plan needs no measured offsets.
- A `caught` precondition (the Trainer Card's count), so Sevii 07 can require 60.
