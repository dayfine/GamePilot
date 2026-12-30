# FRLG shiny living dex: the starter lines and the Johto roamers (2026-12-16)

The plan for the 9 starter-line slots and the 2 roamer slots (Entei, Suicune) that console B's
save cannot fill alone: the "second save" rows of
[FRLG-Shiny-Living-Dex.md](FRLG-Shiny-Living-Dex.md) (section 1, and section 7's (d)). The
decisions below were made with the user; this doc orders them into steps and names what each step
runs, what exists on `main` and what must be built. Plan only: nothing here is built yet.

## Goal

Fill on B, all shiny: Bulbasaur, Ivysaur, Venusaur, Charmander, Charmeleon, Charizard, Wartortle,
Entei and Suicune. B keeps the main save (Squirtle starter, Raikou caught, 8 badges, the living dex
in boxes; slots in `~/.local/share/gamepilot/frlg/dex/console-console-b.living-dex.json`, box 8
for the starter lines, box 6 for the beasts). B has the Ditto that bred the egg-RNG shiny Squirtle.

The roamer is fixed by the starter the player chose (pret `src/roamer.c`, `GetRoamerSpecies`):
Bulbasaur gives Entei, Charmander gives Suicune. So two new FireRed games, both on console A:
**game 1 picks Bulbasaur (Entei)**, **game 2 picks Charmander (Suicune)**.

## Slots and where each comes from

| Line | Slot | Source |
|---|---|---|
| Bulbasaur | Venusaur | game 1's shiny starter, evolved on A, traded to B at the end |
| | Bulbasaur | the **stand-in**: B's first egg from the starter + Ditto |
| | Ivysaur | a second egg on B from the stand-in + Ditto, Rare Candies to Lv 16 |
| Charmander | Charizard, Charmander, Charmeleon | the same three steps from game 2 |
| Squirtle | Wartortle | an egg on B from B's own shiny Squirtle line + Ditto |
| Beasts | Entei, Suicune | each new game's roaming RNG, traded to B |

Five eggs in all. Each egg is shiny against **B's** TID/SID, since B picks it up; the starters are
shiny against their own save's IDs, and a trade keeps the personality value, so they stay shiny
on B.

## The sequence, per new game

Game 1 shown; game 2 is the same with Charmander and Suicune. "Exists" means on `main` today.

| # | Console | Step | Runs | State |
|---|---|---|---|---|
| 1 | A | New game, SID Helper on the name screen; record TID/SID | SID Helper port of the fork's `PokemonFRLG_SidHelper.cpp`; then `frlg.autostory` `01.01-new-game`, `01.02-bedroom-save` (the fork's return from SID Helper) | port in progress (no SID Helper program in the registry yet); the 01.0x plans exist |
| 2 | A | Walk to Oak's table and save in front of the starter's ball | `frlg.autostory --options starter=bulbasaur` through `01.05-to-squirtle` | exists (starter option, PR #1519, #1534) |
| 3 | A | Starter RNG: reset, time the A that takes the ball, check the star | `frlg.gift_rng` "starters" target, port of the fork's `PokemonFRLG_BlindNavigation.cpp` | must be built: `Gift_targets.all` has no starter today. ~35 s per attempt, shiny in 5-10 min |
| 4 | A | Rival battle, Oak's Parcel, the Pokédex (opens the Cable Club) | `frlg.autostory` `01.06-squirtle-and-rival`, `02.01-oaks-parcel`, `02.02-parcel-to-pokedex` | plans exist; Switch backend missing (see risks) |
| 5 | A, B | Trade the starter A→B for a Kanto filler | `frlg.link_trade` | must be built: drafts #1777, #1787 |
| 6 | B | Starter + Ditto into the Four Island Day Care | `daycare_leave` and `daycare_take` actions | exist |
| 7 | B | Egg RNG for the shiny **stand-in** Bulbasaur | `frlg.egg_rng` 01-04, with `daycare_collect_egg` / `daycare_hatch_egg` from draft #1783 | program exists for Squirtle; species, compatibility and parent IVs are hard-coded in its plans (see below) |
| 8 | B | Take the starter back; Rare Candy it to Lv 100 (~95 candies), learning its story moves | `candy_level` action (`Candy_actions`) in a new plan | action exists; plan to write |
| 9 | B, A | Trade the Lv 100 starter B→A, the filler back | `frlg.link_trade` | as step 5 |
| 10 | A | Story to Champion with the starter | `frlg.autostory` (Bulbasaur route manifest, `plans/routes/bulbasaur.json`) through `20.06-league-champion-hof` | plans exist for mGBA; see risks |
| 11 | A | Sevii story to Celio with the Sapphire, stopping before `17b-celio-links-hoenn` | `frlg.sevii_story` through `17a-to-celio-with-sapphire` | exists (Mgba, Switch) |
| 12 | A | Roaming RNG and the catch for a shiny Entei | `frlg.roaming_rng --options target=entei`; catch plan per [FRLG-Roamer-Catch.md](FRLG-Roamer-Catch.md) | exists (Mgba, Switch); needs a catcher on A |
| 13 | A, B | Trade the starter (evolved) and Entei to B, into their slots | `frlg.link_trade`, then `frlg.living_dex` | as step 5 |
| 14 | B | Second egg from stand-in + Ditto (Ivysaur), candies to 16 | `frlg.egg_rng`, `candy_level` | as step 7 |

Then once, on B: the Wartortle egg from B's Squirtle line + Ditto (Blastoise and Ditto are at the
Day Care now, per the living-dex file's `borrowed` entries).

Notes on single steps:

- **Step 2-3.** A saves at the table before the RNG, so every attempt reloads that save. The
  starter's IVs come from the hit frame; confirm the frame from its stats, as gift RNG does,
  because step 7's IV check needs them exact.
- **Step 7.** Shininess depends only on the egg's PID against B's TID/SID; parent IVs do not
  change it. They let the program predict the child's IVs and so confirm which seed and advance
  hit. `frlg.egg_rng`'s plans carry `egg_species: "squirtle"`, `compatibility: "low"` and the
  Squirtle run's two `parent_a_ivs` / `parent_b_ivs` rows; the stand-in needs `bulbasaur`, the
  starter's IVs, and **medium** compatibility (a Ditto and a Pokémon from another trainer, per
  `02-egg-held`'s notes). Later eggs from the stand-in are back to `low`. These become run options
  or a plan per line; `04-egg-deposit` also names Squirtle's slot.
- **Step 8.** The starter must keep obeying on A at Lv 100: it does, because A is its original
  trainer (pret `src/battle_util.c`, `IsMonDisobedient`: a save's own Pokémon always obeys; a
  traded one obeys up to Lv 10/30/50/70/any at 0/2/4/6/8 badges). The same rule means **B's Lv 100
  helpers do not obey on A until badge 8**, so A's story is the starter alone (plus whatever A
  catches). Whether to let it evolve during the candies is the route's call; the final slot on B
  is the last stage either way.
- **Step 12.** After step 10 A has 8 badges, so B's Lv 100 roamer catcher (the Haunter of
  `frlg.roamer_catcher`, Mean Look / Hypnosis / Taunt / Double Team) obeys on A and can be lent
  for the catch, then traded back: one more trade session, cheaper than training a catcher on A.

## Trade prerequisites

- **Cable Club open on both saves**: A has the Pokédex (step 4). FireRed's link trade is the
  Pokémon Center 2F Cable Club ([Multi-Console-Programs.md](/docs/design/Multi-Console-Programs.md),
  "Program 1").
- **National Dex for #152+**: `trade.c` refuses a species past #151 unless the save has the National
  Dex (`CANT_TRADE_NATIONAL`, living-dex doc section 8). Steps 5 and 9 trade a Kanto starter and
  B must send a **Kanto** filler, since A has no National Dex yet. Step 13 sends Entei, which A by
  then has (Sevii 4-7 need it, and step 11 reaches them).
- **One trade program on two Switches**: both daemons, both consoles free for the session, both
  saves standing at the Cable Club receptionist. `frlg.link_trade` (#1777 planner and registry,
  #1787 live steps and Cable Club reader) is that program; its mGBA two-window test comes first.
- **Party room**: each side needs the Pokémon to send in its party; A at step 5 has only the
  starter, which is fine because the filler comes back in the same trade.

## Order and dependencies

1. Built first, independent of each other: the SID Helper and starter-RNG ports, the egg RNG's
   per-line options (and #1783), `frlg.link_trade` (#1777, #1787), and AutoStory on the Switch.
2. Game 1 steps 1-4 on A can run as soon as steps 1 and 3 have programs; the save waits at step 4
   until the trade program works.
3. Steps 5-9 alternate consoles; B's egg RNG (step 7) is the long pole.
4. Steps 10-12 are A alone, then step 13. Step 14 and the Wartortle egg are B alone and can run
   while A plays its story.
5. Game 2 starts when A is free (or on its own save slot, see below); nothing in it waits on game 1
   except shared tooling.

## Time, roughly

| Step | Estimate | From |
|---|---|---|
| SID Helper + starter RNG | under 30 min | gift RNG: ~35 s per attempt, shiny in 5-10 min |
| AutoStory to the Pokédex | well under 1 h | the first two chapters |
| Each trade session | 10-15 min | setup plus ~40 s per trade (Multi-Console-Programs.md) |
| Each egg RNG | several hours | attempts take 15-30 min each; the Squirtle egg took ~13 h including debugging |
| Candies to Lv 100 | about 1 h | `02-train-catchers` took 488 s for Paras to Lv 27 |
| Story to Champion, Sevii to Celio | a day or more of console time | the Lv 100 starter should make battles short |
| Roaming RNG and catch | 1-2 h | FRLG-Roamer-Catch.md: 43-57 min per catch, plus the RNG |

Per new game, expect about two console-days on A and one to two on B, mostly egg RNG.

## Risks and open questions

- **Console A.** A runs SV today. It needs FireRed in its GBA app, its own FireRed save (two, one
  per game, unless game 2 overwrites game 1), and long free stretches for steps 10-12. Keeping
  game 1's save is worth it: section 8 of the living-dex doc needs a partner save with the National
  Dex for trade evolutions. Does the GBA app on A allow a second save (a second user profile), or
  does game 2 wait for game 1 to be retired?
- **Trading between two Switches.** No console trade has run yet. Whether the GBA app's link works
  between the two consoles in this room, and how stable it is over a 15-minute session, is
  unproven until `frlg.link_trade` runs on both.
- **AutoStory on the Switch.** `frlg.autostory` is registered for mGBA only
  (`frlg_autostory_options.ml`); its plans need a Switch run, and the Bulbasaur and Charmander
  route manifests are planned for a normally levelled starter
  ([frlg-autostory-bulbasaur.md](/docs/roadmap/frlg-autostory-bulbasaur.md),
  [frlg-autostory-charmander.md](/docs/roadmap/frlg-autostory-charmander.md)). With a Lv 100 starter
  most grinds should skip; that needs checking route by route.
- **Ditto's IVs.** The egg program predicts child IVs from both parents. Ditto's row in the Squirtle
  plans must be verified as exact (from its RNG frame or a stats check), not a guess; a wrong row
  makes every confirm fail while eggs may still be shiny.
- **Candy supply.** About 190 Rare Candies for two starters plus a few for each middle stage.
  `frlg.ace` (Rare Candy preset, Metal Coat and King's Rock from #1761) is registered for mGBA only;
  on B the path is B's stock plus Mail Glitch duplication (`frlg.team_training` duplicates up to 98
  per run, but its Route 6 hidden candy is a one-time pickup already taken on B). Confirm B's
  candy count, or register `frlg.ace` for the Switch.
- **Egg RNG pace.** Five eggs at several hours each is the largest cost. The first egg of each line
  is at medium compatibility, which the program has not run yet.
- **Trainer IDs per save.** `Trainer_ids` reads one `trainer_ids.json` or `GAMEPILOT_FRLG_TID/SID`;
  with three saves every RNG run on A must pass `--options tid=...,sid=...` (or the file becomes
  per console).
- **Borrowed shinies.** The living-dex `borrowed` file knows `daycare` and `party`, not "away on
  another save"; the stand-in and the starter's time on A are tracked by hand until it does.
- **Optional polish.** A Ditto with all IVs at 30 or more, from a wild RNG search done offline,
  would give better children. Not required; `frlg.wild_rng` is mGBA only today.
- **Kabuto, Kabutops.** Also "second save" rows; either new game could take the Dome Fossil in Mt.
  Moon instead of the Helix. Not decided here.
