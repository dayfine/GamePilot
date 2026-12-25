# ACE

The second half of arbitrary code execution (ACE) in FireRed and LeafGreen, after
[ACE Setup](ace_setup.md): it types a short program as the names of the 14 PC boxes, then makes the
game run them by swapping the glitch Pokémon 0x0351 in the PC. The program is Sleipnir17's "Get any
item" code: it puts 999 of one item in the PC's item storage. Each run makes one item; run it again
for another.

**What you get.** 999 of the chosen item in the PC (see the `Options` table under
[Running it](#running-it) for supported `item` values), of which `withdraw` go to the bag, and the
box names left holding that item's code. The game is saved twice: once with the code typed (the
"code save"), and again once the items are in the bag.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

What the save needs:

- [ACE Setup](ace_setup.md) done: species 0x0351 (a male Lv 100 Pokémon with a ? picture) in
  Box 3 slot 1, standing below the Route 4 Pokémon Center's PC, facing it.
- A Pokémon in Box 3 slot 2, the swap partner. ACE Setup puts it there; 01-enter-code stops as
  `ace_partner_missing` before the code save without it.
- Box 13 from slot 7 on and all of Box 14 empty. The program checks this before it types anything.
- Every box's wallpaper as a new game leaves it (Box 1 Forest or Stars, then City, Desert, Savanna,
  again from Box 5): the program tells the boxes apart by it, since several hold the same name. A
  box whose wallpaper was changed stops the run before anything is typed; set it back with WALLPAPER
  on the box title's menu.
- Fewer than 30 kinds of item in the PC's item storage, and room in the bag: what it holds of the
  item plus `withdraw` at most 999.
- English FireRed 1.1 on mGBA, or the Switch release of FireRed or LeafGreen (see "Known limits").
  The code's exit jumps to an address in the ROM; other versions are not checked.

What the pre-flight checks (generated from the plan):

<!-- generated:needs -->
- at the start, Route4_PokemonCenter_1F
<!-- /generated -->

## Running it

Every run names the item and how many to withdraw.

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME |
| `item` | master-ball \| luxury-ball \| rare-candy \| metal-coat \| kings-rock \| sun-stone \| moon-stone | required | the item the code makes, 999 of it in the PC's item storage |
| `withdraw` | 1 to 999 | required | how many of them go from the PC to the bag |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.ace --from 01-enter-code --to 02-trigger --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.ace --from 01-enter-code --to 02-trigger --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.ace --from 01-enter-code --to 02-trigger
```
<!-- /generated -->

Add the options to the command, for example `--options item=master-ball --options withdraw=50`.
On mGBA the start state is `01-enter-code.start.ss` in `GAMEPILOT_STATES`: the state ACE Setup's
02-write-ace-mail ends in. `02-trigger.start.ss` is 01's end, the code save.

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-enter-code | The item's code typed as the 14 box names, then saved: the code save |
| 02-trigger | The code run by the double swap: the item x999 in the PC, the asked count in the bag, saved |

<!-- plans: 5fd6a6a18c42 -->
<!-- /generated -->

In plain words:

1. Opens the PC's MOVE POKéMON, checks Box 3 slot 1 shows 0x0351, and checks the Box 13 and 14
   slots are empty. Then it goes through the boxes from Box 1 and renames each to the item's code,
   reading each name back from the box title. A box already named right is skipped, so a second
   item retypes only Boxes 5-8.
2. Goes through the boxes once more, typing nothing: all 14 names must read as the code, 0x0351 and
   its partner must be in Box 3, and the Box 13 and 14 slots still empty. Only then it saves: the
   code save.
3. Checks the item storage and the bag have room. In MOVE POKéMON it picks 0x0351 up and swaps it
   with its partner in Box 3 slot 2 twice: the second swap runs the box names. It checks the box
   screen still answers, opens ITEM STORAGE to find the item x999, withdraws `withdraw` of it,
   checks the bag's and the PC's counts, and saves.

## When it stops

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-enter-code | at the start, Route4_PokemonCenter_1F |
| 02-trigger | at the start, Route4_PokemonCenter_1F |
<!-- /generated -->

Any failure in 02-trigger goes back to the code save without saving (on mGBA the run's start
state is loaded), and the run stops: nothing retries the code on its own. Typing in 01 changes
nothing the game runs until 02, so 01 retries.

### A Bad EGG in Box 13

Handling 0x0351 (the trigger's swaps, or hovering the hand over it) can leave a Bad EGG in Box 13,
usually slot 8, sometimes one that shows as an empty-looking slot. 01-enter-code then stops at its
box check with `ace_box_not_empty: Box 13 slot 8 holds a Pokémon` (console B, 2026-12-16, after
the first Rare Candy trigger; on mGBA the same on 2026-12-11).

It does no harm, but the code's sled runs through Box 13 from slot 7, so it must go before the next
run. RELEASE refuses an egg; the yellow hand removes it (shown in
[this video at 30:45](https://www.youtube.com/watch?v=2gzzreka6UA&t=1845s), and in pokefirered
SELECT toggles the box cursor's multi-move mode, `ToggleCursorMultiMoveMode` in
`src/pokemon_storage_system_data.c`):

1. At the PC, MOVE POKéMON, and scroll the box title to Box 13.
2. Press SELECT: the hand turns yellow.
3. Put the hand on the Bad EGG, hold A, move the hand so the selection also covers an empty slot,
   and let go of A: the group is picked up.
4. Move to empty slots and press A to put the group down. The Bad EGG is gone.
5. If it is still there, close the box (B, then NO to "Continue BOX operations?"), open MOVE
   POKéMON again and repeat 2-4.

Then save at the PC. A Bad EGG that is a corrupted real Pokémon (Mail Glitch words written over a
box slot) does not go this way; that one needs the fast clone species's delete, which this
program does not do.

## Known limits

- Only the `item` values listed in the `Options` table under [Running it](#running-it) are
  supported. Another item joins `ace_presets.json` and the program's `item` choices with Boxes
  5-8 worked out from its id (see "How it works"); the unit test checks the sum.
- Items a shop sells or a quick pick-up gives are left out: we need one or two of each. Fire,
  Thunder, Water and Leaf Stones are sold on Celadon Dept. Store 4F; the Dragon Scale is on Six
  Island's Water Path, the Up-Grade in Five Island's Rocket Warehouse.
- Metal Coat and King's Rock are in the table: we need two of each (Scizor and Steelix, Politoed
  and Slowking), and each lies in one place only (Memorial Pillar, Sevault Canyon). So is the Sun
  Stone (Bellossom and Sunflora), which lies only in Six Island's Ruin Valley, and the Moon Stone
  (Nidoqueen, Nidoking, Clefable and Wigglytuff): too few lie in Mt. Moon B2F and Pokémon Mansion
  1F, and Two Island's Joyful Game Corner gives one.
- The bag's pocket is not checked for a free slot. The Poké Balls pocket holds every kind of ball;
  a full Items pocket (Rare Candy, Metal Coat, King's Rock, Sun Stone, Moon Stone) refuses the
  withdrawal, and the run stops on the bag's count.
- On the Switch, 01-enter-code passed on console B on 2026-12-02 (`item=rare-candy`), and codes with
  the same exit and trigger have run there: it holds Luxury Balls, which no mart or map in FireRed
  gives, and Rare Candies made there. On LeafGreen both checkpoints passed on console A on
  2026-12-24 (`game=leafgreen`, `item=luxury-ball`, `withdraw=200`). Metal Coat's, King's Rock's,
  Sun Stone's and Moon Stone's Boxes 5-8 are not typed or run on either yet.
- LeafGreen on mGBA is not tested: the jump into Box 13 is the same there by pret's source
  (`test_ace_name_jump`), but the exit's address in that ROM is not proven.
- A second run for an item already in the item storage adds a second stack of it.

## How it works

The box names are read as ARM code when 0x0351's name, too long for its buffer, overwrites the
box screen's swap callback with an address in Box 13: the CPU slides through empty Box 13 and 14
slots into the names. The design note, docs/design/frlg/FRLG-ACE-Execution.md, has the mechanism, the
code box by box and what was verified on mGBA.

The names are data
(`src/games/pokemon/frlg/assets/ace_presets.json`); a unit test (`test_ace_presets`) encodes them with the
game's character table and runs the ARM words, checking the code stores 999 and the item's id.

Boxes 5-8 add up the item's id: each holds one letter from F (0) to U (15), which the code reads
as 0xC0 plus a hex digit, so the four digits are those of the id plus 0x3340 (Rare Candy, 68 =
0x44: 0x3384, so Box 5 `J……o`, Box 6 `EEEND!n`, Boxes 7 and 8 `EEIB!n`, `EI/!n`).

The actions are `Ace_code` (the checks and the typing, on `Box_rename`'s naming), `Ace_trigger`
(the swaps) and `Ace_item` (room, x999, withdraw), in `src/games/pokemon/frlg/actions/`.
