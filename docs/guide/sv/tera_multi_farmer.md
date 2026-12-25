# Tera Raid Multi-Farmer

Coordinates 2 to 4 Nintendo Switch consoles (1 Host and 1 to 3 Joiners) to farm a Tera Raid den in
Pokémon Scarlet and Violet. The Host opens the den, shares the raid link code with every Joiner,
fights alongside them, and resets without saving after each battle so the den stays available while
Joiners catch and save.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Stand the Host console in front of the target Tera Raid den in the overworld with the game saved
  so resetting returns directly to the den.
- Stand each Joiner console in the overworld with Poké Portal access and enough balls of the
  configured type in the Bag.
- Place each console's raid attacker in the lead party slot with its target move in `move_slot`.
- Connect 2 to 4 Switches (ordered `host`, `joiner_1`, `joiner_2`, `joiner_3`) with full-screen
  1920x1080 capture (`--viewport native`).

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `rounds` | 0 to 99999 | default `0` | number of raid rounds to run (0 runs indefinitely) |
| `host_resets` | true \| false | default `true` | true: host resets without saving after each battle to keep the den |
| `catch` | true \| false | optional | whether to catch on a win (defaults to true for joiners, false for host when host_resets is true) |
| `ball` | text | default `poke` | ball name used when catching the raid boss |
| `move_slot` | 1 to 4 | default `1` | 1-based move slot to use on attacking turns (1 to 4) |
| `cheer_turn` | 1 to 99 | optional | optional 1-based battle turn on which to cheer instead of attack |
<!-- /generated -->

<!-- generated:commands -->
```sh
cd src && opam exec -- dune exec -- gamepilot run sv.tera_multi_farmer
```
<!-- /generated -->

Pass per-slot overrides with `--slot-options`, for example
`--slot-options joiner_1:catch=true,ball=premier`.

## What happens

Each round runs four synchronized phases across all participating consoles:

1. **Lobby and link code handoff:** The Host interacts with the den, selects Challenge as a group,
   reads the raid link code, and publishes it to all Joiners. Each Joiner opens Poké Portal, enters
   the code, and joins the lobby (`lobby_joined` barrier).
2. **Ready up and start:** All consoles ready up and the Host starts the raid (`battle_started`
   barrier).
3. **Raid battle:** Each console runs its turn-by-turn raid battle loop (attacking with `move_slot`,
   cheering on `cheer_turn` if configured, and Terastallizing once charged) until the battle ends
   (`battle_ended` barrier).
4. **Post-battle:** When `host_resets` is true, the Host resets the game without saving and reloads
   in front of the den while Joiners catch or skip, collect rewards, and return to the overworld
   (`round_done` barrier).

## When it stops

- Finishes after `rounds` completed rounds when `rounds > 0`, or runs until stopped when
  `rounds = 0`.
- Any console error during a round cancels all sibling consoles immediately so no console waits
  indefinitely at a barrier.

## How it works

Ported from `PokemonSV_TeraMultiFarmer.cpp` in the fork. The coordinated state machine lives in
`src/games/pokemon/sv/programs/tera_multi_farmer/` (`Tera_config`, `Tera_multi_farmer`) over the
shared `Multi_console` primitives (`run_parallel`, `Barrier`, `Ivar`, `Scope`, `Coord_log`).
