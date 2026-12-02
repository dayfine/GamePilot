# Living Dex

Organizes boxed shiny Pokémon into a national dex #1–#150 layout across Boxes 8–12, gathers duplicates and non-shinies into holding Boxes 1–2, leaves the PC on an open intake box (Boxes 4–7), and keeps Boxes 13–14 clear for ACE.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Save indoors facing any Pokémon Center PC.
- Box 1 must have the **Stars** wallpaper so absolute box numbers (1–14) can be resolved.

<!-- generated:needs -->
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `batch` | 1 to 30 | default `10` | moves per PC session before saving in-game (1-30) |
| `census` | run \| reuse | default `run` | run: walk every box at Celadon's PC before the chain to count what the save holds (target=everything and missing-on-dex); reuse: the save's last census, if nothing passed since |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.living_dex --from 01-organize --to 01-organize --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.living_dex --from 01-organize --to 01-organize --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.living_dex --from 01-organize --to 01-organize
```
<!-- /generated -->

## What happens

1. Reads a full box census (`shiny_check=all`) at the PC, or reuses a fresh kept v2 census when `census=reuse`.
2. Plans empty-slot moves (`MOVE` then `PLACE`, never `SHIFT`):
   - **Boxes 8–12:** national dex #1–#150 shinies (Box `8 + (n - 1) / 30`, position `(n - 1) mod 30`; Mew #151 excluded).
   - **Boxes 1–2:** duplicates and non-shinies (up to 60 slots; fails as `no_room` if full).
   - **Boxes 4–7:** intake box and cycle-breaking scratch slots.
   - **Boxes 13–14:** reserved for ACE, never used as move targets.
   - **Frozen (never moved):** party members, unread slots (0x0351, Bad Eggs), Box 3 slot 1, and non-shiny Mr. Mime (MIMIEN).
3. Runs moves in batches of `batch` (default 10) at the PC, saving in-game after each batch and updating the kept census.

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-organize | Organize shiny living dex boxes (8-12) and holding boxes (1-2) facing a PC |

<!-- plans: 4a7ecb2b2b28 -->
<!-- /generated -->

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-organize |  |
<!-- /generated -->

## Known limits

- Requires English FireRed/LeafGreen PC menu labels (`MOVE`, `PLACE`, `SHIFT`).
- If Boxes 1–2 are full (more than 60 duplicates/non-shinies), the run stops before moving anything (`no_room`).
