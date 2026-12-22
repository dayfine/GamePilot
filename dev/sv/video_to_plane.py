#!/usr/bin/env python3
"""Stage 2B: 3-Surface 3D Occupancy & Hazard Map Builder for SV Area Zero.

Given a walkthrough video or frame directory and a Stage 2A visual-odometry
trajectory (either precomputed via --vo-json or estimated on the fly), projects
lower-ground pixels onto the 2D walking-seconds plane (res=0.35s):
  - Classifies walkable terrain across all 3 Area Zero surfaces:
      * grass      (sunlit & shaded Area Zero meadow grass)
      * rock_trail (pale dirt/stone ramps such as 20.06 Arrow 4b)
      * cave_stone (Crystal Cavern slate-blue stone floor)
  - Distinguishes non-walkable obstacles into:
      * rock / wall (steep grey rock, boulders, cliffs, tree trunks)
      * drop        (sheer chasm / sky / far-valley haze below horizon)
  - Evaluates held-out ray prediction accuracy (even-frame build vs odd-frame
    validation).
  - Exports a valid `gamepilot-sv-plane/1` JSON consumable by
    `meadow_sim_report.exe` and an optional debug PNG.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
import time
from typing import Dict, List, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_odometry as vo

# Calibrated SV third-person ground projection at 640x360 (from Overworld_camera.fitted)
CAM_HEIGHT_S = 0.72    # camera height above ground in walking-seconds (~3.2 m)
CAM_PITCH_DEG = 14.0   # downward pitch from horizontal
CAM_BEHIND_S = 1.05    # camera distance behind player feet


def segment_surfaces(bgr: np.ndarray) -> Dict[str, np.ndarray]:
    """Segment 640x360 BGR frame into 3 walkable Area Zero surfaces + obstacle classes.

    Returns uint8 (0/1) masks:
      - grass, rock_trail, cave_stone, walkable
      - drop (chasm / sky / far-valley haze below horizon)
      - rock (steep grey rock / boulders / cliff walls / trunks)
    """
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
    h, s, v = hsv[:, :, 0], hsv[:, :, 1], hsv[:, :, 2]

    # 1. Walkable Area Zero surfaces (aligned with eval_corridor_recordings.py)
    gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
    gx = cv2.Sobel(gray, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(gray, cv2.CV_32F, 0, 1, ksize=3)
    grad_mag = np.hypot(gx, gy)

    sunlit_grass = (h >= 42) & (h <= 74) & (s >= 35) & (s <= 170) & (v >= 85)
    shaded_grass = (h >= 70) & (h <= 95) & (s >= 55) & (s <= 230) & (v >= 38) & (v <= 145)
    grass = sunlit_grass | shaded_grass

    # Pale dirt & rocky ramps (e.g. 20.06 Arrow 4b pale dirt ramp: V~150..185, warm tan/pale).
    # Keeping neutral_trail bright+smooth (V >= 135, grad < 40) while allowing textured warm
    # tan_trail (H 12..38, V >= 120) preserves dirt ramps without absorbing cool grey boulders.
    neutral_trail = (s <= 28) & (v >= 135) & (v <= 218) & (grad_mag < 40.0)
    tan_trail = (h >= 12) & (h <= 38) & (s >= 12) & (s <= 58) & (v >= 120) & (v <= 222)
    rock_trail = (neutral_trail | tan_trail) & (~grass)

    # Crystal Cavern slate-blue stone floor
    cave_stone = (
        (h >= 96) & (h <= 114) & (s >= 65) & (s <= 225) & (v >= 65) & (v <= 185) & (~grass)
    )

    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    walk_raw = (grass | rock_trail | cave_stone).astype(np.uint8)
    walkable = cv2.morphologyEx(walk_raw, cv2.MORPH_OPEN, kernel)
    walkable = cv2.morphologyEx(walkable, cv2.MORPH_CLOSE, kernel)

    # 2. Non-walkable obstacles: distinguish chasm/sky drops from rock/wall obstacles
    # Chasm / sky / far-valley haze below horizon: bright misty cyan-blue or
    # bright white-mist void with low local texture gradient.
    hazy_blue = (h >= 82) & (h <= 135) & (v >= 155) & (s <= 135) & (grad_mag < 38.0)
    bright_void = (s <= 32) & (v >= 222)
    non_walk = walkable == 0
    drop_raw = (non_walk & (hazy_blue | bright_void)).astype(np.uint8)
    drop = cv2.morphologyEx(drop_raw, cv2.MORPH_OPEN, kernel)
    rock = (non_walk & (drop == 0)).astype(np.uint8)

    return {
        "grass": grass.astype(np.uint8),
        "rock_trail": rock_trail.astype(np.uint8),
        "cave_stone": cave_stone.astype(np.uint8),
        "walkable": walkable,
        "drop": drop,
        "rock": rock,
    }


def project_pixel_to_ground(
    u: float,
    v: float,
    f_px: float = vo.F_PX,
    cam_height_s: float = CAM_HEIGHT_S,
    cam_pitch_deg: float = CAM_PITCH_DEG,
    cam_behind_s: float = CAM_BEHIND_S,
) -> Optional[Tuple[float, float]]:
    """Inverse-project pixel (u, v) on 640x360 to (fwd_s, right_s) relative to player."""
    xn = (u - vo.CX) / f_px
    yn = (v - vo.CY) / f_px
    pitch = math.radians(cam_pitch_deg)
    dy = yn * math.cos(pitch) + math.sin(pitch)
    dz = -yn * math.sin(pitch) + math.cos(pitch)
    if dy <= 0.04:
        return None
    scale = cam_height_s / dy
    fwd = dz * scale - cam_behind_s
    right = xn * scale
    if fwd < 0.3 or fwd > 8.5 or abs(right) > 7.5:
        return None
    return fwd, right


def precompute_ground_samples(
    v_step: int = 6,
    u_step: int = 8,
) -> List[Tuple[int, int, float, float]]:
    """Return list of (u, v, fwd_s, right_s) across lower-ground ROI excluding HUD/player."""
    samples: List[Tuple[int, int, float, float]] = []
    for v in range(195, 332, v_step):
        for u in range(25, 615, u_step):
            if u > 500 and v > 230:
                continue  # bottom-right minimap
            if 255 <= u <= 385 and v >= 200:
                continue  # player center column
            if 150 <= u <= 490 and v >= 290:
                continue  # subtitle / dialog bottom strip
            proj = project_pixel_to_ground(float(u), float(v))
            if proj is not None:
                samples.append((u, v, proj[0], proj[1]))
    return samples


def build_occupancy_grid(
    frames: Sequence[Tuple[float, np.ndarray]],
    poses: Sequence[Dict],
    res: float = 0.35,
    pad_s: float = 10.0,
) -> Dict:
    """Project lower-ground surface & obstacle votes onto a 2D walking-seconds grid."""
    if not frames or len(frames) != len(poses):
        raise ValueError("frames and poses must be non-empty and have equal length")

    xs = np.array([p["x"] for p in poses], dtype=np.float64)
    ys = np.array([p["y"] for p in poses], dtype=np.float64)
    min_x, max_x = float(xs.min() - pad_s), float(xs.max() + pad_s)
    min_y, max_y = float(ys.min() - pad_s), float(ys.max() + pad_s)
    gw = max(1, int(math.ceil((max_x - min_x) / res)))
    gh = max(1, int(math.ceil((max_y - min_y) / res)))

    grass_cnt = np.zeros((gh, gw), dtype=np.float32)
    trail_cnt = np.zeros((gh, gw), dtype=np.float32)
    cave_cnt = np.zeros((gh, gw), dtype=np.float32)
    walk_cnt = np.zeros((gh, gw), dtype=np.float32)
    rock_cnt = np.zeros((gh, gw), dtype=np.float32)
    drop_cnt = np.zeros((gh, gw), dtype=np.float32)

    sample_uv = precompute_ground_samples()
    us = np.array([s[0] for s in sample_uv], dtype=np.int32)
    vs = np.array([s[1] for s in sample_uv], dtype=np.int32)
    fwds = np.array([s[2] for s in sample_uv], dtype=np.float64)
    rights = np.array([s[3] for s in sample_uv], dtype=np.float64)

    for (_, bgr), pose in zip(frames, poses):
        gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        if vo.is_fade_or_blank(gray) or vo.is_battle_or_dialog_frame(bgr):
            continue
        segs = segment_surfaces(bgr)
        px = float(pose["x"])
        py = float(pose["y"])
        rad = math.radians(float(pose["yaw_deg"]))
        s_a, c_a = math.sin(rad), math.cos(rad)

        wx = px + fwds * s_a + rights * c_a
        wy = py + fwds * c_a - rights * s_a
        gx = np.floor((wx - min_x) / res).astype(np.int32)
        gy = np.floor((wy - min_y) / res).astype(np.int32)
        inb = (gx >= 0) & (gx < gw) & (gy >= 0) & (gy < gh)
        gx_i = gx[inb]
        gy_i = gy[inb]
        u_i = us[inb]
        v_i = vs[inb]

        w_vals = segs["walkable"][v_i, u_i] > 0
        g_vals = segs["grass"][v_i, u_i] > 0
        t_vals = segs["rock_trail"][v_i, u_i] > 0
        c_vals = segs["cave_stone"][v_i, u_i] > 0
        d_vals = segs["drop"][v_i, u_i] > 0
        r_vals = segs["rock"][v_i, u_i] > 0

        np.add.at(walk_cnt, (gy_i[w_vals], gx_i[w_vals]), 1.0)
        np.add.at(grass_cnt, (gy_i[g_vals], gx_i[g_vals]), 1.0)
        np.add.at(trail_cnt, (gy_i[t_vals], gx_i[t_vals]), 1.0)
        np.add.at(cave_cnt, (gy_i[c_vals], gx_i[c_vals]), 1.0)
        np.add.at(drop_cnt, (gy_i[d_vals], gx_i[d_vals]), 1.0)
        np.add.at(rock_cnt, (gy_i[r_vals], gx_i[r_vals]), 1.0)

    return {
        "min_x": min_x,
        "min_y": min_y,
        "res": res,
        "gw": gw,
        "gh": gh,
        "walk_cnt": walk_cnt,
        "grass_cnt": grass_cnt,
        "trail_cnt": trail_cnt,
        "cave_cnt": cave_cnt,
        "rock_cnt": rock_cnt,
        "drop_cnt": drop_cnt,
        "sample_uv": sample_uv,
    }


def verify_held_out(
    grid: Dict,
    val_frames: Sequence[Tuple[float, np.ndarray]],
    val_poses: Sequence[Dict],
) -> Dict:
    """Evaluate occupancy grid predictions on held-out frames."""
    min_x, min_y, res = grid["min_x"], grid["min_y"], grid["res"]
    walk_cnt = grid["walk_cnt"]
    rock_cnt = grid["rock_cnt"]
    drop_cnt = grid["drop_cnt"]
    obst_cnt = rock_cnt + drop_cnt
    gh, gw = walk_cnt.shape

    sample_uv = grid["sample_uv"]
    us = np.array([s[0] for s in sample_uv], dtype=np.int32)
    vs = np.array([s[1] for s in sample_uv], dtype=np.int32)
    fwds = np.array([s[2] for s in sample_uv], dtype=np.float64)
    rights = np.array([s[3] for s in sample_uv], dtype=np.float64)

    tp = fp = fn = tn = 0
    drop_tp = drop_fp = rock_tp = rock_fp = 0

    for (_, bgr), pose in zip(val_frames, val_poses):
        gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        if vo.is_fade_or_blank(gray) or vo.is_battle_or_dialog_frame(bgr):
            continue
        segs = segment_surfaces(bgr)
        px = float(pose["x"])
        py = float(pose["y"])
        rad = math.radians(float(pose["yaw_deg"]))
        s_a, c_a = math.sin(rad), math.cos(rad)

        wx = px + fwds * s_a + rights * c_a
        wy = py + fwds * c_a - rights * s_a
        gx = np.floor((wx - min_x) / res).astype(np.int32)
        gy = np.floor((wy - min_y) / res).astype(np.int32)
        inb = (gx >= 0) & (gx < gw) & (gy >= 0) & (gy < gh)
        gx_i = gx[inb]
        gy_i = gy[inb]
        u_i = us[inb]
        v_i = vs[inb]

        tot = walk_cnt[gy_i, gx_i] + obst_cnt[gy_i, gx_i]
        seen = tot >= 2.0
        if not np.any(seen):
            continue

        gx_s, gy_s = gx_i[seen], gy_i[seen]
        u_s, v_s = u_i[seen], v_i[seen]
        pred_walk = (walk_cnt[gy_s, gx_s] / tot[seen]) >= 0.5
        true_walk = segs["walkable"][v_s, u_s] > 0

        tp += int(np.sum(pred_walk & true_walk))
        fp += int(np.sum(pred_walk & (~true_walk)))
        fn += int(np.sum((~pred_walk) & true_walk))
        tn += int(np.sum((~pred_walk) & (~true_walk)))

        pred_obst = ~pred_walk
        pred_drop = pred_obst & (drop_cnt[gy_s, gx_s] > rock_cnt[gy_s, gx_s])
        pred_rock = pred_obst & (~pred_drop)
        true_drop = segs["drop"][v_s, u_s] > 0
        true_rock = segs["rock"][v_s, u_s] > 0

        drop_tp += int(np.sum(pred_drop & true_drop))
        drop_fp += int(np.sum(pred_drop & (~true_drop)))
        rock_tp += int(np.sum(pred_rock & true_rock))
        rock_fp += int(np.sum(pred_rock & (~true_rock)))

    samples = tp + tn + fp + fn
    acc = (tp + tn) / max(1, samples)
    iou_walk = tp / max(1, tp + fp + fn)
    iou_obst = tn / max(1, tn + fp + fn)
    drop_prec = drop_tp / max(1, drop_tp + drop_fp)
    rock_prec = rock_tp / max(1, rock_tp + rock_fp)

    # Surface share across observed walkable cells
    tot_all = walk_cnt + obst_cnt
    walk_cells = (tot_all >= 2.0) & ((walk_cnt / np.maximum(tot_all, 1.0)) >= 0.5)
    g_sum = float(grid["grass_cnt"][walk_cells].sum())
    t_sum = float(grid["trail_cnt"][walk_cells].sum())
    c_sum = float(grid["cave_cnt"][walk_cells].sum())
    surf_tot = max(1.0, g_sum + t_sum + c_sum)

    return {
        "held_out_acc": round(acc, 4),
        "held_out_walk_iou": round(iou_walk, 4),
        "held_out_obst_iou": round(iou_obst, 4),
        "held_out_drop_precision": round(drop_prec, 4),
        "held_out_rock_precision": round(rock_prec, 4),
        "held_out_rays": int(samples),
        "walkable_cells": int(walk_cells.sum()),
        "surface_shares": {
            "grass": round(g_sum / surf_tot, 4),
            "rock_trail": round(t_sum / surf_tot, 4),
            "cave_stone": round(c_sum / surf_tot, 4),
        },
    }


def extract_hazards(
    grid: Dict,
    driven_pts: Sequence[Tuple[float, float]],
    clear_radius_s: float = 0.75,
    min_votes: float = 3.0,
    obst_thresh: float = 0.58,
) -> List[Dict]:
    """Extract `rock`, `wall`, and `drop` hazards from the 2D occupancy grid."""
    min_x, min_y, res = grid["min_x"], grid["min_y"], grid["res"]
    walk_cnt = grid["walk_cnt"]
    rock_cnt = grid["rock_cnt"]
    drop_cnt = grid["drop_cnt"]
    obst_cnt = rock_cnt + drop_cnt
    tot = walk_cnt + obst_cnt
    gh, gw = walk_cnt.shape

    obst_frac = obst_cnt / np.maximum(tot, 1.0)
    is_obst = (tot >= min_votes) & (obst_frac >= obst_thresh)

    # Clear a corridor around the driven path so feet/shadow noise never blocks it
    corridor = np.zeros((gh, gw), dtype=np.uint8)
    rad_px = max(1, int(round(clear_radius_s / res)))
    for px, py in driven_pts:
        gx = int(round((px - min_x) / res))
        gy = int(round((py - min_y) / res))
        if 0 <= gx < gw and 0 <= gy < gh:
            cv2.circle(corridor, (gx, gy), rad_px, 1, thickness=-1)

    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    rock_mask = (is_obst & (rock_cnt >= drop_cnt) & (corridor == 0)).astype(np.uint8)
    rock_mask = cv2.morphologyEx(rock_mask, cv2.MORPH_CLOSE, kernel)

    drop_mask = (is_obst & (drop_cnt > rock_cnt) & (corridor == 0)).astype(np.uint8)
    drop_mask = cv2.morphologyEx(drop_mask, cv2.MORPH_CLOSE, kernel)

    hazards: List[Dict] = []

    # 1. Rock & Wall closed polygons
    r_contours, _ = cv2.findContours(rock_mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    r_idx = 0
    for cnt in r_contours:
        area = float(cv2.contourArea(cnt))
        if area < 4.0:
            continue
        perim = float(cv2.arcLength(cnt, True))
        approx = cv2.approxPolyDP(cnt, 1.2, True)
        pts = [
            [round(min_x + float(p[0][0]) * res, 2), round(min_y + float(p[0][1]) * res, 2)]
            for p in approx
        ]
        if len(pts) < 3:
            continue
        pts.append(pts[0])
        is_wall = area >= 40.0 or (perim / max(math.sqrt(area), 1.0)) > 7.5
        kind = "wall" if is_wall else "rock"
        hazards.append(
            {
                "id": f"auto-{kind}-{r_idx:02d}",
                "kind": kind,
                "points": pts,
                "note": f"Auto-extracted {kind} contour (area={area:.1f} cells)",
            }
        )
        r_idx += 1

    # 2. Drop rim polylines (open or closed rim segments; thin 1-cell rims have small contourArea)
    d_contours, _ = cv2.findContours(drop_mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    d_idx = 0
    for cnt in d_contours:
        area = float(cv2.contourArea(cnt))
        perim = float(cv2.arcLength(cnt, True))
        if area < 3.0 and perim < 8.0:
            continue
        approx = cv2.approxPolyDP(cnt, 1.5, True)
        pts = [
            [round(min_x + float(p[0][0]) * res, 2), round(min_y + float(p[0][1]) * res, 2)]
            for p in approx
        ]
        if len(pts) < 2:
            continue
        hazards.append(
            {
                "id": f"auto-drop-{d_idx:02d}",
                "kind": "drop",
                "points": pts,
                "note": f"Auto-extracted chasm/drop rim (area={area:.1f} cells, perim={perim:.1f})",
            }
        )
        d_idx += 1

    return hazards


def build_plane_document(
    traj: Sequence[Dict],
    hazards: Sequence[Dict],
    plane_id: str,
    source_note: str,
    waypoint_interval_s: float = 10.0,
) -> Dict:
    """Build a valid `gamepilot-sv-plane/1` JSON dict."""
    if not traj:
        raise ValueError("Empty trajectory")

    # Downsample driven path to ~0.5s arc steps
    driven: List[List[float]] = [[round(float(traj[0]["x"]), 2), round(float(traj[0]["y"]), 2)]]
    for p in traj[1:]:
        x, y = float(p["x"]), float(p["y"])
        if math.hypot(x - driven[-1][0], y - driven[-1][1]) >= 0.45:
            driven.append([round(x, 2), round(y, 2)])
    end_pt = [round(float(traj[-1]["x"]), 2), round(float(traj[-1]["y"]), 2)]
    if math.hypot(end_pt[0] - driven[-1][0], end_pt[1] - driven[-1][1]) > 0.05:
        driven.append(end_pt)

    t0 = float(traj[0]["t_s"])
    t1 = float(traj[-1]["t_s"])
    times = np.array([float(p["t_s"]) for p in traj], dtype=np.float64)

    wp_times: List[float] = [t0]
    t_cur = t0 + waypoint_interval_s
    while t_cur < t1 - 2.5:
        wp_times.append(t_cur)
        t_cur += waypoint_interval_s
    if t1 > t0 + 0.1:
        wp_times.append(t1)

    waypoints: List[Dict] = []
    landmarks: List[Dict] = []
    for wi, wt in enumerate(wp_times):
        idx = int(np.argmin(np.abs(times - wt)))
        p = traj[idx]
        wid = "start" if wi == 0 else ("goal" if wi == len(wp_times) - 1 else f"wp-{wi:02d}")
        wx, wy = round(float(p["x"]), 2), round(float(p["y"]), 2)
        rel_s = round(float(p["t_s"]) - t0, 1)
        waypoints.append(
            {
                "id": wid,
                "x": wx,
                "y": wy,
                "marks": f"Auto waypoint at +{rel_s:.1f}s (t={p['t_s']:.1f}s)",
                "drive_s": round(float(p["t_s"]), 1),
            }
        )
        if wi > 0:
            landmarks.append(
                {
                    "id": f"lm-{wid}",
                    "x": wx,
                    "y": wy,
                    "error": 0.8,
                    "note": f"Auto visual landmark at +{rel_s:.1f}s",
                }
            )

    return {
        "format": "gamepilot-sv-plane/1",
        "id": plane_id,
        "unit": "seconds of running on foot",
        "origin": "Start of segment (+y initial camera heading, +x right)",
        "source": source_note,
        "landmarks": landmarks,
        "hazards": list(hazards),
        "waypoints": waypoints,
        "routes": [{"id": plane_id, "waypoints": [w["id"] for w in waypoints]}],
        "driven": driven,
    }


def render_occupancy_map(
    grid: Dict,
    traj: Sequence[Dict],
    hazards: Sequence[Dict],
    metrics: Dict,
    out_png: str,
) -> None:
    """Render a color-coded 2D occupancy + hazard debug PNG."""
    min_x, min_y, res = grid["min_x"], grid["min_y"], grid["res"]
    walk_cnt = grid["walk_cnt"]
    grass_cnt = grid["grass_cnt"]
    trail_cnt = grid["trail_cnt"]
    cave_cnt = grid["cave_cnt"]
    rock_cnt = grid["rock_cnt"]
    drop_cnt = grid["drop_cnt"]
    obst_cnt = rock_cnt + drop_cnt
    tot = walk_cnt + obst_cnt
    gh, gw = walk_cnt.shape

    canvas = np.full((gh, gw, 3), 24, dtype=np.uint8)
    seen = tot >= 2.0
    is_walk = seen & ((walk_cnt / np.maximum(tot, 1.0)) >= 0.5)
    is_obst = seen & (~is_walk)

    # Walkable surface colors (BGR)
    dom_grass = is_walk & (grass_cnt >= trail_cnt) & (grass_cnt >= cave_cnt)
    dom_trail = is_walk & (trail_cnt > grass_cnt) & (trail_cnt >= cave_cnt)
    dom_cave = is_walk & (~dom_grass) & (~dom_trail)
    canvas[dom_grass] = (65, 145, 55)     # green grass
    canvas[dom_trail] = (145, 175, 195)   # pale tan dirt ramp
    canvas[dom_cave] = (185, 130, 75)     # slate-blue cave stone

    # Obstacle colors (BGR)
    is_drop = is_obst & (drop_cnt > rock_cnt)
    is_rock = is_obst & (~is_drop)
    canvas[is_rock] = (50, 55, 155)       # dark red-brown rock/wall
    canvas[is_drop] = (225, 185, 60)      # bright cyan chasm/drop

    # Flip Y so +y (forward) points UP in the image, then upscale
    scale = 3
    img = cv2.flip(canvas, 0)
    img = cv2.resize(img, (gw * scale, gh * scale), interpolation=cv2.INTER_NEAREST)

    def to_px(wx: float, wy: float) -> Tuple[int, int]:
        px = int(round(((wx - min_x) / res) * scale))
        py = int(round((gh - 1 - (wy - min_y) / res) * scale))
        return px, py

    # Draw extracted hazards
    for hz in hazards:
        pts = [to_px(p[0], p[1]) for p in hz["points"]]
        if len(pts) >= 2:
            arr = np.array(pts, dtype=np.int32).reshape((-1, 1, 2))
            col = (255, 220, 80) if hz["kind"] == "drop" else (80, 90, 255)
            cv2.polylines(img, [arr], hz["kind"] != "drop", col, 1, cv2.LINE_AA)

    # Draw driven trajectory
    t_pts = [to_px(float(p["x"]), float(p["y"])) for p in traj]
    if len(t_pts) >= 2:
        cv2.polylines(
            img,
            [np.array(t_pts, dtype=np.int32).reshape((-1, 1, 2))],
            False,
            (0, 240, 255),
            2,
            cv2.LINE_AA,
        )
        cv2.circle(img, t_pts[0], 5, (0, 255, 0), -1)
        cv2.circle(img, t_pts[-1], 5, (255, 255, 255), -1)

    banner = (
        f"Acc={metrics['held_out_acc']*100:.1f}% WalkIoU={metrics['held_out_walk_iou']*100:.1f}% "
        f"ObstIoU={metrics['held_out_obst_iou']*100:.1f}% | "
        f"g={metrics['surface_shares']['grass']*100:.0f}% "
        f"r={metrics['surface_shares']['rock_trail']*100:.0f}% "
        f"c={metrics['surface_shares']['cave_stone']*100:.0f}%"
    )
    cv2.rectangle(img, (0, 0), (img.shape[1], 28), (15, 15, 15), -1)
    cv2.putText(img, banner, (8, 20), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (240, 240, 240), 1, cv2.LINE_AA)
    cv2.imwrite(out_png, img)


def align_poses_to_frames(
    frames: Sequence[Tuple[float, np.ndarray]],
    traj: Sequence[Dict],
) -> List[Dict]:
    """Interpolate/nearest-align trajectory poses to a list of (t_s, frame) pairs."""
    if not traj:
        raise ValueError("Trajectory is empty")
    t_arr = np.array([float(p["t_s"]) for p in traj], dtype=np.float64)
    x_arr = np.array([float(p["x"]) for p in traj], dtype=np.float64)
    y_arr = np.array([float(p["y"]) for p in traj], dtype=np.float64)
    yaw_arr = np.array([float(p["yaw_deg"]) for p in traj], dtype=np.float64)

    aligned: List[Dict] = []
    for t_s, _ in frames:
        aligned.append(
            {
                "t_s": float(t_s),
                "x": float(np.interp(t_s, t_arr, x_arr)),
                "y": float(np.interp(t_s, t_arr, y_arr)),
                "yaw_deg": float(np.interp(t_s, t_arr, yaw_arr)),
            }
        )
    return aligned


def build_arg_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Stage 2B: 3-surface 3D occupancy & hazard map builder for SV Area Zero."
    )
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--frames-dir", help="Directory of ordered frame images (.jpg/.png)")
    src.add_argument("--video", help="Path to walkthrough video file")
    p.add_argument("--fps", type=float, default=None, help="Frame rate for video or sequential frame dir")
    p.add_argument("--sample-hz", type=float, default=4.0, help="Max sampling Hz for frame dir (default: 4.0)")
    p.add_argument("--t-start", type=float, default=None, help="Start time in seconds")
    p.add_argument("--t-end", type=float, default=None, help="End time in seconds")
    p.add_argument("--vo-json", default=None, help="Optional precomputed Stage 2A video_odometry.py JSON")
    p.add_argument(
        "--method",
        choices=("kabsch", "essential"),
        default="essential",
        help="VO rotation method if --vo-json is not provided (default: essential)",
    )
    p.add_argument("--res", type=float, default=0.35, help="Occupancy grid cell size in walking-seconds")
    p.add_argument("--plane-id", default="auto-plane", help="Plane ID for exported JSON")
    p.add_argument("--out-plane", required=True, help="Output gamepilot-sv-plane/1 JSON path")
    p.add_argument("--out-png", default=None, help="Optional debug occupancy map PNG path")
    p.add_argument("--out-metrics", default=None, help="Optional JSON metrics report path")
    return p


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = build_arg_parser().parse_args(argv)
    t0_wall = time.perf_counter()

    if args.frames_dir:
        entries = vo.parse_frame_entries(
            args.frames_dir,
            fps=args.fps,
            t_start=args.t_start,
            t_end=args.t_end,
            sample_hz=args.sample_hz,
        )
        frames = list(vo.iter_frames_from_dir(entries))
        src_desc = f"frames-dir:{os.path.basename(os.path.abspath(args.frames_dir))}"
    else:
        eff_fps = args.fps if args.fps is not None else 4.0
        frames = list(
            vo.iter_frames_from_video(
                args.video, fps=eff_fps, t_start=args.t_start, t_end=args.t_end
            )
        )
        src_desc = f"video:{os.path.basename(args.video)}"

    if len(frames) < 4:
        raise RuntimeError(f"Too few frames loaded ({len(frames)})")

    if args.vo_json:
        with open(args.vo_json, "r", encoding="utf-8") as fh:
            vo_data = json.load(fh)
        traj = vo_data["trajectory"]
    else:
        traj = vo.estimate_trajectory(frames, method=args.method, use_foe=True)

    poses = align_poses_to_frames(frames, traj)

    # Even/odd split for held-out accuracy metrics
    build_frames = frames[0::2]
    build_poses = poses[0::2]
    val_frames = frames[1::2]
    val_poses = poses[1::2]

    eval_grid = build_occupancy_grid(build_frames, build_poses, res=args.res)
    metrics = verify_held_out(eval_grid, val_frames, val_poses)

    # Build full grid across all frames for highest-coverage hazard extraction
    full_grid = build_occupancy_grid(frames, poses, res=args.res)
    driven_pts = [(float(p["x"]), float(p["y"])) for p in traj]
    hazards = extract_hazards(full_grid, driven_pts)

    n_rock = sum(1 for h in hazards if h["kind"] == "rock")
    n_wall = sum(1 for h in hazards if h["kind"] == "wall")
    n_drop = sum(1 for h in hazards if h["kind"] == "drop")

    source_note = (
        f"Auto-reconstructed by dev/sv/video_to_plane.py from {src_desc} "
        f"(res={args.res}s, held-out acc={metrics['held_out_acc']*100:.1f}%, "
        f"walk_iou={metrics['held_out_walk_iou']*100:.1f}%)"
    )
    plane_doc = build_plane_document(traj, hazards, plane_id=args.plane_id, source_note=source_note)

    with open(args.out_plane, "w", encoding="utf-8") as fh:
        json.dump(plane_doc, fh, indent=2)

    if args.out_png:
        render_occupancy_map(full_grid, traj, hazards, metrics, args.out_png)

    elapsed = time.perf_counter() - t0_wall
    metrics["hazards"] = {"total": len(hazards), "rock": n_rock, "wall": n_wall, "drop": n_drop}
    metrics["waypoints"] = len(plane_doc["waypoints"])
    metrics["driven_points"] = len(plane_doc["driven"])
    metrics["frames_used"] = len(frames)
    metrics["runtime_s"] = round(elapsed, 2)

    if args.out_metrics:
        with open(args.out_metrics, "w", encoding="utf-8") as fh:
            json.dump(metrics, fh, indent=2)

    print(
        f"plane={args.out_plane} frames={len(frames)} grid={full_grid['gw']}x{full_grid['gh']} "
        f"waypoints={len(plane_doc['waypoints'])} hazards={len(hazards)} "
        f"(rock={n_rock}, wall={n_wall}, drop={n_drop}) runtime={elapsed:.2f}s"
    )
    print(f"metrics={json.dumps(metrics)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
