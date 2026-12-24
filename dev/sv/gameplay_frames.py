"""Which frames of a recording show gameplay, and where in them the world is seen.

Gameplay is read from one frame only: the player is in control exactly when the round
minimap is on screen at normal brightness. Menus, battles, cutscenes, dialogs, loading
screens and the console's own screens have no minimap or a dimmed one.
"""

import os
import sys
from typing import List, Optional, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_odometry as vo

# The minimap disc at 640x360.
MINIMAP_CENTER = (580, 299)
MINIMAP_RADIUS = 38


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
