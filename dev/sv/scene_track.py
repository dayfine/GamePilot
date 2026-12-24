#!/usr/bin/env python3
"""The player's movement between frames, read from the 3D maps of a recording.

A pair of frames cannot tell a slow turn while running ahead from a run to the side: both
move the picture alike. A map made from twenty frames (scene_points.py) can, since one
camera path has to explain every point in all of them. Each stretch of a recording is
seen by several maps, made a second apart. Where they agree on a step their middle answer
is used; where they do not, or the player would have run faster than running, no answer is.

Directions are degrees from where the camera looks, right positive.
"""

import math
import os
import sys
from typing import List, NamedTuple, Sequence

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import recordings as rc
import scene_points as sp

MAP_EVERY_S = 1.0
MAP_REACH_S = 2.0
MIN_MAPS = 2
# Maps agree on a step when most of them are this close to their middle answer.
SAME_MOVE = 0.15  # share of running speed
SAME_TURN_DEG = 0.5
SAME_TILT_DEG = 1.0
AGREEING_SHARE = 0.6
# Running is 1 by the scale of the maps; a map faster than this lost its way.
MAX_SPEED = 1.3
SAME_FRAME_S = 0.01


class MapTrack(NamedTuple):
    """One row per step between neighbouring frames; `known` says where maps agree."""

    start: np.ndarray  # seconds, the times of the step's two frames
    end: np.ndarray
    yaw: np.ndarray  # camera turn over the step, degrees
    tilt1: np.ndarray  # camera tilt at its frames, degrees down
    tilt2: np.ndarray
    right: np.ndarray  # speed of the player, 1 when running, in the camera's axes mid-step
    ahead: np.ndarray
    known: np.ndarray


def map_frames(times: np.ndarray) -> List[int]:
    """The frames to make maps around, MAP_EVERY_S apart."""
    marks = np.arange(times[0] + MAP_EVERY_S, times[-1] - MAP_EVERY_S, MAP_EVERY_S)
    return sorted({int(np.argmin(np.abs(times - m))) for m in marks})


def scene_steps(scene: sp.Scene) -> np.ndarray:
    """Rows of end time, turn, tilt before and after, speed right and ahead."""
    cams, dt = scene.cams, np.diff(scene.times)
    feet = np.array([sp.player_at(c) for c in cams])
    move = np.diff(feet, axis=0) / dt[:, None]
    yaw = np.unwrap(cams[:, 0])
    mid = (yaw[1:] + yaw[:-1]) / 2
    right = move[:, 0] * np.cos(mid) - move[:, 2] * np.sin(mid)
    ahead = move[:, 0] * np.sin(mid) + move[:, 2] * np.cos(mid)
    tilt = np.degrees(cams[:, 1])
    return np.column_stack([scene.times[1:], np.degrees(np.diff(yaw)), tilt[:-1], tilt[1:], right, ahead])


def join_maps(times: np.ndarray, scenes: Sequence[sp.Scene]) -> MapTrack:
    """The maps' common answer for every step of a recording with frames at `times`."""
    seen: List[List[np.ndarray]] = [[] for _ in times]
    for scene in scenes:
        for row in scene_steps(scene):
            k = int(np.argmin(np.abs(times - row[0])))
            if abs(times[k] - row[0]) < SAME_FRAME_S:
                seen[k].append(row[1:])
    n = len(times) - 1
    out = np.full((n, 5), np.nan)
    known = np.zeros(n, bool)
    for k in range(n):
        if len(seen[k + 1]) < MIN_MAPS:
            continue
        rows = np.array(seen[k + 1])
        middle = np.median(rows, axis=0)
        off = np.abs(rows - middle)
        same = (np.hypot(off[:, 3], off[:, 4]) < SAME_MOVE) & (off[:, 0] < SAME_TURN_DEG) & (off[:, 2] < SAME_TILT_DEG)
        out[k] = middle
        known[k] = same.mean() >= AGREEING_SHARE and math.hypot(middle[3], middle[4]) < MAX_SPEED
    return MapTrack(times[:-1], times[1:], *out.T, known)


def recording_track(recording: rc.Recording) -> MapTrack:
    """The track of a whole recording; its maps are made when missing, which is slow."""
    maps = (recording.scene(i, MAP_REACH_S, MAP_REACH_S) for i in map_frames(recording.times))
    return join_maps(recording.times, [m for m in maps if m is not None])
