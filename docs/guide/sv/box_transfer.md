# Box Transfer

Moves the team between the party and the transfer zone on the in-game box screen of Pokémon
Scarlet or Violet: box 31's top row, the slots Pokémon HOME takes from or drops into. Deposit
puts the five party members after the lead into the zone; withdraw brings them back onto the end
of the party. The same plans serve both games at any point in the story, which is why they are
their own program and not AutoStory checkpoints.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- The box screen is open (X, then Boxes), in any box, the cursor anywhere.
- For 01-box-deposit the party is full and box 31's top row is empty. For 02-box-withdraw the
  party is the lead alone and the top row holds the five; 03-box-withdraw-one needs room for one.
- The Switch's capture is the whole 1920x1080 picture (the daemon's `--viewport native`).

<!-- needs: SV's plans state no needs -->

## Running it

Run one checkpoint at a time (`--from` and `--to` the same id) with `--no-save-after-pass`, then
leave the box screen and save by hand. Edit a plan's `count`, `box` or `row` for another zone.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | scarlet \| violet | optional | Scarlet or Violet: the game on the console, checked on each checkpoint's first attempt (scarlet when not given) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run sv.box_transfer --from 01-box-deposit --to 03-box-withdraw-one --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-box-deposit | Box deposit: the team through the transfer zone (box 31, row 0) |
| 02-box-withdraw | Box withdraw: the team through the transfer zone (box 31, row 0) |
| 03-box-withdraw-one | Box withdraw one: the transfer zone's first slot back into the party (box 31, row 0) |

<!-- plans: 6e5d73749669 -->
<!-- /generated -->

## When it stops

A move stops with its reason: the zone does not read empty before a deposit or filled before a
withdraw, the party is too small or too full for the count, the box number or a party card is
not read, the cursor already carries a Pokémon, or a pick or drop does not take. Nothing is
saved, so close the box screen, check the party and the zone by hand, and start again; after a
deposit that stopped after its first move, 03-box-withdraw-one takes that one back.

<!-- preflight: SV's plans state no pre-flight -->

## Known limits

It reads whether each zone slot holds a Pokémon, not which one, so it does not check which
Pokémon moved.
