# Checkpoint Dev Loop — Reference

Companion reference for [SKILL.md](SKILL.md): per-game navigation/signal matrix, miss #1 keyframe extraction, and offline regression lock-in patterns.

## Per-Game Navigation & Signal Matrix

| Game family | Camera & movement | Top-down ground truth | Primary closed-loop signals | Fast-loop isolation |
| --- | --- | --- | --- | --- |
| **FRLG / BDSP** | 2D tile grid | `third_party/PokemonSimulation` (`data/games/<game>/maps`) | Tile position, warp fades, dialog/menu readers, battle state | mGBA: `--from ID --to ID --from-event N --speed S` (FRLG); Switch: split at room warps / saves (BDSP) |
| **SwSh / Octopath 0** | 3D fixed-camera / HD-2D | SwSh: waypoint maps traced from guidebook maps ([`src/games/pokemon/swsh/maps/README.md`](../../../src/games/pokemon/swsh/maps/README.md)); Octopath: schematics, room layouts | `wall_slide` + `stop: wall`, motion-flow stall detection (~250–300 ms), fades, dialog/HUD probes; SwSh plan rules in [SWSH.md](SWSH.md) | `--from ID --to ID`; split behind long cutscenes at doorway/warp or save-point landmarks |
| **PLZA / SV** | 3D free-camera | Reference map & minimap geometry | Minimap / compass heading, optical-flow progress & stall abort, UI/dialog/fade probes | `--from ID --to ID`; anchor start pose on fast-travel, doorway, or hard wall corner |

## Miss #1 Keyframe & `wire.jsonl` Extraction Recipe

Each recorded run writes `story.log`, `wire.jsonl`, `daemon.out`, `failure.png`, and `frames/index.jsonl` into its run folder.

### 1. Locate the failing event and timestamps

```sh
RUN_DIR="<path-to-run-folder>"

# Find the failing event / leg and stall or timeout lines
grep -nE "FAIL|ERROR|stall|wall_slide|Event|Leg" "$RUN_DIR/story.log" | tail -n 30
```

### 2. Pull the four diagnostic keyframes from `frames/index.jsonl`

`frames/index.jsonl` records one JSON object per saved frame (`file`, `seq`, daemon/Unix time, event, reason). Extract the four frames around the failure:

1. **`event_start`** — first frame of the failing event or leg (verifies start pose and camera).
2. **`last_moving`** — last frame showing normal forward progress before drift or obstruction.
3. **`stall_onset`** — first frame where motion flow / progress drops or `wall_slide` triggers (~250–300 ms window).
4. **`failure`** — final frame (`failure.png` or last `frames/` entry) when the event aborts.

`failure.png` can mislead: in SwSh it is usually the X menu that the control check opens and closes, and a pastel or white frame is that menu fading, not a battle. Before reading the failing event closely, tile each event's last real frame into one image. Often the failing event is fine and an earlier one ended in the wrong place.

Inspect the index around the failing event window:

```sh
python3 - "$RUN_DIR" <<'PY'
import json, pathlib, sys
run_dir = pathlib.Path(sys.argv[1])
rows = [json.loads(line) for line in (run_dir / "frames/index.jsonl").read_text().splitlines() if line.strip()]
for r in rows[-25:]:
    print(r.get("seq"), r.get("file"), r.get("event"), r.get("why"))
PY
```

Cross-check probe values at the same `seq` or timestamp in `wire.jsonl`:

```sh
python3 - "$RUN_DIR" <<'PY'
import json, pathlib, sys
run_dir = pathlib.Path(sys.argv[1])
for line in (run_dir / "wire.jsonl").read_text().splitlines()[-40:]:
    msg = json.loads(line)
    if msg.get("method") in ("frame", "event") or "error" in msg:
        print(msg.get("method"), msg.get("params", {}).get("seq"), list(msg.get("params", {}).get("probes", {}).keys()))
PY
```

### 3. Validate probe/threshold changes offline with `probe_images`

Before re-running hardware, test the updated probe spec against the captured PNGs (`daemon/src/probe_images.cpp`):

```sh
# Switch full-screen game (1920x1080 native viewport)
./daemon/build/probe_images \
  --spec path/to/probes.json \
  --viewport native \
  "$RUN_DIR/frames/<event_start>.png" \
  "$RUN_DIR/frames/<stall_onset>.png" \
  "$RUN_DIR/failure.png"

# Switch NSO GBA capture (--viewport nso-gba) or mGBA (default 240x160 full image)
./daemon/build/probe_images \
  --spec path/to/probes.json \
  --viewport nso-gba \
  "$RUN_DIR/failure.png"
```

Confirm the probe output cleanly separates positive frames (`stall_onset` / target state) from negative frames (`event_start` / `last_moving`) with margin before deploying to console.

## Per-Waypoint Reference Sheet (Multi-Leg Walks)

When authoring or tuning a multi-leg 3D/overworld walk (SV, PLZA, SwSh), keep a local sheet at `scratch/<checkpoint>_<step>_waypoints.md` with one row per leg so every heading or duration change cites an observed frame rather than memory:

- **Ref frame**: exact `frames/NNNNNN.jpg` at the end of each leg (and right after each camera turn), not just `failure.png`.
- **Facing & target bearing**: compass heading from `story.log` (`camera turn`) and minimap `N`. Estimate off-center target bearings using the Switch 3D camera's ~70° horizontal FOV (±35° from center; e.g. 14% left of center ≈ −10° from facing heading).
- **Blocked directions**: every visible obstacle around the player (fence, corner post, ramp, cliff, wall) with approximate compass bearing.
- **Change rationale**: state which obstacle was hit or why the new bearing clears it before editing the plan.

```md
# <checkpoint-id> — `<event-id>` Waypoint Reference

Source run: `<run-dir>`

| Leg | Heading (deg) | Duration (ms) | Ref Frame | Facing & Landmarks | Blocked Directions | Change Rationale |
| --- | --- | --- | --- | --- | --- | --- |
| Start | `274.7` | — | `frames/000225.jpg` | East lane after Trainer 1. | East outer fence (`~105°`). | Baseline. |
| 1 | `19.1` | `7000` | `frames/000234.jpg` | NNE up east lane; ramp on left-rear, short fence ahead-left. | East fence (`~105°`), inner fence ahead-left (`~330°`). | Shortened from `8000ms` (hit corner post between ramp and fence) so leg 2 crosses the ramp. |
| 2 | `284.0` | `5600` | `frames/000258.jpg` | Self-aligned against vertical fence; after turning `0.0°` (`frames/000260.jpg`), Trainer 2 is at the right edge (`~75°–90°`, ~2 steps away). | Fence at `~284°` and `~355°–0°`; open east (`60°–95°`). | Keep `284.0° 5600ms` as wall-aligned anchor. |
| 3 | `75.0` | `0` (until dialog) | — | Direct line ENE to Trainer 2. | None along `75.0°`. | Walks ~2 steps ENE directly into Trainer 2 across open ground. |
```

If the same walk step fails twice on full-checkpoint console runs, stop re-running from the start. Truncate the plan to the event before the doubt, run it (`--mode testing --no-save-after-pass --retries 0`: retries would repeat a stall that happens every time), and probe with `gamepilot ctl` from where the program stopped. Don't probe from a pose you reached by hand some other way: a different approach (a trainer engaged from the other side, a different path up a hill) leaves the player in a different spot, and legs copied from it fail.

## Regression Test Lock-In Patterns

Lock every diagnosed bug into an automated offline test before running the 3× console verification gate.

### Pattern A — Action/decision unit test (`fake_game_steps` + `Matchers`)

Use for stall handling, `wall_slide` recovery, dialog/menu branching, and reader thresholds. Follow the repo's `game_steps` convention (`AGENTS.md`):

- Build a `fake_game_steps` record feeding deterministic synthetic probe sequences (for example: normal motion frames followed by zero-flow stall frames, or a `wall_slide` deflection).
- Assert the exact recovery or abort outcome with `open Matchers` (see `src/games/pokemon/swsh/actions/test/test_screen_walk.ml` for a live example covering stall and `wall_slide` detection).
- Run locally:

```sh
cd src && opam exec -- dune runtest
```

### Pattern B — Wire-log checkpoint replay (`gamepilot replay checkpoint`)

Use for end-to-end checkpoint plan regressions and real console capture verification:

1. Compress a clean or failure-reproducing `wire.jsonl` fixture (`wire.jsonl.gz`) in the program's test fixtures.
2. Replay the checkpoint plan offline with zero hardware:

```sh
cd src && opam exec -- dune exec -- \
  gamepilot replay checkpoint path/to/wire.jsonl.gz path/to/plan.json
```

3. Verify the replay reproduces the expected pass (or the fixed behavior) deterministically in CI before running 3× consecutive passes on hardware.
