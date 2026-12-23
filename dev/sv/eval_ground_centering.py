#!/usr/bin/env python3
"""Offline code-only evaluator for SV walkable-ground lateral centering.

Uses `video_to_plane.segment_surfaces` (3-surface Area Zero pixel classifier:
grass, rock_trail, cave_stone vs rock/wall and chasm/drop) to measure left,
centre and right walkable-ground shares plus wall/cliff hazard flags in the
lower half of each 640x360 frame, then replays the hysteresis-damped centering
controller across recorded Console A runs.

Usage:
  python3 dev/sv/eval_ground_centering.py --benchmark-default
  python3 dev/sv/eval_ground_centering.py --run-dir RUN_DIR --event arrow3_to_wp_06 --expected-sign 1
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_to_plane as v2p

# Working frame resolution (640x360) and lower-half sectors.
W, H = 640, 360
SECTOR_Y0, SECTOR_Y1 = 185, 325
SECTORS = {
    "L": (25, 240),
    "C": (240, 400),
    "R": (400, 615),
}

# Centering controller parameters (mirrors OCaml Sv_walk.Ground_centering).
ALPHA = 0.45
MIN_FLOOR = 0.05
ENTER_BALANCE = 0.145
EXIT_BALANCE = 0.115
GAIN_DEG = 28.0
MAX_DEG = 20.0
STEP_DEG = 2.5
HAZARD_WALK = 0.35
OPEN_WALK = 0.45


@dataclass(frozen=True)
class GroundReading:
    left_walkable: float
    center_walkable: float
    right_walkable: float
    left_rock: float
    right_rock: float
    left_drop: float
    right_drop: float
    left_hazard: bool
    right_hazard: bool


@dataclass(frozen=True)
class CenterState:
    ema: float = 0.0
    engaged: bool = False


def build_valid_mask(height: int = H, width: int = W) -> np.ndarray:
    """Lower-half mask excluding minimap (mirrored symmetrically) and player sprite."""
    valid = np.ones((height, width), dtype=bool)
    valid[228:, 495:] = False  # bottom-right minimap
    valid[228:, :145] = False  # symmetric mirror on bottom-left for zero L/R bias
    valid[220:, 275:365] = False  # player center column
    return valid


_VALID_MASK = build_valid_mask()


def measure_frame(bgr: np.ndarray) -> GroundReading:
    """Compute left/center/right walkable fractions and hazard flags on one frame."""
    if bgr.shape[0] != H or bgr.shape[1] != W:
        bgr = cv2.resize(bgr, (W, H), interpolation=cv2.INTER_AREA)
    segs = v2p.segment_surfaces(bgr)
    stats: Dict[str, Tuple[float, float, float]] = {}
    for key, (x0, x1) in SECTORS.items():
        m = _VALID_MASK[SECTOR_Y0:SECTOR_Y1, x0:x1]
        n = max(1, int(m.sum()))
        w = float(segs["walkable"][SECTOR_Y0:SECTOR_Y1, x0:x1][m].sum()) / n
        rk = float(segs["rock"][SECTOR_Y0:SECTOR_Y1, x0:x1][m].sum()) / n
        dr = float(segs["drop"][SECTOR_Y0:SECTOR_Y1, x0:x1][m].sum()) / n
        stats[key] = (w, rk, dr)

    lw, lrk, ldr = stats["L"]
    cw, _, _ = stats["C"]
    rw, rrk, rdr = stats["R"]
    left_hazard = lw < HAZARD_WALK and rw >= OPEN_WALK
    right_hazard = rw < HAZARD_WALK and lw >= OPEN_WALK
    return GroundReading(
        left_walkable=lw,
        center_walkable=cw,
        right_walkable=rw,
        left_rock=lrk,
        right_rock=rrk,
        left_drop=ldr,
        right_drop=rdr,
        left_hazard=left_hazard,
        right_hazard=right_hazard,
    )


def clamp_away_from_hazard(r: GroundReading, deg: float) -> float:
    """Block steering into a flagged wall/cliff side."""
    if deg < 0.0 and r.left_hazard:
        return 0.0
    if deg > 0.0 and r.right_hazard:
        return 0.0
    return deg


def step_centering(st: CenterState, r: GroundReading) -> Tuple[CenterState, float]:
    """Hysteresis-damped centering step matching OCaml Sv_walk.Ground_centering."""
    best = max(r.left_walkable, r.center_walkable, r.right_walkable)
    if best < MIN_FLOOR:
        return st, 0.0

    lr = r.left_walkable + r.right_walkable
    raw = (r.right_walkable - r.left_walkable) / lr if lr >= MIN_FLOOR else 0.0
    ema = ALPHA * raw + (1.0 - ALPHA) * st.ema

    single_hazard = r.left_hazard != r.right_hazard
    if abs(ema) >= ENTER_BALANCE or single_hazard:
        engaged = True
    elif abs(ema) <= EXIT_BALANCE:
        engaged = False
    else:
        engaged = st.engaged

    next_st = CenterState(ema=ema, engaged=engaged)
    if not engaged:
        return next_st, 0.0

    raw_deg = ema * GAIN_DEG
    quantized = round(raw_deg / STEP_DEG) * STEP_DEG
    if quantized == 0.0 and single_hazard:
        if r.left_hazard and ema >= 0.0:
            quantized = STEP_DEG
        elif r.right_hazard and ema <= 0.0:
            quantized = -STEP_DEG
    clamped = max(-MAX_DEG, min(MAX_DEG, quantized))
    return next_st, clamp_away_from_hazard(r, clamped)


def load_event_frames(run_dir: Path, event_name: str) -> List[Tuple[float, Path, bool]]:
    """Return [(t_rel_s, frame_path, in_battle)] for frames inside an event window."""
    watch_log = run_dir / "watch_log.jsonl"
    if not watch_log.is_file():
        raise FileNotFoundError(f"Missing watch_log.jsonl in {run_dir}")

    t0: Optional[float] = None
    t1: Optional[float] = None
    battles: List[Tuple[float, float]] = []
    b0: Optional[float] = None

    with watch_log.open("r", encoding="utf-8") as fh:
        for line in fh:
            row = json.loads(line)
            msg = row["line"]
            ts = float(row["unix_ms"])
            if f"{event_name}: start" in msg:
                t0 = ts
            elif f"{event_name}: done" in msg or f"{event_name}: failed" in msg:
                t1 = ts
            if "wild battle interrupted" in msg:
                b0 = ts
            elif "going on after a wild battle" in msg and b0 is not None:
                battles.append((b0, ts))
                b0 = None

    if t0 is None or t1 is None:
        raise RuntimeError(f"Event {event_name!r} start/end not found in {watch_log}")

    frame_paths = sorted(Path(p) for p in glob.glob(str(run_dir / "frames" / "*.jpg")))
    selected: List[Tuple[float, Path, bool]] = []
    for fp in frame_paths:
        tms = os.path.getmtime(fp) * 1000.0
        if t0 <= tms <= t1:
            in_battle = any(a <= tms <= b for a, b in battles)
            selected.append(((tms - t0) / 1000.0, fp, in_battle))
    return selected


def evaluate_event(
    run_dir: Path,
    event_name: str,
    expected_sign: int,
    label: str,
    approach_window_s: float = 10.0,
) -> Dict:
    """Replay centering controller on one recorded leg and compute code-only metrics.

    expected_sign: +1 for left hazard (steer right), -1 for right hazard (steer left),
                   0 for clean centered leg (measure false-positive rate).
    """
    frames = load_event_frames(run_dir, event_name)
    if not frames:
        raise RuntimeError(f"No frames found for {event_name} in {run_dir}")

    st = CenterState()
    trace: List[Dict] = []
    for t_s, fp, in_battle in frames:
        if in_battle:
            st = CenterState()
            continue
        bgr = cv2.imread(str(fp))
        if bgr is None:
            continue
        r = measure_frame(bgr)
        st, deg = step_centering(st, r)
        trace.append(
            {
                "t_s": round(t_s, 3),
                "deg": deg,
                "ema": round(st.ema, 4),
                "L": round(r.left_walkable, 3),
                "C": round(r.center_walkable, 3),
                "R": round(r.right_walkable, 3),
                "l_haz": r.left_hazard,
                "r_haz": r.right_hazard,
            }
        )

    t_end = trace[-1]["t_s"]
    active = [row for row in trace if row["deg"] != 0.0]
    approach = [row for row in active if row["t_s"] >= t_end - approach_window_s]

    if expected_sign == 0:
        fp_rate = len(active) / max(1, len(trace))
        return {
            "label": label,
            "event": event_name,
            "expected_sign": 0,
            "walk_frames": len(trace),
            "active_frames": len(active),
            "fp_rate": round(fp_rate, 4),
            "max_abs_deg": max((abs(r["deg"]) for r in trace), default=0.0),
        }

    correct_all = sum(1 for r in active if (r["deg"] > 0) == (expected_sign > 0))
    correct_approach = sum(1 for r in approach if (r["deg"] > 0) == (expected_sign > 0))
    first_approach = next((r for r in approach if (r["deg"] > 0) == (expected_sign > 0)), None)
    peak_approach = max(
        (r for r in approach if (r["deg"] > 0) == (expected_sign > 0)),
        key=lambda r: abs(r["deg"]),
        default=None,
    )

    return {
        "label": label,
        "event": event_name,
        "expected_sign": expected_sign,
        "walk_frames": len(trace),
        "active_frames": len(active),
        "approach_active": len(approach),
        "sign_acc_all": round(correct_all / max(1, len(active)), 4) if active else 0.0,
        "sign_acc_approach": round(correct_approach / max(1, len(approach)), 4) if approach else 0.0,
        "first_lead_s": round(t_end - first_approach["t_s"], 2) if first_approach else None,
        "peak_lead_s": round(t_end - peak_approach["t_s"], 2) if peak_approach else None,
        "peak_deg": peak_approach["deg"] if peak_approach else 0.0,
    }


DEFAULT_CASES = [
    (
        "2026-12-22-20.08-area-zero-station-2-to-station-3-testing-17",
        "arrow2_to_wp_04",
        0,
        "testing-17 arrow2 (clean, med_cte=+0.20s)",
    ),
    (
        "2026-12-22-20.08-area-zero-station-2-to-station-3-testing-17",
        "arrow3_to_wp_06",
        1,
        "testing-17 arrow3 (left rock wall)",
    ),
    (
        "2026-12-22-20.08-area-zero-station-2-to-station-3-testing-15",
        "arrow2_to_wp_04",
        1,
        "testing-15 arrow2 (left ledge fall)",
    ),
    (
        "2026-12-22-20.08-area-zero-station-2-to-station-3-testing-16",
        "arrow4_to_wp_09",
        -1,
        "testing-16 arrow4 (right rock wall)",
    ),
]


def format_result(res: Dict) -> str:
    if res["expected_sign"] == 0:
        return (
            f"{res['label']:44s} | n={res['walk_frames']:3d} "
            f"active={res['active_frames']:2d} FP={res['fp_rate']*100:5.1f}% "
            f"max_deg={res['max_abs_deg']:4.1f}"
        )
    dir_str = "+R" if res["expected_sign"] > 0 else "-L"
    lead = f"{res['first_lead_s']:.2f}s" if res["first_lead_s"] is not None else "NONE"
    peak_lead = f"{res['peak_lead_s']:.2f}s" if res["peak_lead_s"] is not None else "NONE"
    return (
        f"{res['label']:44s} | n={res['walk_frames']:3d} "
        f"act={res['approach_active']:2d} dir={dir_str} "
        f"sign_acc={res['sign_acc_approach']*100:5.1f}% "
        f"lead={lead:>6s} peak={res['peak_deg']:+5.1f}deg (@{peak_lead})"
    )


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="Offline walkable-ground centering evaluator.")
    ap.add_argument("--benchmark-default", action="store_true", help="Run default Console A benchmark suite.")
    ap.add_argument(
        "--runs-root",
        type=Path,
        default=Path(os.environ.get("GAMEPILOT_RUNS_DIR", str(Path.home() / ".local/share/gamepilot/runs"))),
        help="Root directory containing recorded runs.",
    )
    ap.add_argument("--run-dir", type=Path, help="Single run directory to evaluate.")
    ap.add_argument("--event", help="Event name inside watch_log.jsonl (with --run-dir).")
    ap.add_argument("--expected-sign", type=int, choices=(-1, 0, 1), default=0)
    ap.add_argument("--json", action="store_true", help="Emit JSON summary.")
    args = ap.parse_args(argv)

    results: List[Dict] = []
    if args.benchmark_default:
        for run_name, ev, sign, label in DEFAULT_CASES:
            results.append(evaluate_event(args.runs_root / run_name, ev, sign, label))
    elif args.run_dir and args.event:
        results.append(
            evaluate_event(args.run_dir, args.event, args.expected_sign, f"{args.run_dir.name} {args.event}")
        )
    else:
        ap.print_help()
        return 2

    if args.json:
        print(json.dumps(results, indent=2))
    else:
        for res in results:
            print(format_result(res))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
