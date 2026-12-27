#!/usr/bin/env python3
"""Zero-image-token numeric triage and 1-sheet (2x2) stitcher for SV Area Zero runs.

Parses frames/index.jsonl, wire.jsonl (or wire.jsonl.gz), story.log, summary.txt,
and run.json to emit a compact (<= 45 lines) deterministic diagnostic summary and
an optional 1280x720 2x2 annotated JPEG contact sheet.

Usage:
  python3 dev/sv/az_run_triage.py <run_dir> [--contact-sheet OUT.jpg]
                                  [--mode triage|landmarks] [--json]
"""
from __future__ import annotations

import argparse
import base64
import gzip
import json
import math
import re
import statistics
import sys
import zlib
from pathlib import Path
from typing import Any

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import contact_sheet  # noqa: E402
from contact_sheet import TILE_H, TILE_W  # noqa: E402

# --- Constants matching the SV OCaml readers and Camera_focal ---
FRAME_W = 1920.0
FRAME_H = 1080.0
FOCAL_WIDTHS = 1260.0 / 1920.0  # Camera_focal.widths
FAR_BAND_FOCAL_1920 = 1400.0
FAR_BAND_STALL_MAD = 1.5

# Overworld_pokemon / Cave_pokemon / Alert_mark constants (matching PR #1946)
PLAYER_BOX = (860.0, 580.0, 1060.0, 1000.0)  # (x1, y1, x2, y2) body/feet box
PLAYER_HEAD_BOX = (820.0, 540.0, 1100.0, 625.0)  # centred player hair/hat box
MINIMAP_BOX = (1560.0, 720.0, 1920.0, 1080.0)
PACK_BOX = (840.0, 580.0, 1080.0, 1080.0)

OP_MIN_GRASS = 0.3
OP_MAX_ASPECT = 5.0
OP_BOTTOM_ROWS = 930.0
CAVE_MIN_AREA = 300.0

ALERT_MIN_W = 7.0
ALERT_MIN_H = 27.0
ALERT_MIN_ASPECT = 2.2
ALERT_MAX_ASPECT = 6.5
ALERT_MIN_SOLID = 0.63
ALERT_MIN_RING = 0.5

SELF_DETECT_MIN_HITS = 15
SELF_DETECT_MAX_STD_X = 40.0

# Regexes for story.log
RE_EVENT_START = re.compile(r"^\[Run\]\s+\S+\s+#(\d+)\s+(\S+?):\s+start\b")
RE_EVENT_DONE = re.compile(r"^\[Run\]\s+\S+\s+#(\d+)\s+(\S+?):\s+done\b")
RE_EVENT_FAIL = re.compile(
    r"^\[Run\]\s+\S+\s+#(\d+)\s+(\S+?):\s+failed:\s*([^:\s]+)(?::\s*(.*))?$"
)


def read_json(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8", errors="replace"))
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def read_lines(path: Path) -> list[str]:
    if not path.is_file():
        return []
    try:
        return path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return []


def parse_frames_index(run_dir: Path) -> list[dict[str, Any]]:
    idx_path = run_dir / "frames" / "index.jsonl"
    if not idx_path.is_file():
        return []
    out: list[dict[str, Any]] = []
    for line in read_lines(idx_path):
        line = line.strip()
        if not line:
            continue
        try:
            item = json.loads(line)
            if isinstance(item, dict):
                out.append(item)
        except json.JSONDecodeError:
            continue
    return out


# --- Exact OCaml blob filter replicas ---
def _in_box(cx: float, cy: float, box: tuple[float, float, float, float]) -> bool:
    return box[0] <= cx <= box[2] and box[1] <= cy <= box[3]


def blob_on_player(b: dict[str, Any], *, include_head: bool = True) -> bool:
    cx = float(b["x"]) + 0.5 * float(b["w"])
    cy = float(b["y"]) + 0.5 * float(b["h"])
    return _in_box(cx, cy, PLAYER_BOX) or (include_head and _in_box(cx, cy, PLAYER_HEAD_BOX))


def blob_on_pack(b: dict[str, Any]) -> bool:
    cx = float(b["x"]) + 0.5 * float(b["w"])
    cy = float(b["y"]) + 0.5 * float(b["h"])
    return PACK_BOX[0] <= cx <= PACK_BOX[2] and cy >= PACK_BOX[1]


def blob_on_ground(b: dict[str, Any]) -> bool:
    x, y, w, h = float(b["x"]), float(b["y"]), float(b["w"]), float(b["h"])
    if y >= OP_BOTTOM_ROWS:
        return False
    if x >= MINIMAP_BOX[0] and y >= MINIMAP_BOX[1]:
        return False
    if 800.0 <= y <= 860.0 and w <= 16.0 and h <= 16.0:
        return False
    if 470.0 <= x <= 500.0 and 770.0 <= y <= 790.0 and w <= 50.0 and h <= 50.0:
        return False
    return True


def is_overworld_pokemon(b: dict[str, Any], *, mask_player: bool) -> bool:
    w, h = float(b.get("w", 0.0)), float(b.get("h", 0.0))
    ground = b.get("ground")
    if h <= 0.0 or w / h >= OP_MAX_ASPECT:
        return False
    if ground is None or float(ground) < OP_MIN_GRASS:
        return False
    if not blob_on_ground(b):
        return False
    if mask_player and blob_on_player(b, include_head=True):
        return False
    return True


def is_cave_pokemon(b: dict[str, Any], *, mask_player: bool) -> bool:
    w, h = float(b.get("w", 0.0)), float(b.get("h", 0.0))
    fill = float(b.get("fill", 0.0))
    ground = b.get("ground")
    if h <= 0.0 or w / h >= OP_MAX_ASPECT:
        return False
    if fill * w * h < CAVE_MIN_AREA:
        return False
    if ground is None or float(ground) < OP_MIN_GRASS:
        return False
    if not blob_on_ground(b):
        return False
    if mask_player and blob_on_player(b, include_head=False):
        return False
    return True


def is_alert_mark(b: dict[str, Any], *, mask_pack: bool) -> bool:
    x, w, h = float(b.get("x", 0.0)), float(b.get("w", 0.0)), float(b.get("h", 0.0))
    fill = float(b.get("fill", 0.0))
    ground = b.get("ground")
    if x <= 0.0 or x + w >= FRAME_W:
        return False
    if w < ALERT_MIN_W or h < ALERT_MIN_H:
        return False
    aspect = h / w
    if aspect < ALERT_MIN_ASPECT or aspect > ALERT_MAX_ASPECT:
        return False
    if fill < ALERT_MIN_SOLID:
        return False
    if ground is None or float(ground) < ALERT_MIN_RING:
        return False
    if mask_pack and blob_on_pack(b):
        return False
    return True


def parse_events(
    story_lines: list[str], frames: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    # Build frame time windows per step id
    step_times: dict[str, list[float]] = {}
    for f in frames:
        step = str(f.get("step") or "").strip()
        t_ms = f.get("t_ms")
        if step and isinstance(t_ms, (int, float)):
            step_times.setdefault(step, []).append(float(t_ms))

    events: list[dict[str, Any]] = []
    cur: dict[str, Any] | None = None

    for raw in story_lines:
        line = raw.strip()
        m_start = RE_EVENT_START.match(line)
        if m_start:
            idx, eid = int(m_start.group(1)), m_start.group(2)
            cur = {
                "index": idx,
                "id": eid,
                "wild_battles": 0,
                "unheld_dialogs": 0,
                "stall_escapes": 0,
                "end_status": "aborted",
                "fail_detail": "",
                "duration_s": None,
            }
            events.append(cur)
            continue

        m_done = RE_EVENT_DONE.match(line)
        if m_done:
            eid = m_done.group(2)
            target = cur if (cur and cur["id"] == eid) else None
            if target is not None and target["end_status"] == "aborted":
                target["end_status"] = "done"
            continue

        m_fail = RE_EVENT_FAIL.match(line)
        if m_fail:
            eid, code = m_fail.group(2), m_fail.group(3)
            detail = (m_fail.group(4) or "").strip()
            target = cur if (cur and cur["id"] == eid) else None
            if target is not None:
                target["end_status"] = code
                target["fail_detail"] = detail
            continue

        if cur is None:
            continue

        low = line.lower()
        if "wild battle interrupted the walk" in low:
            cur["wild_battles"] += 1
        elif "a dialog read did not hold" in low:
            cur["unheld_dialogs"] += 1
        elif "sv corridor: stalled" in low:
            cur["stall_escapes"] += 1
        elif "keyframe reached" in low or "keyframe_reached" in low:
            cur["end_status"] = "keyframe_reached"
        elif "dialog box appeared" in low or "ended on dialog" in low:
            if cur["end_status"] == "aborted":
                cur["end_status"] = "dialog"

    # Compute durations from frame timestamps
    for i, ev in enumerate(events):
        ts = step_times.get(ev["id"])
        if ts:
            t0 = ts[0]
            # Prefer start of next event if available
            t1 = ts[-1]
            if i + 1 < len(events):
                nxt = step_times.get(events[i + 1]["id"])
                if nxt and nxt[0] >= t0:
                    t1 = nxt[0]
            ev["duration_s"] = round(max(0.0, (t1 - t0) / 1000.0), 1)
    return events


def estimate_far_band_dx(prev: np.ndarray, curr: np.ndarray) -> tuple[float, float]:
    """Return (dx_px, ncc_score) of curr relative to prev using 2D NCC template match."""
    h, w = prev.shape
    if float(np.std(prev)) < 4.0 or float(np.std(curr)) < 4.0:
        return 0.0, -1.0
    # Crop central template from prev (middle 50% width, middle 70% height)
    x0 = w // 4
    x1 = w - x0
    y0 = max(1, h // 6)
    y1 = min(h - 1, h - y0)
    tpl = prev[y0:y1, x0:x1].astype(np.float32)
    src = curr.astype(np.float32)
    res = cv2.matchTemplate(src, tpl, cv2.TM_CCOEFF_NORMED)
    _, max_val, _, max_loc = cv2.minMaxLoc(res)
    peak_x = float(max_loc[0])
    # Sub-pixel parabolic refinement along x
    ix, iy = max_loc
    if 0 < ix < res.shape[1] - 1:
        left = float(res[iy, ix - 1])
        mid = float(res[iy, ix])
        right = float(res[iy, ix + 1])
        denom = left - 2.0 * mid + right
        if denom < -1e-6:
            peak_x += 0.5 * (left - right) / denom
    dx = peak_x - float(x0)
    return dx, float(max_val)


def analyze_wire_full(run_dir: Path) -> dict[str, Any]:
    wire_path = run_dir / "wire.jsonl"
    if not wire_path.is_file():
        gz = run_dir / "wire.jsonl.gz"
        if gz.is_file():
            wire_path = gz

    keyframe_peaks: dict[int, dict[str, Any]] = {}
    template_peaks: dict[str, dict[str, Any]] = {}

    blob_stats: dict[str, dict[str, Any]] = {
        "sv.overworld_pokemon": {"raw_xs": [], "raw_ys": [], "player_xs": [], "masked_hits": 0, "on_player_hits": 0},
        "sv.cave_pokemon": {"raw_xs": [], "raw_ys": [], "player_xs": [], "masked_hits": 0, "on_player_hits": 0},
        "sv.alert_mark": {"raw_xs": [], "raw_ys": [], "player_xs": [], "masked_hits": 0, "on_player_hits": 0},
    }

    far_prev: np.ndarray | None = None
    far_prev_t: float | None = None
    cum_yaw_deg = 0.0
    max_abs_yaw_deg = 0.0
    max_yaw_t_ms: float | None = None
    total_abs_yaw_deg = 0.0
    far_samples = 0

    stall_spans: list[tuple[float, float]] = []
    cur_stall_start: float | None = None
    cur_stall_end: float | None = None
    first_t_ms: float | None = None
    last_t_ms: float | None = None

    if not wire_path.is_file():
        return {
            "source": None,
            "keyframe_peaks": {},
            "template_peaks": {},
            "blobs": {},
            "far_band": {},
            "duration_s": None,
        }

    opener = gzip.open if wire_path.name.endswith(".gz") else open
    try:
        with opener(wire_path, "rt", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                line = line.strip()
                if not line:
                    continue
                try:
                    rec = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if not isinstance(rec, dict):
                    continue
                msg = rec.get("msg")
                if not isinstance(msg, dict) or msg.get("method") != "frame":
                    continue
                params = msg.get("params")
                if not isinstance(params, dict):
                    continue
                t_ms = params.get("t_ms")
                if not isinstance(t_ms, (int, float)):
                    t_ms = rec.get("t_ms")
                t_f = float(t_ms) if isinstance(t_ms, (int, float)) else None
                if t_f is not None:
                    if first_t_ms is None:
                        first_t_ms = t_f
                    last_t_ms = t_f

                probes = params.get("probes")
                if not isinstance(probes, dict):
                    continue

                for pid, pv in probes.items():
                    if not isinstance(pv, dict):
                        continue
                    kind = pv.get("kind")

                    if kind == "core.keyframe_match@1":
                        hits = pv.get("hits")
                        if isinstance(hits, list):
                            for idx, h in enumerate(hits):
                                if not isinstance(h, dict):
                                    continue
                                inl = int(h.get("inliers", 0))
                                dx = float(h.get("dx", 0.0))
                                scale = float(h.get("scale", 0.0))
                                yaw = math.degrees(math.atan(dx / FOCAL_WIDTHS))
                                prev_best = keyframe_peaks.get(idx)
                                if prev_best is None or inl > prev_best["inliers"]:
                                    keyframe_peaks[idx] = {
                                        "inliers": inl,
                                        "yaw_deg": round(yaw, 1),
                                        "scale": round(scale, 2),
                                        "t_ms": round(t_f, 1) if t_f is not None else None,
                                    }

                    elif kind in ("core.template_match@1", "core.template_ncc@1"):
                        if pid.startswith("sv.home_art_") or pid in ("sv.map_exit", "sv.map_rotate"):
                            continue
                        score = pv.get("score")
                        x_norm = pv.get("x")
                        if isinstance(score, (int, float)) and isinstance(x_norm, (int, float)):
                            prev_best = template_peaks.get(pid)
                            if prev_best is None or float(score) > prev_best["score"]:
                                template_peaks[pid] = {
                                    "kind": kind,
                                    "score": round(float(score), 3),
                                    "x_px": round(float(x_norm) * FRAME_W, 1),
                                    "t_ms": round(t_f, 1) if t_f is not None else None,
                                }

                    elif pid == "sv.overworld_pokemon" and kind == "core.find@1":
                        st = blob_stats[pid]
                        for b in pv.get("blobs") or []:
                            if is_overworld_pokemon(b, mask_player=False):
                                cx = float(b["x"]) + 0.5 * float(b["w"])
                                cy = float(b["y"]) + 0.5 * float(b["h"])
                                st["raw_xs"].append(cx)
                                st["raw_ys"].append(cy)
                                if blob_on_player(b):
                                    st["on_player_hits"] += 1
                                    st["player_xs"].append(cx)
                                else:
                                    st["masked_hits"] += 1

                    elif pid == "sv.cave_pokemon" and kind == "core.find@1":
                        st = blob_stats[pid]
                        for b in pv.get("blobs") or []:
                            if is_cave_pokemon(b, mask_player=False):
                                cx = float(b["x"]) + 0.5 * float(b["w"])
                                cy = float(b["y"]) + 0.5 * float(b["h"])
                                st["raw_xs"].append(cx)
                                st["raw_ys"].append(cy)
                                if blob_on_player(b):
                                    st["on_player_hits"] += 1
                                    st["player_xs"].append(cx)
                                else:
                                    st["masked_hits"] += 1

                    elif pid == "sv.alert_mark" and kind == "core.find@1":
                        st = blob_stats[pid]
                        for b in pv.get("blobs") or []:
                            if is_alert_mark(b, mask_pack=False):
                                cx = float(b["x"]) + 0.5 * float(b["w"])
                                cy = float(b["y"]) + 0.5 * float(b["h"])
                                st["raw_xs"].append(cx)
                                st["raw_ys"].append(cy)
                                if blob_on_pack(b):
                                    st["on_player_hits"] += 1
                                    st["player_xs"].append(cx)
                                else:
                                    st["masked_hits"] += 1

                    elif pid == "sv.far_band" and kind == "core.gray_pixels@1":
                        if t_f is not None and far_prev_t is not None and (t_f - far_prev_t) < 250.0:
                            continue
                        b64 = pv.get("pixels")
                        w = int(pv.get("width", 160))
                        h = int(pv.get("height", 40))
                        if not isinstance(b64, str) or w <= 0 or h <= 0:
                            continue
                        try:
                            raw_bytes = base64.b64decode(b64)
                        except ValueError:
                            continue
                        if len(raw_bytes) != w * h:
                            continue
                        arr = np.frombuffer(raw_bytes, dtype=np.uint8).reshape((h, w))
                        far_samples += 1
                        if far_prev is not None and far_prev.shape == arr.shape:
                            mad = float(
                                np.mean(
                                    np.abs(arr.astype(np.float32) - far_prev.astype(np.float32))
                                )
                            )
                            if mad < FAR_BAND_STALL_MAD:
                                if cur_stall_start is None:
                                    cur_stall_start = far_prev_t if far_prev_t is not None else t_f
                                cur_stall_end = t_f
                            else:
                                if (
                                    cur_stall_start is not None
                                    and cur_stall_end is not None
                                    and (cur_stall_end - cur_stall_start) >= 1000.0
                                ):
                                    stall_spans.append((cur_stall_start, cur_stall_end))
                                cur_stall_start = None
                                cur_stall_end = None

                            dx, score = estimate_far_band_dx(far_prev, arr)
                            if score >= 0.5:
                                focal_px = FAR_BAND_FOCAL_1920 * (float(w) / FRAME_W)
                                dyaw = -math.degrees(math.atan(dx / focal_px))
                                if abs(dyaw) <= 60.0:
                                    cum_yaw_deg += dyaw
                                    total_abs_yaw_deg += abs(dyaw)
                                    if abs(cum_yaw_deg) > max_abs_yaw_deg:
                                        max_abs_yaw_deg = abs(cum_yaw_deg)
                                        max_yaw_t_ms = t_f
                        far_prev = arr
                        far_prev_t = t_f
    except (EOFError, OSError, zlib.error):
        pass

    if (
        cur_stall_start is not None
        and cur_stall_end is not None
        and (cur_stall_end - cur_stall_start) >= 1000.0
    ):
        stall_spans.append((cur_stall_start, cur_stall_end))

    # Summarize blob audit
    blobs_summary: dict[str, dict[str, Any]] = {}
    for pid, st in blob_stats.items():
        xs = st["raw_xs"]
        ys = st["raw_ys"]
        pxs = st["player_xs"]
        raw_hits = len(xs)
        med_x = round(statistics.median(xs), 1) if xs else None
        std_x = round(statistics.pstdev(xs), 1) if len(xs) >= 2 else (0.0 if xs else None)
        med_y = round(statistics.median(ys), 1) if ys else None
        player_std_x = (
            round(statistics.pstdev(pxs), 1) if len(pxs) >= 2 else (0.0 if pxs else None)
        )
        raw_cluster_suspect = bool(
            raw_hits >= SELF_DETECT_MIN_HITS
            and std_x is not None
            and std_x < SELF_DETECT_MAX_STD_X
            and med_x is not None
            and PLAYER_BOX[0] <= med_x <= PLAYER_BOX[2]
        )
        player_cluster_suspect = bool(
            len(pxs) >= SELF_DETECT_MIN_HITS
            and player_std_x is not None
            and (
                player_std_x < SELF_DETECT_MAX_STD_X
                or (raw_hits > 0 and (len(pxs) / raw_hits) >= 0.25)
            )
        )
        suspect = raw_cluster_suspect or player_cluster_suspect
        blobs_summary[pid] = {
            "raw_hits": raw_hits,
            "masked_hits": st["masked_hits"],
            "on_player_hits": st["on_player_hits"],
            "median_x": med_x,
            "std_x": std_x,
            "on_player_std_x": player_std_x,
            "median_y": med_y,
            "self_detection_suspect": suspect,
        }

    stalled_total_s = sum((b - a) / 1000.0 for a, b in stall_spans)
    far_summary = {
        "samples": far_samples,
        "net_yaw_deg": round(cum_yaw_deg, 1),
        "max_abs_yaw_deg": round(max_abs_yaw_deg, 1),
        "max_yaw_t_ms": round(max_yaw_t_ms, 1) if max_yaw_t_ms is not None else None,
        "total_abs_yaw_deg": round(total_abs_yaw_deg, 1),
        "stall_spans_count": len(stall_spans),
        "stalled_total_s": round(stalled_total_s, 1),
        "first_stall_t_ms": round(stall_spans[0][0], 1) if stall_spans else None,
    }

    dur_s = (
        round(max(0.0, (last_t_ms - first_t_ms) / 1000.0), 1)
        if first_t_ms is not None and last_t_ms is not None
        else None
    )

    return {
        "source": wire_path.name,
        "keyframe_peaks": {str(k): v for k, v in sorted(keyframe_peaks.items())},
        "template_peaks": template_peaks,
        "blobs": blobs_summary,
        "far_band": far_summary,
        "duration_s": dur_s,
    }


def draw_dashed_rect(
    img: np.ndarray,
    pt1: tuple[int, int],
    pt2: tuple[int, int],
    color: tuple[int, int, int],
    thickness: int = 1,
    dash_len: int = 8,
) -> None:
    x1, y1 = pt1
    x2, y2 = pt2
    for x in range(x1, x2, dash_len * 2):
        cv2.line(img, (x, y1), (min(x + dash_len, x2), y1), color, thickness)
        cv2.line(img, (x, y2), (min(x + dash_len, x2), y2), color, thickness)
    for y in range(y1, y2, dash_len * 2):
        cv2.line(img, (x1, y), (x1, min(y + dash_len, y2)), color, thickness)
        cv2.line(img, (x2, y), (x2, min(y + dash_len, y2)), color, thickness)


def annotate_tile(img_path: Path, label: str) -> np.ndarray:
    tile = contact_sheet.render_tile(img_path, label)

    sx = TILE_W / FRAME_W
    sy = TILE_H / FRAME_H

    # Coordinate grid ticks: x every 200px, y every 150px
    for x_orig in range(200, int(FRAME_W), 200):
        tx = int(round(x_orig * sx))
        cv2.line(tile, (tx, 26), (tx, 34), (220, 220, 220), 1)
        cv2.line(tile, (tx, TILE_H - 8), (tx, TILE_H), (220, 220, 220), 1)
        cv2.putText(
            tile, str(x_orig), (max(2, tx - 14), TILE_H - 10),
            cv2.FONT_HERSHEY_SIMPLEX, 0.32, (235, 235, 235), 1, cv2.LINE_AA,
        )
    for y_orig in range(150, int(FRAME_H), 150):
        ty = int(round(y_orig * sy))
        cv2.line(tile, (0, ty), (8, ty), (220, 220, 220), 1)
        cv2.line(tile, (TILE_W - 8, ty), (TILE_W, ty), (220, 220, 220), 1)
        cv2.putText(
            tile, str(y_orig), (10, ty + 3),
            cv2.FONT_HERSHEY_SIMPLEX, 0.32, (235, 235, 235), 1, cv2.LINE_AA,
        )

    # Dashed outlines for on_player and minimap
    p1 = (int(round(PLAYER_BOX[0] * sx)), int(round(PLAYER_BOX[1] * sy)))
    p2 = (int(round(PLAYER_BOX[2] * sx)), int(round(PLAYER_BOX[3] * sy)))
    draw_dashed_rect(tile, p1, p2, (0, 255, 255), thickness=1, dash_len=6)

    m1 = (int(round(MINIMAP_BOX[0] * sx)), int(round(MINIMAP_BOX[1] * sy)))
    m2 = (int(round(MINIMAP_BOX[2] * sx)), int(round(MINIMAP_BOX[3] * sy)))
    draw_dashed_rect(tile, m1, m2, (255, 0, 255), thickness=1, dash_len=6)
    return tile


def nearest_frame(frames: list[dict[str, Any]], target_t_ms: float) -> dict[str, Any] | None:
    timed = [f for f in frames if isinstance(f.get("t_ms"), (int, float))]
    if not timed:
        return None
    return min(timed, key=lambda f: abs(float(f["t_ms"]) - target_t_ms))


def select_triage_frames(
    run_dir: Path, frames: list[dict[str, Any]], events: list[dict[str, Any]], wire: dict[str, Any]
) -> list[tuple[Path, str]]:
    if not frames:
        fp = run_dir / "failure.png"
        return [(fp, "final | failure.png")] if fp.is_file() else []

    # Choose walk frames (skipping start/back_out/door_load/outside if possible)
    skip_steps = {"", "start", "back_out", "door_load", "outside", "outside_station_2"}
    walk_frames = [f for f in frames if str(f.get("step") or "") not in skip_steps]
    pool = walk_frames if len(walk_frames) >= 4 else frames

    f_start = pool[0]
    f_mid = pool[len(pool) // 2]

    fb = wire.get("far_band") or {}
    onset_t = fb.get("first_stall_t_ms") or fb.get("max_yaw_t_ms")
    if isinstance(onset_t, (int, float)):
        f_onset = nearest_frame(pool, float(onset_t)) or pool[(3 * len(pool)) // 4]
    else:
        f_onset = pool[(3 * len(pool)) // 4]

    f_end_path = run_dir / "failure.png"
    if f_end_path.is_file():
        end_item = (f_end_path, "final | failure.png")
    else:
        fe = frames[-1]
        t_s = float(fe.get("t_ms", 0.0)) / 1000.0
        end_item = (
            run_dir / "frames" / str(fe["file"]),
            f"final | #{fe.get('n')} t={t_s:.1f}s {fe.get('step', '')}",
        )

    def make_item(role: str, f: dict[str, Any]) -> tuple[Path, str]:
        t_s = float(f.get("t_ms", 0.0)) / 1000.0
        return (
            run_dir / "frames" / str(f["file"]),
            f"{role} | #{f.get('n')} t={t_s:.1f}s {f.get('step', '')}",
        )

    return [
        make_item("walk_start", f_start),
        make_item("last_good_or_mid", f_mid),
        make_item("stall_or_diverge", f_onset),
        end_item,
    ]


def select_landmark_frames(
    run_dir: Path, frames: list[dict[str, Any]]
) -> list[tuple[Path, str]]:
    skip_steps = {"", "start", "back_out", "door_load", "outside", "outside_station_2", "cavern_cutscene", "scene_over"}
    pool = [f for f in frames if str(f.get("step") or "") not in skip_steps]
    if len(pool) < 4:
        pool = list(frames)
    if not pool:
        return []

    sift = cv2.SIFT_create(nfeatures=800)
    # Build mask on 640x360: y < 750/1080*360 = 250, exclude player & minimap
    mask = np.zeros((TILE_H, TILE_W), dtype=np.uint8)
    y_cut = int(round(750.0 * TILE_H / FRAME_H))
    mask[:y_cut, :] = 255
    sx = TILE_W / FRAME_W
    sy = TILE_H / FRAME_H
    mask[
        int(PLAYER_BOX[1] * sy) : int(PLAYER_BOX[3] * sy),
        int(PLAYER_BOX[0] * sx) : int(PLAYER_BOX[2] * sx),
    ] = 0
    mask[
        int(MINIMAP_BOX[1] * sy) : int(MINIMAP_BOX[3] * sy),
        int(MINIMAP_BOX[0] * sx) : int(MINIMAP_BOX[2] * sx),
    ] = 0

    # Divide pool into 4 quartiles and pick highest-SIFT clear frame in each
    n = len(pool)
    selected: list[tuple[Path, str]] = []
    for q in range(4):
        lo = (q * n) // 4
        hi = max(lo + 1, ((q + 1) * n) // 4)
        bucket = pool[lo:hi]
        # Subsample bucket to at most 8 frames for speed
        step = max(1, len(bucket) // 8)
        best_f: dict[str, Any] | None = None
        best_kp = -1
        for f in bucket[::step]:
            p = run_dir / "frames" / str(f.get("file", ""))
            img = cv2.imread(str(p))
            if img is None:
                continue
            small = cv2.resize(img, (TILE_W, TILE_H), interpolation=cv2.INTER_AREA)
            gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
            # Skip fade/dark frames
            if float(np.mean(gray)) < 25.0:
                continue
            kps = sift.detect(gray, mask)
            if len(kps) > best_kp:
                best_kp = len(kps)
                best_f = f
        if best_f is not None:
            t_s = float(best_f.get("t_ms", 0.0)) / 1000.0
            p = run_dir / "frames" / str(best_f["file"])
            selected.append(
                (p, f"lm_q{q+1} | #{best_f.get('n')} t={t_s:.1f}s kp={best_kp} {best_f.get('step', '')}")
            )
    return selected


def render_contact_sheet(items: list[tuple[Path, str]], out_path: Path) -> None:
    tiles = [annotate_tile(p, lbl) for p, lbl in items[:4]]
    while len(tiles) < 4:
        tiles.append(np.zeros((TILE_H, TILE_W, 3), dtype=np.uint8))
    sheet = np.vstack([np.hstack([tiles[0], tiles[1]]), np.hstack([tiles[2], tiles[3]])])
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(out_path), sheet, [int(cv2.IMWRITE_JPEG_QUALITY), 85])


def triage_run(run_dir: Path) -> dict[str, Any]:
    summary_lines = read_lines(run_dir / "summary.txt")
    summary_first = next((ln.strip() for ln in summary_lines if ln.strip()), "")
    run_json = read_json(run_dir / "run.json") or {}
    story_lines = read_lines(run_dir / "story.log")
    frames = parse_frames_index(run_dir)
    events = parse_events(story_lines, frames)
    wire = analyze_wire_full(run_dir)

    outcome = "UNKNOWN"
    if summary_first.startswith("PASS"):
        outcome = "PASS"
    elif summary_first.startswith("FAIL"):
        outcome = "FAIL"
    elif run_json.get("result"):
        outcome = str(run_json["result"]).upper()
    elif events and any(e["end_status"] not in ("done", "keyframe_reached", "dialog") for e in events):
        outcome = "FAIL/ABORTED"

    return {
        "run_dir": str(run_dir),
        "folder": run_dir.name,
        "outcome": outcome,
        "summary_line": summary_first,
        "duration_s": wire.get("duration_s"),
        "frames_count": len(frames),
        "events": events,
        "keyframe_peaks": wire["keyframe_peaks"],
        "template_peaks": wire["template_peaks"],
        "blobs": wire["blobs"],
        "far_band": wire["far_band"],
    }


def format_report(data: dict[str, Any]) -> str:
    lines: list[str] = []
    dur = f"{data['duration_s']:.1f}s" if data["duration_s"] is not None else "n/a"
    lines.append(f"=== AZ Triage: {data['folder']} ===")
    lines.append(f"Outcome: {data['outcome']} | Duration: {dur} | Frames: {data['frames_count']}")
    if data["summary_line"]:
        lines.append(f"Summary: {data['summary_line'][:120]}")

    lines.append("Events:")
    lines.append(f"  {'#':>2} {'event':<24} {'dur_s':>6} {'wild':>4} {'unh':>3} {'stl':>3}  status")
    for ev in data["events"][:14]:
        d_s = f"{ev['duration_s']:.1f}" if ev["duration_s"] is not None else "-"
        lines.append(
            f"  {ev['index']:>2} {ev['id'][:24]:<24} {d_s:>6} "
            f"{ev['wild_battles']:>4} {ev['unheld_dialogs']:>3} {ev['stall_escapes']:>3}  {ev['end_status']}"
        )

    kf = data["keyframe_peaks"]
    if kf:
        parts = [
            f"ref{k}={v['inliers']}inl(yaw={v['yaw_deg']:+.1f}d,sc={v['scale']:.2f})"
            for k, v in kf.items()
        ]
        lines.append("Keyframe peaks: " + "; ".join(parts[:6]))
    else:
        lines.append("Keyframe peaks: none")

    tp = data["template_peaks"]
    if tp:
        parts = [f"{k}={v['score']:.2f}@x={v['x_px']:.0f}" for k, v in list(tp.items())[:4]]
        lines.append("Template peaks: " + "; ".join(parts))

    lines.append("Blob audit:")
    for pid, st in data["blobs"].items():
        flag = " [SELF_DETECTION_SUSPECT]" if st["self_detection_suspect"] else ""
        if st["raw_hits"] == 0:
            lines.append(f"  {pid:<21}: raw=0 masked=0")
        else:
            lines.append(
                f"  {pid:<21}: raw={st['raw_hits']:>4} masked={st['masked_hits']:>4} "
                f"on_player={st['on_player_hits']:>4} "
                f"med_x={st['median_x']} std_x={st['std_x']} med_y={st['median_y']}{flag}"
            )

    fb = data["far_band"]
    if fb.get("samples"):
        lines.append(
            f"Far_band ({fb['samples']} smp): net_yaw={fb['net_yaw_deg']:+.1f}deg "
            f"max|yaw|={fb['max_abs_yaw_deg']:.1f}deg sum|dyaw|={fb['total_abs_yaw_deg']:.1f}deg | "
            f"stalls={fb['stall_spans_count']} ({fb['stalled_total_s']:.1f}s)"
        )
    else:
        lines.append("Far_band: no samples")

    return "\n".join(lines[:45])


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Zero-image-token SV Area Zero run triage.")
    ap.add_argument("run_dir", type=Path, help="Path to GamePilot run directory")
    ap.add_argument("--contact-sheet", type=Path, default=None, help="Output 1280x720 2x2 JPEG")
    ap.add_argument(
        "--mode", choices=("triage", "landmarks"), default="triage",
        help="Contact sheet frame selection mode (default: triage)",
    )
    ap.add_argument("--json", action="store_true", help="Emit JSON instead of text report")
    args = ap.parse_args(argv)

    run_dir = args.run_dir.expanduser().resolve()
    if not run_dir.is_dir():
        print(f"az_run_triage: run_dir not found: {run_dir}", file=sys.stderr)
        return 2

    data = triage_run(run_dir)
    if args.contact_sheet is not None:
        frames = parse_frames_index(run_dir)
        if args.mode == "landmarks":
            items = select_landmark_frames(run_dir, frames)
        else:
            items = select_triage_frames(run_dir, frames, data["events"], data)
        render_contact_sheet(items, args.contact_sheet)
        data["contact_sheet"] = str(args.contact_sheet)

    if args.json:
        print(json.dumps(data, indent=2))
    else:
        print(format_report(data))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
