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
  before `09-shiny-shellder` and `25-switch-horsea`.
- `09-shiny-shellder` and `25-switch-horsea` require the Super Rod registered on Select, and
  `10-shiny-scyther` requires 5,500 Game Corner coins.
- `11-shiny-paras` keeps its catch in the party (it becomes the Spore catcher of
  [Catcher Prep](catcher_prep.md)'s `02-train-catchers`), so it needs a free party slot; it
  ends outside Route 4's Center, where that checkpoint starts. It is timed for the Switch only.
- From `13-shiny-meowth` on, each catch is timed for the Switch with the console's calibration, on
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
  and fails without buying when it falls short. Clefairy's (`23`) coins come later. When fewer
  Dratini are still needed, `--options coins=N` fills the Coin Case to `N` instead (2,800 for one,
  at most ¥56,000).
- `26-seafoam-west-entrance` catches nothing: it flies to Fuchsia, uses a Super Repel if the bag holds one and surfs
  from Route 19's beach path down Route 19 and west along Route 20, with the sweeper in front for
  any swimmer not yet beaten who sees the player (Swimmer Shirley at least). It steps off onto
  the plateau west of Seafoam Islands, walks in by the west entrance and ends on 1F with
  Parasect in front again. Bring a Surf user; a Super Repel is optional but saves wild battles.
- `27-seafoam-1f-boulders` catches nothing: from where `26` ends, it pushes both of 1F's
  Strength boulders into their holes, walking round each boulder where it now stands, uses a
  Super Repel (if held) once 26's has run out, drops through the east hole to B1F. Bring a
  Strength user; a second Super Repel is optional.
- `28-seafoam-b1f-boulders` catches nothing: from where `27` drops, it pushes B1F's east boulder
  into its hole, climbs to 1F and drops back down its west hole beside B1F's west boulder, pushes
  that one in too, drops to B2F. 27's Super Repel lasts it.
- `29-seafoam-b2f-boulders` catches nothing: from where `28` drops, it pushes B2F's west boulder
  into its hole, climbs by B1F's west ledge and 1F to 1F's east hole, drops through it and B1F's
  east hole beside B2F's east boulder, pushes that one in too (B3F's current stops), drops onto
  B3F's water.
- `30-seafoam-b3f-boulders` catches nothing: from B3F's water it climbs to the middle ledge, uses
  a Super Repel (if held) once 29's has run out, pushes the two boulders whose fall stops B4F's current into
  B3F's holes (the other two out of the way), drops onto B4F's water.
- `31-seafoam-articuno-front` catches nothing: it surfs up B4F to the tile below Articuno and puts
  the Spore Parasect first. It refuses to start when the party has no free slot.
- `32-articuno` first uses a Full Heal on Parasect and on Scyther (slots 1 and 2; bring two) and
  saves, then resets the Switch, timed for a shiny Articuno, and catches it with Scyther's False
  Swipe, Parasect's Spore and Luxury Balls. Articuno is not a version exclusive: run it with
  `--options target=specific-list --options species=articuno`.
- `76-mewtwo` starts where the [Sevii Story](sevii_story.md)'s `18b-mewtwo-front` ends, facing
  Mewtwo in Cerulean Cave B1F. It puts the Stun Spore Parasect back in front, cures and saves,
  then resets the Switch, timed for a shiny Mewtwo (the A on its cry line starts the battle).
- `76-mewtwo` catches it with Scyther's False Swipe, Parasect's Stun Spore (Safeguard would block
  a re-sleep) and Luxury Balls, Lv 100 Blastoise in slot 4 as the wall. Run it with
  `--options target=specific-list --options species=mewtwo`.
- `77-leave-cerulean-cave` uses an Escape Rope out to Cerulean City.
- `78-switch-natu` to `81-switch-wobbuffet` catch Natu, Yanma, Wooper (FireRed) and Wobbuffet in
  Six Island's Ruin Valley. Each flies to Vermilion, sails there on the Seagallop and walks over
  the Water Path into the valley's east grass. After the catch it flies back to Six Island and
  sails home, and it stores the catch at Vermilion's Center.
- Bring the Rainbow Pass with Six Island visited ([Sevii Story](sevii_story.md) `15a`) and a
  Surf user. No repel is used: the walk runs from wild battles, two tiles into the grass.
- `82-switch-spinarak` to `84-switch-heracross` catch Spinarak, Ledyba and Heracross in Six
  Island's Pattern Bush. After the Seagallop each surfs up the Water Path's channel to its north
  half and walks through Green Path into the bush's south grass, fighting the trainers it meets.
- `85-switch-qwilfish` (FireRed only) fishes with the Super Rod from the Water Path's west bank, a
  few steps in from Six Island. Bring the Super Rod; it is put on SELECT and saved there.
- `86-switch-sentret` to `89-switch-larvitar` sail to Seven Island and walk south into Sevault
  Canyon: Sentret in the Entrance's west grass, then Phanpy, Skarmory (FireRed) and Larvitar in
  the Canyon's first grass, past the Entrance. The Rainbow Pass is enough
  ([Sevii Story](sevii_story.md) `10`): the walk visits Seven Island, so Fly back finds it.
- `90-switch-hoppip` sails to Five Island and walks east into the Meadow's west grass. Run it
  three times (Hoppip, then copies for Skiploom and Jumpluff) and `91` twice (Piloswine).
- `91-switch-swinub`, `92-switch-delibird` (FireRed only) and `94-switch-sneasel` (LeafGreen only)
  sail to Four Island, surf to Icefall Cave and over its Entrance to 1F's south-west floor. Bring
  Surf and an Escape Rope: the rope takes the player out to Four Island, where Fly works.
- `93-switch-slugma` sails to One Island and takes Kindle Road (Surf, a Super Repel) to the Ruby
  Path, down to B2F's west floor with no boulder pushed; it needs Sevii Story `07`-`08` and an
  Escape Rope. Run it twice: the census names the second copy for Magcargo
  (`evolve=magcargo:38`).
- `95-switch-marill` (LeafGreen only) mirrors `80-switch-wooper` in Six Island's Ruin Valley east
  grass; `96-switch-remoraid` (LeafGreen only) mirrors `85-switch-qwilfish` with the Super Rod on
  the Water Path's south shore. Both load LeafGreen's encounter table.

<!-- generated:needs -->
- 5 free party slots (joining: parasect in 00-dex-party-restore, scyther in 00-dex-party-restore, lapras in 00-egg-party-lapras, parasect in 00-egg-party-restore, scyther in 00-egg-party-restore, oddish in 00-egg-party-restore, golbat in 00-golbat-resume, ditto in 00b-egg-ditto, voltorb in 02-shiny-voltorb, drowzee in 03-shiny-drowzee, ekans in 04-shiny-ekans, growlithe in 05-shiny-growlithe, oddish in 06-shiny-oddish, psyduck in 07-shiny-psyduck, shellder in 09-shiny-shellder, scyther in 10-shiny-scyther, unown in 100-switch-unown, mantine in 101-switch-mantine, paras in 11-shiny-paras, meowth in 13-shiny-meowth, voltorb in 14-switch-voltorb, drowzee in 15-switch-drowzee, magnemite in 16-switch-magnemite, pikachu in 17-switch-pikachu, magneton in 18-switch-magneton, tentacool in 19-switch-tentacool, dratini in 22-switch-dratini, clefairy in 23-switch-clefairy, jigglypuff in 24-switch-jigglypuff, horsea in 25-switch-horsea, articuno in 32-articuno, pidgey in 33-switch-pidgey, rattata in 34-switch-rattata, caterpie in 35-switch-caterpie, metapod in 36-switch-metapod, weedle in 37-switch-weedle, kakuna in 38-switch-kakuna, nidoran-m in 39-switch-nidoran-m, nidoran-f in 40-switch-nidoran-f, mankey in 41-switch-mankey, zubat in 42-switch-zubat, geodude in 43-switch-geodude, spearow in 44-switch-spearow, abra in 45-switch-abra, electabuzz in 46-switch-electabuzz, gastly in 47-switch-gastly, haunter in 48-switch-haunter, cubone in 49-switch-cubone, doduo in 50-switch-doduo, venonat in 51-switch-venonat, gloom in 52-switch-gloom, pidgeotto in 53-switch-pidgeotto, ditto in 54-switch-ditto, porygon in 55-switch-porygon, fearow in 56-switch-fearow, raticate in 57-switch-raticate, arbok in 58-switch-arbok, golbat in 59-switch-golbat, machop in 60-switch-machop, machoke in 61-switch-machoke, onix in 62-switch-onix, marowak in 63-switch-marowak, primeape in 64-switch-primeape, magikarp in 65-switch-magikarp, poliwag in 66-switch-poliwag, poliwhirl in 67-switch-poliwhirl, gyarados in 68-switch-gyarados, seadra in 69-switch-seadra, krabby in 71-switch-krabby, moltres in 74-moltres, mewtwo in 76-mewtwo, natu in 78-switch-natu, yanma in 79-switch-yanma, wooper in 80-switch-wooper, wobbuffet in 81-switch-wobbuffet, spinarak in 82-switch-spinarak, ledyba in 83-switch-ledyba, heracross in 84-switch-heracross, qwilfish in 85-switch-qwilfish, sentret in 86-switch-sentret, phanpy in 87-switch-phanpy, skarmory in 88-switch-skarmory, larvitar in 89-switch-larvitar, hoppip in 90-switch-hoppip, swinub in 91-switch-swinub, delibird in 92-switch-delibird, slugma in 93-switch-slugma, sneasel in 94-switch-sneasel, marill in 95-switch-marill, remoraid in 96-switch-remoraid, dunsparce in 97-switch-dunsparce, murkrow in 98-switch-murkrow, misdreavus in 99-switch-misdreavus)
- squirtle in the party (pc_deposit)
- pidgeotto holds no Mail (pc_deposit)
- squirtle holds no Mail (pc_deposit)
- a member holds no Mail (pc_deposit)
- a member knows fly (fly)
- a member knows surf (surf)
- a member knows strength (push_boulder)
- the lead's move 1 is spore (wild_rng)
- the thunder badge (fly)
- the soul badge (surf)
- the rainbow badge (push_boulder)
- money at least ¥45300 (all the purchases)
- rare-candy at least x1 (mart_sell)
- full-heal at least x6 (heal_party)
- hyper-potion at least x6 (heal_party)
- luxury-ball at least x528 (wild_rng)
- poke-ball at least x2399 (wild_rng)
- escape-rope at least x10 (use_item)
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
| `cal_ball_row` | 0 to 20 | optional | 0-based Poké Balls pocket row for non-shiny calibration catches (default 0; e.g. 1 for Master Ball) |
| `attempts` | 1 to 99 | optional | max RNG reset attempts per checkpoint (overrides plan default) |
| `target` | everything \| missing-on-dex \| version-exclusive \| version-exclusive-uncaught \| specific-list | default `everything` | which species to catch (everything, missing-on-dex: those short in the box census; version-exclusive: lines only the save's game has) |
| `species` | text | optional | comma-separated species slugs for target=specific-list (e.g. ekans,voltorb) |
| `sell-rare-candy` | 0 to 99 | optional | most Rare Candies 20-sell-rare-candies sells (plan: 47; 0 skips it) |
| `keep-rare-candy` | 0 to 999 | optional | Rare Candies 20-sell-rare-candies leaves in the bag (plan: 20) |
| `coins` | 1 to 9999 | optional | coins 21-game-corner-coins fills the Coin Case to (plan: 5600, two Dratini; 2800 for one) |
| `census` | run \| reuse | default `run` | run: walk every box at Celadon's PC before the chain to count what the save holds (target=everything and missing-on-dex); reuse: the save's last census, if nothing passed since |
| `game` | firered \| leafgreen | default `firered` | the save's game: the dex wants that game's version exclusives, not the other's |
| `evolve` | text | optional | evolve each catch before its deposit, <into>:<level or stone>,... (e.g. metapod:7,butterfree:10); set per copy from the census |
| `max_rare_candies` | 0 to 50 | optional | Rare Candies a Switch calibration may use on a missed catch whose reading matches several RNG states, to tell them apart; the soft reset gives them back (default 0: none) |
| `tid` | 0 to 65535 | optional | your trainer ID (overrides GAMEPILOT_FRLG_TID and trainer_ids.json) |
| `sid` | 0 to 65535 | optional | your secret ID (overrides GAMEPILOT_FRLG_SID and trainer_ids.json) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; each Fly checks its menu lists FLY, and fails at once without the option |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`). Pass `--options shiny=false` to skip RNG resets and shiny checks on mGBA and
catch the target species (or claim a Game Corner prize) directly.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.dex_collection --from 00-dex-party-restore --to 99-switch-misdreavus --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.dex_collection --from 00-dex-party-restore --to 99-switch-misdreavus --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.dex_collection --from 00-dex-party-restore --to 99-switch-misdreavus
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 00-dex-party-restore | Four Island Center: the dex catchers back after egg RNG |
| 00-egg-party-lapras | From the Four Island harbor sailor: Pidgeotto and Scyther to Box 2, Lapras out of the PC, party Parasect, Lapras, Oddish; 9 Ultra Balls at the Mart; then the Blastoise taken back and left again at the Day Care lady, facing her |
| 00-egg-party-lapras-candies | From 01-egg-prep's save in the Four Island Day Care: 200 Rare Candies out of the Center PC's item storage, back to the lady, the Ditto taken back and left again, facing her |
| 00-egg-party-lapras-releave | Re-leave Ditto after the hand candy trip |
| 00-egg-party-restore | Take Parasect, Scyther and Oddish back into the party at the Four Island PC |
| 00-golbat-resume | Scratch: Golbat Wild RNG from the save at Victory Road 2F (45,10) |
| 00-parasect-lead | Scratch: Parasect (Spore) to party slot 1 for wild RNG catches, then save |
| 00-sevii-to-vermilion | Scratch: from Four Island back to Kanto by the Seagallop to Vermilion, so mainland Fly works |
| 00-teach-surf-lapras | At 01-egg-prep's end in the Four Island Day Care house: HM03 Surf taught to Lapras, no step taken |
| 00-vr-to-four-island | Scratch: Victory Road 2F save to Four Island harbor |
| 00a-egg-to-four-island | From anywhere outdoors in Kanto: by ferry to Four Island and in its Pokemon Center, in front of the nurse |
| 00b-egg-ditto | From the Four Island Center's nurse: the Ditto from the PC, out of the Center |
| 00c-egg-daycare | From outside the Four Island Center: Max Repels at the Mart, then Blastoise and Ditto left at the Day Care lady, facing her |
| 00d-egg-party-trim | From the Four Island Day Care mat: Parasect, Scyther and Oddish to Box 2 at the Center's PC, then the Ditto left with the lady again, facing her |
| 00e-egg-leave-ditto | From below the Four Island Day Care man: into the house to the lady, the Ditto left with her (the Blastoise already there), facing her |
| 00f-egg-squirtle-deposit | After the shiny Squirtle hatched on Four Island: to the Center's PC, the Squirtle to its living-dex slot |
| 00g-egg-redrop-ditto | From below the Four Island Day Care man: to the lady, the Blastoise taken back and left again, facing her |
| 00h-egg-restock | From across the Day Care lady's counter: 12 Max Repels at the Four Island Mart, back to her, the Ditto taken back and left again, facing her |
| 00i-egg-untimed | From 01-egg-prep's save at (28, 23): 38 more laps (10 egg rolls), then the Day Care man's egg |
| 00j-egg-repel-count | Across the Day Care lady's counter after the drop-off: a Max Repel, then the 254-step route, its end watched |
| 00k-egg-hatch | From 01-egg-prep's save at (28, 23): 00i's laps and the man's egg, then the lap on until it hatches |
| 01-ultra-balls | From anywhere outdoors: Ultra Balls at Indigo Plateau, healed, outdoors |
| 02-shiny-voltorb | From anywhere outdoors: a shiny Voltorb in Route 10's grass by the wild RNG, stored in the PC, back to the nurse |
| 03-shiny-drowzee | From anywhere outdoors: a shiny Drowzee in Route 11's grass by the wild RNG, stored in the PC, back to the nurse |
| 04-shiny-ekans | From anywhere outdoors: a shiny Ekans in Route 10's grass by the wild RNG, stored in the PC, back to the nurse |
| 05-shiny-growlithe | From anywhere outdoors: shiny Growlithe in Route 7 grass, deposited and healed |
| 06-shiny-oddish | From anywhere outdoors: shiny Oddish in Route 7 grass, deposited and healed |
| 07-shiny-psyduck | From anywhere outdoors: shiny Psyduck surfing in Viridian City pond, deposited and healed |
| 08-wake-snorlax | From anywhere outdoors: Route 12 open south, with its sleeping Snorlax woken and knocked out if present, saved |
| 09-shiny-shellder | From anywhere outdoors: shiny Shellder with Super Rod on Vermilion City shore, deposited and healed |
| 10-shiny-scyther | From anywhere outdoors: shiny Scyther prize at Celadon Game Corner, deposited |
| 100-switch-unown | From anywhere outdoors in Kanto: Unown in Seven Island's Tanoby Ruins Monean Chamber (100% cave, Lv 25) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 101-switch-mantine | From anywhere outdoors in Kanto: Mantine off Seven Island's Trainer Tower (5% Surf, Lv 35-40, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 11-shiny-paras | From anywhere outdoors: a shiny Paras in Mt. Moon B1F by the wild RNG, kept in the party, healed at Route 4's Center |
| 12-super-rod | From anywhere outdoors: the Super Rod from the Fishing Guru's brother in Route 12's Fishing House, outside it |
| 13-shiny-meowth | From anywhere outdoors: shiny Meowth in Route 7 grass, deposited and healed |
| 14-switch-voltorb | From anywhere outdoors: shiny Voltorb in Route 10's north grass, timed for the Switch, deposited and healed |
| 15-switch-drowzee | From anywhere outdoors: shiny Drowzee in Route 11's west grass, timed for the Switch, deposited and healed |
| 16-switch-magnemite | From anywhere outdoors: shiny Magnemite in the Power Plant, reached on Surf, timed for the Switch, deposited and healed in Lavender Town |
| 17-switch-pikachu | From anywhere outdoors: shiny Pikachu in the Power Plant, reached on Surf, timed for the Switch, deposited and healed in Lavender Town |
| 18-switch-magneton | From anywhere outdoors: shiny Magneton in the Power Plant, reached on Surf, timed for the Switch, deposited and healed in Lavender Town |
| 19-switch-tentacool | From anywhere outdoors: shiny Tentacool surfing in Vermilion City's harbor, timed for the Switch, deposited and healed |
| 20-sell-rare-candies | From anywhere outdoors: Rare Candies sold at the Celadon Dept. Store for Game Corner coins, 20 kept |
| 21-game-corner-coins | From anywhere outdoors: 5,600 coins in the Coin Case at Celadon Game Corner for two Dratini prizes |
| 22-switch-dratini | From anywhere outdoors: shiny Dratini prize at Celadon Game Corner, timed for the Switch, deposited |
| 23-switch-clefairy | From anywhere outdoors: shiny Clefairy prize at Celadon Game Corner, timed for the Switch, deposited |
| 24-switch-jigglypuff | From anywhere outdoors: shiny Jigglypuff in Route 3's east grass, timed for the Switch, deposited and healed |
| 25-switch-horsea | From anywhere outdoors: shiny Horsea with Super Rod on Vermilion City shore, timed for the Switch, deposited and healed |
| 26-seafoam-west-entrance | From anywhere outdoors: on Seafoam Islands 1F inside its west entrance, surfed there from Fuchsia over Routes 19 and 20, saved |
| 27-seafoam-1f-boulders | From inside Seafoam Islands' west entrance: both 1F Strength boulders pushed into their holes, dropped to B1F, saved |
| 28-seafoam-b1f-boulders | From Seafoam Islands B1F where 27 dropped: both B1F Strength boulders pushed into their holes, dropped to B2F, saved |
| 29-seafoam-b2f-boulders | From Seafoam Islands B2F where 28 dropped: both B2F Strength boulders pushed into their holes, dropped to B3F with its current stopped, saved |
| 30-seafoam-b3f-boulders | From Seafoam Islands B3F where 29 dropped: both B3F Strength boulders that block B4F's current pushed into their holes, dropped to B4F with its current stopped, saved |
| 31-seafoam-articuno-front | From Seafoam Islands B4F where 30 dropped: in front of Articuno, the Spore Parasect leading, saved |
| 32-articuno | In front of Articuno on Seafoam Islands B4F: hard reset timed for a shiny Articuno, caught, summary star checked, saved |
| 33-switch-pidgey | From anywhere outdoors: Pidgey on Route 1 (50% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 34-switch-rattata | From anywhere outdoors: Rattata on Route 1 (50% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 35-switch-caterpie | From anywhere outdoors: Caterpie in Viridian Forest (40% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 36-switch-metapod | From anywhere outdoors: Metapod in Viridian Forest (5% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 37-switch-weedle | From anywhere outdoors: Weedle in Viridian Forest (40% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 38-switch-kakuna | From anywhere outdoors: Kakuna in Viridian Forest (10% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 39-switch-nidoran-m | From anywhere outdoors: Nidoran-M on Route 3 (14% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 40-switch-nidoran-f | From anywhere outdoors: Nidoran-F on Route 3 (1% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 41-switch-mankey | From anywhere outdoors: Mankey on Route 22 (45% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 42-switch-zubat | From anywhere outdoors: Zubat in Mt. Moon 1F (69% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 43-switch-geodude | From anywhere outdoors: Geodude in Mt. Moon 1F (25% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 44-switch-spearow | From anywhere outdoors: Spearow on Route 10 (35% grass, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 45-switch-abra | From anywhere outdoors: Abra prize at Celadon Game Corner (180 coins, avoids Teleport, FireRed mainland), timed for the Switch (or regular claim with shiny=false), deposited |
| 46-switch-electabuzz | From anywhere outdoors: Electabuzz in the Power Plant (5% floor, FireRed exclusive), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 47-switch-gastly | From anywhere outdoors: Gastly in Pokemon Tower 3F (90% floor, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 48-switch-haunter | From anywhere outdoors: Haunter in Pokemon Tower 7F (15% floor, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 49-switch-cubone | From anywhere outdoors: Cubone in Pokemon Tower 7F (10% floor, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 50-switch-doduo | From anywhere outdoors: Doduo on Route 18 (35% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 51-switch-venonat | From anywhere outdoors: Venonat on Route 15 (30% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 52-switch-gloom | From anywhere outdoors: Gloom on Route 15 (5% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 53-switch-pidgeotto | From anywhere outdoors: Pidgeotto on Route 15 (5% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 54-switch-ditto | From anywhere outdoors: Ditto on Route 15 (5% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 55-switch-porygon | From anywhere outdoors: Porygon prize at Celadon Game Corner (9999 coins, FireRed mainland), timed for the Switch (or regular claim with shiny=false), deposited |
| 56-switch-fearow | From anywhere outdoors: Fearow on Route 18 (15% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 57-switch-raticate | From anywhere outdoors: Raticate on Route 18 (15% grass, Cut-free, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 58-switch-arbok | From anywhere outdoors: Arbok in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 59-switch-golbat | From anywhere outdoors: Golbat in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 60-switch-machop | From anywhere outdoors: Machop in Victory Road 2F (20% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 61-switch-machoke | From anywhere outdoors: Machoke in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 62-switch-onix | From anywhere outdoors: Onix in Victory Road 2F (20% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 63-switch-marowak | From anywhere outdoors: Marowak in Victory Road 2F (5% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 64-switch-primeape | From anywhere outdoors: Primeape in Victory Road 2F (10% cave, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 65-switch-magikarp | From anywhere outdoors: Magikarp in Celadon City (99% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 66-switch-poliwag | From anywhere outdoors: Poliwag on Route 22 (40% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 67-switch-poliwhirl | From anywhere outdoors: Poliwhirl on Route 22 (40% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 68-switch-gyarados | From anywhere outdoors: Gyarados on Route 22 (15% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 69-switch-seadra | From anywhere outdoors: Seadra in Pallet Town (4% Super Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 70-good-rod | From anywhere outdoors: the Good Rod from Fuchsia City's Fishing Guru, registered on SELECT, outside his house |
| 71-switch-krabby | From anywhere outdoors: Krabby in Pallet Town (20% Good Rod, FireRed mainland), timed for the Switch (or regular catch with shiny=false), deposited and healed |
| 72-to-mt-ember | From anywhere outdoors: Fly to Vermilion, take the Seagallop to One Island, Surf and walk Kindle Road to Mt. Ember Exterior, saved |
| 73-mt-ember-moltres-front | From Mt. Ember Exterior's entrance: climb through Summit Path, push the Summit Strength boulders, stand facing Moltres, saved |
| 74-moltres | In front of Moltres on Mt. Ember Summit: hard reset timed for a shiny Moltres, caught, summary star checked, saved |
| 75-leave-mt-ember | From Moltres's spot on Mt. Ember Summit: Escape Rope out to Mt. Ember's exterior, outdoors for Fly |
| 76-mewtwo | In front of Mewtwo in Cerulean Cave B1F: hard reset timed for a shiny Mewtwo, caught in a Luxury Ball, summary star checked, saved |
| 77-leave-cerulean-cave | From Mewtwo's spot in Cerulean Cave B1F: Escape Rope out to Cerulean City, outdoors for Fly |
| 78-switch-natu | From anywhere outdoors in Kanto: Natu in Six Island's Ruin Valley (25% grass, Lv 15-20) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 79-switch-yanma | From anywhere outdoors in Kanto: Yanma in Six Island's Ruin Valley (10% grass, Lv 18) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 80-switch-wooper | From anywhere outdoors in Kanto: Wooper in Six Island's Ruin Valley (10% grass, Lv 15, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 81-switch-wobbuffet | From anywhere outdoors in Kanto: Wobbuffet in Six Island's Ruin Valley (5% grass, Lv 25) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 82-switch-spinarak | From anywhere outdoors in Kanto: Spinarak in Six Island's Pattern Bush (30% grass, Lv 9-14) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 83-switch-ledyba | From anywhere outdoors in Kanto: Ledyba in Six Island's Pattern Bush (5% grass, Lv 9-14) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 84-switch-heracross | From anywhere outdoors in Kanto: Heracross in Six Island's Pattern Bush (20% grass, Lv 15-30) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 85-switch-qwilfish | From anywhere outdoors in Kanto: Qwilfish on Six Island's Water Path (40% Super Rod, Lv 15-25, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 86-switch-sentret | From anywhere outdoors in Kanto: Sentret in Seven Island's Sevault Canyon Entrance (30% grass, Lv 10-15) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 87-switch-phanpy | From anywhere outdoors in Kanto: Phanpy in Seven Island's Sevault Canyon (20% grass, Lv 15) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 88-switch-skarmory | From anywhere outdoors in Kanto: Skarmory in Seven Island's Sevault Canyon (5% grass, Lv 30, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 89-switch-larvitar | From anywhere outdoors in Kanto: Larvitar in Seven Island's Sevault Canyon (5% grass, Lv 15-20) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 90-switch-hoppip | From anywhere outdoors in Kanto: Hoppip in Five Island's Meadow (15% grass, Lv 10-15) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 91-switch-swinub | From anywhere outdoors in Kanto: Swinub in Four Island's Icefall Cave 1F (50% cave, Lv 23-31) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 92-switch-delibird | From anywhere outdoors in Kanto: Delibird in Four Island's Icefall Cave 1F (5% cave, Lv 30, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 93-switch-slugma | From anywhere outdoors in Kanto: Slugma in One Island's Mt. Ember Ruby Path B2F (60% cave, Lv 22-32) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 94-switch-sneasel | From anywhere outdoors in Kanto: Sneasel in Four Island's Icefall Cave 1F (5% cave, Lv 30, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 95-switch-marill | From anywhere outdoors in Kanto: Marill in Six Island's Ruin Valley (10% grass, Lv 15, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 96-switch-remoraid | From anywhere outdoors in Kanto: Remoraid on Six Island's Water Path (40% Super Rod, Lv 15-25, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 97-switch-dunsparce | From anywhere outdoors in Kanto: Dunsparce in Three Isle Port's east grass (100% grass, Lv 5-35) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 98-switch-murkrow | From anywhere outdoors in Kanto: Murkrow in Five Island's Lost Cave Room 1 (5% cave, Lv 22, FireRed only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |
| 99-switch-misdreavus | From anywhere outdoors in Kanto: Misdreavus in Five Island's Lost Cave Room 1 (5% cave, Lv 22, LeafGreen only) over the Seagallop, timed for the Switch (or regular catch with shiny=false), deposited and healed at Vermilion |

<!-- plans: bf67bcc12ea9 -->
<!-- /generated -->


## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 00-dex-party-restore | pidgeotto in the party (party_swap); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 00-egg-party-lapras | pidgeotto in the party (pc_deposit); scyther in the party (pc_deposit); parasect in the party (party_swap); pidgeotto holds no Mail (pc_deposit); scyther holds no Mail (pc_deposit); money at least ¥10800 (mart); at the start, FourIsland_Harbor |
| 00-egg-party-lapras-candies | at the start, FourIsland_PokemonDayCare |
| 00-egg-party-lapras-releave | at the start, FourIsland_PokemonDayCare |
| 00-egg-party-restore | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 00-golbat-resume | the lead's move 1 is spore (wild_rng); poke-ball at least x37 (wild_rng); at the start, VictoryRoad_2F |
| 00-parasect-lead | parasect in the party (party_swap); at the start, FourIsland_PokemonCenter_1F |
| 00-sevii-to-vermilion | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 00-teach-surf-lapras | lapras in the party (teach); at the start, FourIsland_PokemonDayCare |
| 00-vr-to-four-island | a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, VictoryRoad_2F |
| 00a-egg-to-four-island | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 00b-egg-ditto | at the start, FourIsland_PokemonCenter_1F |
| 00c-egg-daycare | blastoise in the party (daycare_leave); ditto in the party (daycare_leave); money at least ¥2100 (mart); at the start, FourIsland |
| 00d-egg-party-trim | parasect in the party (pc_deposit); scyther in the party (pc_deposit); oddish in the party (pc_deposit); ditto in the party (daycare_leave); parasect holds no Mail (pc_deposit); scyther holds no Mail (pc_deposit); oddish holds no Mail (pc_deposit); at the start, FourIsland_PokemonDayCare |
| 00e-egg-leave-ditto | ditto in the party (daycare_leave); at the start, FourIsland |
| 00f-egg-squirtle-deposit | squirtle in the party (pc_deposit); squirtle holds no Mail (pc_deposit); at the start, FourIsland |
| 00g-egg-redrop-ditto | at the start, FourIsland |
| 00h-egg-restock | money at least ¥8400 (mart) |
| 00i-egg-untimed |  |
| 00j-egg-repel-count | party includes egg |
| 00k-egg-hatch |  |
| 01-ultra-balls | party includes squirtle; a member knows fly (fly); the thunder badge (fly); money at least ¥24000 (mart); at the start, anywhere outdoors where Fly works |
| 02-shiny-voltorb | a member holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); ultra-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 03-shiny-drowzee | a member knows fly (fly); the thunder badge (fly); ultra-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 04-shiny-ekans | a member knows fly (fly); the thunder badge (fly); ultra-ball at least x5 (wild_rng); at the start, anywhere outdoors where Fly works |
| 05-shiny-growlithe | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 06-shiny-oddish | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 07-shiny-psyduck | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 08-wake-snorlax | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 09-shiny-shellder | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 10-shiny-scyther | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 100-switch-unown | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x14 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 101-switch-mantine | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x99 (wild_rng); at the start, anywhere outdoors where Fly works |
| 11-shiny-paras | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); luxury-ball at least x30 (wild_rng); at the start, anywhere outdoors where Fly works |
| 12-super-rod | party includes paras; blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 13-shiny-meowth | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); super-rod at least x1 (promised before); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 14-switch-voltorb | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 15-switch-drowzee | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 16-switch-magnemite | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 17-switch-pikachu | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 18-switch-magneton | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x57 (wild_rng); at the start, anywhere outdoors where Fly works |
| 19-switch-tentacool | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 20-sell-rare-candies | a member knows fly (fly); the thunder badge (fly); rare-candy at least x1 (mart_sell); at the start, anywhere outdoors where Fly works |
| 21-game-corner-coins | a member knows fly (fly); the thunder badge (fly); money at least ¥112000 (buy_coins); at the start, anywhere outdoors where Fly works |
| 22-switch-dratini | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 23-switch-clefairy | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 24-switch-jigglypuff | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x19 (wild_rng); at the start, anywhere outdoors where Fly works |
| 25-switch-horsea | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x14 (wild_rng); at the start, anywhere outdoors where Fly works |
| 26-seafoam-west-entrance | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 27-seafoam-1f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_1F |
| 28-seafoam-b1f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_B1F |
| 29-seafoam-b2f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_B2F |
| 30-seafoam-b3f-boulders | a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, SeafoamIslands_B3F |
| 31-seafoam-articuno-front | a free party slot; parasect in the party (party_swap); at the start, SeafoamIslands_B4F |
| 32-articuno | a free party slot; full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng); at the start, SeafoamIslands_B4F |
| 33-switch-pidgey | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 34-switch-rattata | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 35-switch-caterpie | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 36-switch-metapod | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 37-switch-weedle | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 38-switch-kakuna | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 39-switch-nidoran-m | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 40-switch-nidoran-f | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 41-switch-mankey | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 42-switch-zubat | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 43-switch-geodude | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 44-switch-spearow | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 45-switch-abra | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 46-switch-electabuzz | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 47-switch-gastly | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 48-switch-haunter | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 49-switch-cubone | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 50-switch-doduo | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 51-switch-venonat | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 52-switch-gloom | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 53-switch-pidgeotto | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 54-switch-ditto | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x99 (wild_rng); at the start, anywhere outdoors where Fly works |
| 55-switch-porygon | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 56-switch-fearow | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 57-switch-raticate | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x26 (wild_rng); at the start, anywhere outdoors where Fly works |
| 58-switch-arbok | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 59-switch-golbat | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 60-switch-machop | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x18 (wild_rng); at the start, anywhere outdoors where Fly works |
| 61-switch-machoke | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x37 (wild_rng); at the start, anywhere outdoors where Fly works |
| 62-switch-onix | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 63-switch-marowak | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 64-switch-primeape | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 65-switch-magikarp | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 66-switch-poliwag | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 67-switch-poliwhirl | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 68-switch-gyarados | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 69-switch-seadra | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 70-good-rod | a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
| 71-switch-krabby | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); good-rod at least x1 (promised before); poke-ball at least x14 (wild_rng); at the start, anywhere outdoors where Fly works |
| 72-to-mt-ember | a free party slot; a member knows fly (fly); a member knows surf (surf); the thunder badge (fly); the soul badge (surf); at the start, anywhere outdoors where Fly works |
| 73-mt-ember-moltres-front | blastoise in the party (party_swap); parasect in the party (party_swap); a member knows strength (push_boulder); the rainbow badge (push_boulder); at the start, MtEmber_Exterior |
| 74-moltres | a free party slot; full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x99 (static_rng); at the start, MtEmber_Summit |
| 75-leave-mt-ember | escape-rope at least x1 (use_item); at the start, MtEmber_Summit |
| 76-mewtwo | a free party slot; parasect in the party (party_swap); full-heal at least x2 (heal_party); hyper-potion at least x2 (heal_party); luxury-ball at least x300 (static_rng); at the start, CeruleanCave_B1F |
| 77-leave-cerulean-cave | escape-rope at least x1 (use_item); at the start, CeruleanCave_B1F |
| 78-switch-natu | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 79-switch-yanma | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x45 (wild_rng); at the start, anywhere outdoors where Fly works |
| 80-switch-wooper | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 81-switch-wobbuffet | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 82-switch-spinarak | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 83-switch-ledyba | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 84-switch-heracross | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 85-switch-qwilfish | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 86-switch-sentret | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 87-switch-phanpy | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x27 (wild_rng); at the start, anywhere outdoors where Fly works |
| 88-switch-skarmory | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x99 (wild_rng); at the start, anywhere outdoors where Fly works |
| 89-switch-larvitar | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x76 (wild_rng); at the start, anywhere outdoors where Fly works |
| 90-switch-hoppip | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x12 (wild_rng); at the start, anywhere outdoors where Fly works |
| 91-switch-swinub | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x14 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 92-switch-delibird | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x76 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 93-switch-slugma | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x17 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 94-switch-sneasel | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x57 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 95-switch-marill | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 96-switch-remoraid | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 97-switch-dunsparce | a member knows fly (fly); the lead's move 1 is spore (wild_rng); the thunder badge (fly); poke-ball at least x17 (wild_rng); at the start, anywhere outdoors where Fly works |
| 98-switch-murkrow | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x99 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
| 99-switch-misdreavus | a member knows fly (fly); a member knows surf (surf); the lead's move 1 is spore (wild_rng); the thunder badge (fly); the soul badge (surf); poke-ball at least x76 (wild_rng); escape-rope at least x1 (use_item); at the start, anywhere outdoors where Fly works |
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
(`[Checkpoints] 35-switch-caterpie: 2 copies to catch`), and skips its later ones.

A copy for a later stage the census lacks evolves before its deposit: the catch plan's `evolve`
step feeds Rare Candies until each level evolution and uses the stone where the requirement's
`evolve` names one (`[Checkpoints] 35-switch-caterpie: a copy for butterfree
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

- `02-shiny-voltorb`, `03-shiny-drowzee` and `04-shiny-ekans` are mGBA only: their plans name
  the mGBA seed table and frame model, with a `seed_shift` measured for each grass save of the
  Sevii story's end save. Started from another save, they miss: the checkpoint fails before
  saving (`wild_rng_not_shiny`). The other catches take their timing from the backend and run on
  both (below).
- The Power Plant catches cross Route 10's river with `surf_legs`: holds south, west and north,
  each until a wall or the ledge above the island stops the player; a wild Tentacool on the way
  is fled and the hold taken up again. Not run on the console yet.
- `26-seafoam-west-entrance` walks the sea like land instead: a route that starts on water counts
  its tiles at Surf's speed (a run's) and steps off onto land, so a wild battle fled on the way
  leaves the walk reckoned from the battle's timing; the Super Repel keeps them away. It has
  passed on console B, and on mGBA up to the cave (the mGBA save's party has no Parasect for the
  last swap).
- A checkpoint's opening Fly is skipped when the run knows the player is already on that town's
  map (`skip_if` `on_map`), and the player walks instead: a Fly to the town the player stands in
  lands where it took off, which the fly action takes for no landing.
- A run that starts from the save with the position unknown still flies, so the Celadon
  checkpoints that another Celadon one follows also end away from the landing: `20` at the Dept.
  Store's west door, `21` and the prizes (`10`, `22`, `23`) outside the prize room.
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
  catches; `01-ultra-balls` still buys Ultra Balls at Indigo Plateau (start from `02-shiny-voltorb`
  if you bring your own Poké Balls or Great Balls). When a plan omits `balls`, pre-flight computes
  the required ball count from Gen 3 catch-rate math (see [Capture Ball Budget](../../frlg/ball-count.md)).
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
the ball on `cal_ball_row` (`--options cal_ball_row=1` for Master Balls), reads its Summary to
find the seed and advance it really hit, refines the console's offsets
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
