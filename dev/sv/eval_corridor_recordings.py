#!/usr/bin/env python3
"""Offline perception benchmark for SV Area Zero corridor navigation.

Evaluates deterministic probes (matching existing C++ daemon primitives:
color_count/find HSV masks, motion_flow phase correlation on far-band + ground)
across real recorded console frame sequences:
  1. Surface & 3-sector corridor ground coverage (grass, rock_trail, cave_stone)
  2. Lower-frame motion_flow stall detection (forward flow magnitude)
  3. Far-band Yaw_compass stability (phase correlation above horizon)
  4. Milestone cues (grass->rock transition, cave mouth / cave_stone, Station_huts)

Usage:
  python3 dev/sv/eval_corridor_recordings.py --dir FRAMES_DIR [--stride 5] [--label NAME]
  python3 dev/sv/eval_corridor_recordings.py --benchmark-default
"""
from __future__ import annotations

import argparse
import glob
import math
import os
from pathlib import Path
import cv2
import numpy as np


# Standard 640x360 working resolution (matches daemon scaled probes)
W, H = 640, 360

# Three lower-half sectors (Left, Centre, Right) in walking-pitch view (y=55%..90%)
SECTORS = {
    "L": (int(0.08 * W), int(0.55 * H), int(0.36 * W), int(0.90 * H)),
    "C": (int(0.36 * W), int(0.55 * H), int(0.64 * W), int(0.90 * H)),
    "R": (int(0.64 * W), int(0.55 * H), int(0.92 * W), int(0.90 * H)),
}

# Far band above horizon for Yaw_compass (y=4%..24%, x=10%..90%)
FAR_BAND = (int(0.10 * W), int(0.04 * H), int(0.90 * W), int(0.24 * H))

# Lower ground band for forward stall motion_flow (y=58%..88%, x=20%..80%, excluding player center)
FLOW_LEFT = (int(0.12 * W), int(0.58 * H), int(0.38 * W), int(0.88 * H))
FLOW_RIGHT = (int(0.62 * W), int(0.58 * H), int(0.88 * W), int(0.88 * H))

# Upper-middle band for Station white roof / blue stripe beacons (y=18%..55%)
HORIZON_BAND = (int(0.15 * W), int(0.18 * H), int(0.85 * W), int(0.55 * H))


def surface_masks(hsv: np.ndarray) -> dict[str, np.ndarray]:
    """Calibrated HSV surface masks compatible with core.color_count@1 / core.find@1."""
    h, s, v = hsv[:, :, 0], hsv[:, :, 1], hsv[:, :, 2]
    # Sunlit grass (H 48..72) + shaded teal-green grass (H 73..95, S >= 70, V 45..135)
    sunlit_grass = (h >= 48) & (h <= 72) & (s >= 35) & (s <= 145) & (v >= 100)
    shaded_grass = (h >= 73) & (h <= 95) & (s >= 70) & (s <= 225) & (v >= 45) & (v <= 135)
    grass = sunlit_grass | shaded_grass
    # Grey-brown rocky ramps & canyon hairpin (neutral low saturation, mid-high value)
    rock_trail = (s <= 32) & (v >= 95) & (v <= 215)
    # Area Zero Crystal Cavern slate-blue stone floor (narrow cyan-blue band)
    cave_stone = (h >= 98) & (h <= 114) & (s >= 65) & (s <= 215) & (v >= 75) & (v <= 175)
    # Station cyan-blue stripe / glowing crystal accent
    station_blue = (h >= 94) & (h <= 116) & (s >= 110) & (v >= 145)
    return {
        "grass": grass,
        "rock_trail": rock_trail,
        "cave_stone": cave_stone,
        "station_blue": station_blue,
    }


def frac(mask: np.ndarray, box: tuple[int, int, int, int]) -> float:
    x0, y0, x1, y1 = box
    sub = mask[y0:y1, x0:x1]
    return float(sub.mean()) if sub.size else 0.0


def phase_shift(prev_gray: np.ndarray, curr_gray: np.ndarray, box: tuple[int, int, int, int]) -> tuple[float, float, float]:
    x0, y0, x1, y1 = box
    a = prev_gray[y0:y1, x0:x1].astype(np.float32)
    b = curr_gray[y0:y1, x0:x1].astype(np.float32)
    (dx, dy), resp = cv2.phaseCorrelate(a, b)
    return float(dx), float(dy), float(resp)


def eval_sequence(frame_paths: list[Path], stride: int, label: str) -> dict:
    paths = frame_paths[::max(1, stride)]
    prev_gray = None
    grass_c, rock_c, cave_c, st_blue = [], [], [], []
    far_resps, ground_flows = [], []
    stall_runs = 0
    cur_stall = 0
    max_stall = 0
    drop_edges = 0
    rock_transitions = 0
    prev_surface = None

    for p in paths:
        bgr = cv2.imread(str(p))
        if bgr is None:
            continue
        bgr = cv2.resize(bgr, (W, H), interpolation=cv2.INTER_AREA)
        hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
        gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
        masks = surface_masks(hsv)

        g_l, g_c, g_r = (frac(masks["grass"], SECTORS[k]) for k in ("L", "C", "R"))
        r_c = frac(masks["rock_trail"], SECTORS["C"])
        c_c = frac(masks["cave_stone"], SECTORS["C"])
        sb = frac(masks["station_blue"], HORIZON_BAND)

        grass_c.append(g_c)
        rock_c.append(r_c)
        cave_c.append(c_c)
        st_blue.append(sb)

        # Edge contrast: one side open grass (>=0.35), other side drop/wall (<0.10)
        if (g_l >= 0.35 and g_r < 0.10) or (g_r >= 0.35 and g_l < 0.10):
            drop_edges += 1

        dom = max(("grass", g_c), ("rock", r_c), ("cave", c_c), key=lambda kv: kv[1])[0]
        if prev_surface == "grass" and dom == "rock" and r_c >= 0.25:
            rock_transitions += 1
        prev_surface = dom

        if prev_gray is not None:
            _, _, fresp = phase_shift(prev_gray, gray, FAR_BAND)
            far_resps.append(fresp)
            dx_l, dy_l, rl = phase_shift(prev_gray, gray, FLOW_LEFT)
            dx_r, dy_r, rr = phase_shift(prev_gray, gray, FLOW_RIGHT)
            mag = 0.5 * (math.hypot(dx_l, dy_l) + math.hypot(dx_r, dy_r))
            ground_flows.append(mag)
            # Low flow with confident correlation = visual stall
            if mag < 1.2 and (rl > 0.35 or rr > 0.35):
                cur_stall += 1
                max_stall = max(max_stall, cur_stall)
            else:
                if cur_stall >= 3:
                    stall_runs += 1
                cur_stall = 0
        prev_gray = gray

    if cur_stall >= 3:
        stall_runs += 1

    n = max(1, len(grass_c))
    res = {
        "label": label,
        "frames": len(grass_c),
        "grass_c_med": float(np.median(grass_c)) if grass_c else 0.0,
        "rock_c_p90": float(np.percentile(rock_c, 90)) if rock_c else 0.0,
        "cave_c_med": float(np.median(cave_c)) if cave_c else 0.0,
        "station_blue_max": float(max(st_blue)) if st_blue else 0.0,
        "far_resp_ge_05_pct": 100.0 * sum(1 for r in far_resps if r >= 0.5) / max(1, len(far_resps)),
        "ground_flow_med_px": float(np.median(ground_flows)) if ground_flows else 0.0,
        "stall_runs_ge3": stall_runs,
        "max_stall_frames": max_stall,
        "edge_asymmetry_pct": 100.0 * drop_edges / n,
        "grass_to_rock_hits": rock_transitions,
    }
    print(
        f"{label:42s} n={res['frames']:4d} | grass={res['grass_c_med']:.2f} "
        f"rock90={res['rock_c_p90']:.2f} cave={res['cave_c_med']:.2f} stB={res['station_blue_max']:.3f} | "
        f"far>=0.5:{res['far_resp_ge_05_pct']:4.0f}% flow={res['ground_flow_med_px']:4.1f}px "
        f"stalls={res['stall_runs_ge3']}(max={res['max_stall_frames']}) edge={res['edge_asymmetry_pct']:3.0f}% g->r={res['grass_to_rock_hits']}"
    )
    return res


def sorted_frames(folder: Path) -> list[Path]:
    jpgs = list(folder.glob("*.jpg"))
    def key(p: Path):
        stem = p.stem
        return (0, int(stem)) if stem.isdigit() else (1, stem)
    return sorted(jpgs, key=key)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", type=Path)
    ap.add_argument("--stride", type=int, default=5)
    ap.add_argument("--label", default="")
    ap.add_argument("--benchmark-default", action="store_true")
    args = ap.parse_args()

    if args.dir:
        eval_sequence(sorted_frames(args.dir), args.stride, args.label or args.dir.name)
        return 0

    if args.benchmark_default:
        home = Path.home()
        pb = home / ".local/share/gamepilot/padbridge/2026-12-15-area-zero-station-2-drive-frames"
        if pb.is_dir():
            eval_sequence(sorted_frames(pb), stride=4, label="padbridge_20.06_human_drive")
        kept = home / ".local/share/gamepilot/kept/area-zero"
        if kept.is_dir():
            for d in sorted(kept.iterdir()):
                fdir = d / "frames"
                if fdir.is_dir() and len(list(fdir.glob("*.jpg"))) > 10:
                    eval_sequence(sorted_frames(fdir), stride=1, label=d.name[-42:])
        wf = Path(os.environ.get("GAMEPILOT_AREA_ZERO_FRAMES", "docs/roadmap/sv-area-zero/frames"))
        if wf.is_dir():
            for sec in ("s1_", "s2_", "s3_", "s4_", "s5_", "s6_"):
                fs = sorted(wf.glob(f"{sec}*.jpg"))
                if fs:
                    eval_sequence(fs, stride=1, label=f"walkthrough_{sec[:-1]}_waypoints")
        return 0

    ap.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
