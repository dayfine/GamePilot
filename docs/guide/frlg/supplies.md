# Supplies

Stocks the items other programs use up, so they can check a count instead of shopping themselves.

It buys what the Mail Glitch programs spend (¥7,500 by default) and battle medicine for
legendary catches (¥152,000 by default). Each count can be changed on demand with `--options`
(pass `0` to skip that purchase):

- Retro Mail (default 100, ¥50 each) from the Celadon Dept. Store 4F: the Mail Glitch's item
  duplication spends one per copy.
- Super Repels (default 5, ¥500 each) from the Lavender Mart.
- Full Restores (¥3,000), Max Potions (¥2,500), Revives (¥1,500) and Full Heals (¥600), default 20
  each, from the Mart counter in the Indigo Plateau Pokémon Center, the only Kanto Mart that sells
  all four.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

Save anywhere outdoors in Kanto, where Fly works. The mail and repels end outside the Celadon Dept.
Store's west door, where Team Training can start; the medicine can be bought alone, from anywhere
outdoors, and ends outside the Indigo Plateau Pokémon Center.

<!-- generated:needs -->
- a member knows fly (fly)
- the thunder badge (fly)
- money at least ¥159500 (all the purchases)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `retro-mail` | 0 to 999 | default `100` | how many Retro Mail to buy at Celadon Dept. Store 4F (0 to skip) |
| `super-repel` | 0 to 99 | default `5` | how many Super Repels to buy at Lavender Mart (0 to skip) |
| `full-restore` | 0 to 999 | default `20` | how many Full Restores to buy at Indigo Plateau's Mart (0 to skip) |
| `max-potion` | 0 to 999 | default `20` | how many Max Potions to buy at Indigo Plateau's Mart (0 to skip) |
| `revive` | 0 to 999 | default `20` | how many Revives to buy at Indigo Plateau's Mart (0 to skip) |
| `full-heal` | 0 to 999 | default `20` | how many Full Heals to buy at Indigo Plateau's Mart (0 to skip) |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; each Fly checks its menu lists FLY, and fails at once without the option |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`).

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.supplies --from 01-mail-and-repels --to 02-battle-medicine --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.supplies --from 01-mail-and-repels --to 02-battle-medicine --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.supplies --from 01-mail-and-repels --to 02-battle-medicine
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-mail-and-repels | Stock 100 Retro Mail (Celadon 4F) and 5 Super Repels (Lavender) |
| 02-battle-medicine | Stock 20 each of Full Restore, Max Potion, Revive and Full Heal (Indigo Plateau) |

<!-- plans: 99b82cdda46b -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-mail-and-repels | a member knows fly (fly); the thunder badge (fly); money at least ¥7500 (mart, mart); at the start, anywhere outdoors where Fly works |
| 02-battle-medicine | a member knows fly (fly); the thunder badge (fly); money at least ¥152000 (mart); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## Known limits

- The money comes from your own pocket. Pre-flight checks each checkpoint's cost with the counts
  given (¥7,500 and ¥152,000 at the defaults; the list above sums both).
- The medicine run flies to Indigo Plateau, so the save must have visited it (Fly lists it only then).

## How it works

The mail and repels: Fly to Lavender, 5 Super Repels at the Mart, Fly to Celadon, 100 Retro Mail
at the Dept. Store 4F, and out of its west door. The medicine: Fly to Indigo Plateau, into the
Pokémon Center to the clerk at the left counter, 20 each of the four medicines, and back outdoors.

Each option is keyed by its item's slug, which is how the `mart` action (and the pre-flight's money
check) matches it to a line of the plan (`Mart_plan.apply_options`); counts over 99 are split into
lines the quantity box takes. Other programs then only check their stock in
the pre-flight and never shop on the way.

**Next.** Duplicate Nuggets and sell them (it needs a sell action), so the stock pays for itself.
