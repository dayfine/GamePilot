# Motion-flow probe for stuck detection and 3D walking (2026-12-03)

Status: **design only, nothing built** (Refs #707). Proposes a `core.motion_flow@1` probe in
`daemon/` and the OCaml consumer patterns that turn its numbers into stuck detection, wall-slide
detection, and closed-loop 3D walking across SwSh, SV, and PLZA.

## 1. Problem and motivation

Timed open-loop walks in 3D games — SwSh towns and routes, and micro-obstacle snags in SV and PLZA
where the minimap omits rocks, benches, fences, NPCs, and roaming Pokémon — share two failure
modes:

1. **Silent stalling.** Hitting a Wooloo, NPC, pillar, rock, or fence stops the player while the
   controller keeps holding the stick. Nothing reports the snag until a later waypoint or end
   condition misses.
2. **Wall-sliding.** Hitting a wall or curb at a glancing angle deflects the player off-axis
   without stopping them, so the leg finishes at the wrong position.

A colour- and look-agnostic optical-flow probe in `daemon/` gives OCaml programs high-rate micro
proprioception ("is the world moving past the camera, how fast, and in which direction?"). It
complements existing navigation rather than replacing it:

- In **SwSh**, it guards timed waypoint legs against silent stalls and glancing wall-slides.
- In **SV and PLZA**, it complements minimap macro-steering: the minimap gives low-rate global
  heading and position, while motion flow detects micro-obstacle snags within ~250–300 ms before
  the minimap shows a stall.

### Non-goals

- **Static-camera interiors.** When the camera does not follow the player, the background stays
  still even while the avatar walks. Detecting motion there needs foreground differencing or blob
  tracking, not background optical flow.
- **Exact alignment and branch selection.** Lining up with doorways, ladders, or interactables,
  and choosing branches at open junctions, still require visual landmarks, templates, or minimap
  anchors.
- **Semantic obstacle recognition.** Telling a Wooloo from a fence is out of scope; flow only
  measures apparent pixel motion.
- **Daemon-side verdicts.** The daemon never decides "stuck", "sliding", or "camera pan", and
  never knows what stick input is being held.

## 2. Layer boundary

Following `docs/design/Layered-Automation-Stack.md`:

```
Layer 3  OCaml (src/)         ROI & grid choice, r_min / v_min thresholds, debounce windows,
                              stick-angle comparison, unstick/recovery state machines
            │  JSON-RPC 2.0 (protocol/v1): subscribe spec down, frame numbers up
Layer 2  Daemon probes (C++)  core.motion_flow@1: pixels -> numbers only (no thresholds,
                              no state machines, no game names); caches prev grayscale ROI
Layer 1  Daemon I/O (C++)     frame source + monotonic seq + daemon clock (t_ms)
```

- **Daemon (`daemon/`):** keeps only the previous downsampled grayscale ROI and its timestamp per
  subscribed probe. Evaluates pixels to numbers on each frame and emits them in the regular
  `frame` notification.
- **Protocol (`protocol/v1/`):** golden JSON fixtures for `subscribe` and `frame`, plus
  `core.motion_flow@1` in `hello`'s `probe_kinds` (protocol v1.27).
- **OCaml (`src/`):** owns every game-specific choice — where to place the box, what confidence
  and velocity count as moving, how long a stall must persist before acting, and how to recover.

## 3. Probe design (`core.motion_flow@1`)

### 3.1 Estimator choice

Three OpenCV estimators were compared against GamePilot's constraints (per-frame cost, determinism,
dependency footprint, and robustness on 3D game footage):

| Option | OpenCV module | Cost (downsampled ROI) | Strengths | Drawbacks |
|---|---|---|---|---|
| **Grid `cv::phaseCorrelate`** *(recommended)* | `imgproc` *(already linked)* | ~0.2–0.5 ms | Sub-pixel accuracy; invariant to global brightness shifts; built-in peak `response` in `[0, 1]`; deterministic; no feature-count jitter on low-texture grass/pavement; grid median rejects small foreground actors and directly yields radial divergence | Assumes locally rigid translation per cell; large rapid rotations lower `response` |
| Sparse `cv::calcOpticalFlowPyrLK` + `goodFeaturesToTrack` | `video` *(new dep)* | ~0.5–1.5 ms | Handles non-rigid motion and large local disparities | Requires adding `opencv_video` to `daemon/CMakeLists.txt`; starves for corners on smooth ground; needs re-detection cadence and RANSAC/outlier tuning |
| Dense `cv::calcOpticalFlowFarneback` | `video` *(new dep)* | ~2–5 ms | Full dense vector field | Requires `opencv_video`; highest CPU cost; produces a dense field we would immediately aggregate anyway |

**Recommendation:** grid `cv::phaseCorrelate` with a Hann window (`cv::createHanningWindow`).
`daemon/CMakeLists.txt` already links `OpenCV 4.10` with `core imgproc imgcodecs videoio`, so
`phaseCorrelate` adds zero new OpenCV components.

### 3.2 Per-frame computation and daemon state

All existing probes in `daemon/src/probe_evaluation.h` are stateless functions of one frame.
`core.motion_flow@1` is the first temporal probe, so `FrameProbe` gains an optional
`MotionFlowState` (owned per subscribed probe on `ClientConnection::probes`) and `evaluate_probe`
takes `(FrameProbe& probe, const cv::Mat& frame, double t_ms)`:

- **Cached state per probe:**
  - `cv::Mat prev_gray`: previous frame's cropped, downsampled grayscale ROI (`CV_32F`).
  - `std::optional<double> prev_t_ms`: daemon-clock timestamp of `prev_gray`.
  - `cv::Mat hann`: precomputed `CV_32F` Hann window for the cell size, built once at `map_probe`.
- **Why per-probe previous ROI instead of a `FrameRing` lookup:** each probe has its own `box` and
  `scale`, and under `delivery: "latest"` frames may be skipped between evaluations. Caching the
  small downsampled grayscale ROI inside `FrameProbe` (e.g. 432×189 floats ≈ 320 KB for a 1080p
  ground band at `scale = 0.25`) avoids retaining full 6 MB BGR frames in `FrameRing` and guarantees
  exact `dt_ms = t_ms - prev_t_ms` across whatever frames the probe actually saw.
- **Step-by-step evaluation on frame `(frame, t_ms)`:**
  1. Crop `probe.pixels` from `frame`, convert to grayscale (`cv::COLOR_BGR2GRAY`), resize by
     `scale` with `cv::INTER_AREA`, and convert to `CV_32F`.
  2. If `prev_t_ms` is empty (first frame after `subscribe`, `backend.load_state`, `backend.reset`,
     or a frame-size/viewport change), store `prev_gray` and `prev_t_ms = t_ms` and return the
     warm-up reading (`dt_ms: 0.0`, `response: 0.0`, all flow fields `0.0`).
  3. Partition `prev_gray` and `curr_gray` into `grid.rows × grid.cols` equal cells (trimming any
     remainder pixels so every cell matches `hann.size()`).
  4. For each cell `i`, run `cv::phaseCorrelate(prev_cell, curr_cell, hann, &resp_i)` to obtain
     pixel shift `(px_i, py_i)` and peak response `resp_i` clamped to `[0, 1]`.
  5. Convert each cell's pixel shift to **game-picture-normalized** displacement:
     `dx_i = px_i / (scale * picture_w_px)`, `dy_i = py_i / (scale * picture_h_px)`.
     Normalizing to the game picture makes readings independent of capture resolution, letterbox
     viewport, and `scale`, matching `box` and `TemplateMatch` coordinates.
  6. Aggregate across cells:
     - `dx`, `dy`: median of `dx_i`, median of `dy_i`.
     - `speed`: median of $\sqrt{dx_i^2 + dy_i^2}$ across cells. Taking the median of per-cell
       magnitudes (rather than $\sqrt{\text{dx}^2 + \text{dy}^2}$) ensures pure forward radial
       expansion — where left and right cells cancel in `dx` — still reports nonzero `speed`.
     - `div`: radial divergence across the grid (positive = expanding / moving forward into the
       scene, negative = contracting / backing up). For `cols >= 2`, the horizontal term is
       `median(right_half dx_i) - median(left_half dx_i)`; for `rows >= 2`, the vertical term is
       `median(bottom_half dy_i) - median(top_half dy_i)`; `div` is the sum of available terms
       (`0.0` for a `1 × 1` grid).
     - `response`: median of `resp_i` across cells.
     - `coherence`: directional agreement across cells in `[0, 1]`,
       $\|\sum_i (dx_i, dy_i)\| / \sum_i \sqrt{dx_i^2 + dy_i^2}$ (`0.0` when the denominator is
       below `1e-9`). Near `1.0` for uniform translation or camera pan; lower for pure radial
       expansion or conflicting cell motion.
     - `dt_ms = std::max(0.0, t_ms - *prev_t_ms)`.
  7. Update `prev_gray = curr_gray` and `prev_t_ms = t_ms`.
- **State reset:** `unsubscribe`, `backend.load_state`, `backend.reset`, and viewport/frame-size
  changes clear `MotionFlowState` so a state load or reset never compares frames from two
  different scenes.
- **Offline `probe_images` tool:** reusing mapped `FrameProbe` instances across the input image
  list lets `probe_images` run `core.motion_flow@1` over a sequence of captured frames (with
  `dt_ms` from a `--dt-ms` flag or `0.0` when omitted) for offline ROI and threshold tuning.

### 3.3 Wire protocol (`protocol/v1`, v1.27)

Matches existing `protocol/v1` conventions (`id`, picture-normalized `box` object, `delivery`,
namespaced versioned `kind`, and `kind` repeated on every probe result).

**`subscribe` request probe spec:**

```json
{
  "id": "ground_flow",
  "kind": "core.motion_flow@1",
  "box": {
    "x": 0.05,
    "y": 0.55,
    "w": 0.9,
    "h": 0.35
  },
  "delivery": "latest",
  "scale": 0.25,
  "grid": {
    "cols": 2,
    "rows": 2
  },
  "include_cells": false
}
```

| Field | Type | Default | Validation (`kInvalidParams` on failure) |
|---|---|---|---|
| `scale` | float | `0.25` | `0.0 < scale <= 1.0` |
| `grid` | `{cols, rows}` | `{2, 2}` | `cols` and `rows` integers in `1..4` |
| `include_cells` | bool | `false` | boolean |

At `map_probe` time, each grid cell after scaling must be at least `16 × 16` pixels; otherwise
`subscribe` fails with `kInvalidParams` so a bad box/scale/grid fails fast instead of returning
garbage FFT shifts.

**`frame` notification result:**

```json
{
  "kind": "core.motion_flow@1",
  "dx": -0.012,
  "dy": 0.004,
  "speed": 0.013,
  "div": 0.003,
  "response": 0.78,
  "coherence": 0.91,
  "dt_ms": 33.3
}
```

When `include_cells` is `true`, the result also includes a row-major `cells` array of
`rows * cols` objects `{"dx": ..., "dy": ..., "response": ...}` for debugging, watch-page
inspection, or custom OCaml spatial weighting. Omitting `cells` by default keeps `wire.jsonl`
compact.

**Sign convention:** `dx > 0` means image content moved right from the previous frame to the
current frame; `dy > 0` means image content moved down. Thus moving the player right in a fixed
camera produces `dx < 0`, and walking forward in a behind-the-back 3D camera produces `dy > 0` on
the ground plane and `div > 0`.

**Interaction with `SentResults` (v1.4 changed-only delivery):** `SentResults` compares compact
JSON strings per probe id. Rounding motion-flow floats to 5 decimal places (sufficient for
sub-pixel displacements on 1080p) lets truly frozen frames deduplicate cleanly without hiding real
motion.

## 4. 2D vs 3D and camera geometry

### Camera regimes

| Regime | Examples | Expected flow while walking | Expected flow on camera pan |
|---|---|---|---|
| Fixed / rail / overhead | SwSh towns & routes, BDSP, FRLG | Pure translation opposite to travel (`coherence ≈ 1`, `div ≈ 0`) | N/A (camera does not rotate freely) |
| Behind-the-back follow / free 3D | PLZA, SV, SwSh Wild Area | Ground plane scrolls down (`dy > 0`) and expands radially (`div > 0`, `coherence < 1`) | Uniform horizontal shift across both sky and ground (`coherence ≈ 1`, `div ≈ 0`) |
| Static interior | Indoor rooms with fixed camera | Background `speed ≈ 0` even while moving *(out of scope for this probe)* | N/A |

### Separating camera pan from walking (parallax)

In free-camera 3D games (SV, PLZA), rotating the camera with the right stick or pressing `L` to
recenter produces strong image-plane motion even when the player is stationary. Because a single
probe is cheap (~0.3 ms), a program that needs to separate body motion from camera rotation can
subscribe two boxes:

- **Ground band** (`y: 0.55..0.90`): high parallax under translation, high flow under rotation.
- **Sky / horizon band** (`y: 0.10..0.35`): near-zero parallax under translation, matching
  horizontal flow under rotation.

OCaml subtracts or compares the two (`|ground.dx - sky.dx|` or `ground.div` vs `sky.coherence`)
without adding any camera knowledge to the daemon.

### Perpendicular stall vs glancing wall-slide

- **Near-perpendicular impact:** the game's collision solver zeroes forward velocity. `speed / dt_ms`
  collapses toward zero while `response` remains high (distinguishing a stall from a black fade or
  scene cut, where `response` drops near `0`).
- **Oblique / glancing impact:** the collision solver slides the player along the wall tangent.
  `speed` stays nonzero, so a speed-only check misses it. In a fixed camera, the observed heading
  `atan2(-dy, -dx)` diverges steadily from the commanded stick angle; in a follow camera, lateral
  `dx` shifts asymmetrically and `div` drops relative to free forward walking.

### ROI placement and foreground rejection

- Place the box over the ground plane or wide background, avoiding HUD corners, minimaps, and the
  centered player sprite (`x: 0.40..0.60, y: 0.40..0.70`) where possible.
- With a `2 × 2` or `3 × 2` grid and median aggregation, a localized foreground mover (player
  feet, a wandering Wooloo, an NPC, or swaying grass in one corner) can corrupt one cell without
  corrupting the median.
- Large animated water or heavy foliage across the whole ROI can create background flow even when
  stationary; callers should choose a ground-band ROI or higher `v_min` in those zones.

## 5. OCaml consumer patterns

### Pure reader and wire types

- `src/base/wire/`: adds `motion_flow_kind = "core.motion_flow@1"`, `motion_flow_probe`
  constructor on `Probe.probe_spec`, and `Motion_flow of ...` on `Probe_result.probe_result`.
- A pure reader module (e.g. under `src/core/` or `src/pokemon/`, no I/O) extracts normalized
  velocity `speed_per_s = speed *. 1000. /. dt_ms`, checks validity
  (`dt_ms > 0. && response >= r_min`), and computes heading `atan2 (-.dy) (-.dx)`. Warm-up frames
  (`dt_ms = 0.`) and fades/menus (`response < r_min`) are ignored as invalid samples rather than
  treated as stalls.

### Fast stuck detection (~250–300 ms)

During a stick-hold leg run with `Effects.race` (or `Effects.race_then`), OCaml tracks a small
pure state over incoming frames:

1. **Startup grace (~100–150 ms):** ignore the start of a leg while the stick command reaches the
   controller and the character accelerates.
2. **Stall window (~250–300 ms):** accumulate elapsed `dt_ms` across consecutive valid frames
   (`response >= r_min`) where `speed_per_s < v_min`. Any valid moving frame resets the counter;
   invalid frames (fades/cuts) pause it rather than tripping it.
3. **Trigger:** when the stall window exceeds the threshold, `race`'s `stop` predicate returns
   `true`, cancelling or replacing the stick hold. The walk logs the exact leg, elapsed time, and
   flow reading, and either fails fast or runs a recovery maneuver (perpendicular sidestep, short
   backup, or jump/roll in SV/PLZA) before resuming.

### Wall-slide detection and distance-based legs

- **Wall-slide:** over a ~300–500 ms moving window during a fixed-camera leg, compare
  `atan2 (-.dy) (-.dx)` against the commanded stick angle. A sustained angular error above a
  per-game threshold flags a wall-slide and triggers a corrective nudge or abort.
- **Distance-integrated legs (follow-up):** integrate `speed` (or projected `(dx, dy)` along the
  expected axis) over valid frames to walk by relative visual distance rather than wall-clock
  milliseconds, absorbing frame drops and walk-vs-run speed differences.

### Fitting `game_steps` and replayability

- Deciding modules (such as `Walk` / `Leg_play` in `src/games/pokemon/plza/actions/walk/`) keep
  all game interaction behind their `game_steps` record. Motion-flow checks plug in as pure
  readers over `measurements` (or a `race_leg` / `read_motion` field on `game_steps`), so unit
  tests exercise stall and slide recovery with `fake_game_steps` and synthetic readings.
- Because `core.motion_flow@1` is a standard subscribed probe, every reading is recorded verbatim
  in `wire.jsonl`. `src/core/replay` replays the recorded numbers identically in CI with no video
  frames and no OpenCV dependency, making threshold and recovery changes fully regression-testable.

## 6. Verification and testing plan

1. **Daemon C++ unit tests (`daemon/tests/`):**
   - Synthetic textured frames shifted by known sub-pixel `(dx, dy)` → verify recovered `dx`,
     `dy`, `speed`, `coherence ≈ 1`, and high `response` within tolerance, across `scale` values.
   - Synthetic radial zoom (`cv::warpAffine` scale around center) on a `2 × 2` grid → verify
     `div > 0` and `speed > 0` even though median `(dx, dy) ≈ (0, 0)`.
   - Flat/black fade and uncorrelated noise frames → verify `response` drops near `0`.
   - Single corrupted cell (1 of 4 cells shifted oppositely to simulate an NPC/Wooloo) → verify
     median aggregation preserves the background vector.
   - Lifecycle: first frame after subscribe, and first frame after `load_state` / `reset`, emit
     `dt_ms = 0.0` and `response = 0.0`.
   - Validation: invalid `scale`, out-of-range `grid`, or mapped cell smaller than `16 × 16`
     returns `kInvalidParams`.
2. **Protocol golden tests (`protocol/v1/`):**
   - Add `68-subscribe.motion_flow.request.json` and `69-frame.motion_flow.notification.json`,
     update `02-hello.response.json` (`probe_kinds`) and `protocol/v1/README.md` (v1.27).
   - Both C++ daemon tests and OCaml `base/wire` tests parse and round-trip every golden file.
3. **OCaml unit and replay tests:**
   - Pure reader tests: velocity normalization, warm-up frame ignored, low-response fade ignored,
     stall debounce, wall-slide angular error.
   - Walk `fake_game_steps` tests: simulated stall triggers early stop/recovery; fade does not.
   - Wire-log replay test in CI using a recorded console walk that hits an obstacle.
4. **Hardware validation (Switch):**
   - Capture clips on SwSh (town/route), PLZA (street), and SV (overworld) covering free walking,
     perpendicular stall, glancing wall-slide, black fade, and camera pan.
   - Run `probe_images` offline on the clips to verify signal-to-noise separation and pick initial
     `r_min` / `v_min` values.
   - Pass three consecutive console runs on the first integrated checkpoint.

## 7. Phased PR breakdown

Each PR has one concern and passes CI independently:

1. **PR 1 (this doc):** `docs/design/Motion-Flow-Probe.md` — settle schema, estimator, and
   boundaries.
2. **PR 2 (protocol + wire + daemon probe):** `protocol/v1` v1.27 golden fixtures, `src/base/wire`
   codec, and `daemon/` `core.motion_flow@1` implementation with `FrameProbe` state, `probe_images`
   support, and C++ synthetic-frame tests. (Protocol, wire, and daemon land together so both C++
   and OCaml golden-file tests stay green in CI.)
3. **PR 3 (OCaml motion-flow reader and detector):** pure OCaml reader + stall/wall-slide detector
   with unit tests; no game wired yet.
4. **PR 4 (first game integration + replay):** wire stuck detection into the first target game's
   walk `game_steps`, tune thresholds on hardware clips, add a recorded `wire.jsonl` replay test,
   and verify three console passes.
5. **PR 5 (follow-up, as needed):** unstick recovery maneuvers (sidestep/jump/roll), sky-vs-ground
   parallax separation for free-camera games, distance-integrated legs, and optional watch-page
   visualization of `cells`.

## 8. Open questions

1. **Consecutive frames vs `min_dt_ms` stride:** at 60 fps and `scale = 0.25`, a slow walk may
   shift less than 1 scaled pixel per frame. `cv::phaseCorrelate` is sub-pixel accurate down to
   ~0.1 px, and OCaml can average over a 250–300 ms window, so v1 proposes comparing consecutive
   evaluated frames with no extra stride parameter. Should we keep v1 simple and only add an
   optional `min_dt_ms` if hardware clips show sub-pixel noise floor issues?
2. **First target game for PR 4:** SwSh towns/routes (fixed-ish camera, pure timed legs, immediate
   value for stall and wall-slide detection) vs PLZA/SV (behind-the-back 3D camera, exercises `div`
   and minimap complementarity). Which should go first?
