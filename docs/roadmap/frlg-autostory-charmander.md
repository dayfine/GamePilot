# FRLG AutoStory with Charmander

A second FireRed save that picks Charmander, so its roaming legendary is Suicune, for the shiny
dex. Plan only: nothing here is built yet.

## Why a new save

pokefirered `src/roamer.c` picks the roamer from the starter the player chose
(`GetRoamerSpecies` reads `GetStarterSpecies()`, the starter-choice variable, not the party):
Bulbasaur gives Entei, Charmander gives Suicune, Squirtle gives Raikou. Our saves took Squirtle, so
they only ever meet Raikou. The roamer is created when Celio takes the Sapphire, so a Charmander
save has to finish the Kanto story and run Sevii Story through `17a-to-celio-with-sapphire`
(**stopping before `17b-celio-links-hoenn`** hands the Sapphire over), because `frlg.roaming_rng
--options target=suicune` (already supported, `static_targets.ml`) gives Celio the Sapphire on each
RNG attempt.

## Prior art and battle study

Standard FRLG Any% speedruns pick Squirtle (or Bulbasaur), so Charmander routes live in Charmander
Any% / Glitchless guides and solo Charizard runs. A 73-battle `PokemonSimulation` study mirroring
the Pokeguy Squirtle benchmark lives in
[`PokemonSimulation/docs/battles/charmander-conditions.md`](https://github.com/dayfine/PokemonSimulation/blob/frlg/charmander-study/docs/battles/charmander-conditions.md)
([PokemonSimulation#136](https://github.com/dayfine/PokemonSimulation/pull/136), dataset in
`data/runs/charmander-firered/`). Its key findings:

- **Brock:** Lv 13–14 Charmander loses heavily to Onix's Rock Tomb (5.8% at Lv 14), while **Lv 16
  Charmeleon hits 100.0%** (60/60).
- **Misty (reordered Cerulean):** Cascade Badge is only required to *use* Cut outside battle, not
  to reach Vermilion. Clearing Nugget Bridge, Route 24/25 (**catch Oddish**), Bill, Dig Rocket,
  and the S.S. Anne *before* Misty lets **Oddish** handle Starmie (solo Charmeleon stays 53–65%
  against Starmie's Water Pulse + Recover even at Lv 28–32).
- **Early Erika & mid-game:** Once Cascade Badge unlocks Cut, Rock Tunnel → Lavender → Celadon is
  open. Running **Erika right upon reaching Celadon** (100.0%) evolves **Charizard** at Lv 36 with
  Flamethrower and Wing Attack. Surge with Dig (100.0%), Hideout Giovanni (100.0%), Tower Rival
  (100.0%), Silph Giovanni (100.0%), Sabrina (100.0%), Koga (88.6%), Blaine (89.4%), and Silph
  Rival (91.8%) all clear cleanly.
- **Why early Mail Glitch / Pre-E4 ACE beats late-game League calcs:** Under Blastoise-style Lv
  50–55 X-item setup, solo Charizard hits hard walls at **Viridian Giovanni** (29.8%, lead Rhyhorn
  4× Rock Blast), **Lorelei** (5.0%; 30–34% even at Lv 62), **Bruno** (17.8%; lead Onix 4× Rock
  Tomb + Roar), **Lance** (5.8%; needs Lv 61+ to OHKO Aerodactyl), and **Champion Blue** (29.0%
  vs Blastoise). Activating **Mail Glitch right after Celadon/Tower** (to duplicate ~50 Rare
  Candies) — or running the [Pre-E4 ACE route (`frlg-non-jpn-pre-e4-route`, HOCK 2.O)](https://pomeg-letterbombers.github.io/pokemon-ace-notes/frlg-non-jpn-pre-e4-route/)
  for 999 Rare Candies — levels Charizard to **Lv 85–100** before Koga, turning the entire second
  half of Kanto and the Elite Four into 100% one-shot sweeps with zero League policy work.

## Full interleaved sequence (New Game → Shiny Suicune)

All `frlg.mail_glitch` prerequisites (Rattata, Oddish/Cut, Pidgey/Fly, hidden Route 6 Sitrus Berry,
1 seed Rare Candy, 2 free party slots, ¥10,350+, ≥ 10 Poké Balls, Lea & Jed untouched, and Silph
Scope for Pokémon Tower 5F) are interleaved into the early Kanto route so Mail Glitch runs right
after Celadon + Silph Scope:

1. **Opening → Brock (`01.01`–`03.03`):** Pick Charmander at `(10, 4)`, walk past the rival at
   `(9, 5)`. Fight Viridian Forest Bug Catchers / grind to **Lv 16 Charmeleon** before `03.02`
   Brock (**100%**).
2. **Route 3 & Mt. Moon (`04.01`–`04.06`):** Same maps; update `04.06` Mega Kick `keep` list for
   Charmander. Catch Pidgey on Route 3 (later Fly user).
3. **Reordered Cerulean (`05.01`, `05.02c` → `05.10`, `06.01` → `05.02b` Misty):**
   - Catch **Rattata** (`05.01`, kept for `frlg.mail_glitch` `07` fainting on Route 8).
   - Skip `05.02` (Bite grind) and `05.02b` (Misty) at first; clear Cerulean Rival, Nugget Bridge,
     Route 24/25 (**catch Oddish** in `05.09` for Misty + Cut), Bill, Dig Rocket (TM28 Dig), Route
     6 (pick up the hidden **Sitrus Berry** at `(5, 5)` for Mail Glitch while passing through),
     and S.S. Anne (TM31 Brick Break + HM01 Cut).
   - Walk back up Route 6/5 to beat `05.02b` Misty using **Oddish** (with Lv 28 Charmeleon backup).
4. **Surge → Celadon (`06.02`–`08.03`):** Teach Cut to Oddish and Dig to Charmeleon (`06.02`,
   Charmander `keep` list). Dig sweeps Surge (**100%**). Clear Route 9, Rock Tunnel, and Route 8
   into Celadon.
5. **Early Erika (`14.03-from-celadon` → `14.04` → `14.04b`) + Hideout (`09.01`–`09.02`) + Fly (`10.01`):**
   - Beat Celadon Gym immediately upon reaching Celadon (**100%**; evolves **Charizard** at Lv 36
     with Flamethrower and Wing Attack). **Keep at least 1 Rare Candy** in the bag as the
     duplication seed.
   - Clear Rocket Hideout (`09.01`–`09.02`, **100%**) for the **Silph Scope** (unlocks Pokémon
     Tower 5F's healing pad for Mail Glitch grinding).
   - Grab **HM02 Fly** on Route 16 (`10.01`, leaving **Lea & Jed** untouched), teach Fly to
     Pidgey, and leave **2 free party slots** (deposit extra mons if needed).
6. **Early Mail Glitch + Rare Candy dup (or Pre-E4 ACE):**
   - Run `frlg.mail_glitch --options sweeper=charizard --options depleted-move=flamethrower`
     (reusing `01`–`03` for Coin Case / Retro Mail / Abra → MIMIEN / Route 16 Spearow → CH'DING,
     `04` in Pokémon Tower 5F, and a Celadon-era grind option on `05-grind-mr-mime` in Pokémon
     Tower 5F instead of Victory Road 2F).
   - Duplicate the seed Rare Candy ~50 times via Mail Glitch (`frlg.supplies`), **or** run the
     [Pre-E4 ACE route (`frlg-non-jpn-pre-e4-route`)](https://pomeg-letterbombers.github.io/pokemon-ace-notes/frlg-non-jpn-pre-e4-route/)
     to create `0x0351` in Box 3 slot 1 and run `frlg.ace` for 999 Rare Candies (plus Master
     Balls / Full Restores).
   - Level Charizard from Lv 36 → **Lv 85–100**.
7. **Rest of Kanto + Elite Four (`10.02`–`20.06`):**
   - Skip `12.01` Surf-on-starter and `13.03`/`16.03` Blizzard-on-starter; teach Surf, Strength
     (`19.06`), and later Waterfall to a Water HM carrier (Psyduck/Tentacool, or Silph Co.'s
     **Lapras** from `16.03b`, which covers all three across Kanto and Sevii; Nidoking lacks
     Waterfall).
   - Lv 85–100 Charizard sweeps Pokémon Tower, Koga, Blaine, Silph Co., Sabrina, Viridian Gym,
     Route 22 Rival, and the entire **Elite Four + Champion** gauntlet at **100%** with simple
     attack/recovery (no `foe_threats` or complex League setup).
8. **Sevii → Shiny Suicune:** Run `frlg.sevii_story --options sweeper=charizard` through
   `17a-to-celio-with-sapphire` (**stopping before `17b`**), run post-E4 `frlg.ace_setup` +
   `frlg.ace` for Master Balls if not already done via Pre-E4 ACE, then run
   `frlg.roaming_rng --options target=suicune`.

## Under the hood: per-starter checkpoint sequences

Today `Engine_series.Plan_folder` (`src/engine/series/lib/plan_folder.ml`) builds the checkpoint
list by sorting every `*.plan.json` in `plans/` by filename (`Checkpoint_order.compare`). To run a
different order for Charmander without duplicating shared plans, renaming Squirtle IDs, or leaking
Pokémon concepts into `engine/`:

1. **Shared pool + optional route manifest (`plans/routes/<name>.json`):**
   - Keep all ~75 shared checkpoints in `plans/` with their existing filenames and IDs (Squirtle's
     default order and state filenames stay 100% untouched).
   - Put Charmander-only checkpoints (~8–10 grind/transit plans, e.g. `03.01b-forest-grind-brock`,
     `14.03-celadon-to-erika-early`) in `plans/routes/charmander/`.
   - Add `plans/routes/charmander.json`: an explicit ordered list of checkpoint IDs mixing shared
     IDs (e.g. `14.04-celadon-gym-erika` right after `08.03-lavender-to-celadon`) and
     Charmander-only IDs.
2. **Game-agnostic `~route:string option` on `Engine_series.Plan_folder`:**
   - `route = None` (default): exact current behavior (`plans/*.plan.json` sorted by filename).
   - `route = Some name`: `checkpoint_ids` reads `plans/routes/<name>.json` in listed order, and
     `plan_file` checks `plans/routes/<name>/<id>.plan.json` first, falling back to
     `plans/<id>.plan.json`. `select_range`, `previous`, `load_all`, pre-flight `chain_needs`, and
     `run_command` all inherit the route order automatically.
3. **FRLG option wiring:** `Plan_dir` / `run_command.ml` maps `--options starter=squirtle` (or
   unset) → `None`, and `--options starter=charmander` → `Some "charmander"`.
4. **Static seam continuity test:** A unit test in `frlg/series/test/` checks that every ID in
   `plans/routes/charmander.json` resolves, has no duplicates, and that adjacent `(A, B)` pairs
   match end→start map/tile seams.
5. **Cross-program handoff:** `gamepilot sequence` (`src/bin/sequence_command.ml`) chains
   `frlg.autostory` (through `10.01`) → `frlg.mail_glitch` + Rare Candy dup → `frlg.autostory`
   (`10.02`–`20.06`) → `frlg.sevii_story` (`01`–`17a`) → `frlg.roaming_rng`.

## What depends on the starter

- **The choice itself:** `01.05-to-squirtle` walks under Squirtle's ball at `(9, 4)`;
  `01.06-squirtle-and-rival` answers "WATER POKEMON SQUIRTLE". Charmander's ball is at `(10, 4)`,
  with the rival standing at `(9, 5)` in the walk's way. AutoStory's only option today is
  `fly_slot`.
- **Rival teams:** With Charmander the rival takes Squirtle (`trainer_parties.h`'s `*Squirtle`
  teams). Plans currently name Bulbasaur/Ivysaur in `why` text (`05.02c`, `06.01`, read by
  `Move_matchup.foes_from_text`) and hardcode `foes` / `foe_threats` / `setup_torrent_power` for
  Blastoise (`10.03`, `16.03`, `19.03`, `20.06`).
- **Level-up moves & `keep` lists:** `trainer_battles.ml`'s `starter_level_up` lists Squirtle-line
  moves only. Shared `teach` events (`04.06` Mega Kick, `06.02` Dig, `19.06` Strength) have
  Squirtle-only `"keep"` lists that would overwrite `ember`/`metal-claw` unless updated per starter.
- **Hardcoded party slot 2:** `04.04-magikarp-to-box` (`pc deposit slot: 2`) and
  `06.02-vermilion-gym-puzzle` (`teach hm01 cut slot: 2` for Oddish) assume fixed party slots and
  should target by species (like `10.01`'s `"species": "pidgey"`).
- **Sevii:** `frlg.sevii_story` defaults to `sweeper=blastoise` (`13-teach-waterfall`,
  `14-icefall-lorelei`).

## Plan

All on mGBA (use a separate `GAMEPILOT_STATES` folder so Squirtle start states are never
overwritten). `--options starter=charmander` selects the route; Squirtle remains the default with
identical behavior.

1. **`starter` option and rival teams.** Add `starter` to `frlg_programs.ml` (as BDSP's
   `starter_option`) and a `trainer_parties.h` rival-team table per encounter and starter, with
   tests. No behaviour change.
2. **`choose_starter`.** Action picking the ball from the option; `01.05`/`01.06` handle all three
   tiles with the rival as an obstacle. Test `01.01`–`01.06` for all three starters, 3 of 3 each.
3. **Charmander level-ups, `keep` lists, species targeting, and rival foes.** Charmander-line
   level-up rules; starter-aware `keep` lists on `04.06`/`06.02`/`19.06`; species targeting on
   `04.04`/`06.02`; rival battles resolve foes from a `rival` argument instead of `why` text.
4. **Starter-gated events and `Plan_folder` route manifests.** Add `option:starter=<s>` skip
   conditions (understood by pre-flight needs) and `~route:string option` (`plans/routes/<name>.json`)
   in `Engine_series.Plan_folder` with seam-continuity tests.
5. **Early Charmander route (`01.01` → `10.01`).** Add Viridian Forest grind to Lv 16 Charmeleon
   for Brock, reordered Cerulean (Oddish before Misty, Route 6 hidden Sitrus Berry), early Erika
   transit (`14.03-celadon-to-erika-early`), and Rocket Hideout + Fly (`10.01`). Watch Brock,
   Misty, and early Erika by hand.
6. **Early Mail Glitch + Rare Candy dup (and optional Pre-E4 ACE).** Add a Pokémon Tower 5F grind
   option to `frlg.mail_glitch`'s `05-grind-mr-mime` so it runs right after `10.01` + Silph Scope;
   dup ~50 Rare Candies to Lv 85–100 Charizard (or evaluate automating Pre-E4 ACE `0x0351` for 999
   Rare Candies).
7. **Late Kanto + Elite Four (`10.02` → `20.06`) with Water HM carrier.** Teach Surf/Strength to
   the Water carrier (Psyduck/Tentacool or Silph Co. Lapras) and run Lv 85–100 Charizard through
   Hall of Fame on mGBA.
8. **Sevii (`01` → `17a`) and Suicune.** Run `frlg.sevii_story --options sweeper=charizard`
   through `17a-to-celio-with-sapphire` (before `17b`), update guides, then run
   `frlg.roaming_rng --options target=suicune` on mGBA.

Checked by hand: the walk past the rival in the lab, Charmander on the summary, Brock and Misty,
early Erika entry/exit, early Mail Glitch activation & Rare Candy dup, first Surf/Strength on a
non-starter, and the starter variable after `01.06`.

## Risks

- Reordering checkpoints (Cerulean before Misty, Erika before Hideout) changes start/end positions
  at the seam; static continuity tests on `plans/routes/charmander.json` catch any mismatch before
  mGBA runs.
- Renaming `squirtle` checkpoint IDs would break existing state filenames; keep the IDs.
- Early Mail Glitch in Pokémon Tower 5F grinds MIMIEN against lower-level wilds than Victory Road
  2F (~Lv 18–22 Gastly/Haunter vs Lv 36–46); measure the grind duration in `PokemonSimulation`
  first (or use Pre-E4 ACE if faster).

## Shortcut: edit the starter variable

`frlg.ace` (arbitrary code execution, `docs/design/frlg/FRLG-ACE-Execution.md`) could rewrite the
starter-choice variable on a copy of an existing save before the Sapphire goes to Celio. That
gives Suicune or Entei without a new playthrough, at the cost of an edited save. It is the user's
call whether that is acceptable for the dex.
