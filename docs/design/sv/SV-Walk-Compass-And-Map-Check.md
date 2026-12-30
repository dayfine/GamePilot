# SV walks: destination compass and map check

Status: accepted (#880); the map reader (#881) and the map check (#884) in review. Two safeguards
for SV AutoStory's closed-loop waypoint walks (`Map_walk`,
[Waypoint-Movement.md](/docs/design/Waypoint-Movement.md)), from the user's direction: set a destination and use
it as the high-level direction (the walk's heading stays within 90 degrees of it), and open the map
to check the player's position.

## Why

A walk finds the player by matching the overworld minimap against a north-up reference map
(`Sv_readers.Minimap_position`). Where the ground has no features, as in the Asado Desert (02.31),
the match fails, and the walk goes on from heading times time for two estimates in a row
(`Dead_reckoning`, "estimate 1 of 2"). A wrong estimate aims the next hold wrong and nothing
notices until the walk ends far off or runs out of estimates (`map_pin_not_read`). The fork never
dead-reckons: it places a map marker and walks toward it (`realign_player` with
`REALIGN_NEW_MARKER`, `overworld_navigation`, Programs/AutoStory/PokemonSV_AutoStoryTools.cpp).

## 1. Map check: the player's position from the map screen

Y opens the map with its cursor on the player, as the fork's `open_map_from_overworld`
(Programs/PokemonSV_MenuNavigation.cpp) leaves it; the fixed (north-up) view is kept or clicked
back (`Sv_readers.Map_screen`, as `Overworld_menu.unlock_minimap` does); one ZR gives the closest
zoom, the fork's `REALIGN_NEW_MARKER` zoom. At that zoom the map is the reference map's artwork at
1/0.462 of its scale (dev/maps/README.md), and the cursor's ring is centred at (959, 539) on every
capture, where the fork's `confirm_cursor_centered_on_pokecenter` box is centred too.

A new reader, `Sv_readers.Map_position`, takes `core.gray_pixels@1` over the map's window inside
the stitch's (x 400 to 1630, y 310 to 790: clear of the zoom pill, the left column, the area's
name and the toast), scales it by 0.462, leaves the cursor out, and runs the minimap reader's
coarse-to-fine NCC against the same reference near where the walk thinks it is. The match's
place plus the cursor's offset is the player. A prototype on the map-capture tiles scores 0.96 to
0.99 on the Asado Desert's own tiles, 0.95 to 0.98 on tiles of another session against West
Province's map, the next peak 0.83 at most (the same peak's shoulder, 21 px off), and 0.52 at most
where the window leaves the map. The window holds far more ground than the minimap's ring, so the
desert's rock outlines are enough. Not in the fork, which never reads the player's place on the
map; PLZA's `Map_walk` reads its pin from the full map in the same spirit.

The check (`Map_check`, in the program's library, with its own `game_steps`): Y, the map within
10 s (else `map_failed`, as `fly` fails), the fixed view, ZR twice (840 ms each), up to three reads of
consecutive frames, then B back to the overworld (`Overworld_menu.back_to_overworld`). A read
stands at 0.7 or over, at 0.45 or over anywhere in the searched window, or at 0.40 or over within
30 px of the hint; with none, the check is `map_position_not_read`. ZR is pressed twice because the
map opens zoomed out and a ZR pressed while it is still opening is lost; the zoom stops at its
closest, so the second press costs only its wait. The window's 0.45 sits under a cave's reads of
the right place (0.45 to 0.55 on its plain map).

It is always on, with no plan field: it runs only where a walk would otherwise drift or fail.
`Map_walk` calls it (a) when the estimates run out, where it fails with `map_pin_not_read` today;
(b) when the compass below disagrees; (c) for a first read that misses with no plan start. At
most two checks per waypoint, then `map_pin_not_read` as today. A replayed wire log of a walk that
failed before diverges at the first Y; logs of walks that passed replay unchanged.

## 2. Destination compass

Placing the marker. On the open map, the cursor starts on the player and the view scrolls under
it, so `Map_position` reads the cursor's place as it moves: push the left stick toward the marker's
point, read, correct until within 6 px (the cursor snaps to places it passes, so a closed loop
beats the fork's one timed push), then A for the place menu (`Sv_readers.Map_place_menu`) and A
on its destination row, as the fork's two A presses. The marker is placed in the same map visit as
a check, so a walk with a compass opens the map once at its start: that visit's read is also the
walk's first position.

Reading its bearing. The fork's `DestinationMarkerDetector::detect_all_yellow`
(Inference/Map/PokemonSV_DestinationMarkerDetector.cpp) finds the marker on the minimap (box 0.815,
0.645, 0.180, 0.320; ink 180..255, 100..190, 0..70; 150 px at least; its template's RMSD 60 at
most), and `detect_all` the orange marker elsewhere. A new reader, `Sv_readers.Minimap_marker`,
ports it through `core.find@1` and turns the blob's angle about the radar's centre (1740, 899) and
the camera's heading (`Radar_north`) into a compass bearing. Where it differs: the fork only asks
whether the marker shows (`confirm_marker_present`). If the marker does not show on the minimap
when far away, the fallback is the fork's `REALIGN_OLD_MARKER`: open and close the map (the player
turns to the marker), L (the camera swings behind), then `Radar_north` reads the bearing; that
costs about 4 s, so only once per waypoint.

The check. Before each hold, the hold's heading must lie within 90 degrees of the marker's bearing.
A hold outside it means the walk's position is wrong: a map check, then the heading again from the
map's read. If that heading is still outside, the route turns away from the marker there; the walk
trusts the map, logs it, and skips the compass until the next waypoint. A compass that does not
read is logged and skipped (it is a guard, not a requirement).

Opting in. A walk's args gain `"compass": [x, y]`, the marker's point on the route's map, usually
its goal or the far end of a straight stretch (a route that doubles back needs the marker before
the bend). Walks without it behave as today, apart from the map check.

## Readers and their tests

Both readers are pure, over probe results, and tested on fixtures cut from console captures, each
test naming its capture:

- `Map_position`: map windows from the map-capture tiles (`sv_map_capture.py`), Asado Desert and
  West Province (Area One), scaled to 0.462 and kept small (PGM, about 130 KB each) with a crop of
  the reference around them. Tests: the read lands on the tile's place within 2 px; another
  session's tile reads too; a tile of another area scores under 0.7; gain 0.9 and 1.1, offset 12
  up and down, 10% toward mid-grey and noise of 8 levels keep the read within 2 px, with each
  score printed against 0.7 (the headroom report). NCC ignores gain and offset, so those mostly
  test clipping.
- `Minimap_marker`: needs console frames with a marker set (none captured yet): near, far,
  under the radar's beam, and the story's objective marker beside it, which it must not take. The
  usual `.probes.jsonl` fixtures, shifted by `shift_frame.py`, with the colour ranges' headroom.

## Pieces, in order

1. This note.
2. `Sv_readers.Map_position` with its fixtures (on main; no console needed to merge).
3. `Map_check` in the AutoStory library, tested with fake `game_steps` (on main).
4. `Map_walk` calls the check where it would fail or after a miss (on the walk stack, after
   `sv/walk-resume-cap`).
5. `Sv_readers.Minimap_marker`, once frames with a marker are captured.
6. Marker placement (the closed-loop cursor and the place menu's row).
7. The plan's `compass` and the per-hold check (a format change: structural).

Console tests: 2 and 3 on a map opened at known spots (the Asado Desert and somewhere the minimap
reads, to compare both reads); 4 on 02.31's desert legs; 5 and 6 by placing markers at known
points and turning the camera; 7 on 02.31 with the compass at its goal.

## Questions for the user

- The check compares the hold's heading with the marker's bearing, as asked. Comparing the bearing
  the walk expects from its position with the one read is the other way; it misses small position
  errors when the marker is far, so this note does not use it.
- The map check is always on and the compass opt-in. Recommended, since the check only replaces a
  failure or a drift; the compass places a marker, which stays in the save.
- Bearing from the minimap's marker (free) first, the fork's L realign (4 s) as fallback, to be
  settled on the first frames with a marker.
