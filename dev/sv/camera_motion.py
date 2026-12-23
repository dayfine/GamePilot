#!/usr/bin/env python3
"""Camera yaw, tilt and travel direction from point matches between frames.

The game camera never rolls, so between two frames it only yaws about the world's
vertical and tilts, and it moves in some direction at the same time: with the player
when they walk, and around the player when it turns. Treating every match as infinitely
far (a pure rotation) reads that movement as a smaller turn, more so the closer the
ground is. Here each match only has to lie on the line its movement allows (the
epipolar constraint), which holds at any distance and on any terrain.

Angles are degrees. Yaw is positive to the right, tilt is positive when the camera
looks down. The world frame of a pair is x right, y down, z ahead of the first frame,
level with the ground.
"""

import functools
import math
import os
import sys
from typing import Dict, List, NamedTuple, Optional, Sequence, Tuple

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import video_odometry as vo

# Residual of a good match, as an angle: 0.5 px at 420 px focal length.
MATCH_SIGMA = 0.5 / vo.F_PX
TILT_PRIOR_DEG = 3.0
MIN_MATCHES = 12
# Two motions whose robust costs (_cost) are closer than this fit equally well. In the recorded
# drives, the best turn beats no turn by less than this in 95 of 100 pairs without a turn, and
# by 60 or more in pairs with one.
TIE_COST = 8.0
TIE_COST_PER_MATCH = 0.01  # noise alone moves the cost by about this much per match
# A motion this much worse than the best may still be the true one: wrong matches are wrong
# together, so their cost is not even noise.
RIVAL_COST = 20.0
SLIDE_OFFSETS = (-0.8, 0.0, 0.8)  # degrees
REPEAT_GAP_S = 0.4
FAR_ROW = 200
MIN_FAR_MATCHES = 40


class PairMotion(NamedTuple):
    yaw: float  # camera turn, right positive
    tilt1: float  # camera tilt at the first frame, down positive
    tilt2: float
    travel: np.ndarray  # unit vector the camera moved along, in the first frame's world
    yaw_sd: float
    tilt_sd: float  # of tilt2 - tilt1
    tilt1_sd: float  # of tilt1 with its prior taken out; large when the turn is small
    inliers: int
    matches: int
    parallax: float  # median move of the inliers left after removing rotation, pixels
    runner_up: int  # inliers of the best clearly different motion


def level_rays(pts: np.ndarray) -> np.ndarray:
    return np.column_stack(
        [(pts[:, 0] - vo.CX) / vo.F_PX, (pts[:, 1] - vo.CY) / vo.F_PX, np.ones(len(pts))]
    )


def tilt_matrix(tilt_deg: float) -> np.ndarray:
    """Camera rays -> level rays for a camera looking down by `tilt_deg`."""
    c, s = math.cos(math.radians(tilt_deg)), math.sin(math.radians(tilt_deg))
    return np.array([[1.0, 0.0, 0.0], [0.0, c, s], [0.0, -s, c]])


def yaw_matrix(yaw_deg: float) -> np.ndarray:
    """Level rays of the second frame -> level rays of the first, after a right turn."""
    c, s = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))
    return np.array([[c, 0.0, s], [0.0, 1.0, 0.0], [-s, 0.0, c]])


def sampson(a: np.ndarray, b: np.ndarray, rot21: np.ndarray, t: np.ndarray, m1: np.ndarray) -> np.ndarray:
    """Epipolar residual per match. `rot21` maps camera 2 rays to the pair's world,
    `m1` camera 1 rays to it, `t` is the camera's movement in it."""
    tx = np.array([[0.0, -t[2], t[1]], [t[2], 0.0, -t[0]], [-t[1], t[0], 0.0]])
    e = m1.T @ tx @ rot21  # a' E b = 0
    eb = b @ e.T
    ea = a @ e
    num = np.einsum("ij,ij->i", a, eb)
    den = np.sqrt(eb[:, 0] ** 2 + eb[:, 1] ** 2 + ea[:, 0] ** 2 + ea[:, 1] ** 2) + 1e-9
    return num / den


def orbit_move(yaw: float, tilt1: float, tilt2: float, radius: float = 1.0) -> np.ndarray:
    """How the camera moves when it turns around a standing player it always faces."""
    f1 = tilt_matrix(tilt1) @ np.array([0.0, 0.0, 1.0])
    f2 = yaw_matrix(yaw) @ tilt_matrix(tilt2) @ np.array([0.0, 0.0, 1.0])
    return radius * (f1 - f2)


def _unit(v: np.ndarray) -> np.ndarray:
    return v / max(float(np.linalg.norm(v)), 1e-12)


def _rows_unit(v: np.ndarray) -> np.ndarray:
    return v / np.linalg.norm(v, axis=1, keepdims=True)


def _off_axis(cos: np.ndarray) -> np.ndarray:
    """Sine of an angle from its cosine, kept off zero."""
    return np.sqrt(np.maximum(1.0 - cos**2, 0.05**2))


def _cost(r: np.ndarray, sigma: float) -> float:
    return float(np.log1p((r / sigma) ** 2).sum())


def refine(
    a: np.ndarray,
    b: np.ndarray,
    yaw: float,
    tilt1: float,
    tilt2: float,
    t: np.ndarray,
    tilt_prior: float,
    sigmas: Sequence[float] = (4 * MATCH_SIGMA, MATCH_SIGMA),
    tilt_prior_sd: float = TILT_PRIOR_DEG,
    no_turn: bool = False,
) -> Tuple[float, float, float, np.ndarray, float, np.ndarray, np.ndarray]:
    """Robust least squares over yaw, both tilts and the movement direction.

    `no_turn` keeps yaw as given and both tilts equal: the camera moves without turning.
    """
    x = np.array([yaw, tilt1, tilt2], float)
    t = _unit(np.asarray(t, float))

    def residual(x: np.ndarray, t: np.ndarray) -> np.ndarray:
        return sampson(a, b, yaw_matrix(x[0]) @ tilt_matrix(x[2]), t, tilt_matrix(x[1]))

    cov = np.eye(5)
    r = residual(x, t)
    for sigma in sigmas:
        lam = 1e-3
        cost = _cost(r, sigma) + ((x[1] - tilt_prior) / tilt_prior_sd) ** 2
        for _ in range(12):
            basis = np.linalg.svd(t[None, :])[2][1:]
            jac = np.empty((len(r), 5))
            for k in range(3):
                dx = np.zeros(3)
                dx[k] = 1e-3
                jac[:, k] = (residual(x + dx, t) - r) / 1e-3
            for k in range(2):
                jac[:, 3 + k] = (residual(x, _unit(t + 1e-5 * basis[k])) - r) / 1e-5
            if no_turn:
                jac[:, 1] += jac[:, 2]
                jac[:, [0, 2]] = 0.0
            w = 1.0 / (sigma**2 + r**2)
            h = (jac * w[:, None]).T @ jac
            g = (jac * w[:, None]).T @ r
            h[1, 1] += 1.0 / tilt_prior_sd**2
            g[1] += (x[1] - tilt_prior) / tilt_prior_sd**2
            h[3, 3] += 1e-4
            h[4, 4] += 1e-4
            if no_turn:
                h[0, 0] = h[2, 2] = 1.0
            better = False
            for _ in range(5):
                step = -np.linalg.solve(h + lam * np.diag(np.diag(h)), g)
                if no_turn:
                    step[2] = step[1]
                x2 = x + step[:3]
                t2 = _unit(t + step[3] * basis[0] + step[4] * basis[1])
                r2 = residual(x2, t2)
                c2 = _cost(r2, sigma) + ((x2[1] - tilt_prior) / tilt_prior_sd) ** 2
                if c2 < cost:
                    better = True
                    break
                lam *= 10.0
            if not better:
                break
            done = cost - c2 < 1e-3
            x, t, r, cost = x2, t2, r2, c2
            lam = max(lam / 10.0, 1e-9)
            if done:
                break
        cov = np.linalg.inv(h)
    return x[0], x[1], x[2], t, cost, r, cov


class SearchGrid(NamedTuple):
    motions: List[Tuple[float, float, np.ndarray]]  # yaw, tilt change, movement
    epipolar: np.ndarray  # (G, 3, 3): a' E b = 0
    turn_back: np.ndarray  # (G, 3, 3): second frame's rays -> first frame's, if infinitely far


@functools.lru_cache(maxsize=64)
def search_grid(tilt: int, dt_ms: int) -> SearchGrid:
    dt = dt_ms / 1000.0
    walk = np.array([0.0, 0.0, 1.0])
    reach = min(75.0, 130.0 * dt + 6.0)
    m1 = tilt_matrix(tilt)
    motions, epipolar, turn_back = [], [], []
    for yaw in np.arange(-reach, reach + 0.1, max(1.5, reach / 24)):
        for dtilt in np.arange(-0.6 * reach, 0.61 * reach, max(2.0, reach / 12)):
            rot21 = yaw_matrix(yaw) @ tilt_matrix(tilt + dtilt)
            for speed in (0.0, 0.7 * dt):
                t = orbit_move(yaw, tilt, tilt + dtilt) + speed * walk
                if np.linalg.norm(t) < 1e-4:
                    t = walk
                t = _unit(t)
                tx = np.array([[0.0, -t[2], t[1]], [t[2], 0.0, -t[0]], [-t[1], t[0], 0.0]])
                motions.append((float(yaw), float(dtilt), t))
                epipolar.append(m1.T @ tx @ rot21)
                turn_back.append(m1.T @ rot21)
    return SearchGrid(motions, np.array(epipolar), np.array(turn_back))


def coarse_search(
    a: np.ndarray, b: np.ndarray, tilt: float, dt: float, keep: int = 4
) -> List[Tuple[float, float, np.ndarray]]:
    """The likeliest (yaw, tilt change, movement) starting points, best first.

    The movement is taken to be the camera's own circle around the player, with or
    without the player walking ahead.
    """
    grid = search_grid(int(round(tilt)), int(round(dt * 1000)))
    sub = slice(None, None, max(1, len(a) // 120))
    a, b = a[sub], b[sub]
    eb = b @ grid.epipolar.transpose(0, 2, 1)  # (G, N, 3)
    ea = a @ grid.epipolar
    den = np.sqrt(eb[..., 0] ** 2 + eb[..., 1] ** 2 + ea[..., 0] ** 2 + ea[..., 1] ** 2) + 1e-9
    r = (eb * a).sum(-1) / den
    # Epipolar lines alone accept points that move along them the wrong way or too far;
    # the rotation cost keeps the search near the image motion.
    rot = b @ grid.turn_back.transpose(0, 2, 1)
    z = np.maximum(rot[..., 2], 0.05)
    off2 = (rot[..., 0] / z - a[:, 0]) ** 2 + (rot[..., 1] / z - a[:, 1]) ** 2
    cost = np.log1p((r / (10 * MATCH_SIGMA)) ** 2).sum(1)
    cost += 0.3 * np.log1p(off2 / (60 * MATCH_SIGMA) ** 2).sum(1)
    kept: List[Tuple[float, float, np.ndarray]] = []
    for g in np.argsort(cost):
        yaw, dtilt, t = grid.motions[g]
        if all(abs(yaw - y) >= 5 or abs(dtilt - d) >= 5 for y, d, _ in kept):
            kept.append((yaw, dtilt, t))
            if len(kept) == keep:
                break
    return kept


class Candidate(NamedTuple):
    yaw: float
    tilt1: float
    tilt2: float
    travel: np.ndarray
    cov: np.ndarray
    support: int  # matches that agree and lie in front of the camera
    parallax: float


def check_candidate(a: np.ndarray, b: np.ndarray, fit) -> Candidate:
    """Orient the movement and count the matches that really support a fit.

    A match close to its epipolar line supports the fit only when it moved along the line
    the way a point in front of the camera must: against the camera's movement. Players
    mostly run where they look, so it takes a clear majority to call a movement backwards.
    """
    yaw, t1, t2, t, _, r, cov = fit
    t = t if t[2] >= 0 else -t
    m1 = tilt_matrix(t1)
    close = np.abs(r) < 3 * MATCH_SIGMA
    if not close.any():
        return Candidate(yaw, t1, t2, t, cov, 0, 0.0)
    level_a = a @ m1.T
    level_b = b @ (yaw_matrix(yaw) @ tilt_matrix(t2)).T
    ahead = level_a / np.maximum(level_a[:, 2:3], 0.05)
    behind = level_b / np.maximum(level_b[:, 2:3], 0.05)
    shift = (behind - ahead)[:, :2]
    toward = ahead[:, :2] * t[2] - t[:2]  # image shift per unit of movement and nearness
    along = (shift * toward).sum(1) / np.maximum(np.linalg.norm(toward, axis=1), 1e-6)
    slack = 2.0 / vo.F_PX
    with_t, against_t = (close & (along > slack)).sum(), (close & (along < -slack)).sum()
    if against_t > with_t + 0.1 * close.sum():
        t, along = -t, -along
    good = close & (along > -slack)
    parallax = float(np.median(np.linalg.norm(shift[good], axis=1))) * vo.F_PX if good.any() else 0.0
    return Candidate(yaw, t1, t2, t, cov, int(good.sum()), parallax)


@functools.lru_cache(maxsize=1)
def travel_grid() -> np.ndarray:
    """Movement directions about 8 degrees apart, one of each opposite pair."""
    out = []
    for up in np.arange(-88, 89, 8):
        ring = max(1, int(round(45 * math.cos(math.radians(up)))))
        for k in range(ring):
            h = 2 * math.pi * k / ring
            v = (math.cos(math.radians(up)) * math.sin(h), math.sin(math.radians(up)), math.cos(math.radians(up)) * math.cos(h))
            if v[2] >= 0:
                out.append(v)
    return np.array(out)


def solve_travel(
    a: np.ndarray, b: np.ndarray, yaw: float, tilt1: float, tilt2: float
) -> Tuple[Candidate, float]:
    """The movement direction for a turn that is already known, and its error in degrees.

    A match far from the movement's own direction shows it best, and noise moves such a
    match off its line the most. Each residual is divided by that, or noise alone would
    pull the answer towards where the camera looks.
    """
    m1, rot21 = tilt_matrix(tilt1), yaw_matrix(yaw) @ tilt_matrix(tilt2)
    la, lb = _rows_unit(a @ m1.T), _rows_unit(b @ rot21.T)
    normals = np.cross(lb, la)  # the movement lies across every one of these
    # A pixel is a smaller angle away from the middle of the picture.
    sigma = MATCH_SIGMA / np.linalg.norm(a, axis=1)
    grid = travel_grid()
    r = normals @ grid.T / _off_axis(la @ grid.T) / sigma[:, None]
    t = grid[np.argmin(np.log1p((r / 3.0) ** 2).sum(0))]
    info = np.eye(3)
    cost = math.inf
    for _ in range(20):
        unit = normals / (_off_axis(la @ t) * sigma)[:, None]
        res = unit @ t
        new_cost = float(np.log1p(res**2).sum())
        if cost - new_cost < 1e-3:
            break
        cost, best = new_cost, t
        w = 1.0 / (1.0 + res**2)
        info = (unit * w[:, None]).T @ unit
        t = np.linalg.eigh(info)[1][:, 0]
    t = best
    weak = float(np.linalg.eigvalsh(info)[1])
    fit = (yaw, tilt1, tilt2, t, 0.0, sampson(a, b, rot21, t, m1), np.eye(5) * 1e-6)
    cand = check_candidate(a, b, fit)
    return cand, math.degrees(1.0 / math.sqrt(max(weak, 1e-9)))


def steady_matches(matches: np.ndarray, dt: float) -> np.ndarray:
    """The matches to use for frames `dt` seconds apart.

    Grass is one small tile repeated. After a longer walk the near ground has moved by
    about a whole tile and matches the next one, all in agreement, as if the player had
    walked backwards or turned. The far part of the picture moves too little for that.
    """
    if dt < REPEAT_GAP_S:
        return matches
    far = matches[:, 1] < FAR_ROW
    return matches[far] if far.sum() >= MIN_FAR_MATCHES else matches


def solve_pair(matches: np.ndarray, tilt: float, dt: float) -> Optional[PairMotion]:
    """Motion between two frames, or None when the matches cannot carry one.

    Running straight ahead during a slow turn moves far things almost like a run to the
    side without a turn: nearly the same matches agree with both, so counting them cannot
    tell the two apart. How closely they fit can, and it decides here. The camera stands
    still far more often than it turns: a turn that fits only a little better than none is
    read as none. When another motion fits as well as the chosen one, how far apart their turns
    are goes into the error given for the turn.
    """
    matches = steady_matches(matches, dt)
    if len(matches) < MIN_MATCHES:
        return None
    m = matches.astype(np.float64)
    a, b = level_rays(m[:, :2]), level_rays(m[:, 2:])
    still, _ = solve_travel(a, b, 0.0, tilt, tilt)
    # The coarse search steps over slow turns. Its starts are joined by no turn, and by a run
    # straight ahead with about the turn that alone would move the picture as much as it moved.
    slide = math.degrees(float(np.median(a[:, 0] - b[:, 0])))
    starts = coarse_search(a, b, tilt, dt) + [(0.0, 0.0, still.travel)]
    starts += [(slide + off, 0.0, np.array([0.0, 0.0, 1.0])) for off in SLIDE_OFFSETS]
    fits = [refine(a, b, yaw, tilt, tilt + dtilt, t, tilt) for yaw, dtilt, t in starts]
    found = [check_candidate(a, b, fit) for fit in fits]
    costs = [_cost(fit[5], MATCH_SIGMA) for fit in fits]
    first = int(np.argmin(costs))
    best = found[first]
    # The same tilt error in both frames is no turn: it may not count for one.
    still_fits = [refine(a, b, 0.0, tilt, tilt, t, tilt, (MATCH_SIGMA,), no_turn=True) for t in (still.travel, best.travel)]
    still_cost = min(_cost(fit[5], MATCH_SIGMA) for fit in still_fits)
    cov = best.cov
    yaw_sd = math.sqrt(max(cov[0, 0], 1e-8))
    tilt_sd = math.sqrt(max(cov[1, 1] + cov[2, 2] - 2 * cov[1, 2], 1e-8))
    others = [c.support for c in found if abs(c.yaw - best.yaw) > 3 or abs((c.tilt2 - c.tilt1) - (best.tilt2 - best.tilt1)) > 3]
    if still_cost - costs[first] < TIE_COST + TIE_COST_PER_MATCH * len(m):
        return PairMotion(0.0, tilt, tilt, still.travel, math.hypot(yaw_sd, best.yaw),
                          math.hypot(tilt_sd, best.tilt2 - best.tilt1), 99.0,
                          still.support, len(m), still.parallax, best.support)
    for c, cost in zip(found, costs):
        if cost - costs[first] < RIVAL_COST and abs(c.yaw - best.yaw) > yaw_sd:
            yaw_sd = abs(c.yaw - best.yaw)
    return PairMotion(
        float(best.yaw),
        float(best.tilt1),
        float(best.tilt2),
        best.travel,
        yaw_sd,
        tilt_sd,
        1.0 / math.sqrt(max(1.0 / cov[1, 1] - 1.0 / TILT_PRIOR_DEG**2, 1e-6)),
        best.support,
        len(m),
        best.parallax,
        max(others, default=0),
    )
