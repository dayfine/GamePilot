# BDSP static RNG calibration

Status: **design** (2026-11-30). The pure miss search is in
[#509](https://github.com/dayfine/GamePilot/pull/509); the Summary reader waits for console
captures ([section 4](#4-the-summary-stats-reader)). This page says how `bdsp.static_rng` learns its
`advance_offset` without a human. FRLG already works this way
(`frlg/actions/lib/rng/rng_miss_calibration.ml`, `rng_calibrated_steps.ml`). After a missed
encounter it reads the Summary, searches the nearby advances for the one that was hit, and records
a correction. [BDSP-Static-Legendary-RNG.md](BDSP-Static-Legendary-RNG.md) section 5 is the manual
version this replaces.

## 1. Today

`shiny=include_non_shiny` aims at the nearest advance and parks on the battle. It logs one
`Calibration adv=N (±k) <Nature> stats=HP/Atk/Def/SpA/SpD/Spe` line for each advance within 10 of
the aim. A human then catches it (`bdsp.battle_catch --no-save-after-pass`), opens the Summary and
matches the stats by hand. Console A, Latios, continuous trigger model, 2026-11-29:

| run | aimed | hit | how the hit is known |
| --- | --- | --- | --- |
| static-rng-testing-15 | 580 | 581 (+1) | Modest 213/133/138/228/175/166, unique in ±10 |
| static-rng-testing-16 | 471 | 471 (0) | Adamant 206/144/135/187/180/180, unique in ±10 |

Two shiny shots, aimed at 1310 and 1391, both missed (the battle was not shiny). The continuous
and reset models agreed on the advance at the confirm both times, so the model does not explain
the misses.

## 2. Runs of alike advances are real

The ±10 tables show runs of neighbouring advances with the same nature and the same stats. In
testing-17, 550-553 are all Docile 213/152/138/193/178/165 and 558-560 are all Lonely. This is how
the game generates these Pokémon, not a bug in our table.

- **The rule.** A legendary has three guaranteed perfect IVs. The game draws `rand % 6` until it
  has three different stats, then rolls the other IVs, ability, gender, nature and size. Advance
  `n + 1` starts its draws one output after advance `n`. Suppose the first draw of advance `n`
  comes up again before its third different stat. Then advance `n + 1` picks the same three stats
  and finishes on the same output, so every later roll is the same too.
- **How often.** Over 200,000 Latios advances from an arbitrary seed, exactly a third of
  neighbouring pairs looked alike. Runs of 2 to 10 occur; a run of 4 or more turns up about once
  every 40 advances.
- **The table matches the console.** `Static_encounter.scan` reproduces the logged tables from
  each run's confirmed seed (the test in #509).
- **Shininess is per advance.** EC, the generated trainer ID and PID are the first three outputs.
  They shift with every advance, so alike advances still differ in EC and PID. Shininess depends
  only on the trainer ID and PID, so it is decided advance by advance. In the same 200,000
  advances, 54 were shiny and none sat next to another shiny.

**A shiny target is always one advance.** It never spans several, so there is no middle of a
shiny window to aim at. The planner aims exactly at the shiny advance, plus `advance_offset`, and
that is right.

**What the runs do affect is calibration.** A calibration catch that lands in a run tells us only
that the hit was somewhere in the run. For example, in testing-15 the aimed advance 580 is
Bashful, and so is 579. Proposed planner change (item 4 of the task): with
`shiny=include_non_shiny`, aim only at advances that are distinct within ±10
(`Static_miss_search.distinct`). Then any hit within ±10 names its own offset. Because `accept`
sees only a Pokémon, the workflow can precompute the ECs of the distinct advances up to
`max_advance` (a cheap scan of about 2,500 advances) and accept a Pokémon when its EC is in that
set. EC is unique per advance within a seed's range. Shiny hunts stay as they are.

## 3. The miss search (#509)

`Bdsp_rng.Static_miss_search` checks the read stats, and the nature when it is read, against each
advance within ±10 using `Rng_calibration.consistent_with`. It returns one of:

- `Hit k`: exactly one offset fits;
- `Ambiguous [k1; k2; ...]`: several fit, usually one alike run;
- `No_match`: nothing fits. Either the seed was wrong or the miss was beyond 10.

`Bdsp_rng.Static_offset_estimate` keeps, for each catch, the offset that would have hit: the
offset used plus the miss. It keeps the last 10 and returns their median. If the two middle values
differ, it takes the one nearer 0. A miss beyond 10 is dropped. Only a `Hit` is recorded; an
`Ambiguous` result is logged and not used. That rarely costs anything once calibration shots aim
at distinct advances.

Sign: a battle on a later advance than aimed gives a positive miss. The next run adds it to
`advance_offset`, which presses the confirm earlier. This is the same sign the guide uses.

## 4. The Summary stats reader

**Nothing to build it from yet.** No BDSP Summary frame exists: not in the run directories
(battle-catch runs save 640×360 battle frames), not in `~/BDSPLab` and not in the repo. The fork's
`PokemonBDSP_SummaryReader.cpp` reads starter stats (5-40) with the PA OCR library's
`read_number_waterfill`. There is no OCR here. Its boxes give the layout only: the stats are a
hexagon on the Skills page.

| stat | box (x, y, w, h) |
| --- | --- |
| HP | (0.228, 0.168, 0.080, 0.054) |
| Attack | (0.376, 0.288, 0.048, 0.052) |
| Defense | (0.376, 0.436, 0.048, 0.052) |
| Sp. Atk | (0.112, 0.288, 0.048, 0.052) |
| Sp. Def | (0.112, 0.436, 0.048, 0.052) |
| Speed | (0.242, 0.543, 0.048, 0.052) |

These boxes were sized for two digits. Latios shows three (up to 228), so they need measuring
again.

**Proposed reader** (`Bdsp_readers.Summary_stats`, colour and shape only, so the game's language
does not matter):

- **Digits.** One `core.gray_pixels@1` probe per stat box. In OCaml, threshold the dark ink, split
  it into glyphs by empty columns, and score each glyph against ten digit templates (normalised
  cross-correlation on the glyph's bounding box). HOME's box counter (`pokemon/home/box_view.ml`)
  uses one probe per digit template instead. That works for fixed-pitch, left-aligned digits; the
  BDSP Summary is a proportional font, so its alignment needs checking. Splitting the ink in OCaml
  does not depend on alignment. HP shows "current/max", and its last number is the max.
- **Templates** are cut from captures, like HOME's, and kept in the repo as small grey PNGs. They
  are loaded where the series reads other files.
- **Nature, optional.** The Skills page colours the raised stat's label red and the lowered one's
  blue. Two `core.color_count@1` probes per label give the raised and lowered stats, which is
  enough to know the nature, except for the five neutral natures (no colour shows). This is a
  cheap extra filter. Stats alone already separate distinct advances.
- **Tests:** each capture's six stats read exactly. Add a perturbation test and a headroom report
  (colour readers need both).

**Captures needed from console A** (Traditional Chinese, 1080p PNG through `Save_frame`, not the
640×360 JPEGs):

1. The Summary Skills page of 4-6 different Pokémon, between them showing every digit 0-9 in
   stat positions (party Pokémon will do), including one with a three-digit HP and one with
   "current < max" HP.
2. The same pages for a Pokémon with a raised/lowered nature and for a neutral one, for the
   label colours.
3. The screens on the way from the overworld: the X menu, the Pokémon (party) list with the cursor
   on slot 6, and the Summary's first page. If the catch goes to the Box, also the Box screens
   (see below).
4. The prompts after a catch with a full party and with five in the party: "caught", EXP, Pokédex
   (first catch only), "give a nickname?", "sent to Box". One battle-catch run with frame saving
   on at full size is enough.

## 5. The flow

The calibration attempt, inside `bdsp.static_rng` (the program, effects only):

1. Plan and trigger as today, aiming at a distinct advance (section 2). The battle comes up not
   shiny, giving `Calibration_battle`.
2. **Catch it** with the `Bdsp_actions.Battle_catch_steps` policy, the same one
   `bdsp.battle_catch` runs. Any ball will do: nothing is saved, and the soft reset gives every
   ball back. A Master Ball must never be thrown (section 7).
3. **Through the catch prompts.** Answer "give a nickname?" with B and wait for the overworld.
   Seeing that prompt is also what proves the catch (section 7).
4. **Open the new Pokémon's Summary.** With six in the party, BDSP sends the catch to the Box with
   no question asked. That is what the audit expects; capture 4 checks it. Proposed: hunt with
   five in the party, so the catch is party slot 6: X → Pokémon → slot 6 → Summary → Skills. That
   path is short and the same every time. The run never saves, so the party stays at five across
   resets. If the party is full, the run stops and says so rather than going through the Box.
5. **Read the stats**, then search ±10 (#509) and log
   `Calibration result: aimed N, got N+k (+k)`, or the ambiguous or no-match line.
6. **Record a `Hit`** through a `record_calibration` step that the series provides. Programs use
   only effects; the series owns the file. Then soft reset and carry on. Either aim the next
   calibration shot, or, once `calibrate=N` catches are in, hunt the shiny with the new estimate.
7. **Optionally (`calibrate_on_miss=true`), the same after a shiny miss.** That aim was not chosen
   to be distinct, so some of these catches come back ambiguous.

**Persistence** follows FRLG's `Switch_rng_calibration`. One JSON file,
`bdsp_static_rng_calibration.json`, lives in the local data directory (`Repo_files.data_dir`),
keyed by console, then by target and trigger model. An offset fitted on one model does not carry
over to the other.

```json
{"version": 1,
 "consoles": {"console-a": {"latios/continuous": {"implied_offsets": [1, 0],
                                                    "updated_at": "2026-11-30T12:00:00Z"}}}}
```

The series reads the file before the run, writes after each `Hit`, and passes the history in.
`advance_offset=auto` (a new value of the existing option) resolves to the estimate, or to 0 when
there is none, and logs
`advance_offset=auto: +1 (median of 2 catches on latios/continuous)`. A plain number still
overrides it.

## 6. Every calibration catch is a catch-flow trial

There is no Master Ball, so automated calibration catches every miss. That makes the catcher the
part most likely to stop a long run. Each calibration catch logs one structured line, and the
series copies it to `catch_trials.jsonl` in the run directory:

```json
{"kind": "catch_trial", "program": "bdsp.static_rng", "target": "latios",
 "attempt": 3, "outcome": "caught", "pause_reason": null, "turns": 7, "balls": 4,
 "heals": 1, "status_moves": 2, "false_swipes": 3, "duration_s": 212,
 "calibration": {"aimed": 580, "verdict": "hit", "offset": 1}}
```

The possible outcomes are:

- `caught`: proven by the nickname prompt;
- `paused`: with the runner's reason;
- `foe_ended`: Memento, run away or a faint;
- `blackout`.

A short script over the run directories (`dev/`) prints the pass rate per target and the pause
reasons by count. "Robust" then means a number: for example 20 calibration catches in a row with no
pause before shiny hunts rely on it.

## 7. Audit: where `bdsp.battle_catch` can still fail on Latios, Latias and Mewtwo

The Ramanas Park legendaries are Lv 70 (`Static_targets.levels.ramanas`). The source for their
moves is Showdown's BDSP learnsets
(`PokemonSimulation/engines/frlg-showdown/node_modules/pokemon-showdown/data/mods/gen8bdsp/learnsets.ts`),
the last four level-up moves at or below 70. The repo's own move data is Gen 3 only.

- **Latios:** Simple Beam, Psychic, Power Split, **Memento**.
- **Latias:** Reflect Type, Psychic, Guard Split, Healing Wish.
- **Mewtwo:** Psychic, Guard Swap, Power Swap, Mist. Recover comes at 80.

None of them has Refresh, Recover, Heal Block, Safeguard, Reflect, Light Screen or Roar. Each one's
only damaging move is Psychic.

File short forms below: `BCS` = `bdsp/actions/lib/battle_catch_steps.ml`, `POL` =
`pokemon/catch/lib/catch_policy.ml`, `RUN` = `pokemon/catch/lib/catch_runner.ml`.

| failure | what the catcher does today | proposed fix |
| --- | --- | --- |
| **Latios uses Memento**, or the battle ends any other way after a ball | Reports **Caught**: after a throw, a black screen or the EXP panel counts as a catch (`BCS` `wait_battle_end`, `exp_panel_event`). Before any ball it pauses ("EXP panel before any ball was thrown", seen in battle-catch-testing-9). | Count a catch only when the nickname prompt shows. Otherwise the event is `Foe_ended`, logged as its own outcome. Put the foe to sleep first: a sleeping Latios cannot use Memento. |
| Latias uses Healing Wish | Probably fails with no ally to switch in (not checked in BDSP). | Same catch check. |
| Psychic faints the status user or the False Swiper | Pauses: "foe above HP target and false swiper fainted" (testing-5, testing-8) or "no healthy send-in left" (`POL`, `RUN`). | Use **Dark-type** status users and False Swipers, which Psychic cannot hit, so all three targets do no damage. Allow several False Swipers, and Revive (by icon) a fainted one. |
| Reflect Type (Latias copies our type) | Not handled. | Matters only for a Ghost False Swiper: Latias would turn Ghost and become immune to False Swipe. Don't use one. |
| Status move "out of PP" | The status move's uses are counted against a fixed 15 PP, so "need status before false swipe" (testing-2) fires after 15 counted uses. `wall_heal_move_pp = 5` works the same way. | Use the PP read added in #504 and drop the fixed counts. |
| Move list not read | Logs "confirming the move unread" and presses A anyway (`battle_fight_move.ml`). | Back out with B and never press A on an unread list. |
| Struggle (all our PP gone) | Probably the game skips the move list; the read gives nothing and it confirms anyway. Struggle can faint a foe at 1 HP. | Same as above. Mark every move of that Pokémon as out and switch. |
| Ball choice | X, a fixed number of steps on the carousel, then A. The ball's name is never read, so a miscount or an emptied stack can land on the **Master Ball**. | Match the centred ball by its icon, as #503 does for medicine. Refuse A on the Master Ball. Read the count and pause before the last ball. |
| Bag pocket memory | Moves `heal_pocket_steps` from wherever the Bag reopens. Named medicine is safe (icon search, #503); `Heal_active` counts rows blind. | Read the pocket (`Bag_pocket_reader.pocket_steps`, as `check_bag` and `teach_tm` do). Send `Heal_active` through the named-medicine path. |
| Party faints / blackout | The forced-switch prompt gets A and a party row from the cursor model, not read (`BCS`). A blackout after a ball reports **Caught**. `Battle_lost` is never sent. | The catch check tells a blackout apart from a catch. Read the party list before confirming a send-in. |
| Turn cap / balls | Pauses at "turn limit reached (80)" or "ball limit reached (60)" (`POL`). The real ball count is never read. | Read the count on the carousel. |
| Event timeout | Pauses after 30 s with no recognised screen. Earlier cases are fixed: post-catch EXP panels (#451) and a stuck move list (#504). testing-11 was lost video (colour bars). | None for the catcher; count these as their own outcome in the trial log. |
| After the catch | Returns Caught at the EXP panel and handles none of the later prompts. Every recognised dialog gets A, and A on "give a nickname?" probably opens the keyboard. | Add a post-catch step: A through text, B on the Yes/No prompt, wait for the overworld. |

Order of work: the catch check (nickname prompt) and the post-catch step first. They fix the only
silent wrong answers (a false Caught) and the calibration flow needs them anyway. Next the ball
icon and the Master Ball guard, then the Dark-type team, then the rest.

## 8. Plan

1. #509: miss search and offset estimate (pure). Done.
2. Catch check and post-catch step in `Battle_catch_steps` (section 7). Tested with scripted
   battles; one console pass.
3. Captures (section 4). Then the Summary stats reader with tests on those frames.
4. `advance_offset=auto` and the calibration file (series), and distinct calibration targets
   (section 2).
5. The flow (section 5) with the trial log (section 6). Then calibration runs on console A until
   the pass rate and the offset settle.
