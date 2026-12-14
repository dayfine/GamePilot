#!/usr/bin/env python3
"""A route from a series of SV frames, read off their minimaps, with no area map.

  python3 dev/maps/sv_minimap_route.py track FRAMES... [-o track.json]
  python3 dev/maps/sv_minimap_route.py legs RUN_DIR [-o legs.json]
  python3 dev/maps/sv_minimap_route.py explain RUN_DIR --target X,Y [--reach 8]
  python3 dev/maps/sv_minimap_route.py offset FRAME_A FRAME_B

FRAMES are screenshots of any size (a run's frames/*.jpg, ctl shots). RUN_DIR is
a runs folder with frames/index.jsonl and wire.jsonl (or wire.jsonl.gz).

track: each frame's minimap is turned north-up by its green N arc and its land
(the yellow-green ground the minimap draws; water, icons and the view cone left
out) is matched on the land of an earlier frame. The first frame is (0, 0);
places are in 1080p minimap px, x east and y south. A frame with no land in its
minimap has no place.

offset: where frame B's player stands from frame A's, with the compass heading
and distance. This is how a target seen in a hand drive becomes a leg.

legs: the run's stick holds (wire.jsonl), each with the track's places at its
start and end: heading, px, ms, px/s, and "blocked" when the stick was held
and the player did not move.

explain: for a run that missed --target (from the first frame, as offset
prints it): when the track came closest and how far off, how long the hold
went on after that, and whether the heading or the duration was wrong.
"""
import argparse, glob, gzip, json, math, os, sys
import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sv_area_plane import CX, CY, north_angle  # noqa: E402

SIDE = 320  # the north-up minimap picture, 1080p px, centred on the player
R_MAP = 138  # the minimap disc inside its rim
R_PLAYER = 22  # the player dot and arrow
CONE = 0.75  # the view cone's half width over its length
MIN_LAND = 400  # px of land a frame needs to be placed
MIN_SCORE = 0.6
KEY_STEP = 50.0  # a new key frame every so many px
BLOCKED_PX_S = 2.0


def north_up(img):
    """(land, valid) masks of the minimap, north-up, or None with no N arc."""
    nd = north_angle(img)
    if nd is None:
        return None
    s = img.shape[1] / 1920
    n = SIDE // 2
    uy, ux = np.mgrid[-n:n, -n:n].astype(np.float32)
    t = math.radians(nd)
    sx = ux * math.cos(t) - uy * math.sin(t)
    sy = ux * math.sin(t) + uy * math.cos(t)
    pic = cv2.remap(img, (CX + sx) * s, (CY + sy) * s, cv2.INTER_LINEAR)
    hsv = cv2.cvtColor(pic, cv2.COLOR_BGR2HSV).astype(np.int32)
    h, sat, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    r2 = ux * ux + uy * uy
    cone = (sy < 0) & (np.abs(sx) < -sy * CONE)
    land = (h >= 36) & (h <= 62) & (sat >= 70) & (sat <= 150) & (v >= 120) & (v <= 205)
    water = (h >= 84) & (h <= 104) & (sat >= 90) & (v >= 120) & (v <= 215)
    valid = (land | water) & (r2 <= R_MAP ** 2) & (r2 >= R_PLAYER ** 2) & ~cone
    return (land & valid).astype(np.float32), valid.astype(np.float32), (-nd) % 360


def corr(a, b):
    """Cross-correlation of a and b for every shift of b, zero shift at the centre."""
    n = SIDE * 2
    fa, fb = np.fft.rfft2(a, (n, n)), np.fft.rfft2(b, (n, n))
    return np.fft.fftshift(np.fft.irfft2(fa * np.conj(fb), (n, n)))


def shift(key, cur):
    """(dx, dy, score): how far cur's player stands from key's."""
    kl, kv = key
    cl, cv_ = cur
    both = corr(kv, cv_)
    agree = corr(kl, cl) + corr(kv - kl, cv_ - cl)
    land = corr(kl, cl)
    score = np.where((both > 3000) & (land > MIN_LAND / 2), agree / np.maximum(both, 1), 0)
    y, x = np.unravel_index(np.argmax(score), score.shape)
    return x - SIDE, y - SIDE, float(score[y, x])


def track_frames(paths):
    """[{file, heading, x, y, score}], x and y None where a frame has no place."""
    keys, out = [], []
    for p in paths:
        img = cv2.imread(p)
        m = north_up(img) if img is not None else None
        row = {"file": os.path.basename(p), "heading": None, "x": None, "y": None, "score": 0.0}
        out.append(row)
        if m is None:
            continue
        land, valid, row["heading"] = m[0], m[1], round(m[2], 1)
        if land.sum() < MIN_LAND:
            continue
        if not keys:
            keys.append((0.0, 0.0, (land, valid)))
            row.update(x=0.0, y=0.0, score=1.0)
            continue
        best = None
        for kx, ky, k in reversed(keys[-4:]):
            dx, dy, sc = shift(k, (land, valid))
            if best is None or sc > best[2]:
                best = (kx + dx, ky + dy, sc)
        if best[2] < MIN_SCORE:
            continue
        row.update(x=float(best[0]), y=float(best[1]), score=round(best[2], 3))
        if min(math.hypot(best[0] - kx, best[1] - ky) for kx, ky, _ in keys) > KEY_STEP:
            keys.append((best[0], best[1], (land, valid)))
    return out


def compass(dx, dy):
    return math.degrees(math.atan2(dx, -dy)) % 360


def run_frames(run_dir):
    idx = [json.loads(l) for l in open(run_dir + "/frames/index.jsonl")]
    return [run_dir + "/frames/" + i["file"] for i in idx], [i["t_ms"] for i in idx]


def stick_holds(run_dir):
    """[(start_ms, end_ms, (x, y))] of left-stick holds, one per batch."""
    out = []
    wire = run_dir + "/wire.jsonl"
    lines = open(wire) if os.path.exists(wire) else gzip.open(wire + ".gz", "rt")
    for l in lines:
        d = json.loads(l)
        if d["msg"].get("method") != "submit":
            continue
        cmds = d["msg"]["params"]["commands"]
        held = [c for c in cmds if c.get("left_stick", [0, 0]) != [0, 0]]
        if held:
            ms = sum(c["hold_ms"] + c.get("cooldown_ms", 0) for c in cmds)
            out.append((d["t_ms"], d["t_ms"] + ms, tuple(held[0]["left_stick"])))
    return out


def place_at(tr, times, t):
    """The track's place at time t, between the placed frames around it."""
    pts = [(u, r["x"], r["y"]) for u, r in zip(times, tr) if r["x"] is not None]
    before = [p for p in pts if p[0] <= t]
    after = [p for p in pts if p[0] > t]
    if not before or not after:
        return (before or after or [(0, None, None)])[-1 if before else 0][1:]
    a, b = before[-1], after[0]
    f = (t - a[0]) / (b[0] - a[0])
    return a[1] + f * (b[1] - a[1]), a[2] + f * (b[2] - a[2])


def cmd_track(args):
    tr = track_frames(args.frames)
    for r in tr:
        if r["x"] is None:
            print(r["file"], "heading", r["heading"], "no place")
        else:
            d = math.hypot(r["x"], r["y"])
            print("%s heading %5.1f at (%+6.1f, %+6.1f): %5.1f px at %5.1f deg from the first, score %.2f"
                  % (r["file"], r["heading"], r["x"], r["y"], d, compass(r["x"], r["y"]), r["score"]))
    if args.o:
        json.dump(tr, open(args.o, "w"), indent=1)


def cmd_offset(args):
    b = track_frames([args.a, args.b])[1]
    if b["x"] is None:
        sys.exit("frame B has no place from frame A")
    print("B is at (%+.1f, %+.1f) from A: %.1f px at %.1f deg, score %.2f"
          % (b["x"], b["y"], math.hypot(b["x"], b["y"]), compass(b["x"], b["y"]), b["score"]))


def run_legs(run_dir):
    paths, times = run_frames(run_dir)
    tr = track_frames(paths)
    legs = []
    for t0, t1, stick in stick_holds(run_dir):
        a, b = place_at(tr, times, t0), place_at(tr, times, t1)
        leg = {"start_ms": t0, "ms": round(t1 - t0), "stick": stick, "from": a, "to": b}
        if a[0] is not None and b[0] is not None:
            d = math.hypot(b[0] - a[0], b[1] - a[1])
            leg.update(px=round(d, 1), heading=round(compass(b[0] - a[0], b[1] - a[1]), 1),
                       px_s=round(d * 1000 / (t1 - t0), 1))
            leg["blocked"] = t1 - t0 >= 1000 and leg["px_s"] < BLOCKED_PX_S
        legs.append(leg)
    return tr, times, legs


def cmd_legs(args):
    _, _, legs = run_legs(args.run_dir)
    for l in legs:
        if "px" not in l:
            print("%7.0f ms hold %5d ms: no place" % (l["start_ms"], l["ms"]))
        else:
            print("%7.0f ms hold %5d ms: %5.1f px at %5.1f deg, %4.1f px/s%s"
                  % (l["start_ms"], l["ms"], l["px"], l["heading"], l["px_s"], ", BLOCKED" if l["blocked"] else ""))
    if args.o:
        json.dump(legs, open(args.o, "w"), indent=1)


def cmd_explain(args):
    tx, ty = [float(v) for v in args.target.split(",")]
    tr, times, legs = run_legs(args.run_dir)
    pts = [(u, r["x"], r["y"]) for u, r in zip(times, tr) if r["x"] is not None]
    if not pts:
        sys.exit("no frame has a place")
    print("target: %.1f px at %.1f deg from the first frame" % (math.hypot(tx, ty), compass(tx, ty)))
    u, x, y = min(pts, key=lambda p: math.hypot(p[1] - tx, p[2] - ty))
    miss = math.hypot(x - tx, y - ty)
    print("closest: %.1f px off at %.0f ms, at (%+.1f, %+.1f); the target was then at %.0f deg"
          % (miss, u, x, y, compass(tx - x, ty - y)))
    for l in legs:
        if "px" not in l or not (l["start_ms"] <= u <= l["start_ms"] + l["ms"]):
            continue
        after = l["start_ms"] + l["ms"] - u
        want = compass(tx - l["from"][0], ty - l["from"][1])
        print("in the hold from %.0f ms (%d ms, %.1f deg, %.1f px/s): closest %.0f ms in, held %.0f ms more"
              % (l["start_ms"], l["ms"], l["heading"], l["px_s"], u - l["start_ms"], after))
        print("  heading to the target from the hold's start: %.1f deg (walked %.1f, off by %+.1f)"
              % (want, l["heading"], (l["heading"] - want + 180) % 360 - 180))
        if miss <= args.reach and after > 500:
            print("  WHY: right heading, held too long: cut the hold to about %.0f ms" % (u - l["start_ms"]))
        elif miss > args.reach:
            print("  WHY: the line passes %.1f px from the target: turn to %.1f deg" % (miss, want))
    lost = [f for f in tr if f["x"] is None and f["heading"] is not None]
    if lost:
        print("no land in the minimap from %s on: off the map's ground (water)" % lost[0]["file"])
    for l in legs:
        if l.get("blocked"):
            print("BLOCKED in the hold from %.0f ms at (%+.1f, %+.1f)" % (l["start_ms"], l["to"][0], l["to"][1]))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("track"); p.add_argument("frames", nargs="+"); p.add_argument("-o"); p.set_defaults(f=cmd_track)
    p = sub.add_parser("offset"); p.add_argument("a"); p.add_argument("b"); p.set_defaults(f=cmd_offset)
    p = sub.add_parser("legs"); p.add_argument("run_dir"); p.add_argument("-o"); p.set_defaults(f=cmd_legs)
    p = sub.add_parser("explain"); p.add_argument("run_dir"); p.add_argument("--target", required=True)
    p.add_argument("--reach", type=float, default=8.0); p.set_defaults(f=cmd_explain)
    args = ap.parse_args()
    args.f(args)


if __name__ == "__main__":
    main()
