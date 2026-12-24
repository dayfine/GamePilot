#!/usr/bin/env python3
"""A small 3D point map of the scenery around one frame of a recording.

Frames within a couple of seconds of each other see the same rocks, grass and trees from
places the player ran between. Matching points across them and solving for all camera
poses and point positions together (bundle adjustment) gives the scene up to one scale.
The scale comes from the player's own running speed, which is constant: lengths are in
run-seconds, the distance the player runs in one second.

World axes of a scene: x right, y down, z ahead of the reference frame's camera, level
with the ground; the reference camera is at the origin. The game camera never rolls, so a
camera is yaw (right positive), tilt (down positive) and position. Angles are degrees at
the interface and radians inside the solver.
"""

import math
import os
import sys
from typing import Dict, List, NamedTuple, Optional, Sequence, Tuple

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_motion as cm
import gameplay_frames as gf
import video_odometry as vo

FEATURES = 2500
# A point's position error in the picture, pixels.
PIXEL_SIGMA = 0.7
START_TILTS_DEG = (4.0, 16.0, 30.0)
# Matches of a pair used for its first guess.
PAIR_POINTS = 250
# Below this median shift, radians, the player hardly moved between two frames.
STILL_PARALLAX = 0.004
# Frames matched with each other, in steps through the window.
MATCH_STEPS = (1, 2, 4, 7)
MIN_TRACK = 3
MIN_SCENE_POINTS = 60
MIN_DEPTH = 0.15
# A picture matched to a scene's points: a match passes below this share of the second best's
# distance; then each point is looked for near where the camera should show it, round by round.
RATIO = 0.85
GUIDE_PIXELS = (14.0, 7.0, 4.0)
GUIDE_DISTANCE = 330.0
# Camera position from the player by tilt, in run-seconds: how far behind, and how far above
# where it is at 14 degrees down. Measured on hand drives, from the
# camera's path while it turned about a player running straight on; good to about 0.04.
RIG_TILT = np.array([-10.0, 2.0, 12.0, 20.0, 30.0, 43.0])
RIG_BACK = np.array([0.52, 0.59, 0.63, 0.68, 0.75, 0.92])
RIG_UP = np.array([-0.28, -0.17, -0.03, 0.10, 0.32, 0.70])
# Steps within this share of each other are one speed; running is the fastest there is.
SAME_SPEED = 0.10
MIN_RUNNING_SHARE = 0.3
CLEAR_RUNNING_SHARE = 0.6  # enough even if some steps look faster, as when the picture jumps
SPEED_STEP_S = 0.5


class Features(NamedTuple):
    xy: np.ndarray  # (N, 2) pixels at 640x360
    des: np.ndarray  # (N, 128)


class Tilt(NamedTuple):
    deg: float
    sd: float


# The camera's tilt when nobody has moved it.
PLAIN_TILT = Tilt(14.0, 5.0)


class Scene(NamedTuple):
    times: np.ndarray  # seconds, one per camera
    cams: np.ndarray  # (C, 5): yaw, tilt (radians), x, y, z in run-seconds
    points: np.ndarray  # (P, 3) in run-seconds
    obs_cam: np.ndarray  # one row per sighting: camera, point, pixel, descriptor
    obs_point: np.ndarray
    obs_xy: np.ndarray
    obs_des: np.ndarray
    ref: int  # index of the reference camera
    speed_spread: float  # scatter of the running steps the scale is taken from
    scale_sd: float  # relative error of the scale from that scatter
    tilt_sd: float  # error of the tilt common to all cameras, degrees


_SIFT = None


def frame_features(bgr: np.ndarray) -> Features:
    """SIFT points on scenery: no player, dialogue, minimap or watermark."""
    global _SIFT
    if _SIFT is None:
        _SIFT = (
            cv2.SIFT_create(nfeatures=FEATURES, contrastThreshold=0.008, edgeThreshold=15),
            cv2.createCLAHE(clipLimit=3.5, tileGridSize=(8, 8)),
            gf.world_mask(),
        )
    sift, clahe, mask = _SIFT
    if bgr.shape[:2] != (vo.WORK_H, vo.WORK_W):
        bgr = cv2.resize(bgr, (vo.WORK_W, vo.WORK_H), interpolation=cv2.INTER_AREA)
    kp, des = sift.detectAndCompute(clahe.apply(cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)), mask)
    if des is None:
        return Features(np.zeros((0, 2)), np.zeros((0, 128), np.float32))
    return Features(np.array([k.pt for k in kp], float).reshape(-1, 2), des)


def scene_arrays(scene: Optional[Scene]) -> Dict[str, np.ndarray]:
    """What load_scene reads back; empty when the frames carry no scene."""
    return {} if scene is None else {k: np.asarray(v) for k, v in scene._asdict().items()}


def load_scene(path: str) -> Optional[Scene]:
    with np.load(path) as data:
        if not data.files:
            return None
        return Scene(**{k: data[k] if data[k].ndim else data[k].item() for k in Scene._fields})


def rig(tilt_deg: float) -> Tuple[float, float]:
    """How far the camera is behind and above the player's pivot."""
    return float(np.interp(tilt_deg, RIG_TILT, RIG_BACK)), float(np.interp(tilt_deg, RIG_TILT, RIG_UP))


def player_at(cam: np.ndarray) -> np.ndarray:
    """The player's pivot for a camera (yaw, tilt, x, y, z), radians and run-seconds."""
    back, up = rig(math.degrees(cam[1]))
    return cam[2:5] + np.array([back * math.sin(cam[0]), up, back * math.cos(cam[0])])


# ---------------------------------------------------------------- projection


def rotations(cams: np.ndarray) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Camera-to-world rotations and their derivatives by yaw and tilt, (C, 3, 3) each."""
    cy, sy, ct, st = np.cos(cams[:, 0]), np.sin(cams[:, 0]), np.cos(cams[:, 1]), np.sin(cams[:, 1])
    o = np.zeros_like(cy)
    one = np.ones_like(cy)

    def m(*rows):
        return np.stack([np.stack(r, -1) for r in rows], -2)

    yaw, dyaw = m((cy, o, sy), (o, one, o), (-sy, o, cy)), m((-sy, o, cy), (o, o, o), (-cy, o, -sy))
    tilt, dtilt = m((one, o, o), (o, ct, st), (o, -st, ct)), m((o, o, o), (o, -st, ct), (o, -ct, -st))
    return yaw @ tilt, dyaw @ tilt, yaw @ dtilt


def project(cams: np.ndarray, points: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Pixels and depths of points seen by cameras, row by row (or one camera for all)."""
    rot, _, _ = rotations(np.atleast_2d(cams))
    p = np.einsum("nji,nj->ni", np.broadcast_to(rot, (len(points), 3, 3)), points - np.atleast_2d(cams)[:, 2:5])
    z = np.maximum(p[:, 2], 1e-3)
    return np.column_stack([vo.F_PX * p[:, 0] / z + vo.CX, vo.F_PX * p[:, 1] / z + vo.CY]), p[:, 2]


# ---------------------------------------------------------------- bundle adjustment


class Problem(NamedTuple):
    cam: np.ndarray  # camera of each sighting
    point: np.ndarray
    xy: np.ndarray
    prior: np.ndarray  # (C, 5) expected camera values
    prior_info: np.ndarray  # (C, 5) 1/sd^2 of them
    turns_fixed: bool = False  # solve for places only


def _blocks(prob: Problem, cams: np.ndarray, pts: np.ndarray):
    rot, dyaw, dtilt = rotations(cams)
    c = prob.cam
    off = pts[prob.point] - cams[c, 2:5]
    p = np.einsum("nji,nj->ni", rot[c], off)
    z = np.maximum(p[:, 2], 0.05)
    res = np.column_stack([vo.F_PX * p[:, 0] / z + vo.CX, vo.F_PX * p[:, 1] / z + vo.CY]) - prob.xy
    dp = np.zeros((len(c), 2, 3))
    dp[:, 0, 0] = dp[:, 1, 1] = vo.F_PX / z
    dp[:, 0, 2], dp[:, 1, 2] = -vo.F_PX * p[:, 0] / z**2, -vo.F_PX * p[:, 1] / z**2
    jp = dp @ rot[c].transpose(0, 2, 1)
    jc = np.empty((len(c), 2, 5))
    jc[:, :, 0] = np.einsum("nij,nkj,nk->ni", dp, dyaw[c], off)
    jc[:, :, 1] = np.einsum("nij,nkj,nk->ni", dp, dtilt[c], off)
    jc[:, :, 2:5] = -jp
    if prob.turns_fixed:
        jc[:, :, :2] = 0.0
    return res, jc, jp


def _loss(res: np.ndarray, sigma: float) -> np.ndarray:
    return np.log1p((res**2).sum(1) / sigma**2)


def _prior_cost(prob: Problem, cams: np.ndarray) -> float:
    return float((prob.prior_info * (cams - prob.prior) ** 2).sum())


def bundle(
    prob: Problem, cams: np.ndarray, pts: np.ndarray, sigmas: Sequence[float], rounds: int = 25
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Robust joint fit of cameras and points; also the cameras' covariance (5C, 5C)."""
    n_c, n_p = len(cams), len(pts)
    cov = np.zeros((5 * n_c, 5 * n_c))
    for sigma in sigmas:
        lam = 1e-3
        res, jc, jp = _blocks(prob, cams, pts)
        cost = float(_loss(res, sigma).sum()) + _prior_cost(prob, cams)
        for _ in range(rounds):
            w = 1.0 / (sigma**2 + (res**2).sum(1))
            hcc = np.zeros((n_c, 5, 5))
            np.add.at(hcc, prob.cam, np.einsum("n,nki,nkj->nij", w, jc, jc))
            gc = np.zeros((n_c, 5))
            np.add.at(gc, prob.cam, np.einsum("n,nki,nk->ni", w, jc, res))
            hpp = np.zeros((n_p, 3, 3))
            np.add.at(hpp, prob.point, np.einsum("n,nki,nkj->nij", w, jp, jp))
            gp = np.zeros((n_p, 3))
            np.add.at(gp, prob.point, np.einsum("n,nki,nk->ni", w, jp, res))
            hcp = np.zeros((n_p, n_c, 5, 3))
            np.add.at(hcp, (prob.point, prob.cam), np.einsum("n,nki,nkj->nij", w, jc, jp))
            hcp = hcp.reshape(n_p, 5 * n_c, 3)
            k = np.arange(5)
            hcc[:, k, k] += prob.prior_info + 1e-6
            gc += prob.prior_info * (cams - prob.prior)
            accepted = False
            for _ in range(6):
                hp = hpp.copy()
                hp[:, [0, 1, 2], [0, 1, 2]] *= 1 + lam
                hp[:, [0, 1, 2], [0, 1, 2]] += 1e-6
                inv = np.linalg.inv(hp)
                y = hcp @ inv
                s = -y.transpose(1, 0, 2).reshape(5 * n_c, -1) @ hcp.transpose(1, 0, 2).reshape(5 * n_c, -1).T
                for i in range(n_c):
                    s[5 * i : 5 * i + 5, 5 * i : 5 * i + 5] += hcc[i] + lam * np.diag(np.diag(hcc[i]))
                rhs = -(gc.reshape(-1) - np.einsum("pik,pk->i", y, gp))
                dc = np.linalg.solve(s, rhs)
                dp = -np.einsum("pij,pj->pi", inv, gp + np.einsum("pik,i->pk", hcp, dc))
                cams2, pts2 = cams + dc.reshape(-1, 5), pts + dp
                res2, jc2, jp2 = _blocks(prob, cams2, pts2)
                cost2 = float(_loss(res2, sigma).sum()) + _prior_cost(prob, cams2)
                if cost2 < cost:
                    accepted = True
                    break
                lam = max(lam, 1e-6) * 10
            if not accepted:
                break
            gain = cost - cost2
            cams, pts, res, jc, jp, cost = cams2, pts2, res2, jc2, jp2, cost2
            lam = max(lam / 10, 1e-9)
            cov = s
            if gain < 1e-3 * max(1.0, 1e-3 * cost):
                break
        if cov.any():
            last = cov
    return cams, pts, np.linalg.inv(last) if n_c and cov.any() else cov


# ---------------------------------------------------------------- building a scene


class Link(NamedTuple):
    """Two frames matched: feature index pairs, and the way between the cameras in the
    first one's level frame, for a camera tilted down as assumed."""

    pairs: np.ndarray
    yaw: float  # radians
    tilt: float
    way: np.ndarray  # (3,), unit length
    parallax: float  # median shift of the points left when the turn is taken out, radians
    misfit: float  # how badly the matches fit, for comparing assumed tilts


def level_pair(pairs: np.ndarray, p1: np.ndarray, p2: np.ndarray, tilt_deg: float) -> Link:
    """Yaw, tilt change and direction of travel between two frames, the first tilted `tilt_deg`.

    A camera that never rolls has four unknowns here. A general five-unknown fit takes flat
    ground for its mirror solution when little else is in view.
    """
    tilt = math.radians(tilt_deg)
    some = np.linspace(0, len(p1) - 1, min(len(p1), PAIR_POINTS)).astype(int)
    p1, p2 = p1[some], p2[some]
    first = rotations(np.array([[0.0, tilt, 0, 0, 0]]))[0][0]
    r1, r2 = cm.level_rays(p1) @ first.T, cm.level_rays(p2)
    sigma, prior = 1.0 / vo.F_PX, np.array([0.0, 1 / math.radians(3), 0.0, 1 / math.radians(15)])

    def parts(xs):
        """Rays of the second frame and the direction of travel, for each row of `xs`."""
        cams = np.zeros((len(xs), 5))
        cams[:, 0], cams[:, 1] = xs[:, 0], tilt + xs[:, 1]
        level = np.cos(xs[:, 3])
        way = np.column_stack([np.sin(xs[:, 2]) * level, -np.sin(xs[:, 3]), np.cos(xs[:, 2]) * level])
        return r2 @ rotations(cams)[0].transpose(0, 2, 1), way

    def cross(d, q):
        x, y, z = d[:, 0, None], d[:, 1, None], d[:, 2, None]
        return np.stack([y * q[..., 2] - z * q[..., 1], z * q[..., 0] - x * q[..., 2], x * q[..., 1] - y * q[..., 0]], -1)

    def off(x):
        """Each match's distance from the epipolar plane, in pixels, and its derivatives."""
        q2, d = parts(x + shifts)
        n = cross(d, q2)
        e = (r1 * n).sum(2) / np.sqrt((n**2).sum(2) + (cross(d, r1) ** 2).sum(2)) / sigma
        return e[0], (e[1:] - e[0]).T / 1e-5

    def cost(x, e):
        return np.log1p(e**2).sum() + ((prior * x) ** 2).sum()

    shifts = np.vstack([np.zeros(4), 1e-5 * np.eye(4)])
    best = None
    for heading in (0.0, math.pi / 2):
        for yaw in (-0.15, 0.0, 0.15):
            x = np.array([yaw, 0.0, heading, 0.0])
            (e, j), lam = off(x), 1e-2
            now = cost(x, e)
            for _ in range(30):
                w = 1.0 / (1.0 + e**2)
                hess = (j * w[:, None]).T @ j + np.diag(prior**2)
                step = -np.linalg.solve(hess + lam * np.diag(np.diag(hess)) + 1e-9 * np.eye(4), j.T @ (w * e) + prior**2 * x)
                e2, j2 = off(x + step)
                then = cost(x + step, e2)
                if then < now:
                    settled = now - then < 1e-3
                    x, e, j, now, lam = x + step, e2, j2, then, lam / 10
                    if settled:
                        break
                else:
                    lam *= 10
                    if lam > 1e5:
                        break
            if best is None or now < best[0]:
                best = (now, x)
    q2, d = (v[0] for v in parts(best[1][None]))
    # Points must lie in front of the cameras: that settles forwards or backwards.
    ahead = (np.cross(r1, q2) * np.cross(d, q2)).sum(1) > 0
    shift = np.linalg.norm(q2 / np.linalg.norm(q2, axis=1, keepdims=True) - r1 / np.linalg.norm(r1, axis=1, keepdims=True), axis=1)
    way = d if ahead.mean() > 0.5 else -d
    return Link(pairs, float(best[1][0]), float(best[1][1]), way, float(np.median(shift)), float(best[0]))


def pair_matches(f1: Features, f2: Features, matcher) -> np.ndarray:
    """Index pairs passing the ratio test, one to one, and one epipolar geometry."""
    if len(f1.xy) < 8 or len(f2.xy) < 8:
        return np.zeros((0, 2), int)
    fwd = {
        p[0].queryIdx: p[0].trainIdx
        for p in matcher.knnMatch(f1.des, f2.des, k=2)
        if len(p) == 2 and p[0].distance < 0.8 * p[1].distance
    }
    seen: Dict[int, int] = {}
    for q, t in fwd.items():
        seen[t] = -1 if t in seen else q
    idx = np.array([(q, t) for t, q in seen.items() if q >= 0], int).reshape(-1, 2)
    if len(idx) < 20:
        return np.zeros((0, 2), int)
    p1, p2 = f1.xy[idx[:, 0]], f2.xy[idx[:, 1]]
    _, ok = cv2.findEssentialMat(p1, p2, vo.K_MAT, cv2.USAC_MAGSAC, 0.999, 1.5)
    if ok is None or ok.sum() < 8:
        return np.zeros((0, 2), int)
    return idx[ok.ravel() > 0]


def one_to_one(point: np.ndarray, feature: np.ndarray, unlike: np.ndarray) -> np.ndarray:
    """Rows kept of candidate matches: the most alike feature for each point, if alike enough,
    then the most alike point for each feature."""
    order = np.lexsort((feature, unlike, point))
    order = order[np.unique(point[order], return_index=True)[1]]
    order = order[unlike[order] < GUIDE_DISTANCE]
    order = order[np.lexsort((point[order], unlike[order], feature[order]))]
    return order[np.unique(feature[order], return_index=True)[1]]


def tracks(feats: Sequence[Features], pairs: Dict[Tuple[int, int], np.ndarray]) -> np.ndarray:
    """(camera, feature, track) rows of points followed through at least MIN_TRACK frames."""
    base = np.concatenate([[0], np.cumsum([len(f.xy) for f in feats])])
    parent = np.arange(base[-1])

    def root(a: int) -> int:
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for (i, j), idx in pairs.items():
        for q, t in idx:
            a, b = root(base[i] + q), root(base[j] + t)
            if a != b:
                parent[b] = a
    roots = np.array([root(a) for a in range(base[-1])])
    cam = np.repeat(np.arange(len(feats)), np.diff(base))
    rows = np.column_stack([cam, np.arange(base[-1]) - base[cam], roots])
    _, inverse, count = np.unique(roots, return_inverse=True, return_counts=True)
    rows = rows[count[inverse] >= MIN_TRACK]
    # Two features of one frame in a track: the track mixes two points.
    order = np.lexsort((rows[:, 0], rows[:, 2]))
    rows = rows[order]
    twice = (np.diff(rows[:, 2]) == 0) & (np.diff(rows[:, 0]) == 0)
    bad = np.unique(rows[1:][twice, 2])
    rows = rows[~np.isin(rows[:, 2], bad)]
    if len(rows):
        rows[:, 2] = np.unique(rows[:, 2], return_inverse=True)[1]
    return rows


def triangulate(cams: np.ndarray, cam: np.ndarray, point: np.ndarray, xy: np.ndarray, n: int) -> np.ndarray:
    """Point nearest all its viewing rays, kept between 0.3 and 200 run-seconds away."""
    rot, _, _ = rotations(cams)
    ray = np.einsum("nij,nj->ni", rot[cam], cm.level_rays(xy))
    ray /= np.linalg.norm(ray, axis=1, keepdims=True)
    off = np.eye(3) - ray[:, :, None] * ray[:, None, :]
    a, b = np.zeros((n, 3, 3)), np.zeros((n, 3))
    np.add.at(a, point, off)
    np.add.at(b, point, np.einsum("nij,nj->ni", off, cams[cam, 2:5]))
    # Rays too parallel to meet: pull towards a point 20 run-seconds along the first.
    first = np.unique(point, return_index=True)[1]
    far = cams[cam[first], 2:5] + 20.0 * ray[first]
    pts = np.linalg.solve(a + 1e-5 * np.eye(3), (b + 1e-5 * far)[..., None])[..., 0]
    depth = np.einsum("ni,ni->n", pts - cams[cam[first], 2:5], ray[first])
    wrong = (depth < 0.3) | (depth > 200)
    pts[wrong] = far[wrong]
    return pts


def _start_turns(links: Dict[Tuple[int, int], Link], n: int, ref: int, tilt_deg: float) -> np.ndarray:
    """Yaw and tilt of every camera that best explain all pairwise turns."""
    rows = [(i, j, k) for (i, j), k in links.items()]
    a = np.zeros((len(rows) + 1, n))
    for k, (i, j, _) in enumerate(rows):
        a[k, i], a[k, j] = -1.0, 1.0
    a[-1, ref] = 1.0
    b = np.array([(k.yaw, k.tilt) for _, _, k in rows] + [(0.0, 0.0)])
    base = np.append(np.sqrt([len(k.pairs) for _, _, k in rows]), 100.0)
    w = base
    for _ in range(8):
        x = np.linalg.lstsq(a * w[:, None], b * w[:, None], rcond=None)[0]
        w = base / (1.0 + (np.linalg.norm(a @ x - b, axis=1) / math.radians(0.5)) ** 2)
    x[:, 1] += math.radians(tilt_deg)
    return x


def _chain(
    feats: Sequence[Features], pairs: Dict[Tuple[int, int], np.ndarray], times: np.ndarray, ref: int, tilts: Sequence[float]
) -> Optional[np.ndarray]:
    """First guess of every camera: turns from all pairs, travel from neighbours at a run."""
    n = len(times)
    if any(len(pairs[(i, i + 1)]) < 25 for i in range(n - 1)):
        return None
    links: Dict[Tuple[int, int], Link] = {}
    least, tilt_deg = math.inf, 0.0
    for tilt in tilts:
        tried = {
            (i, j): level_pair(idx, feats[i].xy[idx[:, 0]], feats[j].xy[idx[:, 1]], tilt)
            for (i, j), idx in pairs.items()
            if len(idx) >= 25
        }
        misfit = sum(k.misfit for k in tried.values())
        if misfit < least:
            least, links, tilt_deg = misfit, tried, tilt
    cams = np.zeros((n, 5))
    cams[:, :2] = _start_turns(links, n, ref, tilt_deg)
    for i in range(1, n):
        link = links[(i - 1, i)]
        moved = float(times[i] - times[i - 1]) * min(1.0, link.parallax / STILL_PARALLAX)
        cams[i, 2:5] = cams[i - 1, 2:5] + moved * cm.yaw_matrix(math.degrees(cams[i - 1, 0])) @ link.way
    cams[:, 2:5] -= cams[ref, 2:5].copy()
    return cams


def steps_moved(cams: np.ndarray, times: np.ndarray, scale: float) -> np.ndarray:
    """Speed of the player over each SPEED_STEP_S, the camera's own circle taken out."""
    lag = min(max(1, int(round(SPEED_STEP_S / float(np.median(np.diff(times)))))), len(cams) - 1)
    arm = np.array([player_at(c) - c[2:5] for c in cams])
    move = scale * (cams[lag:, 2:5] - cams[:-lag, 2:5]) + arm[lag:] - arm[:-lag]
    return np.linalg.norm(move, axis=1) / (times[lag:] - times[:-lag])


def run_speed_scale(cams: np.ndarray, times: np.ndarray) -> Optional[Tuple[float, float, float]]:
    """Factor that makes the player's running steps run-seconds long, their scatter and the
    factor's error; None when too few steps share the top speed.

    Running is one speed and the fastest there is, so the largest group of equal steps with
    almost nothing faster is taken as running, or a clear majority of all steps. Stops and slow walking do not change it. A
    window walked slowly from end to end would be read as running.
    """
    span = float(np.linalg.norm(np.ptp(cams[:, 2:5], axis=0)))
    if span < 1e-3:
        return None
    best: Optional[Tuple[int, float, float]] = None
    for start in np.geomspace(0.02, 1.2, 40) * float(times[-1] - times[0]) / span:
        scale = start
        for _ in range(4):
            speed = steps_moved(cams, times, scale)
            near = np.abs(speed - 1.0) < SAME_SPEED * 2
            if near.sum() < 2:
                break
            scale /= float(np.median(speed[near]))
        speed = steps_moved(cams, times, scale)
        near = np.abs(speed - 1.0) < SAME_SPEED
        faster = (speed > 1.0 + 2 * SAME_SPEED).mean() > 0.1
        if near.mean() < (CLEAR_RUNNING_SHARE if faster else MIN_RUNNING_SHARE):
            continue
        if best is None or near.sum() > best[0]:
            best = (int(near.sum()), scale, float(speed[near].std()))
    if best is None or best[0] < 4:
        return None
    count, scale, spread = best
    apart = count * float(np.median(np.diff(times))) / SPEED_STEP_S
    return scale, spread, max(0.01, spread / math.sqrt(max(1.0, apart)))


def solve_scene(
    times: np.ndarray, feats: Sequence[Features], rows: np.ndarray, cams: np.ndarray, ref: int, tilt: Tilt
) -> Optional[Scene]:
    """Bundle-adjust tracked points from a first guess and put the result to scale."""
    cam, point = rows[:, 0], rows[:, 2]
    xy = np.array([feats[c].xy[k] for c, k in rows[:, :2]])
    info = np.zeros((len(cams), 5))
    info[:, 1] = 1.0 / math.radians(tilt.sd * math.sqrt(len(cams))) ** 2
    info[ref] = [1e12, info[ref, 1], 1e12, 1e12, 1e12]
    pts = triangulate(cams, cam, point, xy, point.max() + 1)
    prior = cams.copy()
    # The prior is on the tilt all cameras share; changes of tilt are left to the points.
    prior[:, 1] += math.radians(tilt.deg) - cams[ref, 1]
    # Places first, or wrong places would bend the turns.
    cams, pts, _ = bundle(Problem(cam, point, xy, prior, info, turns_fixed=True), cams, pts, (12.0, 4.0))
    for sigmas in ((4.0,), (2.0, PIXEL_SIGMA)):
        cams, pts, cov = bundle(Problem(cam, point, xy, prior, info), cams, pts, sigmas)
        uv, z = project(cams[cam], pts[point])
        good = (np.linalg.norm(uv - xy, axis=1) < 4 * sigmas[-1]) & (z > MIN_DEPTH)
        keep = np.bincount(point[good], minlength=len(pts)) >= MIN_TRACK
        good &= keep[point]
        if keep.sum() < MIN_SCENE_POINTS:
            return None
        rows, cam, xy = rows[good], cam[good], xy[good]
        pts, point = pts[keep], np.unique(point[good], return_inverse=True)[1]
    speed = run_speed_scale(cams, times)
    if speed is None:
        return None
    scale, spread, sd = speed
    cams, pts = cams.copy(), pts * scale
    cams[:, 2:5] *= scale
    des = np.array([feats[c].des[k] for c, k in rows[:, :2]], np.float32)
    tilt_sd = math.degrees(math.sqrt(max(float(cov[5 * ref + 1, 5 * ref + 1]), 0.0)))
    return Scene(times, cams, pts, cam, point, xy, des, ref, spread, sd, tilt_sd)


def build_scene(
    times: Sequence[float], feats: Sequence[Features], ref: int, tilt: Optional[Tilt] = None
) -> Optional[Scene]:
    """The scene around frame `ref`, or None when the frames do not carry one. `tilt` is the
    reference camera's, where something else tells it."""
    times = np.asarray(times, float)
    matcher = cv2.BFMatcher(cv2.NORM_L2)
    pairs = {
        (i, i + k): pair_matches(feats[i], feats[i + k], matcher)
        for k in MATCH_STEPS
        for i in range(len(feats) - k)
    }
    cams = _chain(feats, pairs, times, ref, START_TILTS_DEG if tilt is None else (tilt.deg,))
    if cams is None:
        return None
    rows = tracks(feats, pairs)
    if len(rows) == 0 or rows[:, 2].max() + 1 < MIN_SCENE_POINTS:
        return None
    return solve_scene(times, feats, rows, cams, ref, tilt or PLAIN_TILT)
