# Waypoint & Anchor Graph Maps for 3D Switch Games (2026-12-03)

Status: **design only, nothing built**. Proposes a minimal topological map format
(`gamepilot-waypoint-map/1`) and pure OCaml compiler for 3D Switch games (SwSh, SV, PLZA) that
lack a coordinate reader, turning named landmark-to-landmark routes into timed and
`core.motion_flow@1`-guarded stick legs.

## 1. Problem and goals

3D Switch games have no RAM coordinate reader, and many areas (SwSh routes and towns, indoor
stretches, and unmapped corridors) have no minimap or map-pin reader either. That leaves a gap
between GamePilot's two existing navigation models:

- **Tile grids (`src/pokemon/navigation/grid/`):** require exact tile coordinates and collision maps.
- **Map-pin waypoint walks ([Waypoint-Movement.md](Waypoint-Movement.md)):** require reading the
  player's pin on an in-game map (e.g. PLZA Wild Zone 1).

Without either, plans fall back to hand-tuned `[angle_deg, walk_ms]` arrays (`Engine_rules.Stick_leg`).
Hand-tuning angles from 3D camera perspectives is slow, drifts under wild-battle interruptions, and
is **not reversible** — walking back down Galar Route 2 into Wedgehurst repeats all the work.

**Goal:** a small, human-authored JSON graph per area that captures only its **topological shape**
(landmarks, corners, corridors, walls, grass hazards) so one map compiles both forward and reverse
routes into stick legs paired with `core.motion_flow@1` ([Motion-Flow-Probe.md](Motion-Flow-Probe.md),
#707).

**Overarching principle:** the dev loop should be **self-correcting** with minimal agent
involvement, completing as much of the route autonomously as possible, while emitting rich
**signal, feedback, and trace** on every edge so that when an agent does need to step in, its fix
is focused and one-shot rather than blind trial-and-error.

### Non-goals

- Full 3D collision meshes or pixel-exact coordinates.
- Replacing FRLG/BDSP tile grids or PLZA/SV minimap steering where a position reader exists.
- Runtime dynamic obstacle avoidance (handled by `Screen_walk` + `src/base/motion_flow`).

## 2. Data model (`gamepilot-waypoint-map/1`)

### Area metadata

| Field | Type | Default | Meaning |
|---|---|---|---|
| `format` | string | *(required)* | `"gamepilot-waypoint-map/1"` |
| `game` | string | *(required)* | Game id (`"swsh"`, `"sv"`, `"plza"`) |
| `area` | string | *(required)* | Area id (`"galar_route_2"`, `"wedgehurst"`) |
| `units_per_sec` | float | *(required)* | Single calibration scalar: map units travelled per second at normal walk/run speed (`> 0`) |
| `camera_yaw_deg` | float | `0.0` | Default camera yaw clockwise from north (`0.0` = north-up, matching `Stick_tilt.toward`) |
| `reference_source` | string | *(optional)* | Short note citing the schematic or guidebook map traced (never a local/home path) |

### Nodes

Keyed by landmark id (matching `gamepilot-places/1` naming style, e.g. `wedgehurst_bridge`,
`leon_pokeballs`, `youngster_jake`, `magnolia_yard`):

- `pos`: `[x, y]` in arbitrary map units, traced directly from a top-down map image using
  **image coordinates** (`x` increases right/east, `y` increases down/south).
- `kind`: `"spawn" | "door" | "corner" | "cutscene" | "trainer" | "landmark"`.

### Edges

Each edge connects two nodes in the same area:

| Field | Type | Default | Meaning |
|---|---|---|---|
| `from`, `to` | string | *(required)* | Endpoint node ids |
| `reversible` | bool | `true` | Whether the compiler may traverse `to -> from` |
| `stop` | string | `"time"` | How the leg terminates: `"wall" \| "dialog" \| "door" \| "trainer_pan" \| "time"` |
| `wall_slide` | string | `"none"` | `"left" \| "right" \| "none"` — bias heading into a fence/hedge/cliff so `motion_flow` stalls cleanly at the corner instead of drifting into open space |
| `grass` | bool | `false` | Tall grass / wild-encounter hazard; compiles to `Walk_clearing_battles` |
| `camera_yaw_deg` | float | *(area default)* | Per-edge camera yaw override for angled camera rails |
| `duration_scale` | float | `1.0` | Multiplier for slopes, mud, stairs, or short-step zones |
| `heading_override` | float | *(none)* | Explicit stick heading in degrees, bypassing `(dx, dy)` when a camera rail bends sharply |
| `reverse` | object | *(none)* | Optional overrides (`stop`, `wall_slide`, `camera_yaw_deg`, `duration_scale`, `heading_override`) when traversing `to -> from`. If `reverse.wall_slide` is omitted, `left` and `right` **flip automatically** so the player hugs the same physical boundary on the way back. |

### Concrete example: Galar Route 2

One compact graph compiles both `leon_pokeballs -> magnolia_yard` (outbound to Professor Magnolia's
house) and `magnolia_yard -> wedgehurst_bridge` (return toward Wedgehurst):

```json
{
  "format": "gamepilot-waypoint-map/1",
  "game": "swsh",
  "area": "galar_route_2",
  "units_per_sec": 42.0,
  "camera_yaw_deg": 0.0,
  "reference_source": "Galar Route 2 top-down schematic (north-up)",
  "nodes": {
    "wedgehurst_bridge": { "pos": [100, 420], "kind": "door" },
    "leon_pokeballs":    { "pos": [100, 340], "kind": "cutscene" },
    "lower_hedge_bend":  { "pos": [105, 250], "kind": "corner" },
    "youngster_jake":    { "pos": [165, 220], "kind": "trainer" },
    "upper_fence_corner":{ "pos": [165, 130], "kind": "corner" },
    "magnolia_yard":     { "pos": [210, 115], "kind": "landmark" }
  },
  "edges": [
    { "from": "wedgehurst_bridge", "to": "leon_pokeballs", "stop": "dialog",
      "reverse": { "stop": "door" } },
    { "from": "leon_pokeballs", "to": "lower_hedge_bend", "wall_slide": "left",
      "stop": "wall", "grass": true },
    { "from": "lower_hedge_bend", "to": "youngster_jake", "stop": "trainer_pan",
      "reverse": { "stop": "wall", "wall_slide": "right" } },
    { "from": "youngster_jake", "to": "upper_fence_corner", "wall_slide": "right",
      "stop": "wall", "grass": true },
    { "from": "upper_fence_corner", "to": "magnolia_yard", "stop": "dialog",
      "reverse": { "stop": "wall", "wall_slide": "left" } }
  ]
}
```

## 3. Compilation to walk legs and `motion_flow` integration

### Pathfinding

Given `(from_node, to_node)` in an area, the compiler runs Dijkstra over directed edges weighted by
Euclidean distance `hypot(dx, dy) * duration_scale` (treating any edge with `reversible: true` as
producing a synthesized reverse edge). Single-area routing lands first; multi-area stitching across
paired `door` nodes can layer on top without changing the file format.

### Coordinate and heading math

Because node positions use top-down image coordinates (`x` right/east, `y` down/south) and
GamePilot's stick convention (`Stick_tilt.toward`, `Engine_rules.Stick_leg.angle_deg`,
`Motion_flow.Reader`) measures degrees clockwise from north/up (`0°` = up, `90°` = right,
`180°` = down, `270°` = left):

```
dx = to.x - from.x
dy = to.y - from.y
base_heading_deg = normalize_deg (atan2 (dx, -dy) * 180 / pi)
heading_deg      = match heading_override with
                   | Some h -> normalize_deg h
                   | None   -> normalize_deg (base_heading_deg - camera_yaw_deg + slide_bias)
walk_ms          = round ((hypot (dx, dy) / units_per_sec) * 1000.0 * duration_scale)
```

where `slide_bias` is `-bias_deg` for `wall_slide = "left"`, `+bias_deg` for `"right"` (default
`bias_deg = 12.0°`, tunable per game), and `0.0` for `"none"`.

### `stop` modes and `Screen_walk` mapping

Each compiled leg produces an `Engine_rules.Stick_leg.t` plus its termination rule, fitting
`Swsh_rules.walk` and `Screen_walk` without breaking existing `.plan.json` files:

| Edge `stop` | Runtime termination | Duration (`walk_ms`) |
|---|---|---|
| `"time"` | Hold full `walk_ms` (`endpoint = None`) | Exact compiled `walk_ms` |
| `"wall"` | New `Wall` endpoint: `core.motion_flow@1` stall (`speed_per_s < v_min` for debounce window) counts as **arrival** rather than failure | Safety cap `round(walk_ms * safety_margin)` (e.g. `1.5×`) |
| `"dialog"` | `Engine_rules.Stick_endpoint.Dialog` | Safety cap `walk_ms * safety_margin` |
| `"door"` | `Engine_rules.Stick_endpoint.Fade_black` (or game's door fade) | Safety cap `walk_ms * safety_margin` |
| `"trainer_pan"` | Game's trainer-sight / dialog endpoint (`Dialog` in SwSh) | Safety cap `walk_ms * safety_margin` |

Consecutive `time` legs with matching `grass` flags group into one `Walk` (or
`Walk_clearing_battles` when `grass: true`); a leg with `stop <> "time"` ends its walk segment so
`Screen_walk` slices that last leg until its endpoint.

### Offline verification before touching the Switch

The pure OCaml library includes a deterministic SVG / ASCII plot emitter that draws all nodes,
edges (with wall-slide arrows and grass markers), and any compiled route's headings and durations.
Developers and tests can inspect a route's geometry and round-trip reversibility offline before
running on Console B.

## 4. Self-correcting dev loop and diagnostic trace

The graph and `core.motion_flow@1` work together to push both halves of the self-correcting loop:

### Self-correction inside the loop (completing without agent intervention)

- **Wall-anchored edges (`stop: wall` + `wall_slide`):** turn fragile open-loop timed holds into
  self-aligning corner-to-corner traversal. Rather than guessing milliseconds across a long stretch,
  the avatar rides a fence, hedge, or cliff until `core.motion_flow@1` confirms a clean corner
  stall, resetting positional drift at every anchor.
- **Visual-distance progress tracking:** integrating valid `motion_flow` speed (or projected
  `(dx, dy)` along the edge's expected heading) tracks fractional edge progress in `[0, 1]`. When a
  wild battle interrupts mid-edge on a `grass: true` stretch, the runner resumes only the
  *remaining* fraction instead of re-running the full leg duration and overshooting.
- **Bounded local unstick on early unexpected stall:** if a non-wall edge stalls well before
  expected progress (e.g. snagged on a wandering NPC, Wooloo, or corner lip), the runner executes a
  bounded recovery (small perpendicular sidestep or heading nudge) and resumes before failing the
  attempt.

### High-signal failure trace (making any needed agent fix one-shot)

- **Structured per-edge summary on failure:** every failed walk emits a compact report naming the
  edge (`from -> to`), commanded vs measured median `motion_flow` heading, integrated visual
  distance vs expected `%`, stall and wall-slide durations, and any battle interruptions.
- **Keyframe timestamps in the run record / watch page:** tag `edge_start`, `last_moving`,
  `stall_onset`, and `failure` timestamps so the watch page and run record surface the exact frames
  where traversal diverged, without scrubbing a whole recording.
- **Offline `wire.jsonl` trajectory overlay:** project recorded `motion_flow` displacements from a
  run's `wire.jsonl` directly onto the area's SVG/ASCII waypoint graph, comparing the measured path
  against the planned edges so tuning `units_per_sec`, `camera_yaw_deg`, or `wall_slide` is
  grounded in measured geometry rather than guesswork.

## 5. Layer placement

Following [Engine-Boundary.md](Engine-Boundary.md) and `dev/lint/ocaml_lint.conf`:

```
src/pokemon/navigation/
  grid/                  existing tile-grid maps, planning, trace, walker
  waypoint/              NEW — pure OCaml, zero effects, zero game names
    lib/
      waypoint_map.ml[i]   types + Json_field decoder for gamepilot-waypoint-map/1
      route_plan.ml[i]     Dijkstra shortest path + reversible leg compiler
      plot.ml[i]           ASCII / SVG map, route, and wire.jsonl trajectory renderer
    test/                  unit tests (decode, reverse wall_slide flip, heading math, pathfinding)
```

- `waypoint/` depends only on `base` (`json_field`, `repo_io`, `motion_flow` for trajectory
  projection) and `engine` (`engine_rules` for `Stick_leg` if shared, or its own pure compiled-leg
  record mapped at the game boundary). It links no effects, no wire I/O, and no game modules.
- Game actions (`src/games/pokemon/swsh/actions/lib/screen_walk.ml`) consume compiled legs and
  `src/base/motion_flow` readings behind `game_steps`, keeping self-correction and failure traces
  fully replayable via `wire.jsonl`.

### Open decision for user review

- **Where should hand-traced 3D waypoint map JSON files live?**
  `AGENTS.md` states that FRLG tile maps are read from `third_party/PokemonSimulation`
  (`data/games/<game>/maps`) and never copied. Unlike tile maps extracted from ROMs, 3D waypoint
  graphs are hand-traced specifically for GamePilot's stick-leg + `motion_flow` runner, so placing
  them under `src/games/pokemon/<game>/maps/` (alongside `places/` and `programs/`) keeps map edits
  and plan edits in one PR. Alternatively, they can live in `PokemonSimulation` if we want cross-repo
  sharing. **Recommendation:** `src/games/pokemon/<game>/maps/` for hand-traced waypoint graphs.

## 6. Phased PR breakdown

1. **PR 1 (this doc):** `docs/design/Waypoint-Graph-Maps.md` — settle schema, coordinate convention,
   `motion_flow` wall-stop & self-correction semantics, diagnostic trace, and layer placement.
2. **PR 2 (pure OCaml library):** `src/pokemon/navigation/waypoint/` — `gamepilot-waypoint-map/1`
   decoder, Dijkstra pathfinder, reversible leg compiler (with automatic `wall_slide` flip),
   SVG/ASCII plot + `wire.jsonl` trajectory overlay helper, and `Matchers` unit tests.
3. **PR 3 (first SwSh maps + `Wall` endpoint & trace):** `galar_route_2.json` and `wedgehurst.json`,
   `Screen_walk` stall-as-arrival (`Wall`), visual-distance battle resume, bounded local unstick,
   structured per-edge failure summary + keyframe tags, and offline route verification for
   `01.13`–`01.15`.
4. **PR 4 (plan `expand` integration + hardware verification):** wire waypoint-graph `route`
   expansion into `places` / plan loading, then verify on Console B (`01.13`–`01.15`, followed by
   Slippery Slope `01.20`–`01.23`).
