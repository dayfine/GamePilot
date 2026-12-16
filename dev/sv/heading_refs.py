"""Offline check of per-leg heading references for the SV goal walk (Area Zero, station 1 to the rock spot).

Two commands, offline (frames on disk, no console):

  track RUN OUT.json   the to_rock_spot step's camera yaw, integrated frame to frame (SIFT on the top 40%,
                       pure rotation, focal 367 px at 640), with the left stick's angle from the wire's
                       batches: travel = yaw + stick angle, degrees right of the step's first frame
  gate REF.json OUT.json TRACK.json...
                       references cut from REF's frames at REF_TIMES (one or two per goal-walk leg), every
                       frame of each TRACK fitted to each as core.keyframe_match@1 fits it
                       (position_replay.fit); prints each reference's lock windows (>= MIN_INLIERS) and
                       its camera reading (reference's yaw + atan(dx / 367)) less the run's own yaw, and
                       per leg the reading against the reference run's travel

A run whose frame log drops frames over a camera tap cannot carry its own heading across the gap: the
tracker counts a pair with too few matches as no turn (99.47-4 lost its 8.8 s tap in a 4.9 s gap).
"""

import gzip
import json
import math
import os
import sys
from multiprocessing import Pool

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import position_replay as pr  # noqa: E402

STEP = "to_rock_spot"
FOCAL_960 = 960 * 0.5734
MS_PER_SEQ = 33.36
MIN_INLIERS = 30
# 99.47-2's to_rock_spot seconds: two per goal-walk leg of plan 99.57 (99.47 runs past-slab straight to the
# big-tree gap, so the rim-boulder legs share its one straight).
REF_TIMES = [3.0, 6.0, 10.3, 11.8, 14.5, 17.0, 20.5, 22.5, 25.5, 28.5, 33.0, 36.0]
LEG_REFS = [
    ("door -> terrace-lawn", [0, 1]),
    ("terrace-lawn -> slab-low-end", [2, 3]),
    ("slab-low-end -> past-slab", [4, 5]),
    ("past-slab -> at-rim-boulder", [4, 5, 6]),
    ("at-rim-boulder -> big-tree-gap", [6, 7, 8]),
    ("big-tree-gap -> rock-item-spot", [9, 10, 11]),
]


def wire(run):
    p = os.path.join(run, "wire.jsonl")
    subs, starts = {}, {}
    if os.path.exists(p):
        f = open(p)
    elif os.path.exists(p + ".gz") and os.path.getsize(p + ".gz") > 20:
        f = gzip.open(p + ".gz", "rt")
    else:
        return subs, starts
    for line in f:
        try:
            g = json.loads(line)["msg"]
        except ValueError:
            continue
        if g.get("method") == "submit":
            subs[g["params"]["batch_id"]] = g["params"]["commands"]
        r = g.get("result")
        if isinstance(r, dict) and "start_seq" in r:
            starts[r["batch_id"]] = r["start_seq"]
    return subs, starts


def stick_segments(run, seq0, seq1):
    subs, starts = wire(run)
    segs = []
    for bid, s in starts.items():
        if bid not in subs or s < seq0 - 200 or s > seq1:
            continue
        t = s
        for c in subs[bid]:
            h = c.get("hold_ms", 0) / MS_PER_SEQ
            lx, ly = c.get("left_stick", [0, 0])
            rx, _ = c.get("right_stick", [0, 0])
            segs.append((t, t + h, lx, ly, rx))
            t += h + c.get("wait_ms", 0) / MS_PER_SEQ
    return sorted(segs)


_RUN = None


def far_features(f):
    g = cv2.imread(os.path.join(_RUN, "frames", f), 0)
    if g.shape[1] != 960:
        g = cv2.resize(g, (960, 540), interpolation=cv2.INTER_AREA)
    m = np.full_like(g, 255)
    m[int(540 * 0.40) :, :] = 0
    k, d = cv2.SIFT_create(1500).detectAndCompute(g, m)
    return f, (np.float32([p.pt for p in k]), d)


def set_run(run):
    global _RUN
    _RUN = run


def pair_yaw(a, b, bf):
    (ka, da), (kb, db) = a, b
    if da is None or db is None or len(ka) < 12 or len(kb) < 12:
        return None
    mm = [p[0] for p in bf.knnMatch(da, db, k=2) if len(p) == 2 and p[0].distance < 0.7 * p[1].distance]
    if len(mm) < 12:
        return None
    A = ka[[m.queryIdx for m in mm]]
    B = kb[[m.trainIdx for m in mm]]
    th = np.degrees(np.arctan((A[:, 0] - 480) / FOCAL_960) - np.arctan((B[:, 0] - 480) / FOCAL_960))
    good = np.abs(th - np.median(th)) < 1.5
    return float(np.median(th[good])) if good.sum() >= 8 else None


def track(run, out):
    idx = [j for j in (json.loads(x) for x in open(os.path.join(run, "frames/index.jsonl"))) if j.get("step") == STEP]
    segs = stick_segments(run, idx[0]["seq"], idx[-1]["seq"])

    def stick(seq):
        v = None
        for a, b, lx, ly, rx in segs:
            if a <= seq < b:
                v = (lx, ly, rx)
        return v

    with Pool(8, initializer=set_run, initargs=(run,)) as p:
        feats = dict(p.map(far_features, [j["file"] for j in idx]))
    bf = cv2.BFMatcher()
    t0, cum, miss = idx[0]["t_ms"], 0.0, 0
    rows = [dict(seq=idx[0]["seq"], t=0.0, file=idx[0]["file"], yaw=0.0)]
    for a, b in zip(idx, idx[1:]):
        y = pair_yaw(feats[a["file"]], feats[b["file"]], bf)
        if y is None:
            miss += 1
            y = 0.0
        cum += y
        rows.append(dict(seq=b["seq"], t=(b["t_ms"] - t0) / 1000, file=b["file"], yaw=cum))
    for r in rows:
        s = stick(r["seq"])
        r["stick"] = s
        r["travel"] = r["yaw"] + (math.degrees(math.atan2(s[0], s[1])) if s and math.hypot(s[0], s[1]) > 0.5 else 0.0)
    json.dump(dict(run=run, miss=miss, rows=rows), open(out, "w"))
    print("%s: %d frames, %d pairs without a fit" % (run, len(rows), miss))


_REFS = None


def init_refs(paths):
    global _REFS
    _REFS = [pr.features(p)[1] for p in paths]


def fit_all(path):
    return [pr.fit(pr.features(path)[1], r) for r in _REFS]


def yaw_of(dx):
    return math.degrees(math.atan(dx / pr.FOCAL_PX))


def turning(row):
    return bool(row["stick"] and row["stick"][2])


def windows(ts, gap=1.5):
    w = [[ts[0], ts[0]]]
    for t in ts[1:]:
        if t - w[-1][1] > gap:
            w.append([t, t])
        else:
            w[-1][1] = t
    return " ".join("%.1f-%.1f" % (a, b) for a, b in w)


def report(refs, name, rows):
    print("== %s" % name)
    for i, r in enumerate(refs):
        hold = [
            (x["t"], r["travel"] + yaw_of(x["fits"][i][1]) - x["yaw"])
            for x in rows
            if x["fits"][i][0] >= MIN_INLIERS and not turning(x)
        ]
        if not hold:
            print("  ref%-2d (%.1f s, %+.0f) no lock" % (i, r["t"], r["travel"]))
            continue
        e = np.array([h[1] for h in hold])
        print(
            "  ref%-2d (%.1f s, %+.0f) %3d locks, windows %s; camera reading less own yaw: median %+.1f, p10 %+.1f, p90 %+.1f"
            % (i, r["t"], r["travel"], len(e), windows([h[0] for h in hold]), np.median(e), np.percentile(e, 10), np.percentile(e, 90))
        )


def gate(ref_track, out, tracks):
    rt = json.load(open(ref_track))
    refs = []
    for t in REF_TIMES:
        r = min(rt["rows"], key=lambda r: abs(r["t"] - t))
        refs.append(dict(t=r["t"], file=os.path.join(rt["run"], "frames", r["file"]), travel=r["yaw"]))
    result = dict(refs=refs, runs={})
    for tp in tracks:
        tr = json.load(open(tp))
        paths = [os.path.join(tr["run"], "frames", r["file"]) for r in tr["rows"]]
        with Pool(8, initializer=init_refs, initargs=([x["file"] for x in refs],)) as p:
            fits = p.map(fit_all, paths, chunksize=8)
        rows = [dict(t=r["t"], yaw=r["yaw"], travel=r.get("travel", r["yaw"]), stick=r["stick"], fits=f) for r, f in zip(tr["rows"], fits)]
        result["runs"][tp] = rows
        report(refs, tp, rows)
    json.dump(result, open(out, "w"))


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "track" and len(sys.argv) == 4:
        track(sys.argv[2].rstrip("/"), sys.argv[3])
    elif cmd == "gate" and len(sys.argv) >= 5:
        gate(sys.argv[2], sys.argv[3], sys.argv[4:])
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
