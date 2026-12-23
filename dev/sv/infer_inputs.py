#!/usr/bin/env python3
"""Infer the player's stick inputs from the frames of a playthrough.

Point matches (frame_matches.py) give the camera's motion between nearby frames
(camera_motion.py). Here those motions are joined into one yaw and tilt over time, the
camera's own circle around the player is taken out of its movement to leave the walk, and
both are turned back into sticks with the measured camera response (camera_response.py).

Every step between two frames has a confidence for each stick. A step whose stick could
not be read keeps no value (nan) and is flagged; nothing is filled in.
"""

import argparse
import csv
import json
import math
import os
import sys
from typing import Dict, List, NamedTuple, Sequence, Tuple

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_motion as cm
import camera_response as cr
import frame_matches as fm
import video_odometry as vo

LOW_CONFIDENCE = 0.5
MIN_SUPPORT = 20
# Below this a turn is not reported at all.
UNREAD_CONFIDENCE = 0.2
MIN_SUPPORT_SHARE = 0.35
GOOD_SUPPORT = 80
# A camera slower than this is standing still, degrees per second.
STILL_RATE = 3.0
# A turn this many times faster than the stick can make was not made by the stick.
TOO_FAST = 1.2
# Camera position relative to the player's pivot, by tilt, in units of its distance at 20
# degrees down, and the run speed in the same units per second.
ARM_TILT = np.array([-10.0, 2.0, 12.0, 20.0, 30.0, 43.0])
ARM_BACK = np.array([0.84, 0.94, 0.96, 1.0, 1.11, 1.33])
ARM_UP = np.array([-0.31, -0.05, 0.08, 0.24, 0.55, 1.10])
RUN_SPEED = 1.28
# Movement of the picture beyond this, in pixels, means the player walks.
WALK_PARALLAX = (0.35, 1.3)  # base, per second between the two frames
VOTE_WINDOW_S = 0.3
# Error of a turn read from all pairs together, and the least error of any turn, degrees.
JOINED_SD = 0.3
LEAST_TURN_SD = 0.05
SIDE_DOUBT = 1.0
# The player gathers and loses speed this much later than the camera answers its stick.
WALK_LAG_S = 0.1


class PairTable(NamedTuple):
    """One row per matched frame pair."""

    yaw: np.ndarray
    tilt1: np.ndarray
    tilt2: np.ndarray
    yaw_sd: np.ndarray
    tilt_sd: np.ndarray
    tilt1_sd: np.ndarray
    support: np.ndarray
    matches: np.ndarray


class Inputs(NamedTuple):
    """Stick inputs per step between frames, at the time the stick was held."""

    start: np.ndarray
    end: np.ndarray
    left_x: np.ndarray
    left_y: np.ndarray
    right_x: np.ndarray
    right_y: np.ndarray
    left_confidence: np.ndarray
    right_confidence: np.ndarray
    gameplay: np.ndarray
    yaw: np.ndarray  # camera yaw at the end of the step
    tilt: np.ndarray


def solve_pairs(data: Dict[str, np.ndarray]) -> PairTable:
    rows = []
    t, start = data["t"], data["start"]
    for k, (i, j) in enumerate(data["pairs"]):
        m = cm.solve_pair(data["pts"][start[k] : start[k + 1]], fm.USUAL_TILT_DEG, float(t[j] - t[i]))
        if m is None or not math.isfinite(m.yaw):
            rows.append((0.0, 0.0, 0.0, 99.0, 99.0, 99.0, 0, 0))
        else:
            rows.append((m.yaw, m.tilt1, m.tilt2, m.yaw_sd, m.tilt_sd, m.tilt1_sd, m.inliers, m.matches))
    return PairTable(*np.array(rows, float).reshape(-1, 8).T)


def join_steps(
    n: int,
    pairs: np.ndarray,
    delta: np.ndarray,
    sd: np.ndarray,
    usable: np.ndarray,
    level: np.ndarray,
    level_sd: np.ndarray,
) -> Tuple[np.ndarray, np.ndarray]:
    """Angle at every frame from differences between pairs of them, and each pair's misfit.

    `level` and `level_sd` are what is known of the angle itself. A pair that disagrees
    with the others loses its say.
    """
    i, j = pairs[:, 0], pairs[:, 1]
    base = np.where(usable, 1.0 / sd**2, 0.0)
    miss = np.zeros(len(pairs))
    x = np.zeros(n)
    q = np.arange(n - 1)
    for _ in range(12):
        w = base / (1.0 + (miss / (3.0 * sd)) ** 2)
        h = np.zeros((n, n))
        g = level / level_sd**2
        h[np.arange(n), np.arange(n)] = 1.0 / level_sd**2
        for a, b, s in ((i, i, 1), (j, j, 1), (i, j, -1), (j, i, -1)):
            np.add.at(h, (a, b), s * w)
        np.add.at(g, j, w * delta)
        np.add.at(g, i, -w * delta)
        loose = 1.0 / 15.0**2  # holds frames that no pair ties together
        for a, b, s in ((q, q, 1), (q + 1, q + 1, 1), (q, q + 1, -1), (q + 1, q, -1)):
            h[a, b] += s * loose
        x = np.linalg.solve(h, g)
        miss = x[j] - x[i] - delta
    return x, miss


def camera_angles(
    data: Dict[str, np.ndarray], table: PairTable
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Yaw and tilt at every frame, and the confidence of each step between frames."""
    n, pairs, t = len(data["t"]), data["pairs"], data["t"]
    share = table.support / np.maximum(table.matches, 1)
    usable = (table.support >= MIN_SUPPORT) & (share > MIN_SUPPORT_SHARE)
    doubt = np.sqrt(np.maximum(1.0, GOOD_SUPPORT / np.maximum(table.support, 1)))
    floor = np.hypot(0.25, 0.02 * np.abs(table.yaw))
    level, level_sd = np.zeros(n), np.full(n, 1e3)
    yaw, yaw_miss = join_steps(n, pairs, table.yaw, np.hypot(table.yaw_sd, floor) * doubt, usable, level, level_sd)
    info = np.full(n, 1.0 / 40.0**2)
    total = np.full(n, fm.USUAL_TILT_DEG / 40.0**2)
    sure = usable & (table.support > 40) & (table.tilt1_sd < 6)
    w = np.where(sure, 1.0 / np.hypot(table.tilt1_sd, 10.0) ** 2, 0.0)
    np.add.at(info, pairs[:, 0], w)
    np.add.at(total, pairs[:, 0], w * table.tilt1)
    dtilt = table.tilt2 - table.tilt1
    tilt, tilt_miss = join_steps(
        n, pairs, dtilt, np.hypot(table.tilt_sd, 0.3) * doubt, usable, total / info, 1.0 / np.sqrt(info)
    )
    # A turn read from many matches that its neighbours agree with is trusted. How far a
    # pair misses is judged against a floor plus a share of the turn.
    size = np.hypot(table.yaw, dtilt)
    agree = np.exp(-((np.hypot(yaw_miss, tilt_miss) / (2.0 + 0.15 * size)) ** 2))
    trust = np.where(usable, np.minimum(1.0, table.support / GOOD_SUPPORT) ** 0.5 * agree, 0.0)
    confidence = np.zeros(n)
    for k, (i, j) in enumerate(pairs):
        discount = 1.0 if j - i == 1 else 0.8
        confidence[i + 1 : j + 1] = np.maximum(confidence[i + 1 : j + 1], discount * trust[k])
    # Faster than the stick can turn it: the camera was moved by the game, or misread.
    dt = np.diff(t, prepend=t[0] - 1.0)
    confidence[np.abs(np.diff(yaw, prepend=yaw[0])) / dt > TOO_FAST * cr.FULL_YAW_RATE] *= 0.3
    return yaw, tilt, confidence


def arm_move(yaw: float, tilt1: float, tilt2: float) -> np.ndarray:
    """Camera movement when it turns around a player who stands still."""
    b1, b2 = np.interp((tilt1, tilt2), ARM_TILT, ARM_BACK)
    u1, u2 = np.interp((tilt1, tilt2), ARM_TILT, ARM_UP)
    a = math.radians(yaw)
    return np.array([-b2 * math.sin(a), -(u2 - u1), b1 - b2 * math.cos(a)])


HEADINGS = np.radians(np.arange(-180, 180, 4.0))


class WalkVote(NamedTuple):
    walking: float  # -1 standing .. 1 walking
    angle: float  # of the left stick, radians from straight ahead, right positive
    weight: float  # of the angle


def walk_vote(cand: cm.Candidate, travel_sd: float, yaw: float, tilt1: float, tilt2: float, dt: float) -> WalkVote:
    """What one pair of frames says about the left stick, once its turn is known."""
    strength = min(1.0, cand.support / GOOD_SUPPORT)
    turn = math.hypot(yaw, tilt2 - tilt1)
    mid = math.radians(yaw / 2.0)
    base, per_s = WALK_PARALLAX
    limit = base + per_s * dt
    if turn < 1.0:
        angle = math.atan2(cand.travel[0], cand.travel[2])
        flat = math.hypot(cand.travel[0], cand.travel[2])  # near 0 in a fall
        walking = float(np.clip((cand.parallax * flat - limit) / (0.5 * limit), -1.0, 1.0))
        return WalkVote(walking * strength, angle - mid, strength * flat / (1.0 + (travel_sd / 5.0) ** 2))
    arm = arm_move(yaw, tilt1, tilt2)
    step = RUN_SPEED * dt
    walks = arm[None] + step * np.stack([np.sin(HEADINGS), 0 * HEADINGS, np.cos(HEADINGS)], 1)
    size = np.linalg.norm(walks, axis=1)
    fit = (walks @ cand.travel) / np.maximum(size, 1e-6)
    k = int(np.argmax(fit))
    alone = float(arm @ cand.travel) / max(float(np.linalg.norm(arm)), 1e-6)
    off_alone = math.degrees(math.acos(max(-1.0, min(1.0, alone))))
    off_walk = math.degrees(math.acos(max(-1.0, min(1.0, float(fit[k])))))
    walking = float(np.clip((off_alone - off_walk - 12.0) / 12.0, -1.0, 1.0))
    # The walk shows only as far as it outweighs the camera's circle.
    share = step / (step + float(np.linalg.norm(arm)))
    return WalkVote(
        0.6 * walking * strength,
        float(HEADINGS[k]) - mid,
        0.5 * strength * share * math.exp(-((off_walk / 15.0) ** 2)) / (1.0 + (travel_sd / 5.0) ** 2),
    )


def side_doubt(a: np.ndarray, b: np.ndarray, turn: float, turn_sd: float, tilt1: float, tilt2: float) -> float:
    """Degrees by which the walk direction swings when the turn is off by its own error.

    Far things hardly move for a walk, so a wrong turn of a few tenths of a degree there
    changes a run ahead into a run to the side.
    """
    sides = [cm.solve_travel(a, b, turn + s * turn_sd, tilt1, tilt2)[0].travel for s in (-1.0, 1.0)]
    left, right = (math.atan2(t[0], t[2]) for t in sides)
    return abs(vo.wrap_deg(math.degrees(right - left))) / 2.0


def walk_votes(
    data: Dict[str, np.ndarray], table: PairTable, yaw: np.ndarray, tilt: np.ndarray
) -> List[WalkVote]:
    """A vote per pair. A pair that agrees with the joined angles refines them with its own
    turn, each weighed by its error: a walk moves the picture so little that a fifth of a
    degree can reverse it."""
    votes = []
    for k, (i, j) in enumerate(data["pairs"]):
        m = data["pts"][data["start"][k] : data["start"][k + 1]].astype(np.float64)
        m = cm.steady_matches(m, float(data["t"][j] - data["t"][i]))
        if len(m) < cm.MIN_MATCHES:
            votes.append(WalkVote(0.0, 0.0, 0.0))
            continue
        a, b = cm.level_rays(m[:, :2]), cm.level_rays(m[:, 2:])
        turn, turn_sd, tilt1, tilt2 = float(yaw[j] - yaw[i]), JOINED_SD, float(tilt[i]), float(tilt[j])
        own = float(table.tilt2[k] - table.tilt1[k])
        if table.support[k] >= MIN_SUPPORT and math.hypot(table.yaw[k] - turn, own - (tilt2 - tilt1)) < 1.0:
            say = JOINED_SD**2 / (JOINED_SD**2 + float(table.yaw_sd[k]) ** 2)
            turn += say * (float(table.yaw[k]) - turn)
            turn_sd = JOINED_SD * math.sqrt(1.0 - say)
            say = JOINED_SD**2 / (JOINED_SD**2 + float(table.tilt_sd[k]) ** 2)
            tilt2 += say * (tilt1 + own - tilt2)
        cand, sd = cm.solve_travel(a, b, turn, tilt1, tilt2)
        sd = math.hypot(sd, SIDE_DOUBT * side_doubt(a, b, turn, max(turn_sd, LEAST_TURN_SD), tilt1, tilt2))
        votes.append(walk_vote(cand, sd, turn, tilt1, tilt2, float(data["t"][j] - data["t"][i])))
    return votes


def left_stick(
    data: Dict[str, np.ndarray], votes: Sequence[WalkVote]
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """(x, y, confidence) of the left stick for the step ending at each frame."""
    t, pairs = data["t"], data["pairs"]
    n = len(t)
    walking = np.array([v.walking for v in votes])
    angle = np.array([v.angle for v in votes])
    weight = np.array([v.weight for v in votes])
    span = t[pairs[:, 1]] - t[pairs[:, 0]]
    mid = (t[pairs[:, 1]] + t[pairs[:, 0]]) / 2
    x, y, conf = np.full(n, np.nan), np.full(n, np.nan), np.zeros(n)
    for k in range(1, n):
        at = (t[k] + t[k - 1]) / 2
        near = np.abs(mid - at) <= span / 2 + 0.01
        if not near.any():
            continue
        # Short pairs place starts and stops; long ones see slow movement better.
        w = near / np.maximum(span, 0.05)
        vote = float((walking * w).sum() / w.sum())
        if vote <= 0:
            x[k], y[k], conf[k] = 0.0, 0.0, min(1.0, 2.0 * abs(vote))
            continue
        w = weight * np.exp(-(((mid - at) / VOTE_WINDOW_S) ** 2)) * (np.abs(mid - at) < 3 * VOTE_WINDOW_S)
        w = w * (walking > 0)
        if w.sum() < 0.02:
            conf[k] = 0.0
            continue
        best = heaviest_angle(angle, w)
        x[k], y[k] = math.sin(best), math.cos(best)
        agree = float((w * (np.cos(angle - best) > math.cos(math.radians(15)))).sum() / w.sum())
        conf[k] = min(1.0, 2.0 * vote) * agree * min(1.0, float(w.sum()) / 0.3)
    return x, y, conf


def heaviest_angle(angle: np.ndarray, w: np.ndarray) -> float:
    """Weighted median direction around the best supported one."""
    on = w > 0
    a, w = angle[on], w[on]
    apart = np.abs(np.angle(np.exp(1j * (a[:, None] - a[None]))))
    return float(a[np.argmin((apart * w[None]).sum(1))])


def infer(data: Dict[str, np.ndarray]) -> Inputs:
    table = solve_pairs(data)
    yaw, tilt, turn_conf = camera_angles(data, table)
    left_x, left_y, left_conf = left_stick(data, walk_votes(data, table, yaw, tilt))
    t, play = data["t"], data["play"]
    dt = np.diff(t)
    later = np.clip(np.searchsorted(t, (t[1:] + t[:-1]) / 2 + WALK_LAG_S), 1, len(t) - 1)
    later = np.concatenate([[0], np.where(play[later], later, np.arange(1, len(t)))])
    left_x, left_y, left_conf = left_x[later], left_y[later], left_conf[later]
    yaw_rate, tilt_rate = np.diff(yaw) / dt, np.diff(tilt) / dt
    yaw_rate[np.abs(yaw_rate) < STILL_RATE] = 0.0
    tilt_rate[np.abs(tilt_rate) < STILL_RATE] = 0.0
    right_x = cr.right_x_for(yaw_rate)
    right_y = cr.right_y_for(tilt_rate, (tilt[1:] + tilt[:-1]) / 2)
    on = play[1:] & play[:-1]
    turn_conf = np.where(on, turn_conf[1:], 0.0)
    left_conf = np.where(on, left_conf[1:], 0.0)
    unread = turn_conf < UNREAD_CONFIDENCE
    right_x[unread], right_y[unread] = np.nan, np.nan
    left_x, left_y = np.where(on, left_x[1:], np.nan), np.where(on, left_y[1:], np.nan)
    lag = cr.PICTURE_LAG_S
    return Inputs(
        t[:-1] - lag, t[1:] - lag, left_x, left_y, right_x, right_y, left_conf, turn_conf, on, yaw[1:], tilt[1:]
    )


def segments(inputs: Inputs) -> List[Dict]:
    """Runs of steps holding a stick the same way, each stick on its own."""
    out: List[Dict] = []
    for stick, xs, ys, conf in (
        ("left", inputs.left_x, inputs.left_y, inputs.left_confidence),
        ("right", inputs.right_x, inputs.right_y, inputs.right_confidence),
    ):

        def kind(k: int) -> str:
            if not inputs.gameplay[k]:
                return "no_gameplay"
            if math.isnan(xs[k]):
                return "unknown"
            return "held" if math.hypot(xs[k], ys[k]) > 0.05 else "centred"

        def joins(first: int, k: int) -> bool:
            if kind(first) != kind(k) or (conf[k] < LOW_CONFIDENCE) != (conf[first] < LOW_CONFIDENCE):
                return False
            if kind(k) != "held":
                return True
            mx, my = np.mean(xs[first:k]), np.mean(ys[first:k])
            if stick == "right":
                return mx * xs[k] + my * ys[k] > 0
            return abs(vo.wrap_deg(math.degrees(math.atan2(xs[k], ys[k]) - math.atan2(mx, my)))) < 10

        first = 0
        for k in range(1, len(xs) + 1):
            if k < len(xs) and joins(first, k):
                continue
            what = kind(first)
            held = what == "held"
            w = inputs.end[first:k] - inputs.start[first:k]
            c = float(np.average(conf[first:k], weights=w))
            out.append(
                {
                    "stick": stick,
                    "start_s": round(float(inputs.start[first]), 3),
                    "end_s": round(float(inputs.end[k - 1]), 3),
                    "state": what,
                    "x": round(float(np.average(xs[first:k], weights=w)), 3) if held else (0.0 if what == "centred" else None),
                    "y": round(float(np.average(ys[first:k], weights=w)), 3) if held else (0.0 if what == "centred" else None),
                    "confidence": round(c, 2),
                    "low_confidence": bool(c < LOW_CONFIDENCE),
                }
            )
            first = k
    return out


def write_signal(path: str, inputs: Inputs) -> None:
    with open(path, "w", newline="", encoding="utf-8") as fh:
        out = csv.writer(fh, delimiter="\t", lineterminator="\n")
        out.writerow(
            "start_s end_s left_x left_y left_confidence right_x right_y right_confidence "
            "gameplay low_confidence camera_yaw_deg camera_tilt_deg".split()
        )
        for row in zip(*inputs):
            s, e, lx, ly, rx, ry, lc, rc, play, yaw, tilt = row
            low = play and (lc < LOW_CONFIDENCE or rc < LOW_CONFIDENCE)
            cells = [f"{v:.3f}" if math.isfinite(v) else "" for v in (s, e, lx, ly, lc, rx, ry, rc)]
            out.writerow(cells + [int(play), int(low), f"{yaw:.2f}", f"{tilt:.2f}"])


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--frames-dir", required=True)
    p.add_argument("--fps", type=float, help="frame rate, for frames numbered 1, 2, 3...")
    p.add_argument("--cache", required=True, help="matches .npz, made when missing")
    p.add_argument("--out", required=True, help="writes OUT.tsv (per frame) and OUT.segments.json")
    args = p.parse_args()
    entries = vo.parse_frame_entries(args.frames_dir, fps=args.fps) if args.fps else vo.parse_frame_entries(args.frames_dir)
    inputs = infer(fm.load_or_extract(args.cache, entries))
    write_signal(args.out + ".tsv", inputs)
    segs = segments(inputs)
    with open(args.out + ".segments.json", "w", encoding="utf-8") as fh:
        json.dump(segs, fh, indent=1)
    dt = inputs.end - inputs.start
    on = inputs.gameplay
    low = on & ((inputs.left_confidence < LOW_CONFIDENCE) | (inputs.right_confidence < LOW_CONFIDENCE))
    print(f"gameplay={dt[on].sum():.1f}s low_confidence={dt[low].sum():.1f}s segments={len(segs)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
