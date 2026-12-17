"""Rescale the Area Zero plane's angles (bearings from the door heading) and replay runs' sticks on it.

  plane_scale.py PLANE S OUT.json     write the plane with every driven-path segment's bearing times S
  plane_scale.py draw OLD NEW OUT.png  both planes and the replays on one PNG
  plane_scale.py check PLANE...       replay 99.47's sticks (nominal and measured rate) and 99.57-4's on each plane

The driven path is rebuilt from the door with each segment's bearing scaled; waypoints, landmarks and hazard points move
rigidly with their nearest driven point (offset turned by that point's bearing change), so each keeps its range and
relative bearing from the path where the drive saw it.
"""
import json, math, sys, os, copy
RATE_NOMINAL = 0.085   # deg/ms, the walk's
RATE_MEASURED = 0.088  # deg/ms, full-circle closures 2026-12-16
MS_PER_SEQ = 33.36
S99_47 = [[0.0, 1.0, -1.0, 0.0, 169], [0.0, 1.0, 0.0, 0.0, 8631], [0.0, 1.0, -1.0, 0.0, 353], [0.0, 1.0, 0.0, 0.0, 3547],
          [0.0, 1.0, -1.0, 0.0, 332], [0.0, 1.0, 0.0, 0.0, 5670], [0.0, 1.0, 1.0, 0.0, 212], [0.0, 1.0, 0.0, 0.0, 11540],
          [0.0, 1.0, -1.0, 0.0, 460], [0.0, 1.0, 0.0, 0.0, 9000]]
RUN57_4 = os.path.expanduser("~/.local/share/gamepilot/runs/2026-12-16-99.57-area-zero-rock-spot-goal-walk-testing-4")


def bearing(a, b):
    return math.degrees(math.atan2(b[0] - a[0], b[1] - a[1]))


def rescale(P, s):
    d = P["driven"]
    nd = [list(d[0])]
    for a, b in zip(d, d[1:]):
        L = math.hypot(b[0] - a[0], b[1] - a[1]); h = math.radians(bearing(a, b) * s)
        nd.append([nd[-1][0] + L * math.sin(h), nd[-1][1] + L * math.cos(h)])
    # local bearing change at each driven point (mean of adjoining segments)
    seg = [bearing(a, b) for a, b in zip(d, d[1:])]
    loc = [seg[0]] + [(seg[i - 1] + seg[i]) / 2 for i in range(1, len(seg))] + [seg[-1]]

    def move(x, y):
        i = min(range(len(d)), key=lambda k: (d[k][0] - x) ** 2 + (d[k][1] - y) ** 2)
        dr = math.radians(loc[i] * (s - 1)); ox, oy = x - d[i][0], y - d[i][1]
        return [round(nd[i][0] + ox * math.cos(dr) + oy * math.sin(dr), 2), round(nd[i][1] - ox * math.sin(dr) + oy * math.cos(dr), 2)]
    Q = copy.deepcopy(P)
    Q["driven"] = [[round(x, 2), round(y, 2)] for x, y in nd]
    for w in Q["waypoints"] + Q["landmarks"]:
        w["x"], w["y"] = move(w["x"], w["y"])
        for k in ("old_x", "old_y", "old_error"):
            w.pop(k, None)
    for h in Q["hazards"]:
        h["points"] = [move(*p) for p in h["points"]]
    return Q


def dr(sticks, rate, start=(0.0, 0.0), h0=0.0):
    """sticks: (lx, ly, rx, ms); travel at 1 unit/s when the left stick is pushed"""
    x, y = start; yaw = h0; path = [(x, y)]
    for lx, ly, rx, ms in sticks:
        n = max(1, int(ms / 50))
        for _ in range(n):
            dt = ms / n
            yaw += rx * rate * dt
            if math.hypot(lx, ly) > 0.5:
                h = math.radians(yaw) + math.atan2(lx, ly); sp = min(1.0, math.hypot(lx, ly))
                x += sp * math.sin(h) * dt / 1000; y += sp * math.cos(h) * dt / 1000
            path.append((x, y))
    return path


def sticks_99_47():
    return [(a, b, c, ms) for a, b, c, _, ms in S99_47]


def sticks_99_57_4():
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    sys.path.insert(0, "/Users/difan/Projects/wt/GamePilot-kfsteer/dev/sv")
    import heading_refs as hr
    idx = [json.loads(l) for l in open(RUN57_4 + "/frames/index.jsonl")]
    st = [j for j in idx if j.get("step") == "to_rock_spot"]
    segs = sorted(s for s in hr.stick_segments(RUN57_4, st[0]["seq"], st[-1]["seq"]) if s[1] > st[0]["seq"] and s[0] < st[-1]["seq"])
    out = []
    for k, (a, b, lx, ly, rx) in enumerate(segs):
        e = min(b, segs[k + 1][0]) if k + 1 < len(segs) else b
        a = max(a, st[0]["seq"])
        if e > a:
            out.append((lx, ly, rx, (e - a) * MS_PER_SEQ))
    return out


def side(path_end, spot, approach_from):
    """signed distance of the end right (+) of the line approach_from -> spot"""
    h = math.radians(bearing(approach_from, spot)); dx, dy = path_end[0] - spot[0], path_end[1] - spot[1]
    return dx * math.cos(h) - dy * math.sin(h), dx * math.sin(h) + dy * math.cos(h)


def check(paths):
    for p in paths:
        P = json.load(open(p)); W = {w["id"]: (w["x"], w["y"]) for w in P["waypoints"]}
        spot = W["rock-item-spot"]; gap = W["big-tree-gap"]
        print("== %s  spot (%.1f, %.1f)" % (os.path.basename(p), *spot))
        for name, st in (("99.47", sticks_99_47()), ("99.57-4", sticks_99_57_4())):
            for rn, r in (("nominal", RATE_NOMINAL), ("measured", RATE_MEASURED)):
                path = dr(st, r); end = path[-1]
                best = min(path, key=lambda q: math.hypot(q[0] - spot[0], q[1] - spot[1]))
                rt, fw = side(end, spot, gap)
                print("  %-8s %-8s end (%6.1f,%5.1f) %4.1f s from spot (closest %.1f s); end %+.1f s right of gap->spot, %+.1f past" % (
                    name, rn, end[0], end[1], math.hypot(end[0] - spot[0], end[1] - spot[1]), math.hypot(best[0] - spot[0], best[1] - spot[1]), rt, fw))


def main():
    if sys.argv[1] == "check":
        check(sys.argv[2:])
    elif sys.argv[1] == "draw":
        draw(json.load(open(sys.argv[2])), json.load(open(sys.argv[3])), sys.argv[4])
    else:
        P = json.load(open(sys.argv[1])); s = float(sys.argv[2])
        json.dump(rescale(P, s), open(sys.argv[3], "w"), indent=1)


def draw(old, new, out):
    """old and new planes on one PNG (old grey/blue, new orange), with 99.47 and 99.57-4 replayed at the measured rate"""
    import cv2
    import numpy as np
    S, X0, Y0, Wd, Ht = 22, 34, 6, 1100, 760
    img = np.full((Ht, Wd, 3), 255, np.uint8)

    def px(p):
        return (int((p[0] + X0) * S), int(Ht - (p[1] + Y0) * S))

    def plane(P, col, tag):
        d = P["driven"]
        for a, b in zip(d, d[1:]):
            cv2.line(img, px(a), px(b), col, 1, cv2.LINE_AA)
        W = {w["id"]: (w["x"], w["y"]) for w in P["waypoints"]}
        r = ["door", "terrace-lawn", "slab-low-end", "past-slab", "at-rim-boulder", "big-tree-gap", "rock-item-spot"]
        for a, b in zip(r, r[1:]):
            cv2.line(img, px(W[a]), px(W[b]), col, 2, cv2.LINE_AA)
        for k in r:
            cv2.circle(img, px(W[k]), 4, col, -1)
        cv2.circle(img, px(W["rock-item-spot"]), int(S), col, 1)
        cv2.putText(img, tag + " spot", (px(W["rock-item-spot"])[0] + 8, px(W["rock-item-spot"])[1] - 8), 0, 0.45, col, 1)
        for l in P["landmarks"]:
            if l["x"] > -X0:
                cv2.drawMarker(img, px((l["x"], l["y"])), col, cv2.MARKER_TILTED_CROSS, 10, 2)
                cv2.putText(img, l["id"], (px((l["x"], l["y"]))[0] + 6, px((l["x"], l["y"]))[1] + 4), 0, 0.35, col, 1)
        for h in P["hazards"]:
            pts = np.array([px(p) for p in h["points"]], np.int32)
            cv2.polylines(img, [pts], False, col, 1, cv2.LINE_AA)

    plane(old, (160, 120, 60), "old")
    plane(new, (0, 120, 240), "new")
    for st, rate, col, tag in ((sticks_99_47(), RATE_NOMINAL, (0, 160, 0), "99.47 @0.085"), (sticks_99_47(), RATE_MEASURED, (0, 90, 0), "99.47 @0.088"),
                               (sticks_99_57_4(), RATE_MEASURED, (160, 0, 160), "99.57-4 @0.088")):
        p = dr(st, rate)
        for a, b in zip(p[::4], p[4::4]):
            cv2.line(img, px(a), px(b), col, 1, cv2.LINE_AA)
        cv2.circle(img, px(p[-1]), 5, col, 2)
        cv2.putText(img, tag, (px(p[-1])[0] - 60, px(p[-1])[1] + 18), 0, 0.4, col, 1)
    y = 20
    for txt, col in (("old plane (angles as fitted)", (160, 120, 60)), ("new plane: bearings x1.15", (0, 120, 240)),
                     ("99.47 sticks, 0.085 / 0.088 deg/ms", (0, 130, 0)), ("99.57-4 sticks, 0.088 deg/ms", (160, 0, 160)),
                     ("grid 5 s; +y door heading, +x right", (90, 90, 90))):
        cv2.putText(img, txt, (Wd - 330, y), 0, 0.45, col, 1); y += 18
    for g in range(-30, 6, 5):
        cv2.line(img, px((g, -Y0)), px((g, -Y0 + 0.3)), (90, 90, 90), 1)
    for g in range(0, 30, 5):
        cv2.line(img, px((-X0, g)), px((-X0 + 0.3, g)), (90, 90, 90), 1)
    cv2.imwrite(out, img)


if __name__ == "__main__":
    main()
