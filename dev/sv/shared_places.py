#!/usr/bin/env python3
"""Check inferred sticks on ground that a recording with known sticks also covers.

pose_gap.py says how a frame of one recording lies to a frame of the other. With two such
places, the way between them is known from the other recording's own sticks, however the
two routes differ, and so is where the inferred sticks have to end and which way the camera
has to look there.

The truth has errors of its own: those of the two gaps, and of taking the known sticks as
movement at one constant speed, which a slope or a rock breaks. Run it on two recordings
that both have known sticks to see them.
"""

import json
import math
import os
import sys
from typing import Dict, List, NamedTuple, Optional, Sequence, Tuple

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_response as cr
import infer_inputs as ii
import pose_gap as pg
import recordings as rc
import scene_track as st
import score_inputs as si

EVERY_S = 2.0
LOOK_EVERY_S = 1.0  # in the other recording
LOOK_AROUND_S = 6.0
# Marks missed in a row after which the whole other recording is searched again: slow.
SEARCH_AT = (2, 6, 14)
CLOSE_S = 6.0  # run-seconds between the two players at a place worth keeping
START_TILT_DEG = 20.0


class Place(NamedTuple):
    frame: int  # of the recording to check
    other: int  # frame of the recording with known sticks
    ahead: float  # from the other's player to this one, in this one's camera
    right: float
    turn: float  # from the other's camera to this one
    sd: float


def nearest_place(rec: rc.Recording, f: int, other: rc.Recording, frames: Sequence[int]) -> Optional[Place]:
    scene = rec.scene(f)
    if scene is None:
        return None
    index = pg.PointIndex(scene)
    best: Optional[Tuple[float, int]] = None
    seen = set()

    def look(i: int) -> None:
        nonlocal best
        if i in seen or not 0 <= i < len(other.times) or not other.is_play(i):
            return
        seen.add(i)
        g = pg.gap_from_fix(scene, pg.find_camera(index, other.features(i)))
        if g.ok and (best is None or math.hypot(g.ahead, g.right) < best[0]):
            best = math.hypot(g.ahead, g.right), i

    for i in frames:
        look(i)
    if best is None or best[0] > CLOSE_S:
        return None
    # The other recording's maps are slow to make: take the nearest frame that has one.
    i = min(st.map_frames(other.times), key=lambda j: abs(j - best[1]))
    gap = pg.gap_from_fix(scene, pg.find_camera(index, other.features(i)))
    # Kept only when the other recording's own map gives the same answer the other way round.
    gap = pg.both_ways(gap, pg.one_way(rec.features(f), other, i))
    return Place(f, i, gap.ahead, gap.right, gap.turn, float(np.max(gap.position_sd))) if gap.ok else None


def places(rec: rc.Recording, other: rc.Recording, path: str) -> List[Place]:
    """Places both recordings pass, one every EVERY_S of `rec`; kept in `path`."""
    if os.path.exists(path):
        with open(path, encoding="utf-8") as fh:
            return [Place(*row) for row in json.load(fh)]
    out: List[Place] = []
    marks = [other.nearest(u) for u in np.arange(other.times[0], other.times[-1], LOOK_EVERY_S)]
    missed = SEARCH_AT[0]
    for t in np.arange(rec.times[0], rec.times[-1], EVERY_S):
        f = rec.nearest(t)
        if not rec.is_play(f):
            continue
        found = None
        if out:
            reach = LOOK_AROUND_S + (missed if missed < SEARCH_AT[0] else 0) * EVERY_S
            last = other.times[out[-1].other]
            found = nearest_place(rec, f, other, [i for i in marks if abs(other.times[i] - last) < reach])
        if found is None and missed in SEARCH_AT:
            found = nearest_place(rec, f, other, marks[::2])
        missed = 0 if found is not None else missed + 1
        if found is not None:
            out.append(found)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump([list(p) for p in out], fh)
    return out


def way(track: si.Track, clock0: float, t1: float, t2: float) -> Tuple[float, float, float]:
    """Right, ahead and turn that sticks make between two pictures, in the first one's camera."""
    lag = cr.PICTURE_LAG_S
    a, b = (int(round((t - lag - clock0) / si.STEP_S)) for t in (t1, t2))
    if a < 0 or b > len(track.lx) or b <= a:
        return math.nan, math.nan, math.nan
    late = int(round(ii.WALK_LAG_S / si.STEP_S))
    yaw = np.cumsum(cr.yaw_rate(track.rx[a:b])) * si.STEP_S
    k = np.maximum(np.arange(a, b) - late, 0)
    on = track.moving[k]
    head = np.radians(yaw) + np.arctan2(track.lx[k], track.ly[k])
    return float((np.sin(head) * on).sum() * si.STEP_S), float((np.cos(head) * on).sum() * si.STEP_S), float(yaw[-1])


def landing(p1: Place, p2: Place, theirs: Tuple[float, float, float], ours: Tuple[float, float, float]) -> Tuple[float, float, float]:
    """End of our way seen from where it has to end: ahead, right and turn, in the camera there."""
    x, y = pg.rotated(theirs[0], theirs[1], p1.turn)  # their way in our first camera
    turn = theirs[2] - p1.turn + p2.turn
    gx, gy = pg.rotated(p2.right, p2.ahead, -turn)
    x, y = x - p1.right + gx, y - p1.ahead + gy
    right, ahead = pg.rotated(ours[0] - x, ours[1] - y, turn)
    return ahead, right, ours[2] - turn


def not_play(rec: rc.Recording) -> np.ndarray:
    """Times of the frames that show a menu, a battle or a film, where no stick is known to act."""
    return np.array([t for i, t in enumerate(rec.times) if not rec.is_play(i)])


def landings(found: Sequence[Place], rec_times: np.ndarray, other_times: np.ndarray, ours: si.Track, ours0: float,
             theirs: si.Track, theirs0: float, least_s: float, most_s: float,
             breaks: Tuple[np.ndarray, np.ndarray] = (np.zeros(0), np.zeros(0))) -> List[Dict]:
    """Every pair of places `least_s` to `most_s` apart in both recordings, with none of the
    `breaks` (not_play of each recording) between them."""

    def broken(times: np.ndarray, a: float, b: float) -> bool:
        return bool(((times > a) & (times < b)).any())

    out = []
    for a, p in enumerate(found):
        for q in found[a + 1 :]:
            t1, t2 = rec_times[p.frame], rec_times[q.frame]
            u1, u2 = other_times[p.other], other_times[q.other]
            if not least_s <= t2 - t1 <= most_s or not least_s / 2 <= u2 - u1 <= 2 * most_s:
                continue
            if broken(breaks[0], t1, t2) or broken(breaks[1], u1, u2):
                continue
            w1, w2 = way(theirs, theirs0, u1, u2), way(ours, ours0, t1, t2)
            if math.isnan(w1[0]) or math.isnan(w2[0]):
                continue
            ahead, right, turn = landing(p, q, w1, w2)
            out.append(dict(start=float(t1), end=float(t2), other=(float(u1), float(u2)), ahead=ahead, right=right, turn=turn,
                            length=math.hypot(w2[0], w2[1])))
    return out
