"""How far, and how far off centre, the Area Zero goal walk's pictures really match (SV, station 1 to the rock spot).

Offline (frames on disk, no console):

  fits OUT.jsonl      every picture fitted to every frame (~4 Hz) of the console runs and the hand drive, as
                      core.keyframe_match@1 fits it (position_replay.fit: SIFT 1500, ratio 0.75, RANSAC 6 px, the
                      walk's box and excludes), each frame with its pose on the scaled plane
  table OUT.jsonl     per picture: range and angle off centre where it matches, hit rate in view, false matches
                      out of view, the bearing it reads against the pose's, and the visibility model
                      (-> src/games/pokemon/sv/meadow_sim/test/area-zero-perception.json with --write)
  look RUN T0 T1      the spot pictures (and CANDIDATES) fitted to RUN's frames between T0 and T1 ms of to_rock_spot

Poses (area-zero-station-1-to-2-scaled):
  drive   position_replay's drive placement on the scaled plane's `driven` (moving time, anchored at the route
          waypoints' drive_s), camera = travel less the left stick's angle, standing turns at 0.088 deg/ms;
  99.47   the plan's sticks dead-reckoned at 0.088 deg/ms (they pass the spot within 0.6 s on this plane);
  goal walks (99.57, 99.58)
          the walk's own reckoning from its log: each straight's start, heading and length, its place along the
          straight from the dodge's "ms left" and "s off the line"; the camera on the straight's heading; standing
          and turned 45 degrees per read in a look round; frames inside a battle left out. 99.57's log is on the
          old plane: its headings are taken x1.035 (0.088 / 0.085 deg/ms) and the points re-reckoned.

A picture is "in view" when its landmark's bearing is within the camera's half view (37 degrees at 1260 px focal of
1920), "out of view" beyond 50 degrees (a margin for the poses' heading error). Reckoned poses drift by seconds by the
end of a run; the drive's are the best, so ranges are reported per source.
"""

import argparse
import json
import math
import os
import re
import sys
from multiprocessing import Pool

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import position_replay as pr  # noqa: E402

RUNS = pr.RUNS
SV = pr.SV
ASSETS = os.path.join(SV, "assets/landmarks")
PLANE = os.path.join(SV, "programs/autostory/planes/area-zero-station-1-to-2-scaled.plane.json")
MODEL = os.path.join(SV, "meadow_sim/test/area-zero-perception.json")
RATE = 0.088
FOCAL_640 = 1260.0 / 1920.0 * 640.0
HALF_VIEW = math.degrees(math.atan(320.0 / FOCAL_640))
OUT_OF_VIEW = 50.0
EVERY_MS = 250

GOAL_RUNS = [
    ("99.58-1", "2026-12-16-99.58-area-zero-rock-spot-scaled-goal-walk-testing-1", 1.0),
    ("99.58-2", "2026-12-16-99.58-area-zero-rock-spot-scaled-goal-walk-testing-2", 1.0),
    ("99.58-3", "2026-12-16-99.58-area-zero-rock-spot-scaled-goal-walk-testing-3", 1.0),
    ("99.57-1", "2026-12-16-99.57-area-zero-rock-spot-goal-walk-testing-1", RATE / 0.085),
    ("99.57-3", "2026-12-16-99.57-area-zero-rock-spot-goal-walk-testing-3", RATE / 0.085),
    ("99.57-4", "2026-12-16-99.57-area-zero-rock-spot-goal-walk-testing-4", RATE / 0.085),
]
STICK_RUNS = [
    ("99.47-2", "2026-12-16-99.47-area-zero-rock-spot-aligned-b-testing-2", "99.47-area-zero-rock-spot-aligned-b"),
    ("99.47-4", "2026-12-16-99.47-area-zero-rock-spot-aligned-b-testing-4", "99.47-area-zero-rock-spot-aligned-b"),
]

# Landmark pictures: image, plane landmark, min inliers as the plans ask. Spot pictures: image, min inliers, and the
# place the picture shows (the spot), for range.
LANDMARKS = [
    ("area-zero-station-2-big-tree.png", "big-tree", 15),
    ("area-zero-ledge-top-tree.png", "ledge-tree", 15),
    ("area-zero-rock-spot-arch-pillar.png", "stone-arch", 15),
    ("area-zero-arch-pillar-waterfall.png", "tall-waterfall", 15),
    ("area-zero-rock-spot-rock-beam.png", "item-beam", 15),
    ("area-zero-rock-spot-trunk-rock.png", "big-tree", 15),
]
SPOT = [
    ("area-zero-rock-spot-ref-near.png", 35),
    ("area-zero-rock-spot-ref-far.png", 25),
    ("area-zero-rock-spot-approach-1s.png", 30),
    ("area-zero-rock-spot-approach-4s.png", 30),
]
# More pictures: CANDIDATES="file.png@target@min,..." (target a plane landmark id, or spot).
EXTRA = [tuple(x.strip().split("@")) for x in os.environ.get("CANDIDATES", "").split(",") if x.strip()]
MIN_SCALE = 0.3
GOOD_POSES = ("drive", "99.47-2", "99.47-4")


def specs():
    return [(n, m, lid) for n, lid, m in LANDMARKS] + [(n, m, "spot") for n, m in SPOT] + [(n, int(m), t) for n, t, m in EXTRA]


def wrap(d):
    return (d + 180.0) % 360.0 - 180.0


def bearing(a, b):
    return math.degrees(math.atan2(b[0] - a[0], b[1] - a[1]))


def plane():
    return json.load(open(PLANE))


def landmark_at(p, lid):
    for l in p["landmarks"]:
        if l["id"] == lid:
            return (l["x"], l["y"])
    raise SystemExit("no landmark " + lid)


def waypoint(p, wid):
    for w in p["waypoints"]:
        if w["id"] == wid:
            return (w["x"], w["y"])
    raise SystemExit("no waypoint " + wid)


# ---- poses -----------------------------------------------------------------------------


def drive_poses(tmp="/tmp/claude-501/perception-drive.json"):
    pr.PLANE, pr.RATE, pr.DRIVE_FRAMES = PLANE, RATE, tmp
    pr.drive_frames()
    folder = os.path.join(pr.PADBRIDGE, pr.DRIVE + "-frames")
    return [(os.path.join(folder, f["file"]), f["ms"], f["x"], f["y"], f["heading"]) for f in json.load(open(tmp))["frames"]]


def stick_poses(run, plan):
    pr.RATE = RATE
    track = pr.believed_track(run, plan)
    out = []
    for r in pr.run_frames(run, EVERY_MS):
        k = min(len(track) - 1, max(0, int(np.searchsorted(track[:, 0], r["unix_ms"]))))
        _, x, y, h = track[k]
        out.append((os.path.join(RUNS, run, "frames", r["file"]), r["unix_ms"], x, y, h))
    return out


LEG = re.compile(r"goal walk: from \((-?[\d.]+), (-?[\d.]+)\) to \((-?[\d.]+), (-?[\d.]+)\), ([\d.]+) s at heading (-?\d+) deg")
LEFT = re.compile(r"\((-?[\d.]+) s off the line\), (\d+) ms left")
GOAL = re.compile(r"at the goal as reckoned, \((-?[\d.]+), (-?[\d.]+)\)")


def goal_anchors(run, k):
    """(unix ms, x, y, camera heading, standing) anchors from the walk's log; battles as (t0, t1) windows."""
    anchors, battles, t0 = [], [], None
    leg = None
    cur = (0.0, 0.0)
    for line in open(os.path.join(RUNS, run, "watch_log.jsonl")):
        j = json.loads(line)
        s, t = j["line"], j["unix_ms"]
        if "to_rock_spot: start" in s:
            t0 = t
            continue
        if t0 is None or "to_rock_spot" not in s:
            continue
        m = LEG.search(s)
        if m:
            h = float(m.group(6)) * k
            d = float(m.group(5))
            leg = (cur, h, d, t)
            anchors.append((t, cur[0], cur[1], h, False))
            cur = (cur[0] + d * math.sin(math.radians(h)), cur[1] + d * math.cos(math.radians(h)))
            continue
        m = LEFT.search(s)
        if m and leg:
            (sx, sy), h, d, _ = leg
            along = max(0.0, d - int(m.group(2)) / 1000.0)
            off = float(m.group(1))
            r = math.radians(h)
            anchors.append((t, sx + along * math.sin(r) + off * math.cos(r), sy + along * math.cos(r) - off * math.sin(r), h, False))
            continue
        if "interrupted the walk" in s:
            battles.append([t, None])
            continue
        if "back in the overworld" in s and battles and battles[-1][1] is None:
            battles[-1][1] = t
            continue
        if GOAL.search(s) or "failed" in s or ": done" in s:
            h = anchors[-1][3] if anchors else 0.0
            anchors.append((t, cur[0], cur[1], h, True))
            if "failed" in s or ": done" in s:
                break
    return t0, anchors, battles


def goal_poses(run, k):
    t0, anchors, battles = goal_anchors(run, k)
    frames = pr.run_frames(run, EVERY_MS)
    end_t = anchors[-1][0] if anchors else None
    goal_t = next((a[0] for a in anchors if a[4]), None)
    out = []
    for r in frames:
        t = r["unix_ms"]
        if any(b0 <= t <= (b1 or b0 + 20000) + 1500 for b0, b1 in battles):
            continue
        prev = [a for a in anchors if a[0] <= t]
        nxt = [a for a in anchors if a[0] > t]
        if not prev:
            continue
        a = prev[-1]
        if goal_t is not None and t >= goal_t:
            # standing at the goal, looking round: the approach turns 45 degrees right per read (~1.9 s)
            turns = int((t - goal_t) / 1900.0)
            out.append((os.path.join(RUNS, run, "frames", r["file"]), t, a[1], a[2], wrap(a[3] + 45.0 * turns)))
            continue
        if nxt and not a[4]:
            b = nxt[0]
            f = (t - a[0]) / max(1.0, b[0] - a[0])
            if b[3] != a[3]:
                # a new straight: the place is the leg's end, reached at b's time
                x, y = a[1] + f * (b[1] - a[1]), a[2] + f * (b[2] - a[2])
            else:
                x, y = a[1] + f * (b[1] - a[1]), a[2] + f * (b[2] - a[2])
            out.append((os.path.join(RUNS, run, "frames", r["file"]), t, x, y, a[3]))
    return out


# ---- fits ------------------------------------------------------------------------------

REF = {}


def init_refs(paths):
    global REF
    REF = dict(pr.features(p) for p in paths)


def fit_job(args):
    path, refs = args
    _, f = pr.features(path)
    return [pr.fit(f, REF[r]) for r in refs]


def all_pictures():
    names = [n for n, _, _ in specs()]
    seen, out = set(), []
    for n in names:
        if n not in seen:
            seen.add(n)
            out.append(n)
    return out


def fits(out_path):
    sources = [("drive", drive_poses())]
    for key, run, plan in STICK_RUNS:
        sources.append((key, stick_poses(run, plan)))
    for key, run, k in GOAL_RUNS:
        sources.append((key, goal_poses(run, k)))
    pics = all_pictures()
    paths = [os.path.join(ASSETS, n) for n in pics]
    with Pool(8, initializer=init_refs, initargs=(paths,)) as pool, open(out_path, "w") as f:
        for key, poses in sources:
            res = pool.map(fit_job, [(p[0], paths) for p in poses], chunksize=4)
            for (path, t, x, y, h), hits in zip(poses, res):
                row = {"src": key, "file": os.path.basename(path), "t": int(t), "x": round(x, 2), "y": round(y, 2), "h": round(h, 1),
                       "hits": {n: [i, round(dx, 1), round(s, 3)] for n, (i, dx, s) in zip(pics, hits) if i >= 8}}
                f.write(json.dumps(row) + "\n")
            print("fitted", key, len(poses), "frames", file=sys.stderr)


# ---- table and model ---------------------------------------------------------------------


def pct(v, q):
    return float(np.percentile(v, q)) if len(v) else float("nan")


def table(rows_path, write):
    p = plane()
    spot = waypoint(p, "rock-item-spot")
    rows = [json.loads(l) for l in open(rows_path)]
    model = {}
    print("%-34s %-7s %4s %5s | %-20s %-14s %5s" % ("picture", "src", "min", "hits", "range s p50/p90/max", "|off| p90/max", "false"))
    for name, need, target in specs():
        at = spot if target == "spot" else landmark_at(p, target)
        per = {}
        for r in rows:
            rng = math.hypot(at[0] - r["x"], at[1] - r["y"])
            off = wrap(bearing((r["x"], r["y"]), at) - r["h"])
            hit = r["hits"].get(name)
            held = hit is not None and hit[0] >= need  # what the walk accepts (landmarks have no scale window)
            true = held and hit[2] >= MIN_SCALE and abs(off) <= OUT_OF_VIEW
            d = per.setdefault(r["src"], {"hit": [], "all": []})
            d["all"].append((rng, off, true, held, hit))
            if true:
                d["hit"].append((rng, off, hit))
        allhits = [h for d in per.values() for h in d["hit"]]
        good = [h for s, d in per.items() if s in GOOD_POSES for h in d["hit"]]
        base = good if len(good) >= 3 else allhits
        max_range = pct([h[0] for h in base], 90) if base else 0.0
        fov = min(HALF_VIEW, max(pct([abs(h[1]) for h in base], 90), 5.0)) if base else 0.0
        frames = [a for d in per.values() for a in d["all"]]
        cand = [a for a in frames if a[0] <= max_range and abs(a[1]) <= fov]
        rate = sum(1 for a in cand if a[2]) / len(cand) if cand else 0.0
        # false: held where it is out of view, or held by a degenerate fit (scale ~0: every match onto one point)
        rest = [a for a in frames if not (a[0] <= max_range and abs(a[1]) <= fov)]
        false = [a for a in frames if a[3] and not a[2]]
        false_out = [a for a in rest if a[3] and not a[2]]
        fdeg = [-math.degrees(math.atan(a[4][1] / FOCAL_640)) for a in false]
        false_deg = round(float(np.median(fdeg)), 1) if len(fdeg) >= 5 and float(np.std(fdeg)) < 3.0 else None
        berr = [abs(wrap(-math.degrees(math.atan(h[2][1] / FOCAL_640)) - h[1])) for h in allhits] if target != "spot" else []
        for src, d in sorted(per.items()):
            hs = d["hit"]
            nf = sum(1 for a in d["all"] if a[3] and not a[2])
            if not hs and not nf:
                continue
            print("%-34s %-7s %4d %5d | %4.1f/%4.1f/%4.1f       %4.0f/%4.0f     %5d" % (
                name[10:], src, need, len(hs), pct([h[0] for h in hs], 50), pct([h[0] for h in hs], 90), max([h[0] for h in hs], default=float("nan")),
                pct([abs(h[1]) for h in hs], 90), max([abs(h[1]) for h in hs], default=float("nan")), nf))
        print("%-34s %-7s %4d %5d | MODEL range %.1f s, view +-%.0f deg, hit rate %.2f of %d, false %d (%d of %d out of view) at %s deg, bearing err p50 %s; best inliers %d" % (
            name[10:], "MODEL", need, len(allhits), max_range, fov, rate, len(cand), len(false), len(false_out), len(rest), false_deg,
            "%.1f deg" % pct(berr, 50) if berr else "-", max([a[4][0] for a in frames if a[4]], default=0)))
        model[name] = {"max_range_s": round(max_range, 1), "half_view_deg": round(fov, 1), "hit_rate": round(rate, 2),
                       "false_rate": round(len(false_out) / max(1, len(rest)), 3), "false_deg": false_deg,
                       "bearing_err_deg": round(pct(berr, 50), 1) if berr else None, "hits": len(allhits)}
    if write:
        doc = {"format": "gamepilot-sv-perception/1", "plane": p["id"],
               "note": "Each picture's visibility as the console's frames show it (dev/sv/perception.py table --write): "
                       "matched (inliers >= the plan's, scale >= 0.3) within max_range_s of what it shows and half_view_deg of the "
                       "camera's heading, hit_rate of the frames there; false_rate of the other frames held anyway (out of view, "
                       "or a degenerate fit of scale ~0), each read at false_deg right of the camera when they agree.",
               "pictures": model}
        with open(MODEL, "w") as f:
            json.dump(doc, f, indent=2)
            f.write("\n")
        print("wrote", MODEL)


def look(run, t0, t1):
    rows = [json.loads(l) for l in open(os.path.join(RUNS, run, "frames/index.jsonl"))]
    start = next(r["t_ms"] for r in rows if r["step"] == "to_rock_spot")
    sel = [r for r in rows if t0 <= r["t_ms"] - start <= t1]
    pics = [n for n, _, _ in specs()]
    init_refs([os.path.join(ASSETS, n) for n in pics])
    for r in sel[::2]:
        _, f = pr.features(os.path.join(RUNS, run, "frames", r["file"]))
        hits = [(n[10:30], pr.fit(f, REF[os.path.join(ASSETS, n)])) for n in pics]
        print("%7.1f %s %s" % ((r["t_ms"] - start) / 1000, r["file"], " ".join("%s:%d" % (n, h[0]) for n, h in hits if h[0] >= 10)))


def main():
    a = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    a.add_argument("command", choices=["fits", "table", "look", "spotgate"])
    a.add_argument("args", nargs="*")
    a.add_argument("--write", action="store_true")
    o = a.parse_args()
    if o.command == "fits":
        fits(o.args[0])
    elif o.command == "table":
        table(o.args[0], o.write)
    elif o.command == "spotgate":
        spot_gate(o.args[0])
    else:
        look(o.args[0], float(o.args[1]), float(o.args[2]))



# ---- wider spot pictures: candidates cut from arrivals, gated on 99.58-1's look round (held out) ----------------

X1 = "2026-12-16-99.58-area-zero-rock-spot-scaled-goal-walk-testing-1"
X1_LOOK_FROM = 1797468255109  # "at the goal as reckoned": the approach's look round starts
ARRIVALS = [("99.47-2", STICK_RUNS[0][1]), ("99.47-4", STICK_RUNS[1][1])]
SPOT_MIN = 30


def frames_of(run, steps, every_ms=400, after=None):
    rows = [json.loads(l) for l in open(os.path.join(RUNS, run, "frames/index.jsonl"))]
    out, last = [], -1e9
    for r in rows:
        if r["step"] in steps and (after is None or r["unix_ms"] >= after) and r["unix_ms"] - last >= every_ms:
            out.append(os.path.join(RUNS, run, "frames", r["file"]))
            last = r["unix_ms"]
    return out


def gate_job(args):
    path, cands = args
    _, f = pr.features(path)
    return [pr.fit(f, REF[c])[0] if REF.get(c) is not None else 0 for c in cands]


def spot_gate(fits_path):
    """Candidates: 99.47-2/-4's last 8 s of to_rock_spot and their stand at the spot (settle, the arch turn), every
    0.8 s. Held out: 99.58-1's look round at its end (it stood by the big tree). False: frames whose pose is more than
    8 s from the spot (the drive and every run)."""
    p = plane()
    spot = waypoint(p, "rock-item-spot")
    cands = []
    for key, run in ARRIVALS:
        rows = [json.loads(l) for l in open(os.path.join(RUNS, run, "frames/index.jsonl"))]
        walk = [r for r in rows if r["step"] == "to_rock_spot"]
        end = walk[-1]["unix_ms"]
        cands += frames_of(run, ("to_rock_spot",), 800, after=end - 8000)
        cands += frames_of(run, ("settle_at_rock_spot", "arch_at_rock_spot"), 800)
    held = frames_of(X1, ("to_rock_spot",), 250, after=X1_LOOK_FROM)
    far = []
    for l in open(fits_path):
        r = json.loads(l)
        if math.hypot(r["x"] - spot[0], r["y"] - spot[1]) > 8.0:
            src = r["src"]
            folder = os.path.join(pr.PADBRIDGE, pr.DRIVE + "-frames") if src == "drive" else os.path.join(RUNS, dict((k, v) for k, v, _ in GOAL_RUNS + [(a, b, None) for a, b, _ in STICK_RUNS])[src], "frames")
            far.append(os.path.join(folder, r["file"]))
    far = far[::2]
    with Pool(8, initializer=init_refs, initargs=(cands,)) as pool:
        h = np.array(pool.map(gate_job, [(f, cands) for f in held], chunksize=4))
        fa = np.array(pool.map(gate_job, [(f, cands) for f in far], chunksize=8))
    print("candidates %d, held-out look-round frames %d, far frames %d (> 8 s from the spot)" % (len(cands), len(held), len(far)))
    order = np.argsort(-h.max(axis=0))
    for i in order[:15]:
        c = cands[i]
        print("%-70s held max %3d (frames >= %d: %3d)  far max %3d, far >= %d: %d" % (
            "/".join(c.split("/")[-3:]), h[:, i].max(), SPOT_MIN, (h[:, i] >= SPOT_MIN).sum(), fa[:, i].max(), SPOT_MIN, (fa[:, i] >= SPOT_MIN).sum()))


if __name__ == "__main__":
    sys.exit(main())
