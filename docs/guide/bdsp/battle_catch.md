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
- A status move that leaves the foe without a status twice in a row is given up (`status_tries`,
  default 2): a miss is luck, but two usually mean the foe cannot be affected. The catcher then
  uses a fallback status user if you give one (`fallback_status_slot` / `fallback_status_move`,
  0 = none), and otherwise goes on without a status: False Swipe chips the foe awake and balls
  follow, instead of burning turns and PP.
- A status move that hits counts its misses from zero again. With an inaccurate move (Sleep
  Powder hits three times in four), raise `status_tries` if you would rather retry than go on.
- Latias (and anything else with Reflect Type) copies the type of our active Pokémon. Once it is
  Electric, Thunder Wave no longer affects it; once it is Grass, Sleep Powder and Stun Spore fail.
  Lead with a Thunder Wave user faster than Latias, so paralysis lands before Reflect Type, and
  give a fallback status user of another type (for example Venusaur's Sleep Powder) for when it
  does not.
- Party slots in the options are save order, but the in-battle Pokémon list is in battle order:
  each switch swaps the incoming Pokémon with the one on top. The catcher follows its own
  switches, but not ones made by hand or by an earlier run in the same battle.
- Starting it again mid-battle after a switch, open the Pokémon list, read it top to bottom and
  give that order as `battle_rows` (for example `battle_rows=6,1,3,4,5,2` when Swampert, save
  slot 6, is out and Venusaur, slot 2, is last), plus `fainted_slots` for any party member
  already down.
- Without `battle_rows` the catcher assumes the list as a battle starts, and a switch can bring
  in the wrong Pokémon (console A, 2026-11-29: Electrode came in for Venusaur and its Discharge
  knocked out a shiny Latios at 1 HP).
- To heal with items, give how many Full Restores and Max Potions the Bag holds
  (`full_restores`, `max_potions`) and their rows in the Medicine pocket (`full_restore_row`,
  `max_potion_row`, counted from 0 at the top; defaults 5 and 4 fit Potion, Fresh Water, Super
  Potion, Hyper Potion, Max Potion, Full Restore). The catcher counts them down and knows a
  used-up item leaves the list.
- The rows only say which way to look first: the Bag remembers its cursor between heals, so the
  catcher finds each medicine by its icon on the list and checks the highlighted row before each
  A. A medicine it cannot find, or a cursor that is not on it, pauses the catch with nothing used.
- `ball` is the ball thrown, and only that one: the catcher reads the X-button ball carousel
  by the ball's icon (whatever the game's language) and presses A only when it shows `ball`.
- `ball_row` (and `fallback_ball_steps` for `fallback_ball`) is only the first guess of how many
  presses away it is, Left when negative; from there the catcher steps the same way one ball at
  a time, reading each. A ball not found within a lap pauses the catch with nothing thrown.
- Icons are known for the Poké, Premier, Great, Dusk, Quick, Dive, Nest, Net, Ultra and Luxury
  Balls (console A's Bag, 2026-11-30). There is none yet for the Master Ball or the Timer Ball:
  `ball=master` or `ball=timer` pauses before opening the carousel, and a Master Ball in the
  Bag is never taken for another ball. Save a 1920x1080 frame of the carousel on a missing ball
  for its icon.
- The yellow Paralysis pill has not yet been seen by the catcher on a console: its colour is
  drawn from the badge art. On the first paralysis run, watch that the catcher stops using the
  status move once the pill shows, and save a frame of the paralysed foe for the reader's tests.

## Options

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `target` | groudon \| kyogre \| latios \| latias \| mewtwo \| generic | default `groudon` | Target encounter label for logs and policy defaults. |
| `ball` | luxury \| ultra \| timer \| dusk \| premier \| master \| great \| poke \| quick \| dive \| nest \| net | default `luxury` | Poké Ball to throw: thrown only once the ball carousel shows it (no icon yet for timer and master, which pause with nothing thrown). |
| `lead_slot` | 1 to 6 | default `1` | 1-based party slot sent out at battle start. |
| `battle_rows` | text | optional | For a catcher started mid-battle after switches: the party slots the in-battle Pokemon list shows, top to bottom, e.g. 6,1,3,4,5,2 (the first is on the field; overrides lead_slot). |
| `fainted_slots` | text | optional | For a catcher started mid-battle: party slots already fainted, e.g. 2 or 2,5. |
| `status_slot` | 0 to 6 | default `1` | 1-based party slot of the Sleep or Paralysis move's user (0 disables status). |
| `status_move` | 1 to 4 | default `3` | 1-based move slot of the status move (e.g. Sleep Powder, Stun Spore). |
| `fallback_status_slot` | 0 to 6 | default `0` | Optional 1-based party slot of a fallback status move's user, tried once the first status move is given up (0 disables). |
| `fallback_status_move` | 1 to 4 | default `3` | 1-based move slot of the fallback status move. |
| `status_tries` | 1 to 15 | default `2` | Status turns in a row that may leave the foe without a status before that status move is given up (for the second one, or none). |
| `false_swipe_slot` | 0 to 6 | default `1` | 1-based party slot of False Swipe user (0 disables). |
| `false_swipe_move` | 1 to 4 | default `2` | 1-based move slot of False Swipe. |
| `setup_slot` | 0 to 6 | default `0` | Optional 1-based party slot for stat-boosting setup (0 disables). |
| `setup_move` | 1 to 4 | default `4` | 1-based move slot of the setup move (e.g. Swords Dance). |
| `setup_uses` | 1 to 6 | default `2` | Number of setup turns to execute once the foe is first statused. |
| `chipper_slot` | 0 to 6 | default `0` | Optional 1-based party slot of tank/bruiser heavy-chipper (0 disables). |
| `chipper_move` | 1 to 4 | default `1` | 1-based move slot of the heavy-chipper's safe neutral attack. |
| `chipper_floor_pct` | 15 to 80 | default `30` | Stop heavy-chipping once foe HP is at or below this percent. |
| `wall_slot` | 0 to 6 | default `6` | Optional 1-based party slot of defensive wall (0 disables). |
| `wall_heal_move` | 0 to 4 | default `0` | Optional 1-based move slot of wall recovery move (0 uses Bag heal); not used while a Full Restore or Max Potion is left. |
| `heal_reserve` | 0 to 6 | default `2` | Once the foe is statused and at its HP target, heal (medicine, the wall's heal move or a switch to the wall) only when this many party Pokemon or fewer can still fight; until then a faint just sends in the next one (0: never heal once balls are due). |
| `max_balls` | 1 to 99 | default `60` | Pause after throwing this many balls. |
| `max_turns` | 10 to 200 | default `80` | Pause after this many turns to guard against Struggle. |
| `ball_pocket_steps` | -5 to 5 | default `0` | Horizontal pocket steps from initial battle Bag pocket to Poké Balls. |
| `ball_row` | -20 to 20 | default `-1` | First guess of the steps in the X-button Poké Ball carousel to ball, negative Left (-1 = Left once, from the Poké Ball to the last ball); the carousel is then read until it shows ball. |
| `fallback_ball` | none \| luxury \| ultra \| timer \| dusk \| premier \| master \| great \| poke \| quick \| dive \| nest \| net | default `none` | Optional higher-rate Poké Ball switched to at fallback_turn (e.g. dusk or timer) to prevent Struggle KOs. |
| `fallback_turn` | 1 to 200 | default `25` | Turn number at which to switch from ball to fallback_ball. |
| `fallback_ball_steps` | -20 to 20 | default `-6` | First guess of the steps in the X-button Poké Ball carousel from ball to fallback_ball, read as for ball_row. |
| `heal_pocket_steps` | -5 to 5 | default `0` | Horizontal pocket steps from initial battle Bag pocket to Medicine. |
| `heal_row` | 0 to 20 | default `0` | 0-based row of the healing item in the Medicine pocket. |
| `full_restores` | 0 to 99 | default `0` | Full Restores in the Bag: at half HP or less, the active Pokemon takes one before a Max Potion (0: none). |
| `full_restore_row` | 0 to 20 | default `5` | 0-based row of Full Restore in the Medicine pocket. |
| `max_potions` | 0 to 99 | default `0` | Max Potions in the Bag, used at half HP or less once the Full Restores are gone (0: none). |
| `max_potion_row` | 0 to 20 | default `4` | 0-based row of Max Potion in the Medicine pocket. |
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

Example against Latias, with Venusaur's Sleep Powder (slot 2, move 3) as the fallback status move
for when Reflect Type has made Latias Electric:

```sh
cd src && opam exec -- dune exec -- gamepilot run bdsp.battle_catch \
  --from 01-battle-catch --to 01-battle-catch --mode testing --watch \
  --backend switch --serial /dev/cu.usbmodem... --capture 0 \
  --options target=latias --options ball=luxury --options lead_slot=1 \
  --options status_slot=1 --options status_move=2 \
  --options fallback_status_slot=2 --options fallback_status_move=3 \
  --options false_swipe_slot=2 --options false_swipe_move=2 \
  --options wall_slot=2 --options wall_heal_move=1
```

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-battle-catch | Catch the active BDSP wild encounter |

<!-- plans: 30e2122fbd31 -->
<!-- /generated -->

Each turn the catcher reads two facts about the foe, apart from each other: its HP (high, above
the target, or low; an unread bar counts as low) and its status (none, or statused). Neither
sets an order: Thunder Wave at full HP before False Swipe is as allowed as the other way round.

- **High HP, no status:** status, False Swipe and the heavy chipper, setup, heals, switches, balls.
- **High HP, statused:** the same without status moves, which would waste a turn.
- **Low HP, no status:** status moves, heals, switches, balls; nothing that deals damage.
- **Low HP, statused:** balls, heals and switches only, whoever is out.

A move no option names (Electrode's Discharge) is never used.

1. **Status first:** Uses the configured `status_slot` / `status_move` whenever the foe shows no
   status pill (neither Sleep's blue nor Paralysis's yellow), and `fallback_status_slot` /
   `fallback_status_move` once the first is given up after `status_tries` turns without a status.
2. **Optional heavy chip (down to `chipper_floor_pct`):** Switches to `chipper_slot` and uses
   `chipper_move` while foe HP is above `chipper_floor_pct` (default 30%), stopping well above KO
   range.
3. **False Swipe to 1 HP:** Switches back to `false_swipe_slot` and uses `false_swipe_move` until
   foe HP is in red (≤ 15%). If the False Swiper faints first, the catcher throws balls at
   whatever HP the foe has left: with nobody to chip, a ball is the only try left.
4. **Ball loop:** Switches to `wall_slot` (when configured) and throws `ball` until caught,
   re-applying the status if the foe wakes up or its paralysis is gone (a miss, Limber, Rest) and
   re-chipping if it heals (e.g. Rest / Aqua Ring). A foe asleep from its own Rest counts as
   statused.
   When using medicine, the catcher waits for the recipient prompt before confirming.
5. **Heals:** At half HP or less, the Pokémon out takes a Full Restore, or a Max Potion once
   those are gone (as the fork's FRLG AutoStory heals in a hard fight). While either is left
   the wall does not use `wall_heal_move`; after that it does.

   Once balls are due (the foe statused and at its HP target), no heal comes (no medicine, heal
   move or switch to the wall) while more than `heal_reserve` (default 2) of our Pokémon can
   still fight: a faint only sends in the next one, which costs no turn, where a heal costs a
   ball (a shiny Latios once took 35 turns, 18 balls and 11 heals).

   With that many or fewer left the heals come as above; `heal_reserve=0` never heals once
   balls are due, and `heal_reserve=6` heals at every point. Before balls are due the status
   user and the False Swiper still heal or retreat, so they live to do their jobs.
6. **Out of PP:** On the move list the catcher reads the chosen move's PP before pressing A.
   A red number (none left), or a list still up 2 s after A, makes it press B back to the menu
   and choose again, never that move for the rest of the battle.

   Without its heal move the wall heals from the Bag (a Full Restore or Max Potion when you give
   `full_restores` / `max_potions`, else `heal_row`). Without the status move, the fallback
   status user takes over; without False Swipe, the catcher throws balls.

   PP spent in earlier battles counts: console A's Venusaur came into battle-catch-testing-13
   with Synthesis at 2/5, so give the wall medicine for a long catch.
7. **Faints:** When our Pokémon faints, the next in line that has not fainted comes in (the
   wall, the status user, the fallback status user, the False Swiper, the chipper, then the rest)
   and the plan goes on with what is left.

The catcher reads both HP bars only once they have held still for 0.3 s with the menu up: the
plates slide in over the field as the menu appears, and a bar read mid-slide is wrong.

The catcher reads the highlighted battle command before opening Fight, Pokémon, or Bag.
If it cannot verify the intended row, it pauses without confirming a command.
Inside those menus it still counts presses (the move list is read for PP only): the move row, the party row, the Bag
pocket and `heal_row` are not read back, so a wrong row uses whichever item sits there. A
named medicine and the ball are read before each A.

The Bag is assumed to open at the top of the pocket each time; a mid-battle heal has not yet run
on the console.

## When it stops

- **Caught:** Only when the caught Pokémon's screen shows (the blue screen with its nickname
  prompt). From the party's EXP panel on, the catcher presses B until the battle's black screen
  is over: B answers No to the nickname, so the keyboard never opens. The run ends back in the
  overworld, and only a catch passes, so only a catch is ever saved.
- **Foe fainted (`foe_fainted`):** The EXP panel and the black screen came without the caught
  Pokémon's screen: the foe fainted (Latios's Memento, Latias's Healing Wish, or our attack).
  The run fails and nothing is saved; reload the save before the battle. A black screen or an
  EXP panel is never taken for a catch on its own.
- **Ended without either:** A black screen after a ball with no EXP panel (the foe fled, or our
  party blacked out) pauses, and nothing is saved.
- Not handled yet: a party member learning a move, or evolving, at the end of the battle. Either
  makes a catch read as a failure (never as a false catch); finish the screens by hand and check
  the Box.
- **Paused:** Stops safely on turn limit, ball limit, a ball not in the carousel (left open,
  nothing thrown), unexpected dialog, or timeout — never clicks Run. A plan it cannot follow (no
  status user left, no False Swiper) does not pause: it throws balls.

## How it works

Wires `Bdsp_battle_catch.Battle_catch_options`, `Bdsp_actions.Battle_catch_steps`, and
`Pokemon_catch.Catch_runner` over `Bdsp_readers.Battle_hud`, `Bdsp_readers.Battle_move_list`
(the move list's PP) and `Bdsp_readers.Ball_carousel` (the ball shown, by its icon).

The battle's end is `Bdsp_actions.Battle_catch_end`, a port of the end of the fork's
`PokemonBDSP_BasicCatcher.cpp`, with `Bdsp_readers.Receive_pokemon_screen` (from its
`PokemonBDSP_ReceivePokemonDetector.cpp`) as the proof of a catch.

That screen has not been captured on the console yet: on the first catch, check in the log that
the catcher saw it ("the caught Pokémon's screen: caught") and save a frame of it for the
reader's tests.
