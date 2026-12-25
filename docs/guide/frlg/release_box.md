# Release Box

Empties one PC box by releasing every Pokemon in it, for the plain Wooper and Psyduck that egg runs
leave behind. It looks through the box first, and checks each Pokemon again right before it lets it
go. It stops at the first one that might be worth keeping.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

- Stand in a Pokemon Center facing its PC, with the game saved.
- Use a box that holds only plain Wooper and Psyduck. Move anything else to another box first.
- Keep the box's name either as the game gave it (BOX4) or as the ACE program set it. The program checks the name before it touches the box, and stops at a name of your own.
- Only Boxes 1, 2 and 4 can be emptied. Box 3 holds Pokemon the ACE program needs, and the others hold the living dex and the legendaries.

<!-- generated:needs -->
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `box` | 1 \| 2 \| 4 | default `4` | the PC box to empty: 4 is where catches arrive, 1 and 2 hold extras |
<!-- /generated -->

**Released Pokemon are gone once the game saves, and the Switch run saves when it passes.** Look at
the box yourself before you start.

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.release_box --from 01-release-box --to 01-release-box --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.release_box --from 01-release-box --to 01-release-box --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.release_box --from 01-release-box --to 01-release-box
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-release-box | Facing a Pokemon Center's PC: every throwaway Pokemon in one box released |

<!-- plans: e84ec891ce79 -->
<!-- /generated -->

1. It opens the box and looks at every Pokemon: its species, its held item, and its summary for the shiny star.
2. If all of them may go, it checks each one again and releases it, and makes sure its place is empty. A missed press can hide a Pokemon from the first look, so this second check can still stop the run partway.
3. It checks that the whole box is empty and closes the PC.

A full box can take around 20 minutes, as each summary is read twice. A box that is empty already is
left alone.

## When it stops

Nothing is saved after a stop, so loading the save brings back every Pokemon already released.

| It says | What to do |
|---|---|
| `release_shiny`, `release_egg`, `release_holds_item` | It names the box and the place of one worth keeping. Move that Pokemon, or take its item. |
| `release_not_listed` | Another species is in the box. Move it, or release it yourself. |
| `release_nicknamed` | A nicknamed Pokemon is in the box. Move it, or release it yourself. |
| `release_came_back` | The game keeps the last Pokemon that knows Surf or Dive. Leave it, or catch another that knows the move. |
| `release_wrong_box` | The box's name is not one it knows, or a missed press turned to another box. Check the name, load the save and run it again. |
| `release_hand_lost`, `release_box_not_empty` | A press was missed. Load the save and run it again. |
| `box_one_unread` | Box 1 does not show the Stars wallpaper, which it counts the boxes from. Set it on Box 1. |

<!-- generated:preflight -->
| Resume from | The pre-flight checks |
|---|---|
| 01-release-box |  |
<!-- /generated -->

## Known limits

- It reads English games only.
- It releases Wooper and Psyduck only.
