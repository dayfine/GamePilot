# Money Farm

Takes money from one rich enemy of *Octopath Traveler 0* and escapes, again and again, resting when
the party is weak, until it has fought enough battles or earned enough.

**It cannot run yet.** This is the program's skeleton: its loop is written and tested, but nothing
reads or plays the game, so `gamepilot run` refuses it and presses nothing.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- The ship beside the island whose cave holds the crowned octopus (獰猛的國王章魚人).
- A party with 芬恩 (收錢) in front, 畢烏斯 (BP傳遞), and a thief behind the third row, who makes the
  escape.
- The game saves by itself when the party is back on the ship.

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
3. Walks to the octopus, takes its money, escapes and walks back, then reads the money again.
   The battle is given up and the game reset when 芬恩 falls before moving, when taking the money
   fails, or when more than three members have fallen.
4. Stops after `rounds` battles, or once `money` is earned.

## When it stops

- The octopus is not reached, a reset fails, or the money cannot be read: it stops there and reports
  the battles fought, those that paid and the money earned so far.

## How it works

`Octopath0_money_farm.Money_farm` decides; everything it reads and does is its `game_steps`
(`read_money`, `needs_rest`, `rest`, `find_battle`, `fight`, `reset`). Still to write, in this order:

1. Readers for the money, the party's health and the battle's screens.
2. The live `game_steps`, over those readers.
3. The game's checkpoint rules and a plan, so it runs through the checkpoint runner
   ([Engine boundary](../../design/Engine-Boundary.md), section 3d).
