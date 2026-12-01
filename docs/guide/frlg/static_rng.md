# Static RNG

Catches a shiny static overworld Pokémon (such as Zapdos, Articuno, Moltres, Mewtwo, Electrode, or
Snorlax), or claims a shiny gift Pokémon (Hitmonchan or Hitmonlee, a revived fossil, Lapras,
Eevee), by timing the game's random numbers. `--options target=<species>` picks which; the options table below lists every target. Without
it, each checkpoint takes its plan's species: Zapdos for `01-static-rng`, Hitmonchan for
`02-gift-rng`.

**Static encounters** (checkpoint `01-static-rng`): on each attempt, it resets the game, presses A
on the title screen to land on a known initial seed, holds the Start menu open for the remaining
in-game wait so overworld boulders do not add extra RNG advances, closes the menu, and talks to the
static Pokémon.

A sleeping Snorlax (Route 12 or Route 16) is woken instead with the Poké Flute (`target=snorlax`
picks it): the attempt talks to Snorlax, answers YES to the flute and times the press on "woke up!"
that starts the battle, with no Start menu hold. Its in-game wait is at least 16 seconds, so its
advances start higher than a plain static's.

**Gifts** (checkpoint `02-gift-rng`): on each attempt, it resets the game the same way, then goes
through the gift's dialog and times its last A, the one the game makes the Pokémon on: YES on "You
want the piston-punching HITMONCHAN?" at the Dojo ball, or the A that closes "Your fossil is back
to life!" at the Cinnabar Lab scientist. It declines the nickname and checks the Summary's shiny
star; a gift that is not shiny is never saved: the next attempt resets past it.

Each checkpoint runs only its own kind of target: `02-gift-rng` with `target=zapdos`, or
`01-static-rng` with `target=hitmonchan`, fails at its first event, before any reset, with
`bad_args` naming the checkpoint to run. Run one checkpoint at a time (`--from` and `--to` the
same), as the commands below do.

For an encounter, it checks the battle intro visually to reset immediately on a non-shiny miss,
catches the shiny using the Phase 1 catch policy, confirms the shiny star on Summary, and saves
the game. The run folder keeps the shiny's frames for good, at the intro's verdict and on the Summary
(`kept-shiny-<species>-encounter-1.png`, `-summary-1.png`, listed in run.json's `kept_frames`).

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Save with at least one free party slot and your game options set to **Mono** sound and **Help**
button mode, standing where the target needs you:

- **A static encounter:** directly facing the static overworld Pokémon. Stock the Poké Ball you
  want to throw (default `luxury-ball`, up to 99 per attempt) and a Phase 1 catching party (status
  setter, False Swipe / chip support, and wall).
- **Hitmonchan or Hitmonlee** (Saffron City Dojo, after beating the Karate Master): directly facing
  the Poké Ball of the one you want, on the table at the back of the Dojo. The Dojo gives only one:
  taking Hitmonlee first removes the Hitmonchan ball (and the other way round), so a save past
  either gift has none left.
- **Omanyte** (Cinnabar Lab, the back room on the right): hand the Helix Fossil to the scientist,
  leave the room and come back (the fossil is revived only once you have left), then save standing
  facing the scientist without talking to him. Kabuto (Dome Fossil) and Aerodactyl (Old Amber)
  start the same way.
- **Lapras** (Silph Co. 7F, after beating Giovanni) and **Eevee** (Celadon Condominiums roof room):
  facing the Silph employee or the Eevee ball.

A gift needs no Poké Balls.

For a static encounter, bring two Full Heals: before the first reset the checkpoint uses one on party slot 1 (the status
setter and wall) and one on slot 2 (the False Swipe user), then saves, so a poisoned member does
not faint mid-catch. GamePilot reads no party status yet, so both are always tried; the game keeps
a Full Heal that has no effect.

Give your trainer ID (TID) and secret ID (SID) via `--options tid=N --options sid=N`, or set
`GAMEPILOT_FRLG_TID` and `GAMEPILOT_FRLG_SID`, or store `{"tid": N, "sid": N}` in
`trainer_ids.json` under the local FRLG config directory (`GAMEPILOT_FRLG_CONFIG`, defaulting to
`~/.local/share/gamepilot/frlg`). `--options` overrides the environment variables, which override
`trainer_ids.json`.

<!-- generated:needs -->
- 2 free party slots (joining: zapdos in 01-static-rng, hitmonchan in 02-gift-rng)
- full-heal at least x2 (use_item)
- luxury-ball at least x99 (static_rng)
<!-- /generated -->

## Running it

On the Switch (console B, FireRed in the GBA app), from the save above:

```sh
# Hitmonchan, facing its ball in the Saffron Dojo
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 02-gift-rng --to 02-gift-rng --options target=hitmonchan --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 02-gift-rng --to 02-gift-rng --options target=hitmonchan

# Omanyte, facing the Cinnabar Lab scientist after the fossil is revived
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 02-gift-rng --to 02-gift-rng --options target=omanyte --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 02-gift-rng --to 02-gift-rng --options target=omanyte

# a static encounter, e.g. Articuno
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 01-static-rng --options target=articuno
```

Up to 25 attempts each (`"attempts"` in the plan). The generated commands below run both
checkpoints: with a `target`, the other checkpoint stops on `bad_args`; without one, they catch
Zapdos and then claim Hitmonchan. Prefer the single-checkpoint commands above.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | articuno \| zapdos \| moltres \| mewtwo \| electrode \| snorlax \| hitmonchan \| hitmonlee \| omanyte \| kabuto \| aerodactyl \| lapras \| eevee | optional | the static encounter (checkpoint 01-static-rng, default zapdos) or gift (checkpoint 02-gift-rng, default hitmonchan) to time for a shiny |
| `ball` | poke-ball \| great-ball \| ultra-ball \| luxury-ball | default `luxury-ball` | the ball to throw when catching the shiny static encounter |
| `balls` | 1 to 999 | default `99` | max balls to throw per catch attempt |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.static_rng --from 01-static-rng --to 02-gift-rng --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 02-gift-rng --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 02-gift-rng
```
<!-- /generated -->

## Manual capture

The default plan uses automated battle catch. For a rare encounter you want
to handle yourself, copy the checkpoint to a separate plan folder and set
`"park_on_shiny": true` in the `static_rng` action, keeping
`"visual_shiny_check": true`.

Run the custom folder with `gamepilot run --plan-dir DIR --console ID --mode
testing --no-save-after-pass`, so the runner does not save over your battle.
When the intro confirms a shiny, the action leaves you at turn 1. You can then
catch it, check the Summary star, and save manually.

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-static-rng | In front of a static overworld Pokemon: hard reset timed for a shiny Method 1 encounter, visual shiny check, catch, summary star check |
| 02-gift-rng | Facing a gift Pokemon (a Dojo ball, the fossil scientist): hard reset timed for a shiny Method 1 gift, summary star check |

<!-- plans: 498e31f6957a -->
<!-- /generated -->

1. **Target search:** Reads the seed table (`rng_seeds_mgba_sevii_save.json`), applies any
   persisted Switch per-console calibration when running on the Switch, and finds the earliest
   shiny Method 1 advance between 900 and 4000 for your TID and SID.
2. **Timed reset and encounter:** Hard-resets, presses A on the title screen at the target seed
   delay, loads the save, opens the Start menu to freeze overworld RNG while waiting out the
   in-game delay, closes the menu, and presses A to trigger the encounter.
3. **Visual shiny check and catch:** Watches the battle-intro timing with
   `Shiny_encounter_detector`. On a visual miss, resets immediately without throwing balls (up to
   25 attempts). On a shiny, runs the Phase 1 catch policy and confirms the shiny star on the
   caught Pokémon's Summary screen. The runner then saves the game (`--no-save-after-pass`
   skips it).

A gift's attempt is the same search (in the Switch's seed table on the Switch) with the gift
dialog's own in-game timing, then the timed dialog, B past the nickname, and the Summary's star
on the new party member: a shiny passes (the runner saves it), a miss corrects the console's `gift` offsets from the
Summary's nature and IVs and resets (up to 25 attempts).

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-static-rng | full-heal at least x2 (use_item); luxury-ball at least x99 (static_rng) |
| 02-gift-rng |  |
<!-- /generated -->

- **Shiny caught and saved:** Succeeds once the catch is confirmed shiny on Summary; the runner
  then saves it.
- **Attempts exhausted or catch paused:** Fails before saving (`static_rng_not_shiny_intro`,
  `static_rng_not_shiny`, or `static_rng_catch_paused`), leaving your original save intact.
- **Gift not shiny after every attempt:** Fails before saving (`gift_rng_not_shiny`, or
  `gift_rng_claim_failed` when the dialog did not settle back); the save still faces the gift.

## Known limits

- Detection during battle is visual-only (intro timing without audio), so a false positive is
  caught by the Summary shiny-star check before saving.
- On Switch, console boot and in-game timing offsets depend on your console's calibration entry,
  the one of the console the run drives (`--console ID`); a run whose console is not configured
  is refused before any button. Run calibration if attempts consistently miss the target seed or
  advance.
- The boot offset is the console's; the in-game offset is kept per trigger (`static_talk`,
  `static_poke_flute`, and `gift` for every gift), since a Poké Flute tune lands the advances far
  from a talk. A trigger that has learned none starts from 0 and corrects it on its first miss.
- Plan-level parameters (`trigger`, `attempts`, `catch_mode`, `boot_offset_ms`, `ingame_offset`,
  `visual_shiny_check`) are configured in the plans; `--options` sets `target`, `ball`, `balls`,
  `tid`, and `sid`. A plan's `species` is its checkpoint's target when `--options target` is not
  given.
- The gift dialogs' presses and fixed durations are the fork's
  (`PokemonFRLG_BlindNavigation.cpp`), with GamePilot's 5 s recap lead and a 2 s floor before the
  timed A. They have not yet been run on a console here.
- All gifts share the console's `gift` in-game offset with the Game Corner prizes, so the first
  attempts of a new gift may miss while the rolling calibration moves it.
- Lapras's count of dialog pages is the one for every language but French.

## How it works

Uses the `static_rng` game action (`src/games/pokemon/frlg/actions/lib/rng/static_rng.ml`), ported
from PA/CC's `PokemonFRLG_StaticRng` and `PokemonFRLG_BlindNavigation`, followed by `save_game`.
The gift checkpoint uses the `gift_rng` action (`gift_rng.ml`) with the dialog of
`gift_dialog.ml`, ported from the fork's gift collections in `PokemonFRLG_BlindNavigation.cpp`.

`static_targets.ml` holds the targets table: each species, where it is, and whether it is an
encounter (and its trigger) or a gift (and its dialog). Both plans name `"species_option":
"target"`, which makes their action read the species from the option.
