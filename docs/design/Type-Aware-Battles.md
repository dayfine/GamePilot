# SV battle preparation: boss fights planned like FRLG's (draft, 2026-12-06)

Status: **design only**. Asked by the user for SV AutoStory: "we should also periodically take some
times to revise our moves and get prepared for the battle ahead, e.g. again water type we should
not use fire move". Reviewed on #894: start from what FRLG AutoStory already does ("I want to make
sure we are not rediscovering the same thing every single time"), then add an SV progression plan
built on the 18 boss fights.

## 1. What FRLG already does, and what SV reuses

FRLG practice (the user's, and the authored plans in PokemonSimulation
`data/story/frlg-authored/`): every strong boss is planned in advance with EXP and moves (Mega
Kick from the Route 4 tutor for Lt. Surge, Blizzard for the Elite Four); bosses are reordered by
matchup (Erika left until much later, once the water starter is strong: Pokeguy's route fights her
after Koga and Blaine, PokemonSimulation `docs/progression/pokeguy-route.md`); each strong boss
fight is its own checkpoint. SV is easier: any move once known can be relearned at any time from
the party menu, so "moves for the next boss" costs a menu trip, not a tutor or a TM.

| Mechanism | FRLG today | Shared (moves to `src/pokemon`) | SV-only |
|---|---|---|---|
| Battle loop | `Pokemon_battle.Scripted_battle` on `Battle.game_steps` | already shared | `Sv_actions.Battle_steps` adapter |
| Move order per battle | `Battle_script.Attack.slots` | already shared | plan's `moves` on `trainer_battle` / `titan_battle` (#899) |
| Who attacks, with what | `Frlg_battle.Attack_choice` (damaging moves only, strongest first) + `Move_powers` (power, effect per move) | `Attack_choice` moves to `src/pokemon` (its doc says so once a second game uses it); a type field joins `Move_powers` | SV move data file (from Packages, as FRLG's `extract_frlg_move_powers.py`) |
| Read the party's moves before a fight | `Party_summary.read` + `Trainer_attackers.read/plan` (summary pages, one pass, then back) | the pattern: read before, choose, then fight | SV summary reader (fork's `PokemonSV_PokemonMovesReader`, OCR, used by `confirm_lead_pokemon_moves`) |
| Change a move before a boss | `teach` game action (tutor/TM, `forget`), `once_per_save` | the plan kind's shape (`move`, `slot`, `forget`) | relearn from the party menu (no item); `Overworld_menu.swap_moves` reorders |
| Enough EXP for the boss | `grind` / `grind_check` (`beat`: trainer id, `chance`: 50, the sim decides whether to grind) | `grind_check`'s contract: a sim answers "wins >= chance at this level?" | SV grinding spot and sim adapter (section 5) |
| Boss = own checkpoint | 00.14 Mega Kick, 00.14c Misty, 00.24 Surge after `grind_check` | engine already does it | split SV plans at each boss (02.09 Katy and 02.24 Bombirdier already are) |
| In-battle effectiveness | none (FRLG draws no labels) | `Move_choice` (best label, plan order on ties) | SV's move cards show the label (02.05 frames: Ember "Super effective" on Kricketune); reader to write |

Nothing above needs a new idea. The SV work is the adapters (summary reader, label reader, move
data, sim) and the plans.

## 2. The 18 challenges

Levels are each boss's highest. Matchups assume our saves' Fuecoco line (Fire, later
Fire/Ghost Skeledirge) plus local catches; the plan names the lead and its `moves` per fight.

| Boss | Kind | Type | Lv | Unlocks | Plan |
|---|---|---|---|---|---|
| Katy | Gym | Bug | 15 | | Fire (done: 02.09, Tera + Potions) |
| Klawf | Titan | Rock | 16 | Dash | Water/Grass/Fighting; not Fire |
| Brassius | Gym | Grass | 17 | | Fire |
| Bombirdier | Titan | Flying/Dark | 20 | Swim | Electric/Rock/Fairy (Pawmo) |
| Giacomo | Star | Dark | 21 | | Fighting/Fairy/Bug |
| Iono | Gym | Electric (Mismagius Ghost) | 24 | | Ground; Dark for Mismagius |
| Mela | Star | Fire | 27 | | Water/Ground/Rock; not Fire |
| Orthworm | Titan | Steel | 29 | High jump | Fire |
| Kofu | Gym | Water | 30 | | Grass/Electric; not Fire |
| Atticus | Star | Poison | 33 | | Ground/Psychic |
| Larry | Gym | Normal (Staraptor) | 36 | | Fighting; Ghost lead is immune to Normal |
| Ryme | Gym (double) | Ghost | 42 | | Dark/Ghost; doubles: `double` |
| Tulip | Gym | Psychic | 45 | | Ghost/Dark (Skeledirge) |
| Great Tusk / Iron Treads | Titan | Ground/Fighting / Ground/Steel | 45 | Glide | Water (both); Fire also for Treads |
| Grusha | Gym | Ice (Altaria) | 48 | | Fire; Rock/Fairy for Altaria |
| Ortega | Star | Fairy | 51 | | Steel/Poison/Fire |
| Eri | Star | Fighting | 56 | | Psychic/Flying/Fairy; Ghost immune |
| Dondozo + Tatsugiri | Titan | Water; Dragon/Water | 57 | Climb | Electric/Grass; Fairy/Dragon |

Each Titan unlocks its own ability, whatever the order (Serebii, Path of Legends; GameFAQs "Ride
abilities are tied to specific titans"): our Bombirdier, beaten before Klawf, gave Swim. Swim is
needed to reach Dondozo. Sources: [Serebii gyms](https://www.serebii.net/scarletviolet/gyms.shtml),
[PokemonDB leaders](https://www.pokemondb.net/scarlet-violet/gymleaders-elitefour),
[Serebii Path of Legends](https://serebii.net/scarletviolet/pathoflegends.shtml),
[Serebii Titans](https://www.serebii.net/scarletviolet/titanpokemon.shtml),
[Serebii Starfall Street](https://serebii.net/scarletviolet/starfallstreet.shtml),
[GameFAQs](https://gamefaqs.gamespot.com/boards/359434-pokemon-violet/80248956). Unconfirmed: the
second-phase levels of Orthworm and Great Tusk/Iron Treads, and Starmobile levels (sources differ
by one).

## 3. Map sequence: the flypoint graph, not PA's order

The roadmap (`docs/roadmap/sv-autostory-route.md`) keeps PA's segment order to reuse its
approaches. The progression layer instead picks the next boss from those **reachable** (flypoints
registered in `sv/fly_places/fly_places.json`, abilities unlocked by `Ability_gate`) and **ready**
(the party's level and matchup for it). Order of readiness by level is roughly the table's order;
the hard gates are Swim before Dondozo and the eight badges before the League. A boss not ready
yet is skipped for the next reachable one, as FRLG left Erika; the series records which are done.

## 4. Dex rewards and EXP

| Source | What it gives | EXP |
|---|---|---|
| Jacq, Paldea dex caught 30/100/200/400 | False Swipe TM x5, Ultra Ball x20, Quick Ball x20, Shiny Charm | none |
| Dex milestones (caught 50 to 350) | Exp. Candy S x5, M x11, L x11 (plus balls, stones, sellables) | 147,000 in all |
| Catching | EXP as for a defeat, Exp. Share always on | scaled by level (Gen 5-style formula) |

No Rare Candies in either list. 147,000 EXP is one starter (Medium Slow) from Lv 40 to about Lv
59, or about 24,500 each over six. Catching gives far more: each catch is a defeat's EXP, scaled
down for a low-level foe. No community estimate of team level after 400 catches was found; a rough
one, story battles included, is the low to mid 60s for the battler and less for the rest. So **Lv
50 is enough for 15 of the 18** (all up to Grusha's 48), not for Ortega 51, Eri 56 and Dondozo 57,
which want about 55 to 60. Sources: [Serebii dex completion](https://serebii.net/scarletviolet/pokedexcompletion.shtml),
[Bulbapedia Exp. Candy](https://bulbapedia.bulbagarden.net/wiki/Exp._Candy),
[Bulbapedia Experience](https://bulbapedia.bulbagarden.net/wiki/Experience),
[Game8 Exp. Share](https://game8.co/games/Pokemon-Scarlet-Violet/archives/386264). Unconfirmed: the
Exp. Share fraction for members that did not battle.

## 5. After the gyms, and whether we need a HOME team

| Fight | Highest Lv |
|---|---|
| Elite Four Rika, Poppy, Larry, Hassel | 58, 59, 60, 61 |
| Top Champion Geeta | 62 |
| Nemona, final | 66 |
| Area Zero stations; Zero Lab AI professor | 64; 67, then Koraidon/Miraidon 72 |
| DLC: Blueberry Elite Four; Kieran (Indigo Disk) | 78-80; 80-82 |

PA's AutoStory answers "yes" from checkpoint 021 on: a Lv 100 Gardevoir via HOME
(`docs/roadmap/sv-autostory-port.md`). Our local team reaches the League in the low 60s at best,
level with the Elite Four and under the Zero Lab's 72; the DLC is out of reach without a transfer
or long grinding. Whether a local team at Lv L wins is a simulation question:

- **What exists**: PokemonSimulation's `engines/frlg-showdown` (Showdown + Smogon calc fixed to Gen
  3, FRLG story AI, EXP progression) answers FRLG's `grind_check`; nothing for SV.
- **What an SV answer needs**: a Gen 9 adapter (Showdown has Gen 9 mechanics, Tera included); each
  boss's party with moves, items, Tera type and AI (from the game data, as FRLG's from pret);
  our party's species, level, stats and moves (the summary reader, or estimated from level); doubles
  for Ryme and the Zero Lab; Exp. Share in the progression model.
- **Its output**: win rate per boss at level L with team T, and the level where it passes 50% (the
  `grind_check` contract), so the plan says "grind to L" or "HOME team" per fight with evidence.

## 6. Stages

1. **Plan `moves`** on `trainer_battle` and `titan_battle` ([#895](https://github.com/dayfine/GamePilot/issues/895), [#899](https://github.com/dayfine/GamePilot/pull/899)): hand-written per boss from the table.
2. **Effectiveness label reader** ([#896](https://github.com/dayfine/GamePilot/issues/896)): needs 1080p move-menu frames.
3. **`Attack_choice` to `src/pokemon` and `Move_choice`** ([#897](https://github.com/dayfine/GamePilot/issues/897)): labels first, plan order as tie-break, FRLG unchanged.
4. **SV prepare event** ([#898](https://github.com/dayfine/GamePilot/issues/898)): `lead` and a `relearn` (FRLG's `teach` shape, no item), with an SV summary reader to check the lead's moves.
5. **Progression layer**: the boss table as data, next boss = reachable and ready.
6. **SV battle sim**: Gen 9 adapter in PokemonSimulation, then `grind_check` for SV.

## Open questions

- Is the starter line the plan's anchor (Skeledirge here), or should each boss table row name a
  catch to make for it (Pawmo for Bombirdier, a Water type for Klawf and Mela)?
- A HOME team for the League and Zero Lab, or local only with grinding until the sim says 50%?
- Should `moves` (#899) leave out a resisted slot, or demote it so a long fight keeps a move?
