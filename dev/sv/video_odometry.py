#!/usr/bin/env python3
"""Code-only (zero-token) visual odometry & stick reconstructor for SV Area Zero.

Stage 1 of the walkthrough-to-plan pipeline:
  1. Ingest frames from a directory (--frames-dir) or video file (--video).
  2. Estimate frame-to-frame camera rotation (dyaw_deg, dpitch_deg) using
     top far-band SIFT + RANSAC Kabsch 3D ray rotation (or Essential Matrix)
     with calibrated F_PX = 420.0 at 640x360, falling back to gradient-masked
     Farneback optical flow on low-texture/dark frames.
  3. Gate forward walking motion using derotated lower-ground optical flow,
     rejecting black/fade frames, static pauses, look-arounds, and scene cuts.
  4. Integrate 2D trajectory (t_s, x, y, yaw_deg, moving) in walking-seconds.
  5. Simplify the trajectory via Ramer-Douglas-Peucker (RDP) and reconstruct
     timed_sticks ([0.0, 1.0, +-1.0, 0.0, turn_ms] at 0.088 deg/ms + straight
     holds [0.0, 1.0, 0.0, 0.0, hold_ms]).
  6. Optionally evaluate against a ground-truth padbridge .tsv (--eval-tsv)
     and/or calibrated .plane.json (--eval-plane).
"""

import argparse
import glob
import json
import math
import os
import sys
import time
from typing import Dict, List, Optional, Sequence, Tuple

import cv2
import numpy as np

# Calibrated SV camera intrinsics at 640x360 (1260 px at 1920w -> 420 px at 640w)
WORK_W = 640
WORK_H = 360
F_PX = 420.0
CX = WORK_W * 0.5
CY = WORK_H * 0.5
K_MAT = np.array([[F_PX, 0.0, CX], [0.0, F_PX, CY], [0.0, 0.0, 1.0]], dtype=np.float64)

# Measured right-stick camera yaw rate (deg/ms) from full-circle closures
CAM_YAW_RATE_DEG_PER_MS = 0.088


def wrap_deg(angle: float) -> float:
    """Wrap angle in degrees to (-180, 180]."""
    return (angle + 180.0) % 360.0 - 180.0


def parse_frame_entries(
    frames_dir: str,
    fps: Optional[float] = None,
    t_start: Optional[float] = None,
    t_end: Optional[float] = None,
    sample_hz: Optional[float] = None,
) -> List[Tuple[float, str]]:
    """Return sorted list of (t_s, path) from a frame directory.

    Detects millisecond-named frames (e.g. 95207.jpg) automatically when fps is
    not explicitly set; otherwise treats sequential frames as 1/fps apart.
    """
    exts = ("*.jpg", "*.jpeg", "*.png")
    paths: List[str] = []
    for ext in exts:
        paths.extend(glob.glob(os.path.join(frames_dir, ext)))
    if not paths:
        raise FileNotFoundError(f"No image frames found in {frames_dir}")

    numeric_items: List[Tuple[int, str]] = []
    all_numeric = True
    for p in paths:
        stem = os.path.splitext(os.path.basename(p))[0]
        if stem.isdigit():
            numeric_items.append((int(stem), p))
        else:
            all_numeric = False
            break

    entries: List[Tuple[float, str]] = []
    if all_numeric:
        numeric_items.sort(key=lambda item: item[0])
        vals = [v for v, _ in numeric_items]
        diffs = [b - a for a, b in zip(vals, vals[1:]) if b > a]
        median_step = float(np.median(diffs)) if diffs else 1.0
        # Millisecond timestamps have median step >> 1 (typically ~100 ms)
        is_ms = (fps is None) and (median_step >= 10.0 or (vals[-1] > 10 * len(vals)))
        if is_ms:
            entries = [(v / 1000.0, p) for v, p in numeric_items]
        else:
            eff_fps = fps if (fps is not None and fps > 0) else 2.0
            v0 = vals[0]
            entries = [((v - v0) / eff_fps, p) for v, p in numeric_items]
    else:
        paths.sort()
        eff_fps = fps if (fps is not None and fps > 0) else 2.0
        entries = [(i / eff_fps, p) for i, p in enumerate(paths)]

    if t_start is not None:
        entries = [(t, p) for t, p in entries if t >= t_start]
    if t_end is not None:
        entries = [(t, p) for t, p in entries if t <= t_end]

    if sample_hz is not None and sample_hz > 0 and len(entries) > 1:
        min_dt = 1.0 / sample_hz
        subsampled = [entries[0]]
        for t, p in entries[1:]:
            if t - subsampled[-1][0] >= min_dt * 0.92:
                subsampled.append((t, p))
        entries = subsampled

    return entries


def iter_frames_from_dir(entries: Sequence[Tuple[float, str]]):
    """Yield (t_s, bgr_640x360) for each frame path."""
    for t_s, path in entries:
        img = cv2.imread(path)
        if img is None:
            continue
        if img.shape[1] != WORK_W or img.shape[0] != WORK_H:
            img = cv2.resize(img, (WORK_W, WORK_H), interpolation=cv2.INTER_AREA)
        yield t_s, img


def iter_frames_from_video(
    video_path: str,
    fps: float = 2.0,
    t_start: Optional[float] = None,
    t_end: Optional[float] = None,
):
    """Yield (t_s, bgr_640x360) sampled from a video file."""
    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened():
        raise RuntimeError(f"Cannot open video: {video_path}")
    src_fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
    f0 = int(round((t_start or 0.0) * src_fps))
    f1 = int(round(t_end * src_fps)) if t_end is not None else max(0, total_frames - 1)
    step = max(1, int(round(src_fps / max(fps, 0.1))))
    cap.set(cv2.CAP_PROP_POS_FRAMES, f0)
    try:
        for fidx in range(f0, f1 + 1):
            ok, frame = cap.read()
            if not ok:
                break
            if (fidx - f0) % step == 0:
                t_s = fidx / src_fps
                if frame.shape[1] != WORK_W or frame.shape[0] != WORK_H:
                    frame = cv2.resize(frame, (WORK_W, WORK_H), interpolation=cv2.INTER_AREA)
                yield t_s, frame
    finally:
        cap.release()


def is_fade_or_blank(gray: np.ndarray) -> bool:
    """Detect black/white fade or uniform blank screen."""
    mean_v = float(gray.mean())
    std_v = float(gray.std())
    return mean_v < 18.0 or mean_v > 245.0 or std_v < 10.0


def is_battle_or_dialog_frame(bgr: np.ndarray) -> bool:
    """Heuristic check for SV battle UI or full-width dark dialog box.

    Checks for:
      - Bottom-center dark translucent dialog box (very low texture & dark band
        spanning x in [120, 520], y in [280, 345]).
      - Bright white/red battle command menu on bottom-right (x in [490, 625],
        y in [225, 340] with high brightness and low saturation).
    """
    # Check bottom-center dialog box: SV dialog boxes are dark navy/charcoal
    # with crisp white text and uniform dark background.
    roi_dlg = bgr[290:345, 130:510]
    gray_dlg = cv2.cvtColor(roi_dlg, cv2.COLOR_BGR2GRAY)
    dark_frac = float((gray_dlg < 45).mean())
    bright_text_frac = float((gray_dlg > 200).mean())
    # A dialog box has a dominant dark fill (>65%) with a small amount of white text
    if dark_frac > 0.70 and 0.005 < bright_text_frac < 0.18:
        return True
    return False


def pixels_to_unit_rays(pts: np.ndarray, f_px: float = F_PX) -> np.ndarray:
    """Convert (N, 2) pixel coordinates at 640x360 to (N, 3) unit camera rays."""
    v = np.stack(
        [(pts[:, 0] - CX) / f_px, (pts[:, 1] - CY) / f_px, np.ones(len(pts), dtype=np.float64)],
        axis=1,
    )
    norms = np.linalg.norm(v, axis=1, keepdims=True)
    return v / np.maximum(norms, 1e-12)


def kabsch_rotation(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """Return 3x3 proper rotation R minimizing ||b - (R @ a.T).T||_F."""
    u, _, vt = np.linalg.svd(b.T @ a)
    d = 1.0 if np.linalg.det(u @ vt) >= 0.0 else -1.0
    return u @ np.diag([1.0, 1.0, d]) @ vt


def rotation_to_yaw_pitch_deg(r_mat: np.ndarray) -> Tuple[float, float]:
    """Extract pitch-invariant world (dyaw_deg, dpitch_deg) from cam1 -> cam2 R.

    In OpenCV camera coordinates (+X right, +Y down, +Z forward), when SV's
    third-person camera is pitched down by angle P > 0, the world vertical axis
    maps to (0, -cos P, +sin P), so world yaw splits into opposite-sign camera
    Y and Z rotation components (ry * rz < 0). Gating the (Y, Z) norm on
    (|ry| > 0.008 rad and ry * rz < 0) recovers exact world yaw during pitched
    turns without amplifying tiny roll jitter on straight frames:
      - dyaw: yaw right positive (deg)
      - dpitch: pitch up positive (deg)
    """
    rvec, _ = cv2.Rodrigues(r_mat)
    rx, ry, rz = float(rvec[0, 0]), float(rvec[1, 0]), float(rvec[2, 0])
    if abs(ry) > 0.008 and (ry * rz) < 0.0:
        dyaw = -math.copysign(math.degrees(math.hypot(ry, rz)), ry)
    else:
        dyaw = math.degrees(-ry)
    dpitch = math.degrees(-rx)
    return dyaw, dpitch


def ransac_kabsch_rotation(
    pts1: np.ndarray,
    pts2: np.ndarray,
    f_px: float = F_PX,
    thresh_deg: float = 0.6,
    iters: int = 200,
    seed: int = 0,
) -> Tuple[Optional[np.ndarray], int]:
    """RANSAC 3D rotation fit on matched pixel correspondences."""
    n = len(pts1)
    if n < 6:
        return None, 0
    a = pixels_to_unit_rays(pts1, f_px)
    b = pixels_to_unit_rays(pts2, f_px)
    rng = np.random.default_rng(seed)
    cos_thresh = math.cos(math.radians(thresh_deg))

    best_count = 0
    best_mask: Optional[np.ndarray] = None
    for _ in range(iters):
        idx = rng.choice(n, 2, replace=False)
        r_cand = kabsch_rotation(a[idx], b[idx])
        cos_err = np.sum((a @ r_cand.T) * b, axis=1)
        inl = cos_err >= cos_thresh
        cnt = int(inl.sum())
        if cnt > best_count:
            best_count = cnt
            best_mask = inl
            if best_count > 0.85 * n:
                break

    if best_mask is None or best_count < 6:
        return None, best_count
    r_final = kabsch_rotation(a[best_mask], b[best_mask])
    # One refinement pass on inliers
    cos_err = np.sum((a @ r_final.T) * b, axis=1)
    inl = cos_err >= cos_thresh
    if int(inl.sum()) >= 6:
        best_count = int(inl.sum())
        r_final = kabsch_rotation(a[inl], b[inl])
    return r_final, best_count


def estimate_rotation_essential(
    pts1: np.ndarray,
    pts2: np.ndarray,
) -> Tuple[Optional[np.ndarray], int]:
    """Estimate 3D rotation using Essential Matrix + recoverPose."""
    if len(pts1) < 10:
        return None, 0
    e_mat, inl = cv2.findEssentialMat(
        pts1, pts2, K_MAT, method=cv2.RANSAC, prob=0.999, threshold=1.8
    )
    if e_mat is None or e_mat.shape != (3, 3) or inl is None or int(inl.sum()) < 8:
        return None, 0
    _, r_mat, _, mask_pose = cv2.recoverPose(e_mat, pts1, pts2, K_MAT, mask=inl)
    n_inl = int(mask_pose.sum()) if mask_pose is not None else int(inl.sum())
    return r_mat, n_inl


def make_top_band_mask() -> np.ndarray:
    """Binary mask covering the upper far-field band (excluding HUD and player)."""
    mask = np.zeros((WORK_H, WORK_W), dtype=np.uint8)
    mask[8:192, 10:630] = 255
    # Exclude player head/upper body in center-bottom of top band
    mask[145:192, 255:385] = 0
    return mask


def make_full_vo_mask() -> np.ndarray:
    """Binary mask covering both upper far-field and lower-ground bands.

    Excludes the player center column (x in [255, 385], y >= 145), the
    bottom-right minimap (x >= 500, y >= 230), and the Area Zero subtitle
    band (y >= 260).
    """
    mask = np.zeros((WORK_H, WORK_W), dtype=np.uint8)
    mask[8:192, 10:630] = 255
    mask[205:260, 20:500] = 255
    mask[145:360, 255:385] = 0
    mask[230:360, 500:640] = 0
    return mask


def estimate_travel_angle_foe(
    pts1: np.ndarray,
    pts2: np.ndarray,
    r_mat: np.ndarray,
    f_px: float = F_PX,
    thresh_deg: float = 8.0,
    iters: int = 80,
    max_angle_deg: float = 45.0,
    seed: int = 0,
) -> Tuple[Optional[float], int]:
    """Estimate travel heading offset d_travel_deg relative to camera forward via FOE.

    Subtracts the pure-rotation homography H_rot = K @ R @ K^-1 from lower-ground
    correspondences (pts1 -> pts2). The remaining translational flow points
    radially outward from the Focus of Expansion (ex, ey); horizontal travel
    heading offset is atan2(ex - CX, f_px) (positive = walking right of camera).
    """
    if len(pts1) < 8:
        return None, 0
    k_mat = np.array([[f_px, 0.0, CX], [0.0, f_px, CY], [0.0, 0.0, 1.0]], dtype=np.float64)
    h_rot = k_mat @ r_mat @ np.linalg.inv(k_mat)
    p1_h = np.column_stack([pts1, np.ones(len(pts1), dtype=np.float64)])
    rot_h = p1_h @ h_rot.T
    p_rot = rot_h[:, :2] / np.maximum(rot_h[:, 2:3], 1e-9)

    du = pts2[:, 0] - p_rot[:, 0]
    dv = pts2[:, 1] - p_rot[:, 1]
    mag = np.hypot(du, dv)
    valid = (dv > 0.8) & (mag > 1.2) & (mag < 120.0)
    if int(valid.sum()) < 8:
        return None, 0

    u = pts1[valid, 0]
    v = pts1[valid, 1]
    du = du[valid]
    dv = dv[valid]
    mag = mag[valid]
    ux = du / mag
    vy = dv / mag
    n = len(u)

    rng = np.random.default_rng(seed)
    cos_thresh = math.cos(math.radians(thresh_deg))
    max_ex_off = f_px * math.tan(math.radians(max_angle_deg + 7.0))
    best_inl: Optional[np.ndarray] = None
    best_cnt = 0

    for _ in range(iters):
        i, j = rng.choice(n, 2, replace=False)
        det = dv[i] * (-du[j]) - (-du[i]) * dv[j]
        if abs(det) < 1e-3:
            continue
        bi = u[i] * dv[i] - v[i] * du[i]
        bj = u[j] * dv[j] - v[j] * du[j]
        ex = (bi * (-du[j]) - (-du[i]) * bj) / det
        ey = (dv[i] * bj - bi * dv[j]) / det
        if abs(ex - CX) > max_ex_off or ey < -180.0 or ey > 230.0:
            continue
        rx = u - ex
        ry = v - ey
        rnorm = np.hypot(rx, ry)
        dot = (rx * ux + ry * vy) / np.maximum(rnorm, 1e-6)
        inl = dot >= cos_thresh
        cnt = int(inl.sum())
        if cnt > best_cnt:
            best_cnt = cnt
            best_inl = inl
            if best_cnt > 0.8 * n:
                break

    if best_inl is None or best_cnt < 6 or best_cnt < 0.25 * n:
        return None, best_cnt

    w = 1.0 / np.maximum(mag[best_inl], 1.0)
    a_mat = np.column_stack([dv[best_inl], -du[best_inl]]) * w[:, None]
    b_vec = (u[best_inl] * dv[best_inl] - v[best_inl] * du[best_inl]) * w
    sol, _, _, _ = np.linalg.lstsq(a_mat, b_vec, rcond=None)
    ex, ey = float(sol[0]), float(sol[1])
    if abs(ex - CX) > max_ex_off or ey < -220.0 or ey > 240.0:
        return None, best_cnt
    d_travel = math.degrees(math.atan2(ex - CX, f_px))
    return max(-max_angle_deg, min(max_angle_deg, d_travel)), best_cnt


def compute_ground_motion_scores(
    prev_gray: np.ndarray,
    curr_gray: np.ndarray,
) -> Tuple[float, float]:
    """Return (ground_mad, player_mad) on raw grayscale frames for motion gating.

    Lower-ground band (y in [220, 345]) excludes the player center column and
    the bottom-right minimap. Player band (y in [180, 300], x in [270, 370])
    captures running-stride animation and ground scrolling behind the player.
    """
    diff_l = cv2.absdiff(prev_gray[220:345, 20:245], curr_gray[220:345, 20:245])
    diff_r = cv2.absdiff(prev_gray[220:345, 395:495], curr_gray[220:345, 395:495])
    ground_mad = float((diff_l.sum() + diff_r.sum()) / (diff_l.size + diff_r.size))
    player_mad = float(np.mean(cv2.absdiff(prev_gray[180:300, 270:370], curr_gray[180:300, 270:370])))
    return ground_mad, player_mad


def histogram_similarity(bgr1: np.ndarray, bgr2: np.ndarray) -> float:
    """Correlation similarity of coarse HSV histograms (detects scene cuts)."""
    h1 = cv2.calcHist([cv2.cvtColor(bgr1, cv2.COLOR_BGR2HSV)], [0, 1], None, [16, 8], [0, 180, 0, 256])
    h2 = cv2.calcHist([cv2.cvtColor(bgr2, cv2.COLOR_BGR2HSV)], [0, 1], None, [16, 8], [0, 180, 0, 256])
    cv2.normalize(h1, h1)
    cv2.normalize(h2, h2)
    return float(cv2.compareHist(h1, h2, cv2.HISTCMP_CORREL))


def estimate_trajectory(
    frame_iter,
    method: str = "kabsch",
    min_inliers: int = 10,
    ground_mad_thresh: float = 4.5,
    player_mad_thresh: float = 8.0,
    max_walk_yaw_rate: float = 55.0,
    sift_features: int = 1400,
    use_foe: bool = True,
) -> List[Dict]:
    """Run visual odometry across frames and return trajectory records."""
    sift = cv2.SIFT_create(nfeatures=sift_features, contrastThreshold=0.015, edgeThreshold=15)
    clahe = cv2.createCLAHE(clipLimit=3.5, tileGridSize=(8, 8))
    bf = cv2.BFMatcher(cv2.NORM_L2)
    vo_mask = make_full_vo_mask() if use_foe else make_top_band_mask()

    prev_kp = None
    prev_des = None
    prev_gray_eq = None
    prev_gray_raw = None
    prev_bgr = None
    prev_t: Optional[float] = None
    prev_bad = False

    raw_steps: List[Dict] = []

    for idx, (t_s, bgr) in enumerate(frame_iter):
        gray_raw = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        gray_eq = clahe.apply(gray_raw)
        bad_frame = is_fade_or_blank(gray_raw) or is_battle_or_dialog_frame(bgr)

        kp, des = (None, None) if bad_frame else sift.detectAndCompute(gray_eq, vo_mask)

        dyaw = 0.0
        dpitch = 0.0
        n_inl = 0
        d_travel_raw: Optional[float] = None
        foe_inl = 0
        used_method = "init"
        ground_mad = 0.0
        player_mad = 0.0
        is_cut = False
        dt = (t_s - prev_t) if prev_t is not None else 0.0

        if prev_t is not None:
            if bad_frame or prev_bad or dt <= 0.0 or dt > 3.0:
                used_method = "rejected"
                is_cut = True
            else:
                r_mat: Optional[np.ndarray] = None
                # 1. Try SIFT + Kabsch or Essential Matrix on top far-band
                if prev_des is not None and des is not None and len(prev_des) >= 10 and len(des) >= 10:
                    if use_foe:
                        top1 = [k_i for k_i, k in enumerate(prev_kp) if k.pt[1] < 192.0]
                        top2 = [k_i for k_i, k in enumerate(kp) if k.pt[1] < 192.0]
                    else:
                        top1 = list(range(len(prev_kp)))
                        top2 = list(range(len(kp)))
                    if len(top1) >= 10 and len(top2) >= 10:
                        knn = bf.knnMatch(prev_des[top1], des[top2], k=2)
                        good = [
                            m
                            for pair in knn
                            if len(pair) == 2
                            for m, n in [pair]
                            if m.distance < 0.76 * n.distance
                        ]
                        if len(good) >= 8:
                            pts1 = np.float64([prev_kp[top1[m.queryIdx]].pt for m in good])
                            pts2 = np.float64([kp[top2[m.trainIdx]].pt for m in good])
                            if method == "essential":
                                r_cand, n_inl = estimate_rotation_essential(pts1, pts2)
                            else:
                                r_cand, n_inl = ransac_kabsch_rotation(
                                    pts1, pts2, f_px=F_PX, thresh_deg=0.65, iters=200, seed=idx
                                )
                            if r_cand is not None and n_inl >= min_inliers:
                                dy_c, dp_c = rotation_to_yaw_pitch_deg(r_cand)
                                max_yaw = max(35.0, 220.0 * dt)
                                if abs(dy_c) <= max_yaw and abs(dp_c) <= max_yaw:
                                    dyaw, dpitch = dy_c, dp_c
                                    r_mat = r_cand
                                    used_method = method

                # 2. Fallback to gradient-masked Farneback on upper band if low inliers
                if used_method == "init":
                    hsim = histogram_similarity(prev_bgr, bgr)
                    if hsim < 0.35:
                        used_method = "cut"
                        is_cut = True
                    else:
                        roi1 = prev_gray_eq[20:190, 40:600]
                        roi2 = gray_eq[20:190, 40:600]
                        flow = cv2.calcOpticalFlowFarneback(
                            roi1, roi2, None, 0.5, 3, 15, 3, 5, 1.2, 0
                        )
                        gx = cv2.Sobel(roi1, cv2.CV_32F, 1, 0, ksize=3)
                        gy = cv2.Sobel(roi1, cv2.CV_32F, 0, 1, ksize=3)
                        gmask = np.hypot(gx, gy) > 10.0
                        if int(gmask.sum()) > 100:
                            dx = float(np.median(flow[:, :, 0][gmask]))
                            dy = float(np.median(flow[:, :, 1][gmask]))
                        else:
                            dx = float(np.median(flow[:, :, 0]))
                            dy = float(np.median(flow[:, :, 1]))
                        dyaw_fb = math.degrees(math.atan2(-dx, F_PX))
                        dpitch_fb = math.degrees(math.atan2(dy, F_PX))
                        max_yaw = max(30.0, 200.0 * dt)
                        if abs(dyaw_fb) <= max_yaw:
                            dyaw, dpitch = dyaw_fb, dpitch_fb
                        used_method = "farneback"

                # 3. Estimate lower-ground travel heading offset via FOE (Stage 2A)
                if (
                    use_foe
                    and not is_cut
                    and r_mat is not None
                    and abs(dyaw) < 8.0
                    and prev_des is not None
                    and des is not None
                ):
                    bot1 = [k_i for k_i, k in enumerate(prev_kp) if k.pt[1] >= 205.0]
                    bot2 = [k_i for k_i, k in enumerate(kp) if k.pt[1] >= 205.0]
                    if len(bot1) >= 10 and len(bot2) >= 10:
                        bknn = bf.knnMatch(prev_des[bot1], des[bot2], k=2)
                        bgood = [
                            m
                            for pair in bknn
                            if len(pair) == 2
                            for m, n in [pair]
                            if m.distance < 0.78 * n.distance
                        ]
                        if len(bgood) >= 8:
                            bp1 = np.float64([prev_kp[bot1[m.queryIdx]].pt for m in bgood])
                            bp2 = np.float64([kp[bot2[m.trainIdx]].pt for m in bgood])
                            d_travel_raw, foe_inl = estimate_travel_angle_foe(
                                bp1, bp2, r_mat, f_px=F_PX, seed=idx
                            )

                # 4. Compute lower-ground & player-region motion for forward-motion gating
                if not is_cut:
                    ground_mad, player_mad = compute_ground_motion_scores(prev_gray_raw, gray_raw)

        raw_steps.append(
            {
                "t_s": float(t_s),
                "dt": float(dt),
                "dyaw_deg": float(dyaw),
                "dpitch_deg": float(dpitch),
                "d_travel_raw": d_travel_raw,
                "foe_inliers": int(foe_inl),
                "n_inliers": int(n_inl),
                "method": used_method,
                "ground_mad": float(ground_mad),
                "player_mad": float(player_mad),
                "bad": bool(bad_frame or is_cut),
            }
        )

        prev_kp, prev_des = kp, des
        prev_gray_eq = gray_eq
        prev_gray_raw = gray_raw
        prev_bgr = bgr
        prev_t = t_s
        prev_bad = bad_frame

    # Smooth forward-motion gate with a 3-sample majority filter to reject
    # single-frame dropouts while filtering out static menus & fast in-place pans.
    n_steps = len(raw_steps)
    raw_moving: List[bool] = [False] * n_steps
    for i in range(1, n_steps):
        s = raw_steps[i]
        if s["bad"] or s["dt"] <= 1e-6:
            raw_moving[i] = False
            continue
        yaw_rate = abs(s["dyaw_deg"]) / s["dt"]
        raw_moving[i] = (
            s["ground_mad"] >= ground_mad_thresh
            and s["player_mad"] >= player_mad_thresh
            and yaw_rate < max_walk_yaw_rate
        )

    smoothed_moving: List[bool] = [False] * n_steps
    for i in range(1, n_steps):
        if raw_steps[i]["bad"]:
            smoothed_moving[i] = False
            continue
        lo = max(1, i - 1)
        hi = min(n_steps, i + 2)
        votes = [raw_moving[j] for j in range(lo, hi)]
        smoothed_moving[i] = sum(votes) * 2 >= len(votes)

    # Smooth FOE d_travel_deg with a 5-sample median + decay when observations drop out
    smoothed_d_travel: List[float] = [0.0] * n_steps
    if use_foe:
        prev_smooth = 0.0
        for i in range(1, n_steps):
            if not smoothed_moving[i]:
                prev_smooth = 0.0
                smoothed_d_travel[i] = 0.0
                continue
            lo = max(1, i - 2)
            hi = min(n_steps, i + 3)
            vals = [
                raw_steps[j]["d_travel_raw"]
                for j in range(lo, hi)
                if smoothed_moving[j] and raw_steps[j]["d_travel_raw"] is not None
            ]
            if vals:
                cur = float(np.median(vals))
                prev_smooth = 0.55 * cur + 0.45 * prev_smooth
            else:
                prev_smooth *= 0.8
            smoothed_d_travel[i] = max(-45.0, min(45.0, prev_smooth))

    # Integrate (x, y, yaw_deg) in walking-seconds
    yaw = 0.0
    x = 0.0
    y = 0.0
    traj: List[Dict] = []
    for i, step in enumerate(raw_steps):
        dyaw = step["dyaw_deg"]
        dt = step["dt"]
        moving = smoothed_moving[i]
        d_travel = smoothed_d_travel[i]
        if i > 0:
            travel_yaw_rad = math.radians(yaw + 0.5 * dyaw + d_travel)
            if moving:
                x += math.sin(travel_yaw_rad) * dt
                y += math.cos(travel_yaw_rad) * dt
            yaw += dyaw
        traj.append(
            {
                "t_s": round(step["t_s"], 4),
                "x": round(x, 4),
                "y": round(y, 4),
                "yaw_deg": round(yaw, 3),
                "d_travel_deg": round(d_travel, 2),
                "foe_inliers": step["foe_inliers"],
                "moving": bool(moving),
                "dyaw_deg": round(dyaw, 3),
                "dpitch_deg": round(step["dpitch_deg"], 3),
                "ground_mad": round(step["ground_mad"], 2),
                "player_mad": round(step["player_mad"], 2),
                "n_inliers": step["n_inliers"],
                "method": step["method"],
            }
        )
    return traj


def _point_to_segment_dist(
    p: Tuple[float, float], a: Tuple[float, float], b: Tuple[float, float]
) -> float:
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    if l2 <= 1e-12:
        return math.hypot(p[0] - a[0], p[1] - a[1])
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
    proj_x = a[0] + t * dx
    proj_y = a[1] + t * dy
    return math.hypot(p[0] - proj_x, p[1] - proj_y)


def rdp_simplify(points: Sequence[Tuple[float, float]], eps: float) -> List[int]:
    """Ramer-Douglas-Peucker simplification returning kept vertex indices."""
    n = len(points)
    if n <= 2:
        return list(range(n))

    keep = [False] * n
    keep[0] = True
    keep[-1] = True
    stack = [(0, n - 1)]
    while stack:
        i0, i1 = stack.pop()
        max_d = -1.0
        max_idx = -1
        a, b = points[i0], points[i1]
        for k in range(i0 + 1, i1):
            d = _point_to_segment_dist(points[k], a, b)
            if d > max_d:
                max_d = d
                max_idx = k
        if max_d > eps and max_idx != -1:
            keep[max_idx] = True
            stack.append((i0, max_idx))
            stack.append((max_idx, i1))
    return [i for i, flag in enumerate(keep) if flag]


def reconstruct_timed_sticks(
    traj: Sequence[Dict],
    rdp_eps: float = 0.8,
    yaw_rate_deg_per_ms: float = CAM_YAW_RATE_DEG_PER_MS,
    min_turn_deg: float = 3.0,
    min_seg_s: float = 0.35,
) -> Tuple[List[List[float]], List[Dict]]:
    """Convert integrated trajectory into timed_sticks via RDP simplification.

    Returns:
      - timed_sticks: list of [lx, ly, rx, ry, duration_ms]
      - simplified_waypoints: list of {t_s, x, y, bearing_deg, seg_len_s}
    """
    if len(traj) < 2:
        return [], []

    pts = [(p["x"], p["y"]) for p in traj]
    # Remove duplicate consecutive stationary points for cleaner RDP
    uniq_idx = [0]
    for i in range(1, len(pts)):
        if math.hypot(pts[i][0] - pts[uniq_idx[-1]][0], pts[i][1] - pts[uniq_idx[-1]][1]) > 1e-4:
            uniq_idx.append(i)
    if len(uniq_idx) < 2:
        return [], []

    uniq_pts = [pts[i] for i in uniq_idx]
    kept_local = rdp_simplify(uniq_pts, eps=rdp_eps)
    kept_idx = [uniq_idx[k] for k in kept_local]

    # Merge tiny segments shorter than min_seg_s
    merged_idx = [kept_idx[0]]
    for idx in kept_idx[1:-1]:
        px, py = pts[merged_idx[-1]]
        qx, qy = pts[idx]
        if math.hypot(qx - px, qy - py) >= min_seg_s:
            merged_idx.append(idx)
    if kept_idx[-1] != merged_idx[-1]:
        merged_idx.append(kept_idx[-1])

    waypoints: List[Dict] = []
    sticks: List[List[float]] = []
    cur_heading = traj[merged_idx[0]]["yaw_deg"]

    for seg_i, (i0, i1) in enumerate(zip(merged_idx, merged_idx[1:])):
        p0, p1 = pts[i0], pts[i1]
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        seg_len = math.hypot(dx, dy)
        if seg_len < 1e-3:
            continue
        target_bearing = math.degrees(math.atan2(dx, dy))
        delta = wrap_deg(target_bearing - cur_heading)

        turn_ms = 0
        if abs(delta) >= min_turn_deg:
            turn_ms = int(round(abs(delta) / yaw_rate_deg_per_ms))
            rx = 1.0 if delta > 0.0 else -1.0
            if turn_ms > 0:
                sticks.append([0.0, 1.0, rx, 0.0, turn_ms])
            cur_heading = cur_heading + rx * yaw_rate_deg_per_ms * turn_ms

        # Account for forward distance covered while executing the turn arc
        hold_ms = int(round(seg_len * 1000.0)) - turn_ms
        if hold_ms > 0:
            sticks.append([0.0, 1.0, 0.0, 0.0, hold_ms])

        if seg_i == 0:
            waypoints.append(
                {
                    "t_s": traj[i0]["t_s"],
                    "x": round(p0[0], 3),
                    "y": round(p0[1], 3),
                    "bearing_deg": round(target_bearing, 2),
                    "seg_len_s": round(seg_len, 3),
                }
            )
        waypoints.append(
            {
                "t_s": traj[i1]["t_s"],
                "x": round(p1[0], 3),
                "y": round(p1[1], 3),
                "bearing_deg": round(target_bearing, 2),
                "seg_len_s": round(seg_len, 3),
            }
        )

    return sticks, waypoints


def replay_timed_sticks(
    sticks: Sequence[Sequence[float]],
    yaw_rate_deg_per_ms: float = CAM_YAW_RATE_DEG_PER_MS,
    start: Tuple[float, float] = (0.0, 0.0),
    h0: float = 0.0,
) -> List[Tuple[float, float]]:
    """Dead-reckon timed_sticks at 1 walking-second/s (matches plane_scale.dr)."""
    x, y = start
    yaw = h0
    path = [(x, y)]
    for lx, ly, rx, _ry, ms in sticks:
        n = max(1, int(ms / 50))
        for _ in range(n):
            dt = ms / n
            yaw += rx * yaw_rate_deg_per_ms * dt
            mag = math.hypot(lx, ly)
            if mag > 0.5:
                h = math.radians(yaw) + math.atan2(lx, ly)
                sp = min(1.0, mag)
                x += sp * math.sin(h) * (dt / 1000.0)
                y += sp * math.cos(h) * (dt / 1000.0)
            path.append((x, y))
    return path


def load_tsv(tsv_path: str) -> List[Tuple[float, float, float, float, float, str]]:
    """Load padbridge TSV -> list of (t_s, lx, ly, rx, ry, buttons)."""
    rows: List[Tuple[float, float, float, float, float, str]] = []
    with open(tsv_path, "r", encoding="utf-8") as fh:
        for line in fh:
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            parts = s.split("\t")
            t_s = int(parts[0]) / 1000.0
            lx, ly, rx, ry = (float(parts[1]), float(parts[2]), float(parts[3]), float(parts[4]))
            btns = parts[5] if len(parts) > 5 else ""
            rows.append((t_s, lx, ly, rx, ry, btns))
    return rows


def evaluate_against_tsv(
    traj: Sequence[Dict],
    tsv_path: str,
    yaw_rate_deg_per_ms: float = CAM_YAW_RATE_DEG_PER_MS,
) -> Dict:
    """Compare trajectory moving gate and camera turns against ground-truth TSV."""
    rows = load_tsv(tsv_path)
    if not rows or len(traj) < 2:
        return {"error": "empty_input"}

    t0 = traj[0]["t_s"]
    t1 = traj[-1]["t_s"]

    # Helper: lookup stick state at time t_s (piecewise constant from last TSV row)
    tsv_times = np.array([r[0] for r in rows], dtype=np.float64)

    def stick_at(t_s: float) -> Tuple[float, float, float, float]:
        idx = int(np.searchsorted(tsv_times, t_s, side="right")) - 1
        idx = max(0, min(len(rows) - 1, idx))
        _, lx, ly, rx, ry, _ = rows[idx]
        return lx, ly, rx, ry

    # 1. Moving-gate metrics
    tp = fp = fn = tn = 0
    for step in traj[1:]:
        lx, ly, _, _ = stick_at(step["t_s"])
        gt_moving = math.hypot(lx, ly) > 0.3
        pred_moving = bool(step["moving"])
        if gt_moving and pred_moving:
            tp += 1
        elif not gt_moving and pred_moving:
            fp += 1
        elif gt_moving and not pred_moving:
            fn += 1
        else:
            tn += 1
    precision = tp / max(1, tp + fp)
    recall = tp / max(1, tp + fn)
    f1 = 2 * precision * recall / max(1e-9, precision + recall)

    # 2. Extract GT right-stick turn events (>= 8 deg) in [t0, t1]
    gt_turns: List[Tuple[float, float, float]] = []
    cur: Optional[List[float]] = None
    for a, b in zip(rows, rows[1:]):
        if b[0] < t0 or a[0] > t1:
            continue
        seg_a = max(a[0], t0)
        seg_b = min(b[0], t1)
        dt_ms = (seg_b - seg_a) * 1000.0
        if dt_ms <= 0:
            continue
        rx = a[3]
        if abs(rx) > 0.2:
            if cur is None or (rx * cur[2] < 0):
                if cur is not None:
                    gt_turns.append((cur[0], cur[1], cur[2]))
                cur = [seg_a, seg_b, rx * yaw_rate_deg_per_ms * dt_ms]
            else:
                cur[1] = seg_b
                cur[2] += rx * yaw_rate_deg_per_ms * dt_ms
        else:
            if cur is not None and (seg_a - cur[1]) > 0.4:
                gt_turns.append((cur[0], cur[1], cur[2]))
                cur = None
    if cur is not None:
        gt_turns.append((cur[0], cur[1], cur[2]))
    gt_turns = [t for t in gt_turns if abs(t[2]) >= 8.0]

    # Compare VO yaw change over each GT right-stick turn window (+-0.25s pad)
    traj_t = np.array([p["t_s"] for p in traj], dtype=np.float64)
    traj_yaw = np.array([p["yaw_deg"] for p in traj], dtype=np.float64)

    turn_errors: List[float] = []
    matched_turns = 0
    for ta, tb, gt_ang in gt_turns:
        ya = float(np.interp(max(t0, ta - 0.15), traj_t, traj_yaw))
        yb = float(np.interp(min(t1, tb + 0.15), traj_t, traj_yaw))
        vo_ang = yb - ya
        err = abs(vo_ang - gt_ang)
        turn_errors.append(err)
        # Recall: same sign and at least 50% of magnitude (or within 12 deg)
        if (vo_ang * gt_ang > 0) and (abs(vo_ang) >= 0.5 * abs(gt_ang) or err <= 12.0):
            matched_turns += 1

    turn_recall = matched_turns / max(1, len(gt_turns))
    med_turn_err = float(np.median(turn_errors)) if turn_errors else 0.0

    # Also measure total GT moving seconds in [t0, t1]
    gt_move_s = 0.0
    for a, b in zip(rows, rows[1:]):
        if b[0] < t0 or a[0] > t1:
            continue
        dt_s = min(b[0], t1) - max(a[0], t0)
        if dt_s > 0 and math.hypot(a[1], a[2]) > 0.3:
            gt_move_s += dt_s

    return {
        "moving_precision": round(precision, 4),
        "moving_recall": round(recall, 4),
        "moving_f1": round(f1, 4),
        "gt_moving_s": round(gt_move_s, 2),
        "gt_rs_turn_count": len(gt_turns),
        "matched_rs_turns": matched_turns,
        "rs_turn_recall": round(turn_recall, 4),
        "median_rs_turn_yaw_err_deg": round(med_turn_err, 2),
    }


def _polyline_cte(
    query_pts: Sequence[Tuple[float, float]],
    ref_pts: Sequence[Tuple[float, float]],
) -> np.ndarray:
    """Compute unsigned point-to-polyline cross-track error for each query point."""
    errs = []
    for p in query_pts:
        best = min(_point_to_segment_dist(p, a, b) for a, b in zip(ref_pts, ref_pts[1:]))
        errs.append(best)
    return np.array(errs, dtype=np.float64)


def _polyline_bearings_by_arc(
    pts: Sequence[Tuple[float, float]],
) -> Tuple[np.ndarray, np.ndarray]:
    """Return (arc_s, bearing_deg) at each segment midpoint of a polyline."""
    arcs = []
    bearings = []
    s = 0.0
    for a, b in zip(pts, pts[1:]):
        seg = math.hypot(b[0] - a[0], b[1] - a[1])
        if seg > 1e-4:
            arcs.append(s + 0.5 * seg)
            bearings.append(math.degrees(math.atan2(b[0] - a[0], b[1] - a[1])))
            s += seg
    return np.array(arcs, dtype=np.float64), np.array(bearings, dtype=np.float64)


def evaluate_against_plane(
    traj: Sequence[Dict],
    sticks: Sequence[Sequence[float]],
    plane_path: str,
) -> Dict:
    """Compare reconstructed trajectory & replayed sticks against plane.json driven path."""
    with open(plane_path, "r", encoding="utf-8") as fh:
        plane = json.load(fh)
    driven = [(float(p[0]), float(p[1])) for p in plane["driven"]]
    vo_pts = [(p["x"], p["y"]) for p in traj]
    stick_pts = replay_timed_sticks(sticks)

    driven_len = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(driven, driven[1:]))
    vo_len = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(vo_pts, vo_pts[1:]))
    stick_len = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(stick_pts, stick_pts[1:]))

    vo_cte = _polyline_cte(vo_pts, driven)
    stick_cte = _polyline_cte(stick_pts, driven) if len(stick_pts) >= 2 else np.array([0.0])

    # Heading comparison along normalized arc-length
    ref_s, ref_b = _polyline_bearings_by_arc(driven)
    vo_s, vo_b = _polyline_bearings_by_arc(vo_pts)
    yaw_errs = []
    if len(ref_s) >= 2 and len(vo_s) >= 2:
        ref_u = ref_s / max(ref_s[-1], 1e-6)
        vo_u = vo_s / max(vo_s[-1], 1e-6)
        ref_b_unwrap = np.degrees(np.unwrap(np.radians(ref_b)))
        vo_b_unwrap = np.degrees(np.unwrap(np.radians(vo_b)))
        sample_u = np.linspace(0.02, 0.98, 50)
        rb_i = np.interp(sample_u, ref_u, ref_b_unwrap)
        vb_i = np.interp(sample_u, vo_u, vo_b_unwrap)
        yaw_errs = [abs(wrap_deg(float(v - r))) for v, r in zip(vb_i, rb_i)]

    vo_end_err = math.hypot(vo_pts[-1][0] - driven[-1][0], vo_pts[-1][1] - driven[-1][1])
    stick_end_err = (
        math.hypot(stick_pts[-1][0] - driven[-1][0], stick_pts[-1][1] - driven[-1][1])
        if stick_pts
        else 0.0
    )

    return {
        "driven_len_s": round(driven_len, 2),
        "vo_len_s": round(vo_len, 2),
        "stick_len_s": round(stick_len, 2),
        "vo_cte_median_s": round(float(np.median(vo_cte)), 2),
        "vo_cte_mean_s": round(float(np.mean(vo_cte)), 2),
        "vo_cte_p90_s": round(float(np.percentile(vo_cte, 90)), 2),
        "vo_endpoint_err_s": round(vo_end_err, 2),
        "stick_cte_median_s": round(float(np.median(stick_cte)), 2),
        "stick_cte_mean_s": round(float(np.mean(stick_cte)), 2),
        "stick_endpoint_err_s": round(stick_end_err, 2),
        "median_heading_err_deg": round(float(np.median(yaw_errs)), 2) if yaw_errs else 0.0,
    }


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Code-only visual odometry and timed_sticks reconstructor for SV Area Zero."
    )
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--frames-dir", help="Directory of ordered frame images (.jpg/.png)")
    src.add_argument("--video", help="Path to walkthrough video file")
    p.add_argument("--fps", type=float, default=None, help="Frame rate for video or sequential frame dir")
    p.add_argument("--sample-hz", type=float, default=None, help="Optional max sampling Hz for frame dir")
    p.add_argument("--t-start", type=float, default=None, help="Start time in seconds")
    p.add_argument("--t-end", type=float, default=None, help="End time in seconds")
    p.add_argument(
        "--method",
        choices=("kabsch", "essential"),
        default="kabsch",
        help="Primary camera rotation estimator (default: kabsch)",
    )
    p.add_argument("--ground-mad-thresh", type=float, default=4.5, help="Lower-ground MAD threshold for moving gate")
    p.add_argument("--max-walk-yaw-rate", type=float, default=55.0, help="Max yaw rate (deg/s) while walking")
    p.add_argument("--no-foe", action="store_true", help="Disable Stage 2A FOE travel-angle offset estimation")
    p.add_argument("--rdp-eps", type=float, default=0.8, help="RDP simplification epsilon in walking-seconds")
    p.add_argument("--eval-tsv", default=None, help="Ground-truth padbridge .tsv for evaluation")
    p.add_argument("--eval-plane", default=None, help="Ground-truth .plane.json for evaluation")
    p.add_argument("--out", default=None, help="Optional output JSON path")
    return p


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_arg_parser().parse_args(argv)
    t_wall0 = time.perf_counter()

    if args.frames_dir:
        entries = parse_frame_entries(
            args.frames_dir,
            fps=args.fps,
            t_start=args.t_start,
            t_end=args.t_end,
            sample_hz=args.sample_hz,
        )
        frame_iter = iter_frames_from_dir(entries)
        n_input = len(entries)
    else:
        eff_fps = args.fps if args.fps is not None else 2.0
        frame_iter = iter_frames_from_video(
            args.video, fps=eff_fps, t_start=args.t_start, t_end=args.t_end
        )
        n_input = None

    traj = estimate_trajectory(
        frame_iter,
        method=args.method,
        ground_mad_thresh=args.ground_mad_thresh,
        max_walk_yaw_rate=args.max_walk_yaw_rate,
        use_foe=not args.no_foe,
    )
    sticks, waypoints = reconstruct_timed_sticks(traj, rdp_eps=args.rdp_eps)
    elapsed_s = time.perf_counter() - t_wall0

    moving_frames = sum(1 for p in traj if p["moving"])
    method_counts: Dict[str, int] = {}
    for p in traj:
        m = p["method"]
        method_counts[m] = method_counts.get(m, 0) + 1
    total_walk_s = sum(
        math.hypot(b["x"] - a["x"], b["y"] - a["y"]) for a, b in zip(traj, traj[1:])
    )

    result: Dict = {
        "summary": {
            "frames_processed": len(traj),
            "frames_input": n_input if n_input is not None else len(traj),
            "t_start_s": traj[0]["t_s"] if traj else 0.0,
            "t_end_s": traj[-1]["t_s"] if traj else 0.0,
            "moving_frames": moving_frames,
            "walk_distance_s": round(total_walk_s, 2),
            "end_xy": [traj[-1]["x"], traj[-1]["y"]] if traj else [0.0, 0.0],
            "end_yaw_deg": traj[-1]["yaw_deg"] if traj else 0.0,
            "stick_segments": len(sticks),
            "turn_segments": sum(1 for s in sticks if abs(s[2]) > 0.1),
            "method_counts": method_counts,
            "runtime_s": round(elapsed_s, 2),
        },
        "timed_sticks": sticks,
        "waypoints": waypoints,
        "trajectory": traj,
    }

    if args.eval_tsv:
        result["eval_tsv"] = evaluate_against_tsv(traj, args.eval_tsv)
    if args.eval_plane:
        result["eval_plane"] = evaluate_against_plane(traj, sticks, args.eval_plane)

    if args.out:
        with open(args.out, "w", encoding="utf-8") as fh:
            json.dump(result, fh, indent=2)

    # Print concise human-readable report
    s = result["summary"]
    print(
        f"frames={s['frames_processed']} t=[{s['t_start_s']:.1f}s..{s['t_end_s']:.1f}s] "
        f"moving={s['moving_frames']}/{s['frames_processed']} walk={s['walk_distance_s']:.2f}s "
        f"end=({s['end_xy'][0]:.2f}, {s['end_xy'][1]:.2f}) yaw={s['end_yaw_deg']:+.1f}deg "
        f"sticks={s['stick_segments']} (turns={s['turn_segments']}) runtime={s['runtime_s']:.2f}s"
    )
    print(f"methods={s['method_counts']}")
    if "eval_tsv" in result:
        print(f"eval_tsv={json.dumps(result['eval_tsv'])}")
    if "eval_plane" in result:
        print(f"eval_plane={json.dumps(result['eval_plane'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
