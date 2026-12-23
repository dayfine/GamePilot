#!/usr/bin/env python3
"""Stage 3: Video-to-Console Cross-Localizer & Failure Attributor for SV Area Zero.

Given a reference walkthrough/drive frame directory (or video) with a reference
trajectory or calibrated `.plane.json`, and a recorded Console A run directory
(`frames/*.jpg`, `frames/index.jsonl`, `watch_plan.json`, `story.log`):
  1. Cross-matches console frames against reference frames using SIFT at 640x360
     (player center column and bottom-right minimap masked out) within a sliding
     window, with geometric RANSAC similarity verification (inliers, dyaw_deg, scale).
  2. Projects the console run onto the reference 2D walking-seconds coordinate
     frame, using visual odometry interpolation when cross-matches drop out
     (e.g. after diverging off-corridor or during wild battles).
  3. Outputs per-second `(t_run, ref_t, cte_s, dyaw_deg, scale, inliers)` and
     automatically detects divergence onset, side (`left`/`right`), a localized
     failure `hazard_circle`, and a recommended `heading_correction_deg`.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys
import time
from typing import Dict, List, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_odometry as vo


def make_cross_match_mask() -> np.ndarray:
    """Binary 640x360 mask for SIFT cross-matching (excludes player, minimap & subtitles)."""
    mask = np.zeros((vo.WORK_H, vo.WORK_W), dtype=np.uint8)
    # Stop at y=260 to exclude bottom Area Zero story subtitles (y=265..345),
    # bottom-left video watermarks, and bottom-right minimap.
    mask[8:260, 10:630] = 255
    # Exclude player avatar in center column
    mask[145:360, 250:390] = 0
    # Exclude bottom-right minimap (starts at y=225)
    mask[225:360, 495:640] = 0
    return mask


def load_run_metadata(run_dir: str) -> Dict:
    """Load event timeline and failure info from watch_plan.json / story.log."""
    events: List[Dict] = []
    failed_event: Optional[Dict] = None
    watch_path = os.path.join(run_dir, "watch_plan.json")
    if os.path.isfile(watch_path):
        with open(watch_path, "r", encoding="utf-8") as fh:
            wp = json.load(fh)
        for ev in wp.get("events", []):
            events.append(ev)
            if ev.get("state") == "failed":
                failed_event = ev

    story_fail = None
    story_path = os.path.join(run_dir, "story.log")
    if os.path.isfile(story_path):
        with open(story_path, "r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = re.search(r"#\d+\s+(\S+):\s+failed:\s+(.*)", line)
                if m:
                    story_fail = {"id": m.group(1), "detail": m.group(2).strip()}
    if failed_event is None and story_fail is not None:
        failed_event = story_fail

    return {"events": events, "failed_event": failed_event}


def _is_outdoor_walk_event(event_id: str) -> bool:
    """Return True if an event ID corresponds to outdoor navigation (not indoor/setup)."""
    skip_exact = {
        "",
        "start",
        "back_out",
        "door_load",
        "outside",
        "tree_right_of_middle",
        "pitch_low",
        "scene_over",
    }
    return event_id not in skip_exact


def load_run_frames(
    run_dir: str,
    run_hz: float = 1.0,
    outdoor_only: bool = True,
) -> Tuple[List[Dict], Dict]:
    """Load console run frames with timestamps and event IDs."""
    meta = load_run_metadata(run_dir)
    events = meta["events"]
    frames_dir = os.path.join(run_dir, "frames")
    if not os.path.isdir(frames_dir):
        frames_dir = run_dir

    def event_for_unix_ms(unix_ms: float) -> str:
        for ev in events:
            s = ev.get("started_ms")
            e = ev.get("ended_ms")
            if s is not None and e is not None and s <= unix_ms <= e:
                return str(ev.get("id", ""))
        return ""

    records: List[Dict] = []
    index_path = os.path.join(frames_dir, "index.jsonl")
    if os.path.isfile(index_path):
        with open(index_path, "r", encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line:
                    continue
                rec = json.loads(line)
                fpath = os.path.join(frames_dir, rec["file"])
                if not os.path.isfile(fpath):
                    continue
                t_s = float(rec.get("t_ms", 0.0)) / 1000.0
                unix_ms = float(rec.get("unix_ms", 0.0))
                ev_id = event_for_unix_ms(unix_ms) if events else str(rec.get("step", ""))
                records.append(
                    {"t_s": t_s, "unix_ms": unix_ms, "path": fpath, "event_id": ev_id}
                )
    else:
        entries = vo.parse_frame_entries(frames_dir, sample_hz=run_hz)
        for t_s, fpath in entries:
            records.append({"t_s": t_s, "unix_ms": 0.0, "path": fpath, "event_id": ""})

    if outdoor_only and events:
        outdoor_recs = [r for r in records if _is_outdoor_walk_event(r["event_id"])]
        if outdoor_recs:
            records = outdoor_recs

    # Subsample to run_hz
    if run_hz > 0 and len(records) > 1:
        min_dt = 1.0 / run_hz
        sub = [records[0]]
        for r in records[1:]:
            if r["t_s"] - sub[-1]["t_s"] >= min_dt * 0.90:
                sub.append(r)
        if records[-1]["path"] != sub[-1]["path"]:
            sub.append(records[-1])
        records = sub

    # Re-zero t_run relative to first outdoor frame
    if records:
        t0 = records[0]["t_s"]
        for r in records:
            r["t_run"] = round(r["t_s"] - t0, 3)

    return records, meta


def load_reference_poses(
    ref_times: Sequence[float],
    ref_vo_json: Optional[str] = None,
    ref_plane_json: Optional[str] = None,
    ref_frames: Optional[Sequence[Tuple[float, np.ndarray]]] = None,
) -> List[Dict]:
    """Build reference (t_s, x, y, yaw_deg) poses aligned to ref_times."""
    if ref_plane_json:
        with open(ref_plane_json, "r", encoding="utf-8") as fh:
            plane = json.load(fh)
        driven = [(float(p[0]), float(p[1])) for p in plane.get("driven", [])]
        wps = [w for w in plane.get("waypoints", []) if "drive_s" in w]
        if len(wps) >= 2:
            wt = np.array([float(w["drive_s"]) for w in wps], dtype=np.float64)
            wx = np.array([float(w["x"]) for w in wps], dtype=np.float64)
            wy = np.array([float(w["y"]) for w in wps], dtype=np.float64)
            xs = np.interp(ref_times, wt, wx)
            ys = np.interp(ref_times, wt, wy)
        elif len(driven) >= 2:
            s_arr = np.linspace(ref_times[0], ref_times[-1], len(driven))
            xs = np.interp(ref_times, s_arr, [p[0] for p in driven])
            ys = np.interp(ref_times, s_arr, [p[1] for p in driven])
        else:
            raise ValueError(f"Plane JSON lacks usable waypoints/driven: {ref_plane_json}")

        poses: List[Dict] = []
        n = len(ref_times)
        for i, t_s in enumerate(ref_times):
            i0 = max(0, i - 1)
            i1 = min(n - 1, i + 1)
            dx = float(xs[i1] - xs[i0])
            dy = float(ys[i1] - ys[i0])
            yaw = math.degrees(math.atan2(dx, dy)) if math.hypot(dx, dy) > 1e-4 else (
                poses[-1]["yaw_deg"] if poses else 0.0
            )
            poses.append({"t_s": float(t_s), "x": float(xs[i]), "y": float(ys[i]), "yaw_deg": yaw})
        return poses

    if ref_vo_json:
        with open(ref_vo_json, "r", encoding="utf-8") as fh:
            traj = json.load(fh)["trajectory"]
    elif ref_frames is not None:
        traj = vo.estimate_trajectory(ref_frames, method="essential", use_foe=True)
    else:
        raise ValueError("Provide --ref-plane, --ref-vo-json, or reference frames")

    t_arr = np.array([float(p["t_s"]) for p in traj], dtype=np.float64)
    x_arr = np.array([float(p["x"]) for p in traj], dtype=np.float64)
    y_arr = np.array([float(p["y"]) for p in traj], dtype=np.float64)
    yaw_arr = np.array([float(p["yaw_deg"]) for p in traj], dtype=np.float64)
    return [
        {
            "t_s": float(t_s),
            "x": float(np.interp(t_s, t_arr, x_arr)),
            "y": float(np.interp(t_s, t_arr, y_arr)),
            "yaw_deg": float(np.interp(t_s, t_arr, yaw_arr)),
        }
        for t_s in ref_times
    ]


def match_frame_pair_sift(
    kp_run,
    des_run: Optional[np.ndarray],
    kp_ref,
    des_ref: Optional[np.ndarray],
    bf: cv2.BFMatcher,
    ratio: float = 0.75,
    reproj_thresh: float = 6.0,
) -> Tuple[int, float, float]:
    """Match SIFT features from run frame -> ref frame via RANSAC 2D similarity.

    Returns (inliers, dyaw_deg, scale):
      - dyaw_deg < 0 means run camera is turned LEFT of reference frame.
      - dyaw_deg > 0 means run camera is turned RIGHT of reference frame.
      - scale > 1.0 means run frame is closer to matched scene features than ref.
    """
    if des_run is None or des_ref is None or len(des_run) < 10 or len(des_ref) < 10:
        return 0, 0.0, 1.0
    knn = bf.knnMatch(des_run, des_ref, k=2)
    good = [
        m
        for pair in knn
        if len(pair) == 2
        for m, n in [pair]
        if m.distance < ratio * n.distance
    ]
    if len(good) < 8:
        return 0, 0.0, 1.0

    pts_run = np.float32([kp_run[m.queryIdx].pt for m in good])
    pts_ref = np.float32([kp_ref[m.trainIdx].pt for m in good])
    mat, inl = cv2.estimateAffinePartial2D(
        pts_run,
        pts_ref,
        method=cv2.RANSAC,
        ransacReprojThreshold=reproj_thresh,
        maxIters=500,
        confidence=0.99,
    )
    if mat is None or inl is None:
        return 0, 0.0, 1.0
    n_inl = int(inl.sum())
    if n_inl < 6:
        return 0, 0.0, 1.0

    scale = float(math.hypot(mat[0, 0], mat[0, 1]))
    # Image center mapped into reference frame
    cx_mapped = float(mat[0, 0] * vo.CX + mat[0, 1] * vo.CY + mat[0, 2])
    dx_px = cx_mapped - vo.CX
    dyaw_deg = math.degrees(math.atan2(dx_px, vo.F_PX))
    return n_inl, dyaw_deg, scale


def signed_cte_to_polyline(
    px: float,
    py: float,
    ref_pts: Sequence[Tuple[float, float]],
) -> Tuple[float, int]:
    """Return (signed_cte_s, nearest_seg_idx) where negative = LEFT of polyline."""
    best_dist = float("inf")
    best_signed = 0.0
    best_idx = 0
    for i, (a, b) in enumerate(zip(ref_pts, ref_pts[1:])):
        dx, dy = b[0] - a[0], b[1] - a[1]
        l2 = dx * dx + dy * dy
        if l2 <= 1e-12:
            continue
        t = max(0.0, min(1.0, ((px - a[0]) * dx + (py - a[1]) * dy) / l2))
        qx = a[0] + t * dx
        qy = a[1] + t * dy
        dist = math.hypot(px - qx, py - qy)
        if dist < best_dist:
            best_dist = dist
            best_idx = i
            # Forward tangent is (dx, dy); right normal is (+dy, -dx).
            # Dot((px-qx, py-qy), (+dy, -dx)) > 0 => RIGHT (+), < 0 => LEFT (-).
            cross = (px - qx) * dy - (py - qy) * dx
            best_signed = dist if cross >= 0.0 else -dist
    return best_signed, best_idx


def cross_localize_run(
    ref_frames: Sequence[Tuple[float, np.ndarray]],
    ref_poses: Sequence[Dict],
    run_records: Sequence[Dict],
    min_inliers: int = 12,
    sift_features: int = 900,
    window_back: int = 8,
    window_ahead: int = 18,
) -> List[Dict]:
    """Cross-localize console run frames onto the reference trajectory."""
    sift = cv2.SIFT_create(nfeatures=sift_features, contrastThreshold=0.015, edgeThreshold=15)
    clahe = cv2.createCLAHE(clipLimit=3.5, tileGridSize=(8, 8))
    bf = cv2.BFMatcher(cv2.NORM_L2)
    mask = make_cross_match_mask()
    top_mask = vo.make_top_band_mask()

    # Precompute reference SIFT features
    ref_feats = []
    for t_ref, bgr in ref_frames:
        gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        eq = clahe.apply(gray)
        kp, des = sift.detectAndCompute(eq, mask)
        ref_feats.append((float(t_ref), kp, des))

    n_ref = len(ref_feats)
    ref_poly = [(float(p["x"]), float(p["y"])) for p in ref_poses]

    samples: List[Dict] = []
    last_ref_idx: Optional[int] = None
    lost_streak = 0
    cur_x, cur_y, cur_yaw = ref_poses[0]["x"], ref_poses[0]["y"], ref_poses[0]["yaw_deg"]

    prev_raw = None
    prev_top_kp = None
    prev_top_des = None
    prev_t_run = 0.0

    for idx, rec in enumerate(run_records):
        bgr = cv2.imread(rec["path"])
        if bgr is None:
            continue
        if bgr.shape[1] != vo.WORK_W or bgr.shape[0] != vo.WORK_H:
            bgr = cv2.resize(bgr, (vo.WORK_W, vo.WORK_H), interpolation=cv2.INTER_AREA)

        t_run = float(rec["t_run"])
        dt = (t_run - prev_t_run) if idx > 0 else 0.0
        gray_raw = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        gray_eq = clahe.apply(gray_raw)
        is_bad = vo.is_fade_or_blank(gray_raw) or vo.is_battle_or_dialog_frame(bgr)

        # Inter-frame VO for interpolation during SIFT dropouts
        step_dyaw = 0.0
        step_moving = False
        top_kp, top_des = (None, None) if is_bad else sift.detectAndCompute(gray_eq, top_mask)
        if prev_raw is not None and not is_bad and dt > 0.0:
            gmad, pmad = vo.compute_ground_motion_scores(prev_raw, gray_raw)
            step_moving = gmad >= 4.5 and pmad >= 8.0
            if prev_top_des is not None and top_des is not None and len(prev_top_des) >= 10 and len(top_des) >= 10:
                knn = bf.knnMatch(prev_top_des, top_des, k=2)
                good = [m for pair in knn if len(pair) == 2 for m, n in [pair] if m.distance < 0.76 * n.distance]
                if len(good) >= 8:
                    p1 = np.float64([prev_top_kp[m.queryIdx].pt for m in good])
                    p2 = np.float64([top_kp[m.trainIdx].pt for m in good])
                    r_mat, n_vo_inl = vo.ransac_kabsch_rotation(p1, p2, seed=idx)
                    if r_mat is not None and n_vo_inl >= 10:
                        dy_c, _ = vo.rotation_to_yaw_pitch_deg(r_mat)
                        if abs(dy_c) <= max(45.0, 200.0 * dt):
                            step_dyaw = dy_c

        # Cross-match against sliding window of reference frames
        best_j = -1
        best_inl = 0
        best_dyaw = 0.0
        best_scale = 1.0

        if not is_bad:
            kp_run, des_run = sift.detectAndCompute(gray_eq, mask)
            if last_ref_idx is None:
                lo, hi = 0, min(n_ref, 25)
            elif lost_streak >= 3:
                # Re-localize globally when visual lock is lost (handles human pauses in ref)
                lo, hi = 0, n_ref
            else:
                lo = max(0, last_ref_idx - window_back)
                hi = min(n_ref, last_ref_idx + window_ahead + 1)

            for j in range(lo, hi):
                _, kp_ref, des_ref = ref_feats[j]
                n_inl, dyaw_j, scale_j = match_frame_pair_sift(
                    kp_run, des_run, kp_ref, des_ref, bf
                )
                if n_inl > best_inl and 0.50 <= scale_j <= 2.0 and abs(dyaw_j) <= 55.0:
                    best_inl = n_inl
                    best_j = j
                    best_dyaw = dyaw_j
                    best_scale = scale_j

        matched = (best_j >= 0) and (best_inl >= min_inliers)
        if matched:
            lost_streak = 0
            last_ref_idx = best_j
            rp = ref_poses[best_j]
            ref_t = float(rp["t_s"])
            # Anchor position to matched reference frame (with lateral shift estimate
            # proportional to heading/parallax offset from scale & dyaw)
            ref_yaw_rad = math.radians(float(rp["yaw_deg"]))
            # Mild lateral offset estimate from heading deviation over ~2s lookahead
            lat_est = 2.0 * math.sin(math.radians(best_dyaw))
            cur_x = float(rp["x"]) + lat_est * math.cos(ref_yaw_rad)
            cur_y = float(rp["y"]) - lat_est * math.sin(ref_yaw_rad)
            cur_yaw = float(rp["yaw_deg"]) + best_dyaw
            status = "matched"
        else:
            lost_streak += 1
            if step_moving and dt > 0.0 and not is_bad:
                mid_rad = math.radians(cur_yaw + 0.5 * step_dyaw)
                cur_x += math.sin(mid_rad) * dt
                cur_y += math.cos(mid_rad) * dt
            cur_yaw += step_dyaw
            ref_t = float(ref_poses[last_ref_idx]["t_s"]) if last_ref_idx is not None else float(ref_poses[0]["t_s"])
            status = "battle_or_fade" if is_bad else "vo_interp"

        cte_s, nearest_seg = signed_cte_to_polyline(cur_x, cur_y, ref_poly)
        if not matched:
            ref_yaw_near = float(ref_poses[min(nearest_seg, n_ref - 1)]["yaw_deg"])
            best_dyaw = vo.wrap_deg(cur_yaw - ref_yaw_near)

        samples.append(
            {
                "t_run": round(t_run, 2),
                "ref_t": round(ref_t, 2),
                "event_id": rec["event_id"],
                "x": round(cur_x, 2),
                "y": round(cur_y, 2),
                "yaw_deg": round(cur_yaw, 2),
                "cte_s": round(cte_s, 2),
                "dyaw_deg": round(best_dyaw, 2),
                "scale": round(best_scale, 3),
                "inliers": int(best_inl),
                "status": status,
                "moving": bool(step_moving),
            }
        )

        prev_raw = gray_raw
        prev_top_kp, prev_top_des = top_kp, top_des
        prev_t_run = t_run

    return samples


def detect_divergence_and_attribute(
    samples: Sequence[Dict],
    meta: Dict,
    cte_thresh_s: float = 1.8,
    yaw_thresh_deg: float = 14.0,
    lost_thresh_s: int = 3,
) -> Dict:
    """Detect divergence onset, failure hazard circle, and heading correction."""
    if not samples:
        return {"diverged": False, "reason": "no_samples"}

    failed_ev = meta.get("failed_event")
    failed_id = failed_ev.get("id") if failed_ev else None
    failed_detail = failed_ev.get("detail", "") if failed_ev else ""

    # Focus attribution on the failed event if present, else the full run
    focus = [s for s in samples if failed_id and s["event_id"] == failed_id]
    if not focus:
        focus = list(samples)

    def _find_onset(seq: List[Dict]) -> Tuple[Optional[Dict], str]:
        # Find the onset of the *unrecovered* divergence (skip transient mid-turn
        # yaw spikes that immediately return to matched on-track frames).
        last_good = -1
        for i, s in enumerate(seq):
            if (
                s["status"] == "matched"
                and abs(s["cte_s"]) < cte_thresh_s
                and abs(s["dyaw_deg"]) < yaw_thresh_deg
            ):
                last_good = i
        tail_seq = seq[last_good + 1 :] if last_good >= 0 else seq
        lost_run = 0
        dev_run = 0
        for i, s in enumerate(tail_seq):
            if s["status"] == "battle_or_fade":
                continue
            if s["status"] == "vo_interp":
                lost_run += 1
            else:
                lost_run = 0

            off_line = abs(s["cte_s"]) >= cte_thresh_s or abs(s["dyaw_deg"]) >= yaw_thresh_deg
            dev_run = (dev_run + 1) if off_line else 0

            if lost_run >= lost_thresh_s:
                return tail_seq[max(0, i - lost_thresh_s + 1)], "visual_cross_match_loss"
            if dev_run >= 2:
                return tail_seq[max(0, i - 1)], "cte_or_yaw_divergence"
        return None, "on_track"

    # Search full run first so an early cliff fall (e.g. in arrow2) isn't
    # misattributed to the later event where the checkpoint finally timed out.
    onset, reason = _find_onset(samples)
    if onset is None:
        onset, reason = _find_onset(focus)

    matched_focus = [s for s in focus if s["status"] == "matched"]
    all_matched = [s for s in samples if s["status"] == "matched"]
    match_rate = len(all_matched) / max(1, len(samples))
    focus_match_rate = len(matched_focus) / max(1, len(focus))
    max_abs_cte = max(abs(s["cte_s"]) for s in focus)
    med_dyaw_focus = float(np.median([s["dyaw_deg"] for s in focus])) if focus else 0.0

    # Determine side and heading correction from post-onset (or last 6s) samples
    tail = focus[focus.index(onset):] if (onset is not None and onset in focus) else focus[-6:]
    tail_ctes = [s["cte_s"] for s in tail if s["status"] != "battle_or_fade"]
    tail_dyaws = [s["dyaw_deg"] for s in tail if s["status"] != "battle_or_fade"]
    mean_cte = float(np.mean(tail_ctes)) if tail_ctes else 0.0
    mean_dyaw = float(np.mean(tail_dyaws)) if tail_dyaws else 0.0

    # Negative cte/dyaw => drifted LEFT => recommend positive (RIGHT) heading correction
    if abs(mean_cte) >= 0.4:
        side = "left" if mean_cte < 0.0 else "right"
    else:
        side = "left" if mean_dyaw < 0.0 else "right"

    heading_correction_deg = round(max(-35.0, min(35.0, -mean_dyaw)), 1)
    end_s = focus[-1]
    hazard_kind = "drop" if (side == "left" and "arrow4" in (failed_id or "")) else "rock"

    result: Dict = {
        "failed_event": failed_id,
        "failed_detail": failed_detail,
        "diverged": onset is not None or failed_id is not None,
        "overall_match_rate": round(match_rate, 3),
        "focus_match_rate": round(focus_match_rate, 3),
        "focus_max_abs_cte_s": round(max_abs_cte, 2),
        "focus_median_dyaw_deg": round(med_dyaw_focus, 2),
        "drift_side": side,
        "heading_correction_deg": heading_correction_deg,
        "divergence_onset": (
            {
                "t_run": onset["t_run"],
                "ref_t": onset["ref_t"],
                "event_id": onset["event_id"],
                "cte_s": onset["cte_s"],
                "dyaw_deg": onset["dyaw_deg"],
                "inliers": onset["inliers"],
                "side": side,
                "reason": reason,
            }
            if onset is not None
            else None
        ),
        "hazard_circle": {
            "x": end_s["x"],
            "y": end_s["y"],
            "radius_s": round(max(1.5, min(4.0, abs(end_s["cte_s"]) + 1.0)), 2),
            "kind": hazard_kind,
            "event_id": end_s["event_id"],
            "side": side,
            "note": (
                f"Localized failure on {end_s['event_id'] or 'run'} ({side} drift, "
                f"cte={end_s['cte_s']:+.2f}s, dyaw={end_s['dyaw_deg']:+.1f}deg; "
                f"suggested heading_correction={heading_correction_deg:+.1f}deg)"
            ),
        },
    }
    return result


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Stage 3: Video-to-console cross-localizer & failure attributor."
    )
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--ref-frames-dir", help="Reference video/drive frame directory")
    src.add_argument("--ref-video", help="Reference walkthrough video file")
    p.add_argument("--ref-fps", type=float, default=None, help="FPS for sequential ref frame dir or video")
    p.add_argument("--ref-hz", type=float, default=1.0, help="Sampling Hz for reference frames (default: 1.0)")
    p.add_argument("--ref-t-start", type=float, default=None, help="Reference start time (s)")
    p.add_argument("--ref-t-end", type=float, default=None, help="Reference end time (s)")
    p.add_argument("--ref-vo-json", default=None, help="Optional precomputed Stage 2A reference VO JSON")
    p.add_argument("--ref-plane", default=None, help="Optional reference .plane.json for coordinates")
    p.add_argument("--run-dir", required=True, help="Console A run directory (contains frames/, watch_plan.json)")
    p.add_argument("--run-hz", type=float, default=1.0, help="Sampling Hz for console run frames (default: 1.0)")
    p.add_argument("--min-inliers", type=int, default=12, help="Min SIFT RANSAC inliers for match (default: 12)")
    p.add_argument("--out", default=None, help="Optional output JSON report path")
    return p


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_arg_parser().parse_args(argv)
    t0_wall = time.perf_counter()

    if args.ref_frames_dir:
        ref_entries = vo.parse_frame_entries(
            args.ref_frames_dir,
            fps=args.ref_fps,
            t_start=args.ref_t_start,
            t_end=args.ref_t_end,
            sample_hz=args.ref_hz,
        )
        ref_frames = list(vo.iter_frames_from_dir(ref_entries))
    else:
        eff_fps = args.ref_fps if args.ref_fps is not None else args.ref_hz
        ref_frames = list(
            vo.iter_frames_from_video(
                args.ref_video, fps=eff_fps, t_start=args.ref_t_start, t_end=args.ref_t_end
            )
        )

    if len(ref_frames) < 2:
        raise RuntimeError(f"Too few reference frames ({len(ref_frames)})")

    ref_times = [t for t, _ in ref_frames]
    ref_poses = load_reference_poses(
        ref_times,
        ref_vo_json=args.ref_vo_json,
        ref_plane_json=args.ref_plane,
        ref_frames=ref_frames,
    )

    run_records, meta = load_run_frames(args.run_dir, run_hz=args.run_hz, outdoor_only=True)
    if not run_records:
        raise RuntimeError(f"No run frames found in {args.run_dir}")

    samples = cross_localize_run(
        ref_frames,
        ref_poses,
        run_records,
        min_inliers=args.min_inliers,
    )
    attribution = detect_divergence_and_attribute(samples, meta)
    elapsed = time.perf_counter() - t0_wall

    # Per-event summary
    by_event: Dict[str, Dict] = {}
    for s in samples:
        ev = s["event_id"] or "unlabeled"
        bucket = by_event.setdefault(ev, {"n": 0, "matched": 0, "ctes": [], "dyaws": [], "ref_ts": []})
        bucket["n"] += 1
        if s["status"] == "matched":
            bucket["matched"] += 1
        bucket["ctes"].append(s["cte_s"])
        bucket["dyaws"].append(s["dyaw_deg"])
        bucket["ref_ts"].append(s["ref_t"])
    event_summary = {
        ev: {
            "n": b["n"],
            "matched": b["matched"],
            "ref_t_range": [round(min(b["ref_ts"]), 1), round(max(b["ref_ts"]), 1)],
            "med_cte_s": round(float(np.median(b["ctes"])), 2),
            "end_cte_s": round(float(b["ctes"][-1]), 2),
            "med_dyaw_deg": round(float(np.median(b["dyaws"])), 1),
        }
        for ev, b in by_event.items()
    }

    report = {
        "run_dir": os.path.basename(os.path.abspath(args.run_dir)),
        "ref_frames": len(ref_frames),
        "run_samples": len(samples),
        "runtime_s": round(elapsed, 2),
        "attribution": attribution,
        "by_event": event_summary,
        "samples": samples,
    }

    if args.out:
        with open(args.out, "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=2)

    print(
        f"run={report['run_dir']} samples={len(samples)} ref={len(ref_frames)} "
        f"match_rate={attribution['overall_match_rate']*100:.1f}% runtime={elapsed:.2f}s"
    )
    print(f"by_event={json.dumps(event_summary)}")
    print(f"attribution={json.dumps(attribution)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
