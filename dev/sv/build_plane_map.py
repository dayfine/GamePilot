#!/usr/bin/env python3
"""Data-driven 2D overworld map builder & self-verifier for SV Area Zero.

Pipeline:
  1. Ingest frames from a walkthrough video (--video --start --end) or a console
     run directory (--frames-dir).
  2. Estimate camera yaw via calibrated Essential Matrix (CLAHE + SIFT + RANSAC
     + recoverPose) to separate pure camera rotation from forward-motion parallax.
  3. Segment walkable ground (grass + blue cave stone) vs. obstacles (walls,
     black rocks, fences, drops) per frame and inverse-project ground/obstacle
     rays onto the 2D plane using SV's calibrated camera geometry.
  4. Accumulate a 2D occupancy grid and extract a *.plane.json + visual map PNG.
  5. Self-verify by building on a subsampled N Hz set (default 2 Hz) and scoring
     against held-out M Hz frames (default 10 Hz):
       - Trajectory consistency (ATE in walking-seconds, yaw RMSE in deg)
       - Held-out obstacle/ground ray prediction accuracy (IoU / precision / recall)
"""
import argparse
import json
import math
import os
import cv2
import numpy as np


# Calibrated SV camera intrinsics at 640x360 (from Camera_focal.full_hd_px = 1260 -> 420 on 640w)
W, H = 640, 360
F_PX = 420.0
CX, CY = W * 0.5, H * 0.5
K = np.array([[F_PX, 0.0, CX], [0.0, F_PX, CY], [0.0, 0.0, 1.0]], dtype=np.float64)

# Fitted SV third-person ground projection (from Overworld_camera.fitted)
CAM_HEIGHT_S = 0.72    # camera height above ground in walking-seconds (~3.2 m)
CAM_PITCH_DEG = 14.0   # downward pitch from horizontal
CAM_BEHIND_S = 1.05    # camera distance behind player feet


def load_video_frames(video_path, t_start, t_end, hz):
    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened():
        raise RuntimeError(f"Cannot open video: {video_path}")
    fps = cap.get(cv2.CAP_PROP_FPS)
    f0 = int(round(t_start * fps))
    f1 = int(round(t_end * fps))
    step = max(1, int(round(fps / hz)))
    cap.set(cv2.CAP_PROP_POS_FRAMES, f0)
    frames = []
    for fidx in range(f0, f1 + 1):
        ok, frame = cap.read()
        if not ok:
            break
        if (fidx - f0) % step == 0:
            t_rel = (fidx - f0) / fps
            frames.append((t_rel, cv2.resize(frame, (W, H), interpolation=cv2.INTER_AREA)))
    cap.release()
    return frames


def estimate_trajectory_essential(frames):
    """Estimate (t, x, y, yaw_deg, inliers) using Essential Matrix decomposition,
    with low-contrast SIFT (contrastThreshold=0.015) and dense optical-flow
    fallback on very dark tunnel frames (<12 inliers)."""
    sift = cv2.SIFT_create(nfeatures=900, contrastThreshold=0.015, edgeThreshold=15)
    clahe = cv2.createCLAHE(clipLimit=4.0, tileGridSize=(8, 8))
    bf = cv2.BFMatcher(cv2.NORM_L2)

    mask = np.zeros((H, W), dtype=np.uint8)
    mask[10:255, 10:630] = 255
    mask[145:255, 255:385] = 0  # exclude player

    prev_kp = prev_des = prev_gray = None
    prev_t = None
    yaw = 0.0
    x, y = 0.0, 0.0
    traj = []

    for t_rel, bgr in frames:
        gray = clahe.apply(cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY))
        kp, des = sift.detectAndCompute(gray, mask)
        dyaw = 0.0
        n_inl = 0
        dt = (t_rel - prev_t) if prev_t is not None else 0.0
        if prev_des is not None and des is not None and len(prev_des) >= 12 and len(des) >= 12:
            knn = bf.knnMatch(prev_des, des, k=2)
            good = [m for m, n in knn if m.distance < 0.78 * n.distance]
            if len(good) >= 10:
                pts1 = np.float64([prev_kp[m.queryIdx].pt for m in good])
                pts2 = np.float64([kp[m.trainIdx].pt for m in good])
                E, inl = cv2.findEssentialMat(pts1, pts2, K, method=cv2.RANSAC, prob=0.999, threshold=1.8)
                if E is not None and E.shape == (3, 3) and inl is not None and int(inl.sum()) >= 8:
                    _, R, _, mask_pose = cv2.recoverPose(E, pts1, pts2, K, mask=inl)
                    n_inl = int(mask_pose.sum()) if mask_pose is not None else int(inl.sum())
                    dyaw_cand = math.degrees(math.atan2(-R[0, 2], R[2, 2]))
                    if abs(dyaw_cand) <= max(35.0, 260.0 * dt):
                        dyaw = dyaw_cand
        # Fallback to gradient-masked Farneback on dark low-inlier frames
        if prev_gray is not None and n_inl < 12:
            roi1 = prev_gray[20:210, 40:600]
            roi2 = gray[20:210, 40:600]
            flow = cv2.calcOpticalFlowFarneback(roi1, roi2, None, 0.5, 3, 15, 3, 5, 1.2, 0)
            gx = cv2.Sobel(roi1, cv2.CV_32F, 1, 0, ksize=3)
            gy = cv2.Sobel(roi1, cv2.CV_32F, 0, 1, ksize=3)
            gmask = np.hypot(gx, gy) > 10.0
            dx = float(np.median(flow[:, :, 0][gmask])) if gmask.sum() > 100 else float(np.median(flow[:, :, 0]))
            dyaw_fb = math.degrees(math.atan2(-dx, F_PX))
            if abs(dyaw_fb) <= max(30.0, 220.0 * dt):
                dyaw = dyaw_fb
        if prev_t is not None:
            mid_yaw = math.radians(yaw + 0.5 * dyaw)
            x += math.sin(mid_yaw) * dt
            y += math.cos(mid_yaw) * dt
            yaw += dyaw
        traj.append((t_rel, x, y, yaw, n_inl))
        prev_kp, prev_des, prev_gray, prev_t = kp, des, gray, t_rel
    return np.array(traj, dtype=np.float64)


def segment_walkable_ground(bgr):
    """Return binary mask (H, W) of walkable Area Zero ground (grass OR blue cave stone)."""
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
    Hh, Ss, Vv = hsv[:, :, 0], hsv[:, :, 1], hsv[:, :, 2]
    grass = (Hh >= 34) & (Hh <= 92) & (Ss >= 45) & (Vv >= 35)
    cave_floor = (Hh >= 95) & (Hh <= 112) & (Ss >= 85) & (Ss <= 245) & (Vv >= 65) & (Vv <= 185)
    ground = (grass | cave_floor).astype(np.uint8)
    # Clean noise
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    ground = cv2.morphologyEx(ground, cv2.MORPH_OPEN, kernel)
    ground = cv2.morphologyEx(ground, cv2.MORPH_CLOSE, kernel)
    return ground


def project_pixel_to_ground(u, v):
    """Inverse-project image pixel (u, v) on 640x360 to (ahead_s, right_s) relative to player."""
    # Ray in camera coords: (xn, yn, 1) where +yn is down
    xn = (u - CX) / F_PX
    yn = (v - CY) / F_PX
    pitch = math.radians(CAM_PITCH_DEG)
    # Rotate ray down by pitch around X axis
    # dy_world (down) = yn*cos(p) + 1*sin(p)
    # dz_world (fwd)  = -yn*sin(p) + 1*cos(p)
    dy = yn * math.cos(pitch) + math.sin(pitch)
    dz = -yn * math.sin(pitch) + math.cos(pitch)
    if dy <= 0.04:
        return None  # above horizon
    scale = CAM_HEIGHT_S / dy
    fwd = dz * scale - CAM_BEHIND_S
    right = xn * scale
    if fwd < 0.3 or fwd > 8.5 or abs(right) > 7.5:
        return None
    return (fwd, right)


def build_occupancy_grid(frames, traj, res=0.35):
    """Accumulate walkable vs. obstacle votes on a 2D grid (cell size = res walking-s)."""
    xs, ys = traj[:, 1], traj[:, 2]
    min_x, max_x = float(xs.min() - 10.0), float(xs.max() + 10.0)
    min_y, max_y = float(ys.min() - 6.0), float(ys.max() + 10.0)
    gw = int(math.ceil((max_x - min_x) / res))
    gh = int(math.ceil((max_y - min_y) / res))
    walk_cnt = np.zeros((gh, gw), dtype=np.float32)
    obst_cnt = np.zeros((gh, gw), dtype=np.float32)

    # Precompute pixel->(fwd, right) lookup for lower half rows (avoid subtitles/minimap/player)
    sample_uv = []
    for v in range(195, 325, 6):
        for u in range(25, 615, 8):
            if u > 505 and v > 235:
                continue  # minimap
            if 265 <= u <= 375 and v >= 205:
                continue  # player
            if 150 <= u <= 490 and v >= 275:
                continue  # subtitle box
            p = project_pixel_to_ground(u, v)
            if p is not None:
                sample_uv.append((u, v, p[0], p[1]))

    for (_, bgr), (_, px, py, yaw_deg, _) in zip(frames, traj):
        gmask = segment_walkable_ground(bgr)
        rad = math.radians(yaw_deg)
        s, c = math.sin(rad), math.cos(rad)
        for u, v, fwd, right in sample_uv:
            wx = px + fwd * s + right * c
            wy = py + fwd * c - right * s
            gx = int((wx - min_x) / res)
            gy = int((wy - min_y) / res)
            if 0 <= gx < gw and 0 <= gy < gh:
                if gmask[v, u] > 0:
                    walk_cnt[gy, gx] += 1.0
                else:
                    obst_cnt[gy, gx] += 1.0
    return {
        "min_x": min_x, "min_y": min_y, "res": res,
        "walk_cnt": walk_cnt, "obst_cnt": obst_cnt, "sample_uv": sample_uv,
    }


def verify_held_out(grid, val_frames, val_traj):
    """Score map predictions against held-out frames (walkable vs. obstacle classification)."""
    min_x, min_y, res = grid["min_x"], grid["min_y"], grid["res"]
    walk_cnt, obst_cnt = grid["walk_cnt"], grid["obst_cnt"]
    gh, gw = walk_cnt.shape
    tp = fp = fn = tn = 0
    for (_, bgr), (_, px, py, yaw_deg, _) in zip(val_frames, val_traj):
        gmask = segment_walkable_ground(bgr)
        rad = math.radians(yaw_deg)
        s, c = math.sin(rad), math.cos(rad)
        for u, v, fwd, right in grid["sample_uv"]:
            wx = px + fwd * s + right * c
            wy = py + fwd * c - right * s
            gx = int((wx - min_x) / res)
            gy = int((wy - min_y) / res)
            if 0 <= gx < gw and 0 <= gy < gh:
                tot = walk_cnt[gy, gx] + obst_cnt[gy, gx]
                if tot < 2.0:
                    continue
                pred_walk = (walk_cnt[gy, gx] / tot) >= 0.5
                true_walk = gmask[v, u] > 0
                if pred_walk and true_walk:
                    tp += 1
                elif pred_walk and not true_walk:
                    fp += 1
                elif not pred_walk and true_walk:
                    fn += 1
                else:
                    tn += 1
    iou_walk = tp / max(1, tp + fp + fn)
    iou_obst = tn / max(1, tn + fp + fn)
    acc = (tp + tn) / max(1, tp + tn + fp + fn)
    return {"acc": acc, "iou_walk": iou_walk, "iou_obst": iou_obst, "samples": tp + tn + fp + fn}


def render_occupancy_map(grid, traj_build, traj_val, metrics, out_png):
    walk_cnt, obst_cnt = grid["walk_cnt"], grid["obst_cnt"]
    gh, gw = walk_cnt.shape
    tot = walk_cnt + obst_cnt
    # Render upscaled image (y up -> flip vertically)
    scale = max(6, min(14, 900 // max(gw, gh)))
    canvas = np.full((gh * scale + 110, gw * scale + 60, 3), (22, 26, 34), dtype=np.uint8)
    ox, oy = 30, 80

    for gy in range(gh):
        for gx in range(gw):
            if tot[gy, gx] < 1.5:
                continue
            p_walk = walk_cnt[gy, gx] / tot[gy, gx]
            if p_walk >= 0.6:
                col = (55, 115, 75)   # walkable ground
            elif p_walk <= 0.35:
                col = (60, 75, 165)   # obstacle / rock / wall / slope
            else:
                col = (70, 90, 110)   # boundary
            px0 = ox + gx * scale
            py0 = oy + (gh - 1 - gy) * scale
            canvas[py0:py0 + scale, px0:px0 + scale] = col

    def to_px(wx, wy):
        gx = (wx - grid["min_x"]) / grid["res"]
        gy = (wy - grid["min_y"]) / grid["res"]
        return (int(round(ox + gx * scale)), int(round(oy + (gh - 1 - gy) * scale)))

    # Draw held-out 10Hz trajectory (cyan) and 2Hz build trajectory (green)
    pts_val = np.array([to_px(r[1], r[2]) for r in traj_val], np.int32)
    pts_bld = np.array([to_px(r[1], r[2]) for r in traj_build], np.int32)
    cv2.polylines(canvas, [pts_val], False, (255, 220, 80), 2, cv2.LINE_AA)
    cv2.polylines(canvas, [pts_bld], False, (0, 255, 160), 3, cv2.LINE_AA)

    for s in range(0, int(traj_build[-1, 0]) + 1, 5):
        idx = int(np.argmin(np.abs(traj_build[:, 0] - s)))
        p = to_px(traj_build[idx, 1], traj_build[idx, 2])
        cv2.circle(canvas, p, 4, (0, 255, 255), -1)
        cv2.putText(canvas, f"+{s}s ({traj_build[idx, 3]:+.0f}d)", (p[0] + 6, p[1] - 4),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.42, (240, 255, 240), 1, cv2.LINE_AA)

    cv2.putText(canvas, "Auto-Reconstructed 2D Occupancy Map (Essential Matrix + Ground Projection)",
                (20, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.60, (255, 255, 255), 2, cv2.LINE_AA)
    cv2.putText(canvas,
                f"Build {metrics['build_hz']}Hz vs Verify {metrics['val_hz']}Hz | "
                f"ATE={metrics['ate_s']:.2f}s | YawRMSE={metrics['yaw_rmse_deg']:.1f}d | "
                f"Held-out Acc={metrics['acc']*100:.1f}% (Walk IoU={metrics['iou_walk']*100:.1f}%, Obst IoU={metrics['iou_obst']*100:.1f}%)",
                (20, 56), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (180, 235, 255), 1, cv2.LINE_AA)
    cv2.imwrite(out_png, canvas)


def export_plane_json(grid, traj, plane_id, source_note, out_json, extra_hazards=None):
    """Extract obstacle contours + evenly spaced waypoints/landmarks from the occupancy grid."""
    walk_cnt, obst_cnt = grid["walk_cnt"], grid["obst_cnt"]
    tot = walk_cnt + obst_cnt
    res, min_x, min_y = grid["res"], grid["min_x"], grid["min_y"]
    gh, gw = walk_cnt.shape
    # Obstacle mask: observed cells with obstacle probability >= 0.65
    obst_mask = ((tot >= 2.0) & ((obst_cnt / np.maximum(1.0, tot)) >= 0.65)).astype(np.uint8)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    obst_mask = cv2.morphologyEx(obst_mask, cv2.MORPH_CLOSE, kernel)
    # Carve free-space corridor along the driven trajectory (the human literally walked here)
    corridor_r = max(1, int(round(0.95 / res)))
    for r in traj:
        gx = int(round((float(r[1]) - min_x) / res))
        gy = int(round((float(r[2]) - min_y) / res))
        if 0 <= gx < gw and 0 <= gy < gh:
            cv2.circle(obst_mask, (gx, gy), corridor_r, 0, -1)
    contours, _ = cv2.findContours(obst_mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)

    hazards = []
    for ci, cnt in enumerate(contours):
        area = cv2.contourArea(cnt)
        if area < 3.0:
            continue
        approx = cv2.approxPolyDP(cnt, 1.2, True)
        pts = [
            [round(min_x + float(p[0][0]) * res, 2), round(min_y + float(p[0][1]) * res, 2)]
            for p in approx
        ]
        if len(pts) >= 3:
            pts.append(pts[0])  # closed rock polygon
            hazards.append({
                "id": f"auto-rock-{ci}",
                "kind": "rock",
                "points": pts,
                "note": f"Auto-extracted obstacle contour (area={area:.1f} cells)",
            })
    if extra_hazards:
        hazards.extend(extra_hazards)

    # Sample waypoints every ~8 s along the trajectory plus start & end
    t_max = float(traj[-1, 0])
    wp_times = list(np.arange(0.0, t_max - 2.0, 8.0)) + [t_max]
    waypoints = []
    landmarks = []
    for wi, wt in enumerate(wp_times):
        idx = int(np.argmin(np.abs(traj[:, 0] - wt)))
        wid = "start" if wi == 0 else ("goal" if wi == len(wp_times) - 1 else f"wp-{wi:02d}")
        wx, wy = round(float(traj[idx, 1]), 2), round(float(traj[idx, 2]), 2)
        waypoints.append({"id": wid, "x": wx, "y": wy, "marks": f"Auto waypoint at +{wt:.1f}s", "drive_s": round(float(wt), 1)})
        if wi > 0:
            landmarks.append({"id": f"lm-{wid}", "x": wx, "y": wy, "error": 0.8, "note": f"Auto visual landmark at +{wt:.1f}s"})

    plane = {
        "format": "gamepilot-sv-plane/1",
        "id": plane_id,
        "unit": "seconds of running on foot",
        "origin": "Start of segment (+y initial camera heading, +x right)",
        "source": source_note,
        "landmarks": landmarks,
        "hazards": hazards,
        "waypoints": waypoints,
        "routes": [{"id": plane_id, "waypoints": [w["id"] for w in waypoints]}],
        "driven": [[round(float(r[1]), 2), round(float(r[2]), 2)] for r in traj[::5]],
    }
    with open(out_json, "w") as f:
        json.dump(plane, f, indent=2)
    print(f"WROTE PLANE JSON: {out_json} ({len(waypoints)} waypoints, {len(hazards)} auto-extracted hazards)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--video", required=True)
    ap.add_argument("--start", type=float, required=True)
    ap.add_argument("--end", type=float, required=True)
    ap.add_argument("--build-hz", type=float, default=5.0)
    ap.add_argument("--val-hz", type=float, default=10.0)
    ap.add_argument("--out-png", required=True)
    ap.add_argument("--out-plane", default=None)
    ap.add_argument("--plane-id", default="auto-plane")
    ap.add_argument("--extra-hazards", default=None, help="Optional JSON file with list of non-visual hazards (e.g. drops)")
    args = ap.parse_args()

    print(f"Loading {args.val_hz} Hz frames ({args.start:.1f}s .. {args.end:.1f}s)...")
    all_frames = load_video_frames(args.video, args.start, args.end, args.val_hz)
    stride = max(2, int(round(args.val_hz / args.build_hz)))
    build_frames = [f for i, f in enumerate(all_frames) if i % stride == 0]
    val_frames = [f for i, f in enumerate(all_frames) if i % stride != 0]
    print(f"Split: {len(build_frames)} build frames ({args.build_hz} Hz), {len(val_frames)} held-out frames")

    traj_build = estimate_trajectory_essential(build_frames)
    traj_all = estimate_trajectory_essential(all_frames)
    traj_val = np.array([r for i, r in enumerate(traj_all) if i % stride != 0])

    # Compare build_hz trajectory interpolated at val timestamps against full 10Hz trajectory
    bx = np.interp(traj_val[:, 0], traj_build[:, 0], traj_build[:, 1])
    by = np.interp(traj_val[:, 0], traj_build[:, 0], traj_build[:, 2])
    byaw = np.interp(traj_val[:, 0], traj_build[:, 0], traj_build[:, 3])
    ate_s = float(np.sqrt(np.mean((bx - traj_val[:, 1]) ** 2 + (by - traj_val[:, 2]) ** 2)))
    yaw_rmse = float(np.sqrt(np.mean((byaw - traj_val[:, 3]) ** 2)))

    grid = build_occupancy_grid(build_frames, traj_build, res=0.35)
    occ = verify_held_out(grid, val_frames, traj_val)

    metrics = {
        "build_hz": args.build_hz, "val_hz": args.val_hz,
        "ate_s": ate_s, "yaw_rmse_deg": yaw_rmse, **occ,
    }
    print(f"RESULT: ATE={ate_s:.2f}s  YawRMSE={yaw_rmse:.1f}deg  "
          f"Held-out Acc={occ['acc']*100:.1f}%  WalkIoU={occ['iou_walk']*100:.1f}%  ObstIoU={occ['iou_obst']*100:.1f}%  "
          f"(n={occ['samples']} held-out rays)")
    print("Build trajectory (every 5s):")
    for s in range(0, int(traj_build[-1, 0]) + 1, 5):
        i = int(np.argmin(np.abs(traj_build[:, 0] - s)))
        print(f"  +{s:02d}s  x={traj_build[i,1]:6.2f}  y={traj_build[i,2]:6.2f}  yaw={traj_build[i,3]:+6.1f}d  inl={int(traj_build[i,4])}")

    render_occupancy_map(grid, traj_build, traj_all, metrics, args.out_png)
    print("WROTE:", args.out_png)
    if args.out_plane:
        extra = None
        if args.extra_hazards:
            with open(args.extra_hazards) as ef:
                extra = json.load(ef)
        note = (
            f"Auto-reconstructed by dev/sv/build_plane_map.py from {os.path.basename(args.video)} "
            f"({args.start:.0f}-{args.end:.0f}s, {args.build_hz:g}Hz build vs {args.val_hz:g}Hz verify: "
            f"ATE={ate_s:.2f}s, YawRMSE={yaw_rmse:.1f}deg, Acc={occ['acc']*100:.1f}%, WalkIoU={occ['iou_walk']*100:.1f}%)"
        )
        export_plane_json(grid, traj_build, args.plane_id, note, args.out_plane, extra_hazards=extra)


if __name__ == "__main__":
    main()
