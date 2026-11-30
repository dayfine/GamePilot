# Static Legendary RNG

Hunts shiny static legendaries in Pokémon Brilliant Diamond and Shining Pearl using eye-blink RNG
manipulation (Workflow A): quiet-room `0PK` pedestal player-blink seed recovery, slate insertion,
in-chamber `1PK` re-identification, timed encounter triggers, and visual shiny detection.

**Expect about an hour per shiny, with a long tail:**

- Each advance is shiny 1 time in 4096, so about 60 % of seeds have no shiny below the
  2500-advance cap; the program resets those after the roughly 6-minute seed read.
- A seed with a shiny waits for it (half an hour at most) and hits it about two times in three.
- On average that is about 4 seeds and 51 minutes per shiny (the timing study in
  `docs/design/BDSP-Static-Legendary-RNG.md`, section 10), but runs of 8 or more empty seeds,
  an hour and more with no shot, are not rare.
- These are simulated from console A's measured times, not yet a tally of finished hunts. We
  found no published average for the blink method to compare with; community guides only call
  the Ramanas Park rooms quiet, the easiest static targets to start with.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Save in front of the **empty Ramanas Park pedestal** (before inserting the slate), facing South
  toward the camera, with the required slate in your Bag and a **Bike** registered on the `+`
  wheel's Right slot (used to pop up Rowan's dialog and freeze idle head fidgets).
- Stock Poké Balls and status or False Swipe support in your party so you can catch the shiny
  once the program stops on the battle screen.
- No eye template to prepare: the program cuts the player's open-eye template itself at the start,
  for any room and any player look (see What happens). To use a hand-cut crop instead, point
  `GAMEPILOT_BDSP_PLAYER_EYE_PNG` (pedestal) or `GAMEPILOT_BDSP_CHAMBER_EYE_PNG` (Mystery Space) at
  a PNG; `src/games/pokemon/bdsp/assets/player_eye.png` is one cut on console A in Groudon's room.
- A given crop is searched for in the same large box and must score 0.8 there; if it stays under
  0.8 for 15 s the run stops and asks whether the player is at the tablet facing south.
- Start with the game already loaded at the saved empty pedestal.

## Options

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | kyogre \| groudon \| rayquaza \| ho-oh \| lugia \| mewtwo \| regirock \| regice \| registeel \| articuno \| zapdos \| moltres \| raikou \| entei \| suicune \| latios \| latias \| dialga \| palkia \| uxie \| azelf \| giratina \| heatran \| regigigas \| darkrai \| arceus \| rotom | default `kyogre` | Static legendary target species slug from Static_targets.all. |
| `shiny` | any \| star \| square \| include_non_shiny | default `any` | Required shiny class: any, star, square, or include_non_shiny (accept non-shiny for calibration). |
| `delay_ms` | -5000 to 5000 | default `200` | Calibration offset in ms added to the timed encounter confirm press. It does not move a trigger_model=continuous confirm; a positive value only opens the cry dialog that much earlier. |
| `advance_offset` | -20 to 20 | default `0` | Signed adjustment to the modeled advances after confirm, from a calibration catch. Added under either trigger_model; the continuous delays are fitted with 0, so a reset-calibrated offset does not carry over. |
| `trigger_model` | reset \| continuous | default `reset` | Timeline the final confirm is counted on: reset (restarted at the cry dialog) or continuous (the chamber timeline kept running from the 1PK anchor). |
| `max_attempts` | 1 to 999 | default `20` | Maximum soft-reset attempts before stopping. |
| `seed_timeout_s` | 60 to 3600 | default `600` | Maximum seconds to wait for 0PK pedestal seed recovery per attempt. |
| `max_advance` | 500 to 3500 | default `2500` | Latest advance a target may lie at. A seed with no matching shiny by then is rejected before the slate and soft-reset, and the in-chamber search (also after the final re-anchor) never plans past it. |
| `start` | current \| reload_save | default `current` | Reload the last in-game save before attempt 1, or use the current view. |
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run bdsp.static_rng --from 01-static-rng --to 01-static-rng --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

Example targeting a shiny Groudon with a calibrated `delay_ms` offset on a Switch console:

```sh
cd src && opam exec -- dune exec -- gamepilot run bdsp.static_rng \
  --watch --console --backend switch --serial /dev/cu.usbmodem... --capture 0 \
  --options target=groudon --options shiny=any --options delay_ms=200
```

For a calibration catch, add `--options shiny=include_non_shiny --no-save-after-pass`.
The program parks at the first classified battle. If it is non-shiny, the log lists
nearby advances with their expected nature and summary stats. Compare a fresh catch's
summary to those rows to measure the signed offset. Use a repeatable offset as
`--options advance_offset=N` (positive when the battle landed on a later advance).

Reset to the pedestal save after recording the stats if you want another calibration attempt.

`--options trigger_model=continuous` aims the final confirm on the chamber timeline that keeps
running from the 1PK anchor through the cry dialog, instead of a timeline restarted when the
dialog opens (`reset`, the default). It needs both ends of the Pokémon blink-phase window to
agree on the advance at the confirm.

When they don't and the target is far enough for the final 1PK re-anchor, the run waits on the
reset model's plan until then.

After the final re-anchor locks, the run keeps watching the player's blinks until 3 seconds
before the cry dialog opens. After each new blink it re-identifies the anchor on the latest 16
blinks and plans the continuous confirm again, keeping the latest plan for the target (a
`Refined 1PK anchor:` line each). The press then comes from an anchor seconds old, not minutes.

If neither a refinement nor the final anchor has a continuous confirm, it triggers on the reset
model, as `trigger_model=reset` would. `Late refinement:` counts the refinements, `Final press on
the <model> model from the <refined|final> anchor ...` names the anchor and model pressed on, and
`Triggering adv=N on the <model> model.` says which one fired. A near target with no continuous confirm still ends with "no target advance"
and a soft reset.

Every attempt logs a `Confirm models` line with the advance at the confirm under
both models; compare it with the battle that came up to tell which model holds. `delay_ms` does
not move a continuous confirm; a positive value only opens the cry dialog that much earlier.

`advance_offset` is still added on top under `continuous`, but the continuous delays (85
advances, 87 for Groudon) are fitted with offset 0, so an offset calibrated on the reset model
does not carry over: pass `advance_offset=0` with `trigger_model=continuous` unless you have
calibrated a continuous offset of your own.

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-static-rng | Hunt a shiny static legendary with eye-blink RNG |

<!-- plans: 0cab37d3f7ce -->
<!-- /generated -->

1. **Eye template (once per run):** Opens the Bike dialog (`+` → `Right`) to freeze idle head
   fidgets, watches one large box around the player (the same in every room) until two blinks
   (usually 10-20 seconds, at most a minute), cuts the open-eye template where they are, then
   watches blinks in a small box around it. The log says where it was cut and how it scored; the
   run folder keeps the frame (`eye_template_pedestal.png`, `eye_template_chamber.png`).
2. **Pedestal seed recovery (`0PK`):** Watches player eye blinks with `Pedestal_seed_finder`
   (`Blink_recovery`, `npcs = 1`) until the 128-bit `Xorshift128` seed is uniquely confirmed
   (~4 minutes / ~45 blinks). The seed is then checked for a matching shiny between advance 400
   and `max_advance` (default 2500; an advance is about a second); a seed with none is
   dropped before the slate and the attempt soft-resets.
3. **Insert slate and enter chamber:** Dismisses the dialog, turns North, inserts the slate, enters
   the Mystery Space, walks up to the legendary, turns South, and re-freezes with the Bike dialog.
4. **In-chamber `1PK` re-identification:** Cuts the chamber's own eye template as in step 1
   (once per run), then tracks player eye blinks via `In_chamber_reidentifier`
   under the 1-player + 1-Pokémon-model timeline to lock the exact advance anchor (~60–90 seconds).
   The chamber's eye is found in the same large box, wherever the room's camera puts it.
5. **Target search and timed trigger:** Dismisses the dialog, turns North to face the legendary,
   searches forward with `Static_rng_trigger` for the earliest reachable shiny advance matching
   `target` and `shiny`, no later than `max_advance`, opens the cry dialog, and fires the final
   confirm press at the exact daemon timestamp via `submit_at`.

   A target more than 180 advances away gets a final 1PK re-anchor first, to remove the clock
   drift of the long wait. It starts 4 minutes before the cry dialog opens and stops 30 seconds
   before it at the latest, keeping the tightest anchor seen by then. One that finds no anchor
   in time loses the attempt, which soft-resets and retries.

   Under `trigger_model=continuous` the watch goes on until 3 seconds before the cry dialog
   opens, refining the anchor on the latest blinks (the page shows `Refining 1PK anchor`).

   If the final anchor puts the target out of reach, the next one is planned, still no later
   than `max_advance`; with none left the attempt misses and soft-resets.
6. **Visual shiny detection and retry:** Watches battle-dialog timing with
   `Shiny_encounter_detector` (waiting through weather banners such as Drizzle and Drought). On a
   shiny, stops immediately on the battle screen; on a miss, soft-resets via Switch HOME back to
   the saved empty pedestal and retries.

   The run folder keeps a shiny's frame for good (`kept-shiny-<species>-encounter-1.png`, listed
   in run.json's `kept_frames`): the disk cleanup never deletes that folder.

## When it stops

- **Shiny found:** Stops as soon as the battle menu appears with a shiny wild-animation timing
  verdict, leaving the Switch on the battle screen ready for you to catch the Pokémon.
- **Exhausted:** Stops after `max_attempts` soft-reset cycles without a confirmed shiny (or if a
  Switch HOME soft-reset fails), printing the last miss reason.
- **No eye template:** Stops at once, without a soft reset, when no template could be cut: fewer
  than two blinks in a minute, "blinks" off the 1.017 s tick (something else moving near the eye),
  or no window that scores 0.9 on the open eye and dips on every blink. The message says which;
  check that the player faces the camera with the Bike dialog open, or give a hand-cut crop.

## Known limits

- Detection is visual-only (battle-dialog timing without audio), so it confirms shininess without
  distinguishing star vs. square sparkles on screen; use `--options shiny=star` or `square` to
  filter the RNG search itself.
- Live `delay_ms` calibration varies slightly by capture card and console latency; tune
  `--options delay_ms=<ms>` if encounters consistently land a few advances early or late.

## How it works

Eye templates are cut by `Bdsp_static_rng.Eye_template_capture`: `Bdsp_readers.Eye_blink_sites`
finds where the large box blinks, `Bdsp_readers.Eye_template_cut` cuts there (daemon probe
`core.gray_pixels@1`). Anything else moving in the box is refused by the same checks (off the
1.017 s tick, or not eye-like). The wire log keeps every frame of the box, for test clips
(`dev/reader_fixtures/eye_capture_clip.py`).

The program orchestrates `Bdsp_static_rng.Pedestal_seed_finder`, `Bdsp_blink_rng.In_chamber_reidentifier`,
`Bdsp_blink_rng.Static_rng_trigger`, and `Bdsp_readers.Shiny_encounter_detector` through
`Bdsp_static_rng.Static_rng_workflow`. See `docs/design/BDSP-Static-Legendary-RNG.md` for the
`0PK -> 1PK` timeline math and calibration procedure.
