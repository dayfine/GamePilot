#!/usr/bin/env python3
"""Measure how well pose_gap.py reads the gap between two frames.

    same   two frames of one recording, against the movement its recorded sticks make
    cross  frames of console runs against the video: do the answers agree with each other?
           g_: two game frames, against the run's sticks; v_: two video frames, against the
           video's own movement; b_: the pair the other way round, in the run's own map
    near   the frame of each run nearest to given video frames, and its gap

Recordings are named on the command line: a video's frame folder, hand drives (.tsv) and
console run folders. Work is spread over a few processes and cached.
"""

import argparse
import json
import math
import os
import sys
from multiprocessing import Pool
from typing import Dict, List, NamedTuple, Optional, Sequence, Tuple

for _library in ("OPENBLAS", "OMP", "VECLIB"):
    os.environ.setdefault(f"{_library}_NUM_THREADS", "1")
import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_response as cr
import pose_gap as pg
import recordings as rc
import scene_points as sp

STEP_S = 0.01
FULL_STICK = 0.95
# The player answers the left stick this long after it moves, as seen in the picture.
WALK_LAG_S = cr.PICTURE_LAG_S + 0.1
SPREADS_S = (0.5, 1.0, 1.5, 2.0, 3.0)
SCENE_S = 3.0  # of frames beyond the far frame of a same-recording pair
TRACK_STEP = 5  # video frames
# After this many video frames without an answer, the match is searched for again.
LOOK_AGAIN = (1, 4, 10)
AROUND_S = (-1.5, -0.75, 0.0, 0.75, 1.5)


class Source(NamedTuple):
    path: str
    cache: str
    fps: float = 0.0  # of numbered video frames


_OPEN: Dict[Source, Tuple[rc.Recording, Optional[rc.Sticks]]] = {}


def opened(src: Source) -> Tuple[rc.Recording, Optional[rc.Sticks]]:
    if src not in _OPEN:
        if src.fps:
            _OPEN[src] = rc.video(src.path, src.fps, src.cache), None
        elif src.path.endswith(".tsv"):
            _OPEN[src] = rc.hand_drive(src.path, src.cache), rc.hand_sticks(src.path)
        else:
            _OPEN[src] = rc.console_run(src.path, src.cache), rc.console_sticks(src.path)
    return _OPEN[src]


def stick_motion(sticks: rc.Sticks, t0: float, t1: float) -> Optional[Tuple[float, float, float]]:
    """Movement the sticks make between two frames: right, ahead (in the first frame's
    camera) and turn. None unless the player ran at full stick the whole time."""
    clock = np.arange(t0, t1, STEP_S)
    left = sticks.at(clock - WALK_LAG_S)[:, :2]
    steady = sticks.at(np.arange(t0 - WALK_LAG_S - 0.5, t1, STEP_S))[:, :2]
    if (np.hypot(steady[:, 0], steady[:, 1]) < FULL_STICK).any():
        return None
    turn = np.cumsum(cr.yaw_rate(sticks.at(clock - cr.PICTURE_LAG_S)[:, 2])) * STEP_S
    head = np.radians(turn) + np.arctan2(left[:, 0], left[:, 1])
    return float(np.sin(head).sum() * STEP_S), float(np.cos(head).sum() * STEP_S), float(turn[-1])


def tracked_motion(rec: rc.Recording, start: int, end: int) -> Optional[Tuple[float, ...]]:
    """Movement from frame `start` to frame `end` followed through the frames between them:
    ahead, right, up in the end frame's camera, turn and tilt. Unlike the sticks it also
    tells up and tilt, and it shares the tool's idea of running speed."""
    mid = (start + end) // 2
    scene = rec.scene(mid)
    if scene is None:
        return None
    first = mid - scene.ref
    a, b = start - first, end - first
    if min(a, b) < 0 or max(a, b) >= len(scene.cams):
        return None
    move = sp.player_at(scene.cams[b]) - sp.player_at(scene.cams[a])
    right, ahead = pg.rotated(move[0], move[2], math.degrees(scene.cams[b, 0]))
    turn, tilt = (math.degrees(scene.cams[b, k] - scene.cams[a, k]) for k in (0, 1))
    return ahead, right, -move[1], turn, tilt


def same_pairs(src: Source, every_s: float) -> List[Tuple[int, int]]:
    """(moved frame, reference frame) pairs, forwards and backwards in time."""
    rec, sticks = opened(src)
    out = []
    for k, t in enumerate(np.arange(rec.times[0] + 3.5, rec.times[-1] - 3.5, every_s)):
        ref = rec.nearest(t)
        gap_s = SPREADS_S[k % len(SPREADS_S)]
        for sign in (-1, 1):
            other = rec.nearest(rec.times[ref] + sign * gap_s)
            a, b = min(ref, other), max(ref, other)
            if other == ref or not all(rec.is_play(i) for i in range(a, b + 1)):
                continue
            if stick_motion(sticks, rec.times[a], rec.times[b]) is not None:
                out.append((other, ref))
    return out


def score_same(job: Tuple[Source, List[Tuple[int, int]]]) -> List[Dict]:
    src, pairs = job
    rec, sticks = opened(src)
    rows = []
    for other, ref in pairs:
        t_o, t_r = rec.times[other], rec.times[ref]
        before, after = (0.0, SCENE_S) if other < ref else (SCENE_S, 0.0)
        gap = pg.one_way(rec.features(other), rec, ref, before, after)
        right, ahead, turn = stick_motion(sticks, min(t_o, t_r), max(t_o, t_r))
        if other < ref:
            right, ahead = pg.rotated(right, ahead, turn)
        else:
            right, ahead, turn = -right, -ahead, -turn
        seen = tracked_motion(rec, other, ref) or (math.nan,) * 5
        sticks_off = dict(zip(("s_ahead", "s_right", "s_turn"), (seen[0] - ahead, seen[1] - right, seen[3] - turn)))
        gaps = (gap.ahead, gap.right, gap.up, gap.turn, gap.tilt)
        tracked = {f"t_{k}": g - m for k, g, m in zip(("ahead", "right", "up", "turn", "tilt"), gaps, seen)}
        rows.append(dict(**sticks_off, **tracked, src=rec.name, other=other, ref=ref, apart=abs(t_r - t_o), ok=gap.ok, reason=gap.reason,
                         ahead=gap.ahead - ahead, right=gap.right - right, turn=gap.turn - turn,
                         true_turn=turn, sd=float(np.max(gap.position_sd)), inliers=gap.inliers, confidence=gap.confidence))
    return rows


class Answer(NamedTuple):
    video: int
    game: int
    aim: float  # game seconds from the frame expected to match the video frame
    gap: pg.Gap
    back: Optional[pg.Gap]  # from the video frame to the game frame, in the run's own map


def search(index: pg.PointIndex, game: rc.Recording, first: float, last: float) -> Optional[float]:
    """The game time that best matches the scene, looking every half second."""
    best = None
    for t in np.arange(max(first, game.times[0]), min(last, game.times[-1]), 0.5):
        i = game.nearest(t)
        if game.is_play(i):
            g = pg.gap_from_fix(index.scene, pg.find_camera(index, game.features(i)))
            if g.ok and g.inliers > 50:
                apart = math.hypot(g.ahead, g.right)
                if best is None or apart < best[0]:
                    best = apart, float(game.times[i]) + g.ahead
    return None if best is None else best[1]


def follow(job: Tuple[Source, Source, int, int, int]) -> List[Answer]:
    """Gaps along the route: at each video frame, game frames from a little before to a
    little after the one that should match. The match moves on with the clock and is
    corrected by each answer."""
    run, video, first, last, step = job
    game, _ = opened(run)
    ref, _ = opened(video)
    out: List[Answer] = []
    clock, lost = None, 0
    for f in range(first, last, step):
        scene = ref.scene(f)
        index = pg.PointIndex(scene) if scene is not None else None
        if index is not None and (clock is None or lost in LOOK_AGAIN):
            window = (0.0, math.inf) if clock is None else (clock - 5.0, clock + 25.0)
            clock = search(index, game, *window) or clock
        if clock is None:
            continue
        fresh = []
        for aim in AROUND_S:
            i = game.nearest(clock + aim)
            if abs(game.times[i] - clock - aim) > 0.3 or not game.is_play(i):
                continue
            gap, back = pg.cannot_tell("no 3D map from the video around this frame"), None
            if index is not None:
                gap = pg.gap_from_fix(scene, pg.find_camera(index, game.features(i)))
            if gap.ok and aim == 0.0:
                back = pg.one_way(ref.features(f), game, i)._replace(fix=None)
            out.append(Answer(f, i, aim, gap._replace(fix=None), back))
            if gap.ok:
                fresh.append(game.times[i] + gap.ahead)
        lost = 0 if fresh else lost + 1
        if fresh:
            clock = float(np.median(fresh))
        clock += step / video.fps
    return out


def spread(v: Sequence[float]) -> str:
    a = np.abs(np.asarray(v, float))
    a = a[np.isfinite(a)]
    return f"{np.median(a):6.2f} {np.percentile(a, 90):6.2f}" if len(a) else "     -      -"


def report_same(rows: List[Dict]) -> None:
    def table(title: str, keys: Sequence[str], told_only: bool = True) -> None:
        print(title)
        print(f"{'':>28} {'apart':>6} {'pairs':>5} {'n':>4}  " + " ".join(f"{k.split('_')[-1]:>13}" for k in keys))
        for name in sorted({r["src"] for r in rows}) + ["all"]:
            mine = [r for r in rows if name in ("all", r["src"])]
            for s in SPREADS_S + ("all",):
                some = [r for r in mine if s == "all" or abs(r["apart"] - s) < 0.26]
                told = [r for r in some if (r["ok"] or not told_only) and math.isfinite(r[keys[0]])]
                if some and (s == "all" or name == "all"):
                    print(f"{name[-28:]:>28} {s:>6} {len(some):5d} {len(told):4d}  " + " ".join(spread([r[k] for r in told]) for k in keys))

    print("Median and 90th percentile of the error; run-seconds and degrees")
    table("the gap against the sticks", ("ahead", "right", "turn"))
    table("the gap against the frames between", ("t_ahead", "t_right", "t_up", "t_turn", "t_tilt"))
    table("the sticks against the frames between: the error of the stick truth", ("s_ahead", "s_right", "s_turn"), False)


def report_cross(run: str, answers: List[Answer], run_src: Source, video_src: Source) -> Dict[str, List[float]]:
    game, sticks = opened(run_src)
    ref, _ = opened(video_src)
    told = [a for a in answers if a.gap.ok]
    off: Dict[str, List[float]] = {k: [] for k in ("g_ahead", "g_right", "g_turn", "v_ahead", "v_right", "v_up", "v_turn", "v_tilt", "b_ahead", "b_right", "b_up", "b_turn", "b_tilt")}
    by_video: Dict[int, List[Answer]] = {}
    by_game: Dict[int, Dict[int, Answer]] = {}
    for a in told:
        by_video.setdefault(a.video, []).append(a)
        by_game.setdefault(a.game, {})[a.video] = a
    for group in by_video.values():
        for a, b in zip(group, group[1:]):
            move = stick_motion(sticks, game.times[a.game], game.times[b.game]) if b.game > a.game else None
            if move is None:
                continue
            right, ahead = pg.rotated(move[0], move[1], a.gap.turn)
            off["g_ahead"].append(a.gap.ahead - b.gap.ahead - ahead)
            off["g_right"].append(a.gap.right - b.gap.right - right)
            off["g_turn"].append(a.gap.turn - b.gap.turn - move[2])
    # The same game frame against two video frames up to a second apart.
    for seen in by_game.values():
        for f, a in seen.items():
            for f2 in (f + TRACK_STEP, f + 2 * TRACK_STEP):
                scene = ref.scene(f)
                k = None if scene is None else scene.ref + f2 - f
                if f2 not in seen or k is None or k >= len(scene.cams):
                    continue
                b = seen[f2]
                move = sp.player_at(scene.cams[k]) - sp.player_at(scene.cams[scene.ref])
                turn = math.degrees(scene.cams[k, 0] - scene.cams[scene.ref, 0])
                right, ahead = pg.rotated(b.gap.right, b.gap.ahead, -turn)
                off["v_ahead"].append(ahead - a.gap.ahead - move[2])
                off["v_right"].append(right - a.gap.right - move[0])
                off["v_up"].append(b.gap.up - a.gap.up + move[1])
                off["v_turn"].append(b.gap.turn - a.gap.turn - turn)
                off["v_tilt"].append(b.gap.tilt - a.gap.tilt - math.degrees(scene.cams[k, 1] - scene.cams[scene.ref, 1]))
    # The same pair the other way round, in a map with a scale of its own.
    both = [a for a in told if a.back is not None and a.back.ok]
    for a in both:
        right, ahead = pg.rotated(a.back.right, a.back.ahead, a.gap.turn)
        sums = (ahead + a.gap.ahead, right + a.gap.right, a.back.up + a.gap.up, a.back.turn + a.gap.turn, a.back.tilt + a.gap.tilt)
        for k, v in zip(("b_ahead", "b_right", "b_up", "b_turn", "b_tilt"), sums):
            off[k].append(v)
    checked = [pg.both_ways(a.gap, a.back) for a in answers if a.gap.ok and a.back is not None]
    print(f"    told by the video's map {len(checked)} times with the game frame at hand: both maps agree {len(both) - sum(not g.ok for g in checked)}, disagree {sum(not g.ok for g in checked)}, one map only {len(checked) - len(both)}")
    frames = {a.video for a in answers}
    print(f"{run[-16:]:>16} video frames {min(frames) + 1}-{max(frames) + 1}: pairs {len(answers)}, told {len(told)} "
          f"({100 * len(told) / len(answers):.0f}%), video frames with an answer {len(by_video)}/{len(frames)}")
    for k, v in off.items():
        print(f"    {k:8s} n={len(v):4d} {spread(v)}")
    return off


def nearest(job: Tuple[Source, Source, int]) -> Tuple[str, int, int, float, Optional[pg.Gap]]:
    """The game frame closest to a video frame: smallest told distance over the whole run."""
    run, video, f = job
    game, _ = opened(run)
    ref, _ = opened(video)
    scene = ref.scene(f)
    if scene is None:
        return game.name, f, -1, 0.0, None
    index = pg.PointIndex(scene)
    read: Dict[int, pg.Gap] = {}

    def look(i: int) -> None:
        if 0 <= i < len(game.times) and i not in read and game.is_play(i):
            read[i] = pg.gap_from_fix(scene, pg.find_camera(index, game.features(i)))

    for i in range(0, len(game.times), 4):
        look(i)

    def closest() -> Optional[int]:
        good = [(math.hypot(g.ahead, g.right), i) for i, g in read.items() if g.ok]
        return min(good)[1] if good else None

    best = closest()
    if best is None:
        return game.name, f, -1, 0.0, None
    for i in range(best - 4, best + 5):
        look(i)
    best = closest()
    return game.name, f, best, float(game.times[best]), pg.both_ways(read[best], pg.one_way(ref.features(f), game, best))


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("what", choices=("same", "cross", "near"))
    p.add_argument("recordings", nargs="+", help="hand drives (.tsv) or console run folders")
    p.add_argument("--video-dir")
    p.add_argument("--fps", type=float, default=5.0)
    p.add_argument("--cache", required=True)
    p.add_argument("--every", type=float, default=2.0, help="seconds between reference frames of `same`")
    p.add_argument("--video-frames", type=int, nargs="+", default=[60, 600], help="cross: first and last; near: which")
    p.add_argument("--workers", type=int, default=2)
    p.add_argument("--out", help="write the answers as JSON lines")
    args = p.parse_args()
    sources = [Source(r.rstrip("/"), args.cache) for r in args.recordings]
    video = Source(args.video_dir, args.cache, args.fps) if args.video_dir else None
    lines: List[Dict] = []
    with Pool(args.workers, initializer=cv2.setNumThreads, initargs=(1,)) as pool:
        if args.what == "same":
            jobs = []
            for src in sources:
                pairs = same_pairs(src, args.every)
                jobs += [(src, pairs[i : i + 8]) for i in range(0, len(pairs), 8)]
            lines = [r for rows in pool.imap(score_same, jobs) for r in rows]
            report_same(lines)
        elif args.what == "cross":
            first, last = args.video_frames[0] - 1, args.video_frames[-1]
            total: Dict[str, List[float]] = {}
            for src, answers in zip(sources, pool.imap(follow, [(s, video, first, last, TRACK_STEP) for s in sources], 1)):
                name = os.path.basename(src.path)
                for k, v in report_cross(name, answers, src, video).items():
                    total.setdefault(k, []).extend(v)
                for a in answers:
                    row = {k: v for k, v in a.gap._asdict().items() if k not in ("fix", "position_sd")}
                    if a.back is not None and a.back.ok:
                        row.update({f"back_{k}": getattr(a.back, k) for k in ("ahead", "right", "up", "turn", "tilt")})
                    lines.append(dict(run=name, video=a.video + 1, game=a.game, aim=a.aim, sd=float(np.max(a.gap.position_sd)), **row))
            print("all runs")
            for k, v in total.items():
                print(f"    {k:8s} n={len(v):4d} {spread(v)}")
        else:
            for name, f, i, t, gap in pool.imap(nearest, [(s, video, f - 1) for f in args.video_frames for s in sources], 1):
                print(f"video {f + 1} {name[-16:]} frame {i + 1} at {t:.2f} s: {pg.describe(gap) if gap else 'cannot tell'}")
                if gap:
                    row = {k: v for k, v in gap._asdict().items() if k not in ("fix", "position_sd")}
                    lines.append(dict(run=name, video=f + 1, game=i, t=t, sd=float(np.max(gap.position_sd)), **row))
    if args.out:
        with open(args.out, "w", encoding="utf-8") as fh:
            fh.writelines(json.dumps(r) + "\n" for r in lines)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
