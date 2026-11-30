# Dex Evolutions

Fills the Pokedex with the evolutions of the shinies [Dex Collection](dex_collection.md) caught,
and readies its Spore catcher. It buys a Fire, a Leaf and a Water Stone at the Celadon Dept.
Store (each only when the bag holds none), stores the old Parasect and levels the Spore Parasect to
Lv 50 at the party's lead, then evolves the boxed shiny Ekans, Oddish and Growlithe at Celadon's
PC, one at a time in the slot the old Parasect left, into Arbok, Gloom, Vileplume and Arcanine.

Then it takes 60 Rare Candies from the PC's item storage for the catches and evolutions to come,
unless the bag holds 60 already.

Last, `05-moon-stone-wigglytuff` evolves one of the two boxed
shiny Jigglypuff ([Dex Collection](dex_collection.md)'s `24-switch-jigglypuff`) into Wigglytuff
with a Moon Stone (Wigglytuff is not wild in FireRed), from outside Celadon's Center where `04`
ends, in one free party slot. Once the Pokédex has Wigglytuff it does nothing, so a rerun keeps
the other Jigglypuff.

Then each line with a spare shiny evolves one the same way and keeps the other unevolved for the
dex (user, 2026-11-30). Each takes the Rare Candies it needs from the PC's item storage first,
unless the bag holds them, and does nothing once the Pokédex has its evolution.

- `06`: a Horsea fed Rare Candies to Lv 32 (Seadra).
- `07`: a Shellder given the Water Stone (Cloyster), holding an item or not.
- `08`: a Dratini fed to Lv 30 (Dragonair).
- `09`: another Dratini fed to Lv 55 (Dragonite); the third is kept.
- `10`: a Meowth fed to Lv 28 (Persian).
- `11`: a Thunder Stone bought, and a Pikachu evolved with it (Raichu).
- `12`: a Clefairy given a Moon Stone (Clefable).

<!-- generated:backends -->
Runs on: the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save outside the Celadon Dept. Store's west door, where [Supplies](supplies.md) ends, with
  ¥6,300 for the three stones.
- Bring 32 Rare Candies ([Team Training](team_training.md)): 9 for the evolutions and 23 for the
  Parasect. The pre-flight counts one per leveling event, not the full count.
- A party of six: an old Parasect leading and the Spore Parasect from
  [Catcher Prep](catcher_prep.md) (Lv 27) last, in slot 6. Storing the old one leaves the one free
  slot each evolution uses; the other four members stay as they are.
- In the box the PC opens on, or the box before or after it: a shiny Ekans, two shiny Oddish below
  Lv 23 and a shiny Growlithe, holding nothing. A withdraw searches those three boxes, in that
  order, and fails naming all three when the Pokémon is in none of them.
- In the PC's item storage: a stack of at least 60 Rare Candies (from [ACE](ace.md), say), and
  room for 60 more in the bag. `06` to `10` feed about 76 more (16, 12, 37, 11, from the
  catches' levels: Horsea 16, Dratini 18, Meowth 17).
- For `06` to `12`: two shiny Horsea, Shellder, Meowth, Pikachu and Clefairy and three shiny
  Dratini in those boxes, a Water Stone (`01`), ¥2,100 for the Thunder Stone, and a second Moon
  Stone (none is sold).

The pre-flight does not check the last three items (see Known limits).

<!-- generated:needs -->
- parasect in the party (pc_deposit)
- parasect holds no Mail (pc_deposit)
- money at least ¥8400 (all the purchases)
- rare-candy at least x9 (candy_level)
- moon-stone at least x2 (use_evolution_stone)
- at the start, CeladonCity
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.dex_evolutions --from 01-evolution-stones --to 12-moon-stone-clefable --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.dex_evolutions --from 01-evolution-stones --to 12-moon-stone-clefable
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-evolution-stones | From outside the Celadon Dept. Store's west door: a Fire, a Leaf and a Water Stone at the Celadon Dept. Store 4F, outside Celadon's Center |
| 02-catcher-parasect | From outside Celadon's Center: the old Parasect stored, the Spore Parasect leading the party, levelled to Lv 50 with Rare Candies, keeping Spore and Stun Spore |
| 03-evolve-exclusives | From outside Celadon's Center: the boxed shiny Ekans, Oddish and Growlithe evolved one at a time at Celadon's PC into Arbok, Gloom, Vileplume and Arcanine, and stored again |
| 04-pc-rare-candies | From outside Celadon's Center: 60 Rare Candies from the PC's item storage to the bag, outside again |
| 05-moon-stone-wigglytuff | From outside Celadon's Center: one boxed shiny Jigglypuff evolved into Wigglytuff with a Moon Stone at Celadon's PC, and stored again |
| 06-candy-seadra | From outside Celadon's Center: one of the two boxed shiny Horsea fed Rare Candies to Lv 32 at Celadon's PC, evolved into Seadra, and stored again |
| 07-water-stone-cloyster | From outside Celadon's Center: one of the two boxed shiny Shellder evolved into Cloyster with a Water Stone at Celadon's PC, and stored again |
| 08-candy-dragonair | From outside Celadon's Center: one of the three boxed shiny Dratini fed Rare Candies to Lv 30 at Celadon's PC, evolved into Dragonair, and stored again |
| 09-candy-dragonite | From outside Celadon's Center: another of the boxed shiny Dratini fed Rare Candies to Lv 55 at Celadon's PC, evolved through Dragonair into Dragonite, and stored again |
| 10-candy-persian | From outside Celadon's Center: one of the two boxed shiny Meowth fed Rare Candies to Lv 28 at Celadon's PC, evolved into Persian, and stored again |
| 11-thunder-stone-raichu | From outside Celadon's Center: a Thunder Stone at the Celadon Dept. Store 4F, then one of the two boxed shiny Pikachu evolved into Raichu with it at Celadon's PC, and stored again |
| 12-moon-stone-clefable | From outside Celadon's Center: one of the two boxed shiny Clefairy evolved into Clefable with a Moon Stone at Celadon's PC, and stored again |

<!-- plans: ab8fd96ec804 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-evolution-stones | money at least ¥6300 (mart, mart, mart); at the start, CeladonCity |
| 02-catcher-parasect | parasect in the party (pc_deposit); parasect holds no Mail (pc_deposit); fire-stone at least x1 (promised before); leaf-stone at least x1 (promised before); water-stone at least x1 (promised before); rare-candy at least x1 (candy_level); at the start, CeladonCity |
| 03-evolve-exclusives | party includes parasect in slot 1; leaf-stone at least x1 (use_evolution_stone); rare-candy at least x3 (candy_level); fire-stone at least x1 (use_evolution_stone); at the start, CeladonCity |
| 04-pc-rare-candies | at the start, CeladonCity |
| 05-moon-stone-wigglytuff | rare-candy at least x60 (promised before); moon-stone at least x1 (use_evolution_stone); at the start, CeladonCity |
| 06-candy-seadra | rare-candy at least x1 (candy_level); at the start, CeladonCity |
| 07-water-stone-cloyster | water-stone at least x1 (use_evolution_stone); at the start, CeladonCity |
| 08-candy-dragonair | rare-candy at least x1 (candy_level); at the start, CeladonCity |
| 09-candy-dragonite | rare-candy at least x2 (candy_level); at the start, CeladonCity |
| 10-candy-persian | rare-candy at least x1 (candy_level); at the start, CeladonCity |
| 11-thunder-stone-raichu | money at least ¥2100 (mart); at the start, CeladonCity |
| 12-moon-stone-clefable | moon-stone at least x1 (use_evolution_stone); at the start, CeladonCity |
<!-- /generated -->

## Known limits

- It runs on the Switch only: the mGBA save has no boxed shinies to evolve.
- It does not fly to Celadon: Fly to the town you stand in does not take off, and Supplies ends
  in Celadon. From elsewhere, fly to Celadon and walk to the Dept. Store's west door first.
- The Water Stone is kept for `07`'s Cloyster.
- The pre-flight reads neither the PC's boxes nor its item storage, nor which Parasect knows Spore.
  A missing shiny fails its `pc_withdraw`, and a stack under 60 fails `withdraw_from_item_storage`
  before anything is taken.
- `02-catcher-parasect` swaps slots 1 and 6 because neither a swap nor a deposit can name a
  member by the moves it lacks. With the Spore Parasect elsewhere, the deposit stores the wrong
  one, and the leveling then fails before any candy (`no_member_keeping`).
- Each Oddish is leveled by slot 6, the slot a withdraw fills in a party of five: the party's own
  Oddish would match by species first. With fewer members the withdrawn one is elsewhere.
- `03`'s evolutions have no `skip_if`: no condition reads the box or the Pokédex's owned entries,
  so a rerun of `03-evolve-exclusives` evolves the next shinies of each species the box holds.
  `05` to `12` skip once their evolution is seen (`pokedex_seen`, which also counts one only seen in a
  trainer's battle: then evolve by hand).
- Tested on the Switch on one save (2026-11-29), with the evolutions before the catcher: this
  order is not yet run there.

## How it works

- **Stones**: `use_evolution_stone` picks the stone in the bag, uses it on the member and lets the
  evolution scene run (a stone's scene cannot be stopped with B), declining any move offered,
  then checks the member's species on its Summary.
- **Rare Candies**: `candy_level` levels Ekans to Lv 22 (Arbok) and each Oddish to Lv 23 (Gloom),
  declining Glare and Acid. Gloom then takes the Leaf Stone; Growlithe the Fire Stone.
- **The catcher**: `02-catcher-parasect` swaps the Spore Parasect to slot 1, so a deposit by
  species (which takes the last matching member) stores the old one, and levels it to Lv 50 with
  `keep_moves: ["spore", "stun-spore"]`: the member is found by those moves, no move rule may forget
  them, and Slash (Lv 35) and Growth (Lv 43) are declined.
- **Lv 50**: it outlevels every wild catch left (Lv 35 at most) and matches the
  legendary birds; it stops before Giga Drain (Lv 51). The Spore Parasect ends leading the party,
  with a slot free.
- **One at a time**: `03-evolve-exclusives` withdraws each shiny into the free slot, evolves it and
  stores it before the next, so it needs one free slot and leaves the party as it came.
- **Stored candies**: `04-pc-rare-candies` reads the item storage (`check_item_storage`) and
  withdraws 60 (`withdraw_from_item_storage`), both skipped when the bag holds 60; its
  postcondition is at least 60 in the bag.
