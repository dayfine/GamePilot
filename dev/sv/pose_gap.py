#!/usr/bin/env python3
"""How far a game frame is from a video frame of nearly the same place, in 3D.

    python3 dev/sv/pose_gap.py --game shot.jpg --video-dir frames --fps 5 --video-frame 92

The video frames around the wanted one give a small 3D map of the scenery at real scale
(scene_points.py: the scale is the player's own running speed). The game frame's camera is
then found from the map's points it shows, and the player from the camera, which stays at a
known place behind the player. Two pictures alone would give the direction of the gap but
not its length.

The gap is what the player still has to do to stand and look as in the video frame, seen
from the video frame's camera: ahead, right and up in run-seconds (the distance run in one
second), and the camera's turn (right positive) and tilt (down positive) in degrees. When
the frames do not settle it, the answer is "cannot tell" with the reason.
"""

import argparse
import json
import math
import os
import sys
from typing import List, NamedTuple, Optional, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import recordings as rc
import scene_points as sp
import video_odometry as vo

# Rough: the avatar is about 0.22 run-seconds tall and taken to be 1.45 m.
METRES_PER_RUN_SECOND = 6.5
RATIO = 0.85
# Cameras tried, run-seconds and degrees around the video frame's camera.
SEARCH_REACH = 4.0
SEARCH_STEP = 0.4
SEARCH_UP = (-0.5, -0.2, 0.1, 0.4)
SEARCH_YAW = 60.0
SEARCH_TILT = (-20.0, 55.0)
VOTE_BIN_DEG = 1.5
SEARCH_KEEP = 25
REFINE_KEEP = 6
GUIDE_PIXELS = (14.0, 7.0, 4.0)
GUIDE_DISTANCE = 330.0
MIN_INLIERS = 25
MAX_RIVAL_SHARE = 0.6
MAX_POSITION_SD = 0.25
MAX_ANGLE_SD = 1.5
# Error of the camera's place behind the player, run-seconds per degree of tilt apart.
RIG_SD_PER_DEG = 0.004
NEAR_POSE = 0.7  # run-seconds; answers closer than this are the same answer
# Fits with this share of the best one's points are as good as the best.
EQUAL_SHARE = 0.9
# How far the ground may leave the slope the recording ran on: at once, and per run-second.
GROUND_SD = (0.05, 0.2)
NEAR_ANGLE_DEG = 4.0
# With one map the error is about twice what the points say (measured against the second map).
ONE_MAP_SD = 2.0
MAX_MAPS_APART = 0.4  # run-seconds
MAX_MAPS_APART_DEG = 3.0


class CameraFix(NamedTuple):
    cam: np.ndarray  # yaw, tilt (radians), x, y, z in the scene
    cov: np.ndarray  # (5, 5)
    inliers: int
    rival: int  # inliers of the best clearly different camera
    points: np.ndarray  # scene points seen
    xy: np.ndarray  # where, pixels


class Gap(NamedTuple):
    ok: bool
    reason: str  # why it cannot tell
    ahead: float
    right: float
    up: float
    turn: float
    tilt: float
    position_sd: np.ndarray  # ahead, right, up
    turn_sd: float
    tilt_sd: float
    confidence: float  # 0..1
    inliers: int
    fix: Optional[CameraFix]


def cannot_tell(reason: str, fix: Optional[CameraFix] = None) -> Gap:
    n = math.nan
    return Gap(False, reason, n, n, n, n, n, np.full(3, n), n, n, 0.0, fix.inliers if fix else 0, fix)


class PointIndex:
    """A scene's points prepared for finding cameras."""

    def __init__(self, scene: sp.Scene):
        self.scene = scene
        order = np.argsort(scene.obs_point, kind="stable")
        self.des = scene.obs_des[order]
        self.point = scene.obs_point[order]
        self.cam = scene.obs_cam[order]
        self.first = np.searchsorted(self.point, np.arange(len(scene.points)))
        prob = sp.Problem(self.cam, self.point, scene.obs_xy[order], scene.cams, np.zeros_like(scene.cams))
        _, _, jp = sp._blocks(prob, scene.cams, scene.points)
        info = np.zeros((len(scene.points), 3, 3))
        np.add.at(info, self.point, jp.transpose(0, 2, 1) @ jp / sp.PIXEL_SIGMA**2)
        self.cov = np.linalg.inv(info + 1e-4 * np.eye(3))  # of each point, cameras given
        path = np.array([sp.player_at(c) for c in scene.cams])
        self.feet = path[scene.ref]
        path = path - self.feet
        side = path[:, [0, 2]]
        # Weak pull to level ground where the run says nothing about the slope.
        self.slope = np.linalg.solve(side.T @ side + 0.5 * np.eye(2), side.T @ path[:, 1])

    def off_ground(self, cam: np.ndarray) -> float:
        """How far the player would be below the ground, in standard errors of the ground."""
        at = sp.player_at(cam) - self.feet
        return float((at[1] - self.slope @ at[[0, 2]]) / (GROUND_SD[0] + GROUND_SD[1] * math.hypot(at[0], at[2])))


def _sightings(index: PointIndex, feats: sp.Features) -> Tuple[np.ndarray, np.ndarray]:
    """(feature, point) candidates by the ratio test, frame by frame of the scene."""
    matcher = cv2.BFMatcher(cv2.NORM_L2)
    pairs = {}
    for c in range(len(index.scene.cams)):
        rows = np.flatnonzero(index.cam == c)
        if len(rows) < 2:
            continue
        for m in matcher.knnMatch(feats.des, index.des[rows], k=2):
            if len(m) == 2 and m[0].distance < RATIO * m[1].distance:
                key = (m[0].queryIdx, int(index.point[rows[m[0].trainIdx]]))
                pairs[key] = min(pairs.get(key, 1e9), m[0].distance)
    if not pairs:
        return np.zeros(0, int), np.zeros(0, int)
    rows = np.array(list(pairs.keys()), int)
    return rows[:, 0], rows[:, 1]


def _search_places(index: PointIndex) -> np.ndarray:
    """Camera places to try: a grid around the reference, on the slope the recording ran."""
    slope = index.slope
    g = np.arange(-SEARCH_REACH, SEARCH_REACH + 0.01, SEARCH_STEP)
    x, z, up = (v.ravel() for v in np.meshgrid(g, g, SEARCH_UP, indexing="ij"))
    return np.column_stack([x, slope[0] * x + slope[1] * z - up, z])


def _vote(places: np.ndarray, points: np.ndarray, xy: np.ndarray, keep: int) -> List[np.ndarray]:
    """The cameras most sightings agree on, best first.

    With the place fixed and no roll, one sighting settles yaw and tilt, so every sighting
    votes once at every place and the right camera stands out even among many wrong ones.
    """
    ray = np.column_stack([(xy[:, 0] - vo.CX) / vo.F_PX, (xy[:, 1] - vo.CY) / vo.F_PX])
    off = points[None] - places[:, None]
    length = np.linalg.norm(off, axis=2)
    size = np.sqrt(1.0 + (ray**2).sum(1))
    sine = size * off[..., 1] / np.maximum(length, 1e-6) / np.sqrt(1.0 + ray[:, 1] ** 2)
    tilt = np.arcsin(np.clip(sine, -1, 1)) - np.arctan(ray[:, 1])
    forward = np.cos(tilt) - ray[:, 1] * np.sin(tilt)
    yaw = np.arctan2(off[..., 0], off[..., 2]) - np.arctan2(ray[:, 0], forward)
    yaw = np.degrees((yaw + np.pi) % (2 * np.pi) - np.pi)
    a = np.floor((yaw + SEARCH_YAW) / VOTE_BIN_DEG).astype(int)
    b = np.floor((np.degrees(tilt) - SEARCH_TILT[0]) / VOTE_BIN_DEG).astype(int)
    na, nb = int(2 * SEARCH_YAW / VOTE_BIN_DEG), int((SEARCH_TILT[1] - SEARCH_TILT[0]) / VOTE_BIN_DEG)
    ok = (a >= 0) & (a < na) & (b >= 0) & (b < nb) & (np.abs(sine) < 1) & (length > sp.MIN_DEPTH)
    cell = (np.arange(len(places))[:, None] * na + a) * nb + b
    votes = np.bincount(cell[ok], minlength=len(places) * na * nb).reshape(len(places), na, nb)
    # A camera near a bin's edge splits its votes: add up squares of two by two bins.
    four = votes[:, :-1, :-1] + votes[:, 1:, :-1] + votes[:, :-1, 1:] + votes[:, 1:, 1:]
    out: List[np.ndarray] = []
    flat = -four.ravel()
    top = np.sort(np.argpartition(flat, min(2000, len(flat) - 1))[:2000])
    for k in top[np.argsort(flat[top], kind="stable")]:
        i, u, v = np.unravel_index(k, four.shape)
        cam = np.concatenate([np.radians([(u + 1) * VOTE_BIN_DEG - SEARCH_YAW, (v + 1) * VOTE_BIN_DEG + SEARCH_TILT[0]]), places[i]])
        if all(np.linalg.norm(cam[2:5] - c[2:5]) > 0.7 or np.abs(cam[:2] - c[:2]).max() > math.radians(3.5) for c in out):
            out.append(cam)
            if len(out) == keep:
                break
    return out


def _fit(index: PointIndex, cam: np.ndarray, point: np.ndarray, xy: np.ndarray, soft: float):
    """Robust fit of one camera; each point counts by how well its own place is known, and
    the player should stand on the ground."""
    pts, cov_p = index.scene.points[point], index.cov[point]
    zeros = np.zeros(len(point), int)
    none = np.zeros((1, 5))

    def look(c):
        res, jc, jp = sp._blocks(sp.Problem(zeros, np.arange(len(point)), xy, none, none), c[None], pts)
        s = jp @ cov_p @ jp.transpose(0, 2, 1) + (sp.PIXEL_SIGMA**2 + soft**2) * np.eye(2)
        w = np.linalg.inv(s)
        d = np.einsum("ni,nij,nj->n", res, w, res)
        return res, jc, w, d

    def ground(c):
        off = index.off_ground(c)
        return off, np.array([(index.off_ground(c + e) - off) / 1e-5 for e in 1e-5 * np.eye(5)])

    def total(c, d):
        return np.log1p(d / 4.0).sum() + 0.25 * index.off_ground(c) ** 2

    res, jc, w, d = look(cam)
    cost, lam = total(cam, d), 1e-3
    for _ in range(25):
        robust = 1.0 / (1.0 + d / 4.0)
        h = np.einsum("n,nki,nkl,nlj->ij", robust, jc, w, jc)
        g = np.einsum("n,nki,nkl,nl->i", robust, jc, w, res)
        off, slope = ground(cam)
        h, g = h + np.outer(slope, slope), g + slope * off
        step = -np.linalg.solve(h + lam * np.diag(np.diag(h)) + 1e-9 * np.eye(5), g)
        new = look(cam + step)
        cost2 = total(cam + step, new[3])
        if cost2 < cost:
            done = cost - cost2 < 1e-4
            cam, cost, lam = cam + step, cost2, max(lam / 10, 1e-9)
            res, jc, w, d = new
            if done:
                break
        else:
            lam *= 10
            if lam > 1e6:
                break
    robust = 1.0 / (1.0 + d / 4.0)
    slope = ground(cam)[1]
    h = np.einsum("n,nki,nkl,nlj->ij", robust, jc, w, jc) + np.outer(slope, slope)
    return cam, np.linalg.inv(h + 1e-9 * np.eye(5)), d


def _guided(index: PointIndex, feats: sp.Features, cam: np.ndarray, radius: float) -> Tuple[np.ndarray, np.ndarray]:
    """The feature that looks like each point near where the camera should see it."""
    uv, z = sp.project(cam, index.scene.points)
    inside = np.flatnonzero((z > sp.MIN_DEPTH) & (np.abs(uv[:, 0] - vo.CX) < 325) & (np.abs(uv[:, 1] - vo.CY) < 185))
    apart = ((uv[inside, None] - feats.xy[None]) ** 2).sum(2)
    p, f = np.nonzero(apart < radius**2)
    if len(p) == 0:
        return np.zeros(0, int), np.zeros(0, int)
    # One row per feature near a point and per sighting of that point.
    first = index.first[inside[p]]
    count = np.append(index.first[1:], len(index.point))[inside[p]] - first
    pair = np.repeat(np.arange(len(p)), count)
    seen = first[pair] + np.arange(len(pair)) - np.repeat(np.cumsum(count) - count, count)
    like = np.linalg.norm(index.des[seen] - feats.des[f[pair]], axis=1)
    dist = np.minimum.reduceat(like, np.cumsum(count) - count)
    # The most alike feature for each point, then the most alike point for each feature.
    order = np.lexsort((f, dist, p))
    order = order[np.unique(p[order], return_index=True)[1]]
    order = order[dist[order] < GUIDE_DISTANCE]
    order = order[np.lexsort((p[order], dist[order], f[order]))]
    order = order[np.unique(f[order], return_index=True)[1]]
    return f[order], inside[p[order]]


def _different(a: np.ndarray, b: np.ndarray) -> bool:
    angle = math.degrees(max(abs(a[0] - b[0]), abs(a[1] - b[1])))
    return float(np.linalg.norm(a[2:5] - b[2:5])) > NEAR_POSE or angle > NEAR_ANGLE_DEG


def find_camera(index: PointIndex, feats: sp.Features) -> Optional[CameraFix]:
    """The camera that took `feats`, or None when no camera explains them."""
    if len(feats.xy) < 8:
        return None
    feature, point = _sightings(index, feats)
    if len(point) < 8:
        return None
    pts, xy = index.scene.points[point], feats.xy[feature]
    tried = []
    for start in _vote(_search_places(index), pts, xy, SEARCH_KEEP):
        cam = start
        for soft in (12.0, 4.0):
            uv, z = sp.project(cam, pts)
            near = (np.linalg.norm(uv - xy, axis=1) < 5 * soft) & (z > sp.MIN_DEPTH)
            if near.sum() < 6:
                break
            cam, _, _ = _fit(index, cam, point[near], xy[near], soft)
        uv, z = sp.project(cam, pts)
        close = (np.linalg.norm(uv - xy, axis=1) < 5.0) & (z > sp.MIN_DEPTH)
        tried.append((len(np.unique(feature[close])), cam))
    tried.sort(key=lambda r: -r[0])
    fits = []
    for _, cam in tried[:REFINE_KEEP]:
        for radius in GUIDE_PIXELS:
            f, p = _guided(index, feats, cam, radius)
            if len(f) < 8:
                break
            cam, cov, d = _fit(index, cam, p, feats.xy[f], radius / 6.0)
        else:
            good = d < 9.0
            fits.append(CameraFix(cam, cov, int(good.sum()), 0, p[good], feats.xy[f[good]]))
    if not fits:
        return None
    fits.sort(key=lambda r: -r.inliers)
    best = fits[0]
    rivals = [r.inliers for r in fits[1:] if _different(best.cam, r.cam)]
    # Far scenery alone leaves a flat valley of places: take its middle, and its width as error.
    equal = np.array([r.cam for r in fits if r.inliers >= EQUAL_SHARE * best.inliers and not _different(best.cam, r.cam)])
    cam = equal.mean(0)
    cov = best.cov + (equal - cam).T @ (equal - cam) / len(equal)
    return best._replace(cam=cam, cov=cov, rival=max(rivals, default=0))


def gap_from_fix(scene: sp.Scene, fix: Optional[CameraFix]) -> Gap:
    if fix is None:
        return cannot_tell("the frames share no scenery")
    if fix.inliers < MIN_INLIERS:
        return cannot_tell(f"only {fix.inliers} shared points", fix)
    if fix.rival > MAX_RIVAL_SHARE * fix.inliers:
        return cannot_tell("two places fit the picture", fix)
    ref = scene.cams[scene.ref]
    move = sp.player_at(ref) - sp.player_at(fix.cam)
    d_yaw = np.array([[1.0, 0, 0, 0, 0], [0, 1.0, 0, 0, 0], [0, 0, 1.0, 0, 0], [0, 0, 0, 1.0, 0], [0, 0, 0, 0, 1.0]])
    jac = np.array([(sp.player_at(fix.cam + 1e-4 * e) - sp.player_at(fix.cam)) / 1e-4 for e in d_yaw]).T
    var = np.diag(jac @ fix.cov @ jac.T).copy()
    tilt_apart = math.degrees(ref[1] - fix.cam[1])
    flat = math.hypot(move[0], move[2])
    var += (scene.scale_sd * move) ** 2 + (RIG_SD_PER_DEG * tilt_apart) ** 2
    var[1] += (math.radians(min(scene.tilt_sd, 5.0)) * flat) ** 2
    sd = np.sqrt(var)[[2, 0, 1]]
    turn_sd, tilt_sd = (math.degrees(math.sqrt(fix.cov[k, k])) for k in (0, 1))
    if sd[:2].max() > MAX_POSITION_SD or max(turn_sd, tilt_sd) > MAX_ANGLE_SD:
        return cannot_tell("the shared points do not pin the position", fix)
    turn = math.degrees((ref[0] - fix.cam[0] + math.pi) % (2 * math.pi) - math.pi)
    confidence = min(1.0, fix.inliers / 100.0) * (1.0 - fix.rival / fix.inliers) * (1.0 - sd[:2].max() / (2 * MAX_POSITION_SD))
    return Gap(True, "", move[2], move[0], -move[1], turn, tilt_apart, sd, turn_sd, tilt_sd, float(confidence), fix.inliers, fix)


def rotated(right: float, ahead: float, turn_deg: float) -> Tuple[float, float]:
    """A movement in one camera's axes, in those of a camera turned right by `turn_deg`."""
    a = math.radians(turn_deg)
    return right * math.cos(a) - ahead * math.sin(a), right * math.sin(a) + ahead * math.cos(a)


def both_ways(gap: Gap, back: Optional[Gap]) -> Gap:
    """The gap, checked against `back`: the same pair the other way round, in a map made from
    the game's own frames. The two maps share nothing, so their disagreement is a real error."""
    if not gap.ok:
        return gap
    if back is None or not back.ok:
        return gap._replace(position_sd=ONE_MAP_SD * gap.position_sd, turn_sd=ONE_MAP_SD * gap.turn_sd,
                            tilt_sd=ONE_MAP_SD * gap.tilt_sd, confidence=0.5 * gap.confidence)
    right, ahead = rotated(back.right, back.ahead, gap.turn)
    one = np.array([gap.ahead, gap.right, gap.up, gap.turn, gap.tilt])
    apart = one + [ahead, right, back.up, back.turn, back.tilt]
    if np.abs(apart[:3]).max() > MAX_MAPS_APART or np.abs(apart[3:]).max() > MAX_MAPS_APART_DEG:
        return cannot_tell(f"the two maps disagree by {np.abs(apart[:3]).max():.2f} s, {np.abs(apart[3:]).max():.1f} deg", gap.fix)
    mean = one - apart / 2
    return gap._replace(
        ahead=mean[0], right=mean[1], up=mean[2], turn=mean[3], tilt=mean[4],
        position_sd=np.hypot(gap.position_sd, apart[:3] / 2),
        turn_sd=math.hypot(gap.turn_sd, apart[3] / 2), tilt_sd=math.hypot(gap.tilt_sd, apart[4] / 2),
        confidence=gap.confidence * (1.0 - np.abs(apart[:3]).max() / (2 * MAX_MAPS_APART)),
    )


def one_way(view: sp.Features, mapped: rc.Recording, frame: int, before_s: float = 2.0, after_s: float = 2.0) -> Gap:
    """Gap from a lone view to frame `frame` (an index) of a recording, in that recording's map."""
    scene = mapped.scene(frame, before_s, after_s)
    if scene is None:
        return cannot_tell("no 3D map from the video around this frame")
    return gap_from_fix(scene, find_camera(PointIndex(scene), view))


def pose_gap(game: sp.Features, video: rc.Recording, frame: int, run: Optional[rc.Recording] = None, run_frame: int = 0) -> Gap:
    """Gap from a game frame to frame `frame` of the video. `run` is the recording the game
    frame is frame `run_frame` of; with it the answer is checked in a second map."""
    back = one_way(video.features(frame), run, run_frame) if run is not None else None
    return both_ways(one_way(game, video, frame), back)


def describe(gap: Gap) -> str:
    if not gap.ok:
        return f"cannot tell: {gap.reason}"
    m = METRES_PER_RUN_SECOND
    parts = [
        f"{name} {v:+.2f} s (+-{sd:.2f}, about {v * m:+.1f} m)"
        for name, v, sd in zip(("ahead", "right", "up"), (gap.ahead, gap.right, gap.up), gap.position_sd)
    ]
    return ", ".join(parts) + f"; turn {gap.turn:+.1f} deg, tilt {gap.tilt:+.1f} deg; confidence {gap.confidence:.2f} ({gap.inliers} points)"


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    game = p.add_mutually_exclusive_group(required=True)
    game.add_argument("--game", help="game frame (any size, 16:9)")
    game.add_argument("--run", help="console run folder: its own frames give a second map to check with")
    p.add_argument("--run-frame", type=int, default=1, help="frame of --run, counted from 1 in time order")
    p.add_argument("--video-dir", required=True, help="video frames frame_00001.jpg on")
    p.add_argument("--fps", type=float, default=5.0)
    p.add_argument("--video-frame", type=int, required=True, help="frame number in its file name")
    p.add_argument("--cache", required=True, help="folder for features and scenes")
    p.add_argument("--json", action="store_true")
    args = p.parse_args()
    video = rc.video(args.video_dir, args.fps, args.cache)
    if args.run:
        run = rc.console_run(args.run.rstrip("/"), args.cache)
        i = args.run_frame - 1
        gap = pose_gap(run.features(i), video, args.video_frame - 1, run, i)
    else:
        bgr = cv2.imread(args.game)
        if bgr is None:
            p.error(f"cannot read {args.game}")
        gap = pose_gap(sp.frame_features(bgr), video, args.video_frame - 1)
    if args.json:
        row = {k: v for k, v in gap._asdict().items() if k != "fix"}
        row["position_sd"] = [float(x) for x in gap.position_sd]
        print(json.dumps({k: (None if isinstance(v, float) and math.isnan(v) else v) for k, v in row.items()}))
    else:
        print(describe(gap))
    return 0 if gap.ok else 2


if __name__ == "__main__":
    raise SystemExit(main())
