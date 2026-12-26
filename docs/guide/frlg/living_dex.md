# Living Dex

Organizes boxed shiny Pokémon into a national dex #1–#150 layout across Boxes 8–12 and the 65 FRLG species past #151 across Boxes 5–7, gathers duplicates and non-shinies into holding Boxes 1–2, leaves the PC on the intake box (Box 4), and keeps Boxes 13–14 clear for ACE.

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
| `census` | run \| reuse | default `run` | run: full box census at the PC first; reuse: keep the save's fresh census while nothing changed since |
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
   - **Boxes 5–7:** the 65 species past #151 a FireRed or LeafGreen save can hold, in national order (Sentret first, Deoxys last); a species the save can't have yet keeps its slot empty, and the last 25 slots of Box 7 are for Unown B to Z.
   - **Box 4:** intake; Box 4 and spare Box 3 give cycle-breaking scratch slots.
   - **Boxes 13–14:** reserved for ACE, never used as move targets.
   - **Frozen (never moved):** party members, unread slots (0x0351, Bad Eggs), Box 3 slot 1, non-shiny Mr. Mime (MIMIEN), and an Unown in a letter's slot (A in Box 5, B to Z in Box 7, `!` and `?` in Box 2).
3. Runs moves in batches of `batch` (default 10) at the PC, saving in-game after each batch and updating the kept census.

## The living dex file

Every kept census also writes the save's living dex, slot by slot, to `<config>/dex/<save>.living-dex.json` (the FRLG config folder, `GAMEPILOT_FRLG_CONFIG`; on the console `console-<id>.living-dex.json`). Each row names the slot's box and position, the species it is for, what the census holds there, whether it is shiny, and a `status`:

- `filled`: a shiny of the slot's species.
- `waiting`: a shiny of the stage before a link-trade evolution (a Machoke in Machamp's slot, `"waits": "link trade"`).
- `borrowed`: the save owns the shiny but keeps it elsewhere on purpose; `"where"` is `daycare` (an egg RNG parent) or `party`. These are listed in `<save>.borrowed.json` beside it. A census keeps a borrowed slot borrowed until it finds the shiny back in its slot, and switches `where` to `party` when it finds it there.
- `empty`: nothing there.

Anything else in a slot (another species, or one not shiny or not read) is `other`. The summary counts each status, and `owned` is filled plus borrowed.

The file follows the boxes between censuses. Each batch of moves updates it. So does a checkpoint pass whose only changes are `pc_deposit` events with a `"to"` (a box slot or `living_dex`), known-slot `pc_withdraw` events, Day Care drop-offs and pick-ups, and party swaps. They are followed in plan order, and the kept census stays fresh. Every other event must be of a kind known to put no Pokémon in a box (walks, Fly and other travel, battles that catch nothing, shops, heals, saves, talks and scenes). A Pokémon comes into the save only through an action that obtains it (a catch, `gift_rng`, `revive_fossil`, a prize), and the plan files it with its deposit. Anything else, such as an in-game trade, a deposit with no `"to"` or to a box's first empty slot (`"to": {"box": 4}`, or `{"boxes": [4, 1, 2]}`, for throwaway catches), a withdraw whose slot is not known, or a catch the plan does not deposit, marks the census out of date and sets the file's `stale_since`; the next census rewrites it.

A plan that knows from the file where a Pokémon sits can take it straight from there: a `pc_withdraw` event with `"args": {"species": ["metapod"], "from": [{"box": 6, "pos": 2}]}` names one slot per species, numbered as the file numbers them (box 1 to 14, `pos` 0 to 29 row by row). The withdraw opens MOVE POKéMON, finds Box 1 by its Stars wallpaper, scrolls to each box and moves the hand to the slot. It reads the species there before it picks anything up. If the slot is empty, shows another species, or the Pokémon may hold an item (unless `"holding": "anything"`), it stops with `withdraw_slot_mismatch`, names the slot and what it read, and leaves the slot as it was. A pass with such a withdraw keeps the census fresh: the named slot goes empty in the census and the file, so a `living_dex_if_free` deposit of what it evolves into can go back there. Without `"from"`, `pc_withdraw` walks the boxes from Box 1 (or `"box"`) and passes living-dex slots. To move a Pokémon from one box slot to another, use `move_pokemon` with `"args": {"moves": [{"from": [6, 2], "to": [8, 10], "species": "metapod"}]}` (slots as `[box, pos]`, counted the same way).

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-organize | Organize shiny living dex boxes (8-12) and holding boxes (1-2) facing a PC |

<!-- plans: 495eaaaa964d -->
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
