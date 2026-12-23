# Link Trade

Drives two linked FireRed/LeafGreen consoles (`left` and `right`) in lockstep through the Pokémon
Center 2F Cable Club Trade Center to swap party Pokémon or run cyclic touch-trades for trade
evolutions.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save each player outside a Pokémon Center's door (the tile a Fly lands on, facing south), and
  give each console's town with `--slot-options SLOT:town=TOWN` (`four_island`, `cerulean`, ...).
  The run walks each one in, up the stairs and to the 2F Direct Corner attendant (the right-hand
  counter). Players already facing that attendant take `--options start=desk` instead.
- Have the Switch GBA app link room or two linked mGBA windows already paired.
- Arrange the Pokémon to trade in the target 1-based party slots (`1..6`).
- For a cyclic touch-trade (`--options touch_trade=true --options slots=1,2,3,4,5`), put the
  evolving Pokémon in those slots on `left` and one fodder Pokémon in `receiver_slot` (default `1`)
  on `right`.

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `pairs` | text | optional | comma-separated left:right party slot pairs (1-6), e.g. 1:1,2:2 |
| `slots` | text | optional | comma-separated left party slots (1-6) for cyclic touch-trade, e.g. 1,2,3,4,5 |
| `receiver_slot` | 1 to 6 | default `1` | right party slot (1-6) holding the fodder Pokemon in cyclic touch-trade |
| `touch_trade` | true \| false | default `false` | true: return every traded Pokemon to its owner (round-trip with pairs; with slots, a cycle that close_cycle ends) |
| `close_cycle` | true \| false | default `true` | with slots: true ends with the first slot's Pokemon back on the left (k+1 trades); false stops after k, the right keeping the last slot's |
| `allow_evolution` | true \| false | default `true` | true: let trade evolutions finish; false: press B to cancel evolution |
| `start` | door \| desk | default `door` | door: each console stands outside its town's Center door (town) and walks up to the 2F Direct Corner; desk: each already faces the Direct Corner attendant |
| `save_at_desk` | true \| false | default `false` | true: save each game once it faces the Direct Corner attendant |
| `town` | text | optional | per console, with --slot-options SLOT:town=TOWN: the town whose Center door it stands outside (a places-table town, e.g. four_island, cerulean) |
| `stop_at` | desk \| done | default `done` | desk: end once both consoles face the Direct Corner attendant; done: go on and trade |
<!-- /generated -->

### Up to the desk only

Holds both consoles, opens a watch page for each and walks both to the Direct Corner, then stops:

```sh
gamepilot run frlg.link_trade --consoles console-b,console-a --options stop_at=desk \
  --slot-options left:town=four_island --slot-options right:town=cerulean
```

The first console in `--consoles` is `left`, the second `right`.

### Straight swap pairs

Trades each `left:right` pair once in order:

```sh
gamepilot run frlg.link_trade --consoles console-a,console-b \
  --options pairs=1:1,2:2 \
  --slot-options left:town=four_island --slot-options right:town=cerulean
```

### Cyclic touch-trade (`k + 1` trades instead of `2k`)

Rotates `k` Pokémon from `left` through `receiver_slot` on `right` so every Pokémon evolves on
`right` and returns to `left` in `k + 1` trades (6 trades for 5 Pokémon instead of 10):

```sh
gamepilot run frlg.link_trade --consoles console-a,console-b \
  --options touch_trade=true --options slots=1,2,3,4,5 --options receiver_slot=1 \
  --slot-options left:town=four_island --slot-options right:town=cerulean
```

You can also pass `--options touch_trade=true --options pairs=1:1,2:2` to swap disjoint pairs out
and back in `2k` trades so both consoles keep their original slots.

## What happens

1. **Walk to the desk:** Each console walks from its town's Center door upstairs to the Direct
   Corner attendant. `start=desk` skips the walk, and `save_at_desk=true` saves each game there.
2. **Cable Club entry (`desk_ready` → `seated`):** Both consoles talk to the receptionist, save up
   to link standby, meet at `desk_ready`, walk into the Trade Center, sit at the Trade Table, and
   meet at `seated`.
3. **Trade rounds (`offer_selected` → `trade_confirmed` → `trade_done`):** For each planned pair,
   both consoles pick their party slot, confirm `TRADE`, and wait through the trade animation. If
   one console triggers a trade evolution, the other waits at `trade_done` while renewing its
   session lease so neither console races ahead or times out.
4. **Exit (`done`):** After the final round, both consoles select `CANCEL` → `YES` to leave the
   Trade Table and meet at `done`.
5. **Walk out:** Each console walks back down and out of the Center, and saves outside its door.

## Known limits

- Trades from the current 6-slot party only; PC box swapping is not included.
- Any error or disconnect on either console cancels the sibling immediately via `Fail_fast`.
