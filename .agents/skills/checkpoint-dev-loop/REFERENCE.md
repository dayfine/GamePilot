# Checkpoint Dev Loop — Reference

Companion reference for [SKILL.md](SKILL.md): per-game navigation/signal matrix, miss #1 keyframe extraction, and offline regression lock-in patterns.

## Per-Game Navigation & Signal Matrix

| Game family | Camera & movement | Top-down ground truth | Primary closed-loop signals | Fast-loop isolation |
| --- | --- | --- | --- | --- |
| **FRLG / BDSP** | 2D tile grid | `third_party/PokemonSimulation` (`data/games/<game>/maps`) | Tile position, warp fades, dialog/menu readers, battle state | mGBA: `--from ID --to ID --from-event N --speed S` (FRLG); Switch: split at room warps / saves (BDSP) |
| **SwSh / Octopath 0** | 3D fixed-camera / HD-2D | Top-down schematics, room layouts, guidebooks | `wall_slide` + `stop: wall`, motion-flow stall detection (~250–300 ms), fades, dialog/HUD probes | `--from ID --to ID`; split behind long cutscenes at doorway/warp or save-point landmarks |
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
