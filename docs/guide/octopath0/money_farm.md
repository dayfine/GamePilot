# Money Farm

Fights battles in one spot of *Octopath Traveler 0* for money, resting when the party is weak, until
it has fought enough battles or earned enough.

**It cannot run yet.** This is the program's skeleton: its loop is written and tested, but nothing
reads or plays the game, so `gamepilot run` refuses it and presses nothing.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Nothing to prepare yet. The farming spot, the party it needs and the level it is safe at are not
  chosen.
- The farm never saves. Save the game yourself before and after.

## Options

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `rounds` | 1 to 9999 | default `50` | The most battles to fight before stopping. |
| `money` | 1 to 9999999 | optional | Stop once this much money has been earned in the run. |
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
cd src && opam exec -- dune exec -- gamepilot run octopath0.money_farm
```
<!-- /generated -->

## What happens

1. Reads the money held.
2. Before each battle, rests if the party needs it.
3. Walks until a battle starts, fights it, and reads the money again.
4. Stops after `rounds` battles, or once `money` is earned.

## When it stops

- The party falls, no battle is found, or the money cannot be read: it stops there and reports the
  battles fought, won and the money earned so far.

## How it works

`Octopath0_money_farm.Money_farm` decides; everything it reads and does is its `game_steps`
(`read_money`, `needs_rest`, `rest`, `find_battle`, `fight`). Still to write, in this order:

1. The farming spot and how to fight there, chosen on the console.
2. Readers for the money, the party's health and the battle's screens.
3. The live `game_steps`, over those readers.
4. The game's checkpoint rules and a plan, so it runs through the checkpoint runner
   ([Engine boundary](../../design/Engine-Boundary.md), section 3d).
