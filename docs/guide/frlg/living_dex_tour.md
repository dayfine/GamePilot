# Living Dex Tour

Shows your PC boxes one page at a time, then your living dex one Pokemon at a time: it opens each
one's summary page in the PC, waits, and goes on to the next. Nothing is moved.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Stand in a Pokemon Center facing its PC, with the game saved.
- Keep the living dex as [Living Dex](living_dex.md) lays it out: Boxes 8 to 12 hold #1 to #150, Boxes 5 to 7 hold the later species, and the Unown letters are in their slots.
- Leave each box's name as the game gave it (BOX8) or as the ACE program set it, and the Stars wallpaper on Box 1.

<!-- generated:needs -->
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `boxes` | text | default `1-14` | the boxes whose page is shown, in this order: boxes and ranges (1-12,14), or none |
| `per_slot_view` | text | default `8-12,5-7,unown` | the boxes then shown one Pokemon at a time, in this order (5,6,7,8-10,4,2,1), or none; unown is every Unown letter, A to Z, ! and ?; not Boxes 3, 13 and 14, which ACE uses |
| `box_seconds` | 1 \| 1.5 \| 2 \| 3 \| 5 | default `2` | how long each box's page stays up |
| `pokemon_seconds` | 1 \| 1.5 \| 2 \| 3 \| 5 | default `1.5` | how long each Pokemon's page stays up, from the press that asks for it; reading the page can take longer than 1 |
<!-- /generated -->

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.living_dex_tour --from 01-tour --to 01-tour --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.living_dex_tour --from 01-tour --to 01-tour --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.living_dex_tour --from 01-tour --to 01-tour
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-tour | Facing a Pokemon Center's PC: each box's page, then every living-dex Pokemon and Unown letter shown in turn |

<!-- plans: c821b218ed7d -->
<!-- /generated -->

1. It opens MOVE POKeMON and shows the page of each box in `boxes`, all 14 unless you say otherwise.
   It opens nothing here.
2. It shows the Pokemon of each box in `per_slot_view` one by one: #1 to #150 in Boxes 8 to 12, then
   the later species in Boxes 5 to 7, unless you say otherwise. It opens a box's first Pokemon and
   presses Down for each one after it. In the game, Down stays in one box and does nothing on its last
   Pokemon. When the page still names the same species (two of one kind side by side), it closes the
   page and opens the next slot from the box.
3. Where `per_slot_view` says `unown`, it shows the Unown letters, A to Z, then ! and ?. The A is also
   the later species' own Unown, so with Box 5 in the list it shows twice.

To choose your own boxes and order:

```sh
--options boxes=1-12 --options per_slot_view=5,6,7,8,9,10,4,2,1
```

It skips empty slots. Boxes you leave out of `per_slot_view` show only their page. The log gives each box's count,
names each Pokemon and says which are shiny. A Pokemon's page time
includes reading it, so a slow computer can hold a page longer than you asked.

## When it stops

| It says | What to do |
|---|---|
| `tour_no_summary` | A summary did not open or close. Run it again. |
| `tour_boxes_unread` | `boxes` or `per_slot_view` is not a list it can read, or asks to open Box 3, 13 or 14. Nothing was pressed. |
| `release_wrong_box` | The box's name is not one it knows. Check the name and run it again. |
| `release_hand_lost`, `release_unread` | A press was missed or the box did not read. Run it again. |
| `box_one_unread` | Box 1 does not show the Stars wallpaper, which it counts the boxes from. Set it on Box 1. |

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-tour |  |
<!-- /generated -->

## Known limits

- It reads English games only.
- When it opens a slot from the box, a missed press can leave it on a neighbour, which it does not notice. That one shows twice, or another is skipped.
- Every Unown page has the same name, so a missed Down among the letters goes unnoticed: one letter shows twice and the box's last does not show.
