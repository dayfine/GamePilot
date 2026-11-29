# Battle Catch

Catches an active wild encounter in Pokémon Brilliant Diamond and Shining Pearl using Sleep or
Paralysis, optional tank heavy-chipping down to 20–30% HP, False Swipe down to 1 HP, and Poké
Ball throws, without ever selecting Run.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Park the Switch on the wild battle action menu (for example right after `bdsp.static_rng` stops
  on a shiny legendary).
- Ensure your party slots and move slots match the `--options` flags (by default: Slot 1 lead with
  Move 3 Sleep Powder and Move 2 False Swipe, Slot 6 defensive wall, Luxury Balls in the Bag).
- Paralysis is easier to keep than Sleep: it never wears off, so the status move is used once
  unless it misses. Give the paralysing move's slots as `status_slot` and `status_move` (for
  example Stun Spore or Thunder Wave); the catcher tells the two apart by the foe's pill, so no
  other option changes (these two were `sleep_slot` and `sleep_move` before). Mind that Thunder
  Wave does not affect Ground types such as Groudon.
- The yellow Paralysis pill has not yet been seen by the catcher on a console: its colour is
  drawn from the badge art. On the first paralysis run, watch that the catcher stops using the
  status move once the pill shows, and save a frame of the paralysed foe for the reader's tests.

## Options

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | groudon \| kyogre \| latios \| latias \| mewtwo \| generic | default `groudon` | Target encounter label for logs and policy defaults. |
| `ball` | luxury \| ultra \| timer \| dusk \| premier \| master | default `luxury` | Poké Ball type to throw. |
| `lead_slot` | 1 to 6 | default `1` | 1-based party slot sent out at battle start. |
| `status_slot` | 0 to 6 | default `1` | 1-based party slot of the Sleep or Paralysis move's user (0 disables status). |
| `status_move` | 1 to 4 | default `3` | 1-based move slot of the status move (e.g. Sleep Powder, Stun Spore). |
| `false_swipe_slot` | 0 to 6 | default `1` | 1-based party slot of False Swipe user (0 disables). |
| `false_swipe_move` | 1 to 4 | default `2` | 1-based move slot of False Swipe. |
| `setup_slot` | 0 to 6 | default `0` | Optional 1-based party slot for stat-boosting setup (0 disables). |
| `setup_move` | 1 to 4 | default `4` | 1-based move slot of the setup move (e.g. Swords Dance). |
| `setup_uses` | 1 to 6 | default `2` | Number of setup turns to execute once the foe is first statused. |
| `chipper_slot` | 0 to 6 | default `0` | Optional 1-based party slot of tank/bruiser heavy-chipper (0 disables). |
| `chipper_move` | 1 to 4 | default `1` | 1-based move slot of the heavy-chipper's safe neutral attack. |
| `chipper_floor_pct` | 15 to 80 | default `30` | Stop heavy-chipping once foe HP is at or below this percent. |
| `wall_slot` | 0 to 6 | default `6` | Optional 1-based party slot of defensive wall (0 disables). |
| `wall_heal_move` | 0 to 4 | default `0` | Optional 1-based move slot of wall recovery move (0 uses Bag heal). |
| `max_balls` | 1 to 99 | default `60` | Pause after throwing this many balls. |
| `max_turns` | 10 to 200 | default `80` | Pause after this many turns to guard against Struggle. |
| `ball_pocket_steps` | -5 to 5 | default `0` | Horizontal pocket steps from initial battle Bag pocket to Poké Balls. |
| `ball_row` | -20 to 20 | default `-1` | Horizontal steps in the X-button Poké Ball carousel (-1 = Left once for last ball / Luxury Ball). |
| `fallback_ball` | none \| dusk \| timer \| ultra \| luxury \| premier \| master | default `none` | Optional higher-rate Poké Ball switched to at fallback_turn (e.g. dusk or timer) to prevent Struggle KOs. |
| `fallback_turn` | 1 to 200 | default `25` | Turn number at which to switch from ball to fallback_ball. |
| `fallback_ball_steps` | -20 to 20 | default `-6` | Horizontal steps in the X-button Poké Ball carousel from ball to fallback_ball. |
| `heal_pocket_steps` | -5 to 5 | default `0` | Horizontal pocket steps from initial battle Bag pocket to Medicine. |
| `heal_row` | 0 to 20 | default `0` | 0-based row of the healing item in the Medicine pocket. |
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run bdsp.battle_catch --from 01-battle-catch --to 01-battle-catch --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

Example catching Shiny Groudon with Venusaur (slot 1), Garchomp heavy-chipper (slot 5, move 1
down to 30%), Aerodactyl wall (slot 6), and Luxury Balls:

```sh
cd src && opam exec -- dune exec -- gamepilot run bdsp.battle_catch \
  --from 01-battle-catch --to 01-battle-catch --mode testing --watch \
  --backend switch --serial /dev/cu.usbmodem... --capture 0 \
  --options target=groudon --options ball=luxury \
  --options chipper_slot=5 --options chipper_move=1 --options chipper_floor_pct=30 \
  --options wall_slot=6
```

Example with paralysis from a separate lead: Electrode (slot 1) uses Thunder Wave (move 2), then
the catcher switches to Venusaur (slot 2) for setup (move 4), a heal (move 1) when it is hurt,
and False Swipe (move 2), then throws. Electrode comes back only if the foe's PAR pill goes away, and its
Discharge (move 1) is never chosen. Thunder Wave cannot paralyse a Ground type such as Groudon:

```sh
cd src && opam exec -- dune exec -- gamepilot run bdsp.battle_catch \
  --from 01-battle-catch --to 01-battle-catch --mode testing --watch \
  --backend switch --serial /dev/cu.usbmodem... --capture 0 \
  --options target=latios --options ball=luxury --options lead_slot=1 \
  --options status_slot=1 --options status_move=2 \
  --options false_swipe_slot=2 --options false_swipe_move=2 \
  --options setup_slot=2 --options setup_move=4 \
  --options wall_slot=2 --options wall_heal_move=1
```

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-battle-catch | Catch the active BDSP wild encounter |

<!-- plans: 6ef8376e118a -->
<!-- /generated -->

1. **Status first:** Uses the configured `status_slot` / `status_move` whenever the foe shows no
   status pill (neither Sleep's blue nor Paralysis's yellow).
2. **Optional heavy chip (down to `chipper_floor_pct`):** Switches to `chipper_slot` and uses
   `chipper_move` while foe HP is above `chipper_floor_pct` (default 30%), stopping well above KO
   range.
3. **False Swipe to 1 HP:** Switches back to `false_swipe_slot` and uses `false_swipe_move` until
   foe HP is in red (≤ 15%).
4. **Ball loop:** Switches to `wall_slot` (when configured) and throws `ball` until caught,
   re-applying the status if the foe wakes up or its paralysis is gone (a miss, Limber, Rest) and
   re-chipping if it heals (e.g. Rest / Aqua Ring). A foe asleep from its own Rest counts as
   statused.
   When using medicine, the catcher waits for the recipient prompt before confirming.

The catcher reads the highlighted battle command before opening Fight, Pokémon, or Bag.
If it cannot verify the intended row, it pauses without confirming a command.
Inside those menus it still counts presses: the move row, the party row, the Bag
pocket and `heal_row`, and the ball carousel are not read back, so a wrong
`heal_row` uses whichever item sits there.

## When it stops

- **Caught:** Battle fades to black after a ball throw and returns to the overworld.
- **Paused:** Stops safely on turn limit, ball limit, unexpected dialog, or timeout — never clicks
  Run.

## How it works

Wires `Bdsp_battle_catch.Battle_catch_options`, `Bdsp_actions.Battle_catch_steps`, and
`Pokemon_catch.Catch_runner` over `Bdsp_readers.Battle_hud`.
