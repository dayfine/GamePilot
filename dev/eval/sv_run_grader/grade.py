#!/usr/bin/env python3
"""Grade an SV console run folder: battles, Pokémon-dodging turns, falls, wedges, leg ends.

Roadmap rows E9 and E13 (docs/roadmap/sv-wild-pokemon-avoidance.md); the design is
docs/design/sv/SV-Wild-Pokemon-Avoidance.md, "What the evaluation adds next".

  python3 dev/eval/sv_run_grader/grade.py RUN_DIR [--plan PLAN.json]
          [--waypoints WAYPOINTS.json] [--out DIR] [--json]

RUN_DIR is a run under ~/.local/share/gamepilot/runs/<run>/ (watch_plan.json, watch_log.jsonl,
frames/index.jsonl and frames/*.jpg). One row per event that ran:

  dur      the event's start to its end (watch_plan.json)
  battles  "wild battle interrupted" lines in it
  turns    "Pokémon dodging: turning" lines in it
  noticed  "a Pokémon noticed us" lines in it
  falls    near-black frames with dialog text on them, in a walk outside battles
  wedges   stretches of WEDGE_MIN_S or more with no ground motion while the left stick is
           held (a walk event whose timed sticks move the left stick, battles cut out).
           Ground motion: phase correlation of textured patches of the ground and middle band
           (the player box, minimap and dialog left out) between frames WEDGE_WINDOW_MS
           apart; the largest shift among them below WEDGE_PX is no motion. A patch with no
           texture (flat lawn) says nothing.
  leg end  for events in the waypoints file (see below): PASS or FAIL and why.

The plan (for which events hold the stick) is --plan, else the checkpoint's plan file found
under src/games/*/programs/*/plans and src/games/pokemon/*/programs/*/plans.

Waypoints file (JSON): {"plan": <checkpoint id>, "steps": {<event id>: <check>}}, where a
check is either
  {"reference": <frame>, "yaw_offset_deg": <deg>}  the event's last frame against one
      waypoint frame: ORB matches kept by a RANSAC homography (similarity) and the yaw from
      the far band (top FAR_BAND of the frame, above the horizon, no parallax to speak of):
      phase correlation when it answers with PC_MIN_RESPONSE, else the median x shift of the
      matched points in it; px at 1920 wide / FOCAL_PX -> degrees. yaw_offset_deg is the
      run's expected yaw minus the reference's (the plan's heading need not be the hand
      drive's camera). PASS: MIN_INLIERS matched, |yaw - offset| <= YAW_TOL_DEG, no wedge.
  {"look_around": [<frame>, ...], "min_matched": <n>}  every LOOK_STRIDE-th frame of the
      event (a camera pan) against a look-around kept at the spot: PASS when at least n of
      the look-around frames match some run frame with MIN_INLIERS.
Frame paths are relative to $GAMEPILOT_PADBRIDGE_DIR (default ~/.local/share/gamepilot/padbridge).

--out DIR writes sheet.jpg: each graded event's end beside its waypoint frame (at most
SHEET_WIDTH px wide), and grade.json.
"""
from __future__ import annotations

import argparse
from dataclasses import asdict, dataclass, field
import json
import math
import os
from pathlib import Path
import sys

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import route_pace  # noqa: E402

REPO = Path(__file__).resolve().parents[3]

TURN_LINE = "Pokémon dodging: turning"
NOTICED_LINE = "noticed us"
BATTLE_START = route_pace.BATTLE_START
BATTLE_PAD_MS = 3000  # the stand-off and fade before the log line, the fade after the overworld one

WORK_W, WORK_H = 640, 360  # frames are graded at this size (1920x1080 / 3)
SCALE_TO_FULL = 1920 / WORK_W
FOCAL_PX = 1400.0  # SV camera focal length at 1920 wide (the camera-turn calibration)

# Regions at WORK_W x WORK_H, as (x0, y0, x1, y1).
PLAYER_BOX = (240, 100, 400, 330)
MINIMAP_BOX = (500, 220, 640, 360)
DIALOG_BOX = (0, 225, 340, 300)  # subtitles under the player's left side
FAR_BAND = 0.35  # top share of the frame: above the horizon at the walk's low pitch

# Wedge (no ground motion). Chosen on the eight 99.32 runs of 2026-12-15: running the shift
# of the most moving textured patch over 1 s is 10-90 px; testing-8's rock corner is 3-4 px;
# pushing through the friends at the station door is still for 1.6-2.0 s, so a stall inside a
# walk counts from WEDGE_MIN_S; a stall the walk ends in (testing-8's corner, testing-7 against
# the big tree) counts from WEDGE_END_S, the design's 1 s.
WEDGE_WINDOW_MS = 1000
WEDGE_PX = 8.0
WEDGE_MIN_S = 2.5
WEDGE_END_S = 1.0
WEDGE_END_SLACK_MS = 300  # a span ending this close to the last window reaches the walk's end
PATCH_W, PATCH_H = 96, 64
PATCH_MIN_TEXTURE = 6.0  # std of the Laplacian; flat lawn is under it
WEDGE_MIN_PATCHES = 2  # fewer textured patches: no answer for that window

# Falls: a near-black frame with dialog text on it.
BLACK_MEAN = 30.0
DIALOG_TEXT_LUMA = 200
DIALOG_TEXT_SHARE = 0.004

# Leg end. Unrelated frames of this area match 0-8 ORB inliers; the runs that reached the
# big-tree gap match 35-47, and a look-around frame seen again on a pan 20-57.
ORB_FEATURES = 1500
ORB_RATIO = 0.75
RANSAC_PX = 8.0
MIN_INLIERS = 20
YAW_TOL_DEG = 10.0
PC_MIN_RESPONSE = 0.1  # phase correlation across runs rarely answers above 0.05
LOOK_STRIDE = 3

SHEET_WIDTH = 960
DEFAULT_PADBRIDGE = "~/.local/share/gamepilot/padbridge"


@dataclass
class LegEnd:
    passed: bool
    why: str
    frame: str = ""
    reference: str = ""
    inliers: int = 0
    yaw_deg: float | None = None
    yaw_source: str = ""
    matched: list[str] = field(default_factory=list)


@dataclass
class StepGrade:
    id: str
    dur_s: float
    battles: int = 0
    turns: int = 0
    noticed: int = 0
    falls: list[float] = field(default_factory=list)  # seconds into the event
    wedges: list[tuple[float, float]] = field(default_factory=list)  # (start s, length s)
    leg_end: LegEnd | None = None


# ---- inputs -------------------------------------------------------------------------------


def padbridge_dir() -> Path:
    return Path(os.path.expanduser(os.environ.get("GAMEPILOT_PADBRIDGE_DIR", DEFAULT_PADBRIDGE)))


def find_plan(checkpoint: str) -> Path | None:
    for pattern in ("src/games/*/programs/*/plans", "src/games/pokemon/*/programs/*/plans"):
        for folder in REPO.glob(pattern):
            path = folder / f"{checkpoint}.plan.json"
            if path.exists():
                return path
    return None


def held_events(plan: dict) -> set[str]:
    """Walk events whose timed sticks move the left stick."""
    held = set()
    for e in plan.get("checkpoint", plan).get("events", []):
        sticks = e.get("args", {}).get("timed_sticks", [])
        if e.get("kind") == "walk" and any(math.hypot(s[0], s[1]) >= 0.3 for s in sticks):
            held.add(e["id"])
    return held


def load_frame(path: Path) -> np.ndarray:
    im = cv2.imread(str(path))
    if im is None:
        raise FileNotFoundError(path)
    return cv2.resize(im, (WORK_W, WORK_H), interpolation=cv2.INTER_AREA)


def gray(im: np.ndarray) -> np.ndarray:
    return cv2.cvtColor(im, cv2.COLOR_BGR2GRAY)


def in_box(x: float, y: float, box: tuple[int, int, int, int]) -> bool:
    return box[0] <= x < box[2] and box[1] <= y < box[3]


# ---- ground motion and wedges -------------------------------------------------------------


def motion_cells() -> list[tuple[int, int]]:
    """Patch corners over the middle and ground bands, clear of the player, minimap, dialog."""
    cells = []
    for y in range(int(WORK_H * FAR_BAND), WORK_H - PATCH_H - 60 + 1, PATCH_H):
        for x in range(16, WORK_W - PATCH_W - 16 + 1, PATCH_W):
            cx, cy = x + PATCH_W / 2, y + PATCH_H / 2
            if any(in_box(cx, cy, b) for b in (PLAYER_BOX, MINIMAP_BOX, DIALOG_BOX)):
                continue
            cells.append((x, y))
    return cells


_WINDOW = None


def ground_motion(a: np.ndarray, b: np.ndarray) -> float | None:
    """Largest shift (px at WORK_W) among textured patches from gray a to gray b; None when
    too few patches have texture to say."""
    global _WINDOW
    if _WINDOW is None:
        _WINDOW = cv2.createHanningWindow((PATCH_W, PATCH_H), cv2.CV_32F)
    shifts = []
    for x, y in motion_cells():
        pa = a[y:y + PATCH_H, x:x + PATCH_W].astype(np.float32)
        if cv2.Laplacian(pa, cv2.CV_32F).std() < PATCH_MIN_TEXTURE:
            continue
        pb = b[y:y + PATCH_H, x:x + PATCH_W].astype(np.float32)
        (dx, dy), _ = cv2.phaseCorrelate(pa, pb, _WINDOW)
        shifts.append(math.hypot(dx, dy))
    if len(shifts) < WEDGE_MIN_PATCHES:
        return None
    return max(shifts)


def still_spans(times_ms: list[float], motion: list[float | None]) -> list[tuple[float, float]]:
    """(start, end) ms where every window from a frame to the frame WEDGE_WINDOW_MS later
    moved under WEDGE_PX, WEDGE_MIN_S long, or WEDGE_END_S when it reaches the last window;
    a window with no answer breaks the span."""
    spans = []
    start = None
    last_end = None
    for t, m in zip(times_ms, motion):
        if m is not None and m < WEDGE_PX:
            if start is None:
                start = t
            last_end = t + WEDGE_WINDOW_MS
        else:
            if start is not None:
                spans.append((start, min(last_end, t + WEDGE_WINDOW_MS)))
            start = None
    if start is not None:
        spans.append((start, last_end))
    final = times_ms[-1] + WEDGE_WINDOW_MS if times_ms else 0.0
    return [(s, e) for s, e in spans
            if e - s >= WEDGE_MIN_S * 1000
            or (e >= final - WEDGE_END_SLACK_MS and e - s >= WEDGE_END_S * 1000)]


def outside(spans: list[tuple[float, float]], t: float) -> bool:
    return all(not (s - BATTLE_PAD_MS <= t <= e + BATTLE_PAD_MS) for s, e in spans)


def step_wedges(frames: list[dict], frame_dir: Path, battles) -> list[tuple[float, float]]:
    rows = [r for r in frames if outside(battles, r["unix_ms"])]
    grays = [gray(load_frame(frame_dir / r["file"])) for r in rows]
    times, motion = [], []
    j = 0
    for k, r in enumerate(rows):
        j = max(j, k)
        while j < len(rows) and rows[j]["unix_ms"] - r["unix_ms"] < WEDGE_WINDOW_MS:
            j += 1
        if j >= len(rows):
            break
        if rows[j]["unix_ms"] - r["unix_ms"] > 2 * WEDGE_WINDOW_MS:  # a gap (a battle cut out)
            continue
        times.append(r["unix_ms"])
        motion.append(ground_motion(grays[k], grays[j]))
    return still_spans(times, motion)


# ---- falls --------------------------------------------------------------------------------


def is_fall_frame(im: np.ndarray) -> bool:
    """A near-black frame with bright dialog text in its lower third."""
    g = gray(im)
    if g.mean() >= BLACK_MEAN:
        return False
    band = g[int(WORK_H * 0.62):int(WORK_H * 0.95), int(WORK_W * 0.05):int(WORK_W * 0.78)]
    return (band >= DIALOG_TEXT_LUMA).mean() >= DIALOG_TEXT_SHARE


# ---- leg ends -----------------------------------------------------------------------------


def scene_mask() -> np.ndarray:
    m = np.full((WORK_H, WORK_W), 255, np.uint8)
    for x0, y0, x1, y1 in (PLAYER_BOX, MINIMAP_BOX, DIALOG_BOX):
        m[y0:y1, x0:x1] = 0
    return m


_ORB = None


def orb_match(ref: np.ndarray, run: np.ndarray) -> tuple[int, np.ndarray, np.ndarray]:
    """RANSAC-kept ORB matches from gray ref to gray run: (count, ref points, run points)."""
    global _ORB
    if _ORB is None:
        _ORB = cv2.ORB_create(ORB_FEATURES)
    mask = scene_mask()
    ka, da = _ORB.detectAndCompute(ref, mask)
    kb, db = _ORB.detectAndCompute(run, mask)
    empty = np.zeros((0, 2), np.float32)
    if da is None or db is None or len(ka) < 2 or len(kb) < 2:
        return 0, empty, empty
    pairs = cv2.BFMatcher(cv2.NORM_HAMMING).knnMatch(da, db, k=2)
    good = [p[0] for p in pairs if len(p) == 2 and p[0].distance < ORB_RATIO * p[1].distance]
    if len(good) < 4:
        return 0, empty, empty
    pa = np.float32([ka[m.queryIdx].pt for m in good])
    pb = np.float32([kb[m.trainIdx].pt for m in good])
    _, keep = cv2.findHomography(pa, pb, cv2.RANSAC, RANSAC_PX)
    if keep is None:
        return 0, empty, empty
    keep = keep.ravel().astype(bool)
    return int(keep.sum()), pa[keep], pb[keep]


def px_to_deg(dx_work: float) -> float:
    """Yaw of the run's camera minus the reference's from the far band's x shift (content
    moving left = the camera turned right)."""
    return -math.degrees(math.atan(dx_work * SCALE_TO_FULL / FOCAL_PX))


def far_yaw(ref: np.ndarray, run: np.ndarray, pa: np.ndarray, pb: np.ndarray):
    """(degrees, source) or (None, "")."""
    h = int(WORK_H * FAR_BAND)
    window = cv2.createHanningWindow((WORK_W, h), cv2.CV_32F)
    (dx, _), response = cv2.phaseCorrelate(ref[:h].astype(np.float32),
                                           run[:h].astype(np.float32), window)
    if response >= PC_MIN_RESPONSE:
        return px_to_deg(dx), "phase"
    if len(pa) == 0:
        return None, ""
    far = pa[:, 1] < h
    if far.sum() >= 3:
        return px_to_deg(float(np.median(pb[far, 0] - pa[far, 0]))), "orb-far"
    return px_to_deg(float(np.median(pb[:, 0] - pa[:, 0]))), "orb"


def grade_reference(check: dict, frames: list[dict], frame_dir: Path, wedged: bool) -> LegEnd:
    last = frames[-1]
    ref_path = padbridge_dir() / check["reference"]
    ref = gray(load_frame(ref_path))
    run = gray(load_frame(frame_dir / last["file"]))
    n, pa, pb = orb_match(ref, run)
    yaw, source = far_yaw(ref, run, pa, pb) if n >= MIN_INLIERS else (None, "")
    offset = float(check.get("yaw_offset_deg", 0.0))
    if n < MIN_INLIERS:
        why = f"not the waypoint: {n} matches < {MIN_INLIERS}"
    elif yaw is None or abs(yaw - offset) > YAW_TOL_DEG:
        why = f"yaw {yaw:+.0f} deg, waypoint {offset:+.0f} +- {YAW_TOL_DEG:.0f}"
    elif wedged:
        why = "at the waypoint but wedged on the way"
    else:
        why = f"{n} matches, yaw {yaw:+.0f} deg (waypoint {offset:+.0f})"
    passed = n >= MIN_INLIERS and yaw is not None and abs(yaw - offset) <= YAW_TOL_DEG and not wedged
    if wedged and not passed and not why.startswith("at the"):
        why += "; wedged"
    return LegEnd(passed, why, str(frame_dir / last["file"]), str(ref_path), n, yaw, source)


def grade_look_around(check: dict, frames: list[dict], frame_dir: Path, wedged: bool) -> LegEnd:
    refs = [padbridge_dir() / p for p in check["look_around"]]
    need = int(check.get("min_matched", 2))
    runs = [(r["file"], gray(load_frame(frame_dir / r["file"]))) for r in frames[::LOOK_STRIDE]]
    best_n, best_ref, best_run = 0, refs[0], frames[-1]["file"]
    matched = []
    for path in refs:
        ref = gray(load_frame(path))
        n, f = max(((orb_match(ref, g)[0], f) for f, g in runs), default=(0, ""))
        if n >= MIN_INLIERS:
            matched.append(path.stem)
        if n > best_n:
            best_n, best_ref, best_run = n, path, f
    passed = len(matched) >= need and not wedged
    why = f"{len(matched)} of {len(refs)} look-around frames seen (need {need})"
    if wedged:
        why += "; wedged"
    return LegEnd(passed, why, str(frame_dir / best_run), str(best_ref), best_n, matched=matched)


# ---- the run ------------------------------------------------------------------------------


def grade_run(run: Path, plan_path: Path | None, waypoints: dict | None) -> tuple[str, list[StepGrade]]:
    watch = json.loads((run / "watch_plan.json").read_text(encoding="utf-8"))
    checkpoint = watch.get("checkpoint", run.name)
    log = route_pace.read_jsonl(run / "watch_log.jsonl")
    last_ms = float(log[-1]["unix_ms"]) if log else 0.0
    events, _ = route_pace.plan_events(watch, last_ms)
    battles = route_pace.battle_spans(log)
    plan_path = plan_path or find_plan(checkpoint)
    held = held_events(json.loads(plan_path.read_text(encoding="utf-8"))) if plan_path else set()
    frame_dir = run / "frames"
    index = route_pace.read_jsonl(frame_dir / "index.jsonl") if (frame_dir / "index.jsonl").exists() else []
    checks = (waypoints or {}).get("steps", {})
    grades = []
    for e in events:
        lines = [r["line"] for r in log if e.start_ms <= r["unix_ms"] <= e.end_ms]
        g = StepGrade(e.id, (e.end_ms - e.start_ms) / 1000)
        g.battles = sum(BATTLE_START in l for l in lines)
        g.turns = sum(TURN_LINE in l for l in lines)
        g.noticed = sum(NOTICED_LINE in l for l in lines)
        frames = [r for r in index if r.get("step") == e.id]
        if e.id in held and frames:
            for r in frames:
                if outside(battles, r["unix_ms"]) and is_fall_frame(load_frame(frame_dir / r["file"])):
                    g.falls.append(round((r["unix_ms"] - e.start_ms) / 1000, 1))
            g.wedges = [(round((s - e.start_ms) / 1000, 1), round((t - s) / 1000, 1))
                        for s, t in step_wedges(frames, frame_dir, battles)]
        if e.id in checks and frames:
            check = checks[e.id]
            grade = grade_look_around if "look_around" in check else grade_reference
            g.leg_end = grade(check, frames, frame_dir, bool(g.wedges))
        grades.append(g)
    return checkpoint, grades


def verdict(grades: list[StepGrade]) -> str:
    legs = [g.leg_end for g in grades if g.leg_end is not None]
    bad = any(g.falls or g.wedges for g in grades)
    if bad or any(not l.passed for l in legs):
        return "FAIL"
    return "PASS" if legs else "no leg graded"


def report(checkpoint: str, run: Path, grades: list[StepGrade]) -> str:
    out = [f"{run.name} ({checkpoint}): {verdict(grades)}",
           f"{'event':<22} {'dur':>6} {'bat':>3} {'turn':>4} {'ntc':>3} {'falls':<10} {'wedges':<16} leg end"]
    for g in grades:
        wedges = " ".join(f"{s}s+{d}" for s, d in g.wedges) or "-"
        falls = " ".join(f"{s}s" for s in g.falls) or "-"
        leg = ""
        if g.leg_end:
            leg = ("PASS " if g.leg_end.passed else "FAIL ") + g.leg_end.why
        out.append(f"{g.id:<22} {g.dur_s:6.1f} {g.battles:3d} {g.turns:4d} {g.noticed:3d} "
                   f"{falls:<10} {wedges:<16} {leg}")
    return "\n".join(out)


def write_sheet(path: Path, grades: list[StepGrade]) -> bool:
    rows = []
    half = SHEET_WIDTH // 2
    size = (half, half * 9 // 16)
    for g in grades:
        if g.leg_end is None:
            continue
        pair = []
        for p, label in ((g.leg_end.frame, f"{g.id}: run"), (g.leg_end.reference, "waypoint")):
            im = cv2.resize(cv2.imread(p), size, interpolation=cv2.INTER_AREA)
            cv2.putText(im, label, (8, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 255), 2)
            pair.append(im)
        verdict_text = ("PASS " if g.leg_end.passed else "FAIL ") + g.leg_end.why
        cv2.putText(pair[0], verdict_text[:60], (8, size[1] - 10), cv2.FONT_HERSHEY_SIMPLEX, 0.45,
                    (0, 255, 0) if g.leg_end.passed else (0, 0, 255), 1)
        rows.append(np.hstack(pair))
    if not rows:
        return False
    cv2.imwrite(str(path), np.vstack(rows), [cv2.IMWRITE_JPEG_QUALITY, 80])
    return True


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("run_dir", type=Path)
    ap.add_argument("--plan", type=Path, help="the checkpoint's plan (default: found by its id)")
    ap.add_argument("--waypoints", type=Path, help="waypoint frames per event (JSON)")
    ap.add_argument("--out", type=Path, help="folder for sheet.jpg and grade.json")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)
    waypoints = json.loads(args.waypoints.read_text(encoding="utf-8")) if args.waypoints else None
    checkpoint, grades = grade_run(args.run_dir, args.plan, waypoints)
    result = {"run": args.run_dir.name, "checkpoint": checkpoint, "verdict": verdict(grades),
              "events": [asdict(g) for g in grades]}
    print(json.dumps(result, indent=1) if args.json else report(checkpoint, args.run_dir, grades))
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
        (args.out / "grade.json").write_text(json.dumps(result, indent=1), encoding="utf-8")
        if write_sheet(args.out / "sheet.jpg", grades):
            print(f"sheet: {args.out / 'sheet.jpg'}")
    return 0 if result["verdict"] != "FAIL" else 1


if __name__ == "__main__":
    sys.exit(main())
