# Team Training

Turns one Rare Candy into up to 100 (default 99: 1 held + 98 duplicated) with the Mail Glitch's
item duplication, for levelling the team.

From anywhere outdoors, it flies to Vermilion, picks up Route 6's hidden Rare Candy under a Super
Repel, flies back to the Celadon Dept. Store 1F, duplicates it (`--options candies=N`, default 98)
and steps out of the west door. Using the candies is a later checkpoint.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- The glitch active: the end of [Mail Glitch](mail_glitch.md).
- The glitched-mail holder (e.g. MIMIEN) in slot 1, with mail on slots 2 to 6.
- At least `candies + 1` Retro Mail in the bag (99 for the default 98): run
  [Supplies](supplies.md) first.

<!-- generated:needs -->
- a member knows fly (fly)
- the thunder badge (fly)
- retro-mail at least x99 (duplicate_item)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `candies` | 1 to 99 | default `98` | how many Rare Candies to duplicate into the bag |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`).

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.team_training --from 01-rare-candy-farm --to 01-rare-candy-farm --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.team_training --from 01-rare-candy-farm --to 01-rare-candy-farm --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.team_training --from 01-rare-candy-farm --to 01-rare-candy-farm
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-rare-candy-farm | Rare Candy farm: pick up Route 6's hidden Rare Candy, duplicate it to 99 |

<!-- plans: e087db8cae01 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-rare-candy-farm | a member knows fly (fly); the thunder badge (fly); retro-mail at least x99 (duplicate_item); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## Known limits

- It makes the candies but does not use them yet.
- Pre-flight checks the default 99 Retro Mail even when `--options candies=N` asks for fewer.

## How it works

It turns the Mail Glitch's item duplication into levels (roadmap A1, issue #10). It needs a save
where `frlg.mail_glitch` has run to 08-activate-and-verify: the glitched-mail holder (e.g. MIMIEN)
in slot 1, mail on slots 2 to 6. It picks up Route 6's hidden Rare Candy under a Super Repel, gives it to slot 1 and runs `--options candies=N` rounds (default 98) of `duplicate_item`
([Item duplication](mail_glitch.item_duplication.md)): 99 candies by default.

**Next.** The levelling checkpoints, once the `candy_level` action lands: Blastoise to Lv 100 as the
lead, then the Dex Collection's catchers (Parasect with Spore, Haunter with Mean Look and Hypnosis).
