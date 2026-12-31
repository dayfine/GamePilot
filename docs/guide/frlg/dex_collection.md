# Dex Collection

Catches wild Pokemon your Pokedex has not caught yet, toward the 60 Professor Oak asks for before
he gives you the National Pokedex, and every catch is shiny: each one is timed with the wild RNG
of [Wild RNG](wild_rng.md), so the Pokemon Sweet Scent brings out is a shiny one chosen in
advance.

Each checkpoint flies to the target town, walks to the encounter spot or prize counter, saves,
restarts at the timed moment (using Sweet Scent in grass or on water, a registered Super Rod on
shore, or a Celadon Game Corner prize claim), verifies the shiny star on Summary, saves,
deposits the shiny in the Pokemon Center PC, and heals at the nurse.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save anywhere outdoors in Kanto: 01 flies to Indigo Plateau for Ultra Balls and ends outside its
  Center; each catch starts and ends outdoors.
- Bring ¥24,000 for 20 Ultra Balls at the Indigo Plateau's Pokemon Center.
- The party's last Pokemon must know Sweet Scent, the game's sound must be Mono and its button
  mode Help, as [Wild RNG](wild_rng.md) says. Supply your trainer ID and secret ID via
  `--options tid=N --options sid=N`, `GAMEPILOT_FRLG_TID` / `GAMEPILOT_FRLG_SID`, or
  `trainer_ids.json` in your local FRLG config directory.
- 02 starts with a full party and stores one member to make room; from then on each catch joins
  as the sixth member, is checked for the shiny star and goes to the PC. The run folder keeps the
  shiny's frames for good, at the battle intro's verdict and on the Summary with the star
  (`kept-shiny-<species>-encounter-1.png`, `kept-shiny-<species>-summary-1.png`): run.json lists
  them as `kept_frames`, and the disk cleanup never deletes that folder.
- `08-wake-snorlax` clears the way south on Route 12. The sweeper (`--options sweeper=...`,
  Blastoise by default) leads the walk and fights any unbeaten fishermen. If the bridge is
  already clear, the checkpoint skips the Snorlax encounter. If Snorlax is asleep, bring the
  Poke Flute so the sweeper can wake and knock it out. The checkpoint saves, then puts Parasect
  back in front. Route 16's Snorlax is left asleep as a spare.
- `12-super-rod` gets the Super Rod from the Fishing Guru's brother in Route 12's Fishing House:
  it flies to Lavender and walks south past the tile `08-wake-snorlax` cleared. The sweeper leads
  for the walk, fighting any fisherman not yet beaten, and Parasect leads again at the end. A save
  that has just received the rod also registers it on Select; one that had it skips both.
- `12-super-rod` keeps its number so the catches keep theirs, but a save without the rod runs it
  before `09-shellder` and `25-horsea`.
- `09-shellder` and `25-horsea` require the Super Rod registered on Select, and
  `10-scyther` requires 5,500 Game Corner coins.
- `55-porygon` requires 9,999 coins, a full Coin Case. The coins clerk sells none once it
  holds 9,950, so the last coins come from the slots, by hand for now. The claim reads the Coin
  Case first and stops as `prize_too_few_coins` when it falls short.
- `11-paras` keeps its catch in the party (it becomes the Spore catcher of
  [Catcher Prep](catcher_prep.md)'s `02-train-catchers`), so it needs a free party slot; it
  ends outside Route 4's Center, where that checkpoint starts. It is timed for the Switch only.
- From `13-meowth` on, each catch is timed for the Switch with the console's calibration, on
  spots already mapped: Meowth in Route 7's grass, and Voltorb (Route 10) and Drowzee (Route 11)
  again for a save that skipped 02 and 03, which are timed for mGBA only, then Magnemite, Pikachu
  and Magneton on the Power Plant's floor (down Route 10's river on Surf, healed in Lavender
  Town), and Tentacool surfing in Vermilion City's harbor.
- `20-sell-rare-candies` pays for the coins: it sells Rare Candies (¥2,400 each) at the Celadon
  Dept. Store's 4F clerk, 47 by default but always keeping 20 toward a Dratini's levels (the rest
  come from battles); `--options sell-rare-candy=N` and `--options keep-rare-candy=N` change
  them, and `sell-rare-candy=0` skips the sale.
- `21-game-corner-coins` then buys coins until the Coin Case holds 5,600 (at most ¥112,000,
  skipped when it holds them already) for the two Dratini prizes (`22`). It reads the money first
  and fails without buying when it falls short. When fewer
  Dratini are still needed, `--options coins=N` fills the Coin Case to `N` instead (2,800 for one,
  at most ¥56,000).
- The legendaries (Articuno, Moltres, Mewtwo) and the walks to them are [Legendaries](legendaries.md)'s.
- `78-natu` to `81-wobbuffet` catch Natu, Yanma, Wooper (FireRed) and Wobbuffet in
  Six Island's Ruin Valley. Each flies to Vermilion, sails there on the Seagallop and walks over
  the Water Path into the valley's east grass. After the catch it flies back to Six Island and
  sails home, and it stores the catch at Vermilion's Center.
- Bring the Rainbow Pass with Six Island visited ([Sevii Story](sevii_story.md) `15a`) and a
  Surf user. No repel is used: the walk runs from wild battles, two tiles into the grass.
- `82-spinarak` to `84-heracross` catch Spinarak, Ledyba and Heracross in Six
  Island's Pattern Bush. After the Seagallop each surfs up the Water Path's channel to its north
  half and walks through Green Path into the bush's south grass, fighting the trainers it meets.
- `85-qwilfish` (FireRed only) fishes with the Super Rod from the Water Path's west bank, a
  few steps in from Six Island. Bring the Super Rod; it is put on SELECT and saved there.
- `86-sentret` to `89-larvitar` sail to Seven Island and walk south into Sevault
  Canyon: Sentret in the Entrance's west grass, then Phanpy, Skarmory (FireRed) and Larvitar in
  the Canyon's first grass, past the Entrance. The Rainbow Pass is enough
  ([Sevii Story](sevii_story.md) `10`): the walk visits Seven Island, so Fly back finds it.
- `90-hoppip` sails to Five Island and walks east into the Meadow's west grass. Run it
  three times (Hoppip, then copies for Skiploom and Jumpluff) and `91` twice (Piloswine).
- `91-swinub`, `92-delibird` (FireRed only) and `94-sneasel` (LeafGreen only)
  sail to Four Island, surf to Icefall Cave and over its Entrance to 1F's south-west floor. Bring
  Surf and an Escape Rope: the rope takes the player out to Four Island, where Fly works.
- `93-slugma` sails to One Island and takes Kindle Road (Surf, a Super Repel) to the Ruby
  Path, down to B2F's west floor with no boulder pushed; it needs Sevii Story `07`-`08` and an
  Escape Rope. Run it twice: the census names the second copy for Magcargo
  (`evolve=magcargo:38`).
- `95-marill` (LeafGreen only) mirrors `80-wooper` in Six Island's Ruin Valley east
  grass; `96-remoraid` (LeafGreen only) mirrors `85-qwilfish` with the Super Rod on
  the Water Path's south shore.
- LeafGreen's own Kanto species have checkpoints too: Sandshrew on Route 11, Vulpix on Route 7,
  Bellsprout on Route 15, Slowpoke surfing in Viridian City's pond, Staryu with the Super Rod in
  Vermilion City's harbor, and Pinsir from the Celadon prize clerk for 2,500 coins. Run them with
  `--options game=leafgreen`, which picks the save's encounters, prizes and version exclusives; a
  FireRed run skips them, as a LeafGreen run skips Ekans or Growlithe.
- Magmar (LeafGreen only) sails to One Island, takes Kindle Road (Surf, a Super Repel) and pushes two
  boulders at the foot of Mt. Ember to the grass on its west slope. Bring a member with Strength and
  the Rainbow Pass. The slope is outdoors, so it flies home: no Escape Rope.
- A gift, a prize or a hatched Pokemon is always in a Poke Ball, and the Safari Zone allows only
  Safari Balls, so these are caught wild in a Luxury Ball instead. Bring Luxury Balls and a free
  party slot; no repel is needed.
  - `23-clefairy`: Mt. Moon B2F (6%). Bring an Escape Rope. Run it again for Clefable with
    `--options stage=clefable --options evolve=clefable:moon-stone` and a Moon Stone.
  - `45-abra`: Route 24 (15%). Abra Teleports away on its first turn, so the lead must know Spore as
    its first move and be faster (a high-level Parasect is). If Abra wakes and leaves, the hunt
    starts over. Run it again for Kadabra (`stage=kadabra`) and Alakazam (`stage=alakazam`, then a
    link trade), both with `evolve=kadabra:16` and Rare Candies.
  - `65-magikarp`: the Super Rod in Celadon City's pond.
  - `128-exeggcute`: Berry Forest on Three Island (5%). Bring the Tri-Pass or Rainbow Pass.
  - `129-lapras`: the water at the back of Icefall Cave (1%), after Lorelei's scene there
    ([Sevii Story](sevii_story.md) `14`). Bring Surf, Waterfall, an Escape Rope, a Spore lead and
    plenty of Luxury Balls: a sleeping Lapras stays in about one in eight.
- `126-old-copies-aside` is for one save, whose nine of these are in the wrong ball: it moves them
  from their living-dex slots to Box 1's slots 21 to 29 (counted from 1), which must be empty, so the
  new ones find their slots free. It releases nothing. Catch the new ones before running
  [living dex](living_dex.md) again, which would move the old ones back.
- `108-diglett` and `109-dugtrio` fly to Vermilion and walk east onto Route 11,
  into Diglett's Cave and down its south ladder to B1F's floor. Dugtrio (5%, Lv 29-31) is
  caught wild, not raised from a second Diglett with Rare Candies. A missed try saves the
  player in the cave, where Fly fails: walk out to Vermilion before the next checkpoint.
- Unown appear in the Tanoby Ruins only once the Tanoby Key, a boulder puzzle in Sevault Canyon, is
  solved. Its two checkpoints sail to Seven Island and stop at the room's door, then push the seven
  boulders and pass only when the game says a rumble echoed far away. Bring Fly, a member with
  Strength and one strong enough for the canyon's trainers, and do it once per save.
- An Unown's letter depends on the chamber: Monean Chamber has A and `?`; Liptoo Chamber has C, D, H, U
  and O. `--options letter=a` hunts only that letter; a letter the chamber does not have stops the run
  before any button. After a shiny catch the log names its letter, or says it is in doubt.
- Each letter has its own box slot: A in Box 5, slot 28; B to Z in Box 7, slots 6 to 30; `!` and `?` in
  Box 2, slots 29 and 30 (slots counted from 1). Keep those free. The deposit stops, with the Unown still in the
  party, when the slot is held or the letter is in doubt: store it by hand.
- Liptoo Chamber is hunted by trip. One checkpoint goes there from Seven Island, the next catches a
  shiny Unown and stays, so run it once per catch, and the last carries them to Vermilion's Center.
  Bring a party of four with the Spore user first and the Sweet Scent user last: it has room for two.
- Catch C first (`--options letter=c`), then D (`--options letter=d`). The trip home stores by that order,
  in C's and D's slots, and does not check the letters: if the log named another letter, or put them in
  the other order, store them by hand instead.
- For an Unown H (14%, Liptoo Chamber only), run the hunt once with `--options letter=h` and go home
  with `127-unown-h-home`, which stores one Unown in H's slot.
- A hunt that fails leaves the save inside the chamber: run the hunt again from there. The other five
  chambers have no checkpoint yet.

<!-- generated:needs -->
- 1 free party slot (joining: voltorb in 02-voltorb, drowzee in 03-drowzee, ekans in 04-ekans, growlithe in 05-growlithe, oddish in 06-oddish, psyduck in 07-psyduck, shellder in 09-shellder, scyther in 10-scyther, unown in 100-unown, mantine in 101-mantine, tangela in 102-tangela, seel in 103-seel, dewgong in 104-dewgong, ponyta in 105-ponyta, koffing in 106-koffing, grimer in 107-grimer, diglett in 108-diglett, dugtrio in 109-dugtrio, paras in 11-paras, chansey in 110-chansey, chansey in 111-chansey, kangaskhan in 112-kangaskhan, tauros in 113-tauros, rhyhorn in 114-rhyhorn, rhyhorn in 115-rhyhorn, exeggcute in 116-exeggcute, exeggcute in 117-exeggcute, unown in 124-unown-liptoo, exeggcute in 128-exeggcute, lapras in 129-lapras, meowth in 13-meowth, voltorb in 14-voltorb, drowzee in 15-drowzee, magnemite in 16-magnemite, pikachu in 17-pikachu, magneton in 18-magneton, tentacool in 19-tentacool, dratini in 22-dratini, clefairy in 23-clefairy, jigglypuff in 24-jigglypuff, horsea in 25-horsea, pinsir in 26-pinsir, pidgey in 33-pidgey, rattata in 34-rattata, caterpie in 35-caterpie, metapod in 36-metapod, weedle in 37-weedle, kakuna in 38-kakuna, nidoran-m in 39-nidoran-m, nidoran-f in 40-nidoran-f, mankey in 41-mankey, zubat in 42-zubat, geodude in 43-geodude, spearow in 44-spearow, abra in 45-abra, electabuzz in 46-electabuzz, gastly in 47-gastly, haunter in 48-haunter, cubone in 49-cubone, doduo in 50-doduo, venonat in 51-venonat, gloom in 52-gloom, pidgeotto in 53-pidgeotto, ditto in 54-ditto, porygon in 55-porygon, fearow in 56-fearow, raticate in 57-raticate, arbok in 58-arbok, golbat in 59-golbat, machop in 60-machop, machoke in 61-machoke, onix in 62-onix, marowak in 63-marowak, primeape in 64-primeape, magikarp in 65-magikarp, poliwag in 66-poliwag, poliwhirl in 67-poliwhirl, gyarados in 68-gyarados, seadra in 69-seadra, krabby in 71-krabby, sandshrew in 72-sandshrew, vulpix in 73-vulpix, bellsprout in 74-bellsprout, slowpoke in 75-slowpoke, staryu in 76-staryu, magmar in 77-magmar, natu in 78-natu, yanma in 79-yanma, wooper in 80-wooper, wobbuffet in 81-wobbuffet, spinarak in 82-spinarak, ledyba in 83-ledyba, heracross in 84-heracross, qwilfish in 85-qwilfish, sentret in 86-sentret, phanpy in 87-phanpy, skarmory in 88-skarmory, larvitar in 89-larvitar, hoppip in 90-hoppip, swinub in 91-swinub, delibird in 92-delibird, slugma in 93-slugma, sneasel in 94-sneasel, marill in 95-marill, remoraid in 96-remoraid, dunsparce in 97-dunsparce, murkrow in 98-murkrow, misdreavus in 99-misdreavus)
- blastoise in the party (party_swap)
- parasect in the party (party_swap)
- togepi in the party (pc_deposit)
- togepi holds no Mail (pc_deposit)
- a member holds no Mail (pc_deposit)
- a member knows fly (fly)
- a member knows surf (surf)
- a member knows strength (push_boulder)
- a member knows sweet-scent (party_swap)
- a member knows waterfall (waterfall)
- the lead's move 1 is spore (wild_rng)
- the thunder badge (fly)
- the soul badge (surf)
- the rainbow badge (push_boulder)
- the volcano badge (waterfall)
- money at least ¥24000 (all the purchases)
- safari-ball at least x240 (wild_rng)
- rare-candy at least x1 (mart_sell)
- luxury-ball at least x2993 (wild_rng)
- escape-rope at least x15 (use_item)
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
| `letter` | a \| b \| c \| d \| e \| f \| g \| h \| i \| j \| k \| l \| m \| n \| o \| p \| q \| r \| s \| t \| u \| v \| w \| x \| y \| z \| ! \| ? | optional | the letter an Unown hunt aims for; refused at the start when the chamber does not have it (default: any letter of the chamber) |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`). Pass `--options shiny=false` to skip RNG resets and shiny checks on mGBA and
catch the target species (or claim a Game Corner prize) directly.

Walks that fight trainers (`fight_trainers`, such as Sevault Canyon on the way to Tanoby Ruins) are
fought by the lead, the catcher. With `--options battler=blastoise` the party's Blastoise fights them
instead: it is switched in on each battle's first turn and, if it faints, the other members follow,
strongest first, while the lead stays in front for wild catches.

The battler must be in the party (`battler_not_in_party` otherwise). The `withdraw_battler` fragment
takes it from its living-dex slot at a Pokémon Center PC when the option names it, and the pass
records it borrowed in the party.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.dex_collection --from 01-ultra-balls --to 99-misdreavus --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.dex_collection --from 01-ultra-balls --to 99-misdreavus --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.dex_collection --from 01-ultra-balls --to 99-misdreavus
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-ultra-balls | From anywhere outdoors: Ultra Balls at Indigo Plateau, healed, outdoors |
| 02-voltorb | From anywhere outdoors: a shiny Voltorb in Route 10's grass by the wild RNG, stored in the PC, back to the nurse |
| 03-drowzee | From anywhere outdoors: a shiny Drowzee in Route 11's grass by the wild RNG, stored in the PC, back to the nurse |
| 04-ekans | From anywhere outdoors: a shiny Ekans in Route 10's grass by the wild RNG, stored in the PC, back to the nurse |
| 05-growlithe | From anywhere outdoors: shiny Growlithe in Route 7 grass, deposited and healed |
| 06-oddish | From anywhere outdoors: shiny Oddish in Route 7 grass, deposited and healed |
| 07-psyduck | From anywhere outdoors: shiny Psyduck surfing in Viridian City pond, deposited and healed |
| 08-wake-snorlax | From anywhere outdoors: Route 12 open south, with its sleeping Snorlax woken and knocked out if present, saved |
| 09-shellder | From anywhere outdoors: shiny Shellder with Super Rod on Vermilion City shore, deposited and healed |
| 10-0-scyther-to-counter | From anywhere outdoors: to the Celadon prize clerk for Scyther, saved there by the runner, where 10-scyther starts |
| 10-scyther | Facing the Celadon prize clerk (10-0-scyther-to-counter's save): shiny Scyther prize at Celadon Game Corner, deposited |
| 100-unown | From anywhere outdoors in Kanto: Unown in Seven Island's Tanoby Ruins Monean Chamber (100% cave, Lv 25) over the Seagallop, timed for the Switch, stored in its letter's slot and healed at Vermilion |
| 101-mantine | From anywhere outdoors in Kanto: Mantine off Seven Island's Trainer Tower (5% Surf, Lv 35-40, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 102-tangela | From anywhere outdoors: Tangela on Route 21 North (100% grass, Lv 17-28, reached on Surf from Pallet Town), timed for the Switch (or regular catch with shiny=false), deposited and healed at Viridian |
| 103-seel | From anywhere outdoors in Kanto: Seel in Four Island's Icefall Cave Entrance (40% cave, Lv 43-47) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 104-dewgong | From anywhere outdoors in Kanto: Dewgong in Four Island's Icefall Cave Entrance (20% cave, Lv 49-53) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 105-ponyta | From anywhere outdoors in Kanto: Ponyta on One Island's Kindle Road (30% grass, Lv 31-34) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 106-koffing | From anywhere outdoors: Koffing in Pokemon Mansion 1F (30% floor in FireRed, Lv 28-30), timed for the Switch (or regular catch with shiny=false), deposited and healed at Viridian |
| 107-grimer | From anywhere outdoors: Grimer in Pokemon Mansion 1F (5% floor in FireRed, Lv 28), timed for the Switch (or regular catch with shiny=false), deposited and healed at Viridian |
| 108-diglett | From anywhere outdoors: Diglett in Diglett's Cave B1F (95% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 109-dugtrio | From anywhere outdoors: Dugtrio in Diglett's Cave B1F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 11-paras | From anywhere outdoors: a shiny Paras in Mt. Moon B1F by the wild RNG, kept in the party, healed at Route 4's Center |
| 110-chansey | From anywhere outdoors: Chansey in the Safari Zone's Area 2 North, across the pond on Surf (4% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 110-lost-cave-incense | From Five Island's west shore (reached from anywhere by Seagallop and Fly): Lax Incense (Room 11) and Sea Incense (Room 12) from Lost Cave, back outside Vermilion's Center |
| 111-chansey | From anywhere outdoors: Chansey in the Safari Zone's Area 2 North, across the pond on Surf (4% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 112-kangaskhan | From anywhere outdoors: Kangaskhan in the Safari Zone's Area 1 East (4% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 113-tauros | From anywhere outdoors: Tauros in the Safari Zone's Area 3 West, across the pond on Surf (4% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 114-rhyhorn | From anywhere outdoors: Rhyhorn in the Safari Zone's the Center area (20% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 115-rhyhorn | From anywhere outdoors: Rhyhorn in the Safari Zone's the Center area (20% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 116-exeggcute | From anywhere outdoors: Exeggcute in the Safari Zone's the Center area (20% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 117-exeggcute | From anywhere outdoors: Exeggcute in the Safari Zone's the Center area (20% grass), timed for the Switch, Safari Balls by the turn table, retired, deposited and healed at Fuchsia |
| 118-tanoby-key-door | From anywhere outdoors in Kanto: over the Seagallop to the Tanoby Key's door in Seven Island's Sevault Canyon |
| 119-tanoby-key-boulders | The Tanoby Key: seven boulders onto seven switches, which brings Unown to the Tanoby Ruins |
| 12-super-rod | From anywhere outdoors: the Super Rod from the Fishing Guru's brother in Route 12's Fishing House, outside it |
| 120-dragon-scale | From anywhere outdoors in Kanto: the Dragon Scale item ball on Six Island's Water Path over the Seagallop, back outside Vermilion's Pokemon Center |
| 120-togepi | From anywhere outdoors in Kanto: the Water Labyrinth gentleman's Togepi egg over the Seagallop, hatched on Four Island's Day Care lap and stored in Box 4, saved outside Four Island's Pokemon Center |
| 122-up-grade | From anywhere outdoors in Kanto: the Up-Grade item ball in Five Island's Rocket Warehouse over the Seagallop, back outside Vermilion's Pokemon Center |
| 123-liptoo-chamber | From outside Seven Island's Pokemon Center through Sevault Canyon and over the Tanoby Ruins' sea into Liptoo Chamber |
| 124-unown-liptoo | On Liptoo Chamber's floor: a shiny Unown timed for the Switch, kept in the party |
| 125-unown-c-d-home | From Liptoo Chamber to Vermilion's Pokemon Center: an Unown C and an Unown D, caught in that order, stored by letter in Box 7 |
| 126-old-copies-aside | From anywhere outdoors: the nine shinies in the wrong ball moved from their living-dex slots to Box 1, so their Luxury Ball copies find the slots free |
| 127-unown-h-home | From Liptoo Chamber to Vermilion's Pokemon Center: one Unown H, stored by letter in Box 7 |
| 128-exeggcute | From anywhere outdoors in Kanto: a wild Exeggcute in Three Island's Berry Forest (5% grass, Lv 35) over the Seagallop, timed for the Switch, caught in a Luxury Ball, deposited and healed at Vermilion |
| 129-lapras | From anywhere outdoors in Kanto: a wild Lapras surfing at the back of Icefall Cave (1%, Lv 30-45) over the Seagallop, timed for the Switch, put to sleep and caught in a Luxury Ball, deposited and healed at Vermilion |
| 13-meowth | From anywhere outdoors: shiny Meowth in Route 7 grass, deposited and healed |
| 14-voltorb | From anywhere outdoors: shiny Voltorb in Route 10's north grass, timed for the Switch, deposited and healed |
| 15-drowzee | From anywhere outdoors: shiny Drowzee in Route 11's west grass, timed for the Switch, deposited and healed |
| 16-magnemite | From anywhere outdoors: shiny Magnemite in the Power Plant, reached on Surf, timed for the Switch, deposited and healed in Lavender Town |
| 17-pikachu | From anywhere outdoors: shiny Pikachu in the Power Plant, reached on Surf, timed for the Switch, deposited and healed in Lavender Town |
| 18-magneton | From anywhere outdoors: shiny Magneton in the Power Plant, reached on Surf, timed for the Switch, deposited and healed in Lavender Town |
| 19-tentacool | From anywhere outdoors: shiny Tentacool surfing in Vermilion City's harbor, timed for the Switch, deposited and healed |
| 20-sell-rare-candies | From anywhere outdoors: Rare Candies sold at the Celadon Dept. Store for Game Corner coins, 20 kept |
| 21-game-corner-coins | From anywhere outdoors: coins in the Coin Case at Celadon Game Corner (5,600 for two Dratini; --options coins=9999 for Porygon), ending outside the prize room |
| 22-0-dratini-to-counter | From anywhere outdoors: to the Celadon prize clerk for Dratini, saved there by the runner, where 22-dratini starts |
| 22-dratini | Facing the Celadon prize clerk (22-0-dratini-to-counter's save): shiny Dratini prize at Celadon Game Corner, timed for the Switch, deposited |
| 23-clefairy | From anywhere outdoors: a wild Clefairy on Mt. Moon B2F (6% cave), timed for the Switch, caught in a Luxury Ball, deposited and healed at Route 4 |
| 24-jigglypuff | From anywhere outdoors: shiny Jigglypuff in Route 3's east grass, timed for the Switch, deposited and healed |
| 25-horsea | From anywhere outdoors: shiny Horsea with Super Rod on Vermilion City shore, timed for the Switch, deposited and healed |
| 26-0-pinsir-to-counter | From anywhere outdoors: to the Celadon prize clerk for Pinsir (LeafGreen only), saved there by the runner, where 26-pinsir starts |
| 26-pinsir | Facing the Celadon prize clerk (26-0-pinsir-to-counter's save): shiny Pinsir prize at Celadon Game Corner (LeafGreen only), deposited |
| 33-pidgey | From anywhere outdoors: Pidgey on Route 1 (50% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 34-rattata | From anywhere outdoors: Rattata on Route 1 (50% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 35-caterpie | From anywhere outdoors: Caterpie in Viridian Forest (40% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 36-metapod | From anywhere outdoors: Metapod in Viridian Forest (5% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 37-weedle | From anywhere outdoors: Weedle in Viridian Forest (40% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 38-kakuna | From anywhere outdoors: Kakuna in Viridian Forest (10% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 39-nidoran-m | From anywhere outdoors: Nidoran-M on Route 3 (14% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 40-nidoran-f | From anywhere outdoors: Nidoran-F on Route 3 (1% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 41-mankey | From anywhere outdoors: Mankey on Route 22 (45% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 42-zubat | From anywhere outdoors: Zubat in Mt. Moon 1F (69% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 43-geodude | From anywhere outdoors: Geodude in Mt. Moon 1F (25% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 44-spearow | From anywhere outdoors: Spearow on Route 10 (35% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 45-abra | From anywhere outdoors: a wild Abra in Route 24's grass (15%, Lv 8-13), timed for the Switch, put to sleep by Spore before it can Teleport, caught in a Luxury Ball, deposited and healed at Cerulean |
| 46-electabuzz | From anywhere outdoors: Electabuzz in the Power Plant (5% floor, FireRed exclusive), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 47-gastly | From anywhere outdoors: Gastly in Pokemon Tower 3F (90% floor, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 48-haunter | From anywhere outdoors: Haunter in Pokemon Tower 7F (15% floor, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 49-cubone | From anywhere outdoors: Cubone in Pokemon Tower 7F (10% floor, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 50-doduo | From anywhere outdoors: Doduo on Route 18 (35% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 51-venonat | From anywhere outdoors: Venonat on Route 15 (30% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 52-gloom | From anywhere outdoors: Gloom on Route 15 (5% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 53-pidgeotto | From anywhere outdoors: Pidgeotto on Route 15 (5% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 54-ditto | From anywhere outdoors: Ditto on Route 15 (5% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 55-0-porygon-to-counter | From anywhere outdoors: to the Celadon prize clerk for Porygon, saved there by the runner, where 55-porygon starts |
| 55-porygon | Facing the Celadon prize clerk (55-0-porygon-to-counter's save): Porygon prize at Celadon Game Corner (9999 coins, FireRed mainland), timed for the Switch (or regular claim with shiny=false), deposited |
| 56-fearow | From anywhere outdoors: Fearow on Route 18 (15% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 57-raticate | From anywhere outdoors: Raticate on Route 18 (15% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 58-arbok | From anywhere outdoors: Arbok in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 59-golbat | From anywhere outdoors: Golbat in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 60-machop | From anywhere outdoors: Machop in Victory Road 2F (20% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 61-machoke | From anywhere outdoors: Machoke in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 62-onix | From anywhere outdoors: Onix in Victory Road 2F (20% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 63-marowak | From anywhere outdoors: Marowak in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 64-primeape | From anywhere outdoors: Primeape in Victory Road 2F (10% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 65-magikarp | From anywhere outdoors: Magikarp in Celadon City (99% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 66-poliwag | From anywhere outdoors: Poliwag on Route 22 (40% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 67-poliwhirl | From anywhere outdoors: Poliwhirl on Route 22 (40% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 68-gyarados | From anywhere outdoors: Gyarados on Route 22 (15% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 69-seadra | From anywhere outdoors: Seadra in Pallet Town (4% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 70-good-rod | From anywhere outdoors: the Good Rod from Fuchsia City's Fishing Guru, registered on SELECT, outside his house |
| 71-krabby | From anywhere outdoors: Krabby in Pallet Town (20% Good Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 72-sandshrew | From anywhere outdoors: shiny Sandshrew in Route 11 grass (LeafGreen only), deposited and healed |
| 73-vulpix | From anywhere outdoors: shiny Vulpix in Route 7 grass (LeafGreen only), deposited and healed |
| 74-bellsprout | From anywhere outdoors: shiny Bellsprout in Route 15 grass (LeafGreen only), deposited and healed |
| 75-slowpoke | From anywhere outdoors: shiny Slowpoke surfing in Viridian City pond (LeafGreen only), deposited and healed |
| 76-staryu | From anywhere outdoors: shiny Staryu with Super Rod on Vermilion City shore (LeafGreen only), deposited and healed |
| 77-magmar | From anywhere outdoors in Kanto: shiny Magmar in the grass on Mt. Ember's west slope over the Seagallop (LeafGreen only), deposited and healed at Vermilion |
| 78-natu | From anywhere outdoors in Kanto: Natu in Six Island's Ruin Valley (25% grass, Lv 15-20) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 79-yanma | From anywhere outdoors in Kanto: Yanma in Six Island's Ruin Valley (10% grass, Lv 18) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 80-wooper | From anywhere outdoors in Kanto: Wooper in Six Island's Ruin Valley (10% grass, Lv 15, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 81-wobbuffet | From anywhere outdoors in Kanto: Wobbuffet in Six Island's Ruin Valley (5% grass, Lv 25) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 82-spinarak | From anywhere outdoors in Kanto: Spinarak in Six Island's Pattern Bush (30% grass, Lv 9-14) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 83-ledyba | From anywhere outdoors in Kanto: Ledyba in Six Island's Pattern Bush (5% grass, Lv 9-14) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 84-heracross | From anywhere outdoors in Kanto: Heracross in Six Island's Pattern Bush (20% grass, Lv 15-30) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 85-qwilfish | From anywhere outdoors in Kanto: Qwilfish on Six Island's Water Path (40% Super Rod, Lv 15-25, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 86-sentret | From anywhere outdoors in Kanto: Sentret in Seven Island's Sevault Canyon Entrance (30% grass, Lv 10-15) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 87-phanpy | From anywhere outdoors in Kanto: Phanpy in Seven Island's Sevault Canyon (20% grass, Lv 15) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 88-skarmory | From anywhere outdoors in Kanto: Skarmory in Seven Island's Sevault Canyon (5% grass, Lv 30, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 89-larvitar | From anywhere outdoors in Kanto: Larvitar in Seven Island's Sevault Canyon (5% grass, Lv 15-20) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 90-hoppip | From anywhere outdoors in Kanto: Hoppip in Five Island's Meadow (15% grass, Lv 10-15) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 91-swinub | From anywhere outdoors in Kanto: Swinub in Four Island's Icefall Cave 1F (50% cave, Lv 23-31) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 92-delibird | From anywhere outdoors in Kanto: Delibird in Four Island's Icefall Cave 1F (5% cave, Lv 30, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 93-slugma | From anywhere outdoors in Kanto: Slugma in One Island's Mt. Ember Ruby Path B2F (60% cave, Lv 22-32) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 94-sneasel | From anywhere outdoors in Kanto: Sneasel in Four Island's Icefall Cave 1F (5% cave, Lv 30, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 95-marill | From anywhere outdoors in Kanto: Marill in Six Island's Ruin Valley (10% grass, Lv 15, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 96-remoraid | From anywhere outdoors in Kanto: Remoraid on Six Island's Water Path (40% Super Rod, Lv 15-25, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 97-dunsparce | From anywhere outdoors in Kanto: Dunsparce in Three Isle Port's east grass (100% grass, Lv 5-35) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 98-murkrow | From anywhere outdoors in Kanto: Murkrow in Five Island's Lost Cave Room 1 (5% cave, Lv 22, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 99-misdreavus | From anywhere outdoors in Kanto: Misdreavus in Five Island's Lost Cave Room 1 (5% cave, Lv 22, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |

<!-- plans: 521ab8069375 -->
<!-- /generated -->


## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-ultra-balls | a member knows fly (fly); the thunder badge (fly); money at least ¥24000 (mart); at the start, anywhere outdoors where Fly works |
| 02-voltorb | a member holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); luxury-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 03-drowzee | a member knows fly (fly); the thunder badge (fly); luxury-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 04-ekans | a member knows fly (fly); the thunder badge (fly); luxury-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 05-growlithe | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 06-oddish | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 07-psyduck | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 08-wake-snorlax | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 09-shellder | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 10-0-scyther-to-counter | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 10-scyther | at the start, CeladonCity_GameCorner_PrizeRoom |
| 100-unown | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x14 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 101-mantine | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x99 (wild_rng); at the start, anywhere outdoors where Fly works |
| 102-tangela | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 103-seel | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 104-dewgong | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x45 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 105-ponyta | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 106-koffing | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 107-grimer | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 108-diglett | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 109-dugtrio | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x72 (wild_rng); at the start, anywhere outdoors where Fly works |
| 11-paras | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 110-chansey | party includes paras; a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 110-lost-cave-incense | a member knows surf (surf); a member knows fly (fly); the soul badge (surf); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, FiveIsland |
| 111-chansey | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 112-kangaskhan | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 113-tauros | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 114-rhyhorn | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 115-rhyhorn | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 116-exeggcute | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 117-exeggcute | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); safari-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 118-tanoby-key-door | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 119-tanoby-key-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SevenIsland_SevaultCanyon |
| 12-super-rod | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 120-dragon-scale | one of super-repel, max-repel; blastoise in the party (party_swap); a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); super-rod at least x1 (promised before); at the start, anywhere outdoors where Fly works |
| 120-togepi | togepi in the party (pc_deposit); togepi holds no Mail (pc_deposit); a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 122-up-grade | one of super-repel, max-repel; blastoise in the party (party_swap); a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 123-liptoo-chamber | a member knows surf (surf); the soul badge (surf); at the start, SevenIsland |
| 124-unown-liptoo | a member knows sweet-scent (party_swap); the lead's move 1 is spore (wild_rng); luxury-ball at least x14 (wild_rng); at the start, SevenIsland_TanobyRuins_LiptooChamber |
| 125-unown-c-d-home | unown in the party (pc_deposit); unown holds no Mail (pc_deposit); a member knows fly (fly); a member knows sweet-scent (party_swap); the thunder badge (fly); at the start, SevenIsland_TanobyRuins_LiptooChamber |
| 126-old-copies-aside | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 127-unown-h-home | unown in the party (pc_deposit); unown holds no Mail (pc_deposit); a member knows fly (fly); a member knows sweet-scent (party_swap); the thunder badge (fly); at the start, SevenIsland_TanobyRuins_LiptooChamber |
| 128-exeggcute | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 129-lapras | a member knows fly (fly); a member knows surf (surf); a member knows waterfall (waterfall); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); the volcano badge (waterfall); luxury-ball at least x76 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 13-meowth | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 14-voltorb | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 15-drowzee | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 16-magnemite | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 17-pikachu | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 18-magneton | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x57 (wild_rng); at the start, anywhere outdoors where Fly works |
| 19-tentacool | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 20-sell-rare-candies | a member knows fly (fly); the thunder badge (fly); rare-candy at least x1 (mart_sell); at the start, anywhere outdoors where Fly works |
| 21-game-corner-coins | a member knows fly (fly); the thunder badge (fly); money at least ¥112000 (buy_coins); at the start, anywhere outdoors where Fly works |
| 22-0-dratini-to-counter | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 22-dratini | at the start, CeladonCity_GameCorner_PrizeRoom |
| 23-clefairy | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x22 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 24-jigglypuff | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x19 (wild_rng); at the start, anywhere outdoors where Fly works |
| 25-horsea | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x14 (wild_rng); at the start, anywhere outdoors where Fly works |
| 26-0-pinsir-to-counter | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 26-pinsir | at the start, CeladonCity_GameCorner_PrizeRoom |
| 33-pidgey | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 34-rattata | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 35-caterpie | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 36-metapod | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 37-weedle | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 38-kakuna | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 39-nidoran-m | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 40-nidoran-f | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 41-mankey | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 42-zubat | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 43-geodude | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 44-spearow | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 45-abra | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x16 (wild_rng); at the start, anywhere outdoors where Fly works |
| 46-electabuzz | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 47-gastly | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 48-haunter | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 49-cubone | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 50-doduo | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 51-venonat | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 52-gloom | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 53-pidgeotto | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 54-ditto | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x99 (wild_rng); at the start, anywhere outdoors where Fly works |
| 55-0-porygon-to-counter | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 55-porygon | at the start, CeladonCity_GameCorner_PrizeRoom |
| 56-fearow | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 57-raticate | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x26 (wild_rng); at the start, anywhere outdoors where Fly works |
| 58-arbok | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 59-golbat | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 60-machop | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x18 (wild_rng); at the start, anywhere outdoors where Fly works |
| 61-machoke | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 62-onix | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 63-marowak | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 64-primeape | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 65-magikarp | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 66-poliwag | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 67-poliwhirl | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 68-gyarados | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 69-seadra | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 70-good-rod | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 71-krabby | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); good-rod at least x1 (promised before); luxury-ball at least x14 (wild_rng); at the start, anywhere outdoors where Fly works |
| 72-sandshrew | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 73-vulpix | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 74-bellsprout | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 75-slowpoke | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 76-staryu | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x14 (wild_rng); at the start, anywhere outdoors where Fly works |
| 77-magmar | a member knows fly (fly); a member knows surf (surf); a member knows strength (push_boulder); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); the rainbow badge (push_boulder); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 78-natu | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 79-yanma | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 80-wooper | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 81-wobbuffet | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 82-spinarak | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 83-ledyba | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 84-heracross | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 85-qwilfish | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 86-sentret | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 87-phanpy | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 88-skarmory | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x99 (wild_rng); at the start, anywhere outdoors where Fly works |
| 89-larvitar | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 90-hoppip | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 91-swinub | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x14 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 92-delibird | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x76 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 93-slugma | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x17 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 94-sneasel | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x57 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 95-marill | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 96-remoraid | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 97-dunsparce | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 98-murkrow | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x99 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 99-misdreavus | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); luxury-ball at least x76 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## How many of each

FireRed's shiny living dex requirement, `src/games/pokemon/frlg/assets/shiny_living_dex.json`
(one file for the game, which every FRLG program reads), says how many shinies of each species
the game wants, for all of dex #1-#150: one per species, plus one more of a line's first stage for
each later stage FireRed has no source of in Kanto (that one is evolved from a copy: two Caterpie,
one kept and one for Butterfree), with the reason and the checkpoint that catches it.

A line's `evolve` says how each of those stages is reached: Rare Candies to a level, a stone, or a
link trade (`"trade"`: the held item, or `null`). A trade evolution is a stage of the sent stage's
line (Gengar is a second Haunter, Kingdra a third Horsea): this program catches that copy and keeps
it unevolved for a trade to a partner save and back.

A line's `later` lists one more copy of a stage for each evolution only later games have
(Magneton for Magnezone, Piloswine for Mamoswine), kept unevolved. They are counted apart from
`wanted`: the run prints both totals (`[Census] 192 wanted, 205 with the copies kept for later
games`).

An evolution wild only out of reach counts the same: Dragonair only from the Safari Zone's Super
Rod, Persian only on the Sevii Islands, Seadra only by Super Rod off Cinnabar or the Sevii Islands.
A static encounter counts as a source (Electrode in the Power Plant, Hypno in the story).

A line's `requires` says what it needs beyond the save's own catches: `eggs` (a Ditto at the Day
Care, also for a gift line's extra copies) or `second save` (the starters and fossil not
picked). No checkpoint catches those.

A version exclusive line carries `only_in` (`firered` or `leafgreen`). The census wants only the
save's own game's exclusives: `--options game=leafgreen` on a LeafGreen save (FireRed when not
given).

Each entry's `also` lists the evolutions its reason says that line must supply: not wild in
FireRed, or wild only out of this program's reach (Seadra, Persian, Dragonair). A box census counts
them as that species (a Seadra is a Horsea caught). An evolution with a source of its own within
reach (Electrode's static, a wild Gloom) counts only as itself: two Electrode leave a missing
Voltorb still needed.

`--options target=everything` (the default), `missing-on-dex` and `version-exclusive-uncaught`
first run the box census: the generated checkpoint `00-box-census` flies to Celadon City, reads
every party member's and every box Pokémon's species at its Center's PC, and the summary's shiny
star for the ledger's species and the chain's catches, then saves nothing.

`version-exclusive` and `version-exclusive-uncaught` keep only the save's own version exclusives:
the lines the requirement marks `only_in` the `game` option's game (FireRed by default), with their
`also` stages: Elekid and Scizor on FireRed, Magby and Slowking on LeafGreen, for example.

A species whose shinies already reach its wanted count is skipped; one the file doesn't list wants
one. A species still short of more than one runs its first catch checkpoint once per copy
(`[Checkpoints] 35-caterpie: 2 copies to catch`), and skips its later ones.

A copy for a later stage the census lacks evolves before its deposit: the catch plan's `evolve`
step feeds Rare Candies until each level evolution and uses the stone where the requirement's
`evolve` names one (`[Checkpoints] 35-caterpie: a copy for butterfree
(evolve=metapod:7,butterfree:10)`), and the deposit stores what it became. Keep Rare Candies and
those stones in the bag: `--preflight --from <id> --options evolve=...` checks them.

The run prints each
line's have (`[Census] horsea: 2 shiny of 2 wanted ...`), and the census's own run shows them on the
watch page.

`--options census=reuse` skips the walk when the save's last census (kept under
`GAMEPILOT_FRLG_CONFIG`, defaulting to `~/.local/share/gamepilot/frlg`, in `census/`) is newer
than the save's last passing checkpoint.

Each census also keeps what the save has, beside it: `dex/console-<id>.have.json` (an mGBA state:
`dex/mgba-<hash>.have.json`), its shinies by species, when they were read and from which
`census.json`. It is local, never in the repo; the run prints how many requirement lines are still
short (`[Census] 87 of 112 lines short of their wanted count`).


## Known limits

- `02-voltorb`, `03-drowzee` and `04-ekans` are mGBA only: their plans name
  the mGBA seed table and frame model, with a `seed_shift` measured for each grass save of the
  Sevii story's end save. Started from another save, they miss: the checkpoint fails before
  saving (`wild_rng_not_shiny`). The other catches take their timing from the backend and run on
  both (below).
- The Power Plant catches cross Route 10's river with `surf_legs`: holds south, west and north,
  each until a wall or the ledge above the island stops the player; a wild Tentacool on the way
  is fled and the hold taken up again. Not run on the console yet.
- A checkpoint's opening Fly is skipped when the run knows the player is already on that town's
  map (`skip_if` `on_map`), and the player walks instead: a Fly to the town the player stands in
  lands where it took off, which the fly action takes for no landing.
- A run that starts from the save with the position unknown still flies, so the Celadon
  checkpoints that another Celadon one follows also end away from the landing: `20` at the Dept.
  Store's west door, `21` and the prizes (`10`, `22`) outside the prize room.
- The box census needs the player outdoors with Fly (it flies to Celadon City): a save left
  indoors fails it, as it fails any checkpoint that opens with a Fly.
- Box numbers in the census are relative to the box the PC opens on: FireRed shows a box's name,
  never its number.
- `--options census=reuse` trusts the kept census while it is fresh. A pass whose box changes
  are all deposits with a `"to"` into named slots updates the kept census and the living-dex
  file; any other pass (a trade, a withdraw, a catch it does not deposit) marks them stale
  ([living dex](living_dex.md)).
- Reuse cannot see hand play, `gamepilot ctl` presses or a new save in between; it is opt-in,
  and after any of those run the census again (the default).
- Ball choice (`--options ball=...` and `--options balls=...`) overrides the ball thrown during
  catches; `01-ultra-balls` still buys Ultra Balls at Indigo Plateau (start from `02-voltorb`
  if you bring your own Poké Balls or Great Balls). When a plan omits `balls`, pre-flight computes
  the required ball count from Gen 3 catch-rate math (see [Capture Ball Budget](/docs/frlg/ball-count.md)).
- It never weakens a Pokemon before throwing: Ultra Balls catch these three often enough at full HP.

## How it works

The first slice of the collector in `docs/roadmap/frlg-dex-exclusives.md` (issue #15, step 5),
every catch shiny (issue #14), toward the 60 caught the National Pokedex needs (Sevii checkpoint 07,
`docs/roadmap/frlg-sevii-islands.md`).

Each catch is the `wild_rng` action ([Wild RNG](wild_rng.md)) on the seed table
`src/games/pokemon/frlg/assets/rng_seeds_mgba_sevii_save.json`, measured on mGBA from the Sevii story's
end save, plus the plan's `seed_shift`. On mGBA the seed a title-screen press gives depends a
little on the save the game boots from: by where the last save left the flash sectors (the save
count modulo 14), the boot ends 0, 4, 8 or 12 timer counts later, and every seed moves with it.

Each catch saves twice (in the grass, then the catch), so in this chain the grass saves are the
save file's 139th, 141st and 143rd, which add 8, 4 and 4. Each offset was measured from the
checkpoint's own state before the reset: the seed a press 1801 frames after the reset gives,
against the table's.

**On the Switch.** A catch plan that names no `frame_model` or `seeds` takes the backend's: the
Switch frame model (`Frlg_rng.Rng_timings.switch`) and the seed table
`rng_seeds_switch_fr_eng.json`. The reset closes the GBA app from HOME, starts it again and
presses A on the title at the target's seed. Each console's timing offsets live in
`switch_rng_calibration.json` in the local FRLG config.

The file keeps `boot_offset_ms` and `seed_shift` per console, and under `ingame_offsets` one
in-game offset per press sequence (`wild`, `gift`, `static_talk`, `static_poke_flute`), since
each sequence lands a console's advances differently. A miss corrects the boot offset and its own
sequence's in-game offset; a sequence with none reads 0.

A version 1 file (one `ingame_offset` per console) is read with that offset as `wild`, and the
next correction writes version 2.

They are keyed by the console the run drives: the one `--console ID` names (or the console in
`consoles.json` whose controller board `--serial` is). A Switch run with an RNG checkpoint on an
unconfigured board is refused before any button: pass `--console ID`.

With a catch policy (`--options catch_mode=...`) the Switch checks the battle intro for the
shiny sparkle (`Frlg_readers.Shiny_encounter_detector`). On a miss it catches the Pokémon with
the plan's ball, or the one on `cal_ball_row` (`--options cal_ball_row=1` for Master Balls), reads
its Summary to find the seed and advance it really hit, refines the console's offsets
(`Frlg_rng.Rolling_calibrator`) and resets without saving.

Shiny Growlithe and Oddish were caught this way on console B (2026-11-27, `--options
ball=luxury-ball balls=30 catch_mode=spore_ball cal_ball_row=1 attempts=25`).

The waits can still land a few advances off the target: the overworld's RNG does not advance
exactly once a frame (Route 11's walkers draw on it too). So a plan also holds the fork's
`ingame_offset` calibration, found by replaying its presses on the grass save with an RNG trace in
the lab: -1 for Voltorb, -3 for Drowzee, +1 for Ekans.

The plain catches of the first version of this program (catch whatever the Pokedex lacks, run
from the rest) are gone: every catch toward the 60 is to be shiny.

**Next.**

- More grass routes, one checkpoint each from a Center with its map in PokemonSimulation: Route 22
  (Mankey), Routes 24 and 25 (Weedle, Caterpie), Route 8 (Meowth, Growlithe; behind a Cut tree),
  Routes 12 to 15 (Venonat, Ditto). Each needs its `seed_shift` and `ingame_offset` measured.
- A seed calibration from a miss, as the fork calibrates, so a plan needs no measured offsets.
- A `caught` precondition (the Trainer Card's count), so Sevii 07 can require 60.
