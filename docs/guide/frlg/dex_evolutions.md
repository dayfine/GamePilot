# Dex Evolutions

Fills the Pokedex with the evolutions of the shinies [Dex Collection](dex_collection.md) caught,
and readies its Spore catcher. It buys a Fire, a Leaf and a Water Stone at the Celadon Dept.
Store, evolves the boxed shiny Ekans, Oddish and Growlithe at Celadon's PC into Arbok, Gloom,
Vileplume and Arcanine (one of each line stays unevolved), then stores the old Parasect and
levels the shiny Spore Parasect to Lv 50 at the party's lead.

Last, it takes 60 Rare Candies from the PC's item storage for the catches and evolutions to come.

<!-- generated:backends -->
Runs on: the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save outside the Celadon Dept. Store's west door, where [Supplies](supplies.md) ends, with
  ¥6,300 for the three stones.
- Bring 32 Rare Candies ([Team Training](team_training.md)): 9 for the evolutions and 23 for the
  Parasect. The pre-flight counts one per leveling event, not the full count.
- `04-pc-rare-candies` needs at least 60 Rare Candies in the PC's item storage (console B's hold
  the stack [ACE](ace.md) wrote).
- The box the PC opens on must hold the shiny Ekans, Oddish and Growlithe, holding nothing.
- The party is console B's: Parasect, Scyther, Blastoise, Pidgeotto, the Sweet Scent Oddish, and
  the shiny Spore Parasect (Lv 27, from [Catcher Prep](catcher_prep.md)) in slot 6. With another
  party, edit `02-evolve-exclusives`' deposits and swaps.

<!-- generated:needs -->
- pidgeotto in the party (party_swap)
- parasect in the party (pc_deposit)
- scyther holds no Mail (pc_deposit)
- blastoise holds no Mail (pc_deposit)
- parasect holds no Mail (pc_deposit)
- money at least ¥6300 (all the purchases)
- rare-candy at least x4 (candy_level)
- at the start, CeladonCity
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.dex_evolutions --from 01-evolution-stones --to 04-pc-rare-candies --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.dex_evolutions --from 01-evolution-stones --to 04-pc-rare-candies
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-evolution-stones | From outside the Celadon Dept. Store's west door: a Fire, a Leaf and a Water Stone at the Celadon Dept. Store 4F, outside Celadon's Center |
| 02-evolve-exclusives | From outside Celadon's Center: the boxed shiny Ekans, Oddish and Growlithe evolved at Celadon's PC into Arbok, Gloom, Vileplume and Arcanine, the party as it was |
| 03-catcher-parasect | From outside Celadon's Center: the old Parasect stored, the shiny Spore Parasect leading the party, levelled to Lv 50 with Rare Candies, keeping Spore and Stun Spore |
| 04-pc-rare-candies | From outside Celadon's Center: 60 Rare Candies from the PC's item storage to the bag, outside again |

<!-- plans: 053acbe35b34 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-evolution-stones | money at least ¥6300 (mart); at the start, CeladonCity |
| 02-evolve-exclusives | scyther in the party (pc_deposit); blastoise in the party (pc_deposit); pidgeotto in the party (party_swap); scyther holds no Mail (pc_deposit); blastoise holds no Mail (pc_deposit); leaf-stone at least x1 (use_evolution_stone); rare-candy at least x3 (candy_level); fire-stone at least x1 (use_evolution_stone); at the start, CeladonCity |
| 03-catcher-parasect | party includes scyther, blastoise, pidgeotto, scyther in slot 2, blastoise in slot 3, pidgeotto in slot 4; parasect in the party (pc_deposit); parasect holds no Mail (pc_deposit); rare-candy at least x1 (candy_level); at the start, CeladonCity |
| 04-pc-rare-candies | party parasect, scyther, blastoise, pidgeotto, oddish; at the start, CeladonCity |
<!-- /generated -->

## Known limits

- It runs on the Switch only: the mGBA save has no boxed shinies to evolve.
- It does not fly to Celadon: Fly to the town you stand in does not take off, and Supplies ends
  in Celadon. From elsewhere, fly to Celadon and walk to the Dept. Store's west door first.
- The Water Stone is kept for Cloyster, once a shiny Shellder is caught with the Super Rod.

## How it works

- **Stones**: `use_evolution_stone` picks the stone in the bag, uses it on the member and lets the
  evolution scene run (a stone's scene cannot be stopped with B), declining any move offered,
  then checks the member's species on its Summary.
- **Rare Candies**: `candy_level` levels Ekans to Lv 22 (Arbok) and each Oddish to Lv 23 (Gloom),
  declining Glare and Acid. Gloom then takes the Leaf Stone; Growlithe the Fire Stone.
- **The catcher**: `03-catcher-parasect` swaps the shiny Parasect to slot 1, so a deposit by
  species (which takes the last matching member) stores the old one, and levels it to Lv 50 with
  `keep_moves: ["spore", "stun-spore"]`: no move rule may forget them, and Slash (Lv 35) and Growth
  (Lv 43) are declined.
- **Lv 50**: it outlevels every wild catch left (Lv 35 at most) and matches the
  legendary birds; it stops before Giga Drain (Lv 51). The party ends as the catch pair of
  [Catcher Prep](catcher_prep.md): Parasect, Scyther, Blastoise, Pidgeotto, Oddish, slot 6 free.
- **Stored candies**: `04-pc-rare-candies` reads the item storage (`check_item_storage`) and
  withdraws 60 (`withdraw_from_item_storage`); its postcondition counts the bag's gain.
