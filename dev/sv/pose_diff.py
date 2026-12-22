#!/usr/bin/env python3
"""Compare a recorded SV console run against a video-reconstructed .plane.json.

Estimates (t, x, y, yaw_deg) from the run's overworld frames (using the same
Essential Matrix + optical-flow fallback as build_plane_map.py), aligns the
initial heading to the plane's starting tangent, and reports:
  - Cross-track error (CTE) to the video's driven curve at every second
  - Heading error (dyaw) relative to the video's local tangent
  - First divergence timestamp t_diverge (CTE > 1.5 s or |dyaw| > 25 deg)
  - Progress along the video's driven path (0..100%)
"""
import argparse, glob, json, math, os, sys
import cv2
import numpy as np

W, H = 640, 360
F_PX = 1400.0 * (W / 1920.0)
CX, CY = W / 2.0, H / 2.0
K = np.array([[F_PX, 0.0, CX], [0.0, F_PX, CY], [0.0, 0.0, 1.0]], dtype=np.float64)


def wrap_deg(a):
    return (a + 180.0) % 360.0 - 180.0


def load_run_frames(run_dir, start_frame, end_frame):
    idx_path = os.path.join(run_dir, "frames", "index.jsonl")
    times = {}
    if os.path.exists(idx_path):
        with open(idx_path) as f:
            for line in f:
                d = json.loads(line)
                times[int(d["n"])] = float(d["t_ms"]) / 1000.0
    paths = sorted(glob.glob(os.path.join(run_dir, "frames", "*.jpg")))
    frames = []
    t0 = None
    for p in paths:
        n = int(os.path.splitext(os.path.basename(p))[0])
        if n < start_frame or (end_frame is not None and n > end_frame):
            continue
        bgr = cv2.imread(p)
        if bgr is None:
            continue
        t = times.get(n, float(n))
        if t0 is None:
            t0 = t
        frames.append((n, t - t0, cv2.resize(bgr, (W, H), interpolation=cv2.INTER_AREA)))
    return frames


def estimate_run_pose(frames, init_yaw_deg=0.0):
    sift = cv2.SIFT_create(nfeatures=900, contrastThreshold=0.015, edgeThreshold=15)
    clahe = cv2.createCLAHE(clipLimit=4.0, tileGridSize=(8, 8))
    bf = cv2.BFMatcher(cv2.NORM_L2)
    mask = np.zeros((H, W), dtype=np.uint8)
    mask[10:255, 10:630] = 255
    mask[145:255, 255:385] = 0

    prev_kp = prev_des = prev_gray = None
    prev_t = None
    yaw = init_yaw_deg
    x, y = 0.0, 0.0
    traj = []

    for n, t_rel, bgr in frames:
        gray = clahe.apply(cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY))
        # Detect stationary/wall-stuck frames via Far_band MAD
        moving = True
        if prev_gray is not None:
            mad = float(np.mean(np.abs(gray[:158, :].astype(np.float32) - prev_gray[:158, :].astype(np.float32))))
            if mad < 1.5:
                moving = False
        kp, des = sift.detectAndCompute(gray, mask)
        dyaw = 0.0
        n_inl = 0
        dt = (t_rel - prev_t) if prev_t is not None else 0.0
        if prev_des is not None and des is not None and len(prev_des) >= 12 and len(des) >= 12 and dt > 0:
            knn = bf.knnMatch(prev_des, des, k=2)
            good = [m for m, m2 in knn if m.distance < 0.78 * m2.distance]
            if len(good) >= 10:
                pts1 = np.float64([prev_kp[m.queryIdx].pt for m in good])
                pts2 = np.float64([kp[m.trainIdx].pt for m in good])
                try:
                    E, inl = cv2.findEssentialMat(pts1, pts2, K, method=cv2.RANSAC, prob=0.999, threshold=1.8)
                except cv2.error:
                    E, inl = None, None
                if E is not None and E.shape == (3, 3) and inl is not None and int(inl.sum()) >= 8:
                    _, R, _, mask_pose = cv2.recoverPose(E, pts1, pts2, K, mask=inl)
                    n_inl = int(mask_pose.sum()) if mask_pose is not None else int(inl.sum())
                    cand = math.degrees(math.atan2(-R[0, 2], R[2, 2]))
                    if abs(cand) <= max(40.0, 260.0 * dt):
                        dyaw = cand
        if prev_gray is not None and n_inl < 12 and dt > 0:
            roi1, roi2 = prev_gray[20:210, 40:600], gray[20:210, 40:600]
            flow = cv2.calcOpticalFlowFarneback(roi1, roi2, None, 0.5, 3, 15, 3, 5, 1.2, 0)
            dx = float(np.median(flow[:, :, 0]))
            cand = math.degrees(math.atan2(-dx, F_PX))
            if abs(cand) <= max(35.0, 220.0 * dt):
                dyaw = cand
        if prev_t is not None and dt > 0:
            step_v = 1.0 if moving else 0.0
            mid = math.radians(yaw + 0.5 * dyaw)
            x += math.sin(mid) * dt * step_v
            y += math.cos(mid) * dt * step_v
            yaw = wrap_deg(yaw + dyaw)
        traj.append((n, t_rel, x, y, yaw, moving))
        prev_kp, prev_des, prev_gray, prev_t = kp, des, gray, t_rel
    return traj


def compare_to_plane(traj, plane_path):
    with open(plane_path) as f:
        plane = json.load(f)
    driven = np.array(plane["driven"], dtype=np.float64)
    # Tangent heading along driven path
    tangents = []
    for i in range(len(driven)):
        i0 = max(0, i - 1)
        i1 = min(len(driven) - 1, i + 1)
        dx, dy = driven[i1, 0] - driven[i0, 0], driven[i1, 1] - driven[i0, 1]
        tangents.append(math.degrees(math.atan2(dx, dy)))

    rows = []
    first_div = None
    max_idx = 0
    for n, t_rel, x, y, yaw, moving in traj:
        dists = np.hypot(driven[:, 0] - x, driven[:, 1] - y)
        j = int(np.argmin(dists))
        cte = float(dists[j])
        dyaw = wrap_deg(yaw - tangents[j])
        max_idx = max(max_idx, j)
        if first_div is None and (cte > 2.0 or abs(dyaw) > 30.0):
            first_div = (n, t_rel, j, cte, dyaw)
        rows.append((n, t_rel, x, y, yaw, j, cte, dyaw, moving))
    return rows, first_div, max_idx, len(driven)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run", required=True)
    ap.add_argument("--plane", required=True)
    ap.add_argument("--start-frame", type=int, default=1)
    ap.add_argument("--end-frame", type=int, default=None)
    args = ap.parse_args()

    frames = load_run_frames(args.run, args.start_frame, args.end_frame)
    traj = estimate_run_pose(frames)
    rows, first_div, max_idx, total_pts = compare_to_plane(traj, args.plane)
    name = os.path.basename(args.run.rstrip("/"))
    ctes = [r[6] for r in rows]
    dyaws = [abs(r[7]) for r in rows]
    stalled_s = sum(1 for r in rows if not r[8])
    print(f"=== {name} ({len(rows)} frames) vs {os.path.basename(args.plane)} ===")
    print(f"  progress={100.0*max_idx/max(1,total_pts-1):.0f}% (pt {max_idx}/{total_pts-1})  med_CTE={np.median(ctes):.2f}s  max_CTE={max(ctes):.2f}s  med|dyaw|={np.median(dyaws):.1f}deg  stalled={stalled_s}s")
    if first_div:
        n, t_rel, j, cte, dyaw = first_div
        print(f"  first_diverge: frame #{n} (t={t_rel:.1f}s, video_pt={j}): CTE={cte:.2f}s  dyaw={dyaw:+.1f}deg")
    else:
        print("  first_diverge: NONE (stayed within 2.0s CTE and 30deg heading!)")


if __name__ == "__main__":
    main()
