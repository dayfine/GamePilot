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

## 2. The 18 challenges, fought by the core three

We plan for the save's three core members only, no catches or training for a boss: the
**Fuecoco line** (Fire, Fire/Ghost as Skeledirge; the lead, Crocalor in the 02.24 and 02.28
frames), the **Fletchling line** (Fire/Flying, Fletchinder in 02.28) and the **Ralts line**
(Psychic/Fairy, Gardevoir; Ralts in 02.28). Per boss the question is: does a Fire move hit at least
neutral, and if not, which core member's move does. Moves named are the line's level-up moves or
common TMs; SV relearns any of them from the party menu, so the plan's `moves` and a relearn before
the fight are enough.

| Boss | Kind | Type (ace) | Lv | Badges (cap) | Fire | When Fire is resisted, or better |
|---|---|---|---|---|---|---|
| Klawf | Titan | Rock | 16 | 0 (20) | resisted | Ralts line: Confusion (Psychic, neutral); lead: Bite (Dark, neutral) |
| Katy | Gym | Bug | 15 | 0 (20) | super | |
| Brassius | Gym | Grass (Sudowoodo Rock) | 17 | 1 (25) | super; resisted by Sudowoodo | Sudowoodo: Confusion |
| Bombirdier | Titan | Flying/Dark | 20 | 2 (30) | neutral | Ralts line: Draining Kiss (Fairy, super); never Psychic (Dark: no effect) |
| Giacomo | Star | Dark | 21 | 2 (30) | neutral | Fairy move (super); not Psychic |
| Iono | Gym | Electric (Mismagius Ghost) | 24 | 2 (30) | neutral | Mismagius: Bite (super); keep Fletchinder out (weak to Electric) |
| Mela | Star | Fire | 27 | 3 (35) | resisted | Ralts line: Confusion/Psychic (neutral) |
| Orthworm | Titan | Steel | 29 | 3 (35) | super | |
| Kofu | Gym | Water (Crabominable Fighting/Ice) | 30 | 3 (35) | resisted on Water | Ralts line: Psychic (super on Crabominable, neutral on Water); Veluza: Bite/Hex (super) |
| Atticus | Star | Poison | 33 | 4 (40) | neutral | Ralts line: Psychic (super); not Fairy (resisted) |
| Larry | Gym | Normal (Staraptor) | 36 | 4 (40) | neutral | never Ghost moves (no effect); Fire or Psychic |
| Ryme | Gym, doubles | Ghost (Toxtricity) | 42 | 5 (45) | neutral | Bite/Crunch or Shadow Ball (super); Toxtricity: Psychic (super) |
| Tulip | Gym | Psychic (Gardevoir, Florges Fairy) | 45 | 6 (50) | neutral | Shadow Ball (super on Psychic); not Dark on the Fairy types |
| Great Tusk / Iron Treads | Titan | Ground/Fighting / Ground/Steel | 45 | 7 (55) | neutral / super | Great Tusk: Psychic or Moonblast (super) |
| Grusha | Gym | Ice (Altaria Dragon/Flying) | 48 | 7 (55) | super; resisted by Altaria | Altaria: Moonblast/Dazzling Gleam (super) |
| Ortega | Star | Fairy (Azumarill Water/Fairy) | 51 | 8 (all) | neutral; resisted by Azumarill | Azumarill: Psychic (neutral); not Dark |
| Eri | Star | Fighting (Annihilape Fighting/Ghost) | 56 | 8 (all) | neutral | Ralts line: Psychic/Moonblast (super); Annihilape: Shadow Ball (super); the lead as Skeledirge takes no Fighting moves |
| Dondozo, Tatsugiri | Titan | Water; Dragon/Water | 57 | 8 (all) | resisted | Ralts line: Psychic (neutral) on Dondozo, Moonblast (super) on Tatsugiri |

The Starmobile is a Revavroom (Steel/Poison in the base game, so Fire is super effective; to
confirm on the console). Each Titan unlocks its own ability, whatever the order (Serebii, Path of
Legends; GameFAQs "Ride abilities are tied to specific titans"): Klawf Dash, Bombirdier Swim (ours,
beaten first, gave Swim), Orthworm High jump, Great Tusk/Iron Treads Glide, Dondozo Climb. Swim is
needed to reach Dondozo. Sources: [Serebii gyms](https://www.serebii.net/scarletviolet/gyms.shtml),
[PokemonDB leaders](https://www.pokemondb.net/scarlet-violet/gymleaders-elitefour),
[Serebii Path of Legends](https://serebii.net/scarletviolet/pathoflegends.shtml),
[Serebii Titans](https://www.serebii.net/scarletviolet/titanpokemon.shtml),
[Serebii Starfall Street](https://serebii.net/scarletviolet/starfallstreet.shtml),
[GameFAQs](https://gamefaqs.gamespot.com/boards/359434-pokemon-violet/80248956).

## 2b. Obedience: what the badges let us use

| Badges | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|---|
| Obeys up to met level | 20 | 25 | 30 | 35 | 40 | 45 | 50 | 55 | all |

The check is the Pokémon's **met level** (where it was caught or received) against the cap, not its
current level, and the original trainer no longer matters: a member met under the cap and raised
past it still obeys. The per-badge values are inferred from the sources' pattern (20 with no badge,
five more per badge, all at 8), not read from a table in them. The "Badges (cap)" column above is the badges held before
each boss in this plan's order. So:

- Our core three, met early at low levels, always obey; grinding them past the cap is safe.
- A HOME Lv 100 transfer (met at 100) obeys only with all 8 badges: an option for the Elite Four,
  Area Zero and the DLC, not for any of the 18 challenges before the last gym.
- A wild catch met above the cap (a high-level spawn) will not obey until enough badges.

Sources: [Sportskeeda](https://www.sportskeeda.com/pokemon/pokemon-scarlet-violet-guide-obedience-level-badge-requirements),
[Smogon research post](https://www.smogon.com/forums/goto/post?id=9395800),
[Game8](https://game8.co/games/Pokemon-Scarlet-Violet/archives/395917).

## 3. Map sequence: the flypoint graph, not PA's order

The roadmap (`docs/roadmap/sv-autostory-route.md`) keeps PA's segment order to reuse its
approaches. The progression layer instead picks the next boss from those **reachable** (flypoints
registered in `sv/fly_places/fly_places.json`, abilities unlocked by `Ability_gate`) and **ready**
(the party's level and matchup for it). Order of readiness by level is roughly the table's order;
the hard gates are Swim before Dondozo and the eight badges before the League. A boss not ready
yet is skipped for the next reachable one, as FRLG left Erika; the series records which are done.

## 4. EXP ledger: required battles, then candies

The level each core member reaches from the **required battles only** (120 Pokémon: Nemona, Arven,
the Mesagoza grunts, required gym-test trainers, leaders, Titans both phases, Star gate trainers,
bosses and Starmobiles), in Marriland's level order, with the Gen 9 formula: per KO,
`EXP = b·L/5 · 1/s · ((2L+10)/(L+Lp+10))^2.5 + 1`, `b` the foe's base EXP, `L` its level, `Lp`
ours, no trainer bonus since Gen 7, `s = 1` for the lead (assumed to take every KO) and `s = 2`
for the other two (Exp. Share, always on). Growth: Fuecoco and Fletchling lines Medium Slow, Ralts
line Slow. The lead starts at Lv 5, the other two join at Lv 10 before Klawf. Not counted: wild
battles on walks, catches, the Star Barrages and dex candies.

| Boss | Boss Lv | Lead (Fuecoco line) | Fletchling line | Ralts line | Lead's gap |
|---|---|---|---|---|---|
| Klawf | 16 | 14 | 13 | 11 | 2 |
| Katy | 15 | 15 | 13 | 12 | 0 |
| Brassius | 17 | 17 | 14 | 13 | 0 |
| Bombirdier | 20 | 20 | 17 | 14 | 0 |
| Giacomo | 21 | 21 | 18 | 15 | 0 |
| Iono | 24 | 24 | 21 | 18 | 0 |
| Mela | 27 | 26 | 22 | 19 | 1 |
| Orthworm | 29 | 27 | 23 | 21 | 2 |
| Kofu | 30 | 29 | 25 | 22 | 1 |
| Atticus | 33 | 31 | 27 | 24 | 2 |
| Larry | 36 | 33 | 28 | 25 | 3 |
| Ryme | 42 | 38 | 32 | 29 | 4 |
| Tulip | 45 | 43 | 36 | 33 | 2 |
| Great Tusk / Iron Treads | 45 | 44 | 37 | 34 | 1 |
| Grusha | 48 | 45 | 38 | 35 | 3 |
| Ortega | 51 | 47 | 40 | 36 | 4 |
| Eri | 56 | 49 | 41 | 38 | 7 |
| Dondozo | 57 | 50 | 42 | 39 | 7 |
| Elite Four (Rika to Hassel) | 58-61 | 51-56 | 44-47 | 40-44 | 5-7 |
| Geeta | 62 | 57 | 49 | 46 | 5 |
| Nemona | 66 | 59 | 50 | 47 | 7 |

Required battles alone keep the lead at the bosses' level until Larry and fall 4 to 7 behind from
Ryme on; the other two fall far behind, and the Ralts line, which carries the resisted-Fire fights
(Klawf, Mela, Kofu, Eri, Dondozo), is the one most short of levels. What closes the gap:

| Source | Gives | Notes |
|---|---|---|
| Dex milestones (caught 50 to 350) | Exp. Candy S x5, M x11, L x11: 147,000 EXP | feed the Ralts line: Slow, Lv 39 is 74,000, Lv 50 is 156,000 |
| Jacq (caught 30/100/200/400) | False Swipe TM x5, Ultra x20, Quick x20, Shiny Charm | no EXP |
| Catches and walk wild battles | a defeat's EXP each, scaled by level | the console's lead was Lv 35 at Bombirdier (Lv 20) from these |
| Star Barrage auto battles | less than a full battle (fraction unconfirmed) | first three party members |

So the plan per boss is the gap: a boss whose gap is above 0 for the member that must carry it gets
a grind or candy step before it (FRLG's `grind_check`). Sources:
[Marriland walkthrough](https://marriland.com/scarlet-violet/walkthrough/) (battles and levels),
[PokemonDB](https://pokemondb.net/pokedex/klawf) (base EXP),
[Bulbapedia Experience](https://bulbapedia.bulbagarden.net/wiki/Experience) (formula, Exp. Share 50%,
seen as search excerpts),
[Serebii dex completion](https://serebii.net/scarletviolet/pokedexcompletion.shtml),
[Bulbapedia Exp. Candy](https://bulbapedia.bulbagarden.net/wiki/Exp._Candy),
[Pokémon SV site on auto battles](https://scarletviolet.pokemon.com/en-us/trainers-guide/battling-pokemon/).
Unconfirmed: SV's Exp. Share fraction, auto-battle EXP, Star Barrage levels, the Starmobile's base
EXP (Revavroom's 175 used).

## 5. After the gyms, and whether we need a HOME team

| Fight | Highest Lv |
|---|---|
| Elite Four Rika, Poppy, Larry, Hassel | 58, 59, 60, 61 |
| Top Champion Geeta | 62 |
| Nemona, final | 66 |
| Area Zero stations; Zero Lab AI professor | 64; 67, then Koraidon/Miraidon 72 |
| DLC: Blueberry Elite Four; Kieran (Indigo Disk) | 78-80; 80-82 |

PA's AutoStory answers "yes" from checkpoint 021 on: a Lv 100 Gardevoir via HOME
(`docs/roadmap/sv-autostory-port.md`); by obedience (section 2b) such a transfer only obeys with 8
badges, so for us it can only serve the Elite Four, Area Zero and the DLC. From required battles alone our lead reaches the League
at about Lv 51 to 57, 5 to 7 under the Elite Four, and the other two in the 40s (section 4); the
Zero Lab's 72 and the DLC's 80 are out of reach without a transfer or long grinding. Whether a local team at Lv L wins is a simulation question:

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

- The gap: grind before each boss with a gap above 0, or feed the dex candies to the Ralts line
  first?
- A HOME team for the League and Zero Lab, or local only with grinding until the sim says 50%?
- Should `moves` (#899) leave out a resisted slot, or demote it so a long fight keeps a move?
