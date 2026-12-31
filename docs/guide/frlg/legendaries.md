# Legendaries

Catches the FireRed legendaries one chain at a time, each one shiny through
[Static RNG](static_rng.md)'s timing: Zapdos in the Power Plant, Articuno in the Seafoam Islands,
Moltres on Mt. Ember, Mewtwo in Cerulean Cave, Ho-Oh and Lugia on Navel Rock and Deoxys on Birth
Island. Each chain walks from the outdoors to the legendary, saves facing it, catches it in a
Luxury Ball and checks the shiny star on its Summary.

The chains are numbered in tens, so one legendary is one `--from`/`--to` range: Zapdos `00`-`03`,
Articuno `10`-`17`, Moltres `20`-`23`, Mewtwo `30`-`33`, Ho-Oh and Lugia `40`-`45` (`46` restocks
medicine), Deoxys `50`-`53`.

Each chain starts anywhere outdoors and ends outside a Kanto Pokémon Center with the
catch in the PC and the party healed, saved, so any chain can follow any other, or a
[Dex Collection](dex_collection.md) catch. They were
[Dex Collection](dex_collection.md)'s `26`-`32` and `72`-`77` and the unregistered
`navel_rock/` and `birth_island/` folders.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Lead with a Spore Parasect and a False Swipe Scyther ([Catcher Prep](catcher_prep.md)), a
  Lv 100 Blastoise as the sweeper (and Mewtwo's wall, slot 4). Bring Luxury Balls,
  Full Heals and Hyper Potions, and Escape Ropes for the caves.
- Supply your trainer ID and secret ID as for [Static RNG](static_rng.md)
  (`--options tid=N --options sid=N`, `GAMEPILOT_FRLG_TID` / `GAMEPILOT_FRLG_SID`, or
  `trainer_ids.json`).
- Navel Rock and Birth Island need the Mystic and Aurora Tickets in the bag (here from
  [ACE](ace.md)); Mt. Ember needs the Rainbow Pass ([Sevii Story](sevii_story.md)), and Mewtwo
  the Sevii story's end, when the Cerulean Cave guard has gone.
- Each catch joins the party, so keep a free slot for each legendary in the range you run.

<!-- generated:needs -->
- 2 free party slots (joining: zapdos in 02-zapdos, articuno in 16-articuno, moltres in 22-moltres, mewtwo in 32-mewtwo, ho-oh in 42-ho-oh, lugia in 44-lugia, deoxys in 52-deoxys)
- a free party slot
- blastoise in the party (party_swap)
- parasect in the party (party_swap)
- a member knows fly (fly)
- a member knows surf (surf)
- a member knows strength (push_boulder)
- the thunder badge (fly)
- the soul badge (surf)
- the rainbow badge (push_boulder)
- money at least ¥42500 (all the purchases)
- escape-rope at least x2 (use_item)
- full-heal at least x14 (heal_party)
- hyper-potion at least x14 (heal_party)
- luxury-ball at least x1296 (static_rng)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `sweeper` | text | default `blastoise` | party member that leads and sweeps battles (species slug) |
| `shiny` | true \| false | default `true` | true: timed RNG shiny catch or claim (default); false: regular encounter and catch or direct gift claim, skipping RNG resets and shiny checks |
| `ball` | poke-ball \| great-ball \| ultra-ball \| luxury-ball | optional | the ball to throw (overrides each catch plan's default) |
| `balls` | 1 to 999 | optional | max balls to throw per catch attempt (overrides plan default) |
| `catch_mode` | throw_only \| phase1 \| phase2 \| spore_ball | optional | wild catch strategy (overrides each plan's catch_mode) |
| `cal_ball_row` | 0 to 20 | optional | 0-based Poké Balls pocket row for non-shiny calibration catches (default: the plan's ball; e.g. 1 for Master Ball) |
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (default: the plan's, or 25) |
| `target` | everything \| missing-on-dex \| version-exclusive \| version-exclusive-uncaught \| specific-list | default `everything` | which species to catch (everything, missing-on-dex: those short in the box census; version-exclusive: lines only the save's game has) |
| `species` | text | optional | comma-separated species slugs for target=specific-list (e.g. ekans,voltorb) |
| `sell-rare-candy` | 0 to 99 | optional | most Rare Candies 20-sell-rare-candies sells (plan: 47; 0 skips it) |
| `keep-rare-candy` | 0 to 999 | optional | Rare Candies 20-sell-rare-candies leaves in the bag (plan: 20) |
| `coins` | 1 to 9999 | optional | coins 21-game-corner-coins fills the Coin Case to (plan: 5600, two Dratini; 2800 for one; 9999 for Porygon, the last coins from slot spins) |
| `census` | run \| reuse | default `run` | run: walk every box at Celadon's PC before the chain to count what the save holds (target=everything and missing-on-dex); reuse: the save's last census, if nothing passed since |
| `game` | firered \| leafgreen | default `firered` | the save's game: its wild encounters, Game Corner prizes and version exclusives; species only the other game has are skipped |
| `evolve` | text | optional | evolve each catch before its deposit, <into>:<level or stone>,... (e.g. metapod:7,butterfree:10); set per copy from the census |
| `stage` | text | optional | the living-dex stage a catch fills (e.g. alakazam): its deposit goes to that slot, a stage before a trade waiting there; set per copy from the census |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back, except for a catch kept by keep_plain (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
| `battler` | text | optional | party member (species slug) that fights trainer battles on walks, switched in on each battle's first turn so the lead stays in front for wild catches; withdraw_battler withdraws it (default: the lead fights) |
<!-- /generated -->

Run one legendary's range. A catch that is not a version exclusive runs with
`--options target=specific-list --options species=<name>` (for example `species=articuno`).

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.legendaries --from 00-to-power-plant --to 53-leave-birth-island --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.legendaries --from 00-to-power-plant --to 53-leave-birth-island --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.legendaries --from 00-to-power-plant --to 53-leave-birth-island
```
<!-- /generated -->

## What happens

- `00-to-power-plant` to `03-leave-power-plant` fly to Route 10, surf down the river into the
  Power Plant, walk through the plant under a Super or Max Repel to stand facing Zapdos with the
  Spore Parasect leading, catch a shiny Zapdos, walk out the back exit to Route 10, fly to
  Lavender Town and store Zapdos at its Center.
- `10-seafoam-west-entrance` catches nothing: it flies to Fuchsia, uses a Super Repel if the bag holds one and surfs
  from Route 19's beach path down Route 19 and west along Route 20, with the sweeper in front for
  any swimmer not yet beaten who sees the player (Swimmer Shirley at least). It steps off onto
  the plateau west of Seafoam Islands, walks in by the west entrance and ends on 1F with
  Parasect in front again. Bring a Surf user; a Super Repel is optional but saves wild battles.
- `11-seafoam-1f-boulders` catches nothing: from where `10` ends, it pushes both of 1F's
  Strength boulders into their holes, walking round each boulder where it now stands, uses a
  Super Repel (if held) once 10's has run out, drops through the east hole to B1F. Bring a
  Strength user; a second Super Repel is optional.
- `12-seafoam-b1f-boulders` catches nothing: from where `11` drops, it pushes B1F's east boulder
  into its hole, climbs to 1F and drops back down its west hole beside B1F's west boulder, pushes
  that one in too, drops to B2F. 11's Super Repel lasts it.
- `13-seafoam-b2f-boulders` catches nothing: from where `12` drops, it pushes B2F's west boulder
  into its hole, climbs by B1F's west ledge and 1F to 1F's east hole, drops through it and B1F's
  east hole beside B2F's east boulder, pushes that one in too (B3F's current stops), drops onto
  B3F's water.
- `14-seafoam-b3f-boulders` catches nothing: from B3F's water it climbs to the middle ledge, uses
  a Super Repel (if held) once 13's has run out, pushes the two boulders whose fall stops B4F's current into
  B3F's holes (the other two out of the way), drops onto B4F's water.
- `15-seafoam-articuno-front` catches nothing: it surfs up B4F to the tile below Articuno and puts
  the Spore Parasect first. It refuses to start when the party has no free slot.
- `16-articuno` first uses a Full Heal on Parasect and on Scyther (slots 1 and 2; bring two) and
  saves, then resets the Switch, timed for a shiny Articuno, and catches it with Scyther's False
  Swipe, Parasect's Spore and Luxury Balls. Articuno is not a version exclusive: run it with
  `--options target=specific-list --options species=articuno`.
- `17-leave-seafoam` uses an Escape Rope out to Route 20, flies to Fuchsia and stores Articuno in
  its Center's PC.
- `30-to-cerulean-cave` and `31-mewtwo-front` are the [Sevii Story](sevii_story.md)'s `18a` (from
  its Fly to Cerulean on) and `18b`: Surf down the river into Cerulean Cave and walk to Mewtwo.
  They need the Sevii story's end, when the cave's guard has gone.
- `32-mewtwo` starts facing Mewtwo in Cerulean Cave B1F. It puts the Stun Spore Parasect back in front, cures and saves,
  then resets the Switch, timed for a shiny Mewtwo (the A on its cry line starts the battle).
- `32-mewtwo` catches it with Scyther's False Swipe, Parasect's Stun Spore (Safeguard would block
  a re-sleep) and Luxury Balls, Lv 100 Blastoise in slot 4 as the wall. Run it with
  `--options target=specific-list --options species=mewtwo`.
- `33-leave-cerulean-cave` uses an Escape Rope out to Cerulean City, flies to Saffron (the rope
  lands on a ledge the river surrounds) and stores Mewtwo there.
- `20-to-mt-ember` to `23-leave-mt-ember` sail to One Island, walk Kindle Road to Mt. Ember,
  climb the Summit Path to Moltres and catch it; `23` walks off the summit, flies to One Island,
  sails home and stores Moltres at Vermilion's Center.
- `40-to-navel-rock` to `45-leave-navel-rock` sail to Navel Rock, walk up to Ho-Oh and down to
  Lugia (the island has no PC, so both stay in the party), sail home and store both at
  Vermilion's Center. `46-restock`
  buys the medicine one trip uses at Indigo Plateau
  ([design notes](/docs/roadmap/frlg-navel-rock.md)).
- `50-to-birth-island` to `53-leave-birth-island` sail to Birth Island, solve the triangle puzzle,
  catch Deoxys and sail home to store it at Vermilion's Center ([design notes](/docs/roadmap/frlg-birth-island-deoxys.md)).

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00-to-power-plant | From anywhere outdoors: Fly to Route 10, Surf down the river and enter the Power Plant, saved |
| 01-zapdos-front | From Power Plant's entrance: walk through the Power Plant to stand facing Zapdos, the Spore Parasect leading, saved |
| 02-zapdos | In front of Zapdos in the Power Plant: hard reset timed for a shiny Zapdos, caught, summary star checked, saved |
| 03-leave-power-plant | From Zapdos's spot in the Power Plant: walk out the back exit to Route 10, Fly to Lavender, Zapdos stored, healed, outside the Center |
| 10-seafoam-west-entrance | From anywhere outdoors: on Seafoam Islands 1F inside its west entrance, surfed there from Fuchsia over Routes 19 and 20, saved |
| 11-seafoam-1f-boulders | From inside Seafoam Islands' west entrance: both 1F Strength boulders pushed into their holes, dropped to B1F, saved |
| 12-seafoam-b1f-boulders | From Seafoam Islands B1F where 11 dropped: both B1F Strength boulders pushed into their holes, dropped to B2F, saved |
| 13-seafoam-b2f-boulders | From Seafoam Islands B2F where 12 dropped: both B2F Strength boulders pushed into their holes, dropped to B3F with its current stopped, saved |
| 14-seafoam-b3f-boulders | From Seafoam Islands B3F where 13 dropped: both B3F Strength boulders that block B4F's current pushed into their holes, dropped to B4F with its current stopped, saved |
| 15-seafoam-articuno-front | From Seafoam Islands B4F where 14 dropped: in front of Articuno, the Spore Parasect leading, saved |
| 16-articuno | In front of Articuno on Seafoam Islands B4F: hard reset timed for a shiny Articuno, caught, summary star checked, saved |
| 17-leave-seafoam | From Articuno's spot on Seafoam Islands B4F: Escape Rope out to Route 20, Fly to Fuchsia, Articuno stored, healed, outside the Center |
| 20-to-mt-ember | From anywhere outdoors: Fly to Vermilion, take the Seagallop to One Island, Surf and walk Kindle Road to Mt. Ember Exterior, saved |
| 21-mt-ember-moltres-front | From Mt. Ember Exterior's entrance: climb through Summit Path, push the Summit Strength boulders, stand facing Moltres, saved |
| 22-moltres | In front of Moltres on Mt. Ember Summit: hard reset timed for a shiny Moltres, caught, summary star checked, saved |
| 23-leave-mt-ember | From Moltres's spot on Mt. Ember Summit: walk out, Fly to One Island, the Seagallop to Vermilion, Moltres stored, healed, outside the Center |
| 30-to-cerulean-cave | From anywhere outdoors: Fly to Cerulean, healed; Surf down the river into Cerulean Cave |
| 31-mewtwo-front | Cerulean Cave: 1F, 2F and back down to B1F, below Mewtwo |
| 32-mewtwo | In front of Mewtwo in Cerulean Cave B1F: hard reset timed for a shiny Mewtwo, caught in a Luxury Ball, summary star checked, saved |
| 33-leave-cerulean-cave | From Mewtwo's spot in Cerulean Cave B1F: Escape Rope out to Cerulean City, Fly to Saffron, Mewtwo stored, healed, outside the Center |
| 40-to-navel-rock | From anywhere outdoors: Fly to Vermilion City, walk to the harbor sailor, sail to Navel Rock |
| 41-ho-oh-front | From Navel Rock's harbor up the Summit Path to one tile south of Ho-Oh's step, saved |
| 42-ho-oh | One tile south of Ho-Oh on Navel Rock's summit: hard reset timed for a shiny Ho-Oh, caught in a Luxury Ball, summary star checked, saved |
| 43-lugia-front | From Ho-Oh's spot on Navel Rock's summit back down to the fork and down the Base Path to Lugia, saved |
| 44-lugia | In front of Lugia at Navel Rock's base: hard reset timed for a shiny Lugia, caught in a Luxury Ball, summary star checked, saved |
| 45-leave-navel-rock | From in front of Lugia's spot back to Navel Rock's harbor, the Seagallop to Vermilion, Ho-Oh and Lugia stored, healed, outside the Center |
| 46-restock | Restock Full Restores and Max Potions (Indigo Plateau) |
| 50-to-birth-island | From anywhere outdoors: Fly to Vermilion, take the Seagallop ferry to Birth Island, and step onto BirthIsland_Exterior (15, 24) facing north |
| 51-triangle-puzzle | From Birth Island exterior entrance: solve the 10-move triangle puzzle to stop in front of the final red triangle with the Spore Parasect leading, saved |
| 52-deoxys | In front of the final red triangle on Birth Island: hard reset timed for a shiny Deoxys (Lv 30), caught, summary star checked, saved |
| 53-leave-birth-island | From Deoxys's spot on Birth Island: back to the harbor, the Seagallop to Vermilion, Deoxys stored, healed, outside the Center |

<!-- plans: 45474a70224d -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 00-to-power-plant | a free party slot; a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 01-zapdos-front | a free party slot; blastoise in the party (party_swap); parasect in the party (party_swap); at the start, PowerPlant |
| 02-zapdos | a free party slot; full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng); at the start, PowerPlant |
| 03-leave-power-plant | zapdos in the party (pc_deposit); zapdos holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); at the start, PowerPlant |
| 10-seafoam-west-entrance | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 11-seafoam-1f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_1F |
| 12-seafoam-b1f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_B1F |
| 13-seafoam-b2f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_B2F |
| 14-seafoam-b3f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_B3F |
| 15-seafoam-articuno-front | a free party slot; parasect in the party (party_swap); at the start, SeafoamIslands_B4F |
| 16-articuno | a free party slot; full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng); at the start, SeafoamIslands_B4F |
| 17-leave-seafoam | articuno in the party (pc_deposit); articuno holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, SeafoamIslands_B4F |
| 20-to-mt-ember | a free party slot; a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 21-mt-ember-moltres-front | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, MtEmber_Exterior |
| 22-moltres | a free party slot; full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng); at the start, MtEmber_Summit |
| 23-leave-mt-ember | moltres in the party (pc_deposit); moltres holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); at the start, MtEmber_Summit |
| 30-to-cerulean-cave | a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 31-mewtwo-front | blastoise in the party (party_swap); a member knows surf (surf); the soul badge (surf); at the start, CeruleanCave_1F |
| 32-mewtwo | a free party slot; parasect in the party (party_swap); full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x300 (static_rng); at the start, CeruleanCave_B1F |
| 33-leave-cerulean-cave | mewtwo in the party (pc_deposit); mewtwo holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, CeruleanCave_B1F |
| 40-to-navel-rock | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 41-ho-oh-front | at the start, NavelRock_Harbor |
| 42-ho-oh | a free party slot; parasect in the party (party_swap); full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x300 (static_rng); at the start, NavelRock_Summit |
| 43-lugia-front | at the start, NavelRock_Summit |
| 44-lugia | a free party slot; parasect in the party (party_swap); full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x300 (static_rng); at the start, NavelRock_Base |
| 45-leave-navel-rock | ho-oh in the party (pc_deposit); lugia in the party (pc_deposit); ho-oh holds no Mail (pc_deposit); lugia holds no Mail (pc_deposit); at the start, NavelRock_Base |
| 46-restock | a member knows fly (fly); the thunder badge (fly); money at least ¥42500 (mart); at the start, anywhere outdoors where Fly works |
| 50-to-birth-island | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 51-triangle-puzzle | parasect in the party (party_swap); at the start, BirthIsland_Exterior |
| 52-deoxys | a free party slot; full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng); at the start, BirthIsland_Exterior |
| 53-leave-birth-island | deoxys in the party (pc_deposit); deoxys holds no Mail (pc_deposit); at the start, BirthIsland_Exterior |
<!-- /generated -->

## Known limits

- The Zapdos chain (`00`-`03`) and the exits and walk-ins added to connect the other chains
  (`17`, `23`'s ferry home, `30`, `33`'s Fly, `45`'s deposit, `53`) have only been checked
  offline (plan walks); they have not run on mGBA or the console yet. `17` takes the Escape Rope
  to land below Seafoam's west entrance.
- `10-seafoam-west-entrance` walks the sea like land: a route that starts on water counts
  its tiles at Surf's speed (a run's) and steps off onto land, so a wild battle fled on the way
  leaves the walk reckoned from the battle's timing; the Super Repel keeps them away. It has
  passed on console B, and on mGBA up to the cave (the mGBA save's party has no Parasect for the
  last swap).
