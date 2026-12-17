"""Sort the meadow goal walk's failed seeds by cause and draw some of their paths on the plane.

  goal_walk_diag.py LOG TRACE.jsonl PLANE OUT.png [LABEL]

LOG is test_meadow_goal_walk's output with GOAL_DEBUG=1 GOAL_LOG=1 (each walk's log lines, the true place in brackets,
then its "LABEL seed N: ended ..." line); TRACE.jsonl its GOAL_TRACE file. LABEL defaults to 99.58.

A seed fails when it ends more than 1.5 s from the rock spot or falls. Its cause, first that applies:
  fell            fell over a drop
  wedged          pressed >= 1 s into a rock (named: the rock nearest its wedged places)
  out of time     goal_not_reached
  lost after battle  a battle run whose landmark fix after the flee was > 1.5 s off
  off the spot    the goal walk's own end ("at the goal as reckoned") > 1.5 s from the spot: sideways (+ right of the
                  last leg) and along (+ past the spot) given
  approach        the goal walk ended within 1.5 s, but the spot's pictures never held round or the gate never held
"""
import json, math, re, sys

NEAR = 1.5
SEEDS = 50
BRACKET = re.compile(r"^\s+\[([\d.]+) \((-?[\d.]+),(-?[\d.]+)\) cam (-?\d+)\] (.*)$")
END = re.compile(r"^\s+(\S+) seed (\d+): ended")
FIX = re.compile(r"landmark fix: .* place us at \((-?[\d.]+), (-?[\d.]+)\)")


def blocks(path, label):
    """each walk of LABEL: (seed, [(t, true x, true y, text)]), in output order"""
    out, cur = [], []
    for line in open(path):
        m = BRACKET.match(line)
        if m:
            cur.append((float(m[1]), float(m[2]), float(m[3]), m[5]))
            continue
        m = END.match(line)
        if m:
            if m[1] == label:
                out.append((int(m[2]), cur))
            cur = []
    return out


def inside(p, poly):
    x, y, c = p[0], p[1], False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            c = not c
    return c


def seg_dist(p, a, b):
    ax, ay = b[0] - a[0], b[1] - a[1]
    t = max(0., min(1., ((p[0] - a[0]) * ax + (p[1] - a[1]) * ay) / (ax * ax + ay * ay or 1)))
    return math.dist(p, (a[0] + t * ax, a[1] + t * ay))


def nearest_rock(p, rocks):
    return min(rocks, key=lambda h: min(seg_dist(p, a, b) for a, b in zip(h["points"], h["points"][1:])))["id"]


def side_along(p, a, spot):
    """p's offset from spot: right of the line a -> spot, and along it past the spot"""
    h = math.atan2(spot[0] - a[0], spot[1] - a[1])
    dx, dy = p[0] - spot[0], p[1] - spot[1]
    return dx * math.cos(h) - dy * math.sin(h), dx * math.sin(h) + dy * math.cos(h)


def classify(r, log, plane, spot, gap):
    rocks = [h for h in plane["hazards"] if h["kind"] == "rock"]
    if r["fell"]:
        return "fell", r["fell"]
    if r["wedged_ms"] >= 1000:
        # the wedged places: trace steps that moved under half a stride's worth, nearest a rock
        tr = r["trace"]
        stuck = [b for a, b in zip(tr, tr[1:]) if math.dist(a, b) < 0.05 and
                 min(min(seg_dist(b, p, q) for p, q in zip(h["points"], h["points"][1:])) for h in rocks) < 0.3]
        rock = nearest_rock(stuck[len(stuck) // 2] if stuck else r["ended"], rocks)
        return "wedged", "%s %.1f s" % (rock, r["wedged_ms"] / 1000)
    if r["failure"] and r["failure"].startswith("goal_not_reached"):
        return "out of time", ""
    if r["battles"]:
        fixes = [(math.dist((float(m[1]), float(m[2])), (x, y))) for (_, x, y, t) in log for m in [FIX.search(t)] if m]
        if fixes and fixes[0] > NEAR:
            return "lost after battle", "fix %.1f s off" % fixes[0]
    end = [(x, y) for (_, x, y, t) in log if "at the goal as reckoned" in t]
    if end and math.dist(end[0], spot) > NEAR:
        s, a = side_along(end[0], gap, spot)
        return "off the spot", "sideways %+.1f along %+.1f" % (s, a)
    why = (r["failure"] or "ended off").split(" ")[0]
    return "approach", why


def main():
    logf, tracef, planef, out = sys.argv[1:5]
    label = sys.argv[5] if len(sys.argv) > 5 else "99.58"
    plane = json.load(open(planef))
    W = {w["id"]: (w["x"], w["y"]) for w in plane["waypoints"]}
    spot, gap = W["rock-item-spot"], W["big-tree-gap"]
    runs = [json.loads(l) for l in open(tracef)]
    runs = [r for r in runs if r["label"] == label]
    logs = blocks(logf, label)
    assert len(logs) == len(runs), (len(logs), len(runs))
    rows = {False: [], True: []}
    for r, (seed, log) in zip(runs, logs):
        assert seed == r["seed"]
        ok = not r["fell"] and math.dist(r["ended"], spot) <= NEAR
        if not ok:
            cause, detail = classify(r, log, plane, spot, gap)
            rows[r["ambush"]].append((cause, r["seed"], detail, r))
    for ambush in (False, True):
        fails = rows[ambush]
        print("%s: %d/%d arrive" % ("battle push" if ambush else "no battle", SEEDS - len(fails), SEEDS))
        for cause in ("fell", "wedged", "out of time", "lost after battle", "off the spot", "approach"):
            got = [f for f in fails if f[0] == cause]
            if got:
                print("  %-18s %2d  %s" % (cause, len(got), "; ".join("%d %s" % (s, d) for _, s, d, _ in got)))
    draw(plane, [f for a in (False, True) for f in rows[a]], spot, out)


COLOURS = [(0, 0, 220), (0, 140, 0), (200, 0, 0), (0, 140, 220), (160, 0, 160), (120, 120, 0)]


def draw(plane, fails, spot, out, n=6):
    """the plane (route, rocks, drops, walls) and up to n failed paths, one per cause first"""
    import cv2
    import numpy as np
    S, X0, Y0, Wd, Ht = 28, 36, 4, 1120, 900
    img = np.full((Ht, Wd, 3), 255, np.uint8)

    def px(p):
        return (int((p[0] + X0) * S), int(Ht - (p[1] + Y0) * S))

    for h in plane["hazards"]:
        pts = np.array([px(p) for p in h["points"]], np.int32)
        col = {"rock": (110, 110, 110), "drop": (200, 140, 40), "wall": (60, 60, 60)}[h["kind"]]
        if h["kind"] == "rock":
            cv2.fillPoly(img, [pts], (215, 215, 215))
        cv2.polylines(img, [pts], h["kind"] == "rock", col, 2, cv2.LINE_AA)
        cv2.putText(img, h["id"], px(h["points"][0]), 0, 0.4, col, 1)
    W = {w["id"]: (w["x"], w["y"]) for w in plane["waypoints"]}
    route = ["door", "terrace-lawn", "slab-low-end", "past-slab", "at-rim-boulder", "big-tree-gap", "rock-item-spot"]
    for a, b in zip(route, route[1:]):
        cv2.line(img, px(W[a]), px(W[b]), (0, 200, 255), 2, cv2.LINE_AA)
    cv2.circle(img, px(spot), int(NEAR * S), (0, 160, 255), 1)
    for l in plane["landmarks"]:
        if l["x"] > -X0:
            cv2.drawMarker(img, px((l["x"], l["y"])), (0, 90, 0), cv2.MARKER_TILTED_CROSS, 10, 2)
            cv2.putText(img, l["id"], (px((l["x"], l["y"]))[0] + 6, px((l["x"], l["y"]))[1] + 4), 0, 0.35, (0, 90, 0), 1)
    picked, seen = [], set()
    for f in fails:
        if f[0] not in seen:
            picked.append(f); seen.add(f[0])
    for f in fails:
        if len(picked) >= n:
            break
        if f not in picked:
            picked.append(f)
    y = 20
    for (cause, seed, detail, r), col in zip(picked[:n], COLOURS):
        tr = r["trace"]
        for a, b in zip(tr, tr[1:]):
            cv2.line(img, px(a), px(b), col, 1, cv2.LINE_AA)
        cv2.circle(img, px(r["ended"]), 5, col, 2)
        tag = "%s seed %d%s: %s %s" % ("B" if r["ambush"] else "-", seed, "", cause, detail)
        cv2.putText(img, tag, (10, y), 0, 0.45, col, 1); y += 18
    cv2.putText(img, "route (orange), spot +-1.5 s circle; 1 s = %d px; B = battle push" % S, (10, Ht - 12), 0, 0.45,
                (90, 90, 90), 1)
    cv2.imwrite(out, img)


if __name__ == "__main__":
    main()
