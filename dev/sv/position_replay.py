"""Offline data for the SV walk's continuous position check (Area Zero, station 1 to 2).

Three commands, all offline (frames on disk, no console):

  drive   the hand drive's frames placed on the plane: one frame per ~0.5 s from the door,
          each with its plane place and camera heading -> <plane>.drive-frames.json
  replay  each run's to_rock_spot frames (~5 Hz) with the walk's believed pose and the
          key-frame fits (as core.keyframe_match@1 computes them) of every drive frame
          within +-10 s of drive time around it -> position_replays/<run>.jsonl
  eval    the check's rule run over the replay files: per run, when it flags a departure

Paths: the drive's folder and .tsv from GAMEPILOT_PADBRIDGE (default
~/.local/share/gamepilot/padbridge), runs from GAMEPILOT_RUNS (default
~/.local/share/gamepilot/runs).

Drive place: the plane's `driven` path is sampled every second of running; a drive time is
placed on it by the .tsv's cumulative moving time (left stick tilt, capped at 1), re-anchored
piecewise-linearly so each route waypoint's drive_s lands on its nearest `driven` point
(waypoints recalibrated later, with old_x, are left out). Camera heading: the direction of
travel along `driven` less the left stick's angle (the stick runs relative to the camera);
standing, the last heading turned by the right stick at 0.079 deg/ms.

Believed pose: the walk's own reckoning, as Walk_pose integrates it: the plan's recorded
sticks (camera taps at 0.079 deg/ms) advanced by the log's "ms left" anchors, turned by the
dodge's logged turns and the key-frame steer's logged camera taps; a fled battle stands still.

dx: the frame centre mapped into the reference, minus the reference's centre, in px at 640
wide (the daemon reports it divided by 640); positive when the camera is turned right of the
drive frame's heading.
"""

import argparse
import json
import math
import os
import re
import sys
from multiprocessing import Pool

import cv2
import numpy as np

HOME = os.path.expanduser("~")
PADBRIDGE = os.environ.get("GAMEPILOT_PADBRIDGE", os.path.join(HOME, ".local/share/gamepilot/padbridge"))
RUNS = os.environ.get("GAMEPILOT_RUNS", os.path.join(HOME, ".local/share/gamepilot/runs"))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SV = os.path.join(REPO, "src/games/pokemon/sv")
PLANE = os.path.join(SV, "programs/autostory/planes/area-zero-station-1-to-2.plane.json")
DRIVE_FRAMES = os.path.join(SV, "programs/autostory/planes/area-zero-station-1-to-2.drive-frames.json")
REPLAYS = os.path.join(SV, "actions/walk/test/position_replays")
PLANS = os.path.join(SV, "programs/autostory/plans")
DRIVE = "2026-12-15-area-zero-station-2-drive"

W, H = 640, 360
FOCAL_PX = 367.0
RATE = 0.079  # deg per ms of a full right stick, running (console)
# core.keyframe_match@1 as the walk's probe asks for it: box, excludes, SIFT, ratio, RANSAC.
BOX_H = 0.69444
EXCLUDE = [(0.421875, 0.33333, 0.15625, 0.66667), (0.78125, 0.63889, 0.21875, 0.36111)]
FEATURES, RATIO, RANSAC_PX = 1500, 0.75, 6.0
WINDOW_MS = 10000
MIN_KEEP = 8

# The runs replayed, their departure from the drive's route as the frames show it (walk ms
# since the step's first frame; None: reached the spot).
RUN_SET = {
    "99.55-4": ("2026-12-16-99.55-area-zero-rock-spot-keyframe-testing-4", "99.55-area-zero-rock-spot-keyframe"),
    "99.55-5": ("2026-12-16-99.55-area-zero-rock-spot-keyframe-testing-5", "99.55-area-zero-rock-spot-keyframe"),
    "99.55-6": ("2026-12-16-99.55-area-zero-rock-spot-keyframe-testing-6", "99.55-area-zero-rock-spot-keyframe"),
    "99.56-1": ("2026-12-16-99.56-area-zero-rock-spot-keyframe-steer-testing-1", "99.56-area-zero-rock-spot-keyframe-steer"),
    "99.47-2": ("2026-12-16-99.47-area-zero-rock-spot-aligned-b-testing-2", "99.47-area-zero-rock-spot-aligned-b"),
}
# Read off the frames (dev/sv/position_replay.py's fits against every drive frame): the view
# stops matching the drive near the walk's believed place and turns back toward the start's
# (scale under 0.9 on early drive frames). The 99.55 runs also stood still first (input dead
# until 14.3 / 10.7 / 6.7 s) while the walk reckoned itself running.
DEPARTURE_MS = {"99.55-4": 20500, "99.55-5": 24400, "99.55-6": 20600, "99.56-1": 23000}


def r1(v, n=2):
    return round(float(v), n)


# ---- the drive on the plane ----------------------------------------------------------


def read_tsv(path):
    rows = []
    for line in open(path):
        if line.startswith("#") or not line.strip():
            continue
        f = line.rstrip("\n").split("\t")
        rows.append((int(f[0]), float(f[1]), float(f[2]), float(f[3]), float(f[4])))
    return rows


def stick_at(rows, t):
    last = (0.0, 0.0, 0.0, 0.0)
    for r in rows:
        if r[0] > t:
            break
        last = r[1:]
    return last


def cumulative_moving(rows, t0, t1, dt=10):
    """Seconds of running from t0 to each 10 ms step up to t1."""
    out, c, i, cur = [], 0.0, 0, (0.0, 0.0, 0.0, 0.0)
    for t in range(t0, t1 + dt, dt):
        while i < len(rows) and rows[i][0] <= t:
            cur = rows[i][1:]
            i += 1
        out.append((t, c, cur))
        c += dt / 1000.0 * min(1.0, math.hypot(cur[0], cur[1]))
    return out


def drive_frames():
    plane = json.load(open(PLANE))
    driven = np.array(plane["driven"], float)
    rows = read_tsv(os.path.join(PADBRIDGE, DRIVE + ".tsv"))
    t0, t1 = 95200, 175500
    cum = cumulative_moving(rows, t0, t1)
    ct = np.array([c[0] for c in cum])
    cc = np.array([c[1] for c in cum])
    anchors = [(t0, 0.0, 0.0)]
    for w in plane["waypoints"]:
        if "old_x" in w or w.get("drive_s") is None:
            continue
        t = int(w["drive_s"] * 1000)
        if not (t0 < t <= t1):
            continue
        k = int(np.argmin(np.hypot(driven[:, 0] - w["x"], driven[:, 1] - w["y"])))
        c = float(np.interp(t, ct, cc))
        if k > anchors[-1][2] and c > anchors[-1][1]:
            anchors.append((t, c, float(k)))
    ac = np.array([a[1] for a in anchors])
    ak = np.array([a[2] for a in anchors])

    def arc(c):
        if c <= ac[-1]:
            return float(np.interp(c, ac, ak))
        return ak[-1] + (c - ac[-1])

    def place(s):
        s = min(max(s, 0.0), len(driven) - 1.0)
        i = min(int(s), len(driven) - 2)
        f = s - i
        p = driven[i] * (1 - f) + driven[i + 1] * f
        a, b = driven[max(0, i - 1)], driven[min(len(driven) - 1, i + 2)]
        travel = math.degrees(math.atan2(b[0] - a[0], b[1] - a[1]))
        return p, travel

    names = sorted(int(n.split(".")[0]) for n in os.listdir(os.path.join(PADBRIDGE, DRIVE + "-frames")) if n.endswith(".jpg"))
    names = [n for n in names if t0 - 300 <= n <= t1]
    # camera heading along every 10 ms step
    heading, last_t, cam = {}, t0, 0.0
    for t, c, (lx, ly, rx, _) in cum:
        p, travel = place(arc(c))
        if math.hypot(lx, ly) >= 0.5:
            cam = travel - math.degrees(math.atan2(lx, ly))
        else:
            cam += rx * RATE * (t - last_t)
        last_t = t
        heading[t] = (cam + 180) % 360 - 180
    frames, last = [], -1e9
    for n in names:
        if n - last < 480:
            continue
        last = n
        t = max(t0, min(t1, n - n % 10))
        p, _ = place(arc(float(np.interp(t, ct, cc))))
        frames.append({"ms": n, "file": "%d.jpg" % n, "x": r1(p[0]), "y": r1(p[1]), "heading": r1(heading[t], 1)})
    out = {
        "format": "gamepilot-sv-drive-frames/1",
        "drive": DRIVE,
        "plane": plane["id"],
        "note": "The hand drive's frames on the plane, one per 0.5 s from the door: place from the "
        "drive's moving time along `driven`, anchored at the route waypoints' drive_s; heading "
        "the camera's (travel less the left stick's angle; standing, turned by the right stick). "
        "dev/sv/position_replay.py drive.",
        "frames": frames,
    }
    write_json(DRIVE_FRAMES, out)
    print("drive frames", len(frames), "anchors", [(a[0], round(a[1], 1), a[2]) for a in anchors])


def write_json(path, d):
    with open(path, "w") as f:
        f.write("{\n")
        keys = list(d)
        for i, k in enumerate(keys):
            end = ",\n" if i < len(keys) - 1 else "\n"
            if isinstance(d[k], list):
                f.write('  "%s": [\n' % k)
                f.write(",\n".join("    " + json.dumps(x, ensure_ascii=False) for x in d[k]))
                f.write("\n  ]" + end)
            else:
                f.write("  %s: %s%s" % (json.dumps(k), json.dumps(d[k], ensure_ascii=False), end))
        f.write("}\n")


# ---- key-frame fits, as the daemon makes them ----------------------------------------


def mask():
    m = np.zeros((H, W), np.uint8)
    m[0 : int(round(BOX_H * H)), :] = 255
    for x, y, w, h in EXCLUDE:
        x0, y0 = int(round(x * W)), int(round(y * H))
        m[y0 : y0 + int(round(h * H)), x0 : x0 + int(round(w * W))] = 0
    return m


_sift = None
MASK = mask()


def features(path):
    global _sift
    if _sift is None:
        _sift = cv2.SIFT_create(FEATURES)
    im = cv2.imread(path)
    if im is None:
        return path, None
    if im.shape[1] != W:
        im = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA)
    k, d = _sift.detectAndCompute(cv2.cvtColor(im, cv2.COLOR_BGR2GRAY), MASK)
    return path, (np.float32([p.pt for p in k]), d)


_bf = None


def fit(frame, ref):
    """(inliers, dx px, scale) of the frame fitted onto the reference."""
    global _bf
    if _bf is None:
        _bf = cv2.BFMatcher(cv2.NORM_L2)
    if frame is None or ref is None:
        return 0, 0.0, 0.0
    (k1, d1), (k2, d2) = frame, ref
    if d1 is None or d2 is None or len(k1) < 3 or len(k2) < 3:
        return 0, 0.0, 0.0
    good = [m for m, n in (p for p in _bf.knnMatch(d1, d2, k=2) if len(p) == 2) if m.distance < RATIO * n.distance]
    if len(good) < 4:
        return 0, 0.0, 0.0
    a = k1[[m.queryIdx for m in good]]
    b = k2[[m.trainIdx for m in good]]
    A, inl = cv2.estimateAffinePartial2D(a, b, method=cv2.RANSAC, ransacReprojThreshold=RANSAC_PX)
    if A is None:
        return 0, 0.0, 0.0
    c = A @ np.array([W / 2, H / 2, 1.0])
    return int(inl.sum()), float(c[0] - W / 2), float(math.hypot(A[0, 0], A[1, 0]))


# ---- the walk's believed pose ----------------------------------------------------------


def plan_sticks(plan):
    d = json.load(open(os.path.join(PLANS, plan + ".plan.json")))
    for e in d["checkpoint"]["events"]:
        if e["id"] == "to_rock_spot":
            return [(m[2], m[4]) for m in e["args"]["timed_sticks"]]
    raise SystemExit("no to_rock_spot in " + plan)


def log_events(run):
    t0, ev = None, []
    for line in open(os.path.join(RUNS, run, "watch_log.jsonl")):
        j = json.loads(line)
        s = j["line"]
        if "to_rock_spot: start" in s:
            t0 = j["unix_ms"]
            continue
        if t0 is None or "to_rock_spot" not in s:
            continue
        t = j["unix_ms"]
        m = re.search(r"(turning|running from it at) (-?\d+) deg .*?, (\d+) ms left", s)
        if m:
            ev.append((t, "turn", float(m.group(2)), int(m.group(3))))
            continue
        m = re.search(r"camera (left|right) (\d+) ms, (\d+) ms left", s)
        if m:
            deg = int(m.group(2)) * RATE * (1 if m.group(1) == "right" else -1)
            ev.append((t, "tap", deg, int(m.group(3))))
            continue
        m = re.search(r"(\d+) ms more to finish", s)
        if m:
            ev.append((t, "tail", None, None))
            continue
        if "interrupted the walk" in s:
            ev.append((t, "battle", None, None))
            continue
        m = re.search(r"going on after a wild battle, (\d+) ms left", s)
        if m:
            ev.append((t, "resume", 0.0, int(m.group(1))))
            continue
        if "failed" in s or ": done" in s:
            ev.append((t, "end", None, None))
    return t0, ev


def believed_track(run, plan, dt=50):
    sticks = plan_sticks(plan)
    total = sum(ms for _, ms in sticks)

    def cam_yaw(rec):
        y = t = 0.0
        for s, ms in sticks:
            if rec <= t:
                break
            y += s * RATE * min(ms, rec - t)
            t += ms
        return y

    t0, ev = log_events(run)
    end = [e[0] for e in ev if e[1] == "end"]
    tend = end[0] if end else t0 + total + 3000
    x = y = rec = deg = taps = 0.0
    battle = tail = False
    out, i, t = [], 0, t0
    while t <= tend:
        while i < len(ev) and ev[i][0] <= t:
            _, k, d, left = ev[i]
            if k == "turn":
                deg, rec = d, total - left
            elif k == "tap":
                taps += d
                rec = total - left
            elif k == "battle":
                battle = True
            elif k == "resume":
                battle, deg, rec = False, 0.0, total - left
            elif k == "tail":
                tail = True
            i += 1
        h = cam_yaw(rec) + deg + taps
        if not battle:
            r = math.radians(h)
            x += dt / 1000 * math.sin(r)
            y += dt / 1000 * math.cos(r)
            if not tail:
                rec = min(total, rec + dt * max(0.1, math.cos(math.radians(deg))))
        out.append((t, x, y, h))
        t += dt
    return np.array(out)


# ---- replay files ----------------------------------------------------------------------


def run_frames(run, dt=200):
    rows = [json.loads(l) for l in open(os.path.join(RUNS, run, "frames/index.jsonl"))]
    rows = [r for r in rows if r["step"] == "to_rock_spot"]
    out, last = [], -1e9
    for r in rows:
        if r["t_ms"] - last >= dt:
            out.append(r)
            last = r["t_ms"]
    return out


def drive_time_of(frames, x, y):
    d = [math.hypot(f["x"] - x, f["y"] - y) for f in frames]
    return frames[int(np.argmin(d))]["ms"]


def job(args):
    fpath, refs = args
    _, f = features(fpath)
    return [fit(f, REF_FEATS[r]) for r in refs]


REF_FEATS = {}


def init_refs(paths):
    global REF_FEATS
    REF_FEATS = dict(features(p) for p in paths)


def replay(which):
    drive = json.load(open(DRIVE_FRAMES))["frames"]
    folder = os.path.join(PADBRIDGE, DRIVE + "-frames")
    paths = [os.path.join(folder, f["file"]) for f in drive]
    os.makedirs(REPLAYS, exist_ok=True)
    with Pool(8, initializer=init_refs, initargs=(paths,)) as pool:
        for key in which:
            run, plan = RUN_SET[key]
            track = believed_track(run, plan)
            frames = run_frames(run)
            jobs, meta = [], []
            for r in frames:
                k = min(len(track) - 1, max(0, int(np.searchsorted(track[:, 0], r["unix_ms"]))))
                _, x, y, h = track[k]
                dms = drive_time_of(drive, x, y)
                refs = [p for f, p in zip(drive, paths) if abs(f["ms"] - dms) <= WINDOW_MS]
                ms = [f["ms"] for f in drive if abs(f["ms"] - dms) <= WINDOW_MS]
                jobs.append((os.path.join(RUNS, run, "frames", r["file"]), refs))
                meta.append((r["unix_ms"] - frames[0]["unix_ms"], (x, y, h), ms))
            fits = pool.map(job, jobs, chunksize=2)
            with open(os.path.join(REPLAYS, key + ".jsonl"), "w") as f:
                f.write(json.dumps({"run": run, "departure_ms": DEPARTURE_MS.get(key)}) + "\n")
                for (t, (x, y, h), ms), fs in zip(meta, fits):
                    hits = [{"ms": m, "inliers": n, "dx": r1(dx, 1), "scale": r1(s, 3)} for m, (n, dx, s) in zip(ms, fs) if n >= MIN_KEEP]
                    f.write(json.dumps({"t_ms": int(t), "believed": [r1(x), r1(y), r1(h, 1)], "hits": hits}) + "\n")
            print("wrote", key, len(frames), "frames")


# ---- the rule, offline ------------------------------------------------------------------

PERIOD_MS = 1000
REFS_PER_CALL = 4
MIN_INLIERS = int(os.environ.get("MIN_INLIERS", "20"))
FAR_S = float(os.environ.get("FAR_S", "1.0"))
BLIND_MS = 2000
SCALE_GAIN = float(os.environ.get("SCALE_GAIN", "0.0"))  # s of running ahead per log(scale)


def placed(hit, f):
    """Where a fit puts the walk: the drive frame's place, moved along its heading by the
    scale's hint, and the camera's heading."""
    ahead = SCALE_GAIN * math.log(max(hit["scale"], 1e-3))
    hd = math.radians(f["heading"])
    x, y = f["x"] + ahead * math.sin(hd), f["y"] + ahead * math.cos(hd)
    return x, y, f["heading"] + math.degrees(math.atan(hit["dx"] / FOCAL_PX))


def evaluate(key, drive_by_ms, verbose=False):
    lines = [json.loads(l) for l in open(os.path.join(REPLAYS, key + ".jsonl"))]
    head, rows = lines[0], lines[1:]
    call, next_at, last_seen, far = 0, rows[0]["t_ms"], rows[0]["t_ms"], 0
    flag, errs = None, []
    for r in rows:
        if r["t_ms"] < next_at:
            continue
        next_at = r["t_ms"] + PERIOD_MS
        x, y, _ = r["believed"]
        # the window's drive frames, from the believed drive time, a few per call in turn
        dms = min(drive_by_ms, key=lambda m: math.hypot(drive_by_ms[m]["x"] - x, drive_by_ms[m]["y"] - y))
        window = [m for m in sorted(drive_by_ms) if abs(m - dms) <= WINDOW_MS]
        chunks = max(1, math.ceil(len(window) / REFS_PER_CALL))
        # cycle: call c takes every chunks-th frame, offset c
        asked = window[call % chunks :: chunks][:REFS_PER_CALL]
        call += 1
        hits = {h["ms"]: h for h in r["hits"]}
        got = [hits[m] for m in asked if m in hits and hits[m]["inliers"] >= MIN_INLIERS]
        if got:
            best = max(got, key=lambda h: h["inliers"])
            px, py, ph = placed(best, drive_by_ms[best["ms"]])
            err = math.hypot(px - x, py - y)
            errs.append((r["t_ms"], err))
            last_seen = r["t_ms"]
            far = far + 1 if err > FAR_S else 0
            if verbose:
                print("  %6.1f believed (%5.1f,%5.1f) drive %5.1f matched %5.1f n %3d err %.1f" % (r["t_ms"] / 1000, x, y, dms / 1000, best["ms"] / 1000, best["inliers"], err))
            if far >= 2 and flag is None:
                flag = (r["t_ms"], "far", err)
        else:
            if verbose:
                print("  %6.1f believed (%5.1f,%5.1f) drive %5.1f no match" % (r["t_ms"] / 1000, x, y, dms / 1000))
            if r["t_ms"] - last_seen > BLIND_MS and flag is None:
                flag = (r["t_ms"], "blind", None)
    return head, flag, errs


def eval_all(verbose):
    drive = {f["ms"]: f for f in json.load(open(DRIVE_FRAMES))["frames"]}
    print("rule: every %d ms, %d refs/call, inliers >= %d, far > %.1f s twice, blind > %d ms, scale gain %.2f" % (PERIOD_MS, REFS_PER_CALL, MIN_INLIERS, FAR_S, BLIND_MS, SCALE_GAIN))
    for key in RUN_SET:
        if not os.path.exists(os.path.join(REPLAYS, key + ".jsonl")):
            continue
        if verbose:
            print("==", key)
        head, flag, errs = evaluate(key, drive, verbose)
        dep = head["departure_ms"]
        fl = flag[0] if flag else None
        delta = (fl - dep) if (fl is not None and dep is not None) else None
        med = np.median([e for _, e in errs]) if errs else float("nan")
        print("%-8s departure %-6s flag %-6s (%s) delta %-6s err at flag %s  median err %.2f  matched checks %d" % (key, dep, fl, flag[1] if flag else "-", delta, "%.1f" % flag[2] if flag and flag[2] is not None else "-", med, len(errs)))


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("command", choices=["drive", "replay", "eval"])
    p.add_argument("runs", nargs="*", default=list(RUN_SET))
    p.add_argument("-v", action="store_true")
    a = p.parse_args()
    if a.command == "drive":
        drive_frames()
    elif a.command == "replay":
        replay(a.runs)
    else:
        eval_all(a.v)


if __name__ == "__main__":
    sys.exit(main())
