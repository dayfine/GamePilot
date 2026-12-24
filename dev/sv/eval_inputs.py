#!/usr/bin/env python3
"""One table of how well sticks are inferred, over every recording of input_recordings.json.

Accuracy is always given with the share of steps it covers: steps are ranked by their
confidence and the best 100, 90, 75 and 50 percent are scored, so that a method cannot look
better by calling more steps unsure.

    sticks   error against the recorded sticks, for hand drives and console runs
    maps     the sticks from frame pairs against the 3D maps (scene_track.py), which needs no
             recorded sticks. On recordings that have them the check is itself scored: how
             often it speaks up where the sticks are wrong, and where they are right.

    places   where the inferred sticks lead between two places that a recording with known sticks
             passes too (shared_places.py), over all steps, unsure ones included. The pairs of
             recordings are listed in input_recordings.json. When the checked recording has
             sticks as well, its own sticks are led through the same places: their error is that
             of the check.

Two other checks were tried and dropped, because they hardly ever spoke up where the sticks were
wrong: one half of the picture's tiles against the other, and the recording read backwards.

    python3 dev/sv/eval_inputs.py --library FOLDER --cache FOLDER --methods pairs maps --against-maps --places

A step is `wrong` when the left stick is off by more than WRONG_WALK, as far as two full
pushes WRONG_SIDE_DEG apart; running read as standing and the reverse count too.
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
import console_run_inputs as cri
import frame_matches as fm
import infer_inputs as ii
import recordings as rc
import scene_track as st
import score_inputs as si
import shared_places as pl
import video_odometry as vo

KEPT = (1.0, 0.9, 0.75, 0.5)
WRONG_WALK = 2 * math.sin(math.radians(si.WRONG_SIDE_DEG / 2))
# Turn, degrees per second, that two readings of the same step may differ by.
WRONG_TURN = 10.0
# Seconds between two places of a landing.
APART_S = ((3, 7), (8, 16), (18, 30))


class Item(NamedTuple):
    name: str
    group: str
    path: str
    kind: str  # hand, console or video
    fps: float
    cache: str
    maps: bool  # whether to make 3D maps of it, which is slow


def listed(list_path: str, library: str, cache: str) -> List[Item]:
    with open(list_path, encoding="utf-8") as fh:
        rows = json.load(fh)["recordings"]
    out = []
    for r in rows:
        kind = next(k for k in ("hand", "console", "video") if k in r)
        out.append(Item(r["name"], r["group"], os.path.join(library, r[kind]), kind, float(r.get("fps", 0)), cache, r.get("maps", True)))
    return out


def place(item: Item, folder: str, suffix: str) -> str:
    os.makedirs(os.path.join(item.cache, folder), exist_ok=True)
    return os.path.join(item.cache, folder, item.name + suffix)


def recording(item: Item) -> rc.Recording:
    maps = os.path.join(item.cache, "maps")
    if item.kind == "hand":
        return rc.hand_drive(item.path + ".tsv", maps)
    if item.kind == "console":
        return rc.console_run(item.path, maps)
    return rc.video(item.path, item.fps, maps, os.path.basename(item.path))


def matches(item: Item) -> Dict[str, np.ndarray]:
    rec = recording(item)
    return fm.load_or_extract(place(item, "matches", ".npz"), list(zip(rec.times.tolist(), rec.paths)))


def sticks_file(item: Item) -> Optional[str]:
    if item.kind == "video":
        return None
    if item.kind == "hand":
        return item.path + ".tsv"
    path = place(item, "sticks", ".tsv")
    if not os.path.exists(path):
        cri.write_inputs(item.path, path)
    return path


# --- readings of a recording -----------------------------------------------------------


def look(item: Item) -> ii.Seen:
    """What frame pairs alone show, without the maps."""
    path = place(item, "seen", ".npz")
    if not os.path.exists(path):
        np.savez(path, **ii.see(matches(item))._asdict())
    return ii.Seen(**np.load(path))


def methods_for(item: Item, methods: Sequence[str]) -> List[str]:
    """Those of the methods that this code can run on the recording or that left readings of it."""
    here = {"pairs", "maps"} if item.maps else {"pairs"}
    return [m for m in methods if m in here or os.path.exists(place(item, os.path.join("inputs", m), ".npz"))]


def read_sticks(item: Item, method: str) -> ii.Inputs:
    path = place(item, os.path.join("inputs", method), ".npz")
    if not os.path.exists(path):
        track = st.recording_track(recording(item)) if method == "maps" else None
        np.savez(path, **ii.infer(matches(item), track)._asdict())
    return ii.Inputs(**np.load(path))


# --- comparisons -------------------------------------------------------------------------


class Steps(NamedTuple):
    """Per step of gameplay: confidence, how far the left stick and the turn are off."""

    confidence: np.ndarray
    walk: np.ndarray
    turn: np.ndarray  # degrees per second
    ran: np.ndarray  # share of the step the player's stick was held to run
    read: np.ndarray  # the same for the inferred stick


def against_sticks(item: Item, inputs: ii.Inputs) -> Steps:
    clock = np.arange(float(inputs.start[0]), float(inputs.end[-1]), si.STEP_S)
    true, read = si.recorded_track(sticks_file(item), clock), si.inferred_track(inputs, clock)
    k = np.clip(np.searchsorted(inputs.end, clock, side="right"), 0, len(inputs.end) - 1)
    many = np.maximum(np.bincount(k, minlength=len(inputs.end)), 1)

    def mean(v: np.ndarray) -> np.ndarray:
        return np.bincount(k, v, minlength=len(inputs.end)) / many

    on = inputs.gameplay.astype(bool)
    walk = np.hypot(mean(true.lx - read.lx), mean(true.ly - read.ly))
    turn = np.abs(mean(cr.yaw_rate(true.rx) - cr.yaw_rate(read.rx)))
    sure = np.minimum(np.nan_to_num(inputs.left_confidence), np.nan_to_num(inputs.right_confidence))
    return Steps(sure[on], walk[on], turn[on], mean(true.moving)[on], mean(read.moving)[on])


def kept_mean(confidence: np.ndarray, value: np.ndarray, share: float) -> float:
    """Mean over the `share` of steps with the highest confidence. Steps with the same
    confidence are kept in equal parts, so their order does not matter."""
    room = share * len(value)
    total, left = 0.0, room
    for c in np.unique(confidence)[::-1]:
        same = value[confidence == c]
        part = min(1.0, left / len(same))
        total, left = total + part * same.sum(), left - part * len(same)
        if left <= 1e-9:
            break
    return float(total / max(room, 1e-9))


def against_maps(seen: ii.Seen, track: st.MapTrack, t: np.ndarray, play: np.ndarray) -> Dict[str, np.ndarray]:
    """Where a reading made without the maps and the maps both tell a step, and where they differ."""
    speed = np.hypot(track.right, track.ahead)
    runs, stands = speed >= ii.MAP_RUNS, speed < ii.MAP_STANDS
    sure = np.minimum(np.nan_to_num(seen.left_confidence), seen.turn_confidence)[1:] >= ii.LOW_CONFIDENCE
    told = track.known & (runs | stands) & sure & play[1:] & play[:-1]
    x, y = (np.where(runs, v / np.maximum(speed, 1e-6), 0.0) for v in (track.right, track.ahead))
    walk = np.hypot(seen.left_x[1:] - x, seen.left_y[1:] - y)
    turn = np.abs(np.diff(seen.yaw) - track.yaw) / np.diff(t)
    return {"told": told, "walk": told & (np.nan_to_num(walk) > WRONG_WALK), "turn": told & (turn > WRONG_TURN)}


def pair_errors(item: Item) -> Tuple[np.ndarray, np.ndarray]:
    """Per step between frames: is the left stick, and the turn, read from pairs wrong?"""
    inputs = read_sticks(item, "pairs")
    steps = against_sticks(item, inputs._replace(gameplay=np.ones(len(inputs.start), bool)))
    return steps.walk > WRONG_WALK, steps.turn > WRONG_TURN


# --- report ------------------------------------------------------------------------------


def sticks_job(job: Tuple[Item, str]) -> Steps:
    return against_sticks(job[0], read_sticks(*job))


def maps_job(item: Item) -> Dict[str, np.ndarray]:
    data = matches(item)
    t, play = data["t"], data["play"]
    found = against_maps(look(item), st.recording_track(recording(item)), t, play)
    if item.kind != "video":
        found["walk_wrong"], found["turn_wrong"] = pair_errors(item)
    found["play"] = play[1:] & play[:-1]
    return found


def joined(rows: Sequence[Steps]) -> Steps:
    return Steps(*(np.concatenate(v) for v in zip(*rows)))


def sticks_line(name: str, method: str, s: Steps) -> str:
    unsure = 100 * (s.confidence < ii.LOW_CONFIDENCE).mean()
    off = s.walk > WRONG_WALK
    stood = off & (s.ran > 0.5) & (s.read <= 0.5)
    wrong = [100 * kept_mean(s.confidence, off & ~stood, k) for k in KEPT]
    still = [100 * kept_mean(s.confidence, stood, k) for k in KEPT]
    turn = [kept_mean(s.confidence, s.turn, k) for k in KEPT]
    return (f"{name:>26} {method:>8} {len(s.walk):6d} {unsure:6.1f}  " + " ".join(f"{v:5.1f}" for v in wrong)
            + "   " + " ".join(f"{v:5.1f}" for v in still) + "   " + " ".join(f"{v:5.2f}" for v in turn))


def report_sticks(items: Sequence[Item], methods: Sequence[str], pool) -> None:
    jobs = [(i, m) for i in items if i.kind != "video" for m in methods_for(i, methods)]
    found = dict(zip([(i.name, m) for i, m in jobs], pool.imap(sticks_job, jobs, 1)))
    head = " ".join(f"{100 * k:4.0f}%" for k in KEPT)
    print("Against the recorded sticks, over the given share of steps, the most confident first.")
    print("wrong: % of steps read as a run that went another way or was none. still: % held to run but read")
    print("as standing, which is also what a player blocked by a rock looks like. turn: mean error, deg/s.")
    print(f"{'':>41} {'':>6}  {'wrong':<23}   {'still':<23}   turn")
    print(f"{'':>26} {'method':>8} {'steps':>6} {'unsure':>6}  {head}   {head}   {head}")
    for group in dict.fromkeys(i.group for i, _ in jobs):
        names = [i.name for i in items if i.group == group and i.kind != "video"]
        for n in names:
            for m in methods:
                if (n, m) not in found:
                    continue
                print(sticks_line(n, m, found[n, m]))
        for m in methods:
            if all((n, m) in found for n in names):
                print(sticks_line(group.upper(), m, joined([found[n, m] for n in names])))
            else:
                print(f"{group.upper():>26} {m:>8}  not read for all of them")


def report_video(items: Sequence[Item], methods: Sequence[str]) -> None:
    videos = [i for i in items if i.kind == "video"]
    if videos:
        print("\nVideo sections, no recorded sticks: what is read, not how well.")
        print(f"{'':>26} {'method':>8} {'steps':>6} {'unsure':>6}  running  off ahead >20 deg  turning")
    for item in videos:
        for m in methods_for(item, methods):
            q = read_sticks(item, m)
            on = q.gameplay.astype(bool)
            sure = on & (np.minimum(np.nan_to_num(q.left_confidence), q.right_confidence) >= ii.LOW_CONFIDENCE)
            run = sure & (np.hypot(q.left_x, q.left_y) > si.MOVING)
            side = run & (np.abs(np.degrees(np.arctan2(q.left_x, q.left_y))) > 20)
            turns = sure & (np.abs(q.right_x) > 0)
            print(f"{item.name:>26} {m:>8} {on.sum():6d} {100 * (on & ~sure).sum() / max(1, on.sum()):6.1f}  "
                  f"{100 * run.sum() / max(1, sure.sum()):6.1f}% {100 * side.sum() / max(1, run.sum()):14.1f}% {100 * turns.sum() / max(1, sure.sum()):13.1f}%")


def report_maps(items: Sequence[Item], pool) -> None:
    print("\nSticks from frame pairs against the 3D maps. told: % of steps both are sure of; walk, turn: % of")
    print("those where they differ. With recorded sticks also: % of the steps told whose sticks are wrong, and")
    print("how often the maps differ on a wrong step and on a right one.")
    print(f"{'':>26} {'steps':>6} {'told':>6} {'walk':>6} {'turn':>6}   {'wrong':>6} {'on wrong':>8} {'on right':>8}")

    def share(part: np.ndarray, whole: np.ndarray) -> float:
        return 100 * part.sum() / max(1, whole.sum())

    items = [i for i in items if i.maps]
    for item, f in zip(items, pool.imap(maps_job, items, 1)):
        told = f["told"]
        line = f"{item.name:>26} {f['play'].sum():6d} {share(told, f['play']):6.1f} {share(f['walk'], told):6.1f} {share(f['turn'], told):6.1f}"
        if "walk_wrong" in f:
            wrong, right = told & f["walk_wrong"], told & ~f["walk_wrong"]
            line += f"   {share(wrong, told):6.1f} {share(f['walk'] & wrong, wrong):8.0f} {share(f['walk'] & right, right):8.1f}"
        print(line, flush=True)


def track_of(item: Item, method: str) -> Tuple[si.Track, float]:
    """Sticks along a recording and the time of the first; `method` is recorded or an inference."""
    if method == "recorded":
        return si.recorded_track(sticks_file(item), np.arange(0, recording(item).times[-1], si.STEP_S)), 0.0
    inputs = read_sticks(item, method)
    clock = np.arange(float(inputs.start[0]), float(inputs.end[-1]), si.STEP_S)
    return si.inferred_track(inputs, clock), float(clock[0])


def places_job(job: Tuple[Item, Item, Sequence[str]]) -> List[str]:
    item, other, methods = job
    a, b = recording(item), recording(other)
    found = pl.places(a, b, place(item, "places", f"-{other.name}.json"))
    breaks = pl.not_play(a), pl.not_play(b)
    lines = [f"{item.name} by {other.name}: {len(found)} places"]
    for method in ([] if item.kind == "video" else ["recorded"]) + methods_for(item, methods):
        for least, most in APART_S:
            rows = pl.landings(found, a.times, b.times, *track_of(item, method), *track_of(other, "recorded"), least, most, breaks)
            if not rows:
                continue
            off = np.array([(r["ahead"], r["right"], r["turn"], r["length"]) for r in rows])
            middle, mean = np.median(np.abs(off), axis=0), off.mean(axis=0)
            lines.append(f"{'':>17} {method:>8} {least:3d}-{most:<2d} s {len(rows):5d} {mean[3]:7.1f}   {middle[0]:6.2f} {middle[1]:6.2f} {middle[2]:6.1f}"
                         f"   {mean[0]:+6.2f} {mean[1]:+6.2f} {mean[2]:+6.1f}")
    return lines


def report_places(items: Sequence[Item], pairs: Sequence[Sequence[str]], methods: Sequence[str], pool) -> None:
    by_name = {i.name: i for i in items}
    jobs = [(by_name[a], by_name[b], methods) for a, b in pairs if a in by_name and b in by_name]
    print("\nWhere sticks lead between two places another recording passes too, against that one's sticks.")
    print("Off by, in seconds of running and degrees: middle size, then mean (ahead + is too far).")
    print(f"{'':>17} {'sticks':>8} {'apart':>8} {'n':>5} {'run':>7}   {'ahead':>6} {'right':>6} {'turn':>6}   {'ahead':>6} {'right':>6} {'turn':>6}")
    for lines in pool.imap(places_job, jobs, 1):
        print("\n".join(lines), flush=True)


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--library", required=True, help="folder the listed paths start from")
    p.add_argument("--cache", required=True, help="folder for matches, maps and readings, made when missing")
    p.add_argument("--list", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "input_recordings.json"))
    p.add_argument("--only", nargs="+", default=[], help="names or groups")
    p.add_argument("--methods", nargs="+", default=["pairs"],
                   help="pairs, maps, or the name of a folder of readings in CACHE/inputs")
    p.add_argument("--against-maps", action="store_true", help="also compare pairs with the 3D maps; slow when maps are missing")
    p.add_argument("--places", action="store_true", help="also check places shared with recordings that have sticks; slow the first time")
    p.add_argument("--workers", type=int, default=2)
    args = p.parse_args()
    items = [i for i in listed(args.list, args.library, args.cache) if not args.only or {i.name, i.group} & set(args.only)]
    with Pool(args.workers, initializer=cv2.setNumThreads, initargs=(1,)) as pool:
        report_sticks(items, args.methods, pool)
        report_video(items, args.methods)
        if args.against_maps:
            report_maps(items, pool)
        if args.places:
            with open(args.list, encoding="utf-8") as fh:
                report_places(items, json.load(fh)["places"], args.methods, pool)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
