# FRLG AutoStory with Bulbasaur

A third FireRed (or LeafGreen) save that picks Bulbasaur, so its roaming legendary is Entei, for
the shiny dex. Plan only: nothing here is built yet.

## Why a new save

pokefirered `src/roamer.c` picks the roamer from the starter the player chose
(`GetRoamerSpecies` reads `GetStarterSpecies()`, the starter-choice variable, not the party):
Bulbasaur gives Entei, Charmander gives Suicune, Squirtle gives Raikou. Our existing saves took
Squirtle (Raikou), and the Charmander roadmap targets Suicune. The roamer is created when Celio
takes the Sapphire, so a Bulbasaur save has to finish the Kanto story and run Sevii Story through
`17a-to-celio-with-sapphire` (**stopping before `17b-celio-links-hoenn`** hands the Sapphire over),
because `frlg.roaming_rng --options target=entei` (already supported, `static_targets.ml`) gives
Celio the Sapphire on each RNG attempt.

## Prior art and matchup analysis

Bulbasaur is the fastest early-game Kanto starter (sweeping Brock and Misty without grinding or
reordering Cerulean), while its Grass/Poison typing and narrow Gen 3 coverage create late-game
weaknesses to Psychic (Sabrina, Rival's Alakazam), Fire (Blaine, Rival's Charizard), Ice (Lorelei),
and Levitate Ghosts (Agatha). No `PokemonSimulation` Bulbasaur benchmark exists yet (a study
mirroring `data/runs/charmander-firered/` should validate the early-game fights before mGBA runs),
but Gen 3 FireRed learnsets and matchups establish the route shape:

- **Brock (`03.02`):** Bulbasaur learns **Vine Whip** at Lv 10 (10 PP in Gen 3) and 4×-sweeps
  Geodude and Onix effortlessly at Lv 10–12. **No Viridian Forest grind** is needed (faster than
  Charmander's Lv 16 Charmeleon grind).
- **No Mega Kick or Dig:** In Gen 3 FireRed, neither Bulbasaur, Ivysaur, nor Venusaur can learn
  **Mega Kick** (Route 4 tutor, `04.06`) or **TM28 Dig** (Cerulean Rocket, `06.02`). Both `teach`
  events must be skipped for `starter=bulbasaur`.
- **Misty (`05.02b`) without Cerulean reorder:** Ivysaur (Lv 16) learns **Sleep Powder** at Lv 15
  and **Razor Leaf** at Lv 22 (Bulbasaur Lv 20), and sweeps Staryu and Starmie with Vine Whip /
  Razor Leaf straight after arriving in Cerulean. **Skip `05.02` (Bite grind)** and keep the
  standard Cerulean order (no Charmander-style detour to S.S. Anne and Oddish before Misty).
- **Lt. Surge (`06.04`) without Dig:** Grass resists Electric (0.5×), so Ivysaur handles Voltorb,
  Pikachu, and Raichu with **Razor Leaf** + **TM43 Secret Power** (70 BP Normal, picked up on
  Route 25 in `05.06` or bought on Celadon Dept. Store 2F for ¥3,000), backed by Sleep Powder /
  Leech Seed if needed.
- **Rival fights (`*Charmander` teams):** The rival picks Charmander → Charmeleon → Charizard, and
  adds Exeggcute/Exeggutor and Kadabra/Alakazam (`Rival_teams`). Cerulean (`05.02c`, Lv 17
  Charmander) and S.S. Anne (`06.01`, Lv 18 Kadabra + Lv 20 Charmeleon) are the main early
  hazards; **TM43 Secret Power** gives Ivysaur reliable neutral physical damage before evolving to
  **Venusaur at Lv 32**.
- **Skip early Erika:** Unlike Charmander (which clears Celadon Gym immediately for Charizard),
  Ivysaur/Venusaur's Grass moves are 4×-resisted by Erika's Victreebel and Vileplume. Leave Erika
  in her normal post-Cinnabar slot (`14.03`–`14.04b`), after Venusaur is Lv 85–100.
- **Early Mail Glitch / Pre-E4 ACE beats late-game walls:** Without overleveling, Venusaur faces
  2× weaknesses against Sabrina (Psychic), Blaine (Fire), Lorelei (Ice), and Champion Blue's
  Alakazam/Charizard, plus Agatha's Levitate Gengar/Haunter (immune to Normal and Ground, resist
  Grass and Poison). Running **Mail Glitch + Rare Candy dup** (or
  [Pre-E4 ACE `frlg-non-jpn-pre-e4-route`](https://pomeg-letterbombers.github.io/pokemon-ace-notes/frlg-non-jpn-pre-e4-route/))
  right after Rocket Hideout (`09.02`, Silph Scope) + Fly (`10.01`) raises Venusaur from ~Lv 32 to
  **Lv 85–100**. At Lv 100, **Razor Leaf** (STAB Grass, 25 PP — OHKOs Lorelei's Water/Ice core and
  Viridian Giovanni, and 2HKOs Agatha's Lv 53–58 Haunter/Gengar cleanly through resistance),
  **HM04 Strength** (80 BP Normal, taught in `19.06` — or **TM27 Return** from Route 12 gate /
  **TM43 Secret Power** — OHKOs Sabrina, Blaine, Erika, Jynx, Dragonite, and Charizard), and
  **TM26 Earthquake** (from Viridian Giovanni `18.03`, Venusaur-compatible in Gen 3) sweep every
  remaining gym and the Elite Four + Champion at 100% with simple attack/recovery.

## Full interleaved sequence (New Game → Shiny Entei)

All `frlg.mail_glitch` prerequisites (Rattata, Cut user, Pidgey/Fly, hidden Route 6 Sitrus Berry,
1 seed Rare Candy, 2 free party slots, ¥10,350+, ≥ 10 Poké Balls, Lea & Jed untouched, and Silph
Scope for Pokémon Tower 5F) are interleaved into the early Kanto route so Mail Glitch runs right
after Hideout + Fly:

1. **Opening → Brock (`01.01`–`03.03`):** Pick Bulbasaur at `(8, 4)` (west-most ball; the rival
   takes Charmander at `(10, 4)`, staying clear of the south exit). Walk Viridian Forest normally;
   Lv 10–12 Bulbasaur sweeps `03.02` Brock with Vine Whip.
2. **Route 3 & Mt. Moon (`04.01`–`04.06`):** Catch **Pidgey** on Route 3 (later Fly user). Skip
   `04.06`'s `teach_mega_kick` (Bulbasaur line cannot learn Mega Kick) and walk straight into
   Cerulean.
3. **Standard Cerulean (`05.01`, `05.02b`–`05.10`):**
   - Catch **Rattata** (`05.01`, kept for `frlg.mail_glitch` `07` Cut/fainting on Route 8).
   - Skip `05.02` (Bite grind); sweep `05.02b` **Misty** immediately with Vine Whip / Razor Leaf.
   - Clear Cerulean Rival (`05.02c`), Nugget Bridge, Route 24/25 (pick up **TM43 Secret Power** on
     Route 25 for neutral physical coverage against Rival's Charmeleon/Kadabra and Surge), Bill,
     `05.09` Oddish (or skip `05.09` and teach Cut to Rattata), Dig Rocket, and Route 6 (pick up
     the hidden **Sitrus Berry** at `(5, 5)` for Mail Glitch while passing through).
4. **S.S. Anne & Surge → Celadon (`06.01`–`08.03`):** Clear S.S. Anne (`06.01`, HM01 Cut). In
   `06.02`, teach Cut to Oddish (or Rattata) and **skip `teach_dig`** (Ivysaur cannot learn Dig).
   Clear Lt. Surge (`06.04`) with Razor Leaf + Secret Power, then Route 9, Rock Tunnel, and
   Route 8 into Celadon.
5. **Hideout (`09.01`–`09.02`) + Fly (`10.01`) (skip early Erika):**
   - Skip Erika for now; go straight to Rocket Hideout (`09.01`–`09.02`), where Ivysaur/Venusaur
     (evolves at **Lv 32**) sweeps Giovanni's Onix/Rhyhorn for the **Silph Scope**. **Keep at
     least 1 Rare Candy** in the bag as the duplication seed.
   - Buy **TM43 Secret Power** on Celadon Dept. Store 2F if not already picked up on Route 25.
   - Grab **HM02 Fly** on Route 16 (`10.01`, leaving **Lea & Jed** untouched), teach Fly to
     Pidgey, and leave **2 free party slots**.
6. **Early Mail Glitch + Rare Candy dup (or Pre-E4 ACE):**
   - Run `frlg.mail_glitch --options sweeper=venusaur --options depleted-move=vine-whip`
     (**Vine Whip** has 10 PP in Gen 3, draining in 10 wild turns on Route 8 — much faster than
     Razor Leaf's 25 PP; keep Vine Whip in the moveset until Mail Glitch completes). Reuses
     `01`–`03`, `04` in Pokémon Tower 5F, and the Celadon-era Pokémon Tower 5F grind option on
     `05-grind-mr-mime` shared with the Charmander route.
   - Duplicate the seed Rare Candy ~50 times via Mail Glitch (`frlg.team_training` /
     `frlg.supplies`), **or** run the
     [Pre-E4 ACE route (`frlg-non-jpn-pre-e4-route`)](https://pomeg-letterbombers.github.io/pokemon-ace-notes/frlg-non-jpn-pre-e4-route/)
     for 999 Rare Candies (plus Master Balls / Full Restores).
   - Level Venusaur from ~Lv 32 → **Lv 85–100**.
7. **Rest of Kanto + Elite Four (`10.02`–`20.06`):**
   - Skip `12.01` Surf-on-starter and `13.03`/`16.03` Blizzard-on-starter; teach **Surf** and later
     **Waterfall** to a Water HM carrier (Psyduck/Tentacool, or Silph Co.'s **Lapras** from
     `16.03b`, which covers both across Kanto and Sevii).
   - Unlike Charmander, Venusaur **can** learn **HM04 Strength** in `19.06` (80 BP Normal, over
     Vine Whip/Tackle) and **TM26 Earthquake** after Viridian Gym (`18.03`), giving Lv 85–100
     Venusaur a 100% sweep moveset (Razor Leaf / Strength / Secret Power or Return / Earthquake)
     across Pokémon Tower, Koga, Blaine, Erika (`14.03`–`14.04b`), Silph Co., Sabrina, Viridian
     Giovanni, Route 22 Rival, and the **Elite Four + Champion** (including Agatha's Levitate
     Gengar/Haunter via Razor Leaf and Champion Blue's Charizard/Alakazam via Strength/Earthquake).
8. **Sevii → Shiny Entei:** Run `frlg.sevii_story --options sweeper=venusaur` through
   `17a-to-celio-with-sapphire` (**stopping before `17b`**), run post-E4 `frlg.ace_setup` +
   `frlg.ace` for Master Balls if not already done via Pre-E4 ACE, then run
   `frlg.roaming_rng --options target=entei`.

## Under the hood: per-starter checkpoint sequences

This route directly reuses the `Engine_series.Plan_folder` `~route:string option` architecture
designed in [`docs/roadmap/frlg-autostory-charmander.md`](frlg-autostory-charmander.md):

1. **Shared pool + Bulbasaur manifest (`plans/routes/bulbasaur.json`):**
   - Keep all shared checkpoints in `plans/` untouched (Squirtle default unchanged).
   - Add `plans/routes/bulbasaur.json` listing the exact checkpoint order — notably **simpler**
     than `charmander.json` because Bulbasaur skips `05.02` (Bite grind) and `06.03` (Route 6
     grind) without needing a Viridian Forest grind, a Cerulean reorder, or an early-Erika detour.
   - Put the few Bulbasaur-only adjustments (e.g. picking up/teaching TM43 Secret Power, Route 6
     hidden Sitrus Berry pickup if not already in a shared plan, teaching Surf to the Water HM
     carrier) in `plans/routes/bulbasaur/`.
2. **FRLG option wiring:** `Plan_dir` / `run_command.ml` maps `--options starter=bulbasaur` →
   `Some "bulbasaur"`, alongside `charmander` and default `None` (`squirtle`).
3. **Static seam continuity test:** Extend the `frlg/series/test/` route continuity test to verify
   `plans/routes/bulbasaur.json` resolves every ID with no duplicates and matching end→start
   map/tile seams.
4. **Cross-program handoff:** `gamepilot sequence` (`src/bin/sequence_command.ml`) chains
   `frlg.autostory` (`01.01`–`10.01`) → `frlg.mail_glitch` + Rare Candy dup → `frlg.autostory`
   (`10.02`–`20.06`) → `frlg.sevii_story` (`01`–`17a`) → `frlg.roaming_rng --options target=entei`.

## What depends on the starter

Most starter plumbing lands once with Charmander (`starter` option, `choose_starter` action at
`(8, 4)` / `(9, 4)` / `(10, 4)`, `Rival_teams` `*Charmander` teams, species targeting on `04.04` /
`06.02`, `option:starter=<s>` skip conditions, and `Plan_folder ~route`). Bulbasaur adds:

- **Bulbasaur-line level-up rules & `keep` lists:** Add `bulbasaur`, `ivysaur`, and `venusaur` to
  `trainer_battles.ml`'s `story_level_up` (learning Vine Whip, Sleep Powder, Razor Leaf; keeping
  Vine Whip until Mail Glitch, plus Razor Leaf, Secret Power/Strength, Earthquake, Sleep Powder).
- **Skip incompatible teaches:** Gate `04.06` (`teach_mega_kick`), `06.02` (`teach_dig`), `12.01`
  (`teach_surf` on starter), and `13.03` (`teach_blizzard`) with `option:starter=bulbasaur` (or
  non-`squirtle`), and give `19.06` (`teach_strength`) a Bulbasaur-aware `keep` list.
- **Mail Glitch options:** `--options sweeper=venusaur --options depleted-move=vine-whip` (already
  supported by `berry_pp.ml` and `mail_glitch_battle.ml`).
- **Sevii:** `frlg.sevii_story --options sweeper=venusaur` needs `13-teach-waterfall` and
  `14-icefall-lorelei` to target the Water HM carrier (Lapras) instead of `blastoise`, shared with
  the Charmander route.

## FireRed vs. LeafGreen

Because Entei is unlocked identically on both FireRed and LeafGreen, either version can host the
Bulbasaur save. The practical differences for GamePilot:

- **Current GamePilot support is FireRed-first:**
  - Switch HOME detection and save-deletion icons in `frlg_programs.ml` (`fire_red_tile`,
    `delete-save-icon-firered.png`) only know FireRed today; mGBA runs either ROM.
  - `05.09-route24-catch-oddish` targets **Oddish** (FireRed-exclusive; LeafGreen has **Bellsprout**
    on Route 24). Because Bulbasaur does not need Oddish for Misty, teaching Cut to **Rattata**
    (already caught in `05.01` and required for `frlg.mail_glitch`) removes this version dependency
    on both games.
  - `frlg.mail_glitch`'s `01-celadon-setup` buys 200 Game Corner coins and asserts
    `coins.gained = 20` (FireRed Abra = 180 coins). On LeafGreen, Abra costs **120 coins**, leaving
    +80 coins and failing that postcondition unless parameterized by version (TM prices and Porygon
    also differ, though AutoStory does not buy them).
- **Mail Glitch & ACE ROM differences:**
  - The Mail Glitch (`0x0351` creation via `? Mail`) works identically on English FireRed and
    LeafGreen (both 1.0 and 1.1).
  - Sleipnir17's "Get any item" box-name payload works across all non-Japanese FRLG versions, but
    `frlg.ace`'s Switch-adjusted `BX LR` exit (`0x08000398`, `docs/design/FRLG-ACE-Execution.md`)
    is verified only against English **FireRed 1.1** (`BPRE` rev 1) and must be checked against
    LeafGreen 1.1 (`BPGE` rev 1) before running `frlg.ace` on LeafGreen.
- **Living dex upside for LeafGreen:** `frlg.dex_collection` already models LeafGreen exclusives
  (`--options game=leafgreen` in `dex_needs.ml`: Bellsprout, Vulpix, Slowpoke, Staryu, Magmar,
  Pinsir, Sandshrew, Azurill, etc.). Running the Bulbasaur/Entei playthrough on **FireRed** is
  zero-friction today; running it on **LeafGreen** pays a small one-time porting cost (LeafGreen
  Switch tile/icon, `01-celadon-setup` coin postcondition, Rattata-for-Cut, and verifying the
  `frlg.ace` exit address) in exchange for a single post-game save that covers both **Shiny Entei**
  and **LeafGreen version exclusives**.

## Plan

All on mGBA (separate `GAMEPILOT_STATES` folder so Squirtle and Charmander states stay untouched).
Assumes steps 1–4 and 6 of [`frlg-autostory-charmander.md`](frlg-autostory-charmander.md)
(`starter` option, `choose_starter`, `Rival_teams`, species targeting, `option:starter=<s>` skips,
`Plan_folder ~route`, and `frlg.mail_glitch`'s Tower 5F grind) are already in place:

1. **Bulbasaur battle study (optional pre-check).** Run a quick `PokemonSimulation` check on
   Cerulean Rival (`05.02c`), S.S. Anne Rival (`06.01`), Lt. Surge (`06.04`, no Dig), and Lv 100
   Venusaur vs. Agatha to confirm Secret Power + Razor Leaf win rates.
2. **Bulbasaur level-ups & `keep` lists.** Add Bulbasaur/Ivysaur/Venusaur rules to
   `trainer_battles.ml`; gate `04.06` Mega Kick and `06.02` Dig for `starter=bulbasaur`; add
   Bulbasaur's `keep` list on `19.06` Strength.
3. **Bulbasaur route manifest (`plans/routes/bulbasaur.json`).** Assemble the checkpoint order
   (dropping `05.02` and `06.03`, adding TM43 Secret Power pickup/teach and Route 6 Sitrus Berry
   pickup, keeping Erika in `14.03`–`14.04b`), and add it to the static seam-continuity test.
4. **Early Bulbasaur run (`01.01` → `10.01`).** Run on mGBA with `--options starter=bulbasaur`;
   watch Oak's Lab pickup at `(8, 4)`, Brock, Misty, Cerulean/S.S. Anne Rival, Surge (without Dig),
   and Rocket Hideout by hand.
5. **Early Mail Glitch + Rare Candy dup (or Pre-E4 ACE).** Run
   `frlg.mail_glitch --options sweeper=venusaur --options depleted-move=vine-whip` after `10.01`
   and level Venusaur to Lv 85–100.
6. **Late Kanto + Elite Four (`10.02` → `20.06`).** Teach Surf to the Water HM carrier (Lapras),
   teach Strength (`19.06`) and optionally TM26 Earthquake (`18.03`) to Venusaur, and run through
   Hall of Fame on mGBA.
7. **Sevii (`01` → `17a`) and Entei.** Run `frlg.sevii_story --options sweeper=venusaur` through
   `17a-to-celio-with-sapphire` (before `17b`), update guides, then run
   `frlg.roaming_rng --options target=entei` on mGBA.

Checked by hand: Bulbasaur pickup at `(8, 4)` and south exit, Bulbasaur on the summary, Brock and
Misty sweeps, `04.06` Mega Kick and `06.02` Dig skips, S.S. Anne Rival and Surge, early Mail Glitch
with `depleted-move=vine-whip`, Lv 100 Venusaur vs. Agatha and Champion Blue, and the starter
variable after `01.06`.

## Risks

- **S.S. Anne Rival (`06.01`) before overleveling:** Kadabra (Confusion) and Charmeleon (Ember) both
  hit Ivysaur super effectively; if TM43 Secret Power at ~Lv 22–24 is inconsistent, a short grind
  or healing check before `06.01` may be needed.
- **Accidental Vine Whip overwrite before Mail Glitch:** If Vine Whip is replaced before
  `frlg.mail_glitch`, `07-glitch-prep` falls back to Razor Leaf (25 PP, ~2.5× longer PP drain on
  Route 8). Keep Vine Whip in `story_level_up`'s `keep` list until `19.06` Strength overwrites it.
- **LeafGreen portability:** Running on LeafGreen instead of FireRed requires verifying the
  `frlg.ace` `BX LR` exit address on `BPGE` rev 1 and relaxing `01-celadon-setup`'s `coins.gained`
  postcondition.

## Shortcut: edit the starter variable

`frlg.ace` (arbitrary code execution, `docs/design/FRLG-ACE-Execution.md`) could rewrite the
starter-choice variable on a copy of an existing save before the Sapphire goes to Celio. That
gives Entei or Suicune without a new playthrough, at the cost of an edited save. It is the user's
call whether that is acceptable for the dex.
