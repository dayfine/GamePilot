# Mail Glitch: activation

Turns on the Mail Glitch on a post-game FireRed save, then copies one item with it.

The item copy that ends activation has its own page,
[Item duplication](mail_glitch.item_duplication.md). How the glitch works:
the Pomeg Letterbombers' [Mail Glitch notes](https://pomeg-letterbombers.github.io/pokemon-ace-notes/mail-glitch/).

**What you get:**

- After 08's battle, Mr. Mime (MIMIEN, from an in-game trade) holding a Leppa Berry where its mail
  used to be.
- One "leaked" party mail slot: the game thinks it is in use, but no Pokémon holds it. Item
  duplication needs it.
- On the way: the Coin Case, CH'DING (a traded Farfetch'd that knows Knock Off), and MIMIEN at
  level 33 or more with Recycle.

**Next:** [Supplies](supplies.md) (`frlg.supplies`) and [Team Training](team_training.md)
(`frlg.team_training`) use the glitch to duplicate Rare Candies.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

You need:

- **FireRed or LeafGreen, English.** For LeafGreen pass `--options game=leafgreen`: Abra costs fewer
  coins there, and the 200 the plan buys cover it. The Japanese games store mail differently.
- **A post-game save**, or an earlier one with `--options route=pre_e4`: the plans walk
  through Celadon, Vermilion, Route 2, Lavender, the Pokémon Tower and Victory Road, and fly
  between towns.
- **A sweeper** (default **Blastoise** with **Blizzard**; pass `--options sweeper=SPECIES` and
  `--options depleted-move=MOVE` for another starter/move) in the party to fight the grind's battles
  and Lea & Jed. The grind reads its moves and uses those that hit the wild Pokémon there, best
  first; it stops before the first battle if there is none.
- **Members that know Fly and Cut.** Pass the Fly user's party slot as `--options fly_slot=N`: each
  Fly checks that member's menu lists FLY and stops at once if not.
- **Two free party slots**: one for Abra, a Game Corner prize, and one for Spearow, caught on
  Route 16. On the Switch, `--make-room MAP` can deposit members for you (see below).
- **Ten Poké Balls** for Spearow, or ten of another kind named with `--options ball=great-ball`.
- **Enough money** for every purchase on the way.
- **Where to stand**: outdoors, somewhere you can Fly from. The first thing 01-celadon-setup does is Fly to
  Celadon City.

What the plans need, as the pre-flight checks it (generated from the plans):

<!-- generated:needs 01-celadon-setup..08-activate-and-verify -->
- 2 free party slots (joining: abra in 01b-coins-and-abra, spearow in 02-trade-farfetchd)
- blastoise in the party (grind)
- a member knows fly (fly)
- a member knows cut (cut_tree)
- the thunder badge (fly)
- the cascade badge (cut_tree)
- money at least ¥10350 (all the purchases)
- poke-ball at least x10 (capture)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

On the Switch, the pre-flight reads your save and checks this list before the first checkpoint
runs. A full party makes it name the members to deposit; it never picks a member the plans use, the
lead, or one that knows a field move.

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME and its RNG seed table |
| `sweeper` | text | default `blastoise` | party member that leads and sweeps battles (species slug) |
| `ball` | poke-ball \| great-ball \| ultra-ball \| luxury-ball | optional | the ball 02's Spearow catch needs in the bag (overrides the plan's poke-ball) |
| `depleted-move` | text | default `blizzard` | sweeper move whose PP is drained on Route 8 so the Leppa Berry fires |
| `route` | pre_e4 | optional | plan route manifest under plans/routes/ (omit for the post-E4 Victory Road route) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

Build first (`cd src && opam exec -- dune build`; on the Switch, also the daemon), and set the
`GAMEPILOT_*` variables described in [Running on mGBA](/docs/mgba.md) (mGBA) and
`docs/switch-bring-up.md` (the Switch).

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`).

<!-- generated:commands 01-celadon-setup..08-activate-and-verify -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.mail_glitch --from 01-celadon-setup --to 08-activate-and-verify --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup --to 08-activate-and-verify --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup --to 08-activate-and-verify
```
<!-- /generated -->

A LeafGreen save from before the Elite Four, with Venusaur as the sweeper, Fly on party slot 4 and
only Great Balls, adds these options to each command:

```sh
--options game=leafgreen route=pre_e4 sweeper=venusaur depleted-move=vine-whip fly_slot=4 ball=great-ball
```

**On mGBA** the run starts from a save state, not from the game's save: save one in mGBA (File >
Save State File) with the player standing where Fly works, as `01-celadon-setup.start.ss` in your
`GAMEPILOT_STATES` folder. Each checkpoint then runs three times from its start state, needs two
passes, and its last passing end becomes the next checkpoint's start state, saved beside the first.

**On the Switch** the run starts from the game's last save. Load your save in the game and stand
where Fly works, then save in the game. Each checkpoint runs once; when it passes, the program saves
in the game, and the next checkpoint starts from that save. If the party is full, add
`--make-room MAP` (MAP: the map you saved on, e.g. `PalletTown`) to let the program deposit
members at the nearest Pokémon Center's PC first.

Each run prints the address of its watch page, where you can follow the game, the checkpoint's
steps and its log, and stop it.

## What happens

<!-- generated:checkpoints 01-celadon-setup..08-activate-and-verify -->
| Checkpoint | What its plan does |
|---|---|
| 01-celadon-setup | Celadon setup: Fly to Celadon, Coin Case, Retro Mail on Dept Store 4F |
| 01b-coins-and-abra | Buy 200 coins at the Game Corner, redeem Abra in the Prize Room |
| 02-trade-farfetchd | Catch Spearow on Route 16, collect Sitrus Berry on Route 6, trade for CH'DING in Vermilion |
| 03-trade-mr-mime | Trade Abra for MIMIEN on Route 2, buy Revives in Lavender Mart, heal at Lavender Center |
| 04-grind-farfetchd | Grinding, part 1: CH'DING Knock Off (skips when known), Escape Rope, Fly to Indigo Plateau and heal at its nurse |
| 05-grind-mr-mime | Grinding, part 2 (repeats): one round of MIMIEN's grind at Victory Road 2F, from the Indigo Plateau nurse and back to heal (repeats, at most 20 rounds) |
| 06-grind-return | Grinding, part 3: from the Indigo Plateau nurse, Fly back to Lavender Town for 07-glitch-prep |
| 07-glitch-prep | Prepare Leppa and Retro Mail for Lea & Jed on Route 16 |
| 08-activate-and-verify | Turn the Mail Glitch on against Lea & Jed on Route 16, read the glitched mail, duplicate one Antidote |

<!-- plans: 84aa0e7bf4a7 -->
<!-- /generated -->

In plain words, beyond the table:

1. **Celadon, in two parts.** The Coin Case is in the restaurant. The program buys two Retro Mail
   and saves outside the Dept. Store; then it buys 200 coins at the Game Corner and redeems an Abra
   with them.
2. **02-trade-farfetchd.** The Spearow comes from Route 16's grass, behind a Cut tree; the Sitrus
   Berry is hidden.
3. **03-trade-mr-mime.** Lavender's Mart also sells the Escape Rope; the program heals there.
4. **04-grind-farfetchd to 06-grind-return, grinding.** CH'DING usually knows Knock Off already.
   MIMIEN trains on Victory Road 2F, switching out for Blastoise in each battle, until level 33
   and Recycle (in its first move slot).
5. **05-grind-mr-mime** is one round: up to 7 battles from the Indigo Plateau nurse and back. It
   repeats until MIMIEN is ready.
6. **07-glitch-prep.** Buys medicine, picks up the hidden Leppa Berry on Route 8 and uses up
   Blastoise's Blizzard PP in wild battles. Then it flies to Celadon and walks up Route 16 to just
   outside the trainers' view.
7. **07-glitch-prep, the party.** CH'DING, Blastoise and MIMIEN go to slots 1 to 3. Blastoise gets
   the Leppa Berry and MIMIEN a Retro Mail with one word on it.
8. **08-activate-and-verify, the battle.** Against Lea & Jed, Blastoise eats its Leppa Berry and
   knocks out Rapidash, whose Fire Spin would keep CH'DING or Blastoise from switching out. Then
   MIMIEN switches in, CH'DING knocks off MIMIEN's mail, and MIMIEN uses Recycle to get the berry
   back.
9. **08-activate-and-verify, the check.** MIMIEN must show a held item. Without saving, the program
   reads the glitched mail and copies one Antidote
   ([Item duplication](mail_glitch.item_duplication.md)). It saves only once the copy has
   worked, so there is never a save right after the battle.

## How long it takes

On the Switch, about three hours from 01-celadon-setup to 08-activate-and-verify. Most of that is
05-grind-mr-mime: one round takes 10 to 14 minutes, and a MIMIEN fresh from the trade needs about a dozen rounds. The other checkpoints take
2 to 15 minutes each. On mGBA each checkpoint runs three times; `--speed S` runs the emulator S times
as fast.

## When it stops

A checkpoint that fails stops the series, and nothing is saved past the last checkpoint that
passed. The run's folder (in `GAMEPILOT_RUNS`) has the failure screenshot and the log, and the watch
page's list of past runs shows them.

To carry on, fix the cause if there is one (a member missing, not enough money), then rerun the same
command with `--from` set to the checkpoint that failed:

```sh
sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 05-grind-mr-mime --to 08-activate-and-verify
```

On the Switch the game is back at its last save, which is the failed checkpoint's start. On mGBA
the failed checkpoint's start state is still there. A stopped 05-grind-mr-mime loses at most the
round it was in: every finished round is saved at the Indigo Plateau nurse. A stopped
08-activate-and-verify starts again before the battle, one tile outside Lea's view.

Before a resumed run, the pre-flight checks what that checkpoint needs, including what the
checkpoint before it promised:

<!-- generated:preflight 01-celadon-setup..08-activate-and-verify -->
| Resume from | The pre-flight checks |
|---|---|
| 01-celadon-setup | a member knows fly (fly); the thunder badge (fly); money at least ¥100 (mart); at the start, anywhere outdoors where Fly works |
| 01b-coins-and-abra | party includes blastoise; money at least ¥4000 (buy_coins); at the start, CeladonCity |
| 02-trade-farfetchd | party includes blastoise, abra; a member knows cut (cut_tree); a member knows fly (fly); the cascade badge (cut_tree); the thunder badge (fly); poke-ball at least x10 (capture); at the start, CeladonCity |
| 03-trade-mr-mime | party includes blastoise, abra, farfetchd; abra in the party (ingame_trade); a member knows fly (fly); a member knows cut (cut_tree); the thunder badge (fly); the cascade badge (cut_tree); money at least ¥3550 (mart); at the start, VermilionCity |
| 04-grind-farfetchd | party includes blastoise, mr-mime, farfetchd; farfetchd in the party (grind); blastoise in the party (grind); a member knows fly (fly); the thunder badge (fly); escape-rope at least x1 (use_item); at the start, LavenderTown_PokemonCenter_1F |
| 05-grind-mr-mime | party includes blastoise, mr-mime, farfetchd; mr-mime in the party (grind); blastoise in the party (grind); at the start, IndigoPlateau_PokemonCenter_1F |
| 06-grind-return | party includes blastoise, mr-mime, farfetchd; a member knows fly (fly); the thunder badge (fly); at the start, IndigoPlateau_PokemonCenter_1F |
| 07-glitch-prep | party includes blastoise, mr-mime, farfetchd; blastoise in the party (party_swap); farfetchd in the party (party_swap); mr-mime in the party (party_swap); a member knows cut (cut_tree); a member knows fly (fly); the cascade badge (cut_tree); the thunder badge (fly); money at least ¥2300 (mart); retro-mail at least x1 (give_bag_item); at the start, LavenderTown |
| 08-activate-and-verify | party includes farfetchd in slot 1, blastoise in slot 2, mr-mime in slot 3; blastoise in the party (mail_glitch_double_battle); farfetchd in the party (mail_glitch_double_battle); mr-mime in the party (mail_glitch_double_battle); a member knows fly (fly); the thunder badge (fly); money at least ¥400 (mart); antidote at least x1 (give_bag_item); at the start, Route16 |
<!-- /generated -->

If the run failed during the soft reset itself, the game is left where it stopped: look at the
screen, back out of any menu, and rerun. Never answer YES to "There is already a saved file" by hand.

## Known limits

- FireRed only, English only.
- The pre-flight compares where you stand with a screenshot kept from an earlier run. The first time
  a save runs on the Switch there is none, so the place reads NOT READ and the pre-flight stops:
  check by eye that you stand where the plan starts and add `--no-preflight` for that first run.
- The Switch is shared: only one program may drive it at a time. The Switch script takes the
  console's lock and refuses to start while another program holds the controller or the capture
  card.
- The grind assumes MIMIEN reaches level 33 within 20 rounds; from a very low level it may need more
  (run 05-grind-mr-mime again from its last save).
- MIMIEN must stay in the party after the battle in 08-activate-and-verify. Depositing or trading
  it resets its mail, and duplication no longer works.

## How it works

The checkpoints are the plans in `src/games/pokemon/frlg/programs/glitch/mail_glitch/plans/`, run in order by the
checkpoint runner. The port's history and the grinding options are in `docs/roadmap.md` (Phase 4).

**The grind's rounds.** 05-grind-mr-mime repeats (its plan's `metadata.repeat`). Each round starts
and ends at the Indigo Plateau nurse and is saved there like any checkpoint, so a failure reloads
the last round's save and only that round runs again. The rounds end once MIMIEN is at least Lv 33
and knows Recycle, read after each round, at most 20 rounds.

**For a test.** `--max-rounds N` caps the rounds and `--grind-battles N` each round's battles.

**What the save needs.** Free party slots, field moves, money and items come from the plans, not
from the registry: `gamepilot programs` prints the program's needs, and
`gamepilot run frlg.mail_glitch --preflight --from ID` checks a save against them.
