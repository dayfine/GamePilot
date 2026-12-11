# Delete Save Data

Deletes one game's save data on the Nintendo Switch from System Settings and returns to the Switch
HOME menu. Unlike `gamepilot ctl delete-save`, this program confirms the Caution screen unattended
for use in automated sequences (for example, resetting Legends: Z-A after banking gifts in Pokémon
HOME).

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- The console may be on Switch HOME or inside a running game; any running game is closed first.
- The target game's icon must be registered in `Program_registry` (`delete_save_icons`).
- The Switch's capture must be the whole 1920x1080 picture (`--viewport native`, from the registry).

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | plza \| scarlet \| shield \| firered | required | the game whose save data is deleted (by its delete-save icon key) |
<!-- /generated -->

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run switch.delete-save --from 01-delete-save --to 01-delete-save --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-delete-save | Delete the game's save data from System Settings and return to HOME |

<!-- plans: 37416bb57983 -->
<!-- /generated -->

1. Closes any running game and navigates Switch HOME → System Settings → Data Management → Delete
   Save Data.
2. Opens each row of the save data list (up to 6 rows) until the target game's icon matches.
3. If the game is found, opens **Delete Save Data for \<user\>**, waits for the red **Delete Save
   Data** button to become active, selects and presses it, confirms **OK** on the success popup,
   and returns to Switch HOME.
4. If the game is not among the first 6 rows (no save data exists), presses HOME and passes cleanly.

## When it stops

- Not on a native 1920x1080 capture (`--viewport native`): refused before pressing anything.
- Missing or unknown `--options game=GAME`: refused before pressing anything.
- Unexpected screen (no game page after A, red button stayed greyed, or no success popup after
  confirming): fails with `delete_save_failed`.

## How it works

`Switch_delete_save.Delete_save_game` loads `01-delete-save.plan.json` and runs
`Switch.Delete_save.delete`, wired into `Switch_delete_save_series.Delete_save_runs` over
`Live_run.Switch_series`.
