# Tyrogue Evolution

Makes a spare shiny Tyrogue a Hitmontop and stores it in Hitmontop's living-dex slot. A Tyrogue
becomes Hitmontop at level 20 only when its Attack equals its Defense, so any shiny one will do:
the program works out its Attack and Defense IVs, gives it the Protein or Iron that makes the two
equal, and only then lets it evolve.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Have FireRed's National Dex. The pre-flight does not check for it. Without it the game itself stops the evolution, and the program fails with `species_wrong` after the candies and vitamins are used; nothing is saved.
- Save outdoors in Kanto with a Pokemon that knows Fly in the party. From the Sevii Islands, take the ferry first.
- Have a spare shiny Tyrogue in the PC with a party slot free, or in the party. It must not have battled or had vitamins, and the lower its level the better: a freshly hatched one is ideal.
- Keep the Tyrogue you want to stay a Tyrogue in its living-dex slot (Box 6, position 18, counted from 0). The program never takes that one from the PC. In the party it can't tell the two apart, and it stops when it sees two.
- Carry one Rare Candy per level up to 20 (15 for a level 5 Tyrogue).
- Up to 10 Protein or 10 Iron are needed, usually about 4. They cost 9,800 each at the Celadon Dept. Store. [Dex Collection](dex_collection.md) has a trip there that sells Rare Candies, 2,400 each.

<!-- generated:needs -->
- 1 free party slot (joining: tyrogue in 02-evolve-tyrogue)
- a member knows fly (fly)
- the thunder badge (fly)
- money at least ¥196000 (all the purchases)
- rare-candy at least x1 (evolve_tyrogue)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

Do not start with the shopping step. In this order:

1. Run the evolution step first, with no vitamins in the bag. If the Tyrogue needs some, it stops
   with `vitamins_short`, names what is short, and saves nothing.
2. Run the shopping step with exactly those numbers, and give both, a 0 too: for example
   `--options protein=4 --options iron=0`.
3. Run the evolution step again.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `from` | box \| party | default `box` | where the spare Tyrogue is: a PC box, or the party already |
| `box` | 1 to 14 | optional | the spare's PC box, with position; without both, the first Tyrogue outside its living-dex slot |
| `position` | 0 to 29 | optional | the spare's place in its box as a box census counts it: from 0, row by row, six to a row |
| `protein` | 0 to 10 | default `10` | how many Protein to buy |
| `iron` | 0 to 10 | default `10` | how many Iron to buy |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

**The commands below run both steps, shopping first. Without counts that buys 10 Protein and 10 Iron
for ¥196,000 and saves, before the program knows what the Tyrogue needs.** To run one step alone,
name its checkpoint in both `--from` and `--to`.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.tyrogue_evolution --from 01-buy-vitamins --to 02-evolve-tyrogue --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.tyrogue_evolution --from 01-buy-vitamins --to 02-evolve-tyrogue --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.tyrogue_evolution --from 01-buy-vitamins --to 02-evolve-tyrogue
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-buy-vitamins | From outdoors in Kanto: Protein and Iron from the Celadon Dept. Store's 5F |
| 02-evolve-tyrogue | From outdoors in Kanto: a spare shiny Tyrogue made a Hitmontop at the Celadon Center, put in its living-dex slot |

<!-- plans: 8383a2a23e73 -->
<!-- /generated -->

In the evolution, the program:

1. Reads the Tyrogue's star, level, nature and stats on its summary.
2. Gives it Rare Candies up to level 19 and reads the stats at each level. Together these leave only IVs that need the same vitamins.
3. Works out the fewest Protein or Iron that make Attack equal Defense at level 20.
4. Gives them one at a time and checks the stats after each.
5. Gives the last Rare Candy, checks that the summary shows a shiny Hitmontop, and stores it.

## When it stops

The game is saved only after the Hitmontop is stored. After any earlier stop, loading the save gives
back the Tyrogue, the candies and the vitamins.

| It says | What to do |
|---|---|
| `vitamins_short` | Buy the missing Protein or Iron it names, and no more. |
| `species_wrong` after the last candy | It did not become a Hitmontop. Check that the game has the National Dex. |
| `vitamins_cannot` | Vitamins can't make this Tyrogue's stats equal at level 20. It needs EVs from battles, which this program does not do; use another spare. |
| `ivs_unsure` | It was read at too few levels. Use a spare at a lower level. |
| `stats_inconsistent` | A stat was misread, or the Tyrogue has battled or had vitamins. |
| `two_tyrogues` | Put the Tyrogue you want to keep in the PC. |

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-buy-vitamins | a member knows fly (fly); the thunder badge (fly); money at least ¥196000 (mart); at the start, anywhere outdoors where Fly works |
| 02-evolve-tyrogue | a member knows fly (fly); the thunder badge (fly); rare-candy at least x1 (evolve_tyrogue); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## Known limits

- About one Tyrogue in nine can't be made a Hitmontop with vitamins at level 20.
- A Tyrogue first read above level 10 or so may not give enough readings to be sure of its IVs.
