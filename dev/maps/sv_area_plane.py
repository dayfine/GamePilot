#!/usr/bin/env python3
"""Reconstructs a 2D plane of a small SV area from a run's frames, to check
legs against what the camera saw and to draw better legs.

  python3 dev/maps/sv_area_plane.py track RUN_DIR --map PGM --around X,Y [--radius 70] [-o track.json]
  python3 dev/maps/sv_area_plane.py plane --map PGM --box X0,Y0,X1,Y1 [--points pts.json]
      [--track track.json] [--frames N,N,...] [--legs legs.json] [-o plane.jpg]
  python3 dev/maps/sv_area_plane.py pairs RUN_DIR --map PGM --box X0,Y0,X1,Y1 --track track.json
      [--points pts.json] [--frames N,N,...] [-o pairs.jpg]

RUN_DIR is any GamePilot runs folder with frames/ (index.jsonl and jpgs, any
size). A manual session's inputs.tsv, when present, says when the stick was
held. Without it, any move up to 20 px/s is allowed.

track: the camera heading of each frame comes from the minimap's green N arc,
a twin of Radar_north. Its position comes from the ring around the minimap
(the player dot and view cone left out), de-rotated by that heading and matched
with masked NCC on the north-up reference PGM, a twin of minimap_position.ml.
One frame's best peak is often wrong near icons (wild Pokémon, a Titan), so the
top 6 peaks are kept and a Viterbi pass picks the sequence that scores best
while moving no faster than the stick allows (ride 15 px/s while held, 2 px
idle). Scores near 0.4 are normal at 640x360.

plane: the map crop, histogram-equalized and scaled K times, with a 10 px grid,
named points ({"h1": [421, 326], ...}), the track, view cones (FOV 104 deg) at
the given frames, and legs: [{"from": [x, y], "to": [x, y], "label": "..",
"colour": "green"}]. Each leg is labelled with its compass heading and length.

pairs: each chosen frame (320x180) beside a plane crop centred on the frame's
pose, with its view cone. A landmark seen in the frame should sit in the cone
at the same side, which is how a wrong pose or a wrong landmark shows up.
"""
import argparse, json, math, sys
import cv2
import numpy as np

CX, CY, R_IN, R_OUT, CONE = 1740, 899, 38, 105, 0.85
FOV = 104.0
SCALE = 0.5
COLOURS = {"green": (0, 160, 0), "red": (0, 0, 200), "blue": (255, 80, 0), "orange": (0, 140, 255), "black": (0, 0, 0)}


def north_angle(img):
    """N arc angle, degrees clockwise from screen up, or None."""
    s = img.shape[1] / 1920
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    x0, y0, side = int((CX - 170) * s), int((CY - 170) * s), int(340 * s)
    sub = hsv[y0:y0 + side, x0:x0 + side]
    ys, xs = np.mgrid[0:sub.shape[0], 0:sub.shape[1]]
    dx, dy = (xs + x0) / s - CX, (ys + y0) / s - CY
    r = np.hypot(dx, dy)
    m = (sub[..., 0] >= 60) & (sub[..., 0] <= 82) & (sub[..., 1] > 150) & (sub[..., 2] > 150) & (r > 118) & (r < 162)
    if m.sum() < 80 * s * s:
        return None
    a = np.arctan2(dx[m], -dy[m])
    return math.degrees(math.atan2(np.sin(a).mean(), np.cos(a).mean())) % 360


def ring(img, north_deg):
    s = img.shape[1] / 1920
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    n = int(R_OUT * SCALE)
    uy, ux = np.mgrid[-n:n + 1, -n:n + 1].astype(np.float32) / SCALE
    t = math.radians(north_deg)
    sx = ux * math.cos(t) - uy * math.sin(t)
    sy = ux * math.sin(t) + uy * math.cos(t)
    r2 = ux * ux + uy * uy
    mask = (r2 >= R_IN ** 2) & (r2 <= R_OUT ** 2) & ~((sy < 0) & (np.abs(sx) < -sy * CONE))
    return cv2.remap(g, (CX + sx) * s, (CY + sy) * s, cv2.INTER_LINEAR), mask.astype(np.uint8)


def candidates(img, ref, around, radius, k=6, sep=4):
    """(heading, [(x, y, score)...]) for the top k peaks near around."""
    nd = north_angle(img)
    if nd is None:
        return None, []
    tmpl, mask = ring(img, nd)
    n = tmpl.shape[0] // 2
    ax, ay, rr = around[0] * SCALE, around[1] * SCALE, radius * SCALE
    x0, y0 = max(0, int(ax - rr - n)), max(0, int(ay - rr - n))
    win = ref[y0:int(ay + rr + n + 1), x0:int(ax + rr + n + 1)]
    res = cv2.matchTemplate(win, tmpl, cv2.TM_CCOEFF_NORMED, mask=mask)
    res = np.nan_to_num(res, nan=-1, posinf=-1, neginf=-1)
    out, s = [], max(1, int(sep * SCALE))
    for _ in range(k):
        _, v, _, (bx, by) = cv2.minMaxLoc(res)
        if v < 0.2:
            break
        out.append(((x0 + bx + n) / SCALE, (y0 + by + n) / SCALE, float(v)))
        res[max(0, by - s):by + s + 1, max(0, bx - s):bx + s + 1] = -1
    return (-nd) % 360, out


def stick_events(run_dir):
    try:
        lines = open(run_dir + "/inputs.tsv").read().splitlines()
    except OSError:
        return None
    t0 = int(lines[0].split("unix start ")[1].rstrip(")"))
    return [(t0 + int(p[0]), float(p[1]), float(p[2])) for p in (l.split("\t") for l in lines[1:])]


def held_ms(ev, a, b):
    if ev is None:
        return b - a
    tot, s, u0 = 0, (0.0, 0.0), a
    for u, x, y in ev + [(b, 0.0, 0.0)]:
        if u <= a:
            s = (x, y)
            continue
        u = min(u, b)
        if s != (0.0, 0.0):
            tot += u - u0
        s, u0 = (x, y), u
        if u >= b:
            break
    return tot


def track(args):
    ref = cv2.imread(args.map, 0).astype(np.float32)
    ref = cv2.resize(ref, None, fx=SCALE, fy=SCALE, interpolation=cv2.INTER_AREA)
    around = tuple(map(float, args.around.split(",")))
    frames = [json.loads(l) for l in open(args.run_dir + "/frames/index.jsonl")]
    ev = stick_events(args.run_dir)
    speed = 15.0 if ev is not None else 20.0
    F = []
    for f in frames:
        h, cs = candidates(cv2.imread(args.run_dir + "/frames/" + f["file"]), ref, around, args.radius)
        if cs:
            F.append(dict(file=f["file"], t=f["unix_ms"], h=h, cs=cs))
    if not F:
        sys.exit("no frame matched")
    prev = [(c[2], [j]) for j, c in enumerate(F[0]["cs"])]
    for a, b in zip(F, F[1:]):
        allow = 2 + speed * held_ms(ev, a["t"], b["t"]) / 1000
        cur = []
        for j, (x, y, s) in enumerate(b["cs"]):
            opts = []
            for (sc, path), (px, py, _) in zip(prev, a["cs"]):
                d = math.hypot(x - px, y - py)
                opts.append((sc + s - (0 if d <= allow else 0.05 * (d - allow)), path + [j]))
            cur.append(max(opts))
        prev = cur
    _, path = max(prev)
    out = []
    for f, j in zip(F, path):
        x, y, s = f["cs"][j]
        out.append(dict(file=f["file"], t=f["t"], x=round(x, 1), y=round(y, 1), score=round(s, 3), h=round(f["h"], 1)))
    json.dump(out, open(args.o, "w"), indent=0)
    print(f"{len(out)}/{len(frames)} frames, mean score {sum(o['score'] for o in out) / len(out):.3f} -> {args.o}")


class Plane:
    def __init__(self, pgm, box, points, K=8):
        self.x0, self.y0, self.x1, self.y1 = box
        self.K = K
        m = cv2.imread(pgm, 0)[self.y0:self.y1, self.x0:self.x1]
        c = cv2.resize(cv2.equalizeHist(m), None, fx=K, fy=K, interpolation=cv2.INTER_NEAREST)
        self.base = (cv2.cvtColor(c, cv2.COLOR_GRAY2BGR) * 0.6 + 90).astype(np.uint8)
        for x in range(self.x0 - self.x0 % 10 + 10, self.x1, 10):
            cv2.line(self.base, self.P((x, self.y0)), self.P((x, self.y1)), (200, 230, 200), 1)
            cv2.putText(self.base, str(x), (self.P((x, 0))[0] + 2, 12), 0, 0.4, (0, 100, 0), 1)
        for y in range(self.y0 - self.y0 % 10 + 10, self.y1, 10):
            cv2.line(self.base, self.P((self.x0, y)), self.P((self.x1, y)), (200, 230, 200), 1)
            cv2.putText(self.base, str(y), (2, self.P((0, y))[1] - 2), 0, 0.4, (0, 100, 0), 1)
        for k, p in points.items():
            cv2.circle(self.base, self.P(p), K + 4, (0, 0, 255), 2)
            cv2.putText(self.base, k, (self.P(p)[0] + K + 6, self.P(p)[1] + 4), 0, 0.6, (0, 0, 255), 2)

    def P(self, p):
        return (int((p[0] - self.x0 + 0.5) * self.K), int((p[1] - self.y0 + 0.5) * self.K))

    def cone(self, c, p, h, L=25, col=(0, 200, 255)):
        end = lambda a: self.P((p[0] + L * math.sin(math.radians(a)), p[1] - L * math.cos(math.radians(a))))
        ov = c.copy()
        cv2.fillPoly(ov, [np.array([self.P(p), end(h - FOV / 2), end(h + FOV / 2)])], col)
        cv2.addWeighted(ov, 0.25, c, 0.75, 0, c)
        cv2.line(c, self.P(p), end(h), col, 2)
        cv2.circle(c, self.P(p), 5, (255, 0, 0), -1)

    def track(self, c, tr, label_every=6):
        for a, b in zip(tr, tr[1:]):
            cv2.line(c, self.P((a["x"], a["y"])), self.P((b["x"], b["y"])), (255, 160, 80), 1)
        for i, o in enumerate(tr):
            q = self.P((o["x"], o["y"]))
            cv2.circle(c, q, 2, (255, 0, 0), -1)
            if i % label_every == 0:
                cv2.putText(c, str(int(o["file"][:6])), (q[0] + 4, q[1] - 4), 0, 0.4, (120, 0, 120), 1)

    def leg(self, c, a, b, label="", col=(0, 160, 0)):
        cv2.arrowedLine(c, self.P(a), self.P(b), col, 2, tipLength=0.08)
        h = math.degrees(math.atan2(b[0] - a[0], -(b[1] - a[1]))) % 360
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        m = self.P(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
        cv2.putText(c, f"{label} {h:.0f}deg {d:.0f}px".strip(), (m[0] + 5, m[1] - 5), 0, 0.45, col, 2)


def load(path, default):
    return json.load(open(path)) if path else default


def frame_set(text, tr):
    if not text:
        return []
    want = {int(n) for n in text.split(",")}
    return [o for o in tr if int(o["file"][:6]) in want]


def plane(args):
    box = tuple(map(int, args.box.split(",")))
    pl = Plane(args.map, box, load(args.points, {}), args.k)
    c = pl.base.copy()
    tr = load(args.track, [])
    if tr:
        pl.track(c, tr)
    for o in frame_set(args.frames, tr):
        pl.cone(c, (o["x"], o["y"]), o["h"])
    for lg in load(args.legs, []):
        pl.leg(c, lg["from"], lg["to"], lg.get("label", ""), COLOURS.get(lg.get("colour", "green"), (0, 160, 0)))
    cv2.imwrite(args.o, c)
    print(args.o, c.shape[1], "x", c.shape[0])


def bearing(p, q):
    return math.degrees(math.atan2(q[0] - p[0], -(q[1] - p[1]))) % 360


def seen_points(o, points, reach=80.0):
    """Points inside the view cone and within reach px: (name, point, screen x 0..1, dist)."""
    out = []
    for k, q in points.items():
        d = math.dist((o["x"], o["y"]), q)
        off = (bearing((o["x"], o["y"]), q) - o["h"] + 540) % 360 - 180
        if d <= reach and abs(off) <= FOV / 2:
            out.append((k, q, 0.5 + off / FOV, d))
    return out


def pairs(args):
    box = tuple(map(int, args.box.split(",")))
    points = load(args.points, {})
    pl = Plane(args.map, box, points, 4)
    tr = load(args.track, [])
    chosen = frame_set(args.frames, tr) or tr[:: max(1, len(tr) // 20)]
    tiles = []
    for o in chosen:
        im = cv2.resize(cv2.imread(args.run_dir + "/frames/" + o["file"]), (320, 180))
        seen = seen_points(o, points)
        for k, q, sx, d in seen:  # where each point should show in the frame
            x = int(sx * 320)
            cv2.line(im, (x, 18), (x, 40), (0, 0, 255), 2)
            cv2.putText(im, f"{k} {d:.0f}px", (x + 3, 34), 0, 0.38, (0, 0, 255), 1)
        c = pl.base.copy()
        pl.cone(c, (o["x"], o["y"]), o["h"], L=max([25] + [d + 5 for *_, d in seen]))
        half = int(max([22] + [d + 6 for *_, d in seen]) * pl.K)  # fit the seen points
        cx, cy = pl.P((o["x"], o["y"]))
        c = cv2.copyMakeBorder(c, half, half, half, half, cv2.BORDER_CONSTANT)[cy:cy + 2 * half, cx:cx + 2 * half]
        c = cv2.resize(c, (180, 180), interpolation=cv2.INTER_AREA)
        t = np.hstack([im, c])
        cv2.rectangle(t, (0, 0), (500, 16), (0, 0, 0), -1)
        cv2.putText(t, f"{int(o['file'][:6])} ({o['x']:.0f},{o['y']:.0f}) h{o['h']:.0f} s{o['score']:.2f}  map {2 * half // pl.K}px", (3, 12), 0, 0.42, (255, 255, 255), 1)
        tiles.append(t)
    if len(tiles) % 2:
        tiles.append(np.zeros_like(tiles[0]))
    rows = [np.hstack(tiles[i:i + 2]) for i in range(0, len(tiles), 2)]
    stem = args.o.rsplit(".", 1)[0]
    for k in range(0, len(rows), 6):
        out = f"{stem}-{k // 6}.jpg"
        cv2.imwrite(out, np.vstack(rows[k:k + 6]))
        print(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("track")
    t.add_argument("run_dir"); t.add_argument("--map", required=True); t.add_argument("--around", required=True)
    t.add_argument("--radius", type=float, default=70); t.add_argument("-o", default="track.json")
    p = sub.add_parser("plane")
    p.add_argument("--map", required=True); p.add_argument("--box", required=True); p.add_argument("--points")
    p.add_argument("--track"); p.add_argument("--frames"); p.add_argument("--legs"); p.add_argument("-k", type=int, default=8)
    p.add_argument("-o", default="plane.jpg")
    q = sub.add_parser("pairs")
    q.add_argument("run_dir"); q.add_argument("--map", required=True); q.add_argument("--box", required=True)
    q.add_argument("--track", required=True); q.add_argument("--points"); q.add_argument("--frames"); q.add_argument("-o", default="pairs.jpg")
    a = ap.parse_args()
    {"track": track, "plane": plane, "pairs": pairs}[a.cmd](a)


if __name__ == "__main__":
    main()
