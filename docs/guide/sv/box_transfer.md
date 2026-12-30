# Box Transfer

Moves the team between the party and the transfer zone on the in-game box screen of Pokémon
Scarlet or Violet: box 31's top row, the slots Pokémon HOME takes from or drops into. Deposit
puts the five party members after the lead into the zone; withdraw brings them back onto the end
of the party. The same plans serve both games at any point in the story, which is why they are
their own program and not AutoStory checkpoints.

04-team-into-box and 05-team-onto-party are the two game sides of moving the travelling team of six
to the other game through Pokémon HOME ("Moving the team to the other game" below). They start in
the overworld, open and close the box screen themselves, and save.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- The box screen is open (X, then Boxes), in any box, the cursor anywhere.
- For 01-box-deposit the party is full and box 31's top row is empty. For 02-box-withdraw the
  party is the lead alone and the top row holds the five; 03-box-withdraw-one needs room for one.
- For 04-team-into-box and 05-team-onto-party the game is in the overworld, nothing open, and the
  boxes are as "Moving the team to the other game" says.
- The Switch's capture is the whole 1920x1080 picture (the daemon's `--viewport native`).

<!-- needs: SV's plans state no needs -->

## Running it

Run one checkpoint at a time (`--from` and `--to` the same id) with `--no-save-after-pass`. After
01 to 03, leave the box screen and save by hand; 04 and 05 save themselves. Edit a plan's `count`,
`box` or `row` for another zone.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | scarlet \| violet | optional | Scarlet or Violet: the game on the console, checked on each checkpoint's first attempt (scarlet when not given) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run sv.box_transfer --from 01-box-deposit --to 05-team-onto-party --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## Moving the team to the other game

The six travellers play in one game at a time. Each game keeps its own three Pokémon in box 31
meanwhile: its lead in the second row's first slot, the other two in the top row's first two
slots. The travellers pass through box 32 (their lead in the top row's first slot, the five in the
second row) and one empty Pokémon HOME box, 91 unless you say another (`--home-box`).

One command runs the whole move and stops at the first step that fails, from the repo's root:

```sh
GAMEPILOT_SERIAL=PORT GAMEPILOT_CAPTURE=DEVICE GAMEPILOT_CONSOLE=ID \
    sh dev/sv_team_move/move_team_between_games.sh violet scarlet
```

The first game named gives the team and must be running, in the overworld, the six its party; the
second takes it. `--dry-run` prints the five commands and the log lines each must show, and runs
nothing. The steps:

1. `sv.box_transfer` 04-team-into-box in the giving game: the five after the lead into box 32, the
   game's own lead out and made the lead, the travelling lead into box 32, the own two out, saved.
2. [`pokemon_home.dex-sync-sv`](/docs/guide/pokemon_home/dex-sync-sv.md) with the giving game and
   `home_boxes=91`: box 32 into the HOME box.
3. The same with the taking game and `keep_in_game=true`: the HOME box into its box 32.
4. `gamepilot ctl reload-game 3`: the taking game started from the Switch's HOME menu and its save
   entered. The tile is a position (`--to-tile`, the third when not given: Pokémon HOME is first
   after step 3 and the giving game second); step 5 reads the running game's title before its first
   press and stops when it is not the taking game's.
5. `sv.box_transfer` 05-team-onto-party in the taking game: step 1 backwards, saved.

After a stop, look at the console and the step's log, fix what it names, and run the same command
with `--from-step N`.

What stops it before Pokémon are mixed up: a deposit whose slots in box 32 or box 31 do not read
empty, a HOME box that holds Pokémon while the giving game's box 32 does too, a taking game whose
box 32 is not empty, and a step whose log lacks its success lines or its nine box moves. What it
does not check: which Pokémon moved. Nothing here reads a name or a level in the game, so look at
the party once at the end.

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-box-deposit | Box deposit: the team through the transfer zone (box 31, row 0) |
| 02-box-withdraw | Box withdraw: the team through the transfer zone (box 31, row 0) |
| 03-box-withdraw-one | Box withdraw one: the transfer zone's first slot back into the party (box 31, row 0) |
| 04-team-into-box | Team into box 32: the six travellers off the party, the game's own three on, saved |
| 05-team-onto-party | Team onto the party: the game's own three into box 31, the six travellers from box 32 on, saved |

<!-- plans: 95f56b3a6826 -->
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
