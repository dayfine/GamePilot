#!/usr/bin/env python3
"""Stage 4: Code-only (zero-token) Plane & Trajectory to Route Compiler for SV Area Zero.

Given a Stage 1 `video_odometry.py` JSON (or raw `--frames-dir` + `--t-start`/`--t-end`)
and a Stage 2B `video_to_plane.py` `.plane.json`, automatically generates:
  1. A ready-to-compile `gamepilot-sv-route/1` JSON (`--out-route`) compatible with
     `dev/sv/az_poc_loop.py compile`.
  2. Auto-selected, C++ `probe_images`-validated 640x360 PNG `keyframe_steer`
     waypoint assets (`--assets-dir`).

Pipeline steps:
  1. Simplify the trajectory via RDP into timestamped `timed_sticks`
     (`[0.0, 1.0, +-1.0, 0.0, turn_ms]` at `0.088 deg/ms` + straight holds
     `[0.0, 1.0, 0.0, 0.0, hold_ms]`), filtering out brief cancelling dodge
     pairs (e.g. a quick R/L or L/R pair within 3.0 s that nets out).
  2. Segment the cleaned stick sequence into balanced `<= 25 s` arrows
     without splitting camera turns.
  3. For each straight hold `>= 3.5 s`, pick a candidate frame from the middle
     of that segment (falling back to 35% / 65% if needed), score it via C++
     `probe_images` (`core.keyframe_match@1`) for:
       - High self-segment SIFT inliers (`>= 25` median on neighbouring frames),
       - Low false-positive inliers (`< 12` max on frames from other segments),
       - Non-overlapping `from_ms..until_ms` windows with `>= 400 ms` buffer
         away from every `timed_sticks` turn.
  4. Save passing 640x360 keyframe PNGs to `--assets-dir` and emit the route JSON.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_odometry as vo

REPO_ROOT = Path(__file__).resolve().parents[2]

# Exact C++ core.keyframe_match@1 ROI and exclusion masks matching verify_plan_offline.py
KEYFRAME_BOX = {"x": 0.0, "y": 0.0, "w": 1.0, "h": 250.0 / 360.0}
KEYFRAME_EXCLUDE = [
    {"x": 270.0 / 640.0, "y": 120.0 / 360.0, "w": 100.0 / 640.0, "h": 240.0 / 360.0},
    {"x": 500.0 / 640.0, "y": 230.0 / 360.0, "w": 140.0 / 640.0, "h": 130.0 / 360.0},
]

DEFAULT_MAX_ARROW_S = 25.0
DEFAULT_MIN_STRAIGHT_S = 3.5
DEFAULT_MIN_SELF_INLIERS = 25
DEFAULT_MAX_FP_INLIERS = 12
DEFAULT_TURN_BUFFER_MS = 400
DEFAULT_DODGE_WINDOW_S = 3.0
DEFAULT_MIN_TURN_DEG = 3.0
DEFAULT_MIN_SEG_S = 0.35
DEFAULT_RDP_EPS = 0.8


def default_probe_images() -> Path:
    """Resolve default probe_images binary from env or repo build tree."""
    env = os.environ.get("GAMEPILOT_PROBE_IMAGES")
    if env:
        return Path(env)
    return REPO_ROOT / "daemon" / "build" / "probe_images"


def _make_seg(
    rx: float,
    ms: int,
    t0_s: float,
    t1_s: float,
    start_xy: Tuple[float, float],
    end_xy: Tuple[float, float],
    yaw_deg: float,
    orig_seg_id: int = -1,
) -> Dict[str, Any]:
    return {
        "stick": [0.0, 1.0, float(rx), 0.0, int(ms)],
        "rx": float(rx),
        "ms": int(ms),
        "t0_s": float(t0_s),
        "t1_s": float(t1_s),
        "start_xy": [float(start_xy[0]), float(start_xy[1])],
        "end_xy": [float(end_xy[0]), float(end_xy[1])],
        "yaw_deg": float(yaw_deg),
        "orig_seg_id": int(orig_seg_id),
    }


def trajectory_to_stick_segments(
    traj: Sequence[Dict[str, Any]],
    *,
    rdp_eps: float = DEFAULT_RDP_EPS,
    yaw_rate_deg_per_ms: float = vo.CAM_YAW_RATE_DEG_PER_MS,
    min_turn_deg: float = DEFAULT_MIN_TURN_DEG,
    min_seg_s: float = DEFAULT_MIN_SEG_S,
) -> List[Dict[str, Any]]:
    """Simplify a Stage 1 trajectory via RDP into timestamped stick segments.

    Each segment carries:
      - stick: [0.0, 1.0, rx, 0.0, duration_ms]
      - rx: -1.0, 0.0, or +1.0
      - ms: duration in milliseconds
      - t0_s, t1_s: corresponding source timestamps
      - start_xy, end_xy: 2D coordinates in walking-seconds
      - yaw_deg: heading at segment end
    """
    if len(traj) < 2:
        return []

    pts = [(float(p["x"]), float(p["y"])) for p in traj]
    uniq_idx = [0]
    for i in range(1, len(pts)):
        if math.hypot(pts[i][0] - pts[uniq_idx[-1]][0], pts[i][1] - pts[uniq_idx[-1]][1]) > 1e-4:
            uniq_idx.append(i)
    if len(uniq_idx) < 2:
        return []

    uniq_pts = [pts[i] for i in uniq_idx]
    kept_local = vo.rdp_simplify(uniq_pts, eps=rdp_eps)
    kept_idx = [uniq_idx[k] for k in kept_local]

    merged_idx = [kept_idx[0]]
    for idx in kept_idx[1:-1]:
        px, py = pts[merged_idx[-1]]
        qx, qy = pts[idx]
        if math.hypot(qx - px, qy - py) >= min_seg_s:
            merged_idx.append(idx)
    if kept_idx[-1] != merged_idx[-1]:
        merged_idx.append(kept_idx[-1])

    segments: List[Dict[str, Any]] = []
    cur_heading = float(traj[merged_idx[0]].get("yaw_deg", 0.0))

    for i0, i1 in zip(merged_idx, merged_idx[1:]):
        p0, p1 = pts[i0], pts[i1]
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        seg_len = math.hypot(dx, dy)
        if seg_len < 1e-3:
            continue
        t0 = float(traj[i0]["t_s"])
        t1 = float(traj[i1]["t_s"])
        dt_span = max(0.0, t1 - t0)

        target_bearing = math.degrees(math.atan2(dx, dy))
        delta = vo.wrap_deg(target_bearing - cur_heading)
        total_ms = max(1, int(round(seg_len * 1000.0)))

        turn_ms = 0
        rx = 0.0
        if abs(delta) >= min_turn_deg:
            turn_ms = int(round(abs(delta) / yaw_rate_deg_per_ms))
            rx = 1.0 if delta > 0.0 else -1.0

        if turn_ms > 0:
            turn_frac = min(1.0, turn_ms / max(total_ms, turn_ms))
            t_mid = t0 + dt_span * turn_frac
            mid_xy = (p0[0] + dx * turn_frac, p0[1] + dy * turn_frac)
            cur_heading = cur_heading + rx * yaw_rate_deg_per_ms * turn_ms
            segments.append(_make_seg(rx, turn_ms, t0, t_mid, p0, mid_xy, cur_heading))
        else:
            t_mid = t0
            mid_xy = p0

        hold_ms = total_ms - turn_ms
        if hold_ms > 0:
            segments.append(_make_seg(0.0, hold_ms, t_mid, t1, mid_xy, p1, cur_heading))

    return segments


def _coalesce_segments(segments: Sequence[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Merge adjacent straight holds or adjacent same-direction turns."""
    out: List[Dict[str, Any]] = []
    for seg in segments:
        if seg["ms"] <= 0:
            continue
        if out and abs(out[-1]["rx"] - seg["rx"]) < 1e-6:
            prev = out[-1]
            new_ms = prev["ms"] + seg["ms"]
            out[-1] = _make_seg(
                prev["rx"],
                new_ms,
                prev["t0_s"],
                seg["t1_s"],
                (prev["start_xy"][0], prev["start_xy"][1]),
                (seg["end_xy"][0], seg["end_xy"][1]),
                seg["yaw_deg"],
            )
        else:
            out.append(dict(seg))
    return out


def filter_dodge_pairs(
    segments: Sequence[Dict[str, Any]],
    *,
    dodge_window_s: float = DEFAULT_DODGE_WINDOW_S,
    yaw_rate_deg_per_ms: float = vo.CAM_YAW_RATE_DEG_PER_MS,
    min_turn_deg: float = DEFAULT_MIN_TURN_DEG,
) -> Tuple[List[Dict[str, Any]], int]:
    """Filter out brief opposite-sign turn pairs (R/L or L/R) within dodge_window_s that net out.

    Returns (cleaned_segments, num_pairs_filtered).
    """
    window_ms = int(round(dodge_window_s * 1000.0))
    segs = _coalesce_segments(segments)
    filtered_count = 0

    changed = True
    while changed:
        changed = False
        out: List[Dict[str, Any]] = []
        i = 0
        n = len(segs)
        while i < n:
            # Pattern A: Turn1, Hold, Turn2 with opposite signs within window_ms
            if (
                i + 2 < n
                and abs(segs[i]["rx"]) > 0.5
                and abs(segs[i + 1]["rx"]) < 0.1
                and abs(segs[i + 2]["rx"]) > 0.5
                and segs[i]["rx"] * segs[i + 2]["rx"] < 0.0
            ):
                s_a, s_h, s_b = segs[i], segs[i + 1], segs[i + 2]
                total_ms = s_a["ms"] + s_h["ms"] + s_b["ms"]
                if total_ms <= window_ms:
                    net_ms = s_a["ms"] - s_b["ms"]
                    max_turn = max(s_a["ms"], s_b["ms"])
                    net_deg = abs(net_ms) * yaw_rate_deg_per_ms
                    if net_deg < min_turn_deg or abs(net_ms) <= 0.45 * max_turn:
                        if net_deg < min_turn_deg:
                            out.append(
                                _make_seg(
                                    0.0,
                                    total_ms,
                                    s_a["t0_s"],
                                    s_b["t1_s"],
                                    tuple(s_a["start_xy"]),
                                    tuple(s_b["end_xy"]),
                                    s_b["yaw_deg"],
                                )
                            )
                        else:
                            res_rx = s_a["rx"] if net_ms > 0 else s_b["rx"]
                            res_ms = abs(net_ms)
                            hold_ms = total_ms - res_ms
                            frac = res_ms / max(1, total_ms)
                            t_mid = s_a["t0_s"] + (s_b["t1_s"] - s_a["t0_s"]) * frac
                            mid_xy = (
                                s_a["start_xy"][0] + (s_b["end_xy"][0] - s_a["start_xy"][0]) * frac,
                                s_a["start_xy"][1] + (s_b["end_xy"][1] - s_a["start_xy"][1]) * frac,
                            )
                            out.append(
                                _make_seg(
                                    res_rx,
                                    res_ms,
                                    s_a["t0_s"],
                                    t_mid,
                                    tuple(s_a["start_xy"]),
                                    mid_xy,
                                    s_b["yaw_deg"],
                                )
                            )
                            if hold_ms > 0:
                                out.append(
                                    _make_seg(
                                        0.0,
                                        hold_ms,
                                        t_mid,
                                        s_b["t1_s"],
                                        mid_xy,
                                        tuple(s_b["end_xy"]),
                                        s_b["yaw_deg"],
                                    )
                                )
                        filtered_count += 1
                        i += 3
                        changed = True
                        continue

            # Pattern B: Adjacent opposite-sign turns Turn1, Turn2 within window_ms
            if (
                i + 1 < n
                and abs(segs[i]["rx"]) > 0.5
                and abs(segs[i + 1]["rx"]) > 0.5
                and segs[i]["rx"] * segs[i + 1]["rx"] < 0.0
            ):
                s_a, s_b = segs[i], segs[i + 1]
                total_ms = s_a["ms"] + s_b["ms"]
                if total_ms <= window_ms:
                    net_ms = s_a["ms"] - s_b["ms"]
                    max_turn = max(s_a["ms"], s_b["ms"])
                    net_deg = abs(net_ms) * yaw_rate_deg_per_ms
                    if net_deg < min_turn_deg or abs(net_ms) <= 0.45 * max_turn:
                        if net_deg < min_turn_deg:
                            out.append(
                                _make_seg(
                                    0.0,
                                    total_ms,
                                    s_a["t0_s"],
                                    s_b["t1_s"],
                                    tuple(s_a["start_xy"]),
                                    tuple(s_b["end_xy"]),
                                    s_b["yaw_deg"],
                                )
                            )
                        else:
                            res_rx = s_a["rx"] if net_ms > 0 else s_b["rx"]
                            res_ms = abs(net_ms)
                            hold_ms = total_ms - res_ms
                            frac = res_ms / max(1, total_ms)
                            t_mid = s_a["t0_s"] + (s_b["t1_s"] - s_a["t0_s"]) * frac
                            mid_xy = (
                                s_a["start_xy"][0] + (s_b["end_xy"][0] - s_a["start_xy"][0]) * frac,
                                s_a["start_xy"][1] + (s_b["end_xy"][1] - s_a["start_xy"][1]) * frac,
                            )
                            out.append(
                                _make_seg(
                                    res_rx,
                                    res_ms,
                                    s_a["t0_s"],
                                    t_mid,
                                    tuple(s_a["start_xy"]),
                                    mid_xy,
                                    s_b["yaw_deg"],
                                )
                            )
                            if hold_ms > 0:
                                out.append(
                                    _make_seg(
                                        0.0,
                                        hold_ms,
                                        t_mid,
                                        s_b["t1_s"],
                                        mid_xy,
                                        tuple(s_b["end_xy"]),
                                        s_b["yaw_deg"],
                                    )
                                )
                        filtered_count += 1
                        i += 2
                        changed = True
                        continue

            out.append(segs[i])
            i += 1
        segs = _coalesce_segments(out)

    return segs, filtered_count


def _split_straight_segment(seg: Dict[str, Any], first_ms: int) -> Tuple[Dict[str, Any], Dict[str, Any]]:
    """Split a straight-hold segment at first_ms, linearly interpolating time and XY."""
    total_ms = seg["ms"]
    first_ms = max(1, min(total_ms - 1, int(first_ms)))
    second_ms = total_ms - first_ms
    frac = first_ms / float(total_ms)
    t_mid = seg["t0_s"] + (seg["t1_s"] - seg["t0_s"]) * frac
    mx = seg["start_xy"][0] + (seg["end_xy"][0] - seg["start_xy"][0]) * frac
    my = seg["start_xy"][1] + (seg["end_xy"][1] - seg["start_xy"][1]) * frac
    oid = int(seg.get("orig_seg_id", -1))
    s1 = _make_seg(0.0, first_ms, seg["t0_s"], t_mid, tuple(seg["start_xy"]), (mx, my), seg["yaw_deg"], oid)
    s2 = _make_seg(0.0, second_ms, t_mid, seg["t1_s"], (mx, my), tuple(seg["end_xy"]), seg["yaw_deg"], oid)
    return s1, s2


def segment_into_arrows(
    segments: Sequence[Dict[str, Any]],
    *,
    max_arrow_s: float = DEFAULT_MAX_ARROW_S,
    min_straight_s: float = DEFAULT_MIN_STRAIGHT_S,
) -> List[List[Dict[str, Any]]]:
    """Partition cleaned stick segments into balanced <= max_arrow_s arrows.

    Never splits a camera turn; splits long straight holds only when both halves
    remain >= min_straight_s (or when a single hold exceeds max_arrow_s).
    """
    if not segments:
        return []

    max_ms = int(round(max_arrow_s * 1000.0))
    min_split_ms = int(round(min_straight_s * 1000.0))
    total_ms = sum(s["ms"] for s in segments)
    n_target = max(1, int(math.ceil(total_ms / float(max_ms))))
    target_ms = total_ms / float(n_target)

    queue: List[Dict[str, Any]] = [{**s, "orig_seg_id": i} for i, s in enumerate(segments)]
    arrows: List[List[Dict[str, Any]]] = []
    cur: List[Dict[str, Any]] = []
    cur_ms = 0

    idx = 0
    while idx < len(queue):
        seg = queue[idx]
        is_turn = abs(seg["rx"]) > 0.1
        on_last_target = (len(arrows) + 1) >= n_target

        if is_turn:
            # Never split a turn; if it overflows max_ms, close current arrow first.
            if cur and cur_ms + seg["ms"] > max_ms:
                arrows.append(cur)
                cur = []
                cur_ms = 0
                continue
            cur.append(seg)
            cur_ms += seg["ms"]
            idx += 1
            continue

        # Straight hold
        if seg["ms"] > max_ms and cur_ms == 0:
            # Single hold longer than max_ms: split into equal parts <= max_ms
            n_parts = int(math.ceil(seg["ms"] / float(max_ms)))
            part_ms = int(round(seg["ms"] / float(n_parts)))
            s1, s2 = _split_straight_segment(seg, part_ms)
            queue[idx] = s1
            queue.insert(idx + 1, s2)
            continue

        if cur_ms + seg["ms"] <= max_ms:
            if not on_last_target and (cur_ms + seg["ms"]) > target_ms:
                desired_first = int(round(target_ms - cur_ms))
                if (
                    desired_first >= min_split_ms
                    and (seg["ms"] - desired_first) >= min_split_ms
                    and (cur_ms + desired_first) <= max_ms
                ):
                    s1, s2 = _split_straight_segment(seg, desired_first)
                    cur.append(s1)
                    arrows.append(cur)
                    cur = []
                    cur_ms = 0
                    queue[idx] = s2
                    continue
                if cur and cur_ms >= 0.72 * target_ms and (cur_ms + seg["ms"]) > 1.15 * target_ms:
                    arrows.append(cur)
                    cur = []
                    cur_ms = 0
                    continue
            cur.append(seg)
            cur_ms += seg["ms"]
            idx += 1
            continue

        # cur_ms + seg["ms"] > max_ms
        avail = max_ms - cur_ms
        if avail >= min_split_ms and (seg["ms"] - avail) >= min_split_ms:
            desired = int(round(target_ms - cur_ms)) if not on_last_target else avail
            split_at = min(avail, max(min_split_ms, desired))
            if (seg["ms"] - split_at) >= min_split_ms:
                s1, s2 = _split_straight_segment(seg, split_at)
                cur.append(s1)
                arrows.append(cur)
                cur = []
                cur_ms = 0
                queue[idx] = s2
                continue

        if cur:
            arrows.append(cur)
            cur = []
            cur_ms = 0
            continue

        # Fallback: cur is empty and seg["ms"] <= max_ms already handled above
        cur.append(seg)
        cur_ms += seg["ms"]
        idx += 1

    if cur:
        arrows.append(cur)

    # Post-pass: move any trailing camera turn segment from the end of
    # arrows[i] to the start of arrows[i + 1], so a late wild-Pokemon alert
    # never drops a required turn.
    for i in range(len(arrows) - 1):
        while arrows[i] and abs(arrows[i][-1]["rx"]) > 0.1:
            arrows[i + 1].insert(0, arrows[i].pop())
    arrows = [a for a in arrows if a]

    return arrows


def compute_straight_windows(
    arrow_segs: Sequence[Dict[str, Any]],
    *,
    min_straight_s: float = DEFAULT_MIN_STRAIGHT_S,
    turn_buffer_ms: int = DEFAULT_TURN_BUFFER_MS,
) -> List[Dict[str, Any]]:
    """Find eligible straight holds (>= min_straight_s) and safe keyframe_steer windows.

    Every returned window [from_ms, until_ms] keeps >= turn_buffer_ms away from
    any timed_sticks camera turn and is strictly non-overlapping.
    """
    min_ms = int(round(min_straight_s * 1000.0))
    total_ms = sum(s["ms"] for s in arrow_segs)

    spans: List[Tuple[int, int, Dict[str, Any]]] = []
    turn_spans: List[Tuple[int, int]] = []
    cursor = 0
    for seg in arrow_segs:
        t0, t1 = cursor, cursor + seg["ms"]
        spans.append((t0, t1, seg))
        if abs(seg["rx"]) > 0.1 and seg["ms"] > 0:
            turn_spans.append((t0, t1))
        cursor = t1

    windows: List[Dict[str, Any]] = []
    prev_until = 0
    for seg_i, (s0, s1, seg) in enumerate(spans):
        if abs(seg["rx"]) > 0.1:
            continue
        if seg["ms"] < min_ms:
            continue

        w_from = s0
        w_until = s1
        # Enforce >= turn_buffer_ms buffer from every camera turn in this arrow
        for t0, t1 in turn_spans:
            if t1 <= s0:
                w_from = max(w_from, t1 + turn_buffer_ms)
            if t0 >= s1:
                w_until = min(w_until, t0 - turn_buffer_ms)

        # Keep clean start/end margin at arrow edges too
        if s0 == 0:
            w_from = max(w_from, turn_buffer_ms)
        if s1 == total_ms:
            w_until = min(w_until, max(w_from, total_ms - 200))

        # Guarantee non-overlapping with previous window
        if windows:
            w_from = max(w_from, prev_until + 100)

        if w_until - w_from < 1000:
            continue

        prev_until = w_until
        windows.append(
            {
                "seg_idx": seg_i,
                "orig_seg_id": int(seg.get("orig_seg_id", seg_i)),
                "from_ms": int(w_from),
                "until_ms": int(w_until),
                "seg_ms": int(seg["ms"]),
                "t0_s": float(seg["t0_s"]),
                "t1_s": float(seg["t1_s"]),
            }
        )
    return windows


def _run_probe_images_keyframes(
    probe_bin: Path,
    cand_pngs: Sequence[Tuple[str, Path]],
    eval_images: Sequence[Path],
) -> Dict[str, List[Dict[str, Any]]]:
    """Run C++ probe_images core.keyframe_match@1 for all candidate PNGs on eval_images.

    Returns dict mapping cand_name -> list of hit dicts aligned with eval_images.
    """
    if not cand_pngs or not eval_images:
        return {name: [] for name, _ in cand_pngs}

    with tempfile.TemporaryDirectory(prefix="gp_p2r_") as td:
        td_path = Path(td)
        probes: List[Dict[str, Any]] = []
        ref_loc: Dict[str, Tuple[str, int]] = {}

        for name, src_path in cand_pngs:
            dst = td_path / name
            if src_path.resolve() != dst.resolve():
                dst.write_bytes(src_path.read_bytes())

        names = [name for name, _ in cand_pngs]
        for chunk_idx in range(0, len(names), 8):
            chunk = names[chunk_idx : chunk_idx + 8]
            pid = f"p2r_kf_{chunk_idx // 8}"
            for i, name in enumerate(chunk):
                ref_loc[name] = (pid, i)
            probes.append(
                {
                    "id": pid,
                    "kind": "core.keyframe_match@1",
                    "box": KEYFRAME_BOX,
                    "delivery": "latest",
                    "exclude": KEYFRAME_EXCLUDE,
                    "features": 1500,
                    "min_dt_ms": 0.0,
                    "ransac_px": 6.0,
                    "ratio": 0.75,
                    "references": chunk,
                    "work_width": vo.WORK_W,
                }
            )

        spec_path = td_path / "probes.json"
        spec_path.write_text(json.dumps({"probes": probes}), encoding="utf-8")

        cmd = [
            str(probe_bin),
            "--spec",
            str(spec_path),
            "--viewport",
            "native",
            "--game-size",
            "1920x1080",
            "--dt-ms",
            "250",
            *[str(p) for p in eval_images],
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0:
            raise RuntimeError(
                f"probe_images failed (rc={proc.returncode}): {proc.stderr.strip()}"
            )

        rows: List[Dict[str, Any]] = []
        for line in proc.stdout.splitlines():
            s = line.strip()
            if s:
                rows.append(json.loads(s))

        hits_by_cand: Dict[str, List[Dict[str, Any]]] = {name: [] for name in names}
        for row in rows:
            probes_out = row.get("probes") or {}
            for name in names:
                pid, ref_i = ref_loc[name]
                hits = (probes_out.get(pid) or {}).get("hits") or []
                if ref_i < len(hits):
                    hits_by_cand[name].append(hits[ref_i])
                else:
                    hits_by_cand[name].append({"inliers": 0, "scale": 1.0, "dx": 0.0})
        return hits_by_cand


def _pick_valid_frame_near(
    entries: Sequence[Tuple[float, str]],
    target_t: float,
    t_min: float,
    t_max: float,
) -> Optional[Tuple[float, str, np.ndarray]]:
    """Return closest non-blank, non-dialog 640x360 frame to target_t within [t_min, t_max]."""
    in_seg = [(abs(t - target_t), t, p) for t, p in entries if t_min <= t <= t_max]
    in_seg.sort(key=lambda item: item[0])
    for _, t_s, path in in_seg[:5]:
        img = cv2.imread(path)
        if img is None:
            continue
        if img.shape[1] != vo.WORK_W or img.shape[0] != vo.WORK_H:
            img = cv2.resize(img, (vo.WORK_W, vo.WORK_H), interpolation=cv2.INTER_AREA)
        gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
        if vo.is_fade_or_blank(gray) or vo.is_battle_or_dialog_frame(img):
            continue
        return t_s, path, img
    return None


def select_and_score_keyframes(
    arrows: Sequence[List[Dict[str, Any]]],
    frame_entries: Sequence[Tuple[float, str]],
    *,
    probe_bin: Path,
    asset_prefix: str,
    assets_dir: Optional[Path] = None,
    min_straight_s: float = DEFAULT_MIN_STRAIGHT_S,
    turn_buffer_ms: int = DEFAULT_TURN_BUFFER_MS,
    min_self_inliers: int = DEFAULT_MIN_SELF_INLIERS,
    max_fp_inliers: int = DEFAULT_MAX_FP_INLIERS,
) -> Tuple[List[List[Dict[str, Any]]], List[Dict[str, Any]]]:
    """Select and C++ probe_images-score keyframe_steer waypoints for every arrow.

    Returns:
      - waypoints_per_arrow: list aligned with `arrows`, each a list of keyframe_steer waypoint dicts
      - score_report: detailed per-candidate scoring metrics
    """
    # Step 1: Collect all eligible straight windows across all arrows
    all_windows: List[Dict[str, Any]] = []
    for arrow_i, arrow_segs in enumerate(arrows):
        wins = compute_straight_windows(
            arrow_segs,
            min_straight_s=min_straight_s,
            turn_buffer_ms=turn_buffer_ms,
        )
        for win_j, w in enumerate(wins):
            w_copy = dict(w)
            w_copy["arrow_idx"] = arrow_i
            w_copy["win_idx"] = win_j
            all_windows.append(w_copy)

    if not all_windows or not frame_entries:
        return [[] for _ in arrows], []

    # Step 2: For each window, pick middle candidate (50%) plus fallback (35%, 65%),
    # and collect self-segment neighbours & other-segment sample frames.
    with tempfile.TemporaryDirectory(prefix="gp_p2r_cands_") as cand_td:
        cand_td_path = Path(cand_td)
        cand_specs: List[Dict[str, Any]] = []
        eval_path_to_idx: Dict[str, int] = {}
        eval_paths: List[Path] = []

        def register_eval(p_str: str) -> int:
            if p_str not in eval_path_to_idx:
                eval_path_to_idx[p_str] = len(eval_paths)
                eval_paths.append(Path(p_str))
            return eval_path_to_idx[p_str]

        # Pre-sample 3 representative interior frames (25%, 50%, 75%) per window for cross-segment FP checks
        win_rep_frames: List[List[Tuple[float, int]]] = []
        for w in all_windows:
            t0, t1 = w["t0_s"], w["t1_s"]
            span = max(0.1, t1 - t0)
            reps: List[Tuple[float, int]] = []
            seen_p: set[str] = set()
            for frac in (0.25, 0.50, 0.75):
                picked = _pick_valid_frame_near(frame_entries, t0 + frac * span, t0, t1)
                if picked is not None and picked[1] not in seen_p:
                    seen_p.add(picked[1])
                    reps.append((picked[0], register_eval(picked[1])))
            win_rep_frames.append(reps)

        for g_idx, w in enumerate(all_windows):
            t0, t1 = w["t0_s"], w["t1_s"]
            span = max(0.1, t1 - t0)
            in_seg = [(t, p) for t, p in frame_entries if t0 <= t <= t1]
            if len(in_seg) < 2:
                continue

            # Pick middle first; fallbacks at 35% and 65%
            picked_cands: List[Tuple[float, float, str, np.ndarray]] = []
            seen_cand_paths: set[str] = set()
            for frac in (0.50, 0.35, 0.65):
                picked = _pick_valid_frame_near(frame_entries, t0 + frac * span, t0, t1)
                if picked is not None and picked[1] not in seen_cand_paths:
                    seen_cand_paths.add(picked[1])
                    picked_cands.append((frac, picked[0], picked[1], picked[2]))

            for c_rank, (frac, t_cand, p_cand, img640) in enumerate(picked_cands):
                cand_name = f"cand_{g_idx:02d}_{c_rank}.png"
                cand_file = cand_td_path / cand_name
                cv2.imwrite(str(cand_file), img640)

                # Neighbouring frames in same segment (excluding self, within +-2.0 s)
                neighbours = [
                    (abs(t - t_cand), t, p)
                    for t, p in in_seg
                    if p != p_cand and 0.25 <= abs(t - t_cand) <= 2.2
                ]
                neighbours.sort(key=lambda item: item[0])
                self_eval_indices = [register_eval(p) for _, _, p in neighbours[:6]]
                if not self_eval_indices:
                    # Fallback: any other frame in same segment
                    others_in_seg = [(abs(t - t_cand), p) for t, p in in_seg if p != p_cand]
                    others_in_seg.sort(key=lambda item: item[0])
                    self_eval_indices = [register_eval(p) for _, p in others_in_seg[:4]]

                # Other-segment frames for false-positive check: exclude frames from
                # the same continuous straight hold (when split across arrows) and
                # immediate horizon overlap within 8.0 s.
                fp_eval_indices: List[int] = []
                my_orig_id = w.get("orig_seg_id", g_idx)
                for o_idx, reps in enumerate(win_rep_frames):
                    if o_idx == g_idx:
                        continue
                    if all_windows[o_idx].get("orig_seg_id", o_idx) == my_orig_id:
                        continue
                    for rep_t, eval_i in reps:
                        if abs(rep_t - t_cand) >= 8.0:
                            fp_eval_indices.append(eval_i)

                cand_specs.append(
                    {
                        "g_idx": g_idx,
                        "c_rank": c_rank,
                        "frac": frac,
                        "cand_name": cand_name,
                        "cand_file": cand_file,
                        "t_cand": t_cand,
                        "src_frame": os.path.basename(p_cand),
                        "img640": img640,
                        "self_eval_indices": self_eval_indices,
                        "fp_eval_indices": fp_eval_indices,
                    }
                )

        if not cand_specs:
            return [[] for _ in arrows], []

        # Step 3: Run C++ probe_images in one batched invocation
        hits_by_cand = _run_probe_images_keyframes(
            probe_bin,
            [(c["cand_name"], c["cand_file"]) for c in cand_specs],
            eval_paths,
        )

        # Step 4: Evaluate each candidate, pick best passing candidate per window
        by_window: Dict[int, List[Dict[str, Any]]] = {}
        for c in cand_specs:
            hits = hits_by_cand[c["cand_name"]]
            self_inls = [int(hits[i].get("inliers", 0)) for i in c["self_eval_indices"]]
            self_scales = [
                float(hits[i].get("scale", 1.0))
                for i in c["self_eval_indices"]
                if int(hits[i].get("inliers", 0)) >= min_self_inliers
            ]
            fp_inls = [int(hits[i].get("inliers", 0)) for i in c["fp_eval_indices"]]

            self_med = float(np.median(self_inls)) if self_inls else 0.0
            self_min = min(self_inls) if self_inls else 0
            self_max = max(self_inls) if self_inls else 0
            fp_max = max(fp_inls) if fp_inls else 0

            passed = (self_med >= min_self_inliers) and (fp_max < max_fp_inliers)
            c_scored = {
                **c,
                "self_inliers_median": round(self_med, 1),
                "self_inliers_min": int(self_min),
                "self_inliers_max": int(self_max),
                "fp_inliers_max": int(fp_max),
                "self_scales": self_scales,
                "passed": passed,
            }
            by_window.setdefault(c["g_idx"], []).append(c_scored)

        waypoints_per_arrow: List[List[Dict[str, Any]]] = [[] for _ in arrows]
        score_report: List[Dict[str, Any]] = []

        if assets_dir is not None:
            assets_dir.mkdir(parents=True, exist_ok=True)

        for g_idx, w in enumerate(all_windows):
            cands = by_window.get(g_idx) or []
            if not cands:
                continue
            # Prefer middle candidate (c_rank == 0) if it passes; otherwise best passing fallback
            passing = [c for c in cands if c["passed"]]
            if passing:
                mid_passing = [c for c in passing if c["c_rank"] == 0]
                chosen = mid_passing[0] if mid_passing else max(
                    passing, key=lambda c: (c["self_inliers_median"] - 3.0 * c["fp_inliers_max"])
                )
            else:
                chosen = max(
                    cands, key=lambda c: (c["self_inliers_median"] - 3.0 * c["fp_inliers_max"])
                )

            arrow_num = w["arrow_idx"] + 1
            wp_num = w["win_idx"] + 1
            out_name = f"{asset_prefix}-arrow{arrow_num}-wp{wp_num}.png"

            report_row = {
                "arrow": arrow_num,
                "waypoint": wp_num,
                "image": out_name,
                "src_frame": chosen["src_frame"],
                "t_cand_s": round(chosen["t_cand"], 2),
                "frac": chosen["frac"],
                "from_ms": w["from_ms"],
                "until_ms": w["until_ms"],
                "self_inliers_median": chosen["self_inliers_median"],
                "self_inliers_min": chosen["self_inliers_min"],
                "self_inliers_max": chosen["self_inliers_max"],
                "fp_inliers_max": chosen["fp_inliers_max"],
                "passed": bool(chosen["passed"]),
            }
            score_report.append(report_row)

            if not chosen["passed"]:
                continue

            if assets_dir is not None:
                cv2.imwrite(str(assets_dir / out_name), chosen["img640"])

            scales = chosen["self_scales"]
            if scales:
                s_lo = round(max(0.55, min(scales) - 0.18), 2)
                s_hi = round(min(1.55, max(scales) + 0.18), 2)
            else:
                s_lo, s_hi = 0.65, 1.35

            wp_min_inliers = max(18, min(min_self_inliers, int(round(chosen["self_inliers_median"] * 0.45))))
            waypoints_per_arrow[w["arrow_idx"]].append(
                {
                    "image": out_name,
                    "min_inliers": int(wp_min_inliers),
                    "scale": [s_lo, s_hi],
                    "from_ms": int(w["from_ms"]),
                    "until_ms": int(w["until_ms"]),
                    "heading_deg": [0, 0],
                    "tolerance_deg": 4,
                }
            )

        return waypoints_per_arrow, score_report


def _nearest_waypoint_id(
    xy: Tuple[float, float],
    plane_waypoints: Sequence[Dict[str, Any]],
    fallback: str,
) -> str:
    if not plane_waypoints:
        return fallback
    best = min(
        plane_waypoints,
        key=lambda wp: math.hypot(float(wp["x"]) - xy[0], float(wp["y"]) - xy[1]),
    )
    return str(best.get("id") or fallback)


def _infer_open_side(
    from_xy: Tuple[float, float],
    to_xy: Tuple[float, float],
    hazards: Sequence[Dict[str, Any]],
) -> int:
    """Return -1 (left open) or +1 (right open) based on nearest plane hazards."""
    if not hazards:
        return -1
    dx = to_xy[0] - from_xy[0]
    dy = to_xy[1] - from_xy[1]
    length = math.hypot(dx, dy)
    if length < 1e-4:
        return -1
    # Right normal of (dx, dy) in (+x right, +y forward) is (dy, -dx)
    rx, ry = dy / length, -dx / length
    mx, my = 0.5 * (from_xy[0] + to_xy[0]), 0.5 * (from_xy[1] + to_xy[1])

    left_weight = 0.0
    right_weight = 0.0
    for h in hazards:
        pts = h.get("points") or []
        if not pts:
            continue
        cx = sum(float(p[0]) for p in pts) / len(pts)
        cy = sum(float(p[1]) for p in pts) / len(pts)
        dist = math.hypot(cx - mx, cy - my)
        if dist > max(12.0, length):
            continue
        signed_r = (cx - mx) * rx + (cy - my) * ry
        w = 1.0 / max(1.0, dist)
        if signed_r >= 0.0:
            right_weight += w
        else:
            left_weight += w
    # Open side is opposite the heavier hazard side
    return -1 if right_weight >= left_weight else 1


def seg_to_semantic(
    seg: Dict[str, Any],
    *,
    yaw_rate_deg_per_ms: float = vo.CAM_YAW_RATE_DEG_PER_MS,
) -> Dict[str, Any]:
    """Convert an internal stick segment dict into a semantic `segments` object."""
    rx = float(seg["rx"])
    ms = int(seg["ms"])
    ly = float(seg["stick"][1])
    if abs(rx) > 0.1:
        deg = round(rx * ms * yaw_rate_deg_per_ms, 2)
        out: Dict[str, Any] = {"turn_deg": deg}
        if ly > 0.1:
            out["walk"] = True
        return out
    if ly < -0.1:
        return {"back_ms": ms}
    return {"walk_ms": ms}


def build_route_document(
    arrows: Sequence[List[Dict[str, Any]]],
    waypoints_per_arrow: Sequence[List[Dict[str, Any]]],
    *,
    plane_doc: Optional[Dict[str, Any]] = None,
    plane_ref: str = "",
    checkpoint_id: str = "auto-sv-route",
    title: str = "Auto-generated SV route",
    source_note: str = "",
    setup_events: Optional[List[Dict[str, Any]]] = None,
    frame_entries: Optional[Sequence[Tuple[float, str]]] = None,
    walk_format: str = "timed_sticks",
) -> Dict[str, Any]:
    """Build a valid `gamepilot-sv-route/1` document compatible with az_poc_loop.py compile."""
    if walk_format not in ("timed_sticks", "segments"):
        raise ValueError(f"unsupported walk_format: {walk_format!r}")
    plane_wps = (plane_doc or {}).get("waypoints") or []
    hazards = (plane_doc or {}).get("hazards") or []

    arrow_docs: List[Dict[str, Any]] = []
    for idx, (segs, kf_wps) in enumerate(zip(arrows, waypoints_per_arrow), start=1):
        from_xy = (float(segs[0]["start_xy"][0]), float(segs[0]["start_xy"][1]))
        to_xy = (float(segs[-1]["end_xy"][0]), float(segs[-1]["end_xy"][1]))
        total_ms = sum(int(s["ms"]) for s in segs)
        from_wp = _nearest_waypoint_id(from_xy, plane_wps, f"auto-start-{idx}")
        to_wp = _nearest_waypoint_id(to_xy, plane_wps, f"auto-end-{idx}")
        arrow_id = f"arrow{idx}_to_{to_wp.replace('-', '_')}"
        open_side = _infer_open_side(from_xy, to_xy, hazards)

        ev_args: Dict[str, Any] = {
            "by": "on_foot",
        }
        if walk_format == "segments":
            ev_args["segments"] = [seg_to_semantic(s) for s in segs]
        else:
            ev_args["timed_sticks"] = [list(s["stick"]) for s in segs]
        ev_args.update(
            {
                "wild": "flee_and_go",
                "no_dialog": True,
                "dodge_pokemon": True,
            }
        )
        if kf_wps:
            ev_args["keyframe_steer"] = {
                "waypoints": kf_wps,
                "reaim": True,
            }

        n_turns = sum(1 for s in segs if abs(s["rx"]) > 0.1)
        why = (
            f"Auto arrow {idx} ({total_ms / 1000.0:.1f} s, {n_turns} turns, "
            f"{len(kf_wps)} keyframe_steer waypoints) from {from_wp} to {to_wp}."
        )

        arrow_entry: Dict[str, Any] = {
            "index": idx,
            "id": arrow_id,
            "from_waypoint": from_wp,
            "from_xy": [round(from_xy[0], 2), round(from_xy[1], 2)],
            "target_waypoint": to_wp,
            "to_xy": [round(to_xy[0], 2), round(to_xy[1], 2)],
            "sim_target": to_wp,
            "open_side": open_side,
            "events": [
                {
                    "id": arrow_id,
                    "kind": "walk",
                    "why": why,
                    "args": ev_args,
                }
            ],
        }
        if frame_entries:
            end_t = segs[-1]["t1_s"]
            nearest_f = min(frame_entries, key=lambda item: abs(item[0] - end_t))
            arrow_entry["drive_ref"] = os.path.basename(nearest_f[1])
        arrow_docs.append(arrow_entry)

    return {
        "format": "gamepilot-sv-route/1",
        "checkpoint_id": checkpoint_id,
        "title": title,
        "plane": plane_ref,
        "first_leg": arrow_docs[0]["id"] if arrow_docs else "",
        "metadata": {
            "phase": "testing",
            "retries": 0,
            "source": source_note or "Auto-generated by dev/sv/plane_to_route.py (zero-token Stage 4)",
            "notes": (
                f"{len(arrow_docs)}-arrow auto-compiled route with pure {walk_format} "
                "and C++ probe_images-validated keyframe_steer waypoints."
            ),
        },
        "setup_events": list(setup_events) if setup_events else [],
        "arrows": arrow_docs,
    }


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Stage 4: Code-only plane & trajectory to gamepilot-sv-route/1 compiler."
    )
    p.add_argument("--vo-json", type=Path, default=None, help="Precomputed Stage 1 video_odometry.py JSON")
    p.add_argument("--frames-dir", type=Path, default=None, help="Directory of ordered frame images (.jpg/.png)")
    p.add_argument("--plane", type=Path, required=True, help="Stage 2B video_to_plane.py .plane.json")
    p.add_argument("--out-route", type=Path, required=True, help="Output gamepilot-sv-route/1 JSON path")
    p.add_argument("--assets-dir", type=Path, default=None, help="Directory to save passing 640x360 keyframe PNGs")
    p.add_argument(
        "--probe-images",
        type=Path,
        default=default_probe_images(),
        help="Path to C++ probe_images binary (default: $GAMEPILOT_PROBE_IMAGES or daemon/build/probe_images)",
    )
    p.add_argument("--t-start", type=float, default=None, help="Start time in seconds (for frames-dir)")
    p.add_argument("--t-end", type=float, default=None, help="End time in seconds (for frames-dir)")
    p.add_argument("--fps", type=float, default=None, help="Frame rate for sequential frame dir")
    p.add_argument("--sample-hz", type=float, default=None, help="Optional max sampling Hz for frame dir")
    p.add_argument("--checkpoint-id", type=str, default=None, help="Route checkpoint_id (default: plane id)")
    p.add_argument("--title", type=str, default=None, help="Route title")
    p.add_argument("--asset-prefix", type=str, default=None, help="Filename prefix for saved keyframe PNGs")
    p.add_argument("--setup-from", type=Path, default=None, help="Optional route JSON to copy setup_events from")
    p.add_argument("--max-arrow-s", type=float, default=DEFAULT_MAX_ARROW_S, help="Max seconds per arrow (default: 25.0)")
    p.add_argument("--min-straight-s", type=float, default=DEFAULT_MIN_STRAIGHT_S, help="Min straight hold for keyframe (default: 3.5)")
    p.add_argument("--min-self-inliers", type=int, default=DEFAULT_MIN_SELF_INLIERS, help="Min median self-segment SIFT inliers (default: 25)")
    p.add_argument("--max-fp-inliers", type=int, default=DEFAULT_MAX_FP_INLIERS, help="Strict upper bound on cross-segment FP inliers (default: 12)")
    p.add_argument("--turn-buffer-ms", type=int, default=DEFAULT_TURN_BUFFER_MS, help="Min ms buffer from timed_sticks turns (default: 400)")
    p.add_argument("--dodge-window-s", type=float, default=DEFAULT_DODGE_WINDOW_S, help="Max window for opposite-turn dodge-pair filtering (default: 3.0)")
    p.add_argument("--rdp-eps", type=float, default=DEFAULT_RDP_EPS, help="RDP simplification epsilon in walking-seconds (default: 0.8)")
    p.add_argument(
        "--format",
        choices=("timed_sticks", "segments"),
        default="timed_sticks",
        dest="walk_format",
        help="Walk path format for emitted route events (default: timed_sticks)",
    )
    p.add_argument("--json", action="store_true", help="Print JSON summary report to stdout")
    return p


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_arg_parser().parse_args(argv)
    t_wall0 = time.perf_counter()

    if args.vo_json is None and args.frames_dir is None:
        print("plane_to_route: provide --vo-json and/or --frames-dir", file=sys.stderr)
        return 2

    plane_path = args.plane.expanduser().resolve()
    if not plane_path.is_file():
        print(f"plane_to_route: plane file not found: {plane_path}", file=sys.stderr)
        return 2
    plane_doc = json.loads(plane_path.read_text(encoding="utf-8"))

    # Load frames index if --frames-dir provided
    frame_entries: List[Tuple[float, str]] = []
    if args.frames_dir is not None:
        frame_entries = vo.parse_frame_entries(
            str(args.frames_dir.expanduser().resolve()),
            fps=args.fps,
            t_start=args.t_start,
            t_end=args.t_end,
            sample_hz=args.sample_hz,
        )

    # Load or compute Stage 1 trajectory
    if args.vo_json is not None:
        vo_doc = json.loads(args.vo_json.expanduser().resolve().read_text(encoding="utf-8"))
        traj = vo_doc.get("trajectory") or []
    else:
        traj = vo.estimate_trajectory(vo.iter_frames_from_dir(frame_entries))

    if len(traj) < 2:
        print("plane_to_route: trajectory has fewer than 2 poses", file=sys.stderr)
        return 2

    # Step 1: RDP -> timestamped sticks -> filter brief dodge pairs
    raw_segs = trajectory_to_stick_segments(traj, rdp_eps=args.rdp_eps)
    clean_segs, n_dodge_filtered = filter_dodge_pairs(
        raw_segs, dodge_window_s=args.dodge_window_s
    )

    # Step 2: Segment into <= max_arrow_s arrows
    arrows = segment_into_arrows(
        clean_segs,
        max_arrow_s=args.max_arrow_s,
        min_straight_s=args.min_straight_s,
    )

    plane_id = str(plane_doc.get("id") or plane_path.stem)
    checkpoint_id = args.checkpoint_id or plane_id
    title = args.title or f"Auto route: {checkpoint_id}"
    default_prefix = plane_id if plane_id.startswith("auto-") else f"auto-{plane_id}"
    asset_prefix = args.asset_prefix or default_prefix

    # Step 3: Select and score keyframe_steer waypoints via C++ probe_images
    score_report: List[Dict[str, Any]] = []
    if frame_entries:
        probe_bin = args.probe_images.expanduser().resolve()
        if not probe_bin.is_file():
            print(f"plane_to_route: probe_images binary not found: {probe_bin}", file=sys.stderr)
            return 2
        assets_dir = args.assets_dir.expanduser().resolve() if args.assets_dir is not None else None
        waypoints_per_arrow, score_report = select_and_score_keyframes(
            arrows,
            frame_entries,
            probe_bin=probe_bin,
            asset_prefix=asset_prefix,
            assets_dir=assets_dir,
            min_straight_s=args.min_straight_s,
            turn_buffer_ms=args.turn_buffer_ms,
            min_self_inliers=args.min_self_inliers,
            max_fp_inliers=args.max_fp_inliers,
        )
    else:
        waypoints_per_arrow = [[] for _ in arrows]

    setup_events: List[Dict[str, Any]] = []
    if args.setup_from is not None:
        setup_doc = json.loads(args.setup_from.expanduser().resolve().read_text(encoding="utf-8"))
        setup_events = list(setup_doc.get("setup_events") or [])

    try:
        plane_ref = str(plane_path.relative_to(REPO_ROOT))
    except ValueError:
        plane_ref = plane_path.name

    source_note = (
        f"Auto-generated by dev/sv/plane_to_route.py from plane:{plane_path.name} "
        f"({len(arrows)} arrows, {sum(len(w) for w in waypoints_per_arrow)} keyframes)"
    )

    route_doc = build_route_document(
        arrows,
        waypoints_per_arrow,
        plane_doc=plane_doc,
        plane_ref=plane_ref,
        checkpoint_id=checkpoint_id,
        title=title,
        source_note=source_note,
        setup_events=setup_events,
        frame_entries=frame_entries if frame_entries else None,
        walk_format=args.walk_format,
    )

    out_route = args.out_route.expanduser().resolve()
    out_route.parent.mkdir(parents=True, exist_ok=True)
    out_route.write_text(json.dumps(route_doc, indent=2) + "\n", encoding="utf-8")

    elapsed_s = time.perf_counter() - t_wall0
    arrow_summaries = [
        {
            "index": a["index"],
            "id": a["id"],
            "duration_s": round(sum(int(s["ms"]) for s in segs) / 1000.0, 2),
            "sticks": len(segs),
            "turns": sum(1 for s in segs if abs(s["rx"]) > 0.1),
            "keyframes": len((a["events"][0]["args"].get("keyframe_steer") or {}).get("waypoints") or []),
            "open_side": a["open_side"],
        }
        for a, segs in zip(route_doc["arrows"], arrows)
    ]
    summary = {
        "out_route": str(out_route),
        "assets_dir": str(args.assets_dir.expanduser().resolve()) if args.assets_dir else None,
        "arrows": len(arrow_summaries),
        "total_duration_s": round(sum(a["duration_s"] for a in arrow_summaries), 2),
        "dodge_pairs_filtered": n_dodge_filtered,
        "keyframes_evaluated": len(score_report),
        "keyframes_passed": sum(1 for r in score_report if r["passed"]),
        "runtime_s": round(elapsed_s, 2),
        "arrow_details": arrow_summaries,
        "keyframe_scores": score_report,
    }

    if args.json:
        print(json.dumps(summary, indent=2))
    else:
        print(
            f"arrows={summary['arrows']} total={summary['total_duration_s']:.2f}s "
            f"dodge_filtered={summary['dodge_pairs_filtered']} "
            f"keyframes={summary['keyframes_passed']}/{summary['keyframes_evaluated']} "
            f"runtime={summary['runtime_s']:.2f}s"
        )
        for a in arrow_summaries:
            print(
                f"  arrow {a['index']} ({a['id']}): {a['duration_s']:.2f}s "
                f"sticks={a['sticks']} turns={a['turns']} keyframes={a['keyframes']} open_side={a['open_side']}"
            )
        for r in score_report:
            mark = "PASS" if r["passed"] else "FAIL"
            print(
                f"  [{mark}] arrow{r['arrow']}-wp{r['waypoint']} {r['image']} "
                f"(src={r['src_frame']} t={r['t_cand_s']}s frac={r['frac']} "
                f"win=[{r['from_ms']}..{r['until_ms']}ms]): "
                f"self_med={r['self_inliers_median']} (min={r['self_inliers_min']}, max={r['self_inliers_max']}) "
                f"fp_max={r['fp_inliers_max']}"
            )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
