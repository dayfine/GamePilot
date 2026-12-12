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

## Prior art: how Charmander runs work

Standard FRLG Any% speedruns pick Squirtle (or Bulbasaur), so Charmander routes live mostly in
Charmander Any% / Glitchless guides (speedrun.com/pkmnfrlg resources) and solo Charizard runs. The
recurring patterns that matter for an automated route:

- **Brock:** Pure-solo runs grind Charmander to Lv 13 for Metal Claw (with a heal before Brock and
  potions for Rock Tomb's Speed drop). Non-solo runs sometimes catch Mankey on Route 22 (Low Kick
  at Lv 9), though an extra early catch complicates party slots.
- **Misty (reordering Cerulean):** Cascade Badge is only needed to *use* Cut outside battle, not to
  reach Vermilion. Charmander routes routinely clear Nugget Bridge, Route 24/25, Bill, and the S.S.
  Anne *before* Misty so Charmeleon enters Misty overleveled (mid-20s+ with Mega Kick, Dig, and
  Rare Candies), or bring an Oddish caught on Route 24/25.
- **Mid-game gym order (Erika early):** Once Cascade Badge unlocks Cut, Rock Tunnel → Lavender →
  Celadon is open without beating Surge first (Thunder Badge only unlocks Fly). Squirtle's route
  leaves Erika for `14.03`/`14.04` after Blaine; Charmander wants **Erika early** upon arriving in
  Celadon for easy Grass-gym XP and the Rainbow Badge before tackling Koga or Blaine.
- **Coverage TMs Blastoise never touches:** Charizard's late-game solo kits pair Flamethrower
  (Lv 34 Charmeleon / Game Corner TM35) or Fire Blast (Blaine TM38) with Brick Break (S.S. Anne /
  Celadon Dept Store TM31) for Ice/Rock/screens, Earthquake (Viridian Gym TM26) for Onix/Poison/
  neutral physical damage, and Dragon Claw (Victory Road 1F TM02; Special in Gen 3) for Lance's
  Dragons.

## What depends on the starter

AutoStory is a Squirtle/Blastoise solo run copied from PokeGuy's route. Walking, maps, most
puzzles, Fly, Cut, and gift saves are starter-independent. What is not:

- **The choice itself.** `01.05-to-squirtle` walks under Squirtle's ball at (9, 4);
  `01.06-squirtle-and-rival` answers "WATER POKEMON SQUIRTLE". Charmander's ball is at (10, 4).
  With Charmander the rival stands at (9, 5), in the walk's way. There is no starter option today
  (AutoStory's only option is `fly_slot`).
- **Checkpoint order.** Today `Plan_folder.checkpoint_ids` (`src/engine/series/lib/plan_folder.mli`)
  runs every plan in `plans/` in filename order. Charmander benefits from reordering gyms and
  Cerulean (Nugget Bridge / S.S. Anne before Misty; Erika right after arriving in Celadon, before
  Koga and Blaine). Most gym checkpoints are already self-contained inside their city (e.g.
  `14.04` Erika and `14.04b` exit/heal), with only the transit checkpoint (`14.03`, currently
  Cinnabar → Celadon) tied to the previous stop.
- **Rival teams.** With Charmander the rival takes Squirtle (`trainer_parties.h`'s `*Squirtle`
  teams: Growlithe, Exeggcute or Arcanine, ending in Wartortle or Blastoise). The plans name
  Bulbasaur/Ivysaur in `why` text (`05.02c`, `06.01`, read by `Move_matchup.foes_from_text`) and
  fix `foes`, `foe_threats` and `setup_torrent_power` for Blastoise (`10.03`, `16.03`, `19.03`,
  `20.06`).
- **Level-up moves.** `trainer_battles.ml`'s `starter_level_up` lists Squirtle-line moves only, so
  Charmander would refuse Flamethrower and Slash.
- **Taught moves and `keep` lists.** Water Pulse (`05.02b`), Surf (`12.01`), Blizzard (`13.03`,
  `16.03`), and the Lv 19 Bite grind (`05.02`) are Squirtle-only. Mega Kick (`04.06`), Dig
  (`06.02`), and Strength (`19.06`) are learnable by Charmander, but their `"keep"` lists only name
  Squirtle-line moves (`water-gun`, `bite`, `surf`, etc.), so `teach` would overwrite `ember` or
  `metal-claw` unless updated per starter.
- **Hardcoded party slot 2.** `04.04-magikarp-to-box` (`pc deposit slot: 2`) and
  `06.02-vermilion-gym-puzzle` (`teach hm01 cut slot: 2` for Oddish) assume no extra catch before
  Mt. Moon / Cerulean. Any early helper catch (Mankey on Route 22, Nidoran on Route 3, or Oddish
  before Misty) shifts party slots and would break both unless they target by species (like
  `10.01`'s `"species": "pidgey"`).
- **Levels and battle calcs.** Every `level`/`grind_check` (`06.03` through `20.06`), X-item shop
  list (`10.01`, `17.03`, `20.01`), and `foe_threats`/`foe_stats` table came from Blastoise
  simulations (`PokemonSimulation`'s `pokeguy-conditions.md` and `frlg-league-plan.md`).
- **Sevii.** Sevii Story defaults to Blastoise (`sweeper`; `13-teach-waterfall`,
  `14-icefall-lorelei`).

## Elite Four and Champion: completely different calcs

A 73-battle `PokemonSimulation` study mirroring the Pokeguy Squirtle benchmark lives in
[`PokemonSimulation/docs/battles/charmander-conditions.md`](https://github.com/dayfine/PokemonSimulation/blob/frlg/charmander-study/docs/battles/charmander-conditions.md)
([PokemonSimulation#136](https://github.com/dayfine/PokemonSimulation/pull/136), dataset in
`data/runs/charmander-firered/`): every battle in route order with EXP, level, moves, entry HP,
A/B/C battle style, long-map trainer series, and sensitivity sweeps.

Its main measured findings:

- **Reordered early/mid-game clears cleanly:** Early **Erika** (100.0%), **Surge** with Dig
  (100.0%), **Hideout Giovanni** (100.0%), **Tower Rival** (100.0%), **Silph Giovanni** (100.0%),
  **Sabrina** (100.0%), **Koga** (88.6%), **Blaine** (89.4%), and **Silph Rival** (91.8%) all
  pass on solo Charizard.
- **Brock & Misty:** Lv13–14 Charmander loses heavily to Onix's Rock Tomb, while **Lv16 Charmeleon
  hits 100.0%** (60/60). Reordered **Misty** at Lv28–32 stays 53–65% solo against Starmie's Water
  Pulse + Recover, so bringing Route 24/25 **Oddish** (already caught for Cut) is the cleanest fix.
- **Viridian Gym & Elite Four cannot reuse Blastoise's Lv51–55 solo X-item plan:** Baseline
  Lv50–55 Charizard under the current A/B/C policy hits hard walls at **Lorelei** (5.0%; 30–34%
  even at Lv62 because Dewgong/Slowbro/Lapras resist Fire and hit 2× with Surf), **Bruno** (17.8%;
  lead Onix has 4× Rock Tomb + Roar; 65% at Lv59), **Giovanni** (29.8%; lead Rhyhorn 4× Rock
  Blast), **Lance** (5.8% at Lv53, jumping to **78.8% at Lv61** once `+4 SpA` Dragon Claw OHKOs
  Aerodactyl), and **Champion Blue** (29.0% at Lv55; 35.0% at Lv60 against Blastoise's Hydro
  Pump). Reaching 95%+ on the League requires one of:
  - **Sunny Day (TM11, Safari Zone) + SolarBeam (TM22, Mansion)** in `planning.py` (halves Water
    damage, 1-turn 120 BP Grass hits Rhyhorn/Onix 4× and Lorelei/Blastoise 2×, boosts
    Flamethrower 1.5×),
  - a **second attacker** (e.g. Silph Co. **Lapras** with Surf/Ice Beam/Thunderbolt, which also
    covers Surf/Strength/Waterfall, or **Zapdos**), or
  - a **higher League entry level (Lv63–66+)** plus a KO-Onix-before-setup rule on Bruno.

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
3. **Charmander-line level-ups, `keep` lists, and rival foes by argument.** Level-up rules for the
   Charmander line; starter-aware `keep` lists on shared `teach` events (`04.06`, `06.02`,
   `19.06`); species-based targeting on `04.04` and `06.02` so extra party members don't break
   slot 2; rival battles take a `rival` argument resolved from the table instead of `why` text.
   Test to 05.02c.
4. **Starter-gated events and per-starter checkpoint order.** A skip condition
   `option:starter=<s>` (with pre-flight needs understanding gated events), plus a route/order
   mechanism in `engine/series` (or `autostory`'s series runner) so `--options starter=charmander`
   can run a different checkpoint sequence over the shared plan pool — e.g. Nugget Bridge / S.S.
   Anne before Misty, and Erika right after Celadon instead of after Blaine — while keeping
   Squirtle's existing IDs and default filename order unchanged.
5. **Charmander early game (Brock and Misty).** Prove the Brock and Misty lines in
   `PokemonSimulation` first: either solo Charmander (Metal Claw grind before Brock; Nugget Bridge
   + S.S. Anne before Misty for level advantage + Mega Kick / Dig + potions), or an early helper
   (Mankey / Oddish). Add any Charmander-only transit/grind checkpoints and watch Brock and Misty
   by hand.
6. **Mid-game route (Erika early, HM carriers, TMs).** Reorder Erika to Celadon arrival; pick a
   non-starter Surf/Strength carrier for `12.01` and `19.06` (a Water carrier like Psyduck,
   Tentacool, or Silph Co.'s Lapras from `16.03b` also covers Waterfall for Sevii, whereas
   Nidoking only covers Surf + Strength); route Charmander's coverage TMs (Brick Break,
   Earthquake, Dragon Claw) with pre-flight needs.
7. **Late fights and Elite Four calcs.** Run a full `PokemonSimulation` study for the Charmander
   route (Koga, Blaine, Sabrina, Giovanni, rival fights `10.03`/`16.03`/`19.03`, and the entire
   Elite Four + Champion gauntlet), producing Charmander's levels, moveset, PP/X-item shopping
   budget, `foe_threats`, `foe_stats`, and battle policies (including Blaze if needed). Test
   through `20.06` on mGBA.
8. **Sevii and Suicune.** Sevii Story `sweeper=charizard` with a Waterfall carrier through
   `17a-to-celio-with-sapphire` (stopping before `17b`), update the guides, then run
   `frlg.roaming_rng --options target=suicune` on mGBA.

Checked by hand: the walk past the rival in the lab, Charmander on the summary, Brock and Misty,
the reordered Erika entry/exit, the first Surf and Strength on a non-starter, the Elite Four
gauntlet, and the starter variable after 01.06.

## Risks

- Reordering checkpoints (Cerulean before Misty, Erika before Koga/Blaine) changes start/end
  positions at the seam and what items/badges are held; each reordered boundary needs a clean
  transit checkpoint and pre-flight check so Squirtle's chain stays untouched.
- Renaming the `squirtle` checkpoint ids would break existing state file names; keep the ids.
- The Elite Four + Champion gauntlet needs a complete simulation pass from scratch: Blastoise's
  levels, moves, X-item budget, and setup policies do not carry over, and Lorelei/Lance/Blue may
  require a higher entry level or a second attacker if solo Charizard's win rate is too low.

## Shortcut: edit the starter variable

`frlg.ace` (arbitrary code execution, `docs/design/FRLG-ACE-Execution.md`) could rewrite the
starter-choice variable on a copy of an existing save before the Sapphire goes to Celio. That
gives Suicune or Entei without a new playthrough, at the cost of an edited save. It is the user's
call whether that is acceptable for the dex.
