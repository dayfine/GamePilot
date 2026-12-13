# Dex Sync SV in HOME

Round-trips a contiguous range of Pokémon HOME boxes (or a list of them, `home_boxes`) into
Pokémon Scarlet or Pokémon Violet backwards from Box 32, saves HOME, reopens the game, and moves
those boxes back into their exact original HOME slots so the game registers every transferred
Pokémon in its Pokédex. With `keep_in_game=true` it only takes the boxes out: they are moved into
the game, HOME saves once and closes, and the Pokémon stay in the game.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- Pokémon HOME is installed and its tile is among the first 8 tiles on the Switch's HOME menu.
  The console may be anywhere the HOME button reaches the HOME menu; any running game is closed.
- A Pokémon in the selected HOME boxes (`home_start` through `home_start + box_count - 1`) that
  HOME marks with `🚫` or a purple shield badge (it can't enter Scarlet/Violet) stays in its
  HOME slot. The rest of its box goes into the game and back, each Pokémon to the same slot. A
  box where every Pokémon is marked, or refused, stops the run.
- A Pokémon HOME refuses at the drop with a badge the program does not read (such as the green
  round badge with a Poké Ball) also stays in its HOME slot: its group is put back and moved one
  Pokémon at a time (see "How it works").
- The target game boxes (`32` down to `33 - box_count`, or as many as the longest run of
  consecutive boxes in `home_boxes`) are empty, or hold exactly the Pokémon an
  earlier, stopped run deposited there (see "When it stops"). The program reads each box pair
  before moving and refuses to overwrite a non-empty box.
- The Switch's capture is the whole 1920x1080 picture (the daemon's `--viewport native`).

<!-- needs: SV's plans state no needs -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | scarlet \| violet | optional | Scarlet or Violet: which game Pokémon HOME connects to (scarlet when not given). |
| `home_start` | 1 to 300 | optional | First Pokémon HOME box (1..300) of the contiguous range to sync (241 when not given). |
| `box_count` | 1 to 32 | optional | Number of consecutive HOME boxes to move into game boxes 32 downwards and return (10 when not given). |
| `home_boxes` | text | optional | HOME boxes to sync in one HOME session, increasing and comma separated (61,63,65): each run of consecutive boxes is one range; not with home_start or box_count. |
| `keep_in_game` | true \| false | default `false` | true: leave the Pokémon in game boxes 32 downwards (deposit, one save, HOME closed; no return), one range of consecutive boxes only; false: return them to HOME. |
<!-- /generated -->

To sync boxes that are not consecutive, such as the living dex's odd boxes, list them in one run
instead of one run per box: `--options home_boxes=61,63,65,67,69`. Each run of consecutive boxes
(`61,62,63` is one) is synced as with `home_start` and `box_count`, all in one Pokémon HOME
session: HOME is opened once, each range is deposited, saved, returned and saved in turn, the
game's boxes reopened from HOME's main menu between ranges, and HOME is closed only after the last.

To take Pokémon out of HOME and leave them in the game, such as a trained team kept in HOME box 91,
add `keep_in_game=true`: `--options game=violet --options home_start=91 --options box_count=1
--options keep_in_game=true`.

The boxes are deposited as on a sync, with the same checks: the first
HOME box ends in game box 32, the next in 31, and so on downwards, each Pokémon in the slot it had
in HOME. HOME then saves once and closes; the game is not reopened and nothing returns. A Pokémon
HOME marks or refuses still stays in its HOME slot.

`keep_in_game=true` takes one range of consecutive boxes (`home_start` and `box_count`, or a
`home_boxes` list with no gap): a second range would map onto the game boxes the first one filled,
so the run is refused before anything is pressed.

Move the Pokémon out of game boxes 32 downwards in the game before the next sync: a sync refuses a
game box that holds Pokémon when its HOME box does too, and takes it for its own stopped deposit
when its HOME box is empty (it would "return" those Pokémon into that HOME box).

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run pokemon_home.dex-sync-sv --from 01-dex-sync --to 01-dex-sync --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-dex-sync | HOME boxes moved into the game, saved, and returned to HOME |

<!-- plans: ae6bdb6fc359 -->
<!-- /generated -->

A run that passes then logs what it saw of each box it deposited, one line per box in the run
folder's `story.log`:

```
home-sync-observations: {"game":"scarlet","boxes":[{"box":1,"moved":[1,2],"marked":[3],"refused":[],"empty":[]}]}
```

`moved` went into the game's box, `marked` stayed behind a `🚫` or shield badge, `refused` stayed
because HOME refused it alone, and `empty` held no Pokémon (slots 1 to 30, row by row).
`gamepilot home-sync-plan --fold <run folder>/story.log` adds them to the living index's slot
audit. A pair an earlier, stopped run deposited is skipped and has no line, and a run that fails
logs none.

## When it stops

<!-- preflight: SV's plans state no pre-flight -->

- A HOME box and its game box both hold Pokémon before deposit (a box half returned among them),
  both are empty, a box counter or the cursor is unread, or a drop does not land cleanly:
  `home_dex_sync_failed`. Pokémon HOME stays open and unsaved so closing it from the Switch HOME
  menu discards partial moves.
- A box holding a Pokémon with HOME's "?" icon makes HOME warn, after the drop (or while saving),
  that such Pokémon can be taken out to fewer games once saved. The program accepts the warning
  with A, logs it ("HOME warns that '?' Pokémon will reach fewer games after saving ...;
  accepted.") and carries on. If the message box is still there after 3 presses of A after a
  drop, the run stops with HOME open and unsaved.
- In a box with `🚫` Pokémon: every Pokémon is marked, a group does not land in the other box,
  or after the moves the boxes don't hold exactly the slots expected (the marked ones in HOME,
  the rest in the game): `home_dex_sync_failed`, HOME open and unsaved. A mark read differently
  on the way back is only logged: the return goes around the Pokémon that stayed.
- If HOME refuses a drop (無法…送到此軟體, when a Pokémon the game can't take shows a badge the
  program does not read), the run does not stop: it answers the refusal with A, puts the group
  back in its slots with B, and moves that group's Pokémon one at a time.
- A Pokémon HOME refuses alone is put back the same way and stays in HOME, like a `🚫` one,
  through the checks and the return; the log names it by slot ("HOME refuses slot 5 alone ..."
  and "HOME box 67: HOME refused slots 5; they stay ...").
- A refusal stops the run, HOME open and unsaved, only if it stays after 3 presses of A or the
  refused group or Pokémon is not back in its slots after B.
- The refusal is read by its Traditional Chinese text (無法): with HOME in another language it
  is taken for the '?' warning, answered with A and dropped again, and the run stops only by the
  warning's limits above.
- A save that shows neither the saved banner nor HOME's main menu within 90 s stops the run with
  HOME open: unsaved if the saving banner never showed, otherwise whether it saved is unknown.
- To resume, close Pokémon HOME from the Switch HOME menu (discarding the unsaved moves) and run
  the program again with the same `home_start` and `box_count`, or with `home_boxes` cut to the
  failed range and the ones after it.
- A pair whose HOME box is empty and whose game box holds Pokémon was deposited and saved by the
  stopped run: it is skipped, and the rest are deposited as usual. So is a pair whose HOME box
  holds only `🚫` Pokémon, none in a slot the game box holds.
- A pair whose HOME box kept a Pokémon HOME refused, which shows no mark, reads as a box half
  returned instead and stops the rerun: finish that pair by hand.
- When every pair was skipped, the program does not save or reopen the game first and starts
  returning the boxes at once. A run that stopped after its second save left everything back in
  HOME and needs no resume.
- With `keep_in_game=true` a stopped run resumes the same way (close Pokémon HOME, run again with
  the same options): a pair already in the game is skipped as done, the rest are deposited, and
  HOME saves once. When every pair was skipped, the run closes HOME without saving and succeeds,
  so running it again after it finished moves nothing.
- The run folder keeps the log, the wire log, and `failure.png`, the last frame of a failed run.

## Known limits

- Runs one attempt with no retry: a failed transfer leaves Pokémon HOME open for inspection.
- Assumes Scarlet/Violet exposes all 32 PC boxes (`1/32` through `32/32`) in Pokémon HOME.

## How it works

`Sv_dex_sync_series.Dex_sync_runs` runs the single checkpoint in its own daemon and run folder
with the watch page. `Sv_dex_sync.Dex_sync_game` parses `--options` (`game`, `home_start`,
`box_count`, `home_boxes`, `keep_in_game`) into ranges and invokes
`Pokemon_home.Box_sync_session`, which opens HOME once, runs `Pokemon_home.Box_sync.run_ranges`
and closes HOME.

`Pokemon_home.Box_sync_session` opens Pokémon HOME on Scarlet or Violet (`Home_launch`). For each
range, `Pokemon_home.Box_sync` switches to Green Multi-Select mode (`Box_view.multi_select`), moves
each 6x5 box into game boxes `32` downwards, saves (`Home_bank.save`), reopens the same game from
HOME's main menu (`Home_launch.open_game_from_menu`), returns every box to its original HOME slot
and saves again. The session closes Pokémon HOME once, after the last range.

With `keep_in_game` (`Box_sync.Keep_in_game`) the range ends at the first save, on HOME's main
menu, and the session closes HOME there.

The cursor's columns form a ring: HOME's six, then the game's six, wrapping both ways, so from the
game's first column one Left reaches HOME's last. After a drop HOME leaves the cursor on the
dropped group's first Pokémon.

The program reads the cursor there and pages the box it is on to the next pair (the game's on
deposit, HOME's on return). It walks the fewest presses to the nearer top corner of the other box
(`Cursor_route.plan`: usually one Left), pages that box and selects it whole from that corner (A,
Right or Left 5 times, Down 4 times, A).

A box with `🚫` or shield Pokémon (`No_entry_mark`, read on each slot before the deposit) moves in
part (`Pokemon_home.Partial_box`): the slots that go are cut into rectangles that hold no marked slot,
per row the runs of columns between marks, and rows with the same runs joined. One mark in the middle
of a box makes 4 groups.

Each group is selected from its top left (A, Right, Down, A),
carried across with Right or Left 6 times and dropped on the same slots. The return reads which
HOME slots still hold Pokémon and cuts the same groups around them. After the last group the cursor
goes up to the box's first row before both boxes are read slot by slot: the hovered Pokémon's name
and the cursor's arrow cover the slot above it, which would read as a Pokémon.

The held box goes across with Right 6 times on deposit and Left 6 times on return. Each box takes
21 presses where it took 26 or more.

After each drop it waits for whichever comes first: the drop's end state (the box it came from
empty, the other holding Pokémon) or HOME's message box (`Home_menus.message_box`: the white
bottom banner with the teal ▼ at its right end, whatever the language).

Any message box but HOME's refusal (HOME's "?" warning shows at the drop A) gets one A; a group
still held after it is dropped again with A, up to 3 drops (`Home_message.settle_drop`), and then
the program checks that the boxes moved.

HOME's refusal (a Pokémon the game can't take) shows in the same message box and is told apart by
its Traditional Chinese text; A answers it and leaves the group held, B puts the group back where
it was, and the group's Pokémon go again one at a time, each selected alone
(`Pokemon_home.Group_move`). A whole box HOME refuses goes the same way; the checks after it are
the partial path's, with the refused slots counted as staying.

While saving, `Home_bank.save` waits up to 90 s for the saved banner or HOME's main menu, and
answers a message box with one A every 3 s at most. On console A the "?" warning came up at the
save as a dialog over the save prompt, and the save's own A answered it.
