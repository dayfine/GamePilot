# Pokédex Rewards and Exp. Candies

Claims every Pokédex book's rewards in Pokémon Scarlet or Violet, then uses every Exp. Candy in
the Bag on one party member, letting any evolution run, and saves.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- The player is on the overworld, on foot, with nothing open. The game's language does not
  matter: the screens are read by their colours and the counts by their digits' shapes.
- Skip Move Learning is on in the Options. A move-learning question stops the run instead of
  being answered.
- The Other Items pocket is sorted by type, so the Exp. Candies are at the top. The program uses
  candies only while the top row is one, so nothing below them is used.
- The party member to level is in the party slot given as `slot` (slot 1 if you leave it out).
- The Switch's capture is the whole 1920x1080 picture (the daemon's `--viewport native`).

<!-- needs: SV's plans state no needs -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | scarlet \| violet | optional | Scarlet or Violet: the game on the console (scarlet when not given) |
| `slot` | 1 to 6 | default `1` | the party slot the Exp. Candies are used on (1 when not given) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run sv.dex_rewards --from 01-dex-rewards --to 01-dex-rewards --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

Add `--no-save-after-pass` for a test pass that should not save.

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-dex-rewards | Every Pokédex book's rewards claimed and every Exp. Candy used |

<!-- plans: cdafc71acda7 -->
<!-- /generated -->

1. Minus opens the Pokédex, and its caught and battled counts and the number of books on its
   shelf are logged. The shelf may hold two books (Paldea and Kitakami) or three (Blueberry too);
   a save with only the Paldea book is not read yet. A opens the first book.
   In each book that shows the red dot on the trophy, X opens the rewards panel.

   Each reward's message gets one A, pressed only after the message has finished printing, so
   Slow text speed is fine. Each message's frame is kept in the run folder.

   B goes back to the book and R moves to the next one. The program stops when R comes back to
   the first book (recognised by its counts and title), then B goes back to the overworld.
2. X opens the main menu. The program reads where the cursor is, moves it to the Bag and opens
   it, then moves one pocket at a time to Other Items. While the top row is an Exp. Candy, the
   program picks Use and the party member, and Down sets the quantity to the most that member can
   take. Each message after that gets one A. An evolution runs to the end: B is never pressed
   during one. B then backs out to the overworld.
3. The game saves through the main menu, unless the run was started with `--no-save-after-pass`.

## When it stops

<!-- preflight: SV's plans state no pre-flight -->

- `dex_rewards_failed`: a screen the program was waiting for did not come. This happens if Minus
  opens no Pokédex (or a Pokédex whose home shows only one book), X opens no rewards panel, the red dot stays with no message, an unknown screen
  stays for 12 s, or 12 books go by without the first coming back.
- `exp_candies_failed`: the main menu, the Bag, the submenu, the party column or the quantity box
  did not come, a move-learning question appeared, or candies were still on top after 10 uses.
  A screen the program does not recognise never gets an A press. The program waits for it, then
  stops.
- The run folder keeps the log, the kept reward frames, and `failure.png`.

## Known limits

- Runs one attempt with no retry; a run that stopped is started again from the overworld.
- These were not seen in the captures: a highlighted Bag row other than the top one, party slots
  2 to 6 (their cursor is placed 134 px apart, like the party members), a stack of one candy
  (the quantity box may not show), the Exp. Candy XS, L and XL icons, and the main menu's cursor on
  any row but the party card.

## How it works

No fork counterpart: the fork has no Pokédex rewards or Exp. Candy program. The code is in
`src/games/pokemon/sv/programs/dex_rewards/` (`Claim_dex_rewards`, `Use_exp_candies`; their
readers `Pokedex_screen`, `Digit_shapes`, `Menu_rows` and `Bag_screen` are in
`src/games/pokemon/sv/readers/`).

What follows a candy (messages, evolution) is the shared
`Level_up` state machine of `src/pokemon/battle/`, answered by `Candy_level_up_steps` with
`Level_up_policy` set to let evolutions run.

The end save is AutoStory's
(`Sv_actions.Live_tutorial_save`), made by the runner when the checkpoint passes.

FRLG's Rare
Candy modules are not reused: they level to a target level with a summary check after each candy,
while SV uses a whole stack at once through the quantity box with no level target.
