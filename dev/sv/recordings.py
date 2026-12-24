#!/usr/bin/env python3
"""Recorded frames with their features and scenes, cached on disk.

A recording is a folder of frames with times: a video cut into numbered frames, a hand
drive (frames named by milliseconds, sticks in a .tsv) or a console run (frames/index.jsonl
for times, wire.jsonl for the sticks sent). Nothing is written next to the frames.
"""

import json
import os
import sys
from typing import Dict, List, NamedTuple, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gameplay_frames as gf
import scene_points as sp
import video_odometry as vo

# Bump when features, or scenes, are computed differently.
FEATURES_FORMAT = 1
SCENES_FORMAT = 4
MAX_FRAME_GAP_S = 0.6
SURE_TILT_SD = 1.0  # degrees
TILT_HOPS = 6  # of two seconds


def _write_whole(path: str, arrays: Dict[str, np.ndarray]) -> None:
    """Save arrays so that another process sees the whole file or none."""
    part = f"{path}.{os.getpid()}.npz"
    np.savez(part, **arrays)
    os.replace(part, path)


class Recording:
    def __init__(self, name: str, entries: Sequence[Tuple[float, str]], cache_dir: str):
        self.name = name
        self.times = np.array([t for t, _ in entries])
        self.paths = [p for _, p in entries]
        self.features_dir = os.path.join(cache_dir, name, f"features-{FEATURES_FORMAT}")
        self.scenes_dir = os.path.join(cache_dir, name, f"scenes-{SCENES_FORMAT}")
        os.makedirs(self.features_dir, exist_ok=True)
        os.makedirs(self.scenes_dir, exist_ok=True)
        self._features: Dict[int, sp.Features] = {}
        self._play: Dict[int, bool] = {}

    def image(self, i: int) -> np.ndarray:
        bgr = cv2.imread(self.paths[i])
        if bgr.shape[:2] != (vo.WORK_H, vo.WORK_W):
            bgr = cv2.resize(bgr, (vo.WORK_W, vo.WORK_H), interpolation=cv2.INTER_AREA)
        return bgr

    def _load(self, i: int) -> None:
        path = os.path.join(self.features_dir, f"{i}.npz")
        if os.path.exists(path):
            with np.load(path) as d:
                self._features[i], self._play[i] = sp.Features(d["xy"], d["des"].astype(np.float32)), bool(d["play"])
            return
        bgr = self.image(i)
        self._play[i] = gf.is_gameplay(bgr)
        found = sp.frame_features(bgr) if self._play[i] else sp.Features(np.zeros((0, 2)), np.zeros((0, 128)))
        self._features[i] = sp.Features(found.xy, found.des.astype(np.float32))
        _write_whole(path, dict(xy=found.xy, des=found.des.astype(np.uint8), play=np.array(self._play[i])))

    def features(self, i: int) -> sp.Features:
        if i not in self._features:
            self._load(i)
        return self._features[i]

    def is_play(self, i: int) -> bool:
        if i not in self._play:
            self._load(i)
        return self._play[i]

    def nearest(self, t: float) -> int:
        return int(np.argmin(np.abs(self.times - t)))

    def window(self, i: int, before_s: float, after_s: float) -> Tuple[int, int]:
        """[a, b) of unbroken gameplay frames around frame i."""
        a = b = i
        while a > 0 and self.times[i] - self.times[a - 1] <= before_s and self._joined(a - 1):
            a -= 1
        while b + 1 < len(self.times) and self.times[b + 1] - self.times[i] <= after_s and self._joined(b):
            b += 1
        return a, b + 1

    def _joined(self, i: int) -> bool:
        return self.times[i + 1] - self.times[i] < MAX_FRAME_GAP_S and self.is_play(i) and self.is_play(i + 1)

    def scene(self, i: int, before_s: float = 2.0, after_s: float = 2.0) -> Optional[sp.Scene]:
        """The scene around frame i from the frames up to that much earlier and later.

        A straight run does not show how far the camera is tilted. The tilt then comes from
        the nearest scene of the recording that does, carried over frame by frame.
        """
        path = os.path.join(self.scenes_dir, f"{i}_{before_s:g}_{after_s:g}.npz")
        if os.path.exists(path):
            return sp.load_scene(path)
        scene = self._scene_alone(i, before_s, after_s)
        if scene is not None and scene.tilt_sd > SURE_TILT_SD:
            known = self._tilt_nearby(i)
            if known is not None:
                a, b = self.window(i, before_s, after_s)
                scene = sp.build_scene(self.times[a:b], [self.features(k) for k in range(a, b)], i - a, known)
        _write_whole(path, sp.scene_arrays(scene))
        return scene

    def _scene_alone(self, i: int, before_s: float, after_s: float) -> Optional[sp.Scene]:
        path = os.path.join(self.scenes_dir, f"{i}_{before_s:g}_{after_s:g}_alone.npz")
        if os.path.exists(path):
            return sp.load_scene(path)
        a, b = self.window(i, before_s, after_s)
        scene = None
        if self.is_play(i) and b - a >= 6:
            scene = sp.build_scene(self.times[a:b], [self.features(k) for k in range(a, b)], i - a)
        _write_whole(path, sp.scene_arrays(scene))
        return scene

    def _tilt_nearby(self, i: int) -> Optional[sp.Tilt]:
        """Frame i's tilt from the nearest scene that shows it, by way of the scenes between."""
        found = [t for t in (self._tilt_from(i, -1), self._tilt_from(i, 1)) if t is not None]
        return min(found, key=lambda t: t.sd) if found else None

    def _tilt_from(self, i: int, way: int) -> Optional[sp.Tilt]:
        at, change = i, 0.0
        for hop in range(1, TILT_HOPS + 1):
            a, b = self.window(at, 2.0, 2.0)
            # Scenes stand on whole two-second marks, so that neighbours share them.
            t = 2.0 * round(self.times[at] / 2.0 + 0.5 * way)
            mark = min(max(self.nearest(t), a), b - 1)
            if mark == at:
                return None
            scene = self._scene_alone(mark, 2.0, 2.0)
            if scene is None:
                return None
            start = self.window(mark, 2.0, 2.0)[0]
            if not 0 <= at - start < len(scene.cams):
                return None
            tilts = np.degrees(scene.cams[:, 1])
            if scene.tilt_sd <= SURE_TILT_SD:
                return sp.Tilt(float(tilts[at - start]) + change, max(1.0, scene.tilt_sd) + 0.2 * hop)
            change += float(tilts[at - start] - tilts[mark - start])
            at = mark
        return None


def video(frames_dir: str, fps: float, cache_dir: str, name: str = "video") -> Recording:
    """Numbered frames; frame n of `frame_%05d.jpg` is Recording index n - 1."""
    return Recording(name, vo.parse_frame_entries(frames_dir, fps=fps), cache_dir)


def hand_drive(tsv_path: str, cache_dir: str) -> Recording:
    stem = tsv_path[: -len(".tsv")]
    entries, _ = gf.recording_frames(stem + "-frames", tsv_path)
    return Recording(os.path.basename(stem), entries, cache_dir)


def console_run(run_dir: str, cache_dir: str) -> Recording:
    folder = os.path.join(run_dir, "frames")
    with open(os.path.join(folder, "index.jsonl"), encoding="utf-8") as fh:
        rows = [json.loads(line) for line in fh if line.strip()]
    entries = [(r["t_ms"] / 1000.0, os.path.join(folder, r["file"])) for r in rows]
    return Recording(os.path.basename(run_dir), [e for e in entries if os.path.exists(e[1])], cache_dir)


class Sticks(NamedTuple):
    """Stick changes: each row holds from its time to the next row's."""

    t: np.ndarray
    sticks: np.ndarray  # (N, 4): left x, y, right x, y

    def at(self, t: np.ndarray) -> np.ndarray:
        k = np.searchsorted(self.t, t, side="right") - 1
        out = self.sticks[np.clip(k, 0, len(self.t) - 1)].copy()
        out[k < 0] = 0.0
        return out


def hand_sticks(tsv_path: str) -> Sticks:
    rows = np.array([r[:5] for r in vo.load_tsv(tsv_path)])
    return Sticks(rows[:, 0], rows[:, 1:5])


def console_sticks(run_dir: str) -> Sticks:
    """Sticks sent in a console run, read as a stream from its wire log.

    A batch starts when the one before it is done or cancelled, and is cut short by a cancel
    or by the next batch.
    """
    rows: List[Tuple[float, List[float]]] = []
    with open(os.path.join(run_dir, "wire.jsonl"), encoding="utf-8") as fh:
        for line in fh:
            if '"method":"submit"' not in line and '"method":"cancel"' not in line:
                continue
            rec = json.loads(line)
            now = rec["t_ms"] / 1000.0
            while rows and rows[-1][0] > now:
                rows.pop()
            if rec["msg"]["method"] == "cancel":
                rows.append((now, [0.0] * 4))
                continue
            for c in rec["msg"]["params"]["commands"]:
                sticks = [*c.get("left_stick", (0.0, 0.0)), *c.get("right_stick", (0.0, 0.0))]
                rows.append((now, sticks))
                now += c.get("hold_ms", c.get("wait_ms", 0)) / 1000.0
                if c.get("cooldown_ms"):
                    rows.append((now, [0.0] * 4))
                    now += c["cooldown_ms"] / 1000.0
            rows.append((now, [0.0] * 4))
    return Sticks(np.array([r[0] for r in rows]), np.array([r[1] for r in rows], float).reshape(-1, 4))
