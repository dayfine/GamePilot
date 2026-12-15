# BDSP static legendary RNG

Status: **design; the method below is not yet tested on the console** (2026-11-29). This page says
how GamePilot gets a chosen (usually shiny) static legendary in BDSP from player eye blinks, and
holds the per-target facts: where to save, the timeline settings and the final-A delay. The
[roadmap](../../roadmap/bdsp-legendary-rng.md) tracks the work for
[issue #18](https://github.com/dayfine/GamePilot/issues/18).
[Issue #406](https://github.com/dayfine/GamePilot/issues/406) tracks making the code match this
page; [section 7](#7-how-the-code-differs-today) lists the gaps.

The method is the community one: Project_Xs (Lincoln-LM's English fork of niart120's tool), as
documented in its README and demonstrated in Papa Jefé's video, with delays from the community FAQ
and delay document. [Section 8](#8-sources) lists the sources and the short names used below. The
first design came from the fork ([dayfine/Arduino-Source#782](https://github.com/dayfine/Arduino-Source/pull/782),
closed); [section 9](#9-history-the-forks-design) keeps what is left of it.

**Terms.** `0PK` means a scene where only people blink (the player, maybe human NPCs), with no
Pokémon model on screen. `1PK` means the player plus one 3D Pokémon model. Project_Xs's `NPCs`
setting counts people *other than* the player; GamePilot's `npcs` field (`Static_timeline.context`,
`State_reidentifier`) counts the player too, so Project_Xs `NPCs = 0` is GamePilot `npcs = 1`.

## 1. Decisions

- **2026-11-21** (from the fork's design): target saves use the default outfits; calibration does
  not assume spare Master Balls (catch calibration is off by default and uses shop balls when on);
  Ramanas Park is the first console target; the frame-drop guard lives in the BDSP code.
- **2026-11-29:** the Munchlax intro boot seed is dropped. The user decided it is not needed, and
  [#402](https://github.com/dayfine/GamePilot/pull/402) removed `Munchlax_seed_finder` and the
  Munchlax presets in `Eye_blink_reader`.
- **2026-11-29:** every target with a Pokémon model is seeded at a quiet spot before the encounter
  and reached with the Project_Xs timeline ([section 3](#3-method)). `1PK` re-identification in
  front of the legendary is a short-range fallback. Rotom keeps a direct path. The research is in
  [#406](https://github.com/dayfine/GamePilot/issues/406).

## 2. Why the seed comes from a quiet spot

BDSP's overworld RNG is one Xorshift128. Each person on screen draws one number per tick of about
1.017 s and blinks when bits 1-3 of the draw are zero. A 3D Pokémon model draws a float instead
and blinks again after `rangefloat(3, 12) + 0.285` seconds, so every 3.285-12.285 s
(`Blink_model`; [`PokemonBDSP_BlinkModel.h`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_BlinkModel.h)).

The seed solver needs to know which draw each observed player blink used. With a model on screen,
an unknown number of model draws falls between two player ticks, and the solve fails or gives a
wrong state. So the seed is measured where no model is on screen (`0PK`), and the model's draws are
*simulated* from the known state once the player walks in.

## 3. Method

One attempt, from a save at the target's quiet spot:

1. **Seed (`0PK`).** Freeze the player facing the camera (an item that can't be used here gives a
   text box; GamePilot uses the Bike key-item dialog) and recover the state from about 40 player
   blinks (Project_Xs "Monitor Blinks"; `Pedestal_seed_finder` in GamePilot).
2. **Choose the target advance.** Search forward from the seed for a matching spread
   (`Static_encounter.searcher`). The final A press is at *target - final-A delay*.
3. **Skip ahead if far.** Each Pokédex page scroll adds tens of advances (V 10:43, 12:42). After
   scrolling, re-identify under `0PK` at the quiet spot from a few player blinks (7 in the video's
   build, 20 in the Project_Xs README) to learn the new advance. Stop short of the target by more
   than the timeline buffer.
4. **Prepare.** Do any step that must come before the timeline, such as inserting a Ramanas slate
   ([section 4.1](#41-ramanas-park-pool-slates)).
5. **Timeline.** At *target - timeline buffer*, start the timeline and run it to the final A
   ([section 3.1](#31-the-timeline)).
6. **Check.** Watch the battle opening for shininess. On a miss, reset without saving and repeat.

### 3.1 The timeline

This is Project_Xs's model (`player_blink_gui.py`
[L708-L776](https://github.com/Lincoln-LM/Project_Xs/blob/5439cec701e96280981a1fa6664cd8d0e885d514/src/player_blink_gui.py#L708-L776)),
and the one GamePilot's simulator must reproduce:

1. **Countdown.** Pressing Timeline starts a countdown of 10 player ticks, still counting
   `NPCs + 1` advances per tick. The player gets into position during it (at Heatran, the walk to
   the chamber door uses about 170 of the 300-advance buffer, V 28:10).
2. **Trigger.** At 0 the player presses A (enter the room, warp, or confirm a prompt). The timeline
   consumes 1 advance, plus 1 more when "+1 on menu close" is on (it is by default: closing the text
   box that froze the player costs one draw).
3. **`white_delay`.** The screen goes white or a cutscene plays for `white_delay` seconds. No
   advances happen.
4. **`advance_delay`.** A fixed number of advances is consumed at once (cutscene animations, or
   advances missed while paused; the Project_Xs README says random Ramanas legendaries take one
   more than fixed ones, [section 4.1](#41-ramanas-park-pool-slates)).
5. **Simulate.** From here the player ticks every 1.017 s (plus `NPCs during Timeline` other
   people), and each Pokémon model (`Pokemon NPCs`, 1 for a legendary) draws its *first* blink
   interval from the RNG at this moment (`rangefloat(3, 12) + 0.285`), then redraws after each
   blink. The model's phase is never observed; it follows from the state.

The player walks up to the legendary and opens its cry box during the simulated stretch. GamePilot's
simulator is `Static_timeline.simulate_timeline` (white delay, advance delay, then a first model
interval drawn from the RNG).

The timeline buffer is how many advances before the target the timeline starts. It must cover the
countdown, the walk and the cry box: the FAQ gives 110 for most targets; the video found 100 too
short at Ramanas Park (V 17:42) and used about 200 for Regigigas's ice puzzle (V 25:11) and about
300 for Heatran (V 28:06).

### 3.2 The final-A delay

The battle's spread is generated a fixed number of advances after the last A press: the final-A
delay (`advances_after_accept`). It is about 84 for most legendaries and differs per target
([section 4](#4-per-target-table)). Delays are starting values: the sources say a user's delay can
differ by one or two, so each target is calibrated on the console
([section 5](#5-calibration)).

A person presses A when the advance counter reads *target - delay*. GamePilot instead simulates the
timeline and picks a confirm time inside a gap with no blink within 0.30 s on either side, so the
press cannot land on the wrong side of a draw (`Static_press_schedule`; the fork's
`StaticPressSchedule` from PR #782). The span from the timeline start to the spread is
`advance_delay + events before the confirm + advances_after_accept`.

### 3.3 `1PK` re-identification, the fallback

Project_Xs can re-identify the advance while a model is on screen ("Reident 1 PK NPC"). It records
20 player blink intervals and, for each candidate start advance, counts how many extra draws (the
model's) must be inserted to explain them; it takes the candidate with the fewest
(`rngtool.py` [L580-L618](https://github.com/Lincoln-LM/Project_Xs/blob/5439cec701e96280981a1fa6664cd8d0e885d514/src/rngtool.py#L580-L618)).
After it, the timeline's simulation starts at once, with no countdown. It is an approximation, and
it drifts the longer the player stands in front of the model: the video says it holds about 100
advances (V 26:02), the FAQ says to re-identify again within about 300 advances of the final A.
Project_Xs itself warns when the search range is past 100,000 advances.

Where it is used: the FAQ makes it the method for Heatran, Regigigas, Darkrai and Cresselia; the
video uses it for Cresselia and offers it as an alternative for Regigigas and Heatran.

GamePilot's `1PK` re-identifier (`Mixed_reidentifier`, run live by `In_chamber_reidentifier`) is a
fuller model: it simulates the model's float blinks, fits the tick period, bounds the model's next
blink and keeps both orders when a player tick and a model blink may swap. How far it holds on the
console is not measured; until it is, use it as the sources do, close to the target.

### 3.4 Rotom: direct

The Old Chateau TV room has no Pokémon model before the encounter, so there is nothing to simulate:
seed `0PK` in the room, wait, and press the last A (the third A on the TV, per the FAQ) at
*target - delay* (`Direct_no_pokemon_model`). Project_Xs uses `config_room` (0 / 0 / 0 / 0).

## 4. Per-target table

**None of this is console-tested yet.** Config is Project_Xs's NPCs / Pokémon NPCs / `white_delay`
(s) / `advance_delay`. "Calibrate" marks a value where sources disagree; start from either and
settle it on the console. Seed spot and save spot are the same place: the attempt starts from the
save.

| Target | Save and seed (`0PK`) at | Config | Timeline buffer | Final-A delay | Fallback | Sources |
|---|---|---|---|---|---|---|
| Ramanas Park (all slates) | The slate room, facing the camera, before inserting the slate | `config_regi`: 0 / 1 / 3.0 / 3 (FAQ: every slate; see 4.1) | 110 (FAQ); 100 too short (V 17:42) | 84-85 (DD, FAQ); video used 84, then 82 | - | PX `config_regi.json`; V 06:21, 07:17, 15:33; FAQ; DD |
| Dialga / Palkia | Post-game, in front of the Mt. Coronet door up to Spear Pillar | `config_mt_coronet`: 0 / 1 / 2 / 0 | 110 | 84 | - | PX `config_mt_coronet.json`; V 22:24; FAQ; DD |
| Uxie / Azelf | Just outside the cavern | `config_mt_coronet`: 0 / 1 / 2 / 0 | 110 | 85 | - | V 21:48; FAQ; DD |
| Giratina | Turnback Cave, the third-pillar room, in front of the up door | `config_turnback`: 0 / 1 / 2.0 / 2 | 110 | 84-85 | - | PX `config_turnback.json`; V 24:04; FAQ; DD |
| Regigigas | Snowpoint Temple, the staircase before it (no noise); the statue blinks (V 25:15) | Video: config not named. FAQ: `config_mtcoronet` (0 / 1 / 2 / 0) | About 200, to walk the ice puzzle (V 25:11) | 85-86 | `1PK` in front (video: alternative, about 100 advances; FAQ: the method, within 300) | V 24:36-26:30; FAQ; DD |
| Heatran | Stark Mountain, first room (Barry stands there on weekdays: go on a weekend, FAQ) | Video: `config_heatran`, 16 / 1 / 2.0 / 0, NPCs during timeline 0 | About 300 (V 28:06) | **Calibrate:** 74 (V 27:10); 84-85 (FAQ); 85-86 (DD) | Video: re-identify `0PK` with NPCs = 16 at the doorway of Heatran's room, then the timeline. Alternative and FAQ method: `1PK` in front | V 26:30-28:20; FAQ; DD |
| Arceus | Mt. Coronet, inside the cave before Spear Pillar (FAQ); Dialga or Palkia must be caught | `config_arceus`: `white_delay` 30 for the Azure Flute cutscene (FAQ); the other values are not sourced | 220 (FAQ) | **Calibrate:** 133 (FAQ, counted from the flute prompt's A); 84-85 (DD) | - | FAQ; DD |
| Darkrai | Not stated. The FAQ's configs imply a secret base (needs a Digger Drill); the islands outside advance fast | Seed: `config_secret_base` (0 / 0 / 0 / 0) or `config_cresselia` | None: no timeline (FAQ) | 84 (FAQ); 84-85 (DD) | `1PK` in front within 300 advances is the method (FAQ) | FAQ; DD; PX `config_secret_base.json` |
| Rotom | The Old Chateau TV room (no model; [3.4](#34-rotom-direct)); the fork's design says at night | `config_room`: 0 / 0 / 0 / 0 | - | 89-90 | - | PX `config_room.json`; FAQ; DD |
| Mesprit (out of v1) | Just outside Verity Cavern | `config_mt_coronet`: 0 / 1 / 2 / 0 | 120 (FAQ) | **Calibrate:** 85 (DD); 102-104 (FAQ) | - | V 21:48; FAQ; DD |
| Cresselia (out of v1) | A secret base on Fullmoon Island (needs a Digger Drill), then up to her | Seed: `config_secret_base` or `config_mtcoronet` (FAQ) | None: no timeline | 102-104 (DD, FAQ); about 103 (V 30:52) | `1PK` right behind her is the method (V 30:13; FAQ) | V 28:30-31:00; FAQ; DD |

Notes:

- The video and the FAQ disagree for Regigigas and Heatran: the video recommends the timeline from
  the quiet spot and offers `1PK` as an alternative; the FAQ says not to use the timeline there and
  to re-identify `1PK` within 300 advances. Try the timeline first, as the video did on its
  successful Heatran run.
- `config_heatran`, `config_arceus` and `config_mtcoronet` come from Papa Jefé's toolkit pack (a
  Project_Xs fork) and are not in Lincoln-LM's repository; `config_mtcoronet` is taken here to be
  `config_mt_coronet`. `config_heatran`'s values are read off the screen at V 27:10.
- Mesprit and Cresselia are roamers: they generate on the first A press and flee, so they need a
  release flow and are out of v1.

### 4.1 Ramanas Park pool slates

The Discovery, Kanto, Johto and Soul slates pick one of the remaining trio or duo when the slate is
inserted, and that pick is an extra RNG draw (FAQ). The sourced method measures the seed *before*
inserting the slate (V 07:17, slate inserted at V 15:33 before the timeline starts), so:

- The save is in the slate room with the slate not yet inserted, as in the video. The fork's old
  advice, to save in front of the spawned legendary ([section 9](#9-history-the-forks-design)),
  leaves a model on screen and cannot be seeded.
- The species is rolled on insert. The program must check which legendary spawned before trusting
  its search: the trios share one generation template, but the Latis differ in gender ratio, and
  calibration needs the right base stats.
- The Project_Xs README says a random legendary's advance delay is one higher than a fixed one's.
  `config_regi` (for the Regis, a random slate) has 3, which would give 2 for the fixed slates
  (Ho-Oh, Lugia, Kyogre, Groudon, Rayquaza, Mewtwo); the FAQ gives `config_regi` for every slate.
  Neither source says when the pick's draw lands relative to the timeline, and the 2 is derived,
  not measured: calibrate.

## 5. Calibration

Delays shift by a few advances with capture latency and controller transport. Keep autosave off.
After a miss, read what spawned (nature and stats from the Summary, or a catch), find its advance
near the aimed one (`Rng_calibration`), and correct the final-A delay (`--options advance_offset`)
or the press time (`--options delay_ms`). Change the bias only when several well-anchored attempts
agree. Catch calibration is off by default, uses shop balls when on, and a Master Ball only when
the player opts in; reset without saving so the ball comes back.
[BDSP-Static-RNG-Calibration.md](BDSP-Static-RNG-Calibration.md) designs doing this without a human.

## 6. Generation facts and scope

- **No TSV needed.** BDSP static shininess comes from a generated fake trainer ID and the PID; the
  player's TSV only rewrites the PID afterwards. A search with `tsv = 0` predicts shininess, IVs,
  ability, gender and nature exactly
  ([`Pokemon_BdspRng.cpp`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/Pokemon/Pokemon_BdspRng.cpp#L169-L182)).
- **Synchronize.** A Synchronize lead (active or fainted in slot 1) forces the nature and skips the
  nature draw, which shifts the later draws by one. Shiny with a chosen nature goes from about one
  in 102,400 advances to one in 4,096.
- **Ability draws.** Ramanas Park legendaries with a Hidden Ability get it (`ability_kind = 2`);
  `2` and `3` each consume one draw, `0` none. The single-ability species still need checking
  against PokéFinder 4.x outputs.
- **Out of scope.** Mew and Jirachi (shiny-locked gifts); Origin Giratina in Ramanas Park
  (uncatchable); Shaymin (Flower Paradise's petals advance the RNG too fast to time; the fork's
  `ShinyHunt-Shaymin` runaway is the tool); Spiritomb and Drifloon (open routes with noise);
  Mesprit and Cresselia until a release flow exists.
- **Dropped frames.** A capture stall during the second dip of a double blink makes it read as a
  single and poisons the solve. GamePilot marks such blinks' type unknown and skips ticks lost in
  a gap (`In_chamber_reidentifier` drains `Effects.take_gaps`), keeping the timing equations.

## 7. How the code differs today

[Issue #406](https://github.com/dayfine/GamePilot/issues/406) tracks these. Paths are under
`src/games/pokemon/bdsp/`.

1. **Seed with the legendary on screen.** For every `Standing_at_encounter` target (Dialga, Palkia,
   Uxie, Azelf, Giratina, Heatran, Regigigas, Darkrai, Arceus), `acquire_anchor` runs the `0PK`
   seed finder at the save, which `Static_targets` documents as "directly in front of the
   encounter" (`programs/static_rng/lib/static_rng_workflow.ml`, `rng/lib/static_targets.mli`).
   Design: save and seed at the target's quiet spot ([section 4](#4-per-target-table)).
2. **No walk-in.** `lock_in_place` goes straight to `trigger_encounter`; `game_steps` has no step
   that walks from the quiet spot during the countdown. `test_standing_at_encounter_skips_chamber`
   (`programs/static_rng/test/`) pins this.
3. **A made-up model phase.** `anchor_of_seed` sets the model's next blink to 0..0 s. Design: after
   a `0PK` seed there is no observed phase; the first interval is drawn from the RNG after
   `white_delay` ([section 3.1](#31-the-timeline)).
4. **No per-target timeline settings.** `white_delay_seconds` and `advance_delay` are 0 for every
   target (`Static_rng_trigger.default_config`, not set by `trigger_config_of_options`), and
   `Static_targets.t` has no field for them, the Pokémon NPC count, the timeline buffer, the save
   spot or the fallback.
5. **The timeline's opening draw.** `Static_timeline.simulate_timeline` starts at `advance_delay`
   and does not consume Project_Xs's 1 advance (plus 1 on menu close) at the trigger. Check the
   offset against Project_Xs when wiring the timeline.
6. **Final-A delays.** `advances_after_accept` is 84 for every target except Groudon (86, which no
   source in [section 8](#8-sources) gives) (`rng/lib/static_targets.ml`). The table gives 85 for
   Uxie and Azelf, 85-86 for Regigigas, 89-90 for Rotom, and disputed values for Heatran and Arceus.
7. **Ramanas Park leans on `1PK`.** The slate path seeds at the pedestal (as designed), then inserts
   the slate at once, enters and re-identifies `1PK` over advances 50-10,000 (`reid_cfg` in
   `programs/static_rng/lib/static_rng.ml`), then may wait up to 3,000 advances in front of the
   model (`max_wait_advances`, `rng/blink/lib/static_rng_trigger.ml`). Design: skip ahead under
   `0PK`, insert the slate, and run the timeline (`config_regi`); `1PK` only close to the target.
8. **No skip ahead.** There is no Pokédex skip and no `0PK` re-identify at the quiet spot: a seed
   is dropped unless a match lies 400-3,500 advances after it (`precheck_cfg` in
   `static_rng_workflow.ml`); the attempt counts as a miss and the program reloads and seeds again.
9. **No spawn check for pool slates.** The program takes the species from its options and never
   reads which legendary spawned ([section 4.1](#41-ramanas-park-pool-slates)).
10. **No multi-NPC re-identify step.** Heatran's doorway re-identify needs NPCs = 16 (17 rolls per
    tick); `State_reidentifier` takes `npcs`, but no program step uses it.
11. **Stale citations.** `In_chamber_reidentifier`, `Mixed_reidentifier` and `Static_rng_trigger`
    cite this page's old §1.3 and §1.4 (now [3.3](#33-1pk-re-identification-the-fallback) and
    [3.2](#32-the-final-a-delay)), and `Static_targets.Standing_at_encounter`'s doc describes the
    old save spot.

## 8. Sources

- **PX:** Project_Xs, [Lincoln-LM/Project_Xs at `5439cec`](https://github.com/Lincoln-LM/Project_Xs/tree/5439cec701e96280981a1fa6664cd8d0e885d514):
  `configs/*.json`, the README's settings list, `src/player_blink_gui.py` (timeline) and
  `src/rngtool.py` (re-identification).
- **V mm:ss:** Papa Jefé, ["SHINY LEGENDS in an Hour Using... Blinks???"](https://www.youtube.com/watch?v=tBONus3Kg8U)
  (January 2022), read from its subtitles and frames. It does not cover Darkrai or Arceus (V 06:03).
- **FAQ:** ["Pokémon Brilliant Diamond / Shining Pearl RNG Manipulation FAQ"](https://docs.google.com/document/d/e/2PACX-1vQmLGZ83qSQqp96lZkoN-k1GEGIXmukjTa-fL8Sr0Y2kMqUwBUKSnoDOE-v2uOHdtpwlSPrqucg4-82/pub),
  linked from the video: the recommended config, starting delay and timeline buffer per target.
- **DD:** ["BDSP RNG GUIDE"](https://docs.google.com/document/d/e/2PACX-1vTzBvqf2O0iqLS7s8jf64N0W46gyCfsqn3MEKWL1S99NZCk7VNO3F7mQiMJlKlZganK0WXPpXhCb9lE/pub),
  the RNG delay document linked from the video (shown at V 14:20): a recommended delay per target.

## 9. History: the fork's design

The first design was written for the C++ fork as `StaticLegendaryRng`
([dayfine/Arduino-Source#782](https://github.com/dayfine/Arduino-Source/pull/782), closed, against
the [revision reviewed in the fork's PR #772](https://github.com/dayfine/Arduino-Source/tree/017694d6974f6c6eccd7a80560d7d3dca912d324)).
GamePilot went first instead. What it said that is no longer the plan:

- It had two workflows. **Workflow A** (quiet room, then the room-entry timeline) is roughly
  [section 3](#3-method). **Workflow B** recovered a boot seed from the Munchlax intro, loaded a
  save made in front of the legendary, and re-identified there under `1PK`. Workflow B is dropped
  (2026-11-29); its `1PK` re-identification is kept as the fallback (its old §1.3, now
  [3.3](#33-1pk-re-identification-the-fallback)).
- It recommended saving Ramanas pool slates *after* inserting the slate and saving in front of
  Heatran, Regigigas, Darkrai and Arceus (on the Hall of Origin stairs). Both depended on Workflow
  B. Two claims it made are unsourced: that the Munchlax seed persists across loading the save, and
  that walking in to Heatran or Regigigas costs about 1,300 noisy advances.
- It planned six C++ PRs (target table and Summary bounds; frame-gap guard; timeline scheduler and
  `1PK`; the program for Ramanas, Spear Pillar, lakes, Giratina and Rotom; Pokédex skipping and the
  in-chamber targets; roamers), a pause of Stream History during blink watching, and an
  `IntroSeedFinder` extraction. None of this is carried over, except as the GamePilot modules
  below.

GamePilot modules that port fork code cite these files (at the revision above):
[`Pokemon_Xorshift128`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/Pokemon/Pokemon_Xorshift128.h),
[`Pokemon_Gf2Matrix`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/Pokemon/Pokemon_Gf2Matrix.h),
[`Pokemon_BdspRng`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/Pokemon/Pokemon_BdspRng.h),
[`PokemonBDSP_BlinkModel`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_BlinkModel.h),
[`PokemonBDSP_StateSolver`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_StateSolver.h),
[`PokemonBDSP_BlinkExtraction`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Inference/Rng/PokemonBDSP_BlinkExtraction.h),
[`PokemonBDSP_BlinkRecovery`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_BlinkRecovery.h),
[`PokemonBDSP_AdvanceClock`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_AdvanceClock.h),
[`PokemonBDSP_StateReidentifier`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_StateReidentifier.h),
[`PokemonBDSP_RngTimeline`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_RngTimeline.h),
[`PokemonBDSP_RngTargets`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_RngTargets.h)
and
[`PokemonBDSP_RngCalibration`](https://github.com/dayfine/Arduino-Source/blob/017694d6974f6c6eccd7a80560d7d3dca912d324/SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_RngCalibration.h).
`PokemonBDSP_StaticRngExecution` (`StaticPressSchedule`) was proposed in #782 and never written; it
is ported from the design as `Static_press_schedule`. The fork's target table had Giratina at
Lv. 47 and the Ramanas Regis at Lv. 30 without their Hidden Ability; `Static_targets` fixes both
(Lv. 70, `ability_kind = 2`).

## 10. Timing budget: re-anchor strategy and advance cap

A study of the final `1PK` re-anchor and the advance cap (2026-11-29), from console A's Latios
runs that day. Every number below comes from one of the study's scripts, kept at tag
[`study/bdsp-srng-timing-2026-11-29`](https://github.com/dayfine/GamePilot/tree/study/bdsp-srng-timing-2026-11-29/dev/bdsp_rng_sim)
as `dev/bdsp_rng_sim/run.sh <step>`; `run.sh <step>` below names the step.

### 10.1 Method

- **Replay.** The chamber re-identifications of runs testing-9, -12, -13 and -14 (14 windows) are
  cut from their wire logs (`run.sh slices`) and replayed through `In_chamber_reidentifier`; every
  replayed anchor matches the logged one (`run.sh offset`).
- **Which timeline the game follows.** For 11 attempts that reached a press (8 Latios/Latias of
  runs 3-9, plus testing-9 attempts 1, 3, 8, testing-13 and testing-14), the advance at the press
  is recounted from the logged final anchor under both models: `reset` (chamber timeline until the
  cry-dialog open, a fresh one after it) and `continuous` (the chamber timeline through the
  confirm). The true tick and the Pokémon blink phase are drawn (tick error N(0, σ), phase uniform
  in the anchor's window) and the likelihood of every outcome is scored for each constant offset
  (`run.sh attempts`).
- **Strategy simulation.** A synthetic chamber on the real seeds and their shiny targets: one
  player ticking with a wandering period, the Pokémon model blinking from its rolls, events ordered
  as `Static_timeline` orders them. Observed player blinks get timestamp noise. The real
  re-identifier core (`In_chamber_window.evaluate`) runs after every blink with the program's lock
  rule, then the real planner (`Static_rng_trigger.plan`, continuous, the reset plan as fallback).
  The truth is the continuous timeline with Latios' 85-advance delay (10.3). 400 worlds per
  strategy (`run.sh strategies`).
- **Attempt loop.** 20,000 random seeds, their Latios shiny advances from `Static_encounter`
  (`shiny=any`), and the measured phase times: seed recovery, pre-check, slate and anchor, the wait
  to the target, the trigger and the soft reset. The cap applies to the pre-check and the chamber
  plan (`run.sh caps`).

### 10.2 Measured inputs

| Input | Value | Source |
|---|---|---|
| Final re-anchor duration | 58, 68, 88, 106, 145, 160, 172 s (median 106) | testing-9, -12, -13, -14 logs |
| First anchor duration | 31-126 s, median 86 s (14) | logs |
| Final anchor Pokémon phase width | 5.41, 0.87, 5.01, 5.25, 0.60, 0.58, 0.12 s | logs |
| Fitted tick, all windows | 1.0149-1.0213 s | logs, `run.sh fit` |
| Tick, first vs second half of one window | differs by 1.7-8 ms, up to 9 σ of the fit | `run.sh fit` |
| Blink timestamp noise | 20-50 ms residual sd (some windows 0.1 s with split double blinks) | `run.sh fit` |
| Error of a 40 s tick fit extrapolated | rms 0.07 s at 0-25 s, 0.16 at 25-50, 0.23 at 50-75, 0.33 at 75-100 | `run.sh extrap` |
| Seed recovery to confirmed | median 369 s (285-437, 16) | logs |
| Pre-check reset (no shiny in range) | median 378 s (10 of 26 seeds) | logs |
| Soft reset to the next freeze | 50 s (20) | logs |
| Slate to chamber, then first anchor | 30 s, then 86 s | logs |
| Wait per advance in the chamber | 0.865 s | logs |
| Outcomes, reset-aimed presses | hits 537 (Latias t3), 2139 (t7), 1590 (t9); misses 2824, 2676 (t4), 2584, 1934 (t9), 4604 (t13), 2281 (t14) | logs |

The tick is not a constant: within one boot it wanders by several milliseconds per tick within a
minute or two. A wander model (Ornstein-Uhlenbeck, sd 4 ms, correlation 30 s, `run.sh calib`)
reproduces the extrapolation table; the strategy runs also use a milder one (2.5 ms, 40 s) and
none.

### 10.3 Drift, offset or model

No target has another shiny within ±60 advances, so a miss means the press landed elsewhere and a
hit means it landed on the target. Log-likelihood of the 11 outcomes (higher is better; σ = 2 ms):

| Model | k = -1 | k = 0 | k = +1 | k = +2 | k = +3 |
|---|---|---|---|---|---|
| reset, delay 84 + k | -26.7 | -33.9 | -11.9 | -6.8 | -12.3 |
| continuous, delay 85 + k | -15.6 | **-3.3** | -8.2 | -15.3 | -26.5 |

- The continuous model with its fitted delay (85) explains the outcomes about 30 times better than
  the reset model with its best constant (`advance_offset=+2`). Under it, the calibration catches
  (t5, t6) land where they did, and t4 attempts 2 and 3, testing-9 attempt 3 and testing-14 are
  each off by a definite advance: +2, +1, -1 and +1 or +2. Drift barely changes these: the
  probabilities move by a few percent between σ = 0 and 4 ms, except for testing-13, whose press was
  21 minutes after its final anchor (it had re-targeted to 4604) and is a coin toss on any model.
- Under the reset model, +2 explains the four `advance_offset=0` misses (t4 ×2, testing-13,
  testing-14) but not testing-9 attempt 3, which it puts on the target (94-100 %) at `+2`.
- The `Confirm models` lines said as much: testing-13's continuous count was 4602..4605 and
  testing-14's 2283..2281, both ends disagreeing; testing-14 was a reset fallback because the
  continuous model had no confirm. Over the whole phase window, testing-14 had a 2-22 % chance (σ = 0 to 4 ms).
- No single `delay_ms` or `advance_offset` turns the misses into hits while keeping 1590 and 2139
  (`run.sh attempts sweep`): the needed shifts have both signs.
- The continuous plan checks only the two ends of the phase window. The Pokémon's blink chain is
  chaotic (a blink that swaps order with a player tick takes a different roll and so a different
  next interval), so a phase between the ends can put the confirm on another advance. In a
  noise-free simulation, half of the plans whose ends agree still miss.

### 10.4 Re-anchor strategies

P(hit) per trigger with its 95 % interval (400 worlds, tick wander 4 ms / 30 s, blink noise 25 ms),
the same with the milder wander and with none, the share lost (re-anchor overrun or no anchor),
the share pressed on the wrong advance, and the median time from the final anchor to the press.
"Late refinement" keeps watching blinks after the lock, re-identifies on the latest 16 blinks in a
narrow window after each new one, and re-plans the continuous confirm, keeping the last plan whose
open is still at least 3 s after that blink. "No press" is no continuous plan for the target and no
fallback (or a fallback that picks another target).
"Early stop" locks only when the phase width is ≤ 0.5 s and the continuous plan reaches the
target, else keeps watching to the cap and keeps the tightest anchor.

| Strategy | P(hit) | mild wander | no wander | lost (overrun, no anchor) | off by ≥ 1 | no press | reset fallback | re-anchor p50 | anchor to press p50 |
|---|---|---|---|---|---|---|---|---|---|
| a old: 120s lead, no cap | 24.0 ± 4.2 % | 25.2 % | 21.5 % | 16.5 % | 51.8 % | 7.8 % | 60.8 % | 75 s | 56 s |
| b #490: 240s lead, 30s cap | 21.8 ± 4.0 % | 20.0 % | 17.8 % | 5.5 % | 63.0 % | 9.8 % | 78.5 % | 74 s | 173 s |
| c 240s + stop when w<=0.5 & cont plan | 35.8 ± 4.7 % | 41.0 % | 36.2 % | 2.2 % | 55.0 % | 7.0 % | 39.5 % | 180 s | 111 s |
| d c + late refinement (16 blinks) | 66.0 ± 4.6 % | 62.8 % | 61.5 % | 1.0 % | 29.0 % | 4.0 % | 14.2 % | 179 s | 39 s |
| d' c + late refinement (10 blinks) | 54.8 ± 4.9 % | 59.0 % | 56.8 % | 0.8 % | 40.2 % | 4.2 % | 12.2 % | 190 s | 34 s |
| e1 b + late refinement | 66.5 ± 4.6 % | 62.8 % | 62.5 % | 0.0 % | 30.5 % | 3.0 % | 8.0 % | 74 s | 40 s |
| e2 300s lead + c + refine | 65.2 ± 4.7 % | 62.8 % | 61.5 % | 1.7 % | 29.8 % | 3.2 % | 8.2 % | 183 s | 39 s |
| e3 b, no reset fallback | 7.0 ± 2.5 % | 7.8 % | 10.0 % | 0.0 % | 14.8 % | 78.2 % | 0.0 % | 74 s | 174 s |
| f c + whole-window phase check | 34.0 ± 4.6 % | 38.8 % | 31.2 % | 3.5 % | 54.2 % | 8.2 % | 64.8 % | 210 s | 80 s |
| g d + whole-window phase check | 50.0 ± 4.9 % | 51.8 % | 45.0 % | 1.5 % | 41.0 % | 7.5 % | 49.2 % | 210 s | 51 s |
| h g, no reset fallback | 44.2 ± 4.9 % | 45.5 % | 42.8 % | 0.0 % | 7.2 % | 48.5 % | 0.0 % | 210 s | 23 s |
| j g, refinement on the last 40 blinks | 48.8 ± 4.9 % | 49.0 % | 43.5 % | 2.5 % | 41.0 % | 7.8 % | 50.8 % | 210 s | 48 s |
| k j with 300s lead | 49.2 ± 4.9 % | 49.5 % | 41.2 % | 3.0 % | 40.5 % | 7.2 % | 46.2 % | 270 s | 53 s |
| i g with 180s lead | 47.0 ± 4.9 % | 47.0 % | 41.0 % | 4.6 % | 42.0 % | 6.5 % | 54.2 % | 150 s | 52 s |

Expected minutes per shiny at a 3000 cap (10.5): a 141, b 154, c 94, d/e1 51, h 77.

### 10.5 Advance cap

Expected minutes per shiny, attempts (seeds) per shiny, and the share of seeds reset at the
pre-check, for a per-trigger P(hit) of 0.2 (today) and 0.66 (late refinement) or 0.8 (assumed
after calibration). The share with a shiny only below the first anchor is about 1 %.

| Cap | Pre-check resets | min/shiny p=0.2 | attempts | min/shiny p=0.66 | attempts | min/shiny p=0.8 | attempts |
|---|---|---|---|---|---|---|---|
| 1500 | 76.3 % | 208 | 22.5 | 62 | 6.8 | 51 | 5.6 |
| 2000 | 67.4 % | 177 | 16.0 | 53 | 4.8 | 44 | 4.0 |
| 2500 | 59.6 % | 169 | 12.7 | 51 | 3.9 | 42 | 3.2 |
| 3000 | 52.9 % | 170 | 10.8 | 51 | 3.3 | 42 | 2.7 |
| 3500 | 46.8 % | 175 | 9.6 | 52 | 2.9 | 43 | 2.4 |

The optimum is flat between 2500 and 3000: a shorter cap resets more seeds at the pre-check, a
longer one waits longer per trigger. Raising P(hit) matters three times more than the cap.

### 10.6 Recommendation

1. Aim on the continuous model only and add the late refinement (strategy e1: #490's 240 s lead and
   30 s cap, then refine to the press). It takes P(hit) from about 0.2 to about 0.66 in the
   simulation, and the time per shiny from about 2.5 h to under 1 h.
2. Keep the reset fallback until the refinement lands; without it, #490 hits 7 % instead of 22 %.
3. The lead matters little once the refinement runs (240 and 300 s: 66 and 65 %; with the phase
   check, 180, 240 and 300 s: 47, 50 and 49 %); the old 120 s lead loses 16 % to overruns.
4. Do not add a whole-window phase check as a gate: it trades presses on the wrong advance for
   attempts with no press, and P(hit) drops (66 % to 50 %).
5. Use `advance_offset=0` with `trigger_model=continuous`; a reset-calibrated +2 makes it worse.
6. Cap the target at 2500-3000 advances.

### 10.7 Assumptions

- The game follows the continuous timeline with a constant 85-advance delay for Latios, and the
  press reaches the game with a constant latency (folded into the delay) and 5 ms jitter.
- Blinks are seen with Gaussian noise and correct single/double types; no capture gaps or missed
  blinks. The real windows had both, so the simulated re-anchors are shorter than the console's
  (median 74 s against 106 s) and overruns are underestimated.
- The tick wander is fitted to 14 windows from one console on one day.
- P(hit) does not depend on how far the target is (the final re-anchor resets the drift).
- An attempt lost to an overrun or with no press costs as much as a miss.
