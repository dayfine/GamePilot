# Sword/Shield waypoint maps

Each `<area>.json` here is a waypoint graph of one Galar area, traced from a
top-down reference image: named nodes at pixel positions, and the edges a walk
may take between them (`docs/design/Waypoint-Graph-Maps.md`). The decoder and
route compiler live in `src/pokemon/navigation/waypoint/`. An autostory plan
walks a route with a `walk_route` event (`{"map": "<area>", "from": ..., "to": ...}`),
and `Route_maps` loads `maps/<area>.json` by name, so a new file needs no
registration.

Even when a plan doesn't use `walk_route`, read the map before writing timed
legs for a new area. It tells you which way the roads run and where the loops
and dead ends are, and saves rounds of probing on the console.

## Where to find a reference map

1. **Bulbapedia's official-guidebook maps (best).** Most areas have a north-up
   guidebook map, `File:<Area>_SwSh.png` (e.g. `Turffield_SwSh.png`,
   `Galar_Route_4_SwSh.png`; routes carry the `Galar_` prefix). Bulbapedia and `archives.bulbagarden.net` answer scripts
   with a Cloudflare 403. The Wayback Machine serves the same file (it rate-limits with 429 after a few calls; back off and retry; if the full file was never archived, a `thumb/.../<N>px-<file>` copy may be):

   ```sh
   F=Turffield_SwSh.png
   H=$(printf %s "$F" | md5)          # md5sum on Linux
   curl -sL -o "$F" "https://web.archive.org/web/2024id_/https://archives.bulbagarden.net/media/upload/${H:0:1}/${H:0:2}/$F"
   file "$F"                          # must say PNG image data, not HTML
   ```

   The upload folders are the first one and two hex digits of the md5 of the
   file name, written with underscores.

2. **Game8 schematics (topology only).** Game8's area pages carry a schematic of
   about 440 px. Its `<img>` has the area's name as `alt` and the URL in
   `data-src`; replace `/show` with `/original` for the full image. It shows how
   the roads connect, but its distances are not to scale.

3. Serebii's "pokearth" images are in-game screenshots, not maps.

Keep the image out of the repo. `reference_source` cites where it came from,
as a public URL or a guidebook page, never a local path, so the next person
can fetch it again.

## Walking a new area with the map

Probing a new area without knowing where you are on its map goes in circles: the
camera turns as the player walks, so pushing the stick up-screen is not north, and
different corners look alike. Glimwood Tangle cost about an hour of blind probing this
way; with the steps below the same walk, from the entrance to Ballonlea, took about
15 minutes. Do them in order:

1. **Read the map.** Fetch it (above), then mark on a copy:
   - the roads: the mauve-grey band. A colour rule finds most of it (red and blue
     at least 0.8 of green, and not white glow). Pieces are lost under bright
     glows and are cut where a log or trunk is drawn over the road.
   - the ledges: short brown bars across a road. You can only jump down one, so a
     route never climbs through it.
   - where logs and arches cross a road. In the top-down art the road runs on under
     the log: join the two cut ends, even when they don't line up straight, and
     check the join on the console.
2. **Pin the start.** Reset to the save and find it on the map from its frame:
   mushrooms, item balls, trunks, arches. Send the pinned map before you move.
3. **Number the route.** Draw it on the map along the roads as points 0..N
   (leg k runs from point k to k+1).
4. **One short leg at a time.** Push the stick for 1-2 s, then take a frame, and say
   which point you are at before the next leg. Choose the stick from the frame,
   not from the map's compass. A frame that hasn't changed means you are blocked:
   go round the rock or mound on the open side instead of pushing harder. If you
   can't place yourself, reset to the save; don't keep probing.
5. **Write the legs down** as you go (stick, hold time, the landmark at the end),
   then turn them into the checkpoint's walks, each ending on something a run can
   check (`fade_black`, `dialog`, `wall`, `area`), not `done` alone.

## Tracing a map into JSON

Open the image in any viewer that shows pixel coordinates (x east, y south) and
write:

```json
{
  "format": "gamepilot-waypoint-map/1",
  "game": "swsh",
  "area": "turffield",
  "units_per_sec": 50.0,
  "camera_yaw_deg": 0.0,
  "reference_source": "Bulbapedia File:Turffield_SwSh.png (official guidebook, 1145x597, north-up)",
  "nodes": {
    "route4_entrance": { "pos": [450, 590], "kind": "door" },
    "town_sign":       { "pos": [180, 330], "kind": "landmark" }
  },
  "edges": [
    { "from": "route4_entrance", "to": "town_sign", "stop": "wall", "wall_slide": "left" }
  ]
}
```

- **`nodes`:** places a walk can start or stop at.
  - `pos` is in image pixels.
  - `kind` is a label (spawn, door, corner, cutscene, trainer, landmark) that
    only colours the plot.
  - Pick nodes the player can be sure to reach: a wall, a door, a fence
    corner, a sign.
- **`edges`:** straight walks.
  - Heading: `atan2(dx, -dy)` in degrees clockwise from north, minus
    `camera_yaw_deg` (the edge's, else the map's), ±12° for `wall_slide`
    `left`/`right`. `heading_override` replaces the whole computation.
  - Duration: `distance / units_per_sec`, times `duration_scale`.
  - `stop`: one of `time`, `wall`, `dialog`, `door`, `trainer_pan`. Every stop
    except `time` gets a 1.5× safety cap.
  - `grass: true` marks a stretch with wild encounters.
  - Edges are walkable both ways unless `reversible` is `false`. A `reverse`
    object overrides stop, slide, yaw, scale or heading for the way back; a
    wall slide flips on its own.
- **`camera_yaw_deg`:** SwSh's camera turns along some paths. Split a turning
  path into short edges, each with its own measured `camera_yaw_deg`.

### Calibrating speed

`units_per_sec` turns pixels into milliseconds. The values in today's maps
were set by hand and never measured. 01.10's hand timings, for one, disagree
with `wedgehurst.json`. To measure a map's speed:

1. Walk one steady leg between two nodes whose end you can see (a wall stall
   or a door fade).
2. Read the time from stick-down to the stall in the run's frames or
   `wire.jsonl`.
3. `units_per_sec` = the pixel distance between the two nodes ÷ that time in
   seconds.
4. Check the heading the same way, fix it with `camera_yaw_deg`, then
   recheck with a `time` leg.

## Testing a map

`test/test_swsh_maps.ml` decodes every map in this folder and checks its
routes (`test/dune` picks up every map file on its own). Add a
`test_<area>_routes` modelled on `test_wedgehurst_routes`:

- `load_map`, then `compile_route ~from_node ~to_node` for each route a plan
  walks;
- check each leg's quadrant (`is_north`, `is_east`, `is_south`, `is_west`),
  its `stop` and `grass`;
- `assert_svg_valid ~route map` renders the map and route with
  `Svg_plot.render`.

Then add it to `suite` and run:

```sh
cd src && opam exec -- dune test games/pokemon/swsh/maps
```

To check the tracing by eye, render the SVG with `Pokemon_waypoint.Svg_plot.render`.
Then set its `viewBox` to `0 0 W H` and put the reference image behind it with
`<image href="ref.png" x="0" y="0" width="W" height="H"/>`. Node positions are
already in image pixels, so the two line up. Finally, walk one route on the
console before a plan relies on the map.

## Limits of `walk_route` today

- A route over a `grass: true` edge is refused, a battle during a leg fails
  the walk, and there is no sidestep recovery. Grass and scenes stay with
  `walk_clearing_battles` legs. Use the map to plan those legs.
- After a `dialog`, `door` or `trainer_pan` stop the next leg starts at once.
  Make such a stop the last leg of its event, and put a `mash_until_overworld`
  event after it.
- `from` must be a place an earlier event ended at by something it saw (a
  wall stall, a door fade), not by timing alone.
