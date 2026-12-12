# FRLG AutoStory with Charmander

A second FireRed save that picks Charmander, so its roaming legendary is Suicune, for the shiny
dex. Plan only: nothing here is built yet.

## Why a new save

pokefirered `src/roamer.c` picks the roamer from the starter the player chose
(`GetRoamerSpecies` reads `GetStarterSpecies()`, the starter-choice variable, not the party):
Bulbasaur gives Entei, Charmander gives Suicune, Squirtle gives Raikou. Our saves took Squirtle, so
they only ever meet Raikou. The roamer is created when Celio takes the Sapphire, so a Charmander
save still has to finish the Kanto story and the Sevii story before `frlg.roaming_rng
--options target=suicune` (already supported, `static_targets.ml`) can hunt it.

## What depends on the starter

AutoStory is a Squirtle/Blastoise solo run copied from another player's route. Walking, routes,
items, shops, puzzles, Fly, Cut, gift saves and every map are starter-independent. What is not:

- **The choice itself.** `01.05-to-squirtle` walks under Squirtle's ball at (9, 4);
  `01.06-squirtle-and-rival` answers "WATER POKEMON SQUIRTLE". Charmander's ball is at (10, 4).
  With Charmander the rival stands at (9, 5), in the walk's way. There is no starter option today
  (AutoStory's only option is `fly_slot`).
- **Rival teams.** With Charmander the rival takes Squirtle (`trainer_parties.h`'s `*Squirtle`
  teams: Growlithe, Exeggcute or Arcanine, ending in Wartortle or Blastoise). The plans name
  Bulbasaur/Ivysaur in `why` text (`05.02c`, `06.01`, read by `Move_matchup.foes_from_text`) and
  fix `foes`, `foe_threats` and `setup_torrent_power` for Blastoise (`10.03`, `16.03`, `19.03`,
  `20.06`).
- **Level-up moves.** `trainer_battles.ml`'s `starter_level_up` lists Squirtle-line moves only, so
  Charmander would refuse Flamethrower and Slash.
- **Taught moves Charmander can't learn.** Water Pulse (`05.02b`), Surf (`12.01`), Blizzard
  (`13.03`, `16.03`), and the grind to Lv 19 for Bite (`05.02`). Mega Kick, Dig and Strength are
  fine.
- **Levels.** Every `level`/`grind_check` (`06.03` through `20.06`) came from Blastoise
  simulations.
- **Hard fights.** Brock (Geodude 12, Onix 14) comes before any grind; Charmander needs Metal Claw
  (Lv 13). Misty (Staryu 18, Starmie 21) resists everything but Mega Kick. Later, Blaine resists
  fire, and Giovanni's, Bruno's and Lance's rock moves hit Charizard 4×; Lorelei is water and ice.
- **Sevii.** Sevii Story defaults to Blastoise (`sweeper`; `13-teach-waterfall`,
  `14-icefall-lorelei`).

## Plan

All on mGBA: AutoStory runs there, so neither console is needed. Use a separate `GAMEPILOT_STATES`
folder, since start states are named by checkpoint and would overwrite the Squirtle ones. The
starter is a program option (`--options starter=charmander`), never a local plan edit; Squirtle
stays the default and behaves exactly as today.

1. **`starter` option and rival teams.** The option in `frlg_programs.ml` (as BDSP's
   `starter_option`), and a table of the rival's team per encounter and starter, from
   `trainer_parties.h`, with tests. No behaviour change.
2. **`choose_starter`.** An action that picks the ball from the option; 01.05/01.06 end and start
   on any of the three tiles, with the rival as an obstacle. Test 01.01–01.06 for all three
   starters, 3 of 3 each.
3. **Charmander-line level-ups and rival foes by argument.** Level-up rules for the Charmander
   line; rival battles take a `rival` argument resolved from the table instead of `why` text.
   Test to 05.02c.
4. **Starter-gated events.** A skip condition `option:starter=<s>`; Squirtle-only teach and grind
   events gated by it; the pre-flight needs understand gated events.
5. **Charmander early game.** A grind before Brock, an answer to Misty (Charmeleon around Lv 24 or
   higher with Mega Kick and potions, proven in PokemonSimulation first, or an Oddish from Route
   24/25), and a Nidoran from Route 3 evolved with 04.05's Moon Stone. Fights watched by hand.
6. **A Surf and Strength carrier that isn't the starter** (Nidoking, or Psyduck/Tentacool) for
   12.01 and 19.06, with its pre-flight needs.
7. **Late fights per starter.** PokemonSimulation conditions for the Charmander route, then
   per-starter `foe_threats`, levels and policies for 10.03 through 20.06.
8. **Sevii and Suicune.** Sevii Story `sweeper=charizard` with a Waterfall carrier, the guides,
   then `frlg.roaming_rng --options target=suicune` on mGBA.

Checked by hand: the walk past the rival in the lab, Charmander on the summary, Brock and Misty,
the first Surf and Strength on a non-starter, and the starter variable after 01.06.

## Risks

- Brock and Misty need a grind or a helper catch; plan order can't change, so a helper caught
  early means more option-gated events.
- Renaming the `squirtle` checkpoint ids would break existing state file names; keep the ids.
- The late fights need fresh simulations: Blastoise's numbers don't carry over.

## Shortcut: edit the starter variable

`frlg.ace` (arbitrary code execution, `docs/design/FRLG-ACE-Execution.md`) could rewrite the
starter-choice variable on a copy of an existing save before the Sapphire goes to Celio. That
gives Suicune or Entei without a new playthrough, at the cost of an edited save. It is the user's
call whether that is acceptable for the dex.
