# Static RNG

Catches a shiny static overworld Pokémon (such as Zapdos, Articuno, Moltres, Mewtwo, Electrode,
Snorlax, Ho-Oh, Lugia or Deoxys) by timing the game's random numbers. `--options target=<species>` picks which; the
options table below lists every target. Without it, the plan's species is caught: Zapdos. Gift
Pokémon (Hitmonchan, a revived fossil, Lapras, Eevee, the Game Corner prizes) are claimed by
[Gift RNG](gift_rng.md).

On each attempt, it resets the game, presses A on the title screen to land on a known initial
seed, holds the Start menu open for the remaining in-game wait so overworld boulders do not add
extra RNG advances, closes the menu, and talks to the static Pokémon.

A sleeping Snorlax (Route 12 or Route 16) is woken instead with the Poké Flute (`target=snorlax`
picks it): the attempt talks to Snorlax, answers YES to the flute and times the press on "woke up!"
that starts the battle, with no Start menu hold. Its in-game wait is at least 16 seconds, so its
advances start higher than a plain static's.

Ho-Oh (Navel Rock's summit) starts when the player steps onto the tile in front of it, so its
attempt holds no Start menu: it waits out the in-game delay where it stands, one tile south, and
steps up. Lugia (Navel Rock's base) and Deoxys (Birth Island) are talked to like the birds. These
targets need the MysticTicket or AuroraTicket: the Seagallop from Vermilion sails there.

Mewtwo (Cerulean Cave B1F) makes its battle only on the A after its cry line, so its attempt
holds no Start menu either: it talks to Mewtwo at once, waits out the in-game delay on the cry
line and times that A.

It checks the battle intro visually. On mGBA a non-shiny miss is reset at once; on the Switch it is
first caught to measure its timing, unless the plan sets `"catch_misses": false`. The program
catches the shiny using the Phase 1 catch policy, confirms the shiny star on Summary, and saves
the game. The run folder keeps the shiny's frames for good, at the intro's verdict and on the Summary
(`kept-shiny-<species>-encounter-1.png`, `-summary-1.png`, listed in run.json's `kept_frames`).

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Save with at least one free party slot and your game options set to **Mono** sound and **Help**
button mode, directly facing the static overworld Pokémon. Stock the Poké Ball you want to throw
(default `luxury-ball`, up to 99 per attempt) and a Phase 1 catching party (status setter, False
Swipe / chip support, and wall).

Bring two Full Heals: before the first reset the checkpoint uses one on party slot 1 (the status
setter and wall) and one on slot 2 (the False Swipe user), then saves, so a poisoned member does
not faint mid-catch. GamePilot reads no party status yet, so both are always tried; the game keeps
a Full Heal that has no effect.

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

<!-- generated:needs -->
- 1 free party slot (joining: zapdos in 01-static-rng)
- full-heal at least x2 (heal_party)
- hyper-potion at least x2 (heal_party)
- luxury-ball at least x99 (static_rng)
<!-- /generated -->

## Running it

On the Switch (console B, FireRed in the GBA app), from the save above, e.g. Articuno:

```sh
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 01-static-rng --options target=articuno --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 01-static-rng --options target=articuno
```

Up to 25 attempts, unless `--options attempts=N` or the plan says otherwise.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | articuno \| zapdos \| moltres \| mewtwo \| electrode \| ho-oh \| lugia \| deoxys \| snorlax | optional | the static encounter to time for a shiny (default zapdos, the plan's) |
| `ball` | poke-ball \| great-ball \| ultra-ball \| luxury-ball | default `luxury-ball` | the ball to throw when catching the shiny static encounter |
| `balls` | 1 to 999 | default `99` | max balls to throw per catch attempt |
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (default: the plan's, or 25) |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back, except for a catch kept by keep_plain (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.static_rng --from 01-static-rng --to 01-static-rng --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 01-static-rng --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.static_rng --from 01-static-rng --to 01-static-rng
```
<!-- /generated -->

## Faster attempts on a calibrated console

On the Switch each miss is caught to measure its timing, which takes most of an attempt. Once the
misses land within a frame or two of their targets, `"catch_misses": false` in the `static_rng`
action resets on a miss at once and times another target. It needs `visual_shiny_check`, which is
what tells a miss from a shiny; the plan is refused without it.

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

<!-- plans: ca8d9cd17e01 -->
<!-- /generated -->

1. **Target search:** Reads the seed table (the Switch's on the Switch, mGBA's on mGBA), applies any
   persisted Switch per-console calibration when running on the Switch, and finds the earliest
   shiny Method 1 advance between 900 and 4000 for your TID and SID.
2. **Timed reset and encounter:** Hard-resets, presses A on the title screen at the target seed
   delay, loads the save, opens the Start menu to freeze overworld RNG while waiting out the
   in-game delay, closes the menu, and presses A to trigger the encounter.
3. **Visual shiny check and catch:** Watches the battle-intro timing with
   `Shiny_encounter_detector`, up to 25 attempts (`--options attempts=N` changes it). A shiny is
   caught with the Phase 1 catch policy, its star confirmed on the Summary screen, and the
   runner saves the game (`--no-save-after-pass` skips it).
4. **A miss:** Reset without throwing balls on mGBA, and on the Switch with
   `"catch_misses": false`; by default the Switch catches it first for its timing.

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-static-rng | full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng) |
<!-- /generated -->

- **Shiny caught and saved:** Succeeds once the catch is confirmed shiny on Summary; the runner
  then saves it.
- **A shiny gone with its battle**, with `visual_shiny_check` on: it fled, fainted, or the whole
  party did. The next attempt resets and times the same shiny again.
- **A shiny still on the screen** is never reset away when `visual_shiny_check` is on. The battle
  goes on past the plan's `balls` and turn limits and the checkpoint's time limit, while the bag has
  balls. With no ball left, no healthy Pokémon to send in, a screen the catch does not know or a
  step that failed, the game is suspended on HOME with the shiny on the screen. The run ends as
  `needs_takeover` with no retry, and the log says why.
- **Two exceptions:** `park_on_shiny` resets an intro it cannot read. Without `visual_shiny_check`
  (off by default on mGBA) the intro is not read: the plan's limits apply, and a failed catch is
  tried again from the save.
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
- **No ball:** The run does not start without the ball the plan names (`no_ball`). If that ball
  runs out during a shiny's battle, an Ultra, Great or Poké Ball is thrown instead, with
  `visual_shiny_check` on or a `catch_mode` other than `throw_only`.
- **Attempts exhausted or catch paused:** Fails before saving (`static_rng_not_shiny_intro`,
  `static_rng_not_shiny`, `static_rng_shiny_lost` or `static_rng_catch_paused`), leaving your
  original save intact.

## Known limits

- Detection during battle is visual-only (intro timing without audio), so a false positive is
  caught by the Summary shiny-star check before saving.
- On Switch, console boot and in-game timing offsets depend on your console's calibration entry,
  the one of the console the run drives (`--console ID`); a run whose console is not configured
  is refused before any button. Run calibration if attempts consistently miss the target seed or
  advance.
- The boot offset is the console's; the in-game offset is kept per trigger (`static_talk`,
  `static_poke_flute`, `static_walk_up`, `static_talk_then_a`), since a Poké Flute tune, a step
  or Mewtwo's cry line lands the advances far from a talk. A trigger that
  has learned none starts from 0 and corrects it on its first miss.
- Plan-level parameters (`trigger`, `catch_mode`, `status_move`, `wall_slot`, `medicines`,
  `boot_offset_ms`, `ingame_offset`, `visual_shiny_check`, `catch_misses`) are configured in the plans; `--options`
  sets `target`, `ball`, `balls`, `attempts`, `tid`, and `sid`. The plan's `species` is the target when
  `--options target` is not given.
- `status_move` (1-4, default 1: Spore) is the sleeper's move in `phase1` and `phase2`: Stun Spore
  against a foe that would knock the sleeper out on a second switch-in, as paralysis lasts.
- `wall_slot` (1-6, `phase1`, or with `chipper`) names a tank the False Swiper retreats to before
  balls; it is also the first sent in after a faint.
- `chipper` (with `wall_slot`; `phase1`, or `throw_only`, where it chips the misses too) chips with
  the wall's own moves, worked out from Gen 3 damage: a move whose critical hit cannot knock the
  foe out while one has PP, else a risky one whose knock-out chance is at most `ko_risk` (default
  0.05) a hit, until the battle's chances add up to `ko_budget` (default 0.03).
- `medicines` (`phase1` only; default `["full-restore", "max-potion"]`) are the Bag medicines the
  member on the field takes at half HP or below, tried in order and found by name in the Items
  pocket. The log names each one used and how many are left; once none is left the catch goes on
  without. `[]` heals not at all. Revives are not used.

## How it works

Uses the `static_rng` game action (`src/games/pokemon/frlg/actions/lib/rng/static_rng.ml`), ported
from PA/CC's `PokemonFRLG_StaticRng` and `PokemonFRLG_BlindNavigation`; the runner saves after a
pass.

`static_targets.ml` holds the targets table: each species, where it is, and the trigger that
starts it. The plan names `"species_option": "target"`, which makes its action read the species
from the option.
