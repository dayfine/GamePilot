"""Full-frame landmark pictures for core.keyframe_match@1 (SV Area Zero, station 1 to the rock spot), cut and gated offline.

The daemon resizes every reference to the 640x360 work frame and masks it as it masks the frame (the walk's box less
the player's column and the minimap). A crop is therefore stretched and loses its middle. A full-frame reference is
not: a console frame with everything but the landmark blacked out, the landmark where it stood in that frame, so the
daemon's resize is 1:1 and its mask falls where it falls on the frame.

  poses OUT.json        every source run's frames with their pose on the scaled plane (perception.py's poses)
  locate POSES OUT      each old crop found in every frame at its own size (SIFT, no mask, no stretch): its box
  cut POSES LOC         candidate references from the training runs' frames where the crop was found -> CUT_DIR
  fits POSES OUT        every candidate (and the old pictures) fitted to every frame as the daemon fits them
  pick FITS             per landmark, the candidate with the best hit rate in view on the training runs at <= 1%
                        false holds, with the scale window and inlier spread that reject degenerate fits
  gate FITS             the picked pictures on the held-out runs (99.58-1, 99.47-4)

Held out: 99.58-1 (x1) and 99.47-4. Hits count with inliers >= the plan's, scale in [MIN_SCALE, MAX_SCALE] and, for
the spread, the inliers' extent in the reference (px at 640 wide) >= MIN_SPREAD.
"""

import argparse
import json
import math
import os
import sys
from multiprocessing import Pool

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import perception as P  # noqa: E402
import position_replay as pr  # noqa: E402

W, H = pr.W, pr.H
HELD_OUT = ("99.58-1", "99.47-4")
CUT_DIR = "/tmp/claude-501/lm/cut"
MIN_SCALE, MAX_SCALE = 0.3, 3.0
MIN_SPREAD = 40.0
LOCATE_MIN = int(os.environ.get("LOCATE_MIN", "8"))
OUT_OF_VIEW = P.OUT_OF_VIEW
# The old crops (cut from 1920-wide frames), the plane landmark each shows, the plan's inliers.
CROPS = [
    ("area-zero-station-2-big-tree.png", "big-tree", 15),
    ("area-zero-ledge-top-tree.png", "ledge-tree", 15),
    ("area-zero-rock-spot-arch-pillar.png", "stone-arch", 15),
    ("area-zero-arch-pillar-waterfall.png", "tall-waterfall", 15),
    ("area-zero-rock-spot-rock-beam.png", "item-beam", 15),
    ("area-zero-rock-spot-trunk-rock.png", "big-tree", 15),
]
# Seeds cut by eye from training frames (source, frame index in poses, box at 640x360): each is found in every frame as
# the old crops are, and the frames it is found in give the candidates.
SEEDS = [
    ("seed-big-tree-a", "big-tree", "99.58-2", 160, (150, 0, 450, 235)),
    ("seed-big-tree-b", "big-tree", "99.58-2", 168, (60, 0, 500, 235)),
    ("seed-rim-boulder", "rim-boulder", "99.58-2", 64, (405, 0, 640, 215)),
    ("seed-stone-arch", "stone-arch", "99.58-2", 96, (125, 10, 330, 240)),
]
SOURCES_47 = [1, 2, 4, 5, 6]
TURN_MS = 2500


def all_crops():
    """(name, landmark, path, shrink) of every old crop and seed."""
    out = [(n, lid, os.path.join(P.ASSETS, n), 3) for n, lid, _ in CROPS]
    return out + [(n + ".png", lid, os.path.join(CUT_DIR, "seeds", n + ".png"), 1) for n, lid, _, _, _ in SEEDS]


def seeds(poses_path):
    rows = json.load(open(poses_path))
    os.makedirs(os.path.join(CUT_DIR, "seeds"), exist_ok=True)
    for n, lid, src, i, (x0, y0, x1, y1) in SEEDS:
        r = [x for x in rows if x["src"] == src][i]
        cv2.imwrite(os.path.join(CUT_DIR, "seeds", n + ".png"), work(r["path"])[y0:y1, x0:x1])


def poses(out):
    d = {"drive": P.drive_poses()}
    for i in SOURCES_47:
        d["99.47-%d" % i] = P.stick_poses("2026-12-16-99.47-area-zero-rock-spot-aligned-b-testing-%d" % i,
                                          "99.47-area-zero-rock-spot-aligned-b")
    for key, run, k in P.GOAL_RUNS:
        d[key] = P.goal_poses(run, k)
    # trusted: the drive and the stick runs' frames, and a goal walk's before its first battle and its look round (after
    # them its reckoned place and heading drift by seconds and tens of degrees)
    # and not within TURN_MS of a straight's start, while the camera still turns to the straight's heading
    until, turns = {}, {}
    for key, run, k in P.GOAL_RUNS:
        _, anchors, battles = P.goal_anchors(run, k)
        ends = [b[0] for b in battles] + [a[0] for a in anchors if a[4]]
        until[key] = min(ends) if ends else float("inf")
        turns[key] = [anchors[0][0]] + [b[0] for a, b in zip(anchors, anchors[1:]) if a[3] != b[3]] if anchors else []

    def trusted(s, t):
        return t < until.get(s, float("inf")) and not any(0 <= t - t0 <= TURN_MS for t0 in turns.get(s, []))

    rows = [{"src": s, "path": p, "t": int(t), "x": x, "y": y, "h": h, "trusted": trusted(s, t)}
            for s, v in d.items() for p, t, x, y, h in v]
    json.dump(rows, open(out, "w"))
    print(len(rows), "frames", file=sys.stderr)


# ---- SIFT at work size, with and without the daemon's mask ---------------------------------

_sift = None


def sift():
    global _sift
    if _sift is None:
        _sift = cv2.SIFT_create(pr.FEATURES)
    return _sift


def work(path):
    im = cv2.imread(path)
    if im is None:
        return None
    if im.shape[1] != W:
        im = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA)
    return im


def feats(im, mask=None):
    k, d = sift().detectAndCompute(cv2.cvtColor(im, cv2.COLOR_BGR2GRAY), mask)
    return np.float32([p.pt for p in k]).reshape(-1, 2), d


_bf = None


def fit_full(frame, ref):
    """(inliers, dx px, scale, spread px in the reference) of the frame fitted onto the reference, as the daemon."""
    global _bf
    if _bf is None:
        _bf = cv2.BFMatcher(cv2.NORM_L2)
    (k1, d1), (k2, d2) = frame, ref
    if d1 is None or d2 is None or len(k1) < 3 or len(k2) < 3:
        return 0, 0.0, 0.0, 0.0
    good = [m for m, n in (p for p in _bf.knnMatch(d1, d2, k=2) if len(p) == 2) if m.distance < pr.RATIO * n.distance]
    if len(good) < 4:
        return 0, 0.0, 0.0, 0.0
    a = k1[[m.queryIdx for m in good]]
    b = k2[[m.trainIdx for m in good]]
    A, inl = cv2.estimateAffinePartial2D(a, b, method=cv2.RANSAC, ransacReprojThreshold=pr.RANSAC_PX)
    if A is None:
        return 0, 0.0, 0.0, 0.0
    inl = inl.ravel().astype(bool)
    pts = b[inl]
    spread = float(np.sqrt(np.mean(np.sum((pts - pts.mean(axis=0)) ** 2, axis=1)))) if len(pts) else 0.0
    c = A @ np.array([W / 2, H / 2, 1.0])
    return int(inl.sum()), float(c[0] - W / 2), float(math.hypot(A[0, 0], A[1, 0])), spread


# ---- locate the old crops at their own size ------------------------------------------------

CROP_F = {}


def init_crops():
    global CROP_F
    for name, _, path, k in all_crops():
        im = cv2.imread(path)
        im = cv2.resize(im, (im.shape[1] // k, im.shape[0] // k), interpolation=cv2.INTER_AREA)
        CROP_F[name] = (feats(im), im.shape[1], im.shape[0])


def locate_job(path):
    im = work(path)
    if im is None:
        return {}
    f = feats(im)
    out = {}
    for name, ((k2, d2), cw, ch) in CROP_F.items():
        # crop -> frame
        if f[1] is None or d2 is None or len(k2) < 3:
            continue
        good = [m for m, n in (p for p in cv2.BFMatcher(cv2.NORM_L2).knnMatch(d2, f[1], k=2) if len(p) == 2)
                if m.distance < pr.RATIO * n.distance]
        if len(good) < 5:
            continue
        a = k2[[m.queryIdx for m in good]]
        b = f[0][[m.trainIdx for m in good]]
        A, inl = cv2.estimateAffinePartial2D(a, b, method=cv2.RANSAC, ransacReprojThreshold=pr.RANSAC_PX)
        if A is None or inl.sum() < LOCATE_MIN:
            continue
        s = math.hypot(A[0, 0], A[1, 0])
        if not 0.25 <= s <= 4.0:
            continue
        corners = np.array([[0, 0, 1], [cw, 0, 1], [cw, ch, 1], [0, ch, 1]], float) @ A.T
        x0, y0 = corners.min(axis=0)
        x1, y1 = corners.max(axis=0)
        out[name] = [int(inl.sum()), round(s, 3), [round(float(x0)), round(float(y0)), round(float(x1)), round(float(y1))]]
    return out


def locate(poses_path, out):
    rows = json.load(open(poses_path))
    with Pool(8, initializer=init_crops) as pool:
        res = pool.map(locate_job, [r["path"] for r in rows], chunksize=4)
    for r, h in zip(rows, res):
        r["found"] = h
    json.dump(rows, open(out, "w"))
    for name, lid, _, _ in all_crops():
        n = [r for r in rows if name in r["found"]]
        print("%-40s found in %4d frames (%s)" % (name, len(n), ", ".join(
            "%s %d" % (s, sum(1 for r in n if r["src"] == s)) for s in sorted({r["src"] for r in n}))))


# ---- candidate references ------------------------------------------------------------------


def blackout(im, box, pad=6):
    x0, y0, x1, y1 = box
    x0, y0 = max(0, x0 - pad), max(0, y0 - pad)
    x1, y1 = min(W, x1 + pad), min(H, y1 + pad)
    out = np.zeros_like(im)
    out[y0:y1, x0:x1] = im[y0:y1, x0:x1]
    return out, (x0, y0, x1, y1)


def kept_share(box):
    """Share of the box the daemon's mask keeps."""
    x0, y0, x1, y1 = box
    m = pr.MASK[max(0, y0):max(0, y1), max(0, x0):max(0, x1)]
    return float((m > 0).mean()) if m.size else 0.0


def cut(loc_path, per=10):
    rows = json.load(open(loc_path))
    os.makedirs(CUT_DIR, exist_ok=True)
    index = []
    only = os.environ.get("ONLY")
    for name, lid, _, _ in all_crops():
        if only and only not in name:
            continue
        p = P.plane()
        at = P.landmark_at(p, lid)
        cands = []
        for r in rows:
            if r["src"] in HELD_OUT or name not in r["found"]:
                continue
            inl, s, box = r["found"][name]
            box = [max(0, box[0]), max(0, box[1]), min(W, box[2]), min(H, box[3])]
            if (box[2] - box[0]) < 24 or (box[3] - box[1]) < 24 or kept_share(box) < 0.6:
                continue
            rng = math.hypot(at[0] - r["x"], at[1] - r["y"])
            cands.append((inl, rng, r, box))
        # spread over range: best by inliers in each range bucket
        cands.sort(key=lambda c: -c[0])
        picked, seen = [], set()
        for inl, rng, r, box in cands:
            b = int(rng // 2.0)
            if b in seen or len(picked) >= per:
                continue
            seen.add(b)
            picked.append((inl, rng, r, box))
        for inl, rng, r, box in cands:
            if len(picked) >= per:
                break
            if all(c[2] is not r for c in picked) and all(abs(c[1] - rng) > 0.5 or c[2]["src"] != r["src"] for c in picked):
                picked.append((inl, rng, r, box))
        for i, (inl, rng, r, box) in enumerate(picked):
            im = work(r["path"])
            ref, b = blackout(im, box)
            fn = "%s-c%d.png" % (name[:-4], i)
            cv2.imwrite(os.path.join(CUT_DIR, fn), ref)
            u = (b[0] + b[2]) / 2.0 - W / 2.0
            index.append({"file": fn, "crop": name, "landmark": lid, "src": r["src"], "frame": r["path"], "box": list(b),
                          "found_inliers": inl, "range_s": round(rng, 1), "at_px": round(u, 1),
                          "at_deg": round(math.degrees(math.atan(u / P.FOCAL_640)), 1)})
            print("%-44s %-8s range %4.1f inliers %3d box %s" % (fn, r["src"], rng, inl, b))
    json.dump(index, open(os.path.join(CUT_DIR, "index.json"), "w"), indent=1)


# ---- daemon-style fits of every candidate ----------------------------------------------------

REFS = {}


def init_refs(paths):
    global REFS
    for p in paths:
        im = work(p)
        REFS[p] = feats(im, pr.MASK) if im is not None else (np.zeros((0, 2), np.float32), None)


def fits_job(args):
    path, refs = args
    im = work(path)
    if im is None:
        return [(0, 0.0, 0.0, 0.0)] * len(refs)
    f = feats(im, pr.MASK)
    return [fit_full(f, REFS[r]) for r in refs]


def fits(poses_path, out, extra=()):
    rows = json.load(open(poses_path))
    index = json.load(open(os.path.join(CUT_DIR, "index.json")))
    refs = [os.path.join(CUT_DIR, c["file"]) for c in index] + [os.path.join(P.ASSETS, n) for n, _, _ in CROPS] + list(extra)
    with Pool(8, initializer=init_refs, initargs=(refs,)) as pool:
        res = pool.map(fits_job, [(r["path"], refs) for r in rows], chunksize=4)
    with open(out, "w") as f:
        for r, hits in zip(rows, res):
            r = dict(r)
            r["hits"] = {os.path.basename(p): [i, round(dx, 1), round(s, 3), round(sp, 1)] for p, (i, dx, s, sp) in zip(refs, hits) if i >= 6}
            f.write(json.dumps(r) + "\n")


# ---- pick and gate -----------------------------------------------------------------------------


def holds(hit, need, spread=True):
    return hit is not None and hit[0] >= need and MIN_SCALE <= hit[2] <= MAX_SCALE and (not spread or hit[3] >= MIN_SPREAD)


def evaluate(rows, name, lid, need, max_range, at_deg, srcs, spread=True, view=P.HALF_VIEW):
    """In view within max_range: hit rate; out of view (beyond OUT_OF_VIEW): false holds; bearing error of hits."""
    at = P.landmark_at(P.plane(), lid)
    inview = hits = out = false = 0
    berr = []
    for r in rows:
        if r["src"] not in srcs:
            continue
        rng = math.hypot(at[0] - r["x"], at[1] - r["y"])
        off = P.wrap(P.bearing((r["x"], r["y"]), at) - r["h"])
        h = r["hits"].get(name)
        ok = holds(h, need, spread)
        if abs(off) <= view and rng <= max_range:
            inview += 1
            hits += ok
            if ok:
                u = (math.tan(math.radians(at_deg)) * P.FOCAL_640 - h[1]) / max(h[2], 1e-6)
                berr.append(abs(P.wrap(math.degrees(math.atan(u / P.FOCAL_640)) - off)))
        elif abs(off) > OUT_OF_VIEW:
            out += 1
            false += ok
    return inview, hits, out, false, (float(np.median(berr)) if berr else float("nan"))


NEEDS = (12, 15, 20, 30, 40, 50)
RANGES = (3.0, 5.0, 8.0, 12.0, 16.0, 20.0, 25.0, 30.0, 40.0, 50.0, 80.0)
MAX_REFS = 3
MAX_BEARING_ERR = 8.0


TRUSTED = {}


def load_trusted(poses_path="/tmp/claude-501/lm/poses.json"):
    TRUSTED.update({r["path"]: r.get("trusted", True) for r in json.load(open(poses_path))})


def table_of(rows, c, need, srcs, spread=True):
    """Per frame of srcs: (range, off, held, bearing error or None)."""
    at = P.landmark_at(P.plane(), c["landmark"])
    out = []
    for r in rows:
        if r["src"] not in srcs or not TRUSTED.get(r["path"], True):
            continue
        rng = math.hypot(at[0] - r["x"], at[1] - r["y"])
        off = P.wrap(P.bearing((r["x"], r["y"]), at) - r["h"])
        h = r["hits"].get(c["file"])
        ok = holds(h, need, spread)
        be = None
        if ok:
            u = (math.tan(math.radians(c["at_deg"])) * P.FOCAL_640 - h[1]) / max(h[2], 1e-6)
            be = P.wrap(math.degrees(math.atan(u / P.FOCAL_640)) - off)
        out.append((rng, off, ok, be))
    return out


def union_score(tabs, window):
    """In view within the range window: frames, held by any; out of view: frames, held by any."""
    lo, hi = window
    iv = h = o = f = 0
    for cols in zip(*tabs):
        rng, off = cols[0][0], cols[0][1]
        ok = any(c[2] for c in cols)
        if abs(off) <= P.HALF_VIEW and lo <= rng <= hi:
            iv += 1
            h += ok
        elif abs(off) > OUT_OF_VIEW:
            o += 1
            f += ok
    return iv, h, o, f


WINDOWS = [(lo, hi) for lo in (0.0, 5.0, 10.0, 15.0, 20.0, 25.0, 30.0, 35.0, 40.0, 50.0) for hi in (5.0, 10.0, 15.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0, 50.0, 60.0, 70.0) if hi - lo >= 5.0]
TRAIN_RATE = 0.5
MIN_IN_VIEW = 40


def landmark_key(c):
    return "trunk-rock" if c["crop"] == "area-zero-rock-spot-trunk-rock.png" else c["landmark"]


def pick(fits_path):
    load_trusted()
    """Per landmark: up to MAX_REFS candidates and a range window holding on >= TRAIN_RATE of the training frames in
    view there at <= 1% false holds, the most frames held; candidates whose holds misread the bearing are left out."""
    rows = [json.loads(l) for l in open(fits_path)]
    index = json.load(open(os.path.join(CUT_DIR, "index.json")))
    train = {r["src"] for r in rows} - set(HELD_OUT)
    picked = {}
    for key in sorted({landmark_key(c) for c in index}):
        cands = [c for c in index if landmark_key(c) == key]
        best = None
        for need in NEEDS:
            tabs = {c["file"]: table_of(rows, c, need, train, spread=False) for c in cands}
            good = []
            for c in cands:
                be = [abs(t[3]) for t in tabs[c["file"]] if t[3] is not None and abs(t[1]) <= P.HALF_VIEW]
                if len(be) >= 5 and float(np.median(be)) <= MAX_BEARING_ERR:
                    good.append(c)
            chosen, cur = [], None
            for _ in range(MAX_REFS):
                step = None
                for c in good:
                    if c in chosen:
                        continue
                    t = [tabs[x["file"]] for x in chosen + [c]]
                    for w in WINDOWS:
                        iv, h, o, f = union_score(t, w)
                        if iv >= MIN_IN_VIEW and h >= TRAIN_RATE * iv and f <= 0.01 * o and (step is None or h > step[0]):
                            step = (h, c, w, iv, o, f)
                if step is None or (cur is not None and step[0] <= cur[0] * 1.05):
                    break
                chosen.append(step[1])
                cur = (step[0], list(chosen), step[2], need, step[3], step[4], step[5])
            if cur and (best is None or cur[0] > best[0]):
                best = cur
        if best is None:
            print("%-12s no picture holds on >= %.0f%% in view at <= 1%% false (training)" % (key, 100 * TRAIN_RATE))
            continue
        h, chosen, w, need, iv, o, f = best
        print("%-12s %s  range %.0f-%.0f s, inliers >= %d: train %d/%d (%.2f), false %d/%d" % (
            key, " + ".join(c["file"] for c in chosen), w[0], w[1], need, h, iv, h / iv, f, o))
        picked[key] = {"files": [c["file"] for c in chosen], "landmark": chosen[0]["landmark"], "range_s": list(w),
                       "min_inliers": need, "at_deg": {c["file"]: c["at_deg"] for c in chosen}}
    json.dump(picked, open(os.path.join(CUT_DIR, "picked.json"), "w"), indent=1)


def gate(fits_path):
    load_trusted()
    rows = [json.loads(l) for l in open(fits_path)]
    index = {c["file"]: c for c in json.load(open(os.path.join(CUT_DIR, "index.json")))}
    picked = json.load(open(os.path.join(CUT_DIR, "picked.json")))
    for k, v in sorted(picked.items()):
        tabs = [table_of(rows, index[f], v["min_inliers"], HELD_OUT, False) for f in v["files"]]
        iv, h, o, f = union_score(tabs, v["range_s"])
        be = [abs(t[3]) for tab in tabs for t in tab if t[3] is not None and abs(t[1]) <= P.HALF_VIEW]
        ok = iv > 0 and h >= 0.5 * iv and f <= 0.01 * max(1, o)
        print("%-12s %-58s %2.0f-%2.0f s | held-out %3d/%3d (%.2f) | false %2d/%4d (%.3f) | bearing err p50 %4.1f -> %s" % (
            k, "+".join(x.replace("area-zero-", "") for x in v["files"]), v["range_s"][0], v["range_s"][1], h, iv,
            h / max(1, iv), f, o, f / max(1, o), float(np.median(be)) if be else float("nan"), "PASS" if ok else "FAIL"))


def main():
    a = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    a.add_argument("command", choices=["poses", "seeds", "locate", "cut", "fits", "pick", "gate", "model"])
    a.add_argument("args", nargs="*")
    o = a.parse_args()
    if o.command == "poses":
        poses(o.args[0])
    elif o.command == "seeds":
        seeds(o.args[0])
    elif o.command == "locate":
        locate(o.args[0], o.args[1])
    elif o.command == "cut":
        cut(o.args[0])
    elif o.command == "fits":
        fits(o.args[0], o.args[1], o.args[2:])
    elif o.command == "pick":
        pick(o.args[0])
    elif o.command == "model":
        model(o.args[0])
    else:
        gate(o.args[0])



# The pictures as the 99.58 plan names them, the candidate each is, its inliers and range window (pick and gate).
PLAN_PICTURES = [
    ("area-zero-big-tree-frame.png", "seed-big-tree-b-c4.png", 40, (10.0, 25.0)),
    ("area-zero-ledge-tree-frame-near.png", "area-zero-ledge-top-tree-c4.png", 12, (0.0, 50.0)),
    ("area-zero-ledge-tree-frame-far.png", "area-zero-ledge-top-tree-c0.png", 12, (0.0, 50.0)),
    ("area-zero-stone-arch-frame.png", "seed-stone-arch-c2.png", 12, (50.0, 70.0)),
]


def model(fits_path):
    """Each plan picture's sight over every trusted frame -> the perception model's entries."""
    load_trusted()
    rows = [json.loads(l) for l in open(fits_path)]
    index = {c["file"]: c for c in json.load(open(os.path.join(CUT_DIR, "index.json")))}
    doc = json.load(open(P.MODEL))
    srcs = {r["src"] for r in rows}
    for image, cand, need, window in PLAN_PICTURES:
        iv, h, o, f = union_score([table_of(rows, index[cand], need, srcs, False)], window)
        doc["pictures"][image] = {"min_range_s": window[0], "max_range_s": window[1], "half_view_deg": round(P.HALF_VIEW, 1),
                                  "hit_rate": round(h / iv, 2), "false_rate": round(f / o, 3), "false_deg": None,
                                  "bearing_err_deg": None, "hits": h}
        print(image, doc["pictures"][image])
    with open(P.MODEL, "w") as fo:
        json.dump(doc, fo, indent=2)
        fo.write("\n")


if __name__ == "__main__":
    sys.exit(main())
