# SV reference maps

`Sv_readers.Minimap_position` (PR #648) finds the player by matching the overworld minimap
against a north-up reference map, a binary PGM in `src/games/pokemon/sv/assets/maps/`. These two
scripts make one from the in-game map:

- `sv_map_capture.py` drives the console through `gamepilot ctl` and shoots a grid of
  overlapping map tiles;
- `sv_map_stitch.py` registers the tiles and writes the PGM.

Both need Python 3; the stitch also needs numpy and OpenCV (`cv2`). `test_sv_map_stitch.py`
stitches synthetic tiles cut from `mesagoza_cortondo.pgm` (`python3 -m unittest
dev/maps/test_sv_map_stitch.py`).

## Scale and gray

- The minimap shows the closest-zoom map's artwork at **0.462x** (one `ZR` press from the
  map's opening zoom; the zoom pill full). A reference map is that map at 0.462x of a 1080p
  capture: one reference pixel is one minimap pixel. The stitch's `--scale` defaults to it.
- Gray is OpenCV's `BGR2GRAY` (BT.601), as the daemon's `core.gray_pixels@1` probe computes it.
- The map must be in the fixed view (north up). The rotating view's footer shows "Rotate Map";
  the right stick's click toggles it.
- A tile is the map's window in the shot, `x 290..1630, y 240..835` of 1080p (inset from the
  panel, where markers for off-screen places sit on the edge). The zoom pill, the left icon
  column, the area name at the top, the centre cursor and the view's toast are left out
  (`MASKS` in the stitch; `--mask X,Y,W,H` adds more). Each mosaic pixel is the median of the
  tiles that see it, so moving Pokémon icons mostly vanish; the player's own marker stays.
  Pixels no tile sees are filled with the mosaic's mean.

## On the console

Only one program drives a console at a time: stop any run and take the console first.

1. In the overworld, `Y` opens the map. If its footer shows "Rotate Map", click the right
   stick (`ctl press RSTICK`) for the fixed view.
2. `ZR` until the zoom pill is full (closest zoom).
3. Move the cursor (left stick) to the **south-west corner** of the area, one screen beyond it
   west and south: the left column and the zoom pill hide the first tile's west edge.
4. Calibrate the pan once per session (the pan speed is per hold, not per pixel):

   ```sh
   python3 dev/maps/sv_map_capture.py --port PORT --cols 2 --rows 2 --pan-ms 300 \
       --out "$TILES/calib"
   python3 dev/maps/sv_map_stitch.py "$TILES/calib" --out "$TILES/calib.pgm"
   ```

   The `pair 0-1` line's shift is the east pan of 300 ms in native px, `pair 1-2` the north
   one. Pick `--pan-ms` for about 600 px east (45% of the window's 1340) and `--row-pan-ms`
   for about 280 px north (half the window's 595). Then pan back to the corner.
5. Capture the grid (cols east, rows north):

   ```sh
   GAMEPILOT_CMD=src/_build/default/bin/gamepilot.exe \
   python3 dev/maps/sv_map_capture.py --port PORT --cols C --rows R \
       --pan-ms MS --row-pan-ms MS --out "$TILES/<area>"
   ```

   It writes `capture.ctl` and `grid.json` into the folder and runs
   `gamepilot ctl --port PORT --owner sv-map-capture run capture.ctl`; `--dry-run` only writes
   them. Each tile takes the pan plus `--settle-ms` (800). Look at a tile or two (640x360) to
   check the map stayed open and north up.

The map's cursor snaps to fly points and places it passes near, so a pan can come up short or
long; the stitch measures every pan, and stops naming the pair when one does not register.

## Stitch and check

```sh
python3 dev/maps/sv_map_stitch.py "$TILES/<area>" --out src/games/pokemon/sv/assets/maps/<area>.pgm \
    --preview "$TILES/<area>-preview.png" --compare src/games/pokemon/sv/assets/maps/<neighbour>.pgm
```

It prints every neighbour pair's shift, NCC (0.9 and up on real overlaps) and least-squares
residual, each grid square's loop closure (the sum of its four shifts, ideally under 2 px), the
size and the share of pixels seen. Pairs with residuals over `--max-residual` (4 px) are
dropped and named. The preview leaves unseen pixels black.

`--compare REF.pgm` finds the new map on an existing reference that overlaps it and prints the
offset and the overlap's NCC: above 0.9 means the scale and gray match. On console, the reader
on a live minimap over the new map should score as on the others (0.55 to 0.87 on clean
overworld frames).

## Ride routes from the colour map

`sv_route_plan.py` turns a colour mosaic of the map tiles, on the same pixel grid as the gray
reference (the stitch itself writes gray only), into ride checkpoints: a least-cost path between two
map points, cut into road-centreline points at
most 25 px apart (a leg that would leave the road, cutting a corner or a curve, is split where it
leaves it, so each straight leg stays at least 3 px inside a road that wide) and split into plans of at most `--max-ride-s` (50 s) of ride at 13.3 px/s,
each ending on a road point and numbered up from `--id-prefix`.

```sh
python3 dev/maps/sv_route_plan.py <area>-colour.png --from 1197,1268 --to 612,930 \
    --map west_province_one --id-prefix 02.18 --slug ride \
    --out-dir /tmp/plans --preview /tmp/route.png
```

Each pixel is classed by its nearest palette colour (`PALETTE`), measured on West Province (Area
One): the tan road is cheapest (cheaper on its centreline), grass and town ground cost 15 times
more, brown (cliffs and steep slopes) 100 times, and water and black block. Bridges are grey over
water and stay open, and so does a tan bridge wider than a road (tan with water on both sides
within 13 px), with the plazas at its ends. Farm fields are tan too but fenced: tan wider than a road (a disc of radius
6 px fits) blocks, while thin roads that touch a field stay. South Province's main road
(Mesagoza east to Artazon) is paler than the tan open ground there, which reads as fields: that
pale road (`pale_road`, only within 15 of its colour, so beaches stay tan) rides as road and is
never a field, and a pale blob wider than a road rides as open ground. In towns the streets ride like the road: Porto
Marinada's light teal (lighter and greener than any water) and the lavender paving of plazas,
docks and Cascarrafa; roofs, buildings and canals block, and trees and the dark walls along
streets cost as much as cliffs. Desert sand and town yards are yellower than the road and cost
as much as grass. A new area may need its palette
checked: look at the preview (fields tinted red, one colour per part) before using the plans.

From 02.25 on (Bombirdier's win unlocks swim) `--swim` makes water passable: the ride swims where
it meets water, at a guessed 9.3 px/s until measured. Water within 40 px of land costs grass's
cost scaled by the slower swim; open water beyond that (tinted dark blue in the preview), where the
minimap's ring sees little but water and its reads may go wrong, costs three times as much. Times,
part splits and `--table` count swum px at the swim's speed, and points on water are named
`water_NN`. On the stitched maps so far it saves next to nothing once Mesagoza's bridges ride:
keep it for places only water reaches.

Towns (Artazon, for one) have levels, walls, terraces and stairs the colour map cannot show, so a
route through one stops at a wall on the console. `--avoid X,Y,RX[,RY]` (repeatable, in the map's
px; a circle when `RY` is left out) blocks an ellipse over such a town, and the ride goes round
it: the start and goal must lie outside, the preview hatches it dark grey, and each plan's
`metadata.source` lists the `--avoid` flags it was planned with. Use it to ride past a town; for a
way inside one, prefer the fork's legs or a recorded hand route.

The plans are drafts, as 02.18 to 02.20 were made by hand: one `walk` event `by: ride`, points
named `road_NN`, `bridge_NN` (radius 6), `water_NN` or `off_road_NN`, and the last one `goal`. Rename them,
write the `why` and `notes`, and choose split points that make good checkpoint ends (the tool
only evens the parts out in time). `--table PLACES.json` (`{"name": [x, y], ...}`) prints the
ride time in seconds between every pair of places, to choose which flypoints to unlock in what
order. `python3 -m unittest dev/maps/test_sv_route_plan.py` plans on a synthetic map with a
fenced field, a river with a bridge and a cliff crossed by a road, swims to an island and rides
round an `--avoid` circle; on a
crop of the Mesagoza east to Artazon map (`testdata/sv_artazon_road.png`) it rides the pale road
the console rode to South Province (Area Three)'s Pokecenter.

Then shorten the route to its shape: `sv_route_legs.py PLAN.json EVENT_ID --colour <area>-colour.png
--write` keeps only the points the road's bends need (Douglas-Peucker, every dropped point within
2 px of the shorter path, inside the planner's 3 px road margin), checks each remaining leg stays on
the road pixels, and writes the route as `{"name", "radius", "from": [x, y], "offsets": [[dx, dy],
...]}`, which the walk reads as the waypoints `name_01`, `name_02`, ... (05.04's 56 points are 20).
`python3 -m unittest dev/maps/test_sv_route_legs.py` tests it.

## A small area's plane from run frames

Where the route planner can't see the ground (a pit, a Titan arena, a town corner, a ledge),
`sv_area_plane.py` rebuilds a top-down plane from a run's or a hand drive's frames, so legs can
be checked against what the camera saw before they run. It needs numpy and OpenCV.

- `track RUN_DIR --map PGM --around X,Y` reads each frame's pose: the heading from the
  minimap's N arc, the position by matching the minimap ring on the reference PGM (as
  `minimap_position.ml` does), with a speed-limited Viterbi pass over each frame's best peaks,
  since one frame's best is often wrong near icons.
- `plane --map PGM --box X0,Y0,X1,Y1` draws the map crop scaled up with a 10 px grid, named
  points, the track, view cones at chosen frames and candidate legs with their heading and
  length.
- `pairs RUN_DIR ...` puts each chosen frame beside the plane centred on its pose: a landmark
  in the frame should sit on the same side of the cone.

The script's docstring has the full flags. 05.13 to 05.15's Orthworm legs were drawn this way
on `east_province_three`.

## A route from minimaps alone

Where no reference map covers the ground (open water, sand, a stretch never stitched),
`sv_minimap_route.py` places frames against each other by their minimaps: each minimap is turned
north-up by its N arc and its land is matched on an earlier frame's. It needs numpy and OpenCV,
and reuses `sv_area_plane.py`'s N arc.

- `offset FRAME_A FRAME_B` prints where B's player stands from A's, as a compass heading and
  distance in 1080p minimap px: a target seen in a hand drive becomes a leg this way.
- `track FRAMES...` places each frame from the first.
- `legs RUN_DIR` pairs the run's stick holds (`wire.jsonl`, or its `.gz`) with the track, each
  with its heading, distance and speed, and marks a hold that moved nothing as blocked.
- `explain RUN_DIR --target X,Y` says, for a run that missed a target, when the track came
  closest and whether the heading or the duration was off.

The script's docstring has the full flags.
