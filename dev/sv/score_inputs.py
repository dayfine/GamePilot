#!/usr/bin/env python3
"""Score inferred stick inputs against the sticks recorded in a hand drive.

Both are turned into camera and player movement by the same model (camera_response.py and
a constant run speed), so every number compares two inputs through one model. None of
them is a position measured in the game.

Only gameplay is scored, by the one-frame minimap rule in frame_matches.py; the seconds
left out are reported.
"""

import argparse
import json
import math
import os
import sys
from typing import Dict, List, Optional, Sequence, Tuple

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_response as cr
import frame_matches as fm
import infer_inputs as ii
import video_odometry as vo

STEP_S = 0.01
MOVING = 0.3  # left stick deflection that makes the player run
BATCH_WALK_S = 4.0
BATCH_MIN_WALK_S = 3.0
BATCH_MAX_S = 12.0
START_TILT_DEG = 20.0
WRONG_SIDE_DEG = 40.0
DRIFT_WALKS_S = (30.0, 60.0)
WINDOW_STEP_S = 5.0


class Track:
    """Sticks sampled every STEP_S on one clock, with the movement they make."""

    def __init__(self, sticks: np.ndarray, known: Optional[np.ndarray] = None):
        self.lx, self.ly, self.rx, self.ry = sticks.T.copy()
        # The player is taken to run no faster in a square stick's corners than ahead.
        self.lx, self.ly = cr.counted_push(self.lx, self.ly)
        self.rx, self.ry = cr.counted_push(self.rx, self.ry)
        self.sure = np.ones(len(sticks), bool) if known is None else known
        self.moving = np.hypot(self.lx, self.ly) > MOVING
        self.angle = np.degrees(np.arctan2(self.lx, self.ly))

    def walk(self, a: int, b: int, tilt0: float) -> Tuple[float, float, float, float]:
        """Where the inputs from sample a to b lead: x right, y ahead, yaw, tilt."""
        dt = np.full(b - a, STEP_S)
        yaw, tilt = cr.camera_path(dt, self.rx[a:b], self.ry[a:b], tilt0)
        heading = np.radians(np.concatenate([[0.0], yaw[:-1]]))
        lx, ly = self.lx[a:b] * self.moving[a:b], self.ly[a:b] * self.moving[a:b]
        x = (lx * np.cos(heading) + ly * np.sin(heading)).sum() * STEP_S
        y = (ly * np.cos(heading) - lx * np.sin(heading)).sum() * STEP_S
        return float(x), float(y), float(yaw[-1]), float(tilt[-1])


def recorded_track(tsv_path: str, clock: np.ndarray) -> Track:
    rows = np.array([r[:5] for r in vo.load_tsv(tsv_path)])
    k = np.clip(np.searchsorted(rows[:, 0], clock, side="right") - 1, 0, len(rows) - 1)
    sticks = rows[k, 1:5].copy()
    sticks[clock < rows[0, 0]] = 0.0
    sticks[:, 0], sticks[:, 1] = cr.counted_walk(sticks[:, 0], sticks[:, 1])
    return Track(sticks)


def inferred_track(inputs: ii.Inputs, clock: np.ndarray) -> Track:
    """Unread steps hold the last read left stick and a centred right stick here, only so
    that a movement exists to score; they count as not sure."""
    k = np.clip(np.searchsorted(inputs.start, clock, side="right") - 1, 0, len(inputs.start) - 1)
    sticks = np.stack([inputs.left_x, inputs.left_y, inputs.right_x, inputs.right_y], 1)
    last = np.array([0.0, 0.0])
    for row in sticks:
        if np.isnan(row[0]):
            row[:2] = last
        last = row[:2].copy()
    sticks = np.nan_to_num(sticks)
    sure = (inputs.left_confidence >= ii.LOW_CONFIDENCE) & (inputs.right_confidence >= ii.LOW_CONFIDENCE)
    return Track(sticks[k], sure[k])


def old_inputs(traj: Sequence[Dict], play: np.ndarray) -> ii.Inputs:
    """What video_odometry.estimate_trajectory reads, as stick inputs.

    It has no picture lag and no confidence. Its camera angles are taken as they are: the
    sticks are those that turn the camera by exactly the angles it read.
    """
    t = np.array([s["t_s"] for s in traj])
    dt = np.diff(t)
    moving = np.array([s["moving"] for s in traj[1:]])
    angle = np.radians([s["d_travel_deg"] for s in traj[1:]])
    yaw = np.array([s["dyaw_deg"] for s in traj[1:]])
    down = -np.array([s["dpitch_deg"] for s in traj[1:]])
    one = np.ones(len(dt))
    return ii.Inputs(
        t[:-1], t[1:], moving * np.sin(angle), moving * np.cos(angle), cr.right_x_for(yaw / dt),
        cr.right_y_for(down / dt, START_TILT_DEG), one, one, play[1:] & play[:-1], np.cumsum(yaw), np.cumsum(down),
    )


def runs(on: np.ndarray, join: int = 0) -> List[Tuple[int, int]]:
    """[a, b) spans where `on` holds, joined over gaps up to `join` samples."""
    edge = np.flatnonzero(np.diff(np.concatenate([[0], on.astype(int), [0]])))
    out: List[Tuple[int, int]] = []
    for a, b in zip(edge[::2], edge[1::2]):
        if out and a - out[-1][1] <= join:
            out[-1] = (out[-1][0], int(b))
        else:
            out.append((int(a), int(b)))
    return out


def spread(v: Sequence[float]) -> List[Optional[float]]:
    """[median, 90th percentile] of the sizes."""
    if not len(v):
        return [None, None]
    a = np.abs(np.asarray(v, float))
    return [round(float(np.median(a)), 2), round(float(np.percentile(a, 90)), 2)]


def score_turns(true: np.ndarray, read: np.ndarray, play: np.ndarray, least: float) -> Dict:
    """Compare camera turns: `true` and `read` are degrees per sample."""
    pad = int(0.3 / STEP_S)
    errors, found, total, shown = [], 0, 0, []
    near = np.zeros(len(true), bool)
    for a, b in runs(np.abs(true) > 0, join=int(0.4 / STEP_S)):
        a2, b2 = max(0, a - pad), min(len(true), b + pad)
        near[a2:b2] = True
        want = float(true[a:b].sum())
        if not play[a2:b2].all() or abs(want) < least:
            continue
        got = float(read[a2:b2].sum())
        total += 1
        found += got * want > 0 and abs(got) >= 0.5 * abs(want)
        errors.append(got - want)
        shown.append((round(a * STEP_S, 1), round(want, 1), round(got, 1)))
    ghosts = sum(abs(read[a:b].sum()) >= least for a, b in runs((read != 0) & ~near & play, join=20))
    return {"turns": total, "recall": round(found / max(1, total), 3), "error_deg": spread(errors),
            "false_turns": int(ghosts), "each": shown}


def score_switches(true: np.ndarray, read: np.ndarray, play: np.ndarray, reach_s: float = 1.0) -> Dict:
    """Timing of starts and stops lasting at least 0.3 s, seconds late."""
    out = {}
    reach, least = int(reach_s / STEP_S), int(0.3 / STEP_S)

    def edges(on: np.ndarray) -> Tuple[List[int], List[int]]:
        solid = [r for r in runs(on, join=least) if r[1] - r[0] >= least]
        return [a for a, _ in solid], [b for _, b in solid]

    for name, want, got in zip(("onset", "stop"), edges(true), edges(read)):
        late, missed = [], 0
        for e in want:
            lo, hi = max(0, e - reach), min(len(play), e + reach)
            if not play[lo:hi].all():
                continue
            near = [g - e for g in got if abs(g - e) <= reach]
            if near:
                late.append(min(near, key=abs) * STEP_S)
            else:
                missed += 1
        out[name] = {"median_late_s": round(float(np.median(late)), 2) if late else None,
                     "error_s": spread(late), "missed": missed, "of": missed + len(late)}
    return out


def batches(true: Track, play: np.ndarray) -> List[Tuple[int, int]]:
    """Consecutive stretches of gameplay holding about BATCH_WALK_S of true walking."""
    out = []
    for a, b in runs(play):
        first, walked = a, 0
        for k in range(a, b):
            walked += true.moving[k]
            full = walked * STEP_S >= BATCH_WALK_S
            if full or (k - first) * STEP_S >= BATCH_MAX_S:
                if walked * STEP_S >= BATCH_MIN_WALK_S:
                    out.append((first, k + 1))
                first, walked = k + 1, 0
        if walked * STEP_S >= BATCH_MIN_WALK_S:
            out.append((first, b))
    return out


def batch_gap(true: Track, read: Track, a: int, b: int, tilt0: float) -> Tuple[float, float, float, float]:
    """End of the inferred batch seen from the end of the true one: ahead, right, yaw, tilt."""
    x, y, yaw, tilt = true.walk(a, b, tilt0)
    x2, y2, yaw2, tilt2 = read.walk(a, b, tilt0)
    h = math.radians(yaw)
    dx, dy = x2 - x, y2 - y
    return dx * math.sin(h) + dy * math.cos(h), dx * math.cos(h) - dy * math.sin(h), yaw2 - yaw, tilt2 - tilt


def walk_windows(true: Track, play: np.ndarray, walk_s: float) -> List[Tuple[int, int]]:
    """Stretches holding exactly `walk_s` of true walking, a new one every WINDOW_STEP_S of it.

    None crosses a moment without gameplay. They overlap; score_drift says how many do not.
    """
    out = []
    size, step = round(walk_s / STEP_S), round(WINDOW_STEP_S / STEP_S)
    for a, b in runs(play):
        walked = np.flatnonzero(true.moving[a:b]) + a
        out += [(int(walked[k]), int(walked[k + size - 1]) + 1) for k in range(0, len(walked) - size + 1, step)]
    return out


def score_drift(true: Track, read: Track, play: np.ndarray, tilt: np.ndarray) -> Dict:
    """Where replaying the read inputs with no correction ends, after long walks."""
    out = {}
    for walk_s in DRIFT_WALKS_S:
        spans = walk_windows(true, play, walk_s)
        apart, end = 0, -1
        for a, b in spans:
            if a >= end:
                apart, end = apart + 1, b
        gaps = [batch_gap(true, read, a, b, float(tilt[a])) for a, b in spans]
        out[f"{walk_s:.0f}s"] = {**gap_table(gaps), "without_overlap": apart}
    return out


def signed(v: np.ndarray) -> List[Optional[float]]:
    """[mean, median], keeping the sign."""
    return [round(float(np.mean(v)), 2), round(float(np.median(v)), 2)] if len(v) else [None, None]


def gap_table(gaps: Sequence[Tuple[float, float, float, float]]) -> Dict:
    g = np.array(gaps, float).reshape(-1, 4)
    return {"count": len(g), "ahead_s": spread(g[:, 0]), "sideways_s": spread(g[:, 1]),
            "distance_s": spread(np.hypot(g[:, 0], g[:, 1])), "yaw_deg": spread(g[:, 2]), "tilt_deg": spread(g[:, 3]),
            "signed": {name: signed(g[:, k]) for k, name in enumerate(("ahead_s", "sideways_s", "yaw_deg", "tilt_deg"))}}


def score_side_runs(inputs: ii.Inputs, true: Track, clock0: float) -> Dict:
    """Steps between frames read as moving while the player moved, and those more than
    WRONG_SIDE_DEG off the true direction; counted for confident steps and for all."""
    k = np.round(((inputs.start + inputs.end) / 2 - clock0) / STEP_S).astype(int)
    seen = inputs.gameplay & (k >= 0) & (k < len(true.angle))
    k = np.clip(k, 0, len(true.angle) - 1)
    moving = seen & (np.hypot(inputs.left_x, inputs.left_y) > MOVING) & true.moving[k]
    angle = np.degrees(np.arctan2(inputs.left_x, inputs.left_y))
    wrong = moving & (np.abs(vo.wrap_deg(angle - true.angle[k])) > WRONG_SIDE_DEG)
    sure = moving & (inputs.left_confidence >= ii.LOW_CONFIDENCE)
    flagged = seen & ((inputs.left_confidence < ii.LOW_CONFIDENCE) | (inputs.right_confidence < ii.LOW_CONFIDENCE))
    return {"confident_moving": int(sure.sum()), "confident_wrong": int((sure & wrong).sum()),
            "moving": int(moving.sum()), "wrong": int(wrong.sum()),
            "gameplay": int(seen.sum()), "flagged": int(flagged.sum())}


def score(inputs: ii.Inputs, tsv_path: str, t: np.ndarray, play_frames: np.ndarray) -> Dict:
    clock = np.arange(float(t[0]), float(t[-1]), STEP_S)
    true, read = recorded_track(tsv_path, clock), inferred_track(inputs, clock)
    # Input held at time c shows PICTURE_LAG_S later: that picture decides if it counts.
    k = np.clip(np.searchsorted(t, clock + cr.PICTURE_LAG_S), 1, len(t) - 1)
    play = play_frames[k] & play_frames[k - 1]
    tilt = cr.camera_path(np.full(len(clock), STEP_S), true.rx, true.ry * play, START_TILT_DEG)[1]
    m, r = true.moving[play], read.moving[play]
    hit = int((m & r).sum())
    both = true.moving & read.moving & play
    err = np.array([vo.wrap_deg(e) for e in read.angle[both] - true.angle[both]])
    off = np.abs(true.angle[both])
    spans = batches(true, play)
    gaps = [batch_gap(true, read, a, b, float(tilt[a])) for a, b in spans]
    sure = [read.sure[a:b].mean() >= 0.9 for a, b in spans]
    return {
        "scored_s": round(float(play.sum()) * STEP_S, 1),
        "excluded_s": round(float((~play).sum()) * STEP_S, 1),
        "excluded_input_s": round(float((~play & (true.moving | (true.rx != 0) | (true.ry != 0))).sum()) * STEP_S, 1),
        "low_confidence_s": round(float((play & ~read.sure).sum()) * STEP_S, 1),
        "moving_f1": round(2 * hit / max(1, int(m.sum() + r.sum())), 3),
        "moving_precision": round(hit / max(1, int(r.sum())), 3),
        "moving_recall": round(hit / max(1, int(m.sum())), 3),
        **score_switches(true.moving, read.moving, play),
        "yaw": score_turns(cr.yaw_rate(true.rx) * STEP_S, cr.yaw_rate(read.rx) * STEP_S, play, 5.0),
        "tilt": score_turns(cr.tilt_rate(true.ry, tilt) * STEP_S, cr.tilt_rate(read.ry, tilt) * STEP_S, play, 5.0),
        "left_angle_deg": spread(err),
        "left_angle_off_ahead_deg": spread(err[off > 20]),
        "side_runs": score_side_runs(inputs, true, float(t[0])),
        "off_ahead_s": round(float((off > 20).sum()) * STEP_S, 1),
        "batches": gap_table(gaps),
        "sure_batches": gap_table([g for g, s in zip(gaps, sure) if s]),
        "drift": score_drift(true, read, play, tilt),
        "each_batch": [
            [round(float(clock[a]), 1), round(float(clock[b - 1]), 1), *(round(v, 2) for v in g), bool(s)]
            for (a, b), g, s in zip(spans, gaps, sure)
        ],
    }


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--frames-dir", required=True)
    p.add_argument("--tsv", required=True)
    p.add_argument("--cache", required=True, help="matches .npz, made when missing")
    p.add_argument("--old", action="store_true", help="score video_odometry.py's estimate instead")
    p.add_argument("--json", help="write every number here")
    args = p.parse_args()
    entries, dropped = fm.recording_frames(args.frames_dir, args.tsv)
    data = fm.load_or_extract(args.cache, entries)
    if args.old:
        traj = vo.estimate_trajectory(vo.iter_frames_from_dir(entries))
        inputs = old_inputs(traj, data["play"])
    else:
        inputs = ii.infer(data)
    result = score(inputs, args.tsv, data["t"], data["play"])
    result["dropped_frames"] = dropped
    if args.json:
        with open(args.json, "w", encoding="utf-8") as fh:
            json.dump(result, fh, indent=1)
    for key, value in result.items():
        if key != "each_batch":
            print(key, {k: v for k, v in value.items() if k != "each"} if isinstance(value, dict) else value)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
