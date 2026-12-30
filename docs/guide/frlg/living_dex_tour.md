# Living Dex Tour

Shows your living dex one Pokemon at a time: it opens each one's summary page in the PC, waits, and
goes on to the next. Nothing is moved.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Stand in a Pokemon Center facing its PC, with the game saved.
- Keep the living dex as [Living Dex](living_dex.md) lays it out: Boxes 8 to 12 hold #1 to #150, and Boxes 5 to 7 hold the later species.
- Leave each box's name as the game gave it (BOX8) or as the ACE program set it, and the Stars wallpaper on Box 1.

<!-- generated:needs -->
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `boxes` | all \| kanto \| later | default `all` | which living-dex boxes to show: kanto is Boxes 8-12 (#1 to #150), later is Boxes 5-7 (the species past #151), all is both |
| `seconds` | 1 to 5 | default `2` | how long each Pokemon's page stays up |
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
| 01-tour | Facing a Pokemon Center's PC: every living-dex Pokemon's summary shown in turn |

<!-- plans: 93a15fe21db6 -->
<!-- /generated -->

1. It opens MOVE POKeMON and goes to the first box.
2. It opens the box's first Pokemon and presses Down for each one after it. In the game, Down stays in one box and does nothing on its last Pokemon. When the page still names the same species (Unown's letters, or
   two of one kind side by side), it closes the page and opens the next slot from the box.
3. It closes the summary, goes to the next box, and does the same. It skips empty slots and empty boxes.

It opens only Boxes 5 to 12. The log names each Pokemon and says which are shiny.

## When it stops

| It says | What to do |
|---|---|
| `tour_no_summary` | A summary did not open or close. Run it again. |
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
