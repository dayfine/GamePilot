#!/usr/bin/env python3
"""Point matches between nearby gameplay frames, cached on disk.

Reading frames and matching SIFT points is the slow part of inferring inputs from
video; everything after it (camera_motion.py, infer_inputs.py) works on these arrays,
so a change there is rescored in seconds.

The rule for what counts as gameplay is here too, and looks at one frame only: the
player is in control exactly when the round minimap is on screen at normal
brightness. Menus, battles, cutscenes, dialogs, loading screens and the console's own
screens have no minimap or a dimmed one.
"""

import argparse
import os
import sys
from typing import Dict, List, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_motion as cm
import video_odometry as vo

# The minimap disc at 640x360.
MINIMAP_CENTER = (580, 299)
MINIMAP_RADIUS = 38
LONG_GAP_S = 0.45
CACHE_FORMAT = 4
# Below this many agreeing matches, or this share of them, a pair is matched again.
WEAK_INLIERS = 60
WEAK_SHARE = 0.6
USUAL_TILT_DEG = 20.0


def minimap_fraction(bgr: np.ndarray) -> float:
    """Share of the minimap disc drawn in the map's own bright, warm colours."""
    cx, cy = MINIMAP_CENTER
    r = MINIMAP_RADIUS
    hsv = cv2.cvtColor(bgr[cy - r : cy + r, cx - r : cx + r], cv2.COLOR_BGR2HSV)
    yy, xx = np.mgrid[-r:r, -r:r]
    disc = xx * xx + yy * yy < r * r
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    warm = (h < 35) & (s > 70) & (v > 120)
    return float(warm[disc].mean())


def is_gameplay(bgr: np.ndarray) -> bool:
    return minimap_fraction(bgr) > 0.45


def world_mask() -> np.ndarray:
    """Where the image shows the world: no player, minimap, subtitles or corner text."""
    mask = np.zeros((vo.WORK_H, vo.WORK_W), dtype=np.uint8)
    mask[22:352, 8:632] = 255
    mask[135:352, 262:378] = 0
    mask[232:352, 505:640] = 0
    mask[262:352, 60:505] = 0
    mask[328:352, 0:140] = 0
    return mask


def recording_frames(frames_dir: str, tsv_path: Optional[str]) -> Tuple[List[Tuple[float, str]], int]:
    """Frames of the recording that `tsv_path` belongs to, and how many were dropped.

    A frame folder can hold leftovers of an earlier recording under the same name. A
    frame's file is created moments after its time stamp, counted from the start time in
    the TSV's first line, so frames created at another time are not from this recording.
    """
    entries = vo.parse_frame_entries(frames_dir)
    if not tsv_path:
        return entries, 0
    with open(tsv_path, "r", encoding="utf-8") as fh:
        head = fh.readline()
    if "unix start" not in head:
        return entries, 0
    start_s = int(head.split("unix start")[1].strip(" )\n")) / 1000.0

    def created(path: str) -> float:
        st = os.stat(path)
        return getattr(st, "st_birthtime", st.st_mtime)

    kept = [(t, p) for t, p in entries if abs(created(p) - start_s - t) < 2.0]
    if len(kept) < 0.5 * len(entries):  # copied files: creation times say nothing
        return entries, 0
    return kept, len(entries) - len(kept)


def match_points(
    kp1: np.ndarray, d1: np.ndarray, kp2: np.ndarray, d2: np.ndarray, matcher
) -> np.ndarray:
    """(N, 4) array of x1 y1 x2 y2 passing the ratio test, one match per target point."""
    if len(kp1) < 2 or len(kp2) < 2:
        return np.zeros((0, 4), np.float32)
    best: Dict[int, Tuple[float, int]] = {}
    for pair in matcher.knnMatch(d1, d2, k=2):
        if len(pair) == 2 and pair[0].distance < 0.8 * pair[1].distance:
            m = pair[0]
            if m.trainIdx not in best or m.distance < best[m.trainIdx][0]:
                best[m.trainIdx] = (m.distance, m.queryIdx)
    if not best:
        return np.zeros((0, 4), np.float32)
    tr = np.fromiter(best.keys(), int)
    qu = np.array([best[t][1] for t in tr])
    return np.hstack([kp1[qu], kp2[tr]]).astype(np.float32)


def guided_matches(
    kp1: np.ndarray, d1: np.ndarray, kp2: np.ndarray, d2: np.ndarray, first: np.ndarray, dt: float
) -> np.ndarray:
    """Match again near where a likely camera motion puts each point.

    A fast turn changes the view so much that few points pass the ratio test against the
    whole other frame. Comparing only with points where the motion allows them, between
    standing still in the world (infinitely far) and turning with the player, keeps many
    more. The motion with the most agreeing matches wins; `first` is returned when none
    beats it.
    """
    best, best_inliers = first, 0
    if len(first) < cm.MIN_MATCHES:
        return first
    solved = cm.solve_pair(first, USUAL_TILT_DEG, dt)
    if solved is not None:
        best_inliers = solved.inliers
        if solved.inliers >= WEAK_INLIERS and solved.inliers >= WEAK_SHARE * solved.matches:
            return first
    m = first.astype(np.float64)
    ra, rb = cm.level_rays(m[:, :2]), cm.level_rays(m[:, 2:])
    starts = [(y, USUAL_TILT_DEG, USUAL_TILT_DEG + d, t) for y, d, t in cm.coarse_search(ra, rb, USUAL_TILT_DEG, dt, keep=6)]
    if solved is not None:
        starts.append((solved.yaw, solved.tilt1, solved.tilt2, solved.travel))
    a, b = cm.level_rays(kp1.astype(np.float64)), cm.level_rays(kp2.astype(np.float64))
    dist = np.sqrt(np.maximum((d1**2).sum(1)[:, None] + (d2**2).sum(1)[None] - 2.0 * d1 @ d2.T, 0.0))
    for yaw, tilt1, tilt2, _ in starts:
        # Second frame's points turned back into the first camera: exact for far points.
        rot = b @ (cm.yaw_matrix(yaw) @ cm.tilt_matrix(tilt2)).T @ cm.tilt_matrix(tilt1)
        z = np.maximum(rot[:, 2], 0.05)
        u, v = vo.F_PX * rot[:, 0] / z + vo.CX, vo.F_PX * rot[:, 1] / z + vo.CY
        slack = 14.0 + 0.45 * vo.F_PX * np.radians(np.hypot(yaw, tilt2 - tilt1)) + 60.0 * dt
        near = (np.abs(kp1[:, 0:1] - u[None]) < slack) & (np.abs(kp1[:, 1:2] - v[None]) < slack)
        gated = np.where(near, dist, 1e6)
        if gated.shape[1] < 3:
            continue
        order = np.partition(gated, 1, axis=1)
        pick = gated.argmin(axis=1)
        ok = (order[:, 0] < 0.86 * order[:, 1]) & (order[:, 0] < 320.0)
        ok &= gated[:, pick].argmin(axis=0)[np.arange(len(pick))] == np.arange(len(pick))
        cand = np.hstack([kp1[ok], kp2[pick[ok]]]).astype(np.float32)
        fit = cm.solve_pair(cand, USUAL_TILT_DEG, dt)
        if fit is not None and fit.inliers > best_inliers:
            best, best_inliers = cand, fit.inliers
    return best


def extract(entries: Sequence[Tuple[float, str]], n_features: int = 1600) -> Dict[str, np.ndarray]:
    """Match every gameplay frame to the next one and to the one about LONG_GAP_S later."""
    sift = cv2.SIFT_create(nfeatures=n_features, contrastThreshold=0.012, edgeThreshold=15)
    clahe = cv2.createCLAHE(clipLimit=3.5, tileGridSize=(8, 8))
    matcher = cv2.BFMatcher(cv2.NORM_L2)
    mask = world_mask()
    t = np.array([e[0] for e in entries])
    step = float(np.median(np.diff(t)))
    long_gap = max(1, int(round(LONG_GAP_S / step)))
    history: List[Optional[Tuple[np.ndarray, np.ndarray]]] = []
    play, luma, change = [], [], []
    pairs: List[Tuple[int, int]] = []
    pts: List[np.ndarray] = []
    prev_small = None
    for i, (_, bgr) in enumerate(vo.iter_frames_from_dir(entries)):
        gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        small = cv2.resize(gray, (160, 90), interpolation=cv2.INTER_AREA).astype(np.int16)
        play.append(is_gameplay(bgr))
        luma.append(gray.mean())
        change.append(0.0 if prev_small is None else float(np.abs(small - prev_small).mean()))
        prev_small = small
        if play[-1]:
            kp, des = sift.detectAndCompute(clahe.apply(gray), mask)
            xy = np.array([k.pt for k in kp], np.float32).reshape(-1, 2)
            history.append((xy, des) if des is not None else None)
        else:
            history.append(None)
        for gap in sorted({1, long_gap}):
            j = i - gap
            if j < 0 or history[i] is None or history[j] is None:
                continue
            if t[i] - t[j] > 1.5 * gap * step + 0.05 or not all(play[j : i + 1]):
                continue
            pairs.append((j, i))
            first = match_points(*history[j], *history[i], matcher)
            pts.append(guided_matches(*history[j], *history[i], first, float(t[i] - t[j])))
        if i - long_gap >= 0:
            history[i - long_gap] = None
    counts = np.array([len(p) for p in pts], int)
    return {
        "format": np.array(CACHE_FORMAT),
        "t": t,
        "play": np.array(play),
        "luma": np.array(luma, np.float32),
        "change": np.array(change, np.float32),
        "pairs": np.array(pairs, int).reshape(-1, 2),
        "start": np.concatenate([[0], np.cumsum(counts)]),
        "pts": np.vstack(pts) if pts else np.zeros((0, 4), np.float32),
    }


def load_or_extract(cache_path: str, entries: Sequence[Tuple[float, str]]) -> Dict[str, np.ndarray]:
    if os.path.exists(cache_path):
        data = dict(np.load(cache_path))
        if int(data["format"]) == CACHE_FORMAT and len(data["t"]) == len(entries):
            return data
    data = extract(entries)
    np.savez(cache_path, **data)
    return data


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--frames-dir", required=True)
    p.add_argument("--tsv", help="the recording's inputs, to drop another recording's frames")
    p.add_argument("--fps", type=float, help="frame rate, for frames numbered 1, 2, 3...")
    p.add_argument("--cache", required=True, help="output .npz")
    args = p.parse_args()
    cv2.setNumThreads(3)
    if args.fps:
        entries, dropped = vo.parse_frame_entries(args.frames_dir, fps=args.fps), 0
    else:
        entries, dropped = recording_frames(args.frames_dir, args.tsv)
    data = load_or_extract(args.cache, entries)
    n = np.diff(data["start"])
    print(
        f"frames={len(entries)} dropped_other_recording={dropped} gameplay={int(data['play'].sum())} "
        f"pairs={len(n)} median_matches={int(np.median(n)) if len(n) else 0}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
