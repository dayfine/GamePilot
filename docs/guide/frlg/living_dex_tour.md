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
| `show` | all \| pages \| kanto \| later \| unown | default `all` | what to show: pages is each of the 14 boxes' pages, kanto is #1 to #150 one by one, later is the species past #151, unown is each letter, all is the four in that order |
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
| 01-tour | Facing a Pokemon Center's PC: each box's page, then every living-dex Pokemon and Unown letter shown in turn |

<!-- plans: 9730970b755e -->
<!-- /generated -->

1. It opens MOVE POKeMON and shows the page of each of the 14 boxes. It opens nothing here.
2. It goes to Box 8 and shows #1 to #150 one by one, then the later species in Boxes 5 to 7. It opens
   a box's first Pokemon and presses Down for each one after it. In the game, Down stays in one box and
   does nothing on its last Pokemon. When the page still names the same species (two of one kind side by
   side), it closes the page and opens the next slot from the box.
3. It shows the Unown letters, A to Z, then ! and ?. The A is also the later species' own Unown, so it
   shows twice.

It skips empty slots. The other Pokemon show only on their box's page. The log gives each box's count,
names each Pokemon and says which are shiny. `--options show=...` picks one of these parts.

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
- Every Unown page has the same name, so a missed Down among the letters goes unnoticed: one letter shows twice and the box's last does not show.
