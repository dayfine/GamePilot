#!/usr/bin/env python3
"""A small map file for finding where a picture was taken, and the reader that uses it.

    python3 dev/sv/place_map.py --run RUN_DIR --at 12.4 --place 1.5,8.0,-20 --cache DIR --out a.gpmap

builds a map from the pictures of one of our own runs around a moment (scene_points.py) and
keeps of it what a reader needs: the points and one descriptor for each.

File, little-endian: b"GPMAP001"; uint32 number of points n; float32 right, ahead, turn and
tilt of the reference picture (`Stand`); n x 3 float32 points; n x 128 uint8 descriptors,
most often seen points first, so that a shorter map is the front of a longer one. Axes and
lengths are those of scene_points.Scene: the reference camera is the origin, level, x right,
y down, z ahead; lengths in run-seconds.
"""

import argparse
import math
import os
import struct
import sys
from typing import NamedTuple, Optional, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import recordings as rc
import scene_points as sp
import video_odometry as vo

MAGIC = b"GPMAP001"
HEADER = struct.Struct("<8sI4f")
DESCRIPTOR = 128

RATIO = 0.85
RANSAC_PIXELS = 8.0
RANSAC_ROUNDS = 2000
# A point's feature is looked for this near where the camera should show it, round by round.
GUIDE_PIXELS = (14.0, 7.0, 4.0)
GUIDE_DISTANCE = 330.0
# A misfit of this share of the round's radius halves a match's weight.
SOFT_SHARE = 0.4
INLIER_PIXELS = 3.0
MIN_MATCHES = 8


class Stand(NamedTuple):
    """Where the player is and which way the camera looks: run-seconds in the route's axes,
    degrees (turn right positive, tilt down positive)."""

    right: float
    ahead: float
    turn: float
    tilt: float


class PlaceMap(NamedTuple):
    stand: Stand  # at the reference picture
    points: np.ndarray  # (n, 3) float32
    des: np.ndarray  # (n, 128) uint8


class Found(NamedTuple):
    cam: np.ndarray  # yaw, tilt (radians), x, y, z in the map's axes
    cov: np.ndarray  # (5, 5) from the matches' scatter; the map's own error is not in it
    inliers: int  # points seen where this camera should see them
    matched: int  # first matches the first camera explained
    rival: int  # most first matches another camera explains among those this one does not
    roll: float  # degrees the first camera was rolled; the game's never is


def compact(scene: sp.Scene, right: float, ahead: float, turn: float) -> PlaceMap:
    """The map of a scene whose reference picture was taken with the player at a known place."""
    n = len(scene.points)
    seen = np.bincount(scene.obs_point, minlength=n)
    des = np.zeros((n, DESCRIPTOR))
    np.add.at(des, scene.obs_point, scene.obs_des)
    order = np.argsort(-seen, kind="stable")
    tilt = math.degrees(scene.cams[scene.ref][1])
    return PlaceMap(
        Stand(right, ahead, turn, tilt),
        scene.points[order].astype(np.float32),
        np.clip(np.rint(des[order] / seen[order, None]), 0, 255).astype(np.uint8),
    )


def to_bytes(place_map: PlaceMap) -> bytes:
    head = HEADER.pack(MAGIC, len(place_map.points), *place_map.stand)
    return head + place_map.points.astype("<f4").tobytes() + place_map.des.astype(np.uint8).tobytes()


def from_bytes(data: bytes) -> PlaceMap:
    if len(data) < HEADER.size or data[: len(MAGIC)] != MAGIC:
        raise ValueError("not a place map")
    _, n, *stand = HEADER.unpack_from(data)
    if len(data) != HEADER.size + n * (12 + DESCRIPTOR):
        raise ValueError(f"a place map of {n} points has another length")
    points = np.frombuffer(data, "<f4", 3 * n, HEADER.size).reshape(n, 3)
    des = np.frombuffer(data, np.uint8, DESCRIPTOR * n, HEADER.size + 12 * n).reshape(n, DESCRIPTOR)
    return PlaceMap(Stand(*stand), points, des)


# ---------------------------------------------------------------- finding the camera


def _first_matches(points_des: np.ndarray, des: np.ndarray) -> np.ndarray:
    """(feature, point) rows whose descriptor is clearly nearer than the second nearest."""
    found = cv2.BFMatcher(cv2.NORM_L2).knnMatch(des, points_des, k=2)
    rows = [(m[0].queryIdx, m[0].trainIdx) for m in found if len(m) == 2 and m[0].distance < RATIO * m[1].distance]
    return np.array(rows, int).reshape(-1, 2)


def _camera_by_ransac(points: np.ndarray, xy: np.ndarray) -> Optional[Tuple[np.ndarray, float, np.ndarray]]:
    """Camera, its roll in degrees and the matches that agree with it."""
    if len(points) < MIN_MATCHES:
        return None
    ok, _, _, agree = cv2.solvePnPRansac(
        points, xy, vo.K_MAT, None, iterationsCount=RANSAC_ROUNDS, reprojectionError=RANSAC_PIXELS,
        confidence=0.999, flags=cv2.SOLVEPNP_AP3P,
    )
    if not ok or agree is None or len(agree) < MIN_MATCHES:
        return None
    agree = agree.ravel()
    # The camera OpenCV returns can have every point behind it; SQPnP keeps them in front.
    ok, turn, shift = cv2.solvePnP(points[agree], xy[agree], vo.K_MAT, None, flags=cv2.SOLVEPNP_SQPNP)
    if not ok:
        return None
    rot = cv2.Rodrigues(turn)[0].T
    ahead = rot[:, 2]
    look = [math.atan2(ahead[0], ahead[2]), math.asin(float(np.clip(ahead[1], -1, 1)))]
    roll = math.degrees(math.asin(float(np.clip(rot[1, 0], -1, 1))))
    return np.concatenate([look, -(rot @ shift).ravel()]), roll, agree


def _matches_near(points: np.ndarray, points_des: np.ndarray, feats: sp.Features, cam: np.ndarray, radius: float) -> np.ndarray:
    """(feature, point) rows, one to one: the most alike feature near where each point should show."""
    uv, z = sp.project(cam, points)
    inside = np.flatnonzero((z > sp.MIN_DEPTH) & (uv > 0).all(1) & (uv < (vo.WORK_W, vo.WORK_H)).all(1))
    p, f = np.nonzero(((uv[inside, None] - feats.xy[None]) ** 2).sum(2) < radius**2)
    unlike = np.linalg.norm(points_des[inside[p]] - feats.des[f], axis=1)
    order = np.lexsort((f, unlike, p))
    order = order[np.unique(p[order], return_index=True)[1]]
    order = order[unlike[order] < GUIDE_DISTANCE]
    order = order[np.lexsort((p[order], unlike[order], f[order]))]
    order = order[np.unique(f[order], return_index=True)[1]]
    return np.column_stack([f[order], inside[p[order]]])


def _fit(points: np.ndarray, xy: np.ndarray, cam: np.ndarray, soft: float) -> Tuple[np.ndarray, np.ndarray]:
    """The camera that never rolls nearest `cam` that fits the matches, and its covariance."""
    one, each, free = np.zeros(len(points), int), np.arange(len(points)), np.zeros((1, 5))

    def look(c):
        res, jac, _ = sp._blocks(sp.Problem(one, each, xy, free, free), c[None], points)
        off = (res**2).sum(1)
        weight = 1.0 / (1.0 + off / soft**2)
        info = np.einsum("n,nki,nkj->ij", weight, jac, jac)
        return np.log1p(off / soft**2).sum(), info, np.einsum("n,nki,nk->i", weight, jac, res), (weight * off).sum()

    (cost, info, slope, scatter), damp = look(cam), 1e-3
    for _ in range(50):
        moved = cam - np.linalg.solve(info + damp * np.diag(np.diag(info)) + 1e-9 * np.eye(5), slope)
        new = look(moved)
        if new[0] < cost:
            done = cost - new[0] < 1e-4
            cam, (cost, info, slope, scatter), damp = moved, new, max(damp / 10, 1e-9)
            if done:
                break
        else:
            damp *= 10
            if damp > 1e6:
                break
    return cam, np.linalg.inv(info + 1e-9 * np.eye(5)) * scatter / max(1, 2 * len(points) - 5)


def _misfit(points: np.ndarray, xy: np.ndarray, cam: np.ndarray) -> np.ndarray:
    uv, z = sp.project(cam, points)
    return np.where(z > sp.MIN_DEPTH, np.linalg.norm(uv - xy, axis=1), np.inf)


def find_camera(place_map: PlaceMap, feats: sp.Features) -> Optional[Found]:
    """The camera that took `feats`, or None when the picture shows too little of the map.

    A wrong camera can be found: `inliers`, `rival` and `roll` tell it.
    """
    points, points_des = place_map.points.astype(float), place_map.des.astype(np.float32)
    if len(points) < 2 or len(feats.xy) < MIN_MATCHES:
        return None
    first = _first_matches(points_des, feats.des)
    start = _camera_by_ransac(points[first[:, 1]], feats.xy[first[:, 0]])
    if start is None:
        return None
    cam, roll, agree = start
    for radius in GUIDE_PIXELS:
        pairs = _matches_near(points, points_des, feats, cam, radius)
        if len(pairs) < MIN_MATCHES:
            return None
        cam, cov = _fit(points[pairs[:, 1]], feats.xy[pairs[:, 0]], cam, SOFT_SHARE * radius)
    inliers = int((_misfit(points[pairs[:, 1]], feats.xy[pairs[:, 0]], cam) < INLIER_PIXELS).sum())
    rest = first[_misfit(points[first[:, 1]], feats.xy[first[:, 0]], cam) > GUIDE_PIXELS[0]]
    other = _camera_by_ransac(points[rest[:, 1]], feats.xy[rest[:, 0]])
    return Found(cam, cov, inliers, len(agree), len(other[2]) if other else 0, roll)


def stand_of(place_map: PlaceMap, cam: np.ndarray) -> Stand:
    """Where the player is and looks, in the route's axes, for a camera found in the map."""
    here = place_map.stand
    reference = np.array([0.0, math.radians(here.tilt), 0.0, 0.0, 0.0])
    x, _, z = sp.player_at(cam) - sp.player_at(reference)
    a = math.radians(here.turn)
    turn = (here.turn + math.degrees(cam[0]) + 180.0) % 360.0 - 180.0
    return Stand(
        here.right + x * math.cos(a) + z * math.sin(a),
        here.ahead - x * math.sin(a) + z * math.cos(a),
        turn,
        math.degrees(cam[1]),
    )


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--run", required=True, help="console run folder with its frames")
    p.add_argument("--at", type=float, required=True, help="the reference picture's time on the run's clock, s")
    p.add_argument("--place", required=True, help="right,ahead,turn of the player there")
    p.add_argument("--cache", required=True, help="folder for features and scenes")
    p.add_argument("--out", required=True)
    args = p.parse_args()
    run = rc.console_run(args.run.rstrip("/"), args.cache)
    scene = run.scene(run.nearest(args.at))
    if scene is None:
        print("the pictures around that moment give no map", file=sys.stderr)
        return 2
    place_map = compact(scene, *(float(v) for v in args.place.split(",")))
    data = to_bytes(place_map)
    with open(args.out, "wb") as fh:
        fh.write(data)
    print(f"{len(place_map.points)} points, {len(data)} bytes, tilt known to {scene.tilt_sd:.1f} deg")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
